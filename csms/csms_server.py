"""OTTO-Q's charger back end (a CSMS) speaking OCPP 2.0.1 over WebSocket.

Step 5 of the twin data contract review: the twin's chargers speak real OCPP 2.0.1 to a real back end instead of
being rows in a table. This module is that back end. It accepts any number of charging stations at
``ws://host:port/<station id>`` (subprotocol ``ocpp2.0.1``), answers what a station sends (BootNotification,
Heartbeat, StatusNotification, Authorize, TransactionEvent, MeterValues), and pushes a charge plan to a station as a
``SetChargingProfile`` built from OTTO-Q's ``directive.charge.plan`` (contract/README.md, rule 7).

Every message both ways is kept in ``CSMS.log`` in the shape of ``public.ottoq_ocpp_messages`` (direction, message
type, payload), so a bridge can write it there. Messages are validated against the OCPP 2.0.1 JSON schemas by the
``ocpp`` library (mobilityhouse/ocpp, MIT) in both directions; a malformed one is refused, not stored.

OTTO-Q never commands a vehicle (contract rule 7): charging is controlled only here, at the charger, and power reaches
a site only as a forward schedule.

The decisions a real depot needs (charging_policy.py): which stations may connect (security profile 1, Basic auth),
which vehicles may charge (registered ISO 15118 / MAC tokens, one identity on one plug), what a station does when this
back end goes quiet (a boot-time TxDefaultProfile at the site-safe share and every plan sent as a lease that expires),
whether a transaction's record is whole enough to bill (seqNo ledger), and whether a plan gets a car what it told the
charger it needs (NotifyEVChargingNeeds). Each is off until configured, so the twin's open prototype runs as before.
"""
from __future__ import annotations

import asyncio
import datetime as dt
import logging
from collections import deque
from dataclasses import dataclass, field
from typing import Any

from http import HTTPStatus

from ocpp.routing import after, on
from ocpp.v201 import ChargePoint, call, call_result, datatypes, enums
from websockets.asyncio.server import ServerConnection, serve
from websockets.http11 import Request

from charging_policy import (  # noqa: E402  (csms/ is on sys.path when this runs, as in the tests)
    DEFAULT_LEASE_S, EvNeeds, IdTokenPolicy, LeaseNotYet, SeqLedger, StationCredentials, check_plan, lease,
    safe_default_profile, station_offline,
)
from site_cap import Cap, CapError, clip_to_headroom, default_profile_for_cap, shed  # noqa: E402

SUBPROTOCOL = "ocpp2.0.1"
HEARTBEAT_INTERVAL_S = 30
log = logging.getLogger("ottoq.csms")


def _now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def charge_plan_to_profile(plan: dict[str, Any], *, profile_id: int, transaction_id: str | None,
                           stack_level: int = 0, duration_s: int | None = None) -> datatypes.ChargingProfileType:
    """Map a contract ``directive.charge.plan`` onto an OCPP 2.0.1 ``ChargingProfile``, one to one (rule 7).

    ``charging_schedule.start_schedule`` -> ``startSchedule``, ``charging_rate_unit`` -> ``chargingRateUnit``,
    ``periods[].start_period_s`` -> ``chargingSchedulePeriod[].startPeriod``, ``limit`` -> ``limit``,
    ``number_phases`` -> ``numberPhases``; purpose ``TxProfile``, kind ``Absolute``. ``duration_s`` (a lease, see
    charging_policy.lease) becomes the schedule's ``duration``, after which the profile no longer applies.
    """
    sched = plan["charging_schedule"]
    periods = [
        datatypes.ChargingSchedulePeriodType(
            start_period=int(p["start_period_s"]),
            limit=float(p["limit"]),
            number_phases=int(p["number_phases"]) if p.get("number_phases") is not None else None,
        )
        for p in sched["periods"]
    ]
    if not periods or periods[0].start_period != 0:
        raise ValueError("a charging schedule starts with a period at 0 s")
    if any(b.start_period <= a.start_period for a, b in zip(periods, periods[1:])):
        raise ValueError("schedule periods must start in increasing order")
    return datatypes.ChargingProfileType(
        id=profile_id,
        stack_level=stack_level,
        charging_profile_purpose=enums.ChargingProfilePurposeEnumType.tx_profile,
        charging_profile_kind=enums.ChargingProfileKindEnumType.absolute,
        transaction_id=transaction_id,
        charging_schedule=[
            datatypes.ChargingScheduleType(
                id=profile_id,
                start_schedule=sched["start_schedule"],
                charging_rate_unit=enums.ChargingRateUnitEnumType(sched["charging_rate_unit"]),
                charging_schedule_period=periods,
                duration=int(duration_s) if duration_s is not None else None,
            )
        ],
    )


def default_profile_to_ocpp(profile: dict[str, Any]) -> datatypes.ChargingProfileType:
    """charging_policy.safe_default_profile (wire shape) -> the library's dataclass."""
    sched = profile["chargingSchedule"][0]
    return datatypes.ChargingProfileType(
        id=profile["id"],
        stack_level=profile["stackLevel"],
        charging_profile_purpose=enums.ChargingProfilePurposeEnumType(profile["chargingProfilePurpose"]),
        charging_profile_kind=enums.ChargingProfileKindEnumType(profile["chargingProfileKind"]),
        charging_schedule=[datatypes.ChargingScheduleType(
            id=sched["id"],
            start_schedule=sched.get("startSchedule"),   # set when the default steps with the utility's events
            charging_rate_unit=enums.ChargingRateUnitEnumType(sched["chargingRateUnit"]),
            charging_schedule_period=[datatypes.ChargingSchedulePeriodType(start_period=p["startPeriod"], limit=p["limit"])
                                      for p in sched["chargingSchedulePeriod"]],
        )],
    )


@dataclass
class StationState:
    """What the back end knows about one station, from the station's own messages."""
    station_id: str
    boot: dict[str, Any] | None = None
    connectors: dict[tuple[int, int], str] = field(default_factory=dict)   # (evse, connector) -> status
    transactions: dict[str, dict[str, Any]] = field(default_factory=dict)  # transaction id -> latest state
    last_seq_no: dict[str, int] = field(default_factory=dict)              # transaction id -> last seqNo seen
    last_heard: dt.datetime | None = None                                   # any frame from the station
    ev_needs: dict[int, EvNeeds] = field(default_factory=dict)             # evse id -> what the car last asked for
    leases: dict[int, dict[str, Any]] = field(default_factory=dict)        # evse id -> the plan in force and its end
    default_profile_status: str | None = None                              # the boot-time TxDefaultProfile's answer


class StationHandler(ChargePoint):
    """One connected station, as the back end sees it."""

    def __init__(self, station_id: str, connection: ServerConnection, csms: "CSMS"):
        super().__init__(station_id, connection)
        self.csms = csms
        self.state = csms.stations.setdefault(station_id, StationState(station_id))

    async def route_message(self, raw_msg):  # keep every inbound frame, as the bridge will store it
        self.csms._record(self.id, "cs_to_csms", raw_msg)
        self.state.last_heard = self.csms.clock()
        return await super().route_message(raw_msg)

    async def _send(self, message):  # and every outbound one
        self.csms._record(self.id, "csms_to_cs", message)
        await super()._send(message)

    @on(enums.Action.boot_notification)
    async def on_boot_notification(self, charging_station, reason, **kwargs):
        self.state.boot = {"charging_station": charging_station, "reason": reason}
        return call_result.BootNotification(current_time=_now_iso(), interval=HEARTBEAT_INTERVAL_S,
                                            status=enums.RegistrationStatusEnumType.accepted)

    @after(enums.Action.boot_notification)
    async def after_boot_notification(self, **kwargs):
        """The safe default goes on every station at every boot: a station that rebooted forgot nothing it should keep."""
        if self.csms.site_import_limit_w or self.csms.site_cap is not None:
            try:   # runs as its own task (the library's after-hook), so a failure is logged here or nowhere
                await self.csms.install_safe_default(self.id)
            except Exception as exc:  # noqa: BLE001
                self.state.default_profile_status = "Failed"
                log.error("station %s: safe default profile not installed: %s", self.id, exc)

    @on(enums.Action.heartbeat)
    async def on_heartbeat(self, **kwargs):
        return call_result.Heartbeat(current_time=_now_iso())

    @on(enums.Action.status_notification)
    async def on_status_notification(self, timestamp, connector_status, evse_id, connector_id, **kwargs):
        self.state.connectors[(evse_id, connector_id)] = connector_status
        return call_result.StatusNotification()

    @on(enums.Action.authorize)
    async def on_authorize(self, id_token, **kwargs):
        status = self.csms.tokens.decide(id_token, station_id=self.id)
        return call_result.Authorize(id_token_info=datatypes.IdTokenInfoType(status=enums.AuthorizationStatusEnumType(status)))

    @on(enums.Action.notify_ev_charging_needs)
    async def on_notify_ev_charging_needs(self, charging_needs, evse_id, **kwargs):
        """ISO 15118's departure time and energy request, relayed by the station (OCPP 2.0.1 use case K15)."""
        try:
            self.state.ev_needs[evse_id] = EvNeeds.from_payload(charging_needs, received_at=self.csms.clock())
        except (TypeError, ValueError):
            return call_result.NotifyEVChargingNeeds(status=enums.NotifyEVChargingNeedsStatusEnumType.rejected)
        # Accepted means a schedule follows: OTTO-Q's planner sends it as a SetChargingProfile, checked by check_needs.
        return call_result.NotifyEVChargingNeeds(status=enums.NotifyEVChargingNeedsStatusEnumType.accepted)

    @on(enums.Action.meter_values)
    async def on_meter_values(self, evse_id, meter_value, **kwargs):
        return call_result.MeterValues()

    @on(enums.Action.transaction_event)
    async def on_transaction_event(self, event_type, timestamp, trigger_reason, seq_no, transaction_info, **kwargs):
        tx_id = transaction_info["transaction_id"]
        ledger_key = f"{self.id}/{tx_id}"
        seen = self.csms.ledger.observe(ledger_key, seq_no, str(event_type), offline=bool(kwargs.get("offline")))
        if seen != "new":
            log.warning("station %s transaction %s: seqNo %s arrived %s", self.id, tx_id, seq_no, seen)
        if seen == "repeat":   # a resend after a lost answer: answer it again, count nothing twice
            return call_result.TransactionEvent()
        self.state.last_seq_no[tx_id] = max(seq_no, self.state.last_seq_no.get(tx_id, -1))
        if tx_id not in self.state.transactions and len(self.state.transactions) >= self.csms.keep_transactions:
            gone = next(iter(self.state.transactions))                          # the oldest goes
            self.state.transactions.pop(gone)
            self.state.last_seq_no = {k: v for k, v in self.state.last_seq_no.items() if k in self.state.transactions}
            self.csms.ledger.txs.pop(f"{self.id}/{gone}", None)
        tx = self.state.transactions.setdefault(tx_id, {"events": 0, "seq_nos": [], "first_event_type": event_type})
        tx.update(event_type=event_type, trigger_reason=trigger_reason, timestamp=timestamp,
                  charging_state=transaction_info.get("charging_state"),
                  stopped_reason=transaction_info.get("stopped_reason"))
        tx["events"] += 1
        tx["seq_nos"].append(seq_no)
        for mv in kwargs.get("meter_value") or []:
            for sv in mv.get("sampled_value", []):
                if sv.get("measurand", "Energy.Active.Import.Register") == "Energy.Active.Import.Register":
                    tx["energy_wh"] = sv["value"]
                elif sv.get("measurand") == "Power.Active.Import":
                    tx["power_w"] = sv["value"]
        evse_id = (kwargs.get("evse") or {}).get("id")
        if event_type == enums.TransactionEventEnumType.ended:
            self.csms.tokens.ended(tx_id)
            if evse_id is not None:
                self.state.leases.pop(evse_id, None)
        id_token = kwargs.get("id_token")
        if id_token:
            status = self.csms.tokens.decide(id_token, station_id=self.id, evse_id=evse_id)
            if status == "Accepted" and event_type != enums.TransactionEventEnumType.ended:
                self.csms.tokens.started(id_token, self.id, evse_id, tx_id)
            return call_result.TransactionEvent(
                id_token_info=datatypes.IdTokenInfoType(status=enums.AuthorizationStatusEnumType(status)))
        return call_result.TransactionEvent()


class CSMS:
    """The back end: the stations it holds, and everything it was told and said."""

    def __init__(self, log_frames: int | None = None, keep_transactions: int = 5000, *,
                 credentials: StationCredentials | None = None, tokens: IdTokenPolicy | None = None,
                 site_import_limit_w: float | None = None, evse_count: int | None = None,
                 lease_s: int | None = None, site_cap: Cap | None = None, clock=None):
        # a long-running back end keeps the last log_frames frames and keep_transactions transactions per station; the
        # bridge reports every frame's outcome upstream, so nothing is lost by forgetting here (None keeps all, for tests)
        self.stations: dict[str, StationState] = {}
        self.handlers: dict[str, StationHandler] = {}
        self.log: deque[dict[str, Any]] = deque(maxlen=log_frames)
        self.keep_transactions = keep_transactions
        self._next_profile_id = 1000          # plans; the boot-time default holds id 1
        self._server = None
        # Off until configured, so the twin's prototype runs as it did: no credentials = open mode (logged), no token
        # table = accept any token but a blocked one, no site limit = no default profile, lease_s=None = no lease
        # (a live site sets lease_s=DEFAULT_LEASE_S, 15 min).
        self.credentials = credentials or StationCredentials()
        self.tokens = tokens or IdTokenPolicy(open_mode=True)
        self.site_import_limit_w = site_import_limit_w
        self.evse_count = evse_count
        self.lease_s = lease_s
        # the utility's cap over time (site_cap.Cap, from grid/openadr3_ven.py); None = the fixed site_import_limit_w
        self.site_cap = site_cap
        self.last_clip: dict[str, Any] | None = None   # what clip_to_headroom said about the last plan sent
        self.ledger = SeqLedger()
        self.clock = clock or (lambda: dt.datetime.now(dt.timezone.utc))
        self.refused: list[dict[str, Any]] = []   # handshakes refused, with the reason, never the credential

    def _record(self, station_id: str, direction: str, raw: Any) -> None:
        self.log.append({"station_id": station_id, "direction": direction, "frame": raw if isinstance(raw, str) else str(raw),
                         "at": _now_iso()})

    def _authenticate(self, connection: ServerConnection, request: Request):
        """OCPP 2.0.1 security profile 1: Basic auth on the upgrade, user name = station id. None lets it through."""
        station_id = (request.path or "/").strip("/")
        ok, reason = self.credentials.check(station_id, request.headers.get("Authorization"))
        if ok:
            return None
        self.refused.append({"station_id": station_id, "reason": reason, "at": _now_iso()})
        response = connection.respond(HTTPStatus.UNAUTHORIZED, "station credentials required\n")
        response.headers["WWW-Authenticate"] = 'Basic realm="ottoq-csms", charset="UTF-8"'
        return response

    async def _on_connect(self, connection: ServerConnection) -> None:
        station_id = (connection.request.path or "/").strip("/")
        if not station_id or connection.subprotocol != SUBPROTOCOL:
            await connection.close(code=1002, reason="a station connects at /<station id> speaking ocpp2.0.1")
            return
        handler = StationHandler(station_id, connection, self)
        self.handlers[station_id] = handler
        try:
            await handler.start()
        except Exception:  # the station hung up; what it said is kept
            pass
        finally:
            if self.handlers.get(station_id) is handler:
                del self.handlers[station_id]

    async def start(self, host: str = "127.0.0.1", port: int = 0) -> int:
        if self.credentials.open_mode:
            log.warning("no station credentials configured: any station that knows the address may connect")
        self._server = await serve(self._on_connect, host, port, subprotocols=[SUBPROTOCOL],
                                   process_request=self._authenticate)
        return self._server.sockets[0].getsockname()[1]

    async def stop(self) -> None:
        if self._server is not None:
            self._server.close()
            await self._server.wait_closed()

    async def set_charging_profile(self, station_id: str, evse_id: int, plan: dict[str, Any],
                                   transaction_id: str | None) -> str:
        """Send OTTO-Q's charge plan to a station as a SetChargingProfile; return the station's status."""
        duration_s, sched = None, plan["charging_schedule"]
        if self.lease_s:
            try:
                sched = lease(plan, now=self.clock(), lease_s=self.lease_s)
            except LeaseNotYet:
                return "Held"   # starts after its lease would end; the planner sends it again nearer its start
            duration_s = sched["duration_s"]
        self.last_clip = None
        if self.site_cap is not None:   # the plan gets what the cap leaves after the plans on every other plug
            others = [l["schedule"] for sid, st in self.stations.items() for e, l in st.leases.items()
                      if (sid, e) != (station_id, evse_id)]
            try:
                sched, self.last_clip = clip_to_headroom(sched, self.site_cap, others)
            except CapError as exc:
                log.warning("plan for %s/%s held: %s", station_id, evse_id, exc)
                return "Held"
        profile = charge_plan_to_profile({**plan, "charging_schedule": sched}, profile_id=self._next_profile_id,
                                         transaction_id=transaction_id, duration_s=duration_s)
        self._next_profile_id += 1
        result = await self.handlers[station_id].call(call.SetChargingProfile(evse_id=evse_id, charging_profile=profile))
        if result.status == "Accepted":
            self.stations[station_id].leases[evse_id] = {"plan": plan, "schedule": sched,
                                                         "lease_ends_at": sched.get("lease_ends_at"),
                                                         "transaction_id": transaction_id, "cap": self.last_clip}
        return result.status

    async def apply_site_cap(self, cap: Cap) -> dict[str, Any]:
        """The utility's cap changed: every station's safe default steps with it, and plans in force that now add up
        past it are cut in proportion and sent again with the same lease end. Returns each station's answer."""
        self.site_cap = cap
        defaults = {}
        for station_id in list(self.handlers):
            try:
                defaults[station_id] = await self.install_safe_default(station_id)
            except Exception as exc:  # noqa: BLE001 - one station's failure must not stop the others
                defaults[station_id] = "Failed"
                log.error("station %s: safe default not updated for the new cap: %s", station_id, exc)
        leased = {(sid, e): l["schedule"] for sid, st in self.stations.items() for e, l in st.leases.items()}
        resent: dict[str, str] = {}
        for (sid, evse_id), sched in shed(cap, leased).items():
            lease_entry = self.stations[sid].leases[evse_id]
            key = f"{sid}/{evse_id}"
            if sid not in self.handlers:
                resent[key] = "Offline"   # its lease runs out on its own and it falls back to the new default
                continue
            profile = charge_plan_to_profile({**lease_entry["plan"], "charging_schedule": sched},
                                             profile_id=self._next_profile_id,
                                             transaction_id=lease_entry.get("transaction_id"),
                                             duration_s=sched.get("duration_s"))
            self._next_profile_id += 1
            try:
                result = await self.handlers[sid].call(call.SetChargingProfile(evse_id=evse_id, charging_profile=profile))
                resent[key] = result.status
            except Exception as exc:  # noqa: BLE001
                resent[key] = "Failed"
                log.error("station %s evse %s: cut plan not sent: %s", sid, evse_id, exc)
                continue
            if result.status == "Accepted":
                lease_entry["schedule"] = sched
            else:
                log.warning("station %s evse %s refused the cut plan (%s)", sid, evse_id, result.status)
        return {"defaults": defaults, "resent": resent}

    async def install_safe_default(self, station_id: str) -> str:
        """Send the TxDefaultProfile (EVSE 0 = every EVSE on the station) at the site-safe per-EVSE share."""
        evse_count = self.evse_count or max(1, len(self.stations))
        if self.site_cap is not None:
            profile = default_profile_for_cap(self.site_cap, evse_count, now=self.clock())
        else:
            profile = safe_default_profile(self.site_import_limit_w, evse_count)
        result = await self.handlers[station_id].call(
            call.SetChargingProfile(evse_id=0, charging_profile=default_profile_to_ocpp(profile)))
        self.stations[station_id].default_profile_status = result.status
        if result.status != "Accepted":
            log.warning("station %s refused the safe default profile (%s)", station_id, result.status)
        return result.status

    def check_needs(self, station_id: str, evse_id: int, plan: dict[str, Any], station_max_w: float) -> dict[str, Any]:
        """Does this plan get the car on (station, evse) what it asked for over ISO 15118? See charging_policy.check_plan."""
        needs = self.stations[station_id].ev_needs.get(evse_id)
        if needs is None:
            return {"verdict": "unknown", "reason": "the car has sent no charging needs"}
        return check_plan(plan["charging_schedule"], needs, station_max_w=station_max_w, now=self.clock())

    def health(self, heartbeat_s: int = HEARTBEAT_INTERVAL_S) -> dict[str, Any]:
        """Per station: offline or not, whether its safe default is on, and transactions not yet billable."""
        now = self.clock()
        out = {}
        for sid, st in self.stations.items():
            unsettled = [tx for tx in st.transactions if not self.ledger.report(f"{sid}/{tx}")["settleable"]]
            out[sid] = {"offline": station_offline(st.last_heard, now=now, heartbeat_s=heartbeat_s),
                        "safe_default": st.default_profile_status, "unsettled_transactions": unsettled,
                        "leases": {e: l.get("lease_ends_at") for e, l in st.leases.items()}}
        return out

    def message_types(self) -> list[tuple[str, str]]:
        """(direction, action) for every CALL frame in the log, the shape ottoq_ocpp_messages keeps."""
        import json
        out = []
        for row in self.log:
            msg = json.loads(row["frame"])
            if msg[0] == 2:  # CALL
                out.append((row["direction"], msg[2]))
        return out


async def main(host: str = "0.0.0.0", port: int = 9000) -> None:  # pragma: no cover - the service entry point
    logging.basicConfig(level=logging.INFO)
    csms = CSMS()
    bound = await csms.start(host, port)
    log.info("OTTO-Q CSMS listening on ws://%s:%s/<station id> (%s)", host, bound, SUBPROTOCOL)
    await asyncio.Future()


if __name__ == "__main__":  # pragma: no cover
    asyncio.run(main())

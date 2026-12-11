"""What the charger back end decides, kept apart from the wire so it can be tested without the ``ocpp`` library.

The prototype CSMS (csms_server.py) answered every station and every token "Accepted", warned and carried on when a
transaction's numbering broke, pushed charge plans with no end, and never heard what the car needs. A depot of
driverless vehicles cannot run that way: there is no driver to notice a car left at 0 kW, no attendant to tap a card,
and a dropped link to the back end must leave every charger in a state that is safe for the site's electrical service.
This module is the four decisions that close those gaps. csms_server.py calls them; nothing here does I/O.

1. **Who may connect** (``StationCredentials``). OCPP 2.0.1 security profile 1: each station presents HTTP Basic auth on
   the WebSocket upgrade, user name = its station id, and the back end keeps only a salted PBKDF2 hash of each password,
   compared in constant time. With no credentials configured the back end runs in the twin's open mode and says so;
   ``StationCredentials.require()`` makes a missing table a hard error for a deployment that must not be open.
   Profiles 2 and 3 (TLS with a server certificate, then client certificates) are terminated in front of the back end
   and are not built here.

2. **Which vehicle may charge** (``IdTokenPolicy``). An autonomous vehicle has no RFID card: it identifies itself by its
   ISO 15118 contract id (idToken type ``eMAID``) or, before Plug & Charge, by the charger seeing its MAC address
   (``MacAddress``, the "Autocharge" practice). The policy accepts a token only if the fleet registered it, refuses a
   blocked one, and answers ``ConcurrentTx`` when the same vehicle already holds a running transaction on another EVSE,
   which on a depot floor means one car's identity on two plugs: a cloned token or a mis-docked robot.

3. **What the station does if the back end goes quiet** (``safe_default_profile`` + ``lease``). Every station gets a
   ``TxDefaultProfile`` at boot: the per-EVSE share of the site's import limit, the level that is safe when every plug
   draws at once. Every charge plan is sent as a ``TxProfile`` whose schedule carries a ``duration`` (the lease, default
   15 min) so it stops applying on its own. While the back end is healthy it renews the lease well before it runs out;
   if the link drops, the plan expires and the station falls back to the default. OCPP 2.0.1 defines TxDefaultProfile
   as the always-valid default a TxProfile overrides; that a station returns to it when a TxProfile's duration ends is
   the reading this design depends on, and it has to be confirmed per charger model before a live site relies on it.

4. **Whether a transaction's record is whole** (``SeqLedger``). Every TransactionEvent of one transaction carries a
   ``seqNo`` counting up from 0; a station that was offline sends its queued events late, flagged ``offline``. The
   ledger takes a repeat as a harmless resend, records a gap, and declares a transaction ``settleable`` only once it has
   ended and every number from 0 to the last is present. Energy is billed and reconciled from settleable transactions
   only: the prototype kept a warning in a log and counted the energy anyway.

5. **Whether the plan gets the car what it asked for** (``EvNeeds`` + ``check_plan``). Over ISO 15118 the car reports
   its departure time and the energy it needs; OCPP 2.0.1 relays that as ``NotifyEVChargingNeeds``. ``check_plan``
   integrates a charge plan, clipped by the car's and the station's maximum, up to departure and returns the shortfall,
   so the planner learns at plug-in, not at departure, that a vehicle will leave short.

Every rule here holds the twin to the depot's fast chargers: the twin depot's active chargers are 30 ABB Terra HP 350
at 350 kW (ottoq_ocpp_chargers, read 2026-12-11; the 15 ChargePoint CT4000 rows are decommissioned).
"""
from __future__ import annotations

import base64
import binascii
import datetime as dt
import hashlib
import hmac
import os
from dataclasses import dataclass, field
from typing import Any, Iterable, Mapping

# ---------------------------------------------------------------------------------------------------------------------
# 1. Who may connect
# ---------------------------------------------------------------------------------------------------------------------
PBKDF2_ITERATIONS = 200_000
MIN_PASSWORD_LENGTH = 16   # OCPP 2.0.1 BasicAuthPassword is 16 to 40 characters


def hash_password(password: str, *, salt: bytes | None = None, iterations: int = PBKDF2_ITERATIONS) -> str:
    """``pbkdf2_sha256$<iterations>$<salt b64>$<hash b64>``: what the back end stores for one station."""
    if len(password) < MIN_PASSWORD_LENGTH:
        raise ValueError(f"a station password has at least {MIN_PASSWORD_LENGTH} characters")
    salt = salt if salt is not None else os.urandom(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, iterations)
    return f"pbkdf2_sha256${iterations}${base64.b64encode(salt).decode()}${base64.b64encode(dk).decode()}"


def _verify(password: str, stored: str) -> bool:
    try:
        algo, iters, salt_b64, dk_b64 = stored.split("$")
        if algo != "pbkdf2_sha256":
            return False
        salt, want = base64.b64decode(salt_b64), base64.b64decode(dk_b64)
        got = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, int(iters))
    except (ValueError, binascii.Error):
        return False
    return hmac.compare_digest(got, want)


def parse_basic_auth(header: str | None) -> tuple[str, str] | None:
    """``Authorization: Basic base64(user:password)`` -> (user, password), or None for anything else."""
    if not header or not header[:6].lower() == "basic ":
        return None
    try:
        raw = base64.b64decode(header[6:].strip(), validate=True).decode("utf-8")
    except (binascii.Error, UnicodeDecodeError):
        return None
    user, sep, password = raw.partition(":")
    return (user, password) if sep else None


@dataclass
class StationCredentials:
    """station id -> stored hash. Empty means the twin's open mode, which ``require()`` refuses."""
    hashes: dict[str, str] = field(default_factory=dict)

    @property
    def open_mode(self) -> bool:
        return not self.hashes

    def require(self) -> "StationCredentials":
        if self.open_mode:
            raise RuntimeError("no station credentials configured: this back end would accept any station")
        return self

    def check(self, station_id: str, authorization: str | None) -> tuple[bool, str]:
        """(allowed, reason). The reason is a closed vocabulary and never echoes what was presented."""
        if self.open_mode:
            return True, "open_mode"
        creds = parse_basic_auth(authorization)
        stored = self.hashes.get(station_id)
        # Always run one hash, so an unknown station id costs the same as a wrong password.
        ok = _verify(creds[1] if creds else "", stored or _DUMMY_HASH)
        if creds is None:
            return False, "no_credentials"
        if stored is None:
            return False, "unknown_station"
        if creds[0] != station_id:
            return False, "user_is_not_station"
        return (True, "ok") if ok else (False, "wrong_password")


_DUMMY_HASH = hash_password("x" * MIN_PASSWORD_LENGTH, salt=b"\x00" * 16)


# ---------------------------------------------------------------------------------------------------------------------
# 2. Which vehicle may charge
# ---------------------------------------------------------------------------------------------------------------------
FLEET_TOKEN_TYPES = frozenset({"eMAID", "MacAddress", "Central", "ISO14443", "Local"})


def _get(d: Mapping[str, Any] | None, *keys: str, default: Any = None) -> Any:
    """Read the first present key: the ocpp library hands payloads in snake_case, the wire in camelCase."""
    if not d:
        return default
    for k in keys:
        if k in d and d[k] is not None:
            return d[k]
    return default


@dataclass
class IdTokenPolicy:
    """The fleet's registered tokens, its blocked ones, and which token holds which running transaction."""
    registered: dict[tuple[str, str], str] = field(default_factory=dict)   # (type, token) -> vehicle id
    blocked: set[tuple[str, str]] = field(default_factory=set)
    open_mode: bool = False                                                 # the twin: accept, but say so
    active: dict[tuple[str, str], tuple[str, int, str]] = field(default_factory=dict)  # token -> (station, evse, tx)

    @staticmethod
    def key(id_token: Mapping[str, Any]) -> tuple[str, str]:
        return (str(_get(id_token, "type", default="")), str(_get(id_token, "id_token", "idToken", default="")))

    def decide(self, id_token: Mapping[str, Any], *, station_id: str | None = None, evse_id: int | None = None) -> str:
        """An OCPP 2.0.1 AuthorizationStatusEnumType value."""
        k = self.key(id_token)
        if k[0] == "NoAuthorization":
            return "Accepted" if self.open_mode else "Invalid"
        if k in self.blocked:
            return "Blocked"
        if not self.open_mode and k not in self.registered:
            return "Unknown"
        holder = self.active.get(k)
        if holder is not None and (holder[0], holder[1]) != (station_id, evse_id) and station_id is not None:
            return "ConcurrentTx"
        return "Accepted"

    def started(self, id_token: Mapping[str, Any], station_id: str, evse_id: int, transaction_id: str) -> None:
        self.active[self.key(id_token)] = (station_id, evse_id, transaction_id)

    def ended(self, transaction_id: str) -> None:
        self.active = {k: v for k, v in self.active.items() if v[2] != transaction_id}


# ---------------------------------------------------------------------------------------------------------------------
# 3. What the station does if the back end goes quiet
# ---------------------------------------------------------------------------------------------------------------------
DEFAULT_LEASE_S = 15 * 60
RENEW_FRACTION = 0.5          # renew when half the lease is gone, so one missed renewal still leaves time
DEFAULT_PROFILE_ID = 1        # the boot-time TxDefaultProfile; plans use ids from 1000 up
OFFLINE_AFTER_HEARTBEATS = 2.5


def safe_default_profile(site_import_limit_w: float, evse_count: int, *, profile_id: int = DEFAULT_PROFILE_ID,
                         floor_w: float = 0.0) -> dict[str, Any]:
    """The TxDefaultProfile a station holds from boot: the per-EVSE share of the site limit, in force at any time.

    Kind ``Relative`` so it starts with every transaction and needs no clock. ``floor_w`` > 0 keeps every car creeping
    when the share would round to nothing; 0 stops charging, which is what a site at its limit needs.
    """
    if site_import_limit_w <= 0 or evse_count <= 0:
        raise ValueError("a safe default needs a positive site limit and at least one EVSE")
    share = max(floor_w, site_import_limit_w / evse_count)
    return {
        "id": profile_id,
        "stackLevel": 0,
        "chargingProfilePurpose": "TxDefaultProfile",
        "chargingProfileKind": "Relative",
        "chargingSchedule": [{
            "id": profile_id,
            "chargingRateUnit": "W",
            "chargingSchedulePeriod": [{"startPeriod": 0, "limit": round(share, 1)}],
        }],
    }


class LeaseNotYet(ValueError):
    """The plan starts after the lease would end; the back end holds it and sends it nearer its start."""


def lease(plan: Mapping[str, Any], *, now: dt.datetime, lease_s: int = DEFAULT_LEASE_S) -> dict[str, Any]:
    """Bound a contract ``directive.charge.plan`` so it stops applying ``lease_s`` after ``now``.

    Returns the plan's schedule with ``duration_s`` set and the periods after the end dropped. The schedule starts at
    ``start_schedule``; a plan that starts later than ``now`` keeps its start and its lease runs from ``now``. The end is
    the sooner of ``now + lease_s`` and the directive's own ``expires_at``.
    """
    if lease_s <= 0:
        raise ValueError("a lease is positive")
    sched = plan["charging_schedule"]
    start = _parse_ts(sched["start_schedule"])
    end = now + dt.timedelta(seconds=lease_s)
    if plan.get("expires_at"):                       # a directive never outlives its own expiry (contract 0.1)
        end = min(end, _parse_ts(plan["expires_at"]))
    duration = int((end - start).total_seconds())
    if duration <= 0:
        raise LeaseNotYet("this plan starts after its lease would end: send it closer to its start")
    periods = [p for p in sched["periods"] if int(p["start_period_s"]) < duration]
    if not periods:
        raise ValueError("no period of this plan starts inside its lease")
    return {**sched, "periods": periods, "duration_s": duration, "lease_ends_at": _iso(end)}


def needs_renewal(lease_ends_at: str, *, now: dt.datetime, lease_s: int = DEFAULT_LEASE_S) -> bool:
    return (_parse_ts(lease_ends_at) - now).total_seconds() <= lease_s * (1 - RENEW_FRACTION)


def station_offline(last_heard: dt.datetime | None, *, now: dt.datetime, heartbeat_s: int) -> bool:
    """Silent for longer than 2.5 heartbeats: the station is treated as offline and gets no new plan until it returns."""
    return last_heard is None or (now - last_heard).total_seconds() > heartbeat_s * OFFLINE_AFTER_HEARTBEATS


# ---------------------------------------------------------------------------------------------------------------------
# 4. Whether a transaction's record is whole
# ---------------------------------------------------------------------------------------------------------------------
@dataclass
class TxRecord:
    seq_nos: set[int] = field(default_factory=set)
    ended: bool = False
    repeats: int = 0
    out_of_order: int = 0
    offline_events: int = 0
    last_seq: int = -1

    @property
    def missing(self) -> list[int]:
        top = max(self.seq_nos, default=-1)
        return [n for n in range(top + 1) if n not in self.seq_nos]

    @property
    def settleable(self) -> bool:
        return self.ended and not self.missing and 0 in self.seq_nos


@dataclass
class SeqLedger:
    """Per transaction: which seqNos arrived, and whether the record can be billed."""
    txs: dict[str, TxRecord] = field(default_factory=dict)

    def observe(self, transaction_id: str, seq_no: int, event_type: str, *, offline: bool = False) -> str:
        """Record one TransactionEvent; return ``new``, ``repeat`` or ``late`` (arrived after a higher number)."""
        if seq_no < 0:
            raise ValueError("seqNo counts up from 0")
        rec = self.txs.setdefault(transaction_id, TxRecord())
        if offline:
            rec.offline_events += 1
        if seq_no in rec.seq_nos:
            rec.repeats += 1
            return "repeat"
        verdict = "late" if seq_no < rec.last_seq else "new"
        if verdict == "late":
            rec.out_of_order += 1
        rec.seq_nos.add(seq_no)
        rec.last_seq = max(rec.last_seq, seq_no)
        if event_type == "Ended":
            rec.ended = True
        return verdict

    def report(self, transaction_id: str) -> dict[str, Any]:
        rec = self.txs.get(transaction_id)
        if rec is None:
            return {"known": False, "settleable": False}
        return {"known": True, "settleable": rec.settleable, "ended": rec.ended, "missing": rec.missing,
                "repeats": rec.repeats, "out_of_order": rec.out_of_order, "offline_events": rec.offline_events,
                "events": len(rec.seq_nos)}

    def forget(self, keep: Iterable[str]) -> None:
        keep = set(keep)
        self.txs = {k: v for k, v in self.txs.items() if k in keep}


# ---------------------------------------------------------------------------------------------------------------------
# 5. Whether the plan gets the car what it asked for
# ---------------------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class EvNeeds:
    """What the car said over ISO 15118, as OCPP 2.0.1 NotifyEVChargingNeeds relays it."""
    energy_transfer: str
    departure_time: dt.datetime | None
    energy_wh: float | None          # DC energyAmount, or AC energyAmount
    ev_max_power_w: float | None     # DC evMaxPower, or AC evMaxCurrent x evMaxVoltage (single phase, a lower bound)
    state_of_charge_pct: float | None
    received_at: dt.datetime

    @classmethod
    def from_payload(cls, charging_needs: Mapping[str, Any], *, received_at: dt.datetime) -> "EvNeeds":
        mode = str(_get(charging_needs, "requested_energy_transfer", "requestedEnergyTransfer", default=""))
        dep = _get(charging_needs, "departure_time", "departureTime")
        dc = _get(charging_needs, "dc_charging_parameters", "dcChargingParameters")
        ac = _get(charging_needs, "ac_charging_parameters", "acChargingParameters")
        energy = power = soc = None
        if dc:
            energy = _get(dc, "energy_amount", "energyAmount")
            power = _get(dc, "ev_max_power", "evMaxPower")
            if power is None and _get(dc, "ev_max_current", "evMaxCurrent") and _get(dc, "ev_max_voltage", "evMaxVoltage"):
                power = float(_get(dc, "ev_max_current", "evMaxCurrent")) * float(_get(dc, "ev_max_voltage", "evMaxVoltage"))
            soc = _get(dc, "state_of_charge", "stateOfCharge")
        elif ac:
            energy = _get(ac, "energy_amount", "energyAmount")
            cur, volt = _get(ac, "ev_max_current", "evMaxCurrent"), _get(ac, "ev_max_voltage", "evMaxVoltage")
            power = float(cur) * float(volt) if cur and volt else None
        return cls(energy_transfer=mode, departure_time=_parse_ts(dep) if dep else None,
                   energy_wh=float(energy) if energy is not None else None,
                   ev_max_power_w=float(power) if power is not None else None,
                   state_of_charge_pct=float(soc) if soc is not None else None, received_at=received_at)


def check_plan(plan_schedule: Mapping[str, Any], needs: EvNeeds, *, station_max_w: float,
               now: dt.datetime | None = None) -> dict[str, Any]:
    """Energy the plan delivers from ``now`` to departure, clipped by car and station, against what the car asked.

    The schedule is a contract plan's ``charging_schedule`` (W), optionally leased (``duration_s``). Past its last
    period's start a schedule holds its last limit until ``duration_s`` ends, and nothing is assumed after that (the
    station is then on its safe default, which this check does not count on).
    """
    now = now or needs.received_at
    if needs.departure_time is None or needs.energy_wh is None:
        return {"verdict": "unknown", "reason": "the car gave no departure time or energy amount"}
    if str(plan_schedule.get("charging_rate_unit", "W")) != "W":
        return {"verdict": "unknown", "reason": "only watt schedules are checked"}
    start = _parse_ts(plan_schedule["start_schedule"])
    periods = sorted(((int(p["start_period_s"]), float(p["limit"])) for p in plan_schedule["periods"]))
    horizon_end = start + dt.timedelta(seconds=plan_schedule["duration_s"]) if plan_schedule.get("duration_s") else None
    cap = min(x for x in (station_max_w, needs.ev_max_power_w) if x is not None)
    window_end = min(t for t in (needs.departure_time, horizon_end) if t is not None)
    wh = 0.0
    for i, (s, limit) in enumerate(periods):
        a = start + dt.timedelta(seconds=s)
        b = start + dt.timedelta(seconds=periods[i + 1][0]) if i + 1 < len(periods) else window_end
        a, b = max(a, now), min(b, window_end)
        if b > a:
            wh += min(limit, cap) * (b - a).total_seconds() / 3600.0
    shortfall = max(0.0, needs.energy_wh - wh)
    return {
        "verdict": "meets" if shortfall == 0 else "short",
        "delivered_wh": round(wh, 1),
        "requested_wh": needs.energy_wh,
        "shortfall_wh": round(shortfall, 1),
        "counted_until": _iso(window_end),
        "limited_by_lease": horizon_end is not None and horizon_end < needs.departure_time,
    }


# ---------------------------------------------------------------------------------------------------------------------
def _parse_ts(s: str) -> dt.datetime:
    t = dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    if t.tzinfo is None:
        raise ValueError(f"a timestamp carries its offset: {s}")
    return t


def _iso(t: dt.datetime) -> str:
    return t.astimezone(dt.timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")

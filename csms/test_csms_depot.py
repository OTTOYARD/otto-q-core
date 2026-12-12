"""The charger back end's depot rules, end to end over a real WebSocket on 127.0.0.1 (CI's pytest step).

test_charging_policy.py proves the decisions alone; this proves the back end applies them on the wire, with every frame
checked against the OCPP 2.0.1 schemas by the ``ocpp`` library on both sides:
  1. a station connects only with its own password (security profile 1), and a refusal is recorded without the password;
  2. a vehicle charges only on a registered ISO 15118 contract id, and the same id cannot start on a second plug;
  3. a station holds the site-safe default from boot, and when OTTO-Q's plan lease runs out with no renewal, the
     station falls back to that default by itself (the back end went quiet, the site stays inside its service);
  4. the car's ISO 15118 departure time and energy request reach the planner, which learns at plug-in if it will leave
     short;
  5. a resent TransactionEvent is answered and counted once, and the transaction is billable only once whole.
The twin depot's chargers are 350 kW fast chargers (30 ABB Terra HP 350 active, read 2026-12-11); so are these.
"""
import asyncio
import datetime as dt
import json
import os
import sys

import pytest
from websockets.exceptions import InvalidStatus

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from charging_policy import IdTokenPolicy, StationCredentials, hash_password  # noqa: E402
from csms_server import CSMS  # noqa: E402
from station_sim import open_station  # noqa: E402

ROOT = os.path.dirname(HERE)
PLAN = json.load(open(os.path.join(ROOT, "contract", "examples", "valid", "directive.charge.plan.json")))["data"]
OPEN_PLAN = {**PLAN, "expires_at": None}   # the example directive expires at 14:31; these sessions run longer
T0 = dt.datetime(2026, 10, 9, 14, 27, tzinfo=dt.timezone.utc)
PW = "fake-station-password-0123"
EMAID = "US-OTY-C12345678-9"
DC = dict(model="Terra HP 350", vendor="ABB (twin)", max_w=350000)


class Clock:
    def __init__(self, t):
        self.t = t

    def __call__(self):
        return self.t


async def _until(pred, what):
    for _ in range(200):
        if pred():
            return
        await asyncio.sleep(0.01)
    raise AssertionError(f"timed out waiting for {what}")


def run(coro):
    return asyncio.run(coro)


# 1 ----------------------------------------------------------------------------------------------------------------------
def test_a_station_connects_only_with_its_own_password():
    async def go():
        csms = CSMS(credentials=StationCredentials({"NASH-DC-04": hash_password(PW)}))
        port = await csms.start("127.0.0.1", 0)
        url = f"ws://127.0.0.1:{port}"
        loops = []
        try:
            st, loop = await open_station(url, "NASH-DC-04", password=PW, **DC)
            loops.append(loop)
            assert await st.boot(T0) == "Accepted"
            for sid, pw, reason in [("NASH-DC-04", PW + "x", "wrong_password"), ("NASH-DC-04", None, "no_credentials"),
                                    ("NASH-DC-99", PW, "unknown_station")]:
                with pytest.raises(InvalidStatus) as e:
                    await open_station(url, sid, password=pw, **DC)
                assert e.value.response.status_code == 401
                assert csms.refused[-1]["reason"] == reason and csms.refused[-1]["station_id"] == sid
            assert all(PW not in json.dumps(r) for r in csms.refused)
            assert "NASH-DC-99" not in csms.stations
        finally:
            for t in loops:
                t.cancel()
            await csms.stop()
    run(go())


# 2 ----------------------------------------------------------------------------------------------------------------------
def test_only_a_registered_contract_id_charges_and_only_on_one_plug():
    async def go():
        csms = CSMS(tokens=IdTokenPolicy(registered={("eMAID", EMAID): "SIMA-0001"}))
        port = await csms.start("127.0.0.1", 0)
        url = f"ws://127.0.0.1:{port}"
        a, la = await open_station(url, "NASH-DC-04", **DC)
        b, lb = await open_station(url, "NASH-DC-05", **DC)
        try:
            await a.boot(T0)
            await b.boot(T0)
            assert await a.start_transaction(T0, 1, "tx-a", EMAID, 250000, token_type="eMAID") == "Accepted"
            assert await b.start_transaction(T0, 1, "tx-b", EMAID, 250000, token_type="eMAID") == "ConcurrentTx"
            assert await b.authorize("US-XXX-C00000000-0", "eMAID") == "Unknown"
            await a.stop_transaction(T0 + dt.timedelta(minutes=5), 1)
            await b.stop_transaction(T0 + dt.timedelta(minutes=5), 1)
            assert await b.start_transaction(T0 + dt.timedelta(minutes=6), 1, "tx-b2", EMAID, 250000,
                                             token_type="eMAID") == "Accepted", "free again once the first ended"
        finally:
            la.cancel()
            lb.cancel()
            await csms.stop()
    run(go())


# 3 ----------------------------------------------------------------------------------------------------------------------
def test_when_the_lease_runs_out_the_station_falls_back_to_the_site_safe_default():
    async def go():
        clock = Clock(T0)
        csms = CSMS(site_import_limit_w=2_400_000, evse_count=30, lease_s=900, clock=clock)
        port = await csms.start("127.0.0.1", 0)
        st, loop = await open_station(f"ws://127.0.0.1:{port}", "NASH-DC-04", **DC)
        try:
            await st.boot(T0)
            await _until(lambda: csms.stations["NASH-DC-04"].default_profile_status, "the safe default")
            assert csms.stations["NASH-DC-04"].default_profile_status == "Accepted"
            assert st.default_profiles[0]["charging_schedule"][0]["charging_schedule_period"][0]["limit"] == 80000
            await st.start_transaction(T0, 1, "tx-1", "SIMA-0001", vehicle_max_w=250000)
            await _until(lambda: "NASH-DC-04" in csms.handlers, "the handler")
            assert await csms.set_charging_profile("NASH-DC-04", 1, OPEN_PLAN, "tx-1") == "Accepted"
            assert csms.stations["NASH-DC-04"].leases[1]["lease_ends_at"] == "2026-10-09T14:42:00Z"
            # the back end then says nothing more: no renewal. Each reading is the power since the previous one.
            powers = [await st.meter(T0 + dt.timedelta(minutes=m), 1) for m in (10, 20, 25)]
            assert powers == [150000, 150000, 80000], "after 14:42 the station is on the 2.4 MW / 30 share"
            clock.t = T0 + dt.timedelta(minutes=1)      # the station's last frame was stamped at T0
            assert csms.health()["NASH-DC-04"]["offline"] is False
            clock.t = T0 + dt.timedelta(minutes=30)
            assert csms.health()["NASH-DC-04"]["offline"] is True, "silent past 2.5 heartbeats"
        finally:
            loop.cancel()
            await csms.stop()
    run(go())


def test_a_plan_that_starts_after_its_lease_is_held_not_sent():
    async def go():
        csms = CSMS(lease_s=900, clock=Clock(T0 - dt.timedelta(minutes=30)))
        port = await csms.start("127.0.0.1", 0)
        st, loop = await open_station(f"ws://127.0.0.1:{port}", "NASH-DC-04", **DC)
        try:
            await st.boot(T0)
            await st.start_transaction(T0, 1, "tx-1", "SIMA-0001", vehicle_max_w=250000)
            await _until(lambda: "NASH-DC-04" in csms.handlers, "the handler")
            assert await csms.set_charging_profile("NASH-DC-04", 1, OPEN_PLAN, "tx-1") == "Held"
            assert ("csms_to_cs", "SetChargingProfile") not in csms.message_types()
        finally:
            loop.cancel()
            await csms.stop()
    run(go())


# 4 ----------------------------------------------------------------------------------------------------------------------
def test_the_cars_iso_15118_needs_reach_the_planner():
    async def go():
        csms = CSMS(clock=Clock(T0))
        port = await csms.start("127.0.0.1", 0)
        st, loop = await open_station(f"ws://127.0.0.1:{port}", "NASH-DC-04", **DC)
        try:
            await st.boot(T0)
            await st.start_transaction(T0, 1, "tx-1", "SIMA-0001", vehicle_max_w=250000)
            assert await st.notify_needs(1, departure=T0 + dt.timedelta(hours=2), energy_wh=60000,
                                         ev_max_power_w=250000, soc_pct=35) == "Accepted"
            needs = csms.stations["NASH-DC-04"].ev_needs[1]
            assert needs.energy_wh == 60000 and needs.departure_time == T0 + dt.timedelta(hours=2)
            assert csms.check_needs("NASH-DC-04", 1, OPEN_PLAN, 350000)["verdict"] == "meets"
            await st.notify_needs(1, departure=T0 + dt.timedelta(minutes=30), energy_wh=100000,
                                  ev_max_power_w=250000, soc_pct=35)
            r = csms.check_needs("NASH-DC-04", 1, OPEN_PLAN, 350000)
            # 150 kW for 25 min + 50 kW for 5 min = 66.7 kWh of the 100 kWh asked
            assert r["verdict"] == "short" and r["shortfall_wh"] == pytest.approx(33333.3, abs=0.1)
            assert csms.check_needs("NASH-DC-04", 2, OPEN_PLAN, 350000)["verdict"] == "unknown"
            assert ("cs_to_csms", "NotifyEVChargingNeeds") in csms.message_types()
        finally:
            loop.cancel()
            await csms.stop()
    run(go())


# 5 ----------------------------------------------------------------------------------------------------------------------
def test_a_resent_event_counts_once_and_a_whole_transaction_is_billable():
    async def go():
        csms = CSMS()
        port = await csms.start("127.0.0.1", 0)
        st, loop = await open_station(f"ws://127.0.0.1:{port}", "NASH-DC-04", **DC)
        try:
            await st.boot(T0)
            await st.start_transaction(T0, 1, "tx-1", "SIMA-0001", vehicle_max_w=250000)
            await st.meter(T0 + dt.timedelta(minutes=5), 1)
            assert csms.health()["NASH-DC-04"]["unsettled_transactions"] == ["tx-1"]
            await st.resend_last_event(1, T0 + dt.timedelta(minutes=5))
            await st.stop_transaction(T0 + dt.timedelta(minutes=10), 1)
            rep = csms.ledger.report("NASH-DC-04/tx-1")
            assert rep["settleable"] and rep["repeats"] == 1 and rep["events"] == 3
            assert csms.stations["NASH-DC-04"].transactions["tx-1"]["events"] == 3
            assert csms.health()["NASH-DC-04"]["unsettled_transactions"] == []
        finally:
            loop.cancel()
            await csms.stop()
    run(go())

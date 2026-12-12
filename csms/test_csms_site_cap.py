"""The utility's cap reaching real stations, over a real WebSocket on 127.0.0.1 (CI's pytest step).

test_site_cap.py proves the decisions alone; this proves the back end applies them on the wire. A small site: two
350 kW fast chargers behind a 500 kW service (test figures, not the depot's). The utility's events go through the real
OpenADR 3 client (grid/openadr3_ven.py), and its timeline is what the back end is given.
  1. the safe default each station holds steps down when the event starts, with no word from the back end at the time;
  2. a second plan gets only what the first one leaves under the cap;
  3. an event that arrives after plans were sent cuts both plans in proportion, and the stations draw the cut power.
"""
import asyncio
import datetime as dt
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "grid"))
from csms_server import CSMS  # noqa: E402
from openadr3_ven import Ven  # noqa: E402
from site_cap import Cap  # noqa: E402
from station_sim import open_station  # noqa: E402

PLAN = json.load(open(os.path.join(ROOT, "contract", "examples", "valid", "directive.charge.plan.json")))["data"]
T0 = dt.datetime(2026, 10, 9, 14, 27, tzinfo=dt.timezone.utc)
SERVICE_W = 500_000.0
DC = dict(model="Terra HP 350", vendor="ABB (twin)", max_w=350000)


class Clock:
    def __init__(self, t):
        self.t = t

    def __call__(self):
        return self.t


def _plan(watts):
    return {**PLAN, "expires_at": None, "charging_schedule": {
        "start_schedule": "2026-10-09T14:27:00Z", "charging_rate_unit": "W",
        "periods": [{"start_period_s": 0, "limit": watts}]}}


def _cap(clock, *events):
    ven = Ven(SERVICE_W, clock=clock)
    for e in events:
        ven.take(e)
    return Cap.from_import_limits(ven.import_limits())


def _event(start, kw, eid="cap-1"):
    return {"id": eid, "programID": "p1", "modificationDateTime": "2026-10-09T14:00:00Z",
            "intervalPeriod": {"start": start, "duration": "PT1H"},
            "payloadDescriptors": [{"objectType": "EVENT_PAYLOAD_DESCRIPTOR", "payloadType": "IMPORT_CAPACITY_LIMIT",
                                    "units": "KW"}],
            "intervals": [{"id": 0, "payloads": [{"type": "IMPORT_CAPACITY_LIMIT", "values": [kw]}]}]}


async def _until(pred, what):
    for _ in range(200):
        if pred():
            return
        await asyncio.sleep(0.01)
    raise AssertionError(f"timed out waiting for {what}")


async def _two_stations(csms):
    port = await csms.start("127.0.0.1", 0)
    a, la = await open_station(f"ws://127.0.0.1:{port}", "DC-01", **DC)
    b, lb = await open_station(f"ws://127.0.0.1:{port}", "DC-02", **DC)
    for st, sid in ((a, "DC-01"), (b, "DC-02")):
        await st.boot(T0)
        await _until(lambda sid=sid: csms.stations.get(sid) and csms.stations[sid].default_profile_status,
                     f"{sid}'s safe default")
        await st.start_transaction(T0, 1, f"tx-{sid}", "SIMA-0001" if sid == "DC-01" else "SIMA-0002",
                                   vehicle_max_w=350000)
    return a, b, (la, lb)


def run(coro):
    return asyncio.run(coro)


def test_the_safe_default_steps_down_when_the_event_starts_and_a_second_plan_gets_only_what_is_left():
    async def go():
        clock = Clock(T0)
        cap = _cap(clock, _event("2026-10-09T14:40:00Z", 200))     # 200 kW from 14:40 to 15:40
        csms = CSMS(evse_count=2, lease_s=900, site_cap=cap, clock=clock)
        a, b, loops = await _two_stations(csms)
        try:
            periods = a.default_profiles[0]["charging_schedule"][0]["charging_schedule_period"]
            assert [(p["start_period"], p["limit"]) for p in periods] == [(0, 250000), (780, 100000), (4380, 250000)]
            # the first plan asks for the charger's full 350 kW: it fits until 14:40, then only the event's 200 kW
            assert await csms.set_charging_profile("DC-01", 1, _plan(350000), "tx-DC-01") == "Accepted"
            assert csms.last_clip["clipped"] and csms.last_clip["largest_cut_w"] == 150000
            # the second plan gets what is left: 150 kW until 14:40 and nothing during the event
            assert await csms.set_charging_profile("DC-02", 1, _plan(350000), "tx-DC-02") == "Accepted"
            assert csms.last_clip["clipped"]
            got = b.profiles[1]["charging_schedule"][0]["charging_schedule_period"]
            assert [(p["start_period"], p["limit"]) for p in got] == [(0, 150000), (780, 0)]
            # the stations draw it: before 14:40 350 + 150 = 500 kW; during the event 200 + 0
            assert [await a.meter(T0 + dt.timedelta(minutes=m), 1) for m in (5, 14)] == [350000, 350000]
            assert await a.meter(T0 + dt.timedelta(minutes=15), 1) == 200000
            # both leases end at 14:42 with no renewal: each falls back to its default, the event's 100 kW share
            assert await a.meter(T0 + dt.timedelta(minutes=20), 1) == 100000
        finally:
            for loop in loops:
                loop.cancel()
            await csms.stop()
    run(go())


def test_an_event_that_arrives_after_the_plans_cuts_both_in_proportion():
    async def go():
        clock = Clock(T0)
        csms = CSMS(evse_count=2, lease_s=900, site_cap=_cap(clock), clock=clock)
        a, b, loops = await _two_stations(csms)
        try:
            assert await csms.set_charging_profile("DC-01", 1, _plan(300000), "tx-DC-01") == "Accepted"
            assert await csms.set_charging_profile("DC-02", 1, _plan(200000), "tx-DC-02") == "Accepted"
            assert not csms.last_clip["clipped"], "300 + 200 kW fits the 500 kW service"
            clock.t = T0 + dt.timedelta(minutes=2)
            out = await csms.apply_site_cap(_cap(clock, _event("2026-10-09T14:35:00Z", 250)))   # 250 kW from 14:35
            assert out["defaults"] == {"DC-01": "Accepted", "DC-02": "Accepted"}
            assert out["resent"] == {"DC-01/1": "Accepted", "DC-02/1": "Accepted"}
            a_periods = a.profiles[1]["charging_schedule"][0]["charging_schedule_period"]
            assert [(p["start_period"], p["limit"]) for p in a_periods] == [(0, 300000), (480, 150000)]
            assert a.profiles[1]["charging_schedule"][0]["duration"] == 900, "the lease end did not move"
            b_periods = b.profiles[1]["charging_schedule"][0]["charging_schedule_period"]
            assert [(p["start_period"], p["limit"]) for p in b_periods] == [(0, 200000), (480, 100000)]
            assert [await a.meter(T0 + dt.timedelta(minutes=m), 1) for m in (8, 10)] == [300000, 150000]
            assert [await b.meter(T0 + dt.timedelta(minutes=m), 1) for m in (8, 10)] == [200000, 100000]
        finally:
            for loop in loops:
                loop.cancel()
            await csms.stop()
    run(go())

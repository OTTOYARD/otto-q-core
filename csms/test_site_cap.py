"""The utility's cap carried to the chargers (site_cap.py), with no network.

A depot of 30 fast chargers at 350 kW behind a 6 MW service (the twin's active chargers: 30 ABB Terra HP 350, read
2026-12-11; the service size here is a test figure, not the depot's). The utility calls a capacity event that holds the
site to 3 MW from 14:00 to 16:00 UTC. Each test is one promise the back end makes because of that event.
The OpenADR side is the real client: events go through grid/openadr3_ven.py and its import_limits() output is the input.
"""
import datetime as dt
import os
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "grid"))
from openadr3_ven import Ven  # noqa: E402
from site_cap import Cap, CapError, Steps, clip_to_headroom, default_profile_for_cap, shed, total_at  # noqa: E402

UTC = dt.timezone.utc
NOW = dt.datetime(2026, 12, 12, 13, 30, tzinfo=UTC)
SERVICE_W = 6_000_000.0
EVSES = 30


def _event(start="2026-12-12T14:00:00Z", duration="PT2H", mw=3, eid="cap-1", priority=None):
    ev = {"id": eid, "programID": "p1", "modificationDateTime": "2026-12-12T13:00:00Z",
          "intervalPeriod": {"start": start, "duration": duration},
          "payloadDescriptors": [{"objectType": "EVENT_PAYLOAD_DESCRIPTOR", "payloadType": "IMPORT_CAPACITY_LIMIT",
                                  "units": "MW"}],
          "intervals": [{"id": 0, "payloads": [{"type": "IMPORT_CAPACITY_LIMIT", "values": [mw]}]}]}
    if priority is not None:
        ev["priority"] = priority
    return ev


def _cap(*events, now=NOW):
    ven = Ven(SERVICE_W, clock=lambda: now)
    for e in events:
        assert ven.take(e) == "new"
    return Cap.from_import_limits(ven.import_limits())


def _plan(start, periods, duration_s=None):
    s = {"start_schedule": start, "charging_rate_unit": "W",
         "periods": [{"start_period_s": o, "limit": w} for o, w in periods]}
    if duration_s:
        s["duration_s"] = duration_s
    return s


# 1 the safe default follows the cap --------------------------------------------------------------------------------
def test_the_safe_default_drops_to_the_event_share_when_the_event_starts():
    prof = default_profile_for_cap(_cap(_event()), EVSES, now=NOW)
    sched = prof["chargingSchedule"][0]
    assert prof["chargingProfileKind"] == "Absolute" and sched["startSchedule"] == "2026-12-12T13:30:00Z"
    assert [(p["startPeriod"], p["limit"]) for p in sched["chargingSchedulePeriod"]] == [
        (0, 200000.0),          # 6 MW / 30 until 14:00
        (1800, 100000.0),       # 3 MW / 30 from 14:00
        (9000, 200000.0),       # back to the service share at 16:00
    ]


def test_with_no_event_the_default_is_the_plain_share_it_always_was():
    prof = default_profile_for_cap(_cap(), EVSES, now=NOW)
    assert prof["chargingProfileKind"] == "Relative"
    assert prof["chargingSchedule"][0]["chargingSchedulePeriod"] == [{"startPeriod": 0, "limit": 200000.0}]


def test_an_event_that_runs_on_past_the_horizon_holds_its_share():
    prof = default_profile_for_cap(_cap(_event(duration="P9999Y")), EVSES, now=NOW)
    periods = prof["chargingSchedule"][0]["chargingSchedulePeriod"]
    assert periods[-1]["limit"] == 100000.0, "the last period holds forever on a station, so it is the event's share"


def test_too_many_events_are_merged_without_raising_any_limit():
    events = [_event(start=f"2026-12-12T{h:02d}:00:00Z", duration="PT30M", mw=2 + (h % 3), eid=f"e{h}")
              for h in range(14, 24)]
    cap = _cap(*events)
    prof = default_profile_for_cap(cap, EVSES, now=NOW, max_periods=6)
    sched = prof["chargingSchedule"][0]
    periods = sched["chargingSchedulePeriod"]
    assert len(periods) <= 6
    start = dt.datetime.fromisoformat(sched["startSchedule"].replace("Z", "+00:00"))
    # at every second the merged default is never above the true per-EVSE share
    for i, p in enumerate(periods):
        end = periods[i + 1]["startPeriod"] if i + 1 < len(periods) else p["startPeriod"] + 1
        a, b = start + dt.timedelta(seconds=p["startPeriod"]), start + dt.timedelta(seconds=end)
        assert p["limit"] <= cap.lowest(a, b) / EVSES + 0.1 or i + 1 == len(periods)
        for s in range(p["startPeriod"], end, 60):
            assert p["limit"] <= cap.at(start + dt.timedelta(seconds=s)) / EVSES + 0.1


# 2 a new plan fits what is left ------------------------------------------------------------------------------------
def test_a_new_plan_is_clipped_to_the_room_the_other_plugs_leave():
    cap = _cap(_event())
    # 29 plugs already hold 100 kW each through the event: 2.9 MW of the 3 MW
    others = [_plan("2026-12-12T13:55:00Z", [(0, 100000)], duration_s=3600) for _ in range(29)]
    mine = _plan("2026-12-12T13:55:00Z", [(0, 350000)], duration_s=3600)
    out, report = clip_to_headroom(mine, cap, others)
    assert [(p["start_period_s"], p["limit"]) for p in out["periods"]] == [
        (0, 350000.0),        # 13:55 to 14:00: 6 MW less 2.9 MW leaves more than the charger's 350 kW
        (300, 100000.0),      # from 14:00 only 100 kW is left
    ]
    assert report["clipped"] and report["largest_cut_w"] == 250000.0
    assert report["wh_lost_in_lease"] == pytest.approx(250000 * 55 / 60, abs=1)
    # and the site stays inside the cap everywhere
    for minute in range(0, 60):
        t = dt.datetime(2026, 12, 12, 13, 55, tzinfo=UTC) + dt.timedelta(minutes=minute)
        assert total_at(others + [out], t) <= cap.at(t) + 0.1


def test_a_cap_boundary_inside_a_second_gets_the_lower_limit_for_that_second():
    cap = _cap(_event(start="2026-12-12T14:00:00.400Z"))
    mine = _plan("2026-12-12T13:59:00Z", [(0, 350000)], duration_s=600)
    others = [_plan("2026-12-12T13:59:00Z", [(0, 100000)], duration_s=600) for _ in range(29)]
    out, _ = clip_to_headroom(mine, cap, others)
    assert (60, 100000.0) in [(p["start_period_s"], p["limit"]) for p in out["periods"]]


def test_a_plan_that_fits_is_left_alone():
    out, report = clip_to_headroom(_plan("2026-12-12T13:55:00Z", [(0, 50000)], duration_s=900), _cap(_event()), [])
    assert not report["clipped"] and out["periods"] == [{"start_period_s": 0, "limit": 50000.0}]


def test_an_unleased_plan_is_cut_for_the_event_and_held_to_the_last_known_cap_after():
    cap = _cap(_event())
    others = [_plan("2026-12-12T13:55:00Z", [(0, 100000)]) for _ in range(29)]
    out, report = clip_to_headroom(_plan("2026-12-12T13:55:00Z", [(0, 350000)]), cap, others)
    assert [(p["start_period_s"], p["limit"]) for p in out["periods"]] == [(0, 350000.0), (300, 100000.0), (7500, 350000.0)]
    assert report["wh_lost_in_lease"] is None   # no lease, no end to count energy to


def test_an_unleased_plan_under_an_open_ended_event_ends_at_the_event_share():
    cap = _cap(_event(duration="P9999Y"))
    others = [_plan("2026-12-12T13:55:00Z", [(0, 100000)]) for _ in range(29)]
    out, _ = clip_to_headroom(_plan("2026-12-12T13:55:00Z", [(0, 350000)]), cap, others)
    assert out["periods"][-1]["limit"] == 100000.0


def test_amp_schedules_and_plans_before_the_cap_is_known_are_refused():
    cap = _cap(_event())
    with pytest.raises(CapError):
        clip_to_headroom({**_plan("2026-12-12T13:55:00Z", [(0, 100)]), "charging_rate_unit": "A"}, cap, [])
    with pytest.raises(CapError):
        clip_to_headroom(_plan("2026-12-12T13:00:00Z", [(0, 100)]), cap, [])


# 3 when the cap drops below what is promised -----------------------------------------------------------------------
def test_plans_already_sent_shed_in_proportion_only_where_they_pass_the_cap():
    leased = {("st-1", 1): _plan("2026-12-12T13:30:00Z", [(0, 350000)], duration_s=3600),
              ("st-2", 1): _plan("2026-12-12T13:30:00Z", [(0, 150000)], duration_s=3600)}
    cap = _cap(_event(mw=0.25))          # a deep event: 250 kW from 14:00
    changed = shed(cap, leased)
    assert set(changed) == set(leased)
    p1 = [(p["start_period_s"], p["limit"]) for p in changed[("st-1", 1)]["periods"]]
    p2 = [(p["start_period_s"], p["limit"]) for p in changed[("st-2", 1)]["periods"]]
    assert p1 == [(0, 350000.0), (1800, 175000.0)]      # 350 / 500 of 250 kW
    assert p2 == [(0, 150000.0), (1800, 75000.0)]       # 150 / 500 of 250 kW
    assert changed[("st-1", 1)]["duration_s"] == 3600, "the lease end does not move"


def test_nothing_is_resent_when_the_plans_already_fit():
    leased = {("st-1", 1): _plan("2026-12-12T13:30:00Z", [(0, 100000)], duration_s=3600)}
    assert shed(_cap(_event()), leased) == {}


def test_a_timeline_with_a_gap_is_refused():
    with pytest.raises(CapError):
        Cap.from_import_limits({"contract_max_w": 1.0, "segments": [
            {"start": "2026-12-12T13:00:00Z", "end": "2026-12-12T14:00:00Z", "limit_w": 1},
            {"start": "2026-12-12T14:30:00Z", "end": "2026-12-12T15:00:00Z", "limit_w": 1}]})


def test_steps_read_a_leased_schedule():
    s = Steps.of(_plan("2026-12-12T13:30:00Z", [(0, 1), (60, 2)], duration_s=90))
    assert s.at(dt.datetime(2026, 12, 12, 13, 31, 15, tzinfo=UTC)) == 2
    assert s.at(dt.datetime(2026, 12, 12, 13, 31, 31, tzinfo=UTC)) == 0

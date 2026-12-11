"""The charger back end's decisions (charging_policy.py), with no network and no ``ocpp`` library: stdlib and pytest.

What each group proves: a station connects only with its own password (and an unknown station costs the same as a
wrong password); a vehicle charges only on a token the fleet registered, and one identity cannot hold two plugs; a
charge plan stops applying on its own if the back end goes quiet, and never outlives its directive; a transaction is
billable only when its record is whole; and the planner learns at plug-in whether a car will leave short.
"""
import base64
import datetime as dt
import json
import os
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from charging_policy import (  # noqa: E402
    DEFAULT_LEASE_S, EvNeeds, IdTokenPolicy, LeaseNotYet, SeqLedger, StationCredentials, check_plan, hash_password,
    lease, needs_renewal, parse_basic_auth, safe_default_profile, station_offline,
)

ROOT = os.path.dirname(HERE)
PLAN = json.load(open(os.path.join(ROOT, "contract", "examples", "valid", "directive.charge.plan.json")))["data"]
UTC = dt.timezone.utc
T = lambda h, m, s=0: dt.datetime(2026, 10, 9, h, m, s, tzinfo=UTC)  # noqa: E731
PW = "fake-station-password-0123"


def basic(user, pw):
    return "Basic " + base64.b64encode(f"{user}:{pw}".encode()).decode()


# 1. who may connect ---------------------------------------------------------------------------------------------------
def test_a_station_connects_only_with_its_own_password():
    creds = StationCredentials({"NASH-DC-04": hash_password(PW), "NASH-DC-05": hash_password(PW + "x")})
    assert creds.check("NASH-DC-04", basic("NASH-DC-04", PW)) == (True, "ok")
    assert creds.check("NASH-DC-04", basic("NASH-DC-04", PW + "x")) == (False, "wrong_password")
    assert creds.check("NASH-DC-04", basic("NASH-DC-05", PW + "x")) == (False, "user_is_not_station")
    assert creds.check("NASH-DC-99", basic("NASH-DC-99", PW)) == (False, "unknown_station")
    assert creds.check("NASH-DC-04", None) == (False, "no_credentials")
    assert creds.check("NASH-DC-04", "Bearer " + PW) == (False, "no_credentials")
    assert creds.check("NASH-DC-04", "Basic !!!not-base64") == (False, "no_credentials")


def test_open_mode_is_explicit_and_can_be_refused():
    assert StationCredentials().check("anything", None) == (True, "open_mode")
    with pytest.raises(RuntimeError):
        StationCredentials().require()
    assert StationCredentials({"a": hash_password(PW)}).require().open_mode is False


def test_passwords_are_stored_salted_and_short_ones_refused():
    a, b = hash_password(PW), hash_password(PW)
    assert a != b and PW not in a and a.startswith("pbkdf2_sha256$")
    with pytest.raises(ValueError):
        hash_password("short")
    assert parse_basic_auth(basic("u", "p:with:colons")) == ("u", "p:with:colons")
    assert parse_basic_auth("basic " + base64.b64encode(b"no-colon").decode()) is None


# 2. which vehicle may charge ------------------------------------------------------------------------------------------
def test_only_registered_tokens_charge_and_one_identity_holds_one_plug():
    car = {"type": "eMAID", "idToken": "US-OTY-C12345678-9"}
    pol = IdTokenPolicy(registered={("eMAID", "US-OTY-C12345678-9"): "SIMA-0001"},
                        blocked={("MacAddress", "AA:BB:CC:DD:EE:FF")})
    assert pol.decide(car, station_id="NASH-DC-04", evse_id=1) == "Accepted"
    assert pol.decide({"type": "eMAID", "id_token": "US-XXX-C00000000-0"}) == "Unknown"
    assert pol.decide({"type": "MacAddress", "idToken": "AA:BB:CC:DD:EE:FF"}) == "Blocked"
    assert pol.decide({"type": "NoAuthorization", "idToken": ""}) == "Invalid"
    pol.started(car, "NASH-DC-04", 1, "tx-1")
    assert pol.decide(car, station_id="NASH-DC-04", evse_id=1) == "Accepted", "the same plug re-asking is fine"
    assert pol.decide(car, station_id="NASH-DC-07", evse_id=1) == "ConcurrentTx"
    pol.ended("tx-1")
    assert pol.decide(car, station_id="NASH-DC-07", evse_id=1) == "Accepted"


def test_the_twin_open_mode_still_refuses_blocked_tokens():
    pol = IdTokenPolicy(open_mode=True, blocked={("ISO14443", "DEAD")})
    assert pol.decide({"type": "ISO14443", "idToken": "BEEF"}) == "Accepted"
    assert pol.decide({"type": "ISO14443", "idToken": "DEAD"}) == "Blocked"
    assert pol.decide({"type": "NoAuthorization", "idToken": ""}) == "Accepted"


# 3. safe state when the back end goes quiet ---------------------------------------------------------------------------
def test_the_safe_default_is_the_site_limit_shared_across_every_plug():
    p = safe_default_profile(2_400_000, 30)  # a 2.4 MW service, the twin depot's 30 fast chargers
    assert p["chargingProfilePurpose"] == "TxDefaultProfile" and p["chargingProfileKind"] == "Relative"
    assert p["stackLevel"] == 0 and p["chargingSchedule"][0]["chargingRateUnit"] == "W"
    assert p["chargingSchedule"][0]["chargingSchedulePeriod"] == [{"startPeriod": 0, "limit": 80000.0}]
    assert 30 * 80000.0 <= 2_400_000, "every plug at its default stays inside the service"
    for bad in [(0, 30), (2_400_000, 0), (-1, 1)]:
        with pytest.raises(ValueError):
            safe_default_profile(*bad)


def test_a_plan_is_leased_and_never_outlives_its_directive():
    now = T(14, 20)
    leased = lease(PLAN, now=now)                      # start 14:27, directive expires 14:31, lease would end 14:35
    assert leased["lease_ends_at"] == "2026-10-09T14:31:00Z", "the directive's expiry comes first"
    assert leased["duration_s"] == 240
    assert [p["start_period_s"] for p in leased["periods"]] == [0], "the 1,500 s period starts after the end"
    no_expiry = {**PLAN, "expires_at": None}
    leased = lease(no_expiry, now=T(14, 27), lease_s=DEFAULT_LEASE_S)
    assert leased["duration_s"] == 900 and leased["lease_ends_at"] == "2026-10-09T14:42:00Z"
    leased = lease(no_expiry, now=T(14, 50))
    assert leased["duration_s"] == 2280 and len(leased["periods"]) == 2
    assert PLAN["charging_schedule"].get("duration_s") is None, "the directive itself is not changed"


def test_a_plan_that_starts_after_its_lease_is_held_not_sent():
    with pytest.raises(LeaseNotYet):
        lease(PLAN, now=T(14, 1))                      # 14:01 + 15 min ends before the 14:27 start
    with pytest.raises(ValueError):
        lease(PLAN, now=T(14, 20), lease_s=0)


def test_renewal_and_offline_thresholds():
    assert needs_renewal("2026-10-09T14:42:00Z", now=T(14, 30)) is False   # 12 min of 15 left
    assert needs_renewal("2026-10-09T14:42:00Z", now=T(14, 35)) is True    # 7 min left, under half
    assert station_offline(None, now=T(14, 0), heartbeat_s=30) is True
    assert station_offline(T(14, 0), now=T(14, 1, 15), heartbeat_s=30) is False
    assert station_offline(T(14, 0), now=T(14, 1, 16), heartbeat_s=30) is True


# 4. whether a transaction's record is whole ---------------------------------------------------------------------------
def test_a_whole_transaction_is_settleable_and_a_resend_is_harmless():
    led = SeqLedger()
    assert [led.observe("tx", n, e) for n, e in [(0, "Started"), (1, "Updated"), (1, "Updated"), (2, "Ended")]] == \
        ["new", "new", "repeat", "new"]
    r = led.report("tx")
    assert r["settleable"] and r["repeats"] == 1 and r["missing"] == [] and r["events"] == 3


def test_a_gap_blocks_settlement_until_the_late_event_arrives():
    led = SeqLedger()
    led.observe("tx", 0, "Started")
    led.observe("tx", 2, "Updated", offline=True)
    led.observe("tx", 3, "Ended")
    assert led.report("tx")["settleable"] is False and led.report("tx")["missing"] == [1]
    assert led.observe("tx", 1, "Updated", offline=True) == "late"
    r = led.report("tx")
    assert r["settleable"] and r["out_of_order"] == 1 and r["offline_events"] == 2


def test_an_open_or_headless_transaction_is_not_settleable():
    led = SeqLedger()
    led.observe("open", 0, "Started")
    led.observe("headless", 1, "Ended")
    assert led.report("open")["settleable"] is False
    assert led.report("headless")["settleable"] is False and led.report("headless")["missing"] == [0]
    assert led.report("never") == {"known": False, "settleable": False}
    with pytest.raises(ValueError):
        led.observe("tx", -1, "Updated")
    led.forget(["open"])
    assert set(led.txs) == {"open"}


# 5. whether the plan gets the car what it asked for -------------------------------------------------------------------
def needs(departure="2026-10-09T16:30:00Z", energy_wh=60000, ev_max_power=250000, snake=False):
    dc = {"evMaxCurrent": 500, "evMaxVoltage": 800, "energyAmount": energy_wh, "evMaxPower": ev_max_power,
          "stateOfCharge": 35}
    payload = {"requestedEnergyTransfer": "DC", "departureTime": departure, "dcChargingParameters": dc}
    if snake:
        payload = {"requested_energy_transfer": "DC", "departure_time": departure, "dc_charging_parameters": {
            "ev_max_current": 500, "ev_max_voltage": 800, "energy_amount": energy_wh, "ev_max_power": ev_max_power,
            "state_of_charge": 35}}
    return EvNeeds.from_payload(payload, received_at=T(14, 27))


def test_ev_needs_read_from_either_spelling():
    a, b = needs(), needs(snake=True)
    assert a == b
    assert a.energy_wh == 60000 and a.ev_max_power_w == 250000 and a.state_of_charge_pct == 35
    assert a.departure_time == T(16, 30)
    no_power = EvNeeds.from_payload({"requestedEnergyTransfer": "DC", "dcChargingParameters": {
        "evMaxCurrent": 200, "evMaxVoltage": 400}}, received_at=T(14, 27))
    assert no_power.ev_max_power_w == 80000 and no_power.departure_time is None


def test_the_contract_plan_meets_a_modest_need_and_reports_a_shortfall_on_a_big_one():
    sched = PLAN["charging_schedule"]   # 150 kW for 1,500 s, then 50 kW until departure at 16:30
    ok = check_plan(sched, needs(energy_wh=60000), station_max_w=350000)
    # 150 kW x 25 min = 62.5 kWh, then 50 kW x 98 min = 81.7 kWh: 144.2 kWh by 16:30
    assert ok["verdict"] == "meets" and ok["delivered_wh"] == pytest.approx(144166.7, abs=0.1)
    short = check_plan(sched, needs(energy_wh=200000), station_max_w=350000)
    assert short["verdict"] == "short" and short["shortfall_wh"] == pytest.approx(55833.3, abs=0.1)


def test_the_car_and_the_station_cap_the_plan():
    sched = PLAN["charging_schedule"]
    slow_car = check_plan(sched, needs(ev_max_power=100000, energy_wh=1), station_max_w=350000)
    # 100 kW x 25 min + 50 kW x 98 min
    assert slow_car["delivered_wh"] == pytest.approx(41666.7 + 81666.7, abs=0.2)


def test_a_leased_plan_counts_only_its_lease():
    leased = lease({**PLAN, "expires_at": None}, now=T(14, 27))     # ends 14:42
    r = check_plan(leased, needs(energy_wh=60000), station_max_w=350000)
    assert r["limited_by_lease"] is True and r["counted_until"] == "2026-10-09T14:42:00Z"
    assert r["delivered_wh"] == pytest.approx(37500.0) and r["verdict"] == "short"


def test_unknown_when_the_car_gives_no_departure_or_energy():
    assert check_plan(PLAN["charging_schedule"], needs(departure=None), station_max_w=350000)["verdict"] == "unknown"
    assert check_plan({**PLAN["charging_schedule"], "charging_rate_unit": "A"}, needs(),
                      station_max_w=350000)["verdict"] == "unknown"

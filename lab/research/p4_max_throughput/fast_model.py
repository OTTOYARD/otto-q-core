#!/usr/bin/env python3
"""A fast model of one OTTOYARD depot and a ride-hail fleet, for sweeps the full engine is too slow to run.

A full lab day (p2_capacity/capacity_day.py: the real OTTO-Q engine on a replica) takes one to three hours at several
hundred cars. This model plays a day in milliseconds, so thousands of fleets, seeds and inputs can be compared before the
engine is asked to confirm the ones that matter. It is a stand-in for the engine, never evidence on its own: a figure from
here is quoted only beside the engine run that confirms it, or labelled "fast model".

What it copies from the engine, and where from (ledger 20261206191317):
  - charging: public.ottoq_sim_compute_charge_rate, its three acceptance curves, a 350 kW post, the car's own limit
  - energy on the road ("flat" roads): twin.ottoq_sim_compute_discharge_rate with ridehail_real_mileage.sql's speeds
  - riders by hour: ridehail_v1.sql (Chicago, 7.0 million trips, Tuesday to Thursday), peak 90% of the fleet
  - the dispatcher: cars go out while riders ask for more than are out (most charged first); from 10 PM to 6 AM the
    emptiest surplus cars come home
  - the depot: 30 posts, 3 wash bays, 2 service bays, 101 parking stalls (the 12 inspection spaces are for arriving cars)
What it leaves out: single stalls and lanes, power limits (none bound in the lab days), a day hotter or colder than its month's
average unless air_mean says so, and everything OTTO-Q learns.

Two ways to run it:
  Rules.engine(...)  the engine as it stands, on its five-minute tick: `check` starts it from the same cars as a lab day
                     (engine_start.py) and must land on that day's answers
  Rules(...)         the corrected inputs, and the depot run as a line (README.md, "what was missing")

Usage: python3 fast_model.py check
       python3 fast_model.py day --fleet 500 [--engine] [--set key=value ...]
Needs numpy and gcc (the core is fast_model.c). Touches no database.
"""
from __future__ import annotations

import argparse
import ctypes
import glob
import hashlib
import json
import os
import subprocess
import tempfile
import threading
from dataclasses import dataclass, fields, replace

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
# riders by hour of day, US Central, as a share of the busiest hour (ridehail_v1.sql)
RIDERS = np.array([0.269, 0.157, 0.105, 0.106, 0.165, 0.299, 0.475, 0.676, 0.889, 0.867, 0.742, 0.742,
                   0.766, 0.778, 0.793, 0.834, 0.854, 0.938, 1.000, 0.953, 0.821, 0.787, 0.711, 0.529])


def _days() -> dict:
    """Riders by hour, a lab day (6 AM to 6 AM), each day of the week in units of the Tuesday-to-Thursday peak: the same Chicago file."""
    rows = json.load(open(os.path.join(HERE, "ridehail", "chicago_tnp_2024-09-08_to_2024-10-05_by_hour_dow.json")))
    n = np.zeros((7, 24))
    for x in rows:
        n[int(x["dow"]), int(x["hh"])] += float(x["n"])
    n /= n[2:5].mean(axis=0).max()                       # 0 is Sunday
    day = lambda k: np.concatenate([n[(k + 1) % 7, :6], n[k, 6:]])
    return {"midweek": RIDERS, "friday": day(5), "saturday": day(6), "sunday": day(0)}


WEEK = {"midweek": [], "friday": ["friday"], "saturday": ["friday", "saturday"], "sunday": ["friday", "saturday", "sunday"]}   # the days that lead up to the measured one


def charge_speed(battery_c: np.ndarray) -> np.ndarray:
    """The share of full speed a battery at that temperature takes (public.ottoq_sim_compute_charge_rate)."""
    b = np.asarray(battery_c, float)
    return np.select([b > 35, b < 0, b < 10, b < 15], [np.maximum(.30, 1 - (b - 35) * .02), np.maximum(.20, .35 + b * .01), .65, .65 + (b - 10) * .07], 1.0)


def weather(air_mean: float, warm: bool, cooled: bool) -> tuple:
    """By hour: the air, how much longer a charge takes than on a battery at 25 degrees, and the battery a car spends to warm itself on
    the way home. The engine puts a battery 5 to 13 degrees above the air and warms it by up to 15 more in its first half hour on
    the post (lab.fill_slow_by_air is the same average); a warmed one starts at 20; a cooled one stays at 35 up to 30 C of air and
    a little above it in more heat (p4_cooled_pack.sql, with the measurements)."""
    u, m = np.linspace(5, 13, 17)[:, None], np.minimum(15, np.arange(0, 60, 5) * 0.5)[None, :]
    most = lambda a: 35 + 0.25 * max(0.0, a - 30) + 0.80 * max(0.0, a - 40) if cooled else 1000.0
    # the engine's own day: warmest at 2 PM, coldest at 2 AM, the half swing of a month with that average (ottoq_feed_plan('ambient_temp_c'))
    air = air_mean + np.interp(air_mean, [4.2, 6.3, 10.8, 16.0, 20.7, 25.1, 27.1], [5.3, 5.75, 6.25, 6.6, 6.15, 5.9, 5.65]) * np.cos((np.arange(24) - 14) / 24 * 2 * np.pi)
    slow = np.array([np.mean(1 / charge_speed(np.minimum(most(a), (np.maximum(a + u, 20) if warm else a + u) + m))) for a in air])
    heat = np.array([np.mean(np.maximum(0, 20 - a - u)) for a in air]) * 0.25 if warm else np.zeros(24)      # percent of the battery a degree, losses in
    return air, slow, heat


# charge acceptance, kW per kWh of battery at 0, 5, ... 100% (public.ottoq_sim_compute_charge_rate)
ACCEPT = {
    "tesla": [3.062, 3.062, 2.934, 2.607, 2.428, 2.315, 2.191, 1.953, 1.758, 1.570, 1.404, 1.244, 1.112, 1.042, 0.971, 0.878, 0.647, 0.593, 0.461, 0.375, 0.219],
    "ipace": [3.000] * 11 + [1.079, 0.929, 0.780, 0.631, 0.481, 0.332, 0.309, 0.278, 0.219, 0.103],
    # what-ifs for the I-PACE's last 20%, which nobody has measured in public: the engine's 49 minutes is a fit. Half of it; and the two
    # that EVKX's model of the car gives (its average power, and its time to 100%): docs/research/answers/R-20-...md
    "ipace quick": [3.000] * 11 + [1.079, 0.929, 0.780, 0.651, 0.651, 0.651, 0.606, 0.545, 0.429, 0.202],
    "ipace slow": [3.000] * 11 + [1.079, 0.929, 0.780, 0.631, 0.481, 0.332, 0.209, 0.188, 0.148, 0.070],
    "ipace slowest": [3.000] * 11 + [1.079, 0.929, 0.780, 0.631, 0.481, 0.332, 0.124, 0.111, 0.088, 0.041],
    "other": [1.906, 1.949, 1.992, 1.991, 1.945, 1.948, 1.855, 1.679, 1.653, 1.581, 1.543, 1.367, 1.229, 1.121, 1.013, 0.950, 0.790, 0.702, 0.608, 0.484, 0.312],
}
# model: battery kWh, most kW the car takes, curve (the engine gives the Tesla curve to a 75 kWh, 250 kW battery and to no other)
MODELS = {
    "Tesla Model Y": (75.0, 250, "tesla"), "Model Y, other battery": (86.0, 250, "other"), "Zoox Robotaxi": (133.0, 100, "other"),
    "Waymo Ojai": (93.0, 200, "other"), "Waymo I-Pace": (84.7, 104, "ipace"), "Lucid Gravity": (123.0, 400, "other"),
    "Tesla Cybercab 48": (47.6, 250, "other"),
    "I-Pace, quick end": (84.7, 104, "ipace quick"), "I-Pace, slow end": (84.7, 104, "ipace slow"),      # what-ifs (sweep.py mix)
    "I-Pace, slowest end": (84.7, 104, "ipace slowest"), "Zoox, 200 kW": (133.0, 200, "other"),
}
# the twin's 116 cars in the order in which grow_fleet.sql copies them, again and again, to make a larger fleet. So each size has a
# share of each model of its own (checked against the cars of the lab days of 450, 500, 550 and 650, 2026-12-30). The twin's mix, not any operator's.
TWIN_CARS = [("Lucid Gravity", 6), ("Tesla Model Y", 1), ("Model Y, other battery", 1), ("Tesla Model Y", 9), ("Model Y, other battery", 1), ("Tesla Model Y", 7),
             ("Tesla Cybercab 48", 4), ("Model Y, other battery", 2), ("Tesla Model Y", 5), ("Waymo I-Pace", 22), ("Waymo Ojai", 24), ("Zoox Robotaxi", 34)]
MIXES = {  # shares. Any name that starts with "lab" is the lab's own fleet, with the models named here drawn as another
    "lab": {}, "lab_quick_ipace": {"Waymo I-Pace": "I-Pace, quick end"}, "lab_slow_ipace": {"Waymo I-Pace": "I-Pace, slow end"},
    "lab_slowest_ipace": {"Waymo I-Pace": "I-Pace, slowest end"}, "lab_quick_zoox": {"Zoox Robotaxi": "Zoox, 200 kW"},
    "waymo": {"Waymo Ojai": 50, "Waymo I-Pace": 50}, "ipace": {"Waymo I-Pace": 1}, "ojai": {"Waymo Ojai": 1}, "zoox": {"Zoox Robotaxi": 1},
    "modely": {"Tesla Model Y": 1}, "cybercab": {"Tesla Cybercab 48": 1},
}


def cars_of(mix: str, n: int) -> dict:
    """How many cars of each model a fleet of n has. A fleet under 116 (the lab has none) takes the shares of the 116."""
    if not mix.startswith("lab"):
        w = MIXES[mix]
    else:
        order, w = [MIXES[mix].get(m, m) for m, k in TWIN_CARS for _ in range(k)], {}
        for i in range(max(n, len(order))):
            w[order[i % len(order)]] = w.get(order[i % len(order)], 0) + 1
    names, x = list(w), np.array(list(w.values()), float)
    x = x / x.sum() * n
    count = np.floor(x + 1e-9).astype(int)
    for i in np.argsort(-(x - count))[: n - count.sum()]:
        count[i] += 1
    return dict(zip(names, count.tolist()))


def model_of(x: dict) -> str:
    """The row of MODELS for a car of a lab day (engine_start.py)."""
    m, kwh = x["model"], float(x["kwh"])
    return ("Tesla Model Y" if kwh == 75 else "Tesla Cybercab 48" if kwh < 60 else "Model Y, other battery") if m.startswith("Tesla") else \
        {"Jaguar I-PACE AV": "Waymo I-Pace", "Zoox VH6": "Zoox Robotaxi"}.get(m, m)


POST_KW = 350.0
PLACES = {"out": 0, "home": 1, "waiting for a post": 2, "charging": 4, "waiting for a wash": 6, "washing": 7, "in service": 9, "ready": 10}
STATES = ("out", "driving home", "waiting for a post", "plugging in", "charging", "unplugging", "waiting for a wash", "in the wash",
          "waiting for service", "in service", "ready")
WHY = ("battery", "fewer riders at night", "fewer riders by day", "daily check-in", "fault", "sensor clean", "wash", "lost contact", "surge", "before", "rider's report", "ahead of a rush")


@dataclass
class Rules:
    fleet: int = 500
    seed: int = 1
    days: int = 4                       # the last one is measured; the ones before it let the fleet settle
    # the depot
    posts: int = 30
    wash_bays: int = 3
    service_bays: int = 2
    stalls: int = 95                    # cars that may rest in the 101 parking stalls: six are room to swap a post (p4_yard.sql); the 12 inspection spaces are for arriving cars
    yard_legal: bool = True             # a finished car with no stall and no rider goes back out and parks near riders
    tick: int = 1                       # minutes between depot decisions
    before_charge: float = 2.0          # post held: car in, arm connects
    post_min: float = 0.0               # a car keeps its post at least this long, to unload what its sensors recorded (0: it need not)
    after_charge: float = 3.7           # post held: arm disconnects, car out, and the end of its cabin clean (328 change-overs of the first one-minute days with a car waiting at the gate)
    plan_before: float = 2.0            # what the plan allows for the two (run_p4.sh's lab_change_before_min and lab_change_after_min at one minute a tick)
    plan_after: float = 3.0
    wait_floor_min: float = 90.0        # the line for a post: a car that waited this long goes first; the others by (wait + charge) / charge. 0: first come, first served
    wash_min: float = 6.5               # bay held a car, in and out included (the engine's robotic_wash_min)
    wash_while_waiting: bool = True     # a car in the line for a post that is due a wash takes a free bay
    service_min: float = 37.0           # a service bay held a car: tires 12 minutes, body work 60, a repair found at the depot 76, in the shares of bays_alone.c
    repair_min: float = 74.5            # ... a repair, on average: any length from 40 to 160% of this as likely (30 to 119 minutes, as the engine draws it) ...
    repair_twice: float = 0.08          # ... and this share is not passed by the technician and is done again
    upkeep_min: float = 59.0            # ... upkeep ahead: calibration 60, maintenance 40, brakes with one in five
    bay_first: bool = True              # an empty service bay comes before the charge and before a wash (p4_bays.sql); False: the engine's present order
    posts_down: float = 1.4             # posts out for repair, on average (eight engine days: 0.6 to 2.0)
    repair_h: float = 1.8               # hours a post stays out, on average (the engine's days: 66 to 169 minutes). 0: the number out is drawn anew each hour
    session_fault: float = 0.035        # charges that stop early; the car goes back to the front of the line (the engine's days: 3.1 to 3.7%)
    # the car
    target: float = 100.0               # charge to
    accessory_kw: float = 1.0           # self-driving computer and sensors, always on
    traction: float = 1.0               # scales the energy a mile
    kwh_mile: float = 0.28              # moving the car, before the computer and the cabin
    cabin: float = 1.0                  # scales what a degree of heat or cold costs the cabin (0.15 kW for each degree outside 17 to 27 C, on top of 0.5: the engine's formula; sweep.py's "january" has the measured cars)
    # the road
    road_flat: bool = False             # False: miles follow riders; True: every car out drives all the time (the engine)
    miles_a_day: float = 143.0          # a car a day, fleet average
    work_block_min: float = 45.0        # a rider's call, with the drive to it and the gap after it
    work_kw: float = 5.0                # what a working car draws, to size its drive home
    standby_kw: float = 0.5             # a car out with no rider to serve, parked
    home_radius_km: float = 5.0         # the car is at a random point in this disc when it is called
    home_kmh: float = 17.64             # 16.8 on the average hour (p4_road.sql): 1.05 of it, and 0.75 of it at 7, 8, 16 and 17 h
    finish_ride_share: float = 0.36     # called cars with a rider aboard, who is dropped off first ...
    finish_ride_min: float = 17.0       # ... in up to this many minutes
    late_trips: float = 0.18            # drives home that meet a delay, as the twin's own card for a trip has it: 65% of them 5 to 20 minutes, 25% 20 to 45, 10% 45 to 90 (p4_late.sql)
    weather: float = 1.0                # cold and rain: this many times as many delays, and heavier ones (the twin's card: 1 + 0.6 x cold + 1.0 x rain, 1 on a dry day over 5 C)
    peak: float = 0.90                  # the most of the fleet riders ask for at once
    own_drive: bool = True              # the plan knows where each car is and whether it has a rider; False: one average drive for all
    rider_aboard: float = 0.52          # share of its working time a car has a rider aboard (California, Q3 2026: 47.9% of miles empty)
    early_min: float = 15.0             # a called car may reach the gate this long before its post opens
    plan_burn_kw: float = 6.5           # what a working car draws at most, to size its last drive home
    # when a car comes home
    call_at: float = 8.5                # battery at which a car may be called home to charge, plus what its own drive home uses (1.5 points on average)
    floor: float = 5.0                  # battery a car keeps when it reaches the gate ...
    delay_reserve_min: float = 90.0     # ... or more: what this many minutes of standing in traffic would use in this hour's weather, and 1% (p4_appointments.sql). 0: always the floor
    timing_appointment: bool = True     # True: called for a post that will be open on arrival; False: called at call_at
    timer_h: float = 24.0               # a daily check-in for a car that has been out this long (0: none)
    timer_slack_h: float = 6.0          # ... with appointments, called for an open post within this many hours more
    night_surplus: bool = True          # 10 PM to 6 AM: cars riders do not need come home, emptiest first
    surplus_max_battery: float = 100.0  # ... only at or below this battery
    night_swap: bool = False            # ... also when the depot is full: a finished car leaves to make room for one that needs a charge (no gain: the posts only fill at another hour)
    surplus_per_5min: float = 4.0       # ... at most (the engine's pace; not used with appointments)
    lull: bool = False                  # the same rule at every hour riders ask for fewer cars than are out
    lull_max_battery: float = 100.0     # ... outside the night, only at or below this battery
    busy_target: float = 0.0            # while cars wait for a post, charges stop here (0: never)
    look_ahead_h: float = 0.0           # plan the charges of the hours ahead, as late as they can be, and start a rush early (0: no; 24 covers a day)
    ahead_spare_posts: float = 3.0      # ... on all but this many posts
    ahead_slack_min: float = 60.0       # ... a car may come this long before its latest minute
    ahead_max_battery: float = 100.0    # ... never above this battery
    # the day
    air_mean: float = 19.8              # outside air, average of the day, C (the lab's September day; January 4.2, July 27.1 in Nashville, NOAA normals)
    demand: str = "midweek"             # the measured day's riders: midweek, friday, saturday or sunday (Chicago, September 2024)
    warm_battery: bool = False          # a car called home warms its battery on the way, so a cold day does not slow its charge
    cooled_pack: bool = True            # the car cools its battery while it charges (p4_cooled_pack.sql); False: the engine's present rule, slower from about 15 C of air up
    # other work, per car
    wash_every_days: float = 3.0
    wash_spread: bool = True            # each car has its own interval, 48 to 96 hours when the mean is 72; False: all the same
    flag_trips: float = 0.03            # riders' reports of a dirty car, a car a day: it comes home at once (an assumption)
    deep_clean_min: float = 10.8        # the arm's deep clean at the post, for those
    wash_trip: bool = False             # True: a due wash is its own trip at night; False: it is done on the next visit
    repeat_washes: bool = False         # the engine's rule has no memory of a wash already done that night
    sensor_trips: float = 0.06          # a day
    fault_trips: float = 0.0082         # called home at once for a repair, for each day on the road: 0.0066 serious trouble codes a day of 24 hours (bays_alone.c), a car being out 81% of it
    code_trips: float = 0.0109          # a third small trouble code, the same way: 0.0088. The car works on until a service bay is open for it ...
    code_wait_min: float = 240.0        # ... for this long at most (p4_bays.sql). 0: called at once, as the engine does today
    stale_trips: float = 0.0            # the engine's lost-contact trips, minutes after leaving
    bay_a_day: float = 0.0296           # cars that need a service bay by themselves, for each day on the road: 0.024 a day of 24 hours (those two, repairs found at the depot 0.003, tires 0.0051, body work 0.0005)
    upkeep_a_day: float = 0.0222        # upkeep jobs a car a day done ahead, on a finished car in an empty bay: maintenance and calibration, each once in 90 days
    release_per_5min: float = 20.0
    count_homebound: bool = False       # True: the dispatcher counts a car driving home as still out (the engine; p4_fair.sql)
    surge_pct: float = 0.0              # at surge_hour of the measured day, this share of the fleet comes home at once ...
    surge_hour: int = 17
    surge_empty: bool = True            # ... True: any cars on the road, all at the call line's battery. False: the emptiest cars on the road, as they are (continue_day.py --surge)
    trip_posts: int = 0                 # a transformer fails: this many posts lose their power at trip_hour of the measured day (each has 5) ...
    trip_hour: int = 17
    trip_hours: float = 4.0             # ... for so long
    mix: str = "lab"
    stop_min: int = 0                   # end this many minutes before the last day does (to hand the engine a settled fleet)
    start: str = ""                     # a file from engine_start.py: begin with those cars, as they stood at 6 AM

    @staticmethod
    def engine(**kw) -> "Rules":
        """The engine as it stands: rh6 and rh7 lab days, on the five-minute tick."""
        base = dict(tick=5, before_charge=5.0, after_charge=5.0, plan_before=5.0, plan_after=5.0, repair_h=0.0, wait_floor_min=0.0, service_min=55.0, repair_min=55.0, repair_twice=0.0, late_trips=0.0, delay_reserve_min=0.0, fault_trips=0.012, code_trips=0.0, bay_a_day=0.030, upkeep_a_day=0.0, bay_first=False, wash_min=10.0, target=80.0, accessory_kw=0.3, road_flat=True,
                    timing_appointment=False, yard_legal=False, wash_trip=True, repeat_washes=True, stale_trips=0.03, posts_down=1.5,
                    timer_h=25.0, finish_ride_share=0.0, wash_while_waiting=False, session_fault=0.0, own_drive=False, rider_aboard=0.0,
                    call_at=10.0, home_kmh=13.75,
                    wash_spread=False, flag_trips=0.0, stalls=101, count_homebound=True, cooled_pack=False)
        base.update(kw)
        return Rules(**base)


_DAYS = _days()
NUMBERS = [f.name for f in fields(Rules) if f.type in ("int", "float", "bool")]


def charge_minutes(cap: float, car_kw: float, curve: str) -> np.ndarray:
    """Minutes on the post to reach each whole percent from 0, as the engine charges (a 96% healthy battery)."""
    per_kwh = np.interp(np.arange(0, 100) + 0.5, np.arange(0, 101, 5), np.array(ACCEPT[curve]))
    kw = np.minimum(min(POST_KW, car_kw), cap * per_kwh) * (0.70 + 0.96 * 0.30)
    return np.concatenate([[0.0], np.cumsum(cap / 100.0 / kw * 60.0)])


_LIB, _ONE = None, threading.Lock()      # the first run compiles the core, one thread at a time


def lib():
    global _LIB
    with _ONE:
        if _LIB is None:
            src = "enum { " + ", ".join("P_" + k for k in NUMBERS) + " };\n" + open(os.path.join(HERE, "fast_model.c")).read()
            out = os.path.join(tempfile.gettempdir(), "ottoq_fast_" + hashlib.sha256(src.encode()).hexdigest()[:16] + ".so")
            if not os.path.exists(out):
                tmp = f"{out}.{os.getpid()}"
                subprocess.run(["gcc", "-O3", "-march=native", "-Wall", "-shared", "-fPIC", "-x", "c", "-", "-o", tmp, "-lm"], input=src.encode(), check=True)
                os.replace(tmp, out)
            _LIB = ctypes.CDLL(out)
            _LIB.fast_run.restype = ctypes.c_int
    return _LIB


def d(a):
    return a.ctypes.data_as(ctypes.POINTER(ctypes.c_double))


def i32(a):
    return a.ctypes.data_as(ctypes.POINTER(ctypes.c_int))


def run(r: Rules, line: bool = False, end: bool = False) -> dict:
    rng = np.random.default_rng(r.seed)
    begin = json.load(open(r.start))["cars"] if r.start else None
    names = list(MODELS)
    if begin:
        n = len(begin)
        model = np.array([names.index(model_of(x)) for x in begin], np.int32)
        st = np.array([PLACES[x["place"]] for x in begin], np.int32)
        soc = np.array([x["soc"] for x in begin], float)
        left = np.array([-(x["out_min"] or 0) for x in begin], float)
        washed = np.array([-x["washed_min"] if x["washed_min"] is not None else -rng.uniform(0, r.wash_every_days * 1440) for x in begin], float)
    else:
        n, cars = r.fleet, cars_of(r.mix, r.fleet)
        model = np.repeat(np.arange(len(names)), [cars.get(k, 0) for k in names]).astype(np.int32)
        rng.shuffle(model)
        soc = rng.uniform(r.call_at + 3, r.target, n)      # spread over the cycle, not all full at once
        st = np.where(rng.random(n) < r.peak * RIDERS[6], 0, 10).astype(np.int32)
        soc = np.where(st == 10, r.target, soc)            # a parked car is a finished car
        left = -rng.uniform(0, 12 * 60, n)
        washed = -rng.uniform(0, r.wash_every_days * 1440, n)
    p = np.array([float(getattr(r, k)) for k in NUMBERS])
    table = np.concatenate([charge_minutes(*MODELS[k]) for k in names])
    cap = np.array([MODELS[k][0] for k in names], float)
    room = n * r.days * 8
    v, hours, states, tot = np.zeros((room, 14)), np.zeros((24, 8)), np.zeros(11), np.zeros(8)
    trace = np.zeros((r.days * 288, 6)) if line else None
    lead = WEEK[r.demand]
    riders = np.concatenate([_DAYS["midweek"]] * max(0, r.days - len(lead)) + [_DAYS[k] for k in lead][-r.days:] + [_DAYS["midweek"]])
    air, slow, warm = weather(r.air_mean, r.warm_battery, r.cooled_pack)
    final = np.zeros((n, 5)) if end else None
    k = lib().fast_run(d(p), n, len(names), d(table), d(cap), i32(model), d(riders), d(air), d(slow), d(warm), d(soc), i32(st), d(left), d(washed), d(v), room,
                       d(hours), d(states), d(tot), d(trace) if line else None, d(final) if end else None)
    if end:                                                 # every car as it stands when the run stops
        return [dict(model=names[model[i]], place=STATES[int(final[i, 0])], soc=round(float(final[i, 1]), 1), out_min=round(float(final[i, 2])),
                     wash_due=round(float(final[i, 3]), 3), home_in=round(float(final[i, 4]), 1)) for i in range(n)]
    return read(r, n, v[:k], hours, states, tot, trace)


def read(r: Rules, n: int, v: np.ndarray, hours, states, tot, trace) -> dict:
    """The measured day's figures. A wait runs from asking (at the gate, or when the work before it ended) to the start of the work."""
    m0, end = (r.days - 1) * 1440, r.days * 1440
    why, soc_called, called, gate, soc_in, asked, plug, wash, bay, done, left = v[:, :11].T
    day = gate >= m0
    ask = day & (asked >= 0)
    again = v[:, 13][day & (v[:, 13] >= 0)]                 # a post failed under the car: from the cut to its next post, a wait of its own
    waits = np.concatenate([np.where(plug[ask] >= 0, plug[ask], end) - asked[ask], again])       # asked: at the gate, plus any minutes in a wash or service bay on the way
    washes, bays = wash[day & (wash >= 0)], bay[day & (bay >= 0)]
    turns = (done - gate)[day & (done >= 0)]
    away = (left - done)[(left >= m0) & (done >= 0)]
    pct = lambda a, q: float(np.percentile(a, q, method="higher")) if len(a) else 0.0
    mean = lambda a: round(float(np.mean(a)), 1) if len(a) else 0.0
    H = dict(zip(("out", "asked", "met", "inside", "parked_out", "waiting", "charging", "held"), hours.T))
    late = slice(8, 22)
    hrs = states / states.sum() * 100
    s = day & (why == WHY.index("surge"))
    sw = np.where(plug[s] >= 0, plug[s] - np.where(asked[s] >= 0, asked[s], gate[s]), end - gate[s])
    out = {
        "fleet": n, "seed": r.seed, "visits": int(day.sum()), "visits_a_car": round(day.sum() / n, 2), "charges": int(ask.sum()), "second_posts": len(again), "second_post_max": pct(again, 100),
        "departures": int((left >= m0).sum()),
        "wait_mean": mean(waits), "wait_p95": pct(waits, 95), "wait_max": pct(waits, 100), "within_30_pct": round(100 * float(np.mean(waits <= 30)), 1) if len(waits) else 100.0,
        "within_10_pct": round(100 * float(np.mean(waits <= 10)), 1) if len(waits) else 100.0,
        "never_plugged": int(((plug[ask] < 0) & (end - asked[ask] > 30)).sum()),      # still in line when the day ended, over half an hour already
        "wash_jobs": len(washes), "wash_wait_mean": mean(washes), "wash_wait_max": pct(washes, 100), "wash_within_30_pct": round(100 * float(np.mean(washes <= 30)), 1) if len(washes) else 100.0,
        "bay_jobs": len(bays), "bay_wait_max": pct(bays, 100), "bay_within_30_pct": round(100 * float(np.mean(bays <= 30)), 1) if len(bays) else 100.0,
        "every_wait_within_30_pct": round(100 * float((np.sum(waits <= 30) + np.sum(washes <= 30) + np.sum(bays <= 30)) / max(1, len(waits) + len(washes) + len(bays))), 1),
        "gate_to_ready_mean": mean(turns), "gate_to_ready_p95": pct(turns, 95), "ready_to_leaving_mean": mean(away),
        "posts_charging": round(tot[2] / 1440, 1), "posts_held": round(tot[3] / 1440, 1), "line_max": int(tot[5]), "charged_to_mean": round(tot[7] / max(tot[6], 1), 1),
        "miles_a_car": round(tot[0] / n, 1), "kwh_a_car": round(tot[1] / n, 1), "kwh_a_mile": round(tot[1] / max(tot[0], 1), 3),
        "riders_served_pct": round(100 * H["met"].sum() / H["asked"].sum(), 1), "riders_served_8am_10pm_pct": round(100 * H["met"][late].sum() / H["asked"][late].sum(), 1),
        "hours_working_a_car": round(H["met"].sum() / n, 2),
        "states_pct": {k: round(float(x), 2) for k, x in zip(STATES, hrs)}, "waiting_pct": round(float(hrs[2] + hrs[6] + hrs[8]), 2),
        "most_inside": int(tot[4]), "by_hour": {k: [round(float(x), 1) for x in a] for k, a in H.items()},
        "arrivals_by_hour": np.bincount(((gate[day] // 60).astype(int) + 6) % 24, minlength=24).tolist(),
        "why": {WHY[k]: [int((day & (why == k)).sum()), mean(soc_called[day & (why == k)])] for k in np.argsort([-(day & (why == j)).sum() for j in range(len(WHY))], kind="stable") if (day & (why == k)).any()},
        "lowest_battery_at_gate": round(float(soc_in[day].min()), 1) if day.any() else None,
        "surge": {"cars": int(s.sum()), "within_10": int((sw <= 10).sum()), "within_30": int((sw <= 30).sum()), "wait_mean": mean(sw), "wait_max": pct(sw, 100)} if s.any() else None,
    }
    if trace is not None:
        out["trace"] = trace[(r.days - 1) * 288:].tolist()
    return out


def of_day(s: dict) -> dict:
    """The rules of a scored engine day (a row of scores.jsonl), in this model's names."""
    from datetime import datetime
    from zoneinfo import ZoneInfo
    r = s["rules"]
    ahead = r.get("look_ahead_h", 0)
    kw = dict(days=1, tick=max(1, round(r["minutes_a_tick"])), target=r["charge_target_pct"], air_mean=r.get("air_mean_c", 19.8), plan_burn_kw=r.get("plan_burn_kw", 6.5), standby_kw=r.get("standby_kw", 0.5),
              cooled_pack=bool(r.get("battery_cooled_while_charging")), look_ahead_h=ahead, ahead_max_battery=r.get("ahead_max_pct", 100.0), timer_h=r.get("checkin_h", 0),
              demand={4: "friday", 5: "saturday", 6: "sunday"}.get(datetime.fromisoformat(s["from"]).astimezone(ZoneInfo("America/Chicago")).weekday(), "midweek"))
    kw["miles_a_day"] = 143.0 * r.get("work_kmh", 16.8) / 16.8
    kw.update(early_min=r.get("early_min", 5.0), ahead_slack_min=r.get("ahead_slack_min", 30.0))
    if not r.get("late_cars"):                              # the days before rules 6
        kw.update(late_trips=0.0, code_wait_min=0.0, delay_reserve_min=0.0)
    if r.get("whatif_computer_15"):
        kw["accessory_kw"] = 1.5
    return kw


def check(scores: str = "", starts: str = "") -> None:
    """Play the engine's finished days again from the same cars at 6 AM, eight times each, and set the answers side by side.
    starts/ holds the cars (engine_start.py), scores.jsonl the engine's answers (score_day.py)."""
    days = {x["db"]: x for x in map(json.loads, open(scores or os.path.join(HERE, "scores.jsonl"))) if "rules" in x}
    print("day | cars | run | | average wait | 95th | longest | within 30 | visits | posts charging | kWh a car | battery at the end")
    for path in sorted(glob.glob(os.path.join(starts or os.path.join(HERE, "starts"), "*.json"))):
        db = json.load(open(path))["db"]
        s = days.get(db)
        if s is None:
            continue
        kw = of_day(s)
        rows = [run(Rules(start=path, seed=k, **kw)) for k in range(1, 9)]
        left = [run(Rules(start=path, seed=k, **kw), end=True) for k in range(1, 9)]
        cap = {k: v[0] for k, v in MODELS.items()}
        stock = [100 * sum(x["soc"] / 100 * cap[x["model"]] for x in c) / sum(cap[x["model"]] for x in c) for c in left]
        span = lambda xs, f="{:.0f}": f"{f.format(sum(xs) / len(xs))} ({f.format(min(xs))} to {f.format(max(xs))})"
        c = s["charge_wait"]
        name = f"{kw['demand']} {kw['air_mean']:g} C | {s['fleet']} | {s['run'][:8]}"
        print(f"{name} | engine | {c['mean']} | {c['p95']} | {c['max']} | {c['within_30_pct']}% of {c['n']} | {s['visits']} | {s['posts_charging']} | {s['kwh_per_car']} | {s['battery_stock_pct'][1]}")
        print(f"{name} | fast | {span([x['wait_mean'] for x in rows], '{:.1f}')} | {span([x['wait_p95'] for x in rows])} | {span([x['wait_max'] for x in rows])} | "
              f"{span([x['within_30_pct'] for x in rows], '{:.1f}')}% of {span([x['charges'] for x in rows])} | {span([x['visits'] for x in rows])} | {span([x['posts_charging'] for x in rows], '{:.1f}')} | "
              f"{span([x['kwh_a_car'] for x in rows], '{:.1f}')} | {span(stock, '{:.1f}')}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("what", choices=["check", "day"])
    ap.add_argument("--fleet", type=int, default=500)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--engine", action="store_true")
    ap.add_argument("--set", action="append", default=[])
    ap.add_argument("--scores", default="")
    ap.add_argument("--starts", default="")
    a = ap.parse_args()
    if a.what == "check":
        return check(a.scores, a.starts)
    kind, kw = {f.name: f.type for f in fields(Rules)}, {}
    for s in a.set:
        k, x = s.split("=", 1)
        kw[k] = x if kind[k] == "str" else x.lower() in ("1", "true") if kind[k] == "bool" else int(x) if kind[k] == "int" else float(x)
    r = Rules.engine(fleet=a.fleet, seed=a.seed, **kw) if a.engine else replace(Rules(), fleet=a.fleet, seed=a.seed, **kw)
    print(json.dumps(run(r), indent=1))


if __name__ == "__main__":
    main()

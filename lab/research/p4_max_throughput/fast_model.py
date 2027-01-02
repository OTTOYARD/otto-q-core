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
  - the dispatcher: cars go out while riders ask for more than are out, and while more cars rest than the parking stalls
    hold (p4_yard.sql). First the cars that OTTO-Q chose first, then the most charged, among equals any of them; from
    10 PM to 6 AM the emptiest surplus cars come home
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
import concurrent.futures
import ctypes
import glob
import hashlib
import json
import os
import subprocess
import tempfile
import threading
from dataclasses import dataclass, fields, replace
from datetime import datetime
from zoneinfo import ZoneInfo

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
# riders by hour of day, US Central, as a share of the busiest hour (ridehail_v1.sql)
RIDERS = np.array([0.269, 0.157, 0.105, 0.106, 0.165, 0.299, 0.475, 0.676, 0.889, 0.867, 0.742, 0.742,
                   0.766, 0.778, 0.793, 0.834, 0.854, 0.938, 1.000, 0.953, 0.821, 0.787, 0.711, 0.529])


DOW = ("sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday")


def _days(by: str) -> dict:
    """Riders by hour, a lab day (6 AM to 6 AM), each day of the week in units of the Tuesday-to-Thursday peak: the same Chicago file.
    by: "trips" counts trips, as the engine's demand files do; "hours" counts the time riders spend in them. "midweek" is the average of Tuesday to Thursday."""
    rows = json.load(open(os.path.join(HERE, "ridehail", "chicago_tnp_2024-09-08_to_2024-10-05_by_hour_dow.json")))
    n = np.zeros((7, 24))
    for x in rows:
        n[int(x["dow"]), int(x["hh"])] += float(x["n"]) * (float(x["secs"]) if by == "hours" else 1)
    n /= n[2:5].mean(axis=0).max()                       # 0 is Sunday
    day = lambda k: np.concatenate([n[(k + 1) % 7, :6], n[k, 6:]])
    return {"midweek": RIDERS if by == "trips" else n[2:5].mean(axis=0), **{name: day(k) for k, name in enumerate(DOW)}}


def lead(demand: str, days: int) -> list[str]:
    """The days of a run: the measured one last, and the real days before it. "midweek" follows days like itself."""
    return ["midweek"] * days if demand == "midweek" else [DOW[(DOW.index(demand) - days + 1 + k) % 7] for k in range(days)]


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
WHY = ("battery", "fewer riders at night", "fewer riders by day", "daily check-in", "fault", "sensor clean", "wash", "lost contact", "surge", "before", "rider's report", "ahead of a rush", "sensor clean, before a rush", "a fault fixed at the charger")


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
    wait_floor_min: float = 0.0         # the line for a post. 0: first come, first served, a wait in the city counted. Above 0 (the engine's own order, rules 6 and before): a car that waited this long goes first, the others by (wait + charge) / charge
    wash_min: float = 6.5               # bay held a car, in and out included (the engine's robotic_wash_min)
    wash_while_waiting: bool = True     # a car in the line for a post that is due a wash takes a free bay
    service_min: float = 40.0           # a service bay held a car: tires 12 minutes, body work 60, a repair found at the depot 76, in the shares of bays_alone.c, and 3 minutes to change cars
    repair_min: float = 77.5            # ... a repair, on average: any length from 40 to 160% of this as likely (30 to 119 minutes, as the engine draws it, and those 3) ...
    repair_twice: float = 0.08          # ... and this share is not passed by the technician and is done again
    upkeep_min: float = 59.0            # ... upkeep ahead: calibration 60, maintenance 40, brakes with one in five
    bay_first: bool = True              # an empty service bay comes before the charge and before a wash (p4_bays.sql); False: the engine's present order
    posts_down: float = 1.4             # posts out for repair, on average (eight engine days: 0.6 to 2.0)
    repair_h: float = 1.9               # hours a post stays out, on average: 114.5 minutes by the engine's rule (175 repairs of six engine days: 108). 0: the number out is drawn anew each hour
    repair_tail: float = 1.0            # 1: as the engine spreads them, half under 54 minutes and one in twenty over 7 hours. 0: an exponential draw, as until 2026-12-30
    session_fault: float = 0.035        # charges that stop early; the car goes back to the front of the line (the engine's days: 3.1 to 3.7%)
    # the car
    target: float = 100.0               # charge to
    ipace_target: float = 0.0           # the I-PACEs charge to this much at most (0: as every car). Jaguar's recall of 2026 asks for 90 until its final repair (NHTSA 26V-067)
    battery_holds: float = 1.0          # what each battery still holds of what it held when new. The twin's cars are 88 to 100% healthy, 96% on average, but there that only slows the charge (both programs have it): each holds as much as a new one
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
    inside_kw: float = 0.0              # a car in the depot and off a charger: switched off (the engine). Above 0 it uses its battery there too, and a finished car that lost ten points goes back to a post
    charge_loss: float = 0.0            # share of the charger's energy that does not reach the battery (the engine loses none): a charge takes that much longer
    own_charge: bool = False            # True: each car charges at its own speed, as the engine draws it when a run starts (0.85 to 1.10 of its model's), and the plan does not know (sweep.py edge)
    own_charge_level: float = 1.0313    # ... times this, so that the average charge stays as long as it is in the full twin (compare_parts.py)
    own_use: bool = False               # True: each car uses its own share of its model's energy, 0.88 to 1.18 (the same draw). False: 1.02 on average, most cars within 0.05 of it
    own_use_level: float = 0.990        # ... times this, so that the average stays at 1.02
    home_radius_km: float = 5.0         # the car is at a random point in this disc when it is called
    drive_back: float = 0.0             # 1: a car that leaves drives to the riders first, for as long as an undelayed way home from there takes (11 to 12 minutes on average), at work but with no rider. 0: it can take a rider at once (the engine)
    home_kmh: float = 17.64             # 16.8 on the average hour (p4_road.sql): 1.05 of it, and 0.75 of it at 7, 8, 16 and 17 h
    finish_ride_share: float = 0.36     # called cars with a rider aboard, who is dropped off first ...
    finish_ride_min: float = 17.0       # ... in up to this many minutes
    late_trips: float = 0.18            # drives home that meet a delay, as the twin's own card for a trip has it: 65% of them 5 to 20 minutes, 25% 20 to 45, 10% 45 to 90 (p4_late.sql)
    drive_error: float = 0.0            # how far a drive home misses its planned minutes, as a share of them (the spread of a log-normal draw, right on average). 0: exact but for those delays, as in the full twin, whose planner reads the very minutes
    weather: float = 1.0                # cold and rain: this many times as many delays, and heavier ones (the twin's card: 1 + 0.6 x cold + 1.0 x rain, 1 on a dry day over 5 C)
    peak: float = 0.90                  # the most of the fleet riders ask for at once
    own_drive: bool = True              # the plan knows where each car is and whether it has a rider; False: one average drive for all
    rider_aboard: float = 0.52          # share of its working time a car has a rider aboard (California, Q3 2026: 47.9% of miles empty)
    early_min: float = 15.0             # a called car may reach the gate this long before its post opens
    plan_burn_kw: float = 6.5           # what a working car draws at most, to size its last drive home
    # when a car comes home
    call_at: float = 8.5                # battery at which a car may be called home to charge, plus what its own drive home uses (1.5 points on average)
    call_by: float = 0.0                # above 0: the return percentage (rules 12: 15). A car is called home for a charge at this battery at the latest, at once and whatever the chargers do. 0: at call_at, for the next opening, as until rules 11
    call_by_waits: float = 0.0          # ... 1: at this battery a car is called for the next opening, and works on until then, as it does at call_at
    engine_reserve: float = 0.0         # the live engine's own reserve (rung 0 of the ladder), which its real cars need: at this battery plus 0.20 points for each minute of the drive home and one tick a car is called at once. 0: only what the car keeps at the gate (floor)
    open_by: float = 0.0                # without appointments: from this battery down a car comes home while a charger stands open for it, an empty one that no car on its way home or waiting in the depot wants first, the emptiest car first. The engine's simple rule (draft 0897, public.ottoq_recall_naive_threshold_v1). 0: never early
    floor: float = 5.0                  # battery a car keeps when it reaches the gate ...
    delay_reserve_min: float = 90.0     # ... or more: what this many minutes of standing in traffic would use in this hour's weather, and 1% (p4_appointments.sql). 0: always the floor
    line_order: int = 1                 # which car at its line gets the next opening: 0 the one with the least time to spare (rules 6); 1 the one longest at its line; 2 the one parked longest there, after those with under 10 minutes to spare; 3 time to spare less the minutes parked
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
    ahead_slack_min: float = 60.0       # ... a car may come this long before the latest minute the plan gives it
    ahead_rush_only: bool = True        # ... and only when a rush would catch it (the plan had to move its charge forward). False: any car, when a post is open for it (rules 8)
    ahead_max_battery: float = 100.0    # ... never above this battery
    # the day
    air_mean: float = 19.8              # outside air, average of the day, C (the lab's September day; January 4.2, July 27.1 in Nashville, NOAA normals)
    next_day: int = 0                   # the riders of the day after the last one, which the plan of its evening sees: 1 to 7 for Sunday to Saturday, 0 for a day like the last one
    demand: str = "midweek"             # the measured day's riders: midweek (the average of Tuesday to Thursday) or a day of the week, which follows the real days before it (Chicago, September 2024)
    riders_by: str = "trips"            # ... counted as trips (the engine's demand files) or as the hours riders spend in them
    airs: tuple = ()                    # the average air of each day of the run, the measured one last; () for air_mean every day
    wxs: tuple = ()                     # ... and its delays on the way home, as `weather`
    burns: tuple = ()                   # ... and what a working car draws at most, as plan_burn_kw
    dirts: tuple = ()                   # ... and its dirt for each km, 1 on a dry day; () for dry days. The twin means rain to count (1 + 0.5 x mm) but never does
    settle_days: int = 0                # above 0: every day after this many is measured, not the last alone (run_days)
    # a plan for cold days (Chase, 2026-12-31: one depot size all year). Off unless cold_from is set. Proposed: it needs his word and, for the charge, each owner's
    cold_from: float = -999.0           # C. A day whose average air is under this is a cold day (10: 50 F)
    cold_call_by: float = 0.0           # on it, and from cold_eve_h hours before it, a car is called home at this battery at the latest. 0: as on any day
    cold_ahead: float = 0.0             # and may be called early, when a rush is ahead, from this battery down. 0: as on any day
    cold_target: float = 0.0            # on it a charge ends at this battery, and a car whose maker allows less keeps the maker's. 0: as on any day
    cold_eve_h: float = 12.0
    warm_battery: bool = False          # a car called home warms its battery on the way, so a cold day does not slow its charge
    # personal cars that live at the depot (Chase, 2026-12-31). Off unless guests is set; their parking places are taken off `stalls`. OTTO-Q charges them at night on a post that no robotaxi needs
    guests: float = 0.0
    guest_kwh: float = 14.0             # what one uses a day: 39 miles at 0.33 kWh from the post, and its computer for an hour. A household's vehicle drives 22 to 28 miles a day (NHTS 2022, table 2-10), the one car of a household about 50 (Department of Energy, fact 1332)
    guest_cold: float = 0.0135          # more of it for each degree under 20 C: at 0 C 27%, as a fleet of real cars keeps 79% of its range there
    guest_charge_kwh: float = 35.0      # what it takes at a time: a battery of 70 kWh from 30 to 80%
    guest_min: float = 35.0             # on the post for that, on a battery at 25 C; longer in the cold as every car's
    guest_plug: float = 8.0             # to drive up, plug in, unplug and drive off
    guest_from: float = 20.0            # they are here from this hour of the evening
    guest_to: float = 7.0               # to this hour of the morning
    guest_spare: float = 2.0            # posts that stay free for robotaxis when one is plugged in
    cooled_pack: bool = True            # the car cools its battery while it charges (p4_cooled_pack.sql); False: the engine's present rule, slower from about 15 C of air up
    # other work, per car
    wash_every_days: float = 3.0
    wash_spread: bool = True            # each car has its own interval, 48 to 96 hours when the mean is 72; False: all the same
    flag_trips: float = 0.06            # a dirty car that a rider reports (3% of the cars a day) or a camera sees (3%): it comes home at once (both are assumptions). Until rules 10: riders alone
    flag_inside: float = 0.85           # ... that share of them for the cabin, which the arm cleans while the car charges; the others for the outside, a wash. 7 of 10 of the riders' (the twin's draw), all of the camera's
    deep_clean_min: float = 10.8        # the arm's deep clean at the post, for those
    wash_calls: float = 0.0             # 0: a due wash waits for the car's next visit. 1: the car is called home at once when it is due. 2: and it may be called ahead, from 0.83 of its interval on, while chargers and wash bays have room
    wash_room: int = 24                 # ... that is, while fewer cars than this at the depot or on their way still have a wash before them (3 bays wash 27 cars an hour)
    wash_trip: bool = False             # True: a due wash is its own trip at night; False: it is done on the next visit
    repeat_washes: bool = False         # the engine's rule has no memory of a wash already done that night
    sensor_trips: float = 0.0           # a day, at any battery (the old way: 0.06). 0: the dirt below decides
    soil_per_km: float = 0.0016         # dirt on the sensors for each km driven, times the car's own rate (0.5 to 2, the twin's spread); 0: no such trips
    soil_dries_h: float = 0.01          # ... less this for each hour on the road
    dry_parked: float = 1.0             # that share of it for each hour a car stands parked in the city: 1 as in the engine, 0: a parked car keeps its dirt
    soil_home: float = 0.35             # a car comes home for a sensor clean at this dirt, when a post is likely to be free
    sensor_book: bool = True            # a car whose sensors are due is called at once (rules 10). False: the engine's gate, no call while its own forecast of the line is over 30 minutes; at 475 cars that held 43 in 100 of them in the city for longer than that
    sensor_plan_min: float = 0.0        # the look-ahead sees the dirt coming too, and gives their charge up to this long after they are due
    soil_early: float = 0.0             # ... and may call a car early for them, from this dirt up, when a rush for the chargers is ahead (0: never)
    sensor_wait_min: float = 0.0        # ... or, above 0, for the next charger that opens within this many minutes
    count_due: bool = True              # a wait for a charger begins when the sensors are due, if the car was called later. False: the days before rules 10, whose scores left it out
    soil_here: float = 0.0              # a car that is here has its sensors cleaned from this dirt up (p4_fair.sql): 0, on every visit, while it charges. Until rules 9: 0.20
    fault_trips: float = 0.0220         # called home at once for a repair in a service bay, for each day on the road: 0.0066 serious error codes, 0.0097 small ones that a person must put hands on and 0.0015 collisions a day of 24 hours (bays_alone.c), a car being out 81% of it
    code_trips: float = 0.0             # the engine's rule and that of rules 1 to 10: one or two small codes call nobody, a third calls the car, 0.0109 a day on the road. Such a car works on until a service bay is open for it ...
    code_wait_min: float = 0.0          # ... for this long at most (p4_bays.sql). 0: called at once, as the engine does today. Rules 6 to 9: 240
    post_fault_trips: float = 0.0227    # called home at once for a fault that is put right at a fast-charger post while the car charges (rules 11, p4_codes.sql): a covered camera, a restart with its self-check, a door. 0.0184 a day of 24 hours
    post_fix_min: float = 15.0          # ... and at least so long there (an assumption)
    stale_trips: float = 0.0            # the engine's lost-contact trips, minutes after leaving
    bay_a_day: float = 0.0326           # cars that need a service bay by themselves, for each day on the road: 0.026 a day of 24 hours (fault_trips, repairs found at the depot 0.003, tires 0.0051, body work 0.0005)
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
        base = dict(tick=5, before_charge=5.0, after_charge=5.0, plan_before=5.0, plan_after=5.0, repair_h=0.0, wait_floor_min=0.0, line_order=0, service_min=55.0, repair_min=55.0, repair_twice=0.0, late_trips=0.0, delay_reserve_min=0.0, fault_trips=0.012, code_trips=0.0, post_fault_trips=0.0, bay_a_day=0.030, upkeep_a_day=0.0, bay_first=False, wash_min=10.0, target=80.0, accessory_kw=0.3, road_flat=True,
                    timing_appointment=False, yard_legal=False, wash_trip=True, repeat_washes=True, stale_trips=0.03, posts_down=1.5,
                    timer_h=25.0, finish_ride_share=0.0, wash_while_waiting=False, session_fault=0.0, own_drive=False, rider_aboard=0.0,
                    call_at=10.0, home_kmh=13.75,
                    wash_spread=False, flag_trips=0.0, flag_inside=0.7, stalls=101, count_homebound=True, cooled_pack=False)
        base.update(kw)
        return Rules(**base)


_DAYS = {by: _days(by) for by in ("trips", "hours")}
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
            src = "enum { " + ", ".join("P_" + k for k in NUMBERS) + ", P_COUNT };\n" + open(os.path.join(HERE, "fast_model.c")).read()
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


def _play(r: Rules, line: bool = False, end: bool = False) -> tuple:
    rng = np.random.default_rng(r.seed)
    begin = json.load(open(r.start))["cars"] if r.start else None
    names = list(MODELS)
    full = np.array([min(r.target, r.ipace_target) if r.ipace_target and "I-Pace" in k else r.target for k in names], float)      # each model's charge limit
    if begin:
        n = len(begin)
        model = np.array([names.index(model_of(x)) for x in begin], np.int32)
        st = np.array([PLACES[x["place"]] for x in begin], np.int32)
        soc = np.array([x["soc"] for x in begin], float)
        left = np.array([-(x["out_min"] or 0) for x in begin], float)
        washed = np.array([-x["washed_min"] if x["washed_min"] is not None else -rng.uniform(720, r.wash_every_days * 1440) for x in begin], float)      # no wash since the run began, 12 hours before
    else:
        n, cars = r.fleet, cars_of(r.mix, r.fleet)
        model = np.repeat(np.arange(len(names)), [cars.get(k, 0) for k in names]).astype(np.int32)
        rng.shuffle(model)
        soc = rng.uniform(r.call_at + 3, r.target, n)      # spread over the cycle, not all full at once
        st = np.where(rng.random(n) < r.peak * RIDERS[6], 0, 10).astype(np.int32)
        soc = np.minimum(np.where(st == 10, r.target, soc), full[model])      # a parked car is a finished car
        left = -rng.uniform(0, 12 * 60, n)
        washed = -rng.uniform(0, r.wash_every_days * 1440, n)
    p = np.array([float(getattr(r, k)) for k in NUMBERS])
    kinds = {k: (MODELS[k][0] * r.battery_holds, *MODELS[k][1:]) for k in names}
    table = np.concatenate([charge_minutes(*kinds[k]) for k in names])
    cap = np.array([kinds[k][0] for k in names], float)
    room = n * r.days * 8 if r.days < 10 else n * r.days * 2 + 5000
    v, hours, states, tot = np.zeros((room, 18)), np.zeros((24, 8)), np.zeros(11), np.zeros(16)
    trace = np.zeros((r.days * 288, 6)) if line else None
    riders = np.concatenate([_DAYS[r.riders_by][k] for k in lead(r.demand, r.days) + ["midweek", DOW[r.next_day - 1] if r.next_day else "midweek"]])
    airs, wxs, burns = list(r.airs) or [r.air_mean] * r.days, list(r.wxs) or [r.weather] * r.days, list(r.burns) or [r.plan_burn_kw] * r.days
    dirt = list(r.dirts) or [1.0] * r.days
    assert len(airs) == len(wxs) == len(burns) == len(dirt) == r.days
    one = {a: weather(a, r.warm_battery, r.cooled_pack) for a in set(airs)}
    air, slow, warm = (np.concatenate([one[a][k] for a in airs + airs[-1:]]) for k in range(3))
    wx, burn = np.array(wxs + wxs[-1:], float), np.array(burns + burns[-1:], float)
    final = np.zeros((n, 7)) if end else None
    dirt0 = np.array([[x["soil"], x["soil_rate"], 60 * x.get("wash_h", 0), x.get("use", 0), x.get("speed", 0)] for x in begin], float) if begin and all("soil" in x for x in begin) else None      # the engine's own cars: as dirty as they were, each with its own time between washes, its own thirst and its own charging speed
    k = lib().fast_run(d(p), n, len(names), d(table), d(np.concatenate([cap, full])), i32(model), d(riders), d(air), d(slow), d(warm), d(wx), d(burn), d(np.array(dirt + dirt[-1:], float)), d(soc), i32(st), d(left), d(washed), d(v), room,
                       d(hours), d(states), d(tot), d(trace) if line else None, d(final) if end else None, d(dirt0) if dirt0 is not None else None)
    return n, v[:k], hours, states, tot, trace, final, [names[m] for m in model]


def run(r: Rules, line: bool = False, end: bool = False) -> dict:
    n, v, hours, states, tot, trace, final, model = _play(r, line, end)
    if end:                                                 # every car as it stands when the run stops
        return [dict(model=model[i], place=STATES[int(final[i, 0])], soc=round(float(final[i, 1]), 1), out_min=round(float(final[i, 2])),
                     wash_due=round(float(final[i, 3]), 3), home_in=round(float(final[i, 4]), 1), soil=round(float(final[i, 5]), 4), soil_rate=round(float(final[i, 6]), 4)) for i in range(n)]
    return read(r, n, v, hours, states, tot, trace)


def run_days(r: Rules) -> dict:
    """One fleet, day after day without a break, each day after the first `settle_days` judged by itself: what one day leaves undone is still there the next morning.
    A wait counts on the day the car reached the gate, and in full (read() has to stop at the end of its one day)."""
    assert 0 < r.settle_days < r.days
    n, v, hours, states, tot, trace, _, _ = _play(r, line=True)
    why, soc_called, called, gate, soc_in, asked, plug, wash, bay, done, left = v[:, :11].T
    again, street, due, due_idle = v[:, 13], np.maximum(v[:, 14], np.maximum(v[:, 15], 0) if r.count_due else 0), v[:, 15], v[:, 16]      # minutes in the city before the call: parked at its calling line, or with its sensors due
    end, D = r.days * 1440, r.days - r.settle_days
    day = np.floor(gate / 1440).astype(int) - r.settle_days
    at_gate = np.where(plug >= 0, plug, end) - asked
    q = trace.reshape(r.days, 288, 6)[r.settle_days:, 24:192]          # 8 AM to 10 PM: five-minute steps from 6 AM
    riders = 100 * np.minimum(q[:, :, 0], q[:, :, 4]).sum(axis=1) / q[:, :, 4].sum(axis=1)
    names, rows = lead(r.demand, r.days)[r.settle_days:], []
    pct = lambda a: round(100 * float(np.mean(a <= 30)), 2) if len(a) else 100.0
    top = lambda a: round(float(a.max()), 1) if len(a) else 0.0
    order = np.argsort(day, kind="stable")
    at = np.searchsorted(day[order], np.arange(D + 1))
    for k in range(D):
        i = order[at[k]: at[k + 1]]
        a = i[asked[i] >= 0]
        w = np.concatenate([street[a] + at_gate[a], again[i][again[i] >= 0]])
        g = np.concatenate([at_gate[a], again[i][again[i] >= 0]])
        ws, bs = wash[i][wash[i] >= 0], bay[i][bay[i] >= 0]
        o = i[due[i] >= 0]; held = due[o]; clean = held + np.where(asked[o] >= 0, at_gate[o], 0); 
        rows.append(dict(sensors=len(o), sensor_held_mean=round(float(held.mean()), 1) if len(o) else 0.0, sensor_held_max=top(held), sensor_over_30=int((clean > 30).sum()), sensor_within_30_pct=pct(clean), sensor_wait_mean=round(float(clean.mean()), 1) if len(o) else 0.0,
                         sensor_idle_mean=round(float(due_idle[o].mean()), 1) if len(o) else 0.0, day=names[k], visits=len(i), charges=len(w), over_30=int((w > 30).sum()), within_30_pct=pct(w), wait_mean=round(float(w.mean()), 2) if len(w) else 0.0, wait_max=top(w), wait_p95=round(float(np.percentile(w, 95)), 1) if len(w) else 0.0,
                         gate_within_30_pct=pct(g), gate_wait_mean=round(float(g.mean()), 2) if len(g) else 0.0, gate_wait_max=top(g), street_cars=int((street[a] > 0).sum()),
                         washes=len(ws), wash_over_30=int((ws > 30).sum()), wash_within_30_pct=pct(ws), wash_wait_max=top(ws), wash_due_over_30=int((v[i, 17] > 30).sum()), bays=len(bs), bay_over_30=int((bs > 30).sum()),
                         riders_served_8am_10pm_pct=round(float(riders[k]), 2), flat=int((soc_in[i] <= 0.05).sum()), under_5=int((soc_in[i] < 5).sum()), over_60=int((w > 60).sum())))
    m = day >= 0
    H = dict(zip(("out", "asked", "met", "inside", "parked_out", "waiting", "charging", "held"), hours.T))
    turns = (done - gate)[m & (done >= 0)]
    return dict(fleet=n, seed=r.seed, days=rows, **(dict(guests=dict(cars=r.guests, charges_a_night=round(tot[10] / D, 1), same_night_pct=round(100 * tot[12] / max(tot[11], 1), 1), by_the_next_pct=round(100 * tot[13] / max(tot[11], 1), 1), most_nights_late=int(tot[14]), not_done=int(tot[10] - tot[11]), post_hours_a_night=round(tot[15] / 60 / D, 1))) if r.guests else {}), visits_a_car=round(m.sum() / n / D, 3), kwh_a_car=round(tot[1] / n / D, 1), miles_a_car=round(tot[0] / n / D, 1), posts_charging=round(tot[2] / 1440 / D, 2), posts_held=round(tot[3] / 1440 / D, 2),
                gate_to_ready_mean=round(float(turns.mean()), 1), most_inside=int(tot[4]), riders_served_pct=round(100 * H["met"].sum() / H["asked"].sum(), 2), hours_working_a_car=round(H["met"].sum() / n / D, 2),
                states_pct={k: round(100 * float(x), 2) for k, x in zip(STATES, states / states.sum())}, lowest_battery_at_gate=round(float(soc_in[m].min()), 1),
                why={WHY[k]: [round(float((m & (why == k)).sum()) / D, 1), round(float(soc_called[m & (why == k)].mean()), 1), round(float(np.median(soc_called[m & (why == k)])), 1)] for k in range(len(WHY)) if (m & (why == k)).any()},
                called_at_median=round(float(np.median(soc_called[m])), 1))


def read(r: Rules, n: int, v: np.ndarray, hours, states, tot, trace) -> dict:
    """The measured day's figures. A wait runs from asking (at the gate, or when the work before it ended) to the start of the work. A car at its calling line that stood
    parked in the city before it was called was waiting for a post already: those minutes are part of its wait for a charge."""
    m0, end = (r.days - 1) * 1440, r.days * 1440
    why, soc_called, called, gate, soc_in, asked, plug, wash, bay, done, left = v[:, :11].T
    day = gate >= m0
    ask = day & (asked >= 0)
    again = v[:, 13][day & (v[:, 13] >= 0)]                 # a post failed under the car: from the cut to its next post, a wait of its own
    street = np.concatenate([np.maximum(v[:, 14][ask], np.maximum(v[:, 15][ask], 0) if r.count_due else 0), np.zeros(len(again))])
    at_gate = np.concatenate([np.where(plug[ask] >= 0, plug[ask], end) - asked[ask], again])     # asked: at the gate, plus any minutes in a wash or service bay on the way
    waits = street + at_gate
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
        "street_mean": mean(street), "street_max": pct(street, 100), "street_cars": int((street > 0).sum()), "gate_wait_mean": mean(at_gate), "gate_wait_max": pct(at_gate, 100),
        "gate_within_30_pct": round(100 * float(np.mean(at_gate <= 30)), 1) if len(at_gate) else 100.0,
        "stock_pct": [round(float(tot[8]), 2), round(float(tot[9]), 2)], "flat": int((soc_in[day] <= 0.05).sum()), "under_5": int((soc_in[day] < 5).sum()),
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
    r = s["rules"]
    ahead = r.get("look_ahead_h", 0)
    kw = dict(days=1, tick=max(1, round(r["minutes_a_tick"])), target=r["charge_target_pct"], air_mean=r.get("air_mean_c", 19.8), plan_burn_kw=r.get("plan_burn_kw", 6.5), standby_kw=r.get("standby_kw", 0.5),
              cooled_pack=bool(r.get("battery_cooled_while_charging")), look_ahead_h=ahead, ahead_max_battery=r.get("ahead_max_pct", 100.0), timer_h=r.get("checkin_h", 0),
              demand=r.get("riders") or {4: "friday", 5: "saturday", 6: "sunday"}.get(datetime.fromisoformat(s["from"]).astimezone(ZoneInfo("America/Chicago")).weekday(), "midweek"))
    if kw["demand"] in DOW:
        kw["next_day"] = (DOW.index(kw["demand"]) + 1) % 7 + 1      # the engine's plan of a Friday evening sees the Saturday
    kw["miles_a_day"] = 143.0 * r.get("work_kmh", 16.8) / 16.8
    kw.update(early_min=r.get("early_min", 5.0), ahead_slack_min=r.get("ahead_slack_min", 30.0), ahead_spare_posts=r.get("ahead_spare_posts", 3.0), ahead_rush_only=bool(r.get("ahead_rush_only", 0)),
              call_by=r.get("return_by_pct", 0.0), call_by_waits=r.get("return_by_waits", 0.0))           # the return percentage, from rules 12 on
    if "night_calls" in r:                                  # the days before rules 7 all called cars home at night that no rider needed
        kw["night_surplus"] = bool(r["night_calls"])
    ten = r.get("rules", 0) >= 10                           # until rules 9 the engine's gate held a car with dirty sensors in the city while the depot looked busy. The scorer counts that wait from rules 9 on, so this model does too
    kw.update(sensor_book=ten and bool(r.get("sensor_call", 1)), soil_early=r.get("sensor_early", 0.0) if ten else 0.0, soil_here=r.get("clean_here_from", 0.20), count_due=r.get("rules", 0) >= 9, code_wait_min=r.get("code_wait_min", 240.0))
    if r.get("rules", 0) < 7:                               # the line for a post was the engine's own
        kw.update(wait_floor_min=90.0, line_order=0)
    if not r.get("late_cars"):                              # the days before rules 6
        kw.update(late_trips=0.0, code_wait_min=0.0, delay_reserve_min=0.0)
    if r.get("whatif_computer_15"):
        kw["accessory_kw"] = 1.5
    if s.get("drives_home"):                                # rain and cold bring more delays on the way home, by the twin's own card of that day
        kw["weather"] = s["drives_home"]["factor"]
    return kw


def check_day(path: str, s: dict) -> tuple[list[str], dict]:
    """One finished day of the engine (its cars in `path`, its score `s`) played again sixteen times: the two lines of the comparison, and its row."""
    when, said, begin = datetime.fromisoformat, [], json.load(open(path))
    kw = of_day(s)
    rows = [run(Rules(start=path, seed=k, **kw)) for k in range(1, 17)]
    left = [run(Rules(start=path, seed=k, **kw), end=True) for k in range(1, 17)]
    cap = {k: v[0] for k, v in MODELS.items()}
    stock = [100 * sum(x["soc"] / 100 * cap[x["model"]] for x in c) / sum(cap[x["model"]] for x in c) for c in left]
    mean = lambda k: sum(x[k] for x in rows) / len(rows)
    span = lambda xs, f="{:.0f}": f"{f.format(sum(xs) / len(xs))} ({f.format(min(xs))} to {f.format(max(xs))})"
    c, day = s["charge_wait"], when(s["from"]).astimezone(ZoneInfo("America/Chicago")).strftime("%A")
    used = round(s["kwh_per_car"] - s["battery_stock_change_kwh_per_car"], 1)      # what the cars used that day, as in this model: what the chargers gave, and what the batteries lost
    name = f"{day} {kw['air_mean']:g} C | {s['fleet']} | {s['run'][:8]}"
    said.append(f"{name} | engine | {c['mean']} | {c['p95']} | {c['max']} | {c['within_30_pct']}% of {c['n']} | {s['visits']} | {s['posts_charging']} | {used} | {s['battery_stock_pct'][1]}")
    said.append(f"{name} | fast | {span([x['wait_mean'] for x in rows], '{:.1f}')} | {span([x['wait_p95'] for x in rows])} | {span([x['wait_max'] for x in rows])} | "
          f"{span([x['within_30_pct'] for x in rows], '{:.1f}')}% of {span([x['charges'] for x in rows])} | {span([x['visits'] for x in rows])} | {span([x['posts_charging'] for x in rows], '{:.1f}')} | "
          f"{span([x['kwh_a_car'] for x in rows], '{:.1f}')} | {span(stock, '{:.1f}')}")
    # riders: 97% of what they ask for, or of what the same cars would give them with a charger for every car, where that is less (a cold day, thirsty cars): as sweep.py's holds_day
    short = min(x["riders_served_8am_10pm_pct"] for x in rows) < 97 or "riders, 8 AM to 10 PM" in (s.get("fails_on") or [])
    reach = [run(Rules(start=path, seed=k, **dict(kw, posts=max(60, s["fleet"]), wash_bays=40, service_bays=20)))["riders_served_8am_10pm_pct"] for k in range(1, 17)] if short else [100.0] * 16
    ok = [min(x["within_30_pct"], x["wash_within_30_pct"]) >= 95 and x["riders_served_8am_10pm_pct"] >= 0.97 * y and not x["flat"] for x, y in zip(rows, reach)]
    usual = [run(Rules(start=path, seed=k, **dict(kw, weather=1.0))) for k in range(1, 17)] if kw.get("weather", 1.0) > 1.05 else []          # the same day with the delays of a mild, dry one
    full_ok = bool(s["pass"] or (s.get("fails_on") == ["riders, 8 AM to 10 PM"] and s["rider_hours_met_8am_10pm_pct"] >= 0.97 * sum(reach) / 16))
    ends = dict(avg=round(sum(stock) / len(stock), 1), least=round(min(stock), 1), most=round(max(stock), 1))
    row = (dict(fleet=s["fleet"], day=day, seed=int(s["db"].removeprefix("ottoq_cap_normal_day_").split("_")[1]), air_c=kw["air_mean"], rules=s["rules"].get("rules"), run=s["run"],
                     full=dict(avg=c["mean"], p95=c["p95"], max=c["max"], within=c["within_30_pct"], charges=c["n"], visits=s["visits"], washes=s["washes"], kwh_a_car=used, battery_end=s["battery_stock_pct"][1], own_cars=all("use" in x for x in begin["cars"]), riders=s.get("rider_hours_met_8am_10pm_pct"), **{"pass": full_ok}),
                     fast=dict(avg=round(mean("wait_mean"), 2), p95=round(mean("wait_p95")), max=round(mean("wait_max")), within=round(mean("within_30_pct"), 1), within_least=float(min(x["within_30_pct"] for x in rows)),
                               within_most=float(max(x["within_30_pct"] for x in rows)), charges=round(mean("charges")), visits=round(mean("visits")), washes=round(mean("wash_jobs")), kwh_a_car=round(float(mean("kwh_a_car")), 1), battery_end=ends, passes=sum(map(bool, ok)), plays=len(ok), **({"passes_usual_delays": sum(min(x["within_30_pct"], x["wash_within_30_pct"]) >= 95 and x["riders_served_8am_10pm_pct"] >= 0.97 * y and not x["flat"] for x, y in zip(usual, reach))} if usual else {}), riders=round(float(mean("riders_served_8am_10pm_pct")), 1), riders_with_a_charger_each=round(float(sum(reach) / 16), 1) if short else None)))
    return said, row


def check(scores: str = "", starts: str = "", out: str = "") -> None:
    """Play the engine's finished days again from the same cars at 6 AM, sixteen times each, and set the answers side by side.
    starts/ holds the cars (engine_start.py), one file a day; scores.jsonl the engine's answers (score_day.py). --out writes them for capacity_table.py."""
    when = lambda s: datetime.fromisoformat(s)
    days = {}
    for x in map(json.loads, open(scores or os.path.join(HERE, "scores.jsonl"))):
        if "rules" in x:                                      # the newest row of a day wins; a weekend is one run and three days
            days[x["db"], when(x["from"])] = x
    done = []
    print("day | cars | run | | average wait | 95th | longest | within 30 | visits | posts charging | kWh a car used | battery at the end")
    todo = []
    for path in sorted(glob.glob(os.path.join(starts or os.path.join(HERE, "starts"), "*.json"))):
        begin = json.load(open(path))
        s = days.get((begin["db"], when(begin["at"])))
        if s is None:
            continue
        todo.append((path, s))
    with concurrent.futures.ProcessPoolExecutor(max(1, min(4, os.cpu_count() or 1))) as pool:          # the same plays with the same chances, side by side
        for said, row in pool.map(check_day, *zip(*todo)):
            print("\n".join(said), flush=True)
            done.append(row)
    if out:
        json.dump(sorted(done, key=lambda x: (x["rules"] or 0, x["fleet"], x["run"], x["day"])), open(out, "w"), indent=1, default=float)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("what", choices=["check", "day"])
    ap.add_argument("--fleet", type=int, default=500)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--engine", action="store_true")
    ap.add_argument("--set", action="append", default=[])
    ap.add_argument("--scores", default="")
    ap.add_argument("--starts", default="")
    ap.add_argument("--out", default="")
    a = ap.parse_args()
    if a.what == "check":
        return check(a.scores, a.starts, a.out)
    kind, kw = {f.name: f.type for f in fields(Rules)}, {}
    for s in a.set:
        k, x = s.split("=", 1)
        kw[k] = x if kind[k] == "str" else x.lower() in ("1", "true") if kind[k] == "bool" else int(x) if kind[k] == "int" else float(x)
    r = Rules.engine(fleet=a.fleet, seed=a.seed, **kw) if a.engine else replace(Rules(), fleet=a.fleet, seed=a.seed, **kw)
    print(json.dumps(run(r), indent=1))


if __name__ == "__main__":
    main()

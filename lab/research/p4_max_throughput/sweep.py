#!/usr/bin/env python3
"""Sweep the fast model over fleets, weeks, seasons, inputs and ways of calling cars home, and find the largest fleet that holds.

One fleet works every day, so it is judged on days that follow each other without a break: each day has its own weather, rain and riders of its day of the
week, and what one day leaves undone is still there the next morning. (Until rules 6 each kind of day was played after days like itself, and an average
Tuesday to Thursday stood for the week. That named 625 cars. The same 625 cars fall behind on the first weekend.)

The pass line is Chase's: no charge or service waits longer than 30 minutes. A day holds when at least 95 of 100 charges and 95 of 100 washes start within
30 minutes of the minute the car could first have had one, riders get at least 97% of the car-hours that the same cars would give them from 8 AM to 10 PM with a charger and a bay for each car, and no car runs flat.
For a charge that minute is when the car reached the gate. If the car had to stand parked in the city at its calling line first, or drove on with sensors that were
due for a clean, those minutes count too (the second since rules 10: until then such cars were held in the city for hours and no figure showed it).
A size holds in a season when each day of the week holds at least 95 times in 100, and every smaller size does too.
Every size is judged step by step on the same weeks (`judged`): 48 of them, 144 where those leave it open, 336 where those do too. Until rules 11 it was 144 at most: they said 400 cars where 336 and 672 say 375.
A car comes home to charge between 20 and 15% of battery (Chase, 2026-12-31): RULE below. Until rules 11 it came home near 10%.
The two service bays are not judged here: they have about 15 jobs a day, which a few hundred days cannot judge. bays_alone.c does, over 2,000 days.
score_day.py judges a day of the full twin by the same lines, and by a few more that the fast model cannot see.

Usage: python3 sweep.py <name> [name ...]     THREADS=2 for two at a time. Writes sweeps/<name>.json
  weeks        a mild week (about 20 C), a week in July and one in January, by fleet size: runs of 12 weeks without a break
  returns      what each owner's return percentage costs: the largest fleet with cars called home from 20 down to 10%, 20 to 15, 25 to 20 ... 45 to 40, or at exactly 15, 20 or 30%, in a mild week, in July and in January
  year         18 Nashville years, day after day, by fleet size;   year_measured_heat: the same days with the cabin's heat as measured on two standing cars, for four sizes
  policy       what each habit of OTTO-Q's planner is worth over mild weeks
  target       the same weeks with cars charged to 90% and to 80%
  inputs       one input at a time set to another value;   miles, mix, january, data: the same for miles a day, the kinds of car, the cold and unloading data
  surge        10 to 80 cars called home in the same minute, and an evening without a transformer, by fleet size
  simple       the engine's simple rule, without the planner: a car comes home from 20% down while a charger stands open for it, and at 15% at the latest. The largest fleet in each season, and the live twin's 116 cars.
               And the largest fleets, this rule's and the planner's, with the reserve that the live engine keeps (10% and 0.20 points a minute, not the lab's 5%)
  unplanned    the rule's own size in mild weeks with the planner, with the simple rule and with neither, all on the same 144 weeks: the days of the week on which planning tells
  limit        the rule with one of its parts changed: no planner and no early call, early calls at any hour and not only before a rush, a car at 15% that works on until its charger is about to open, a daily check, no early sensor clean
  all_weeks    the sizes at the edge of each season on all 672 weeks that were drawn to judge them, 336 of them by two separate checks inside this project: each set by itself and all together, and every day that was missed
  kind         three things that the twin leaves out or takes the easy way, turned around: the drive back to the riders, due washes that call no car, dirt that dries off a parked car
  edge         the sizes at the edge again: only the charge changes (each car its own charging speed and thirst; 3% longer; a quicker change of cars)
  wear         the sizes around the edge with batteries that hold 4% and 10% less than new ones
  crowds       the most cars that can come home in the same minute, for every third hour of a Wednesday and of a Saturday, with 95 in 100 of them on a charger within 30 minutes, and within 10
  range        the inputs of TOGETHER off at the same time: 32 sets of inputs, each drawn between a low and a high end, and the largest fleet that holds with each set
  cases        the same sets on 48 other weeks: in how many of them a fleet holds. Needs range.json
"""
import json
import math
import os
import random
import sys
from concurrent.futures import ThreadPoolExecutor

import fast_model as f

WEEK = ("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")
SETTLE = 4                      # a run begins on a Thursday and is measured from the Monday after

# Nashville by month: days, mean of a day's air and how far one day lies from the mean (C), wet days in 100. The twin's own weather (ottoq_feed_plan: NOAA normals and the station's daily record)
MONTHS = [(31, 4.2, 6.1, 35), (28, 6.3, 5.7, 38), (31, 10.8, 5.3, 37), (30, 16.0, 4.6, 37), (31, 20.7, 3.7, 38), (30, 25.1, 2.6, 36), (31, 27.1, 2.1, 33), (31, 26.5, 2.4, 30), (30, 22.8, 3.3, 26), (31, 16.5, 4.3, 27),
          (30, 10.2, 4.9, 30), (31, 5.9, 5.5, 37)]
SEASON = {"mild": (20.0, 3.0, 28), "july": MONTHS[6][1:], "january": MONTHS[0][1:]}
RAIN = (.3, .4, .5, 1, 1.3, 1.8, 2.3, 2.9, 3.7, 4.7, 6, 7.5, 9.3, 10.9, 12.7, 15.1, 20.1, 24.8, 35.4, 60)      # mm on a wet day, twenty equal parts


def calendar(season: str, days: int, seed: int) -> list[dict]:
    """Days in a row from a Thursday: "year" goes through the months from January. A cold day follows a cold day (ar1_phi of the twin's own weather plan). Rain and cold
    bring more delays on the way home (the twin's rule: delay); that rain also slows charging or brings more riders is not in it, and that it dirties the sensors only with `rain_soil`."""
    rng, out, near = random.Random(seed), [], 0.0
    months = [m for m, (n, *_) in enumerate(MONTHS, 1) for _ in range(n)]
    for k in range(days):
        m = months[(k - SETTLE) % 365] if season == "year" else None
        mean, sd, wet = MONTHS[m - 1][1:] if m else SEASON[season]
        near = 0.72 * near + math.sqrt(1 - 0.72 ** 2) * rng.gauss(0, 1)
        air, mm = round(mean + sd * near, 1), rng.choice(RAIN) if rng.random() * 100 < wet else 0.0
        out.append(dict(day=WEEK[(3 + k) % 7], month=m, air=air, rain_mm=mm, delay=round(1 + 0.6 * min(1, max(0, (5 - air) / 15)) + min(1, mm / 15), 2), burn=round(min(13.0, 6.5 + 0.33 * max(0.0, 18 - air)), 2)))
    return out


def holds_day(x: dict) -> bool:
    """Riders: 97% of the hours that the same cars would give them on the same day in a depot with a charger for every car, 40 wash bays and 20 service bays (`riders_no_limit`, see chain; 100, what they ask for, where they get 97% of that anyway).
    One tolerance for every kind of car: until 2026-12-30 thirstier cars had one point and the others three."""
    return bool(min(x["within_30_pct"], x["wash_within_30_pct"]) >= 95 and x["riders_served_8am_10pm_pct"] >= 0.97 * x.get("riders_no_limit", 100) and not x["flat"])


def chain(job: tuple) -> dict:
    """One fleet over one run of days."""
    kw, n, season, seed, days = job
    cal = calendar(season, SETTLE + days, seed)
    rules = dict(dict(fleet=n, seed=seed, days=len(cal), settle_days=SETTLE, demand=cal[-1]["day"], airs=tuple(c["air"] for c in cal), wxs=tuple(c["delay"] for c in cal),
                      burns=tuple(c["burn"] + kw.get("plan_burn_kw", 6.5) - 6.5 for c in cal), dirts=tuple(1 + kw.get("rain_soil", 0.0) * c["rain_mm"] for c in cal)), **{k: v for k, v in kw.items() if k not in ("plan_burn_kw", "rain_soil")})
    y = f.run_days(f.Rules(**rules))
    if any(x["riders_served_8am_10pm_pct"] < 97 and min(x["within_30_pct"], x["wash_within_30_pct"]) >= 95 for x in y["days"]):      # is it the depot, or the cars themselves (a cold weekend night)?
        for x, z in zip(y["days"], f.run_days(f.Rules(**dict(rules, posts=max(60, n), wash_bays=40, service_bays=20)))["days"]):
            x["riders_no_limit"] = z["riders_served_8am_10pm_pct"]
    for x, c in zip(y["days"], cal[SETTLE:]):
        assert x["day"] == c["day"]
        x.update(month=c["month"], air=c["air"], rain_mm=c["rain_mm"], holds=holds_day(x))
    return y


def share(xs: list, what: str = "holds") -> float:
    return round(100 * sum(bool(x[what]) for x in xs) / len(xs), 1)


def figures(xs: list) -> dict:
    """The days of one size, or some of them."""
    c, w, z = (sum(x[k] for x in xs) for k in ("charges", "washes", "sensors"))      # sensors: the cars that came because their sensors were due
    return dict(days=len(xs), days_hold=sum(x["holds"] for x in xs), days_hold_pct=share(xs), charges_a_day=round(c / len(xs), 1), visits_a_day=round(sum(x["visits"] for x in xs) / len(xs), 1),
                within_30_pct=round(100 * (1 - sum(x["over_30"] for x in xs) / c), 2), wait_mean=round(sum(x["wait_mean"] * x["charges"] for x in xs) / c, 2), wait_p95=round(sum(x["wait_p95"] for x in xs) / len(xs), 1),
                longest=round(sum(x["wait_max"] for x in xs) / len(xs), 1), longest_median=round(sorted(x["wait_max"] for x in xs)[len(xs) // 2], 1), longest_any_day=max(x["wait_max"] for x in xs), over_60_pct=round(100 * sum(x["over_60"] for x in xs) / c, 2),
                worst_day_within_30_pct=min(x["within_30_pct"] for x in xs), gate_within_30_pct=round(sum(x["gate_within_30_pct"] * x["charges"] for x in xs) / c, 2), waited_in_the_city_a_day=round(sum(x["street_cars"] for x in xs) / len(xs), 2),
                over_30_a_day=round(sum(x["over_30"] + x["wash_over_30"] for x in xs) / len(xs), 2), days_nobody_over_30_pct=round(100 * sum(x["wait_max"] <= 30 and x["wash_wait_max"] <= 30 for x in xs) / len(xs), 1),
                days_riders_under_97_pct=share([dict(holds=x["riders_served_8am_10pm_pct"] < 97) for x in xs]), washes_a_day=round(w / len(xs), 1), wash_within_30_pct=round(100 * (1 - sum(x["wash_over_30"] for x in xs) / max(1, w)), 2), wash_due_within_30_pct=round(100 * (1 - sum(x["wash_due_over_30"] for x in xs) / max(1, w)), 1), riders_pct=round(sum(x["riders_served_8am_10pm_pct"] for x in xs) / len(xs), 2),
                sensor_calls_a_day=round(z / len(xs), 1), sensor_within_30_pct=round(100 * (1 - sum(x["sensor_over_30"] for x in xs) / max(1, z)), 2), sensor_wait_mean=round(sum(x["sensor_wait_mean"] * x["sensors"] for x in xs) / max(1, z), 2),
                sensor_held_mean=round(sum(x["sensor_held_mean"] * x["sensors"] for x in xs) / max(1, z), 1), sensor_held_max=max(x["sensor_held_max"] for x in xs),
                flat=sum(x["flat"] for x in xs), under_5_a_day=round(sum(x["under_5"] for x in xs) / len(xs), 2))


def together(ys: list) -> dict:
    """The runs of one size."""
    xs = [x for y in ys for x in y["days"]]
    out = dict(fleet=ys[0]["fleet"], **figures(xs), week={d: figures([x for x in xs if x["day"] == d]) for d in WEEK})
    out["holds"] = min(v["days_hold_pct"] for v in out["week"].values()) >= 95
    for k in ("visits_a_car", "kwh_a_car", "miles_a_car", "posts_charging", "posts_held", "gate_to_ready_mean", "riders_served_pct", "hours_working_a_car", "called_at_median"):
        out[k] = round(float(sum(y[k] for y in ys)) / len(ys), 2)
    out["most_inside"], out["lowest_battery_at_gate"] = max(y["most_inside"] for y in ys), min(y["lowest_battery_at_gate"] for y in ys)
    out["states_pct"] = {k: round(sum(y["states_pct"][k] for y in ys) / len(ys), 2) for k in ys[0]["states_pct"]}
    why: dict = {}
    for y in ys:
        for k, (c, mean, mid) in y["why"].items():
            a = why.setdefault(k, [0.0, 0.0, 0.0]); a[0] += c; a[1] += c * mean; a[2] += c * mid
    out["why"] = {k: [round(c / len(ys), 1), round(m / c, 1), round(q / c, 1)] for k, (c, m, q) in sorted(why.items(), key=lambda kv: -kv[1][0]) if c}      # a day, and the battery at the call: average, middle
    return out


STEPS = (range(100, 104), range(700, 708), range(900, 916))      # runs of 12 weeks: 48 weeks, 96 more, 192 more. The same for every rule, every size and every change, so that no two tables judge one size on different weeks


def clear(least: int, weeks: int) -> bool:
    """Is it clear whether a size holds, when its weakest day of the week holds `least` times in so many weeks? The mark is 95 in 100. A size whose weakest day holds just 95 times in 100
    is turned down before the 336 weeks once or twice in a hundred times, and let through early two or three times in a hundred."""
    return least <= {48: 40, 144: 130}.get(weeks, -1) or (weeks == 144 and least >= 142)


def judged(kw: dict, n: int, pool, season: str = "mild") -> dict:
    """One size, played until it is clear whether it holds: 48 weeks, then 144, then 336. `weeks` says how many it took."""
    ys = []
    for some in STEPS:
        ys += list(pool.map(chain, [(kw, n, season, s, 84) for s in some]))
        x = together(ys)
        if clear(min(v["days_hold"] for v in x["week"].values()), 12 * len(ys)):
            break
    return dict(x, weeks=12 * len(ys))


def said(x: dict) -> str:
    return ("holds" if x["holds"] else "fails") + f" {[v['days_hold'] for v in x['week'].values()]} of {x['weeks']}; {x['days_hold_pct']}% of days, average wait {x['wait_mean']}"


def largest(rows) -> int:
    """The largest fleet that holds, with every smaller one played holding too."""
    best = 0
    for x in sorted(rows, key=lambda x: x["fleet"]):
        if not x["holds"]:
            break
        best = x["fleet"]
    return best


def climb(kw: dict, start: int, pool, season: str = "mild", step: int = 25, seeds=()) -> list[dict]:
    """Sizes a step apart around the limit: up while they hold, down until one does, and one more below it. Each size is `judged`; `seeds` names the runs instead (sweep.py range)."""
    rows, n = {}, start
    while 25 <= n <= 1500:
        x = rows[n] = dict(together(list(pool.map(chain, [(kw, n, season, s, 84) for s in seeds]))), weeks=12 * len(seeds)) if seeds else judged(kw, n, pool, season)
        far = 4 * step if (x["days_hold_pct"] == 100 and x["wait_mean"] < 0.4) or x["days_hold_pct"] < 40 else 2 * step if x["days_hold_pct"] < 75 else step
        up = n + (far if x["holds"] else step)
        if x["holds"]:
            over = [k for k in rows if k > n and not rows[k]["holds"]]
            if over and min(over) - n <= step:
                break
            n = min(up, min(over) - step) if over else up
        else:
            under = [k for k in rows if k < n and rows[k]["holds"]]
            if under and n - max(under) <= step:
                break
            n = max(n - far, max(under) + step) if under else n - far
            if n < 25 and min(rows) > 25:
                n = 25
    return sorted(rows.values(), key=lambda x: x["fleet"])


NEAR = dict(night_surplus=False, timer_h=0.0)                               # no call at night because riders need fewer cars, and no daily check. In every rule here a car whose sensors are due is called at once
RULE = dict(NEAR, call_by=15.0, look_ahead_h=24.0, ahead_max_battery=20.0, ahead_slack_min=240.0, ahead_spare_posts=0.0, soil_early=0.25)      # the lab's rule from rules 12 on (Chase, 2026-12-31: "Recalling between 15 to 20%"): from 20% down OTTO-Q picks the minute when a rush would
# catch the car, and at 15% the car is called at once, whatever the chargers do. For a sensor clean it may be called early from 0.25 of dirt (due at 0.35)
OLD = dict(NEAR, look_ahead_h=24.0, ahead_max_battery=20.0, soil_early=0.25)      # rules 9 to 11: near 10% for the next opening, + early when a rush would catch the car, at 20% at most
WAITS = dict(RULE, call_by_waits=1.0)                                       # as RULE, and a car at 15% works on until its charger is about to open
NEVER = dict(NEAR, call_by=15.0, timing_appointment=False)                  # no planner and no early call: each car at 15%
SIMPLE = dict(NEVER, open_by=20.0)                                          # the engine's simple rule, as draft 0897 writes it into the ladder: from 20% down while a charger stands open for the car, at 15% at the latest
POLICY = {
    "1 waves at night as OTTO-Q calls today, but at 15% (today's line is 40 to 45%)": dict(timing_appointment=False, call_by=15.0),
    "2 at 15%, without the night waves": dict(NEVER),
    "3 from 20% down while a charger stands open, at 15% at the latest (the engine's simple rule, draft 0897)": dict(SIMPLE),
    "4 from 20% down when a rush is ahead, at 15% at the latest (the lab's rule)": dict(RULE),
    "5 as 4, and a car at 15% works on until its charger is about to open": dict(WAITS),
    "6 the rule until rules 11: near 10%, + early when a rush is ahead, at 20% at most": dict(OLD),
}
INPUTS = {
    "base": dict(), "10 min of charger change-over, not 5.7": dict(before_charge=5.0, after_charge=5.0, plan_before=5.0, plan_after=5.0),
    "3 chargers down, not 1.4": dict(posts_down=3.0), "no charger ever down": dict(posts_down=0.0), "28 chargers": dict(posts=28), "40 chargers": dict(posts=40),
    "no car late on its way home": dict(late_trips=0.0), "30 drives home in 100 late, not 18": dict(late_trips=0.30),
    "computer 0.7 kW, not 1.0": dict(accessory_kw=0.7), "computer 1.5 kW": dict(accessory_kw=1.5, plan_burn_kw=7.0), "computer 2 kW": dict(accessory_kw=2.0, plan_burn_kw=7.5),
    "a car parked in the city 1.0 kW, not 0.5": dict(standby_kw=1.0), "a car parked in the city 1.5 kW": dict(standby_kw=1.5), "a car parked in the depot 0.5 kW, not 0, and charged again at 90%": dict(inside_kw=0.5),
    "one tenth of the energy lost in charging, not 0": dict(charge_loss=0.10),
    "0.31 kWh a mile to move, not 0.28": dict(kwh_mile=0.31), "0.35 kWh a mile": dict(kwh_mile=0.35), "riders counted by their hours, not their trips": dict(riders_by="hours"),
    "riders ask for 80% of the fleet at the peak, not 90%": dict(peak=0.80), "home within 10 km, not 5": dict(home_radius_km=10.0), "wash every day, not every third": dict(wash_every_days=1.0),
    "10 min a wash, not 6.5": dict(wash_min=10.0), "no other parking needed": dict(yard_legal=False), "riders report 10% of the cars a day as dirty, not 3": dict(flag_trips=0.13, flag_inside=0.77), "no camera looks for dirt, only riders report it": dict(flag_trips=0.03, flag_inside=0.7),
    "twice the repairs": dict(fault_trips=0.0440, post_fault_trips=0.0454, bay_a_day=0.0546), "every fault needs a service bay": dict(fault_trips=0.0447, post_fault_trips=0.0, bay_a_day=0.0553),
    "every message calls the car home too (rain, a software update that waits)": dict(post_fault_trips=0.0428),
    "a car works on with 1 or 2 small error codes, as in the live twin": dict(fault_trips=0.0100, code_trips=0.0109, post_fault_trips=0.0, bay_a_day=0.0314),
    "the engine's order at the chargers, not first come first served": dict(wait_floor_min=90.0, line_order=0),
    "no car home for dirty sensors alone": dict(soil_per_km=0.0), "sensors dirty twice as fast": dict(soil_per_km=0.0032), "a sensor clean due at 0.50 of dirt, not 0.35": dict(soil_home=0.50, soil_early=0.40),
    "sensors cleaned only when due, never early": dict(soil_early=0.0), "cars with dirty sensors held until the chargers have room, as OTTO-Q does today": dict(sensor_book=False, soil_early=0.0),
    "rain dirties the sensors by the twin's own rule (1 + 0.5 x mm)": dict(rain_soil=0.5), "... by a tenth of it": dict(rain_soil=0.05),
    "each drive home misses its planned minutes by a quarter": dict(drive_error=0.25), "the same, and a car keeps 7% for the gate, not 5%": dict(drive_error=0.25, floor=7.0, call_at=10.5),
    "each drive home misses its planned minutes by half, and a car keeps 10%": dict(drive_error=0.50, floor=10.0, call_at=13.5),
    "the plan knows only the average drive home, not where each car is, and a car keeps 8%": dict(own_drive=False, floor=8.0, call_at=11.5),
    "batteries that hold 4% less than new ones": dict(battery_holds=0.96), "batteries that hold 10% less": dict(battery_holds=0.90),
}
MIX = {"half Ojai, half I-PACE (Waymo)": dict(mix="waymo"), "all I-PACE": dict(mix="ipace"), "all I-PACE, called from 30% down, not 20%": dict(mix="ipace", ahead_max_battery=30.0), "all Ojai": dict(mix="ojai"), "all Model Y": dict(mix="modely"), "all Zoox": dict(mix="zoox"),
       "all Cybercab (48 kWh, 0.10 kWh a mile to move, 0.5 kW computer)": dict(mix="cybercab", kwh_mile=0.10, accessory_kw=0.5), "lab mix, the I-PACE's last 20% in 74 min, not 52": dict(mix="lab_slow_ipace"),
       "lab mix, the I-PACE's last 20% in 120 min": dict(mix="lab_slowest_ipace"),
       "lab mix, the I-PACEs charged to 90% at most": dict(ipace_target=90.0), "half Ojai, half I-PACE (Waymo), the I-PACEs charged to 90% at most": dict(mix="waymo", ipace_target=90.0), "all I-PACE, charged to 90% at most": dict(mix="ipace", ipace_target=90.0)}
# Jaguar's recall of February 2026 covers I-PACEs of 2020 and 2021. Its letter to the owners of the 2021 cars with Waymo's driving system asks them to charge to 90% at most, and to charge and park outside, away from
# structures, until a first software update is in. The update then holds the car at 90% until the final repair, which Jaguar does not have yet (NHTSA campaign 26V-067, letter of 2026-03-30,
# https://static.nhtsa.gov/odi/rcl/2026/RIONL-26V067-8347.pdf, read 2026-12-31). The twin's I-PACEs are of 2023 to 2026: none of them is recalled. This is a what-if
# the cabin's heat is the engine's formula, 0.15 kW a degree. Two cars held at 22 C while they stood still in the U.S. Department of Energy's cold chamber (Program Record of 12 September 2024, table 2,
# https://www.energy.gov/sites/default/files/2024-10/Impact_of_Cold_Ambient_Temperature_on_BEV_Performance_v15_TechEditFinal_12Sep2024__0.pdf, read 2026-12-30) drew 1.8 and 2.9 kW at -7 C, 3.4 and 3.7 at
# -18 C, and 0.4 or less for all else: 0.08 to 0.11 kW a degree. A car whose doors open all day needs more than that
JANUARY = {"base": dict(), "the cabin's heat as measured on two standing cars": dict(cabin=0.65), "the cabin's heat half as much again": dict(cabin=1.5), "a car warms its battery on the way home": dict(warm_battery=True),
           "charge to 80%": dict(target=80.0), "all three: the measured heat, a warm battery and 80%": dict(cabin=0.65, warm_battery=True, target=80.0)}
ARMS = {       # name: season, where to start, rules
    "policy": ("mild", 375, POLICY),
    "target": ("mild", 425, {f"charge to {t:.0f}%": dict(RULE, target=t) for t in (100.0, 90.0, 80.0)}),
    "inputs": ("mild", 375, {k: dict(RULE, **v) for k, v in INPUTS.items()}),
    "miles": ("mild", 375, {f"{m} miles a car a day on a midweek day": dict(RULE, miles_a_day=float(m)) for m in (100, 125, 143, 157, 172, 208)}),
    "mix": ("mild", 375, {k: dict(RULE, **v) for k, v in MIX.items()}),
    "january": ("january", 125, {k: dict(RULE, **v) for k, v in JANUARY.items()}),
    "data": ("mild", 375, {f"a car keeps its charger {m} minutes at least, to unload its data": dict(RULE, post_min=float(m)) for m in (45, 60, 90)}),
}
# These inputs off at the same time (the mix of cars, the charge target, the cold and the early calls stay as they are): the low end, the value used, the high end. A draw is a triangle between them, spread evenly over each input (a Latin hypercube)
TOGETHER = {
    "miles_a_day": (125, 143, 170), "kwh_mile": (0.25, 0.28, 0.33), "accessory_kw": (0.6, 1.0, 1.6), "standby_kw": (0.3, 0.5, 1.0), "charge_minutes": (0.90, 1.0, 1.20), "changeover_minutes": (0.8, 1.0, 1.6), "posts_down": (0.5, 1.4, 3.0),
    "late_trips": (0.10, 0.18, 0.30), "home_radius_km": (3.0, 5.0, 10.0), "wash_every_days": (1.5, 3.0, 5.0), "wash_min": (5.0, 6.5, 10.0), "repairs": (0.5, 1.0, 2.0), "flag_trips": (0.02, 0.06, 0.13),
    "soil_per_km": (0.0008, 0.0016, 0.0032), "battery_holds": (0.90, 1.0, 1.0),
}
SIZES = {"mild": (200, 300, 350, 375, 400, 425, 450, 500, 550, 600), "july": (300, 350, 375, 400, 425, 450, 500), "january": (75, 100, 116, 125, 150, 200, 250, 300, 350, 400)}      # 116: the fleet of the live twin


def weeks(pool) -> dict:
    out = {}
    for season, sizes in SIZES.items():
        rows = [judged(RULE, n, pool, season) for n in sizes]
        out[season] = dict(rules=RULE, holds=largest(rows), rows=rows)
        show(f"a week, {season}", rows, sizes)
    return out


WINDOWS = [(10, 20, ""), (15, 20, ""), (20, 25, ""), (25, 30, ""), (30, 35, ""), (35, 40, ""), (40, 45, ""), (15, 25, ""), (15, 30, ""), (15, 20, "works on"), (15, 15, ""), (20, 20, ""), (30, 30, "")]      # (the latest, the earliest battery). 40 to 45 is where the live twin calls today. The same number twice: an owner names one number, which is kept exactly, so no car is called early for a charge
START = {"mild": 375, "july": 375, "january": 125}


def returns(pool) -> dict:
    """What an owner's return percentage costs. With each window OTTO-Q picks the minute from the upper battery down when a rush is ahead, and calls the car at once at the lower one. "10 to 20" is the rule until rules 11: near 10%, for the next opening."""
    rows = []
    for season, start in START.items():
        for low, high, also in WINDOWS:
            kw = dict(OLD) if low == 10 else dict(WAITS if also else RULE, call_by=float(low), ahead_max_battery=float(high))
            mine = climb(kw, start, pool, season)
            rows += [dict(x, season=season, latest=low, earliest=high, also=also, rules=kw) for x in mine]
            print(f"{season}, {low} to {high}%{', ' + also if also else ''}: {largest(mine)} cars; " + "; ".join(f"{x['fleet']} {said(x)}" for x in mine), flush=True)
    return dict(windows=WINDOWS, rows=on_all_weeks(rows, pool))


def on_all_weeks(rows: list, pool) -> list:
    """The owners' table on the weeks of the main table (`all_weeks`) wherever it is close. A size whose weakest day of the week holds 93 to 97.4 times in 100 on 336 weeks is played on all 672,
    and where that moves the edge up the next size is judged too, until one fails."""
    rows, runs, about = list(rows), [s for some in ALL_WEEKS.values() for s in some], ("season", "latest", "earliest", "also", "rules")
    least = lambda x: min(v["days_hold"] for v in x["week"].values())
    for key in dict.fromkeys(tuple(x[k] for k in about[:4]) for x in rows):
        while True:
            for i, x in enumerate(rows):
                if tuple(x[k] for k in about[:4]) == key and x["weeks"] == 336 and 0.93 <= least(x) / 336 <= 0.974:
                    y = together(list(pool.map(chain, [(x["rules"], x["fleet"], x["season"], s, 84) for s in runs])))
                    rows[i] = dict(y, weeks=12 * len(runs), **{k: x[k] for k in about})
                    print(f"{key}: {x['fleet']} cars, {least(x)} of 336 -> {said(rows[i])}", flush=True)
            mine = [x for x in rows if tuple(x[k] for k in about[:4]) == key]
            best = largest(mine)
            if best == 0 or any(x["fleet"] == best + 25 for x in mine):
                break
            rows.append(dict(judged(mine[0]["rules"], best + 25, pool, key[0]), **{k: mine[0][k] for k in about}))
            print(f"{key}: {best + 25} cars {said(rows[-1])}", flush=True)
    return rows


def year(pool, sizes=(150, 200, 225, 250, 275, 300, 325, 350, 375, 400, 450), years: int = 18, **more) -> dict:
    """Each year is a run of 365 days with its own weather. The winter decides, and one winter is not like the next: the first 3 years drawn had a January 1.9 C too warm and no day under -10 C,
    so there are 18, whose winters are the normal one on average (5.4 C). `year_measured_heat` plays the same days with the cabin's heat as measured on two standing cars (see JANUARY)."""
    rows, months = [], {}
    for n in sizes:
        ys = list(pool.map(chain, [(dict(RULE, **more), n, "year", 500 + s, 365) for s in range(years)]))
        x = together(ys)
        x["month"] = {m: figures([q for y in ys for q in y["days"] if q["month"] == m]) for m in range(1, 13)}
        bad = [[not q["holds"] for q in y["days"]] for y in ys]
        x["longest_bad_run_days"] = max(max((len(r) for r in "".join("x" if b else " " for b in q).split()), default=0) for q in bad)
        rows.append(x)
        print(f"{n} cars: {x['days_hold_pct']:5.1f}% of days hold, {x['within_30_pct']:5.1f}% of charges start within 30 minutes, average wait {x['wait_mean']:5.1f}; months " + " ".join(f"{m}:{v['days_hold_pct']:.0f}" for m, v in x["month"].items()) + f"; longest run of bad days {x['longest_bad_run_days']}", flush=True)
    return dict(rules=dict(RULE, **more), years=years, rows=rows)


def drawn(x: dict) -> dict:
    """The rules of the fast model for one set of inputs. charge_minutes, changeover_minutes and repairs are factors on the values used."""
    c, r = x["changeover_minutes"], x["repairs"]
    return dict(RULE, **{k: v for k, v in x.items() if k not in ("charge_minutes", "changeover_minutes", "repairs")}, charge_loss=1 - 1 / x["charge_minutes"], before_charge=2.0 * c, after_charge=3.7 * c, plan_before=2.0 * c, plan_after=3.0 * c,
                fault_trips=0.0220 * r, post_fault_trips=0.0227 * r, bay_a_day=0.0326 * r, plan_burn_kw=6.5 + max(0.0, x["accessory_kw"] - 1.0))


def spread(out: list) -> dict:
    """The middle and the ends of the sets, and which input moves the answer most: the rank correlation of each with the fleet that holds."""
    got = sorted(x["holds"] for x in out)
    at = lambda q: got[min(len(out) - 1, int(q * len(out)))]
    rank = lambda v: [sorted(v).index(z) + (v.count(z) - 1) / 2 for z in v]
    def corr(a, b):
        ma, mb = sum(a) / len(a), sum(b) / len(b)
        return round(sum((p - ma) * (q - mb) for p, q in zip(a, b)) / math.sqrt(max(1e-9, sum((p - ma) ** 2 for p in a) * sum((q - mb) ** 2 for q in b))), 2)
    moves = {k: corr(rank([x["inputs"][k] for x in out]), rank([x["holds"] for x in out])) for k in TOGETHER}
    return dict(median=at(0.5), one_in_ten_below=at(0.1), one_in_ten_above=at(0.9), least=got[0], most=got[-1], moves=dict(sorted(moves.items(), key=lambda kv: -abs(kv[1]))))


def together_off(pool, sets: int = 32) -> dict:
    """The largest fleet that holds in a mild week when these inputs are off at once. charge_minutes, changeover_minutes and repairs are factors on the values used."""
    rng, col = random.Random(2026), {}
    for k, (a, m, b) in TOGETHER.items():
        u = [(i + rng.random()) / sets for i in range(sets)]
        rng.shuffle(u)
        col[k] = [round(a + math.sqrt(q * (b - a) * (m - a)) if q < (m - a) / (b - a) else b - math.sqrt((1 - q) * (b - a) * (b - m)), 4) for q in u]
    out = []
    for i in range(sets):
        x = {k: v[i] for k, v in col.items()}
        kw = drawn(x)
        rows = climb(kw, 350, pool, seeds=(100, 101))
        out.append(dict(inputs=x, holds=largest(rows), kwh_a_car=round(rows[0]["kwh_a_car"], 1), rows=[{k: z[k] for k in ("fleet", "days", "days_hold", "within_30_pct", "wait_mean")} for z in rows]))
        print(f"set {i + 1}: {out[-1]['holds']} cars, {out[-1]['kwh_a_car']} kWh a car a day", flush=True)
    done = dict(ranges=TOGETHER, sets=out, **spread(out))
    print({k: v for k, v in done.items() if k not in ("sets", "ranges")}, flush=True)
    return done


def cases(pool) -> dict:
    """The sets of `range` once more, each on 48 other weeks (runs 1100 to 1103) from the size that `range` found: down until a size holds, up until one does not. In how many of the sets a fleet holds says what may be promised."""
    r = json.load(open(os.path.join(f.HERE, "sweeps", "range.json")))
    def one(x: dict) -> dict:
        kw, seen, n = drawn(x["inputs"]), {}, max(100, x["holds"])
        while n >= 100 and n not in seen:
            y = together([chain((kw, n, "mild", 1100 + s, 84)) for s in range(4)])
            seen[n] = {k: y[k] for k in ("fleet", "days", "days_hold", "within_30_pct", "wait_mean", "holds")}
            n += 25 if y["holds"] else -25
        rows = [seen[k] for k in sorted(seen)]
        print(f"{x['holds']} cars on 24 weeks, {largest(rows)} on 48 others", [(z["fleet"], z["days_hold"]) for z in rows], flush=True)
        return dict(inputs=x["inputs"], holds=largest(rows), before=x["holds"], rows=rows)
    out = list(pool.map(one, r["sets"]))
    sizes = range(min(x["holds"] for x in out), max(x["holds"] for x in out) + 26, 25)
    done = dict(ranges=TOGETHER, weeks=48, sets=out, held={n: sum(x["holds"] >= n for x in out) for n in sizes}, **spread(out))
    print({k: v for k, v in done.items() if k not in ("sets", "ranges")}, flush=True)
    return done


def further(kw: dict, sizes, pool, tell: str, **more) -> list[dict]:
    """These sizes, each `judged`, and then on, 25 cars at a time, until one size holds and the next one does not."""
    todo, mine = [*sizes], []
    while todo:
        n = todo.pop(0)
        mine.append(dict(judged(kw, n, pool), **more))
        print(f"{tell}, {n} cars: {said(mine[-1])}, called at {mine[-1]['called_at_median']}, visits a car {mine[-1]['visits_a_car']}, kWh {mine[-1]['kwh_a_car']}, riders {mine[-1]['riders_pct']}", flush=True)
        if not todo:
            todo = [n for n in [open_edge({y["fleet"]: y["holds"] for y in mine})] if n]
    return sorted(mine, key=lambda y: y["fleet"])


def edge(pool, sizes=(350, 375, 400)) -> dict:
    """How close the edge is: only the charge changes. The full twin deals each car its own charging speed and thirst; here all cars of a model are alike."""
    ways = [("as the sweeps have it", {}), ("each car its own charging speed and thirst, the averages as they are", dict(own_charge=True, own_use=True)), ("a change of cars half a minute shorter, as the full twin's days have it", dict(after_charge=3.0)),
            ("every charge 3% longer", dict(charge_loss=1 - 1 / 1.03)), ("every charge 3% longer, and each car its own speed and thirst", dict(own_charge=True, own_use=True, own_charge_level=1.0, own_use_level=1.0))]
    return dict(sizes=sizes, rows=[x for what, more in ways for x in further(dict(RULE, **more), sizes, pool, what, what=what, changed=more)])


ALL_WEEKS = {"weeks": range(100, 104), "limit": range(700, 708), "more": range(900, 916), "reviewer": range(5000, 5008), "second_reviewer": range(9100, 9120)}      # runs of 12 weeks. The first three are STEPS
AT_THE_EDGE = {"mild": (375, 400, 425), "july": (375, 400), "january": (116, 125, 150)}


def all_weeks(pool) -> dict:
    """The sizes at the edge of each season on every week that was drawn to judge them: the 336 of `judged`, 96 that a separate check inside this project drew, and 240 that a second check fixed before the first of them was
    played. Each set by itself and all together, with every day that was missed: the air, the share in time and the longest wait."""
    runs, rows = [(name, run) for name, some in ALL_WEEKS.items() for run in some], []
    for season, sizes in AT_THE_EDGE.items():
        for n in sizes:
            got = list(pool.map(chain, [(dict(RULE), n, season, run, 84) for _, run in runs]))
            by, x = {name: together([y for y, (k, _) in zip(got, runs) if k == name]) for name in ALL_WEEKS}, together(got)
            missed = [dict(set=name, run=run, day=d["day"], air=round(d["air"], 1), rain_mm=d["rain_mm"], charges=d["charges"], within_30_pct=d["within_30_pct"], over_30=d["over_30"], longest=d["wait_max"], wash_within_30_pct=d["wash_within_30_pct"],
                           riders_pct=d["riders_served_8am_10pm_pct"], flat=d["flat"]) for y, (name, run) in zip(got, runs) for d in y["days"] if not d["holds"]]
            rows.append(dict(x, season=season, weeks=12 * len(runs), sets={name: dict(weeks=12 * len(ALL_WEEKS[name]), holds=v["holds"], days_hold={d: q["days_hold"] for d, q in v["week"].items()}) for name, v in by.items()}, missed=missed))
            least = min(x["week"], key=lambda d: x["week"][d]["days_hold"])
            print(f"{season}, {n} cars on all {12 * len(runs)} weeks:", [v["days_hold"] for v in x["week"].values()], f"; {least}s by set:", {k: f"{v['week'][least]['days_hold']} of {12 * len(ALL_WEEKS[k])}" for k, v in by.items()}, "; days missed", len(missed), ", average wait", x["wait_mean"], flush=True)
    return dict(weeks=12 * len(runs), sets={k: 12 * len(v) for k, v in ALL_WEEKS.items()}, rows=rows)


def wear(pool) -> dict:
    """Batteries that hold less than new ones. The twin's own cars are 96% healthy on average, and the engine only slows their charge by it."""
    return dict(rows=[x for left, sizes in ((0.96, (350, 375)), (0.90, (300, 325, 350))) for x in further(dict(RULE, battery_holds=left), sizes, pool, f"batteries that hold {left:.0%} of a new one", battery_holds=left)])


CROWDS = (5, 10, 15, 20, 25, 30, 40, 50, 60, 80)


def crowds(pool, sizes=(300, 350, 375)) -> dict:
    """How many cars may come home at once at any hour: for every third hour of a mild Wednesday and Saturday, the most cars that can all be called home in one minute, on top of the day's own calls, with 95 in 100 of them on a charger within 30 minutes of the gate."""
    rows, most = [], []
    for n in sizes:
        for day in ("wednesday", "saturday"):
            for hour in range(0, 24, 3):
                got, at = {}, 3
                def played(k):
                    if k not in got:
                        cars = CROWDS[k]
                        xs = [x["surge"] for x in pool.map(lambda s: f.run(f.Rules(fleet=n, seed=s, demand=day, days=4, surge_pct=100 * cars / n, surge_empty=False, surge_hour=hour, **RULE)), range(1, 25)) if x["surge"]]
                        c = sum(x["cars"] for x in xs)
                        got[k] = dict(fleet=n, day=day, hour=hour, cars=cars, days=len(xs), called=round(c / len(xs), 1), wait_mean=round(sum(x["wait_mean"] * x["cars"] for x in xs) / c, 1),
                                      within_10_pct=round(100 * sum(x["within_10"] for x in xs) / c, 1), within_30_pct=round(100 * sum(x["within_30"] for x in xs) / c, 1))
                    return got[k]
                k = at
                while 0 <= k < len(CROWDS) and played(k)["within_30_pct"] >= 95:
                    k += 1
                while k >= 0 and (k == len(CROWDS) or played(k)["within_30_pct"] < 95):
                    k -= 1
                j = max(k, 0)
                while j >= 0 and played(j)["within_10_pct"] < 95:
                    j -= 1
                rows += [got[q] for q in sorted(got)]
                most.append(dict(fleet=n, day=day, hour=hour, within_30=CROWDS[k] if k >= 0 else 0, within_10=CROWDS[j] if j >= 0 else 0))
            print(f"{n} cars, {day}, at once with 95 in 100 within 30 minutes (within 10): " + ", ".join(f"{x['hour']}:00 {x['within_30']} ({x['within_10']})" for x in most if x["fleet"] == n and x["day"] == day), flush=True)
    return dict(tried=CROWDS, most=most, rows=rows)


def open_edge(got: dict) -> int:
    """The size to play next: below all of them while none holds, just above the largest that holds while that one is not played. 0 when the edge is closed."""
    fails = min((n for n, ok in got.items() if not ok), default=10 ** 6)
    held = max((n for n in got if n < fails), default=0)
    n = held + 25 if held else min(got) - 25
    return 0 if n in got else n


KIND = {"as it is": {}, "a car drives to the riders first, 11 to 12 minutes after each visit": dict(drive_back=1.0), "a car whose wash is due is called home at once": dict(wash_calls=1.0),
        "and before that, while chargers and wash bays have room": dict(wash_calls=2.0), "a parked car keeps its dirt": dict(dry_parked=0.0), "all three, with the washes planned": dict(drive_back=1.0, wash_calls=2.0, dry_parked=0.0)}


def kind(pool, sizes=(350, 375)) -> dict:
    """Three things that the twin leaves out or takes the easy way, turned around one by one and all together.
    A due wash that calls its car home is played in two ways: called at the very minute, and called ahead as well while chargers and wash bays have room."""
    return dict(sizes=sizes, rows=[x for what, more in KIND.items() for x in further(dict(RULE, **more), sizes, pool, what, what=what, changed=more)])


def limit(pool, sizes=(375, 400)) -> dict:
    """The rule with one of its parts changed. `limit` is the battery at which the look-ahead may call at most, 0 without it."""
    ways = [(20.0, "", dict(RULE)), (0.0, "", dict(NEVER)), (20.0, "at any hour, not only before a rush", dict(RULE, ahead_rush_only=False)), (20.0, "works on", dict(WAITS)),
            (20.0, "daily check", dict(RULE, timer_h=24.0)), (20.0, "no early sensor clean", dict(RULE, soil_early=0.0))]
    return dict(sizes=sizes, rows=[x for most, also, rule in ways for x in further(rule, (200, 225) if not most else sizes, pool, f"early at {most:.0f}% at most{', ' + also if also else ''}", limit=most, also=also, rules=rule)])


def simple(pool) -> dict:
    """The engine's simple rule in each season: what OTTO-Q's planner is worth beside it, and whether the live twin's 116 cars can start with it. Then the edges of both with the engine's own reserve."""
    rows = []
    for season, start in {"mild": 250, "july": 275, "january": 125}.items():
        mine = climb(SIMPLE, start, pool, season)
        mine += [judged(SIMPLE, 116, pool, season)] * (116 not in [x["fleet"] for x in mine])
        rows += [dict(x, season=season, way="simple", reserve="lab") for x in sorted(mine, key=lambda x: x["fleet"])]
        print(f"{season}: {largest([x for x in mine if x['fleet'] != 116])} cars; " + "; ".join(f"{x['fleet']} {said(x)}" for x in mine), flush=True)
    for way, kw, season, sizes in (("simple", SIMPLE, "mild", (250, 275)), ("simple", SIMPLE, "july", (275, 300)), ("simple", SIMPLE, "january", (125, 150)), ("planner", RULE, "mild", (375, 400)), ("planner", RULE, "july", (375, 400)), ("planner", RULE, "january", (125, 150))):
        for n in sizes:
            rows.append(dict(judged(dict(kw, engine_reserve=10.0), n, pool, season), season=season, way=way, reserve="engine"))
            print(f"{season}, the {'planner' if way == 'planner' else 'simple rule'} with the engine's reserve, {n} cars: {said(rows[-1])}", flush=True)
    return dict(rules=SIMPLE, planner=RULE, rows=rows)


def unplanned(pool, fleet: int = 375) -> dict:
    """The size that the rule holds in a mild week, with the planner, with the engine's simple rule and with neither (each car at 15%), each on the same 144 weeks whatever it shows: on which days of the
    week planning tells. `climb` stops at 48 weeks where a size fails clearly, too few to compare a Friday with a Saturday."""
    rows, runs = [], [s for some in STEPS[:2] for s in some]
    for way, kw in (("planner", RULE), ("simple", SIMPLE), ("never early", NEVER)):
        rows.append(dict(together(list(pool.map(chain, [(kw, fleet, "mild", s, 84) for s in runs]))), weeks=12 * len(runs), way=way, rules=kw))
        print(f"{fleet} cars, {way}: {said(rows[-1])}", flush=True)
    return dict(rows=rows)


def surge(pool) -> dict:
    """At 5 PM on a mild weekday (a Wednesday after its Monday and Tuesday) the emptiest cars on the road are all called home in one minute, on top of the day's own calls. How many of them have a charger
    within 30 minutes of the gate, and the largest number at which 95 in 100 do. And a bad evening: one transformer, or the whole site, without power."""
    base, seeds = dict(RULE, demand="wednesday", days=4), range(1, 25)
    rows, most, hours, outage = [], {}, [], []
    many = lambda n, cars, hour: list(pool.map(lambda s: f.run(f.Rules(fleet=n, seed=s, surge_pct=100 * cars / n, surge_empty=False, surge_hour=hour, **base)), seeds))
    for n in (100, 200, 300, 350, 375, 400, 425, 450):
        for cars in (10, 20, 30, 40, 60, 80):
            xs = many(n, cars, 17)
            called = sum(x["surge"]["cars"] for x in xs)
            rows.append(dict(fleet=n, cars=cars, days=len(xs), battery=round(sum(x["why"]["surge"][1] for x in xs) / len(xs), 1), wait_mean=round(sum(x["surge"]["wait_mean"] * x["surge"]["cars"] for x in xs) / called, 1),
                             wait_max=round(sum(x["surge"]["wait_max"] for x in xs) / len(xs)), within_10_pct=round(100 * sum(x["surge"]["within_10"] for x in xs) / called, 1),
                             within_30_pct=round(100 * sum(x["surge"]["within_30"] for x in xs) / called, 1), whole_day_within_30_pct=round(sum(x["within_30_pct"] for x in xs) / len(xs), 1)))
            if rows[-1]["within_30_pct"] >= 95 and most.get(n, 0) == max([0] + [r["cars"] for r in rows[:-1] if r["fleet"] == n]):
                most[n] = cars
            most.setdefault(n, 0)
        print(f"{n} cars: {most[n]} at once with 95 in 100 of them on a charger within 30 minutes; " + ", ".join(f"{r['cars']}: {r['wait_mean']} min, {r['within_30_pct']:.0f}%" for r in rows if r["fleet"] == n), flush=True)
    for n, cars in ((300, 20), (375, 10)):
        for hour in range(0, 24, 3):
            xs = [x["surge"] for x in many(n, cars, hour) if x["surge"]]
            hours.append(dict(fleet=n, cars=cars, hour=hour, days=len(xs), wait_mean=round(sum(x["wait_mean"] * x["cars"] for x in xs) / sum(x["cars"] for x in xs), 1), within_30_pct=round(100 * sum(x["within_30"] for x in xs) / sum(x["cars"] for x in xs), 1)))
        print(f"{n} cars, {cars} at once: " + ", ".join(f"{r['hour']}:00 {r['within_30_pct']:.0f}%" for r in hours if r["fleet"] == n), flush=True)
    for day in ("wednesday", "saturday"):
        for what, kw in {"one transformer out for 4 hours": dict(trip_posts=5, trip_hours=4.0), "every charger out for 1 hour": dict(trip_posts=30, trip_hours=1.0)}.items():
            for n in (200, 250, 300, 325, 350, 375, 400, 425):
                xs = list(pool.map(lambda s: f.run(f.Rules(fleet=n, seed=s, **dict(base, demand=day), **kw)), seeds))
                ok = [holds_day(x) and x["never_plugged"] < 0.5 for x in xs]
                outage.append(dict(what=what, day=day, fleet=n, days=len(xs), days_hold=sum(ok), within_30_pct=round(sum(x["within_30_pct"] for x in xs) / len(xs), 1), worst_day_within_30_pct=min(x["within_30_pct"] for x in xs),
                                   wait_mean=round(sum(x["wait_mean"] for x in xs) / len(xs), 1), wait_max=round(sum(x["wait_max"] for x in xs) / len(xs)), riders_pct=round(float(sum(x["riders_served_8am_10pm_pct"] for x in xs)) / len(xs), 1),
                                   lowest_battery_any_day=min(x["lowest_battery_at_gate"] for x in xs)))
            print(f"{day}, {what}: " + ", ".join(f"{r['fleet']} cars {r['within_30_pct']:.1f}% ({r['days_hold']} of {r['days']} days hold)" for r in outage if r["what"] == what and r["day"] == day), flush=True)
    return dict(most_at_once=most, rows=rows, hours=hours, outage=outage)


def show(name: str, rows: list[dict], sizes=()) -> None:
    best = largest(rows)
    print(f"\n{name}: holds {best}")
    for x in rows:
        if x["fleet"] in (best, best + 25, *sizes):
            w = ", ".join(f"{k} {c:.0f}@{q:.0f}" for k, (c, m, q) in list(x["why"].items())[:5])
            print(f"  {x['fleet']:4d} {x['days_hold']:3d} of {x['days']} days ({' '.join(str(v['days_hold']) for v in x['week'].values())} of {x['week']['monday']['days']})  in30 {x['within_30_pct']:5.1f}  avg {x['wait_mean']:5.1f}  95th {x['wait_p95']:4.0f}  longest {x['longest_median']:3.0f}  "
                  f"wash30 {x['wash_within_30_pct']:5.1f}  riders {x['riders_pct']:5.1f}  chargers {x['posts_charging']:4.1f}  visits/car {x['visits_a_car']:.2f}  kWh {x['kwh_a_car']:.0f}  called at {x['called_at_median']:.0f}  {w}")
    sys.stdout.flush()


def main() -> None:
    folder = os.path.join(f.HERE, "sweeps")
    os.makedirs(folder, exist_ok=True)
    f.lib()
    clean = lambda o: o.item() if hasattr(o, "item") else str(o)
    with ThreadPoolExecutor(int(os.environ.get("THREADS", 4))) as pool:
        for name in sys.argv[1:]:
            print(f"\n=== {name}", flush=True)
            to = os.path.join(folder, name + ".json")
            whole = {"weeks": weeks, "returns": returns, "year": year, "year_measured_heat": lambda p: year(p, (225, 275, 325, 375), cabin=0.65), "surge": surge, "range": together_off, "cases": cases, "simple": simple, "unplanned": unplanned, "limit": limit, "kind": kind, "all_weeks": all_weeks, "edge": edge, "wear": wear, "crowds": crowds}
            if name in whole:
                done = whole[name](pool)
                json.dump(done, open(to + ".part", "w"), indent=0, default=clean)
            else:
                season, start, arms = ARMS[name]
                done = {}
                for arm, kw in arms.items():
                    rows = climb(kw, start, pool, season)
                    show(arm, rows)
                    done[arm] = dict(rules=kw, season=season, holds=largest(rows), rows=rows)
                    json.dump(done, open(to + ".part", "w"), indent=0, default=clean)
            os.replace(to + ".part", to)


if __name__ == "__main__":
    main()

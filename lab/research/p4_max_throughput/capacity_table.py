#!/usr/bin/env python3
"""The capacity table: how many cars the standard depot looks after, one fleet for every day of a week.

Three tests, and a size must pass them all:
  the fast model  48 weeks of the season for each size, four runs of 12 weeks without a break, each day with its own weather and other chances (sweeps/weeks.json,
                  sweep.py weeks). The sizes at the edge of a mild week have 144 weeks (the first line of sweeps/limit.json): those 48 and 96 more. A size
                  holds when each day of the week holds at least 95 times in 100. What a Saturday leaves undone is still there on Sunday.
  the full twin   lab days played minute by minute by production's engine with the lab's planner (scores.jsonl). A day counts when it was run from the
                  committed files at one minute a tick (run_p4.sh --step 1), under the newest rules of those files (their number is RULES in run_p4.sh, and
                  each run keeps the one it had). The newest row of a day wins, so every figure has the run it came from. A weekend takes three hours.
  the two bays    a calculation of thousands of days of the two service bays alone (sweeps/bays_alone.txt, the block "The rules here"): of the jobs that come by themselves
                  (repairs, tires, upkeep that had fallen due) at most 5 in 100 may wait over 30 minutes. About 12 such jobs come in a day, so a day cannot tell 5 in
                  100 from 15. The full days are the check on that calculation: all base days within 50 cars of a size together, how many of their jobs were late, and
                  the range that count leaves open (Wilson, 95 in 100, drawn 1.4 times wider: jobs come in bunches, and days of one seed share their random events).

  arm       the rules of the day: when a car is called home, the charge target, and any lab dial that is not at its own default. The base arm is the one the headline
            uses: a car that only needs a charge comes home near 10%, or early, at 20% at most, when a rush for the chargers would catch it (run_p4.sh --rule
            ahead); to 100%.
  passes    in the full twin a size is judged on all its days of the season together: of all its charges, of all its washes, and of all its jobs, at least 95 in 100
            started within 30 minutes. Everything else a day must do (nobody left at the gate, nobody short or with work open, riders served) it must do on every one
            of them. The fleet's battery may end a Friday or a Saturday lower than it began: the days after it have to pay that back, and they are played too.
  largest   the largest fleet that the full twin played and that passes every test, with no smaller size failing any.
  first_that_fails   the smallest size that fails a test, and which.
  few       the largest size, up to that one, at which fewer than one car a day waits over 30 minutes for anything: posts and washes from the fast model's days,
            the service bays from the long calculation.
  year      18 Nashville years, day after day, in the fast model: the share of their days that each size holds, and the share of its charges that start within
            30 minutes (sweeps/year.json, sweep.py year).
  limit     the sizes at the edge again over 144 weeks: only the rule for calling a car home before it is near 10% changes (sweeps/limit.json, sweep.py limit). A rule that
            fails at the smallest of them goes on down until a size holds.
  all_weeks how near the mark the size stands: the three sizes at the edge on every mild week that was drawn to judge them, 672 in all, 336 of them by two separate checks inside this project
            (sweeps/all_weeks.json, sweep.py all_weeks). The mark itself is read on 144 of them.
  easy      three things that the twin leaves out or takes the easy way, turned around: the drive back to the riders, due washes that call no car home, dirt that dries off a parked
            car (sweeps/kind.json, sweep.py kind, 144 weeks a size).
  planning  what each way of calling a car home is worth (sweeps/policy.json, 48 weeks a size), judged on 144 weeks at its edge (sweeps/limit.json and sweeps/ways.json).
  range     the largest fleet in a mild week when the inputs of its list are off at the same time: 32 cases, each with its own set of inputs, in the fast model, chargers and
            wash bays only. Drawn by sweep.py range, judged on 48 other weeks by sweep.py cases (sweeps/cases.json). `held`: in how many of the cases a fleet holds.
  plan_with, promise   the size to plan with, which holds in at least half of those cases, and the size to promise, which holds in at least 9 of 10 of them, while nobody has measured the inputs.
  margin    what one small error at the edge does: `checks` has the largest size for each by itself (each car its own charging speed and energy use, every charge 3% longer: sweeps/edge.json),
            and batteries that hold 4% less than new ones (sweeps/wear.json).
  codes     the faults of the full twin's days, how fast each called its car home, and what the two service bays carry by where a fault is put right (sweeps/bays_alone.txt).
  sensors   what the rule for dirty sensors is worth: the same fleet with the gate that OTTO-Q has today, with no early cleans, and with rain that dirties them (sweeps/inputs.json).
  any_hour  the most cars that can be called home in one minute, for every third hour of a mild Wednesday and Saturday (sweeps/crowds.json, sweep.py crowds).
  work      the hours that all cars of a size work for riders in a day, in the fast model. More cars work more hours, also past the size that holds: the 30 minutes set the size, not
            the income. `money` is an estimate: those hours at the price the project's own margin ledger has for one (db/migrations/0569), from one operator's public figures.
  A season that the full twin has not played stands in the table with the fast model's answer alone (holds_in_the_fast_model) and no `largest`.

Writes capacity.json (what the cockpit's Capacity tab and findings/P4.sql carry) and capacity.md.
Usage: python3 -I capacity_table.py [--scores scores.jsonl] [--surge surge.jsonl] [--out-dir .] [--any]     (--any: also 5-minute days)
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
CT = ZoneInfo("America/Chicago")
PASS = 95.0
STOCK = 2.5           # points of battery: how far under its start a fleet may end one day by chance (score_day.py)
OVER = {"charge": "charge", "wash": "wash", "bay": "service bay"}      # a level's name for a kind of job, and score_day.py's
MONTH = {1: "January", 7: "July", 9: "mild"}
SEASON = {"mild": "mild week", "july": "July week", "january": "January week"}      # sweep.py's names, and the table's
ORDER = list(SEASON.values())
LATE_EVENING = range(14, 19)      # the hours from 8 PM to 1 AM, in a day that begins at 6 AM
DAYS = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
AIR = {"mild week": 20, "July week": 27.1, "January week": 4.2}                      # the average air of the season's days
USUAL_AIR = {1: 4.2, 7: 27.1, 9: 19.8}             # the full twin's day of that month (run_p4.sh)
# dials that say what KIND of day it is or follow from it, so they name no arm
OF_THE_DAY = {"air_mean_c", "plan_burn_kw", "rules", "real_week"}
BASE = {"look_ahead_h": 24, "ahead_max_pct": 20, "ahead_rush_only": 1, "checkin_h": 0, "night_calls": 0, "charge_target_pct": 100}
INPUT = {             # sweep.py's names of the inputs that are off together, for the reader of the table
    "miles_a_day": "miles a car a day, midweek", "kwh_mile": "energy to move the car a mile, kWh", "accessory_kw": "computer and sensors, kW", "standby_kw": "a parked car in the city, kW", "charge_minutes": "minutes of a charge, against those used",
    "changeover_minutes": "minutes to change cars at a charger, against the 5.7 used", "posts_down": "broken chargers at a time", "late_trips": "share of the drives home that meet a delay", "home_radius_km": "how far from the depot cars work, km",
    "wash_every_days": "days between two washes of a car", "wash_min": "minutes of a wash", "repairs": "repairs, against those used", "flag_trips": "reports of a dirty car, a car a day",
    "soil_per_km": "dirt on the sensors a km (a car comes home at 0.35)", "battery_holds": "what a battery holds, against a new one",
}
FARE = (16, 24)       # dollars for an hour that a car works: ottoq_margin_prices, revenue_per_deployed_car_hour (0569: $350 million a year over about 2,500 cars, reported in December 2025), low and high. Before any cost
old_rules = lambda rows: "The days under older rules are here for comparison only. Until rules 9 OTTO-Q could hold a car with dirty sensors out in the city, which eased the chargers. Under rules 5 no car is late on its way home, and OTTO-Q calls cars early at up to 35% battery." if min(x["rules"] or 0 for x in rows) < max(10, max(x["rules"] or 0 for x in rows)) else ""
NEAR = 50             # cars: engine days within this many cars of a size are read together for the service bays
WORDS = {                                            # what a dial of the lab files means, when a day changes it
    "whatif_all_waymo": lambda v: "one operator's two car models, half each", "whatif_ipace_slow": lambda v: "one car model takes 2 hours for its last 20%",
    "whatif_no_planning": lambda v: "no planner: each car comes home near 10% battery, whatever the chargers do", "whatif_todays_calls": lambda v: "cars come in waves at night as today, but at 10% battery",
    "whatif_computer_15": lambda v: "each car's computer uses 1.5 kW, not 1", "standby_kw": lambda v: f"a parked car uses {v:g} kW, not 0.5",
    "work_kmh": lambda v: f"{round(143 * v / 16.8):g} miles a car a day, not 143",
    "late_cars": lambda v: "no car is late on its way home", "code_wait_min": lambda v: f"a third small trouble code waits for a free bay, {v / 60:g} hours at most" if v else "a third small trouble code calls a car at once",
    "sensor_call": lambda v: "a car with dirty sensors is called only while the chargers have room, as OTTO-Q does today", "sensor_early": lambda v: f"a car comes early for a sensor clean from {v:g} of dirt" if v else "no car comes early for a sensor clean",
    "clean_here_from": lambda v: f"sensors are cleaned on a visit from {v:g} of dirt",
    "delay_reserve_min": lambda v: "a car keeps 5% at the gate in any weather",
    "early_min": lambda v: f"a car comes at most {v:g} minutes before its charger is free, not 15", "ahead_slack_min": lambda v: f"a busy hour is prepared {v:g} minutes ahead, not 60",
}
# How the cars are called home, step by step: the arm of sweeps/policy.json, and its words for the reader of the table
CALLS = [("1", "Cars come in waves at night, as the software calls them today, but at 10% battery. Today it calls them at 40 to 45%"),
         ("2", "Each car comes home at 10% battery, and nothing looks at the chargers first"),
         ("3", "OTTO-Q calls each car near 10% battery, when a charger will be free for it"),
         ("4", "Some cars also come early, at 20% battery or less, before the chargers fill up: the rule of this table"),
         ("5", "Cars also come up to an hour early when a charger is open, at 25% battery or less"),
         ("6", "The same, at 35% battery or less, with a check of each car once in 24 hours and calls at night")]
THE_RULE = "4"
# What every day here stands on, for the reader of the table (the cockpit draws these as they are: short, plain sentences). Where each comes from:
# README.md, "What the number stands on".
ASSUMES = [
    "Each car drives about 143 miles on a midweek day and about 180 on a Saturday. Over the week that is about 150 miles a day, and {miles} with the drives home. {energy}",
    "At the busiest hour of a midweek day, riders ask for 90% of the fleet. The hours follow a month of real trips in Chicago.",
    "On Friday and Saturday evenings riders ask for more cars than there are. What they ask above 90% of the fleet does not count.",
    "The fleet has the live twin's mix of cars. No operator has this exact mix. The top charging speed of 2 car models is an assumption.",
    "A car that only needs a charge comes home near 10% battery. OTTO-Q calls many of these cars early, at 20% or less, before the chargers fill up. {early}Today's software does not do this yet.",
    "A car also comes home when its sensors are dirty, when a rider or the cabin camera reports a mess, or with a fault. That can be at any battery, and the car charges on the same visit.",
    "The twin calls a car for a sensor clean at 35% dirt. Before a rush for the chargers, a car can come at 25% dirt. {often}Each visit cleans the sensors.",
    "Rain does not dirty the sensors in these days. The twin has a rule for that, but an error in its program stops it. If rain sends cars home, a wet day holds far fewer cars.",
    "In cold air a car comes home a little earlier, so that it can stand 90 minutes in traffic. After 48 hours OTTO-Q calls a car in any case.",
    "A car is at most 5 km from the depot when OTTO-Q calls it.",
    "On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.",
    "OTTO-Q knows how many minutes each drive home takes, except for those delays.",
    "A wait ends when the car has its charger. The robot then needs 2 minutes to connect it.",
    "Time in a wash bay or a service bay before a charge is not a wait for a charger.",
    "Each car charges to 100%.",
    "Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.",
    "The computer and the sensors of a car use 1 kW. A parked car in the city uses 0.5 kW. A car in the depot is switched off.",
    "To heat or cool a car takes 0.5 kW. Each degree Celsius below 17 °C or above 27 °C takes 0.15 kW more.",
    "A robot connects the charger and cleans the cabin at the charger. The robots do not break down.",
    "A car is washed about every third day, on a visit that it makes anyway. A wash takes 6.5 minutes. If a wash comes due while the car is out, the car gets it on its next visit. That time does not count as a wait. {due}",
    "A charger gives up to 350 kW. The site has power for every charger at full speed, and the chargers lose no energy.",
    "Each charger breaks down about once in 2 days. So 1 or 2 of the 30 are out at a time. Half of the repairs take less than 1 hour, and 1 in 20 takes more than 7 hours.",
    "At night riders need few cars, and most cars park away from the depot. The depot has places for 131 cars.",
    "In the fast model each day has its own weather. The full twin's days that count for a size are dry, with the average air of their season.",
    "Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. Today's software does not do this yet.",
    "About 1 car in 100 breaks down each day, and about 1 in 700 has a collision. Each goes to a service bay before it works again. A car that has to be towed after a collision works no more in the full twin. The first rate is an assumption.",
    "Each fault calls its car home at once, and no car leaves the depot with one. On the full twin's days each car had a fault about once in 3 weeks, with the breakdowns. Nobody publishes a real rate.",
    "About half of the faults end at the charger: the robot cleans a lens, the system starts again, or a technician looks at the car. The others need a service bay.",
    "A message is not a fault, for example a software update that waits. It calls no car home. Its work is done on the next visit.",
    "Riders report 3 of 100 cars a day as dirty, and the cabin camera finds as many more. Each of these cars comes home at once. Both rates are assumptions.",
    "A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. 1 car in 5 also gets new brakes then, for 90 minutes more. A service bay needs 3 minutes to change cars.",
    "Technicians and parts are there day and night.",
    "The time for a car to send its driving data is not in these days.",
    "A car that leaves can take a rider at once. The minutes of the drive back to the riders do not count. {back}",
    "Cars never block one another inside the depot, and there is no line at the gate itself.",
]


def bays_alone(path: str, block: str = "The rules here:") -> list[dict]:
    """The long calculation of the two service bays, by fleet size: its first block is the rules of these files, and each other block changes one thing."""
    out, here = [], False
    for line in open(path):
        if line.startswith(block):
            here = True
            continue
        if here and not line.strip():
            break
        if not here:
            continue
        m = re.match(r"\s*(\d+) cars\s+came by themselves\s+([\d.]+) a day,\s+([\d.]+)% over 30 min.*?,\s+([\d.]+) min on average, ([\d.]+) a day late \| upkeep a day: ahead\s+([\d.]+), fell due\s+([\d.]+) \| bays busy\s+(\d+)%", line)
        if m:
            f, came, late, avg, a_day, ahead, due, busy = map(float, m.groups())
            out.append({"fleet": int(f), "jobs_a_day": came, "late_pct": late, "avg": avg, "late_a_day": a_day, "ahead_a_day": ahead, "busy_pct": busy})
        elif (m := re.match(r"\s*(\d+) cars\s+the bays cannot keep up", line)):
            out.append({"fleet": int(m[1]), "jobs_a_day": None, "late_pct": 100.0, "avg": None, "late_a_day": None, "ahead_a_day": None, "busy_pct": 100.0})
    if not out:
        raise SystemExit(f"no block '{block}' in {path}")
    if not block.startswith("The rules here:") and out == [b for b in bays_alone(path) if b["fleet"] in {x["fleet"] for x in out}]:
        raise SystemExit(f"the block '{block}' in {path} is the same as the rules here, line for line: it was not calculated")
    return out


def bays_days(path: str) -> int:
    """How many days each line of that calculation stands on: its first line says it."""
    m = re.search(r"([\d,]+) days a line", open(path).readline())
    if not m:
        raise SystemExit(f"{path} does not say how many days a line has")
    return int(m[1].replace(",", ""))


def mark(bays: list[dict]) -> int | None:
    """The fleet at which 5 in 100 of the bays' own jobs start later than 30 minutes, on a straight line between two sizes, to the nearest ten. None if the sizes played do not reach both sides of it."""
    bad = next((i for i, b in enumerate(bays) if b["late_pct"] > 100 - PASS), None)
    if not bad:
        return None
    a, b = bays[bad - 1], bays[bad]
    return int((a["fleet"] + (100 - PASS - a["late_pct"]) / (b["late_pct"] - a["late_pct"]) * (b["fleet"] - a["fleet"])) / 10 + 0.5) * 10


def mark_words(bays: list[dict]) -> str:
    """The same in words, where the sizes played do not reach both sides of the mark: under the smallest of them, or over the largest."""
    n = mark(bays)
    return str(n) if n else f"under {bays[0]['fleet']}" if bays[0]["late_pct"] > 100 - PASS else f"over {bays[-1]['fleet']}"


def bay_share(bays: list[dict], fleet: float, k: str = "late_pct") -> float | None:
    """The calculated value at any size, on a straight line between the two sizes beside it; None where the bays cannot keep up."""
    lo = max((b for b in bays if b["fleet"] <= fleet), key=lambda b: b["fleet"], default=bays[0])
    hi = min((b for b in bays if b["fleet"] >= fleet), key=lambda b: b["fleet"], default=bays[-1])
    a, b = lo[k], hi[k]
    if a is None or b is None:
        return None
    return a if lo is hi or a == b else a + (b - a) * (fleet - lo["fleet"]) / (hi["fleet"] - lo["fleet"])


def leaves_open(late: int, n: int) -> tuple[float, float]:
    """The range of true shares that `late` of `n` leaves open (Wilson, 95 in 100), 1.4 times wider: the jobs come in bunches, and days of one seed share events."""
    if not n:
        return 0.0, 100.0
    z, p = 1.96 * 1.4, late / n
    mid, half = (p + z * z / (2 * n)) / (1 + z * z / n), z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return round(100 * max(0.0, mid - half), 1), round(100 * min(1.0, mid + half), 1)


def kind(s: dict) -> str:
    d = datetime.fromisoformat(s["from"]).astimezone(CT)
    off = s["rules"].get("air_mean_c", USUAL_AIR.get(d.month, 0)) - USUAL_AIR.get(d.month, 0)
    return ("cold " if off < -1 else "hot " if off > 1 else "") + f"{MONTH.get(d.month, d.strftime('%B'))} week"


def arm(s: dict, usual: dict) -> str:
    """The rules in words. "" is the base arm."""
    r, out = s["rules"], []
    alone = r.get("whatif_todays_calls") or r.get("whatif_no_planning")             # these two say it all by themselves
    if not alone:
        if not r.get("look_ahead_h"):
            out.append("no early calls before a busy hour")
        elif r.get("ahead_max_pct") != BASE["ahead_max_pct"]:
            out.append(f"early calls at {r['ahead_max_pct']:g}% battery or less")
        if r.get("look_ahead_h") and not r.get("ahead_rush_only"):
            out.append("and up to an hour early when a charger is open")
        if r.get("checkin_h"):
            out.append(f"a check each {r['checkin_h']:g} hours")
        if r.get("night_calls"):
            out.append("calls at night for cars that riders do not need")
    if r["charge_target_pct"] != BASE["charge_target_pct"]:
        out.append(f"cars charge to {r['charge_target_pct']:g}%")
    if not r.get("battery_cooled_while_charging"):
        out.append("warm air slows a charge as in the live twin")
    for k, v in r.items():
        if k in OF_THE_DAY or k in BASE or (k in ("early_min", "sensor_early") and r.get("whatif_no_planning")):
            continue
        if k.startswith("whatif_"):
            if v:
                out.append(WORDS[k](v))
        elif k in usual and v != usual[k]:
            out.append(WORDS[k](v) if k in WORDS else f"{k} {v:g}")
    return ", ".join(out)


def wait(w: dict | None) -> dict | None:
    return None if not w or not w.get("n") else {"n": w["n"], "avg": w["mean"], "p95": w["p95"], "max": w["max"], "within": w["within_30_pct"]}


def level(s: dict, usual: dict) -> dict:
    h = s["hours_pct"]
    return {
        "fleet": s["fleet"], "run": s["run"], "day": datetime.fromisoformat(s["from"]).astimezone(CT).strftime("%A"), "seed": int(s["db"].removeprefix("ottoq_cap_normal_day_").split("_")[1]), "arm": arm(s, usual), "pass": s["pass"], "fails_on": s["fails_on"],
        "charge": wait(s["charge_wait"]), "at_gate": wait(s["gate_wait"]), "in_city": wait(s["street_wait"]), "wash": wait(s["wash_wait"]), "bay": wait(s["bay_wait"]), "bay_came": wait(s.get("bay_wait_not_planned") or s["bay_wait"]), "bay_late": s["bay_over_30_not_planned"], "every_job_within": s["any_wait_within_30_pct"], "over": s["over_30_by_job"], "by_model": {o: wait(w) for o, w in s["charge_wait_by_model"].items()},
        "gate_to_ready": s["gate_to_ready"]["mean"], "visits": s["visits"], "visits_a_car": s["visits_per_car"], "washes": s["washes"], "charges": s["charges"],
        "hours": {"out": h.get("out", 0), "ready": h.get("ready, not needed yet", 0), "charging": h.get("charging", 0), "home": h.get("driving home", 0),
                  "work": h.get("being cleaned, checked or repaired", 0), "waiting": h.get("waiting", 0), "towed": h.get("being towed", 0)},
        "rider_hours_met": s["rider_hours_met_pct"], "posts_charging": s["posts_charging"], "miles_a_car": s["miles_per_car"], "kwh_a_car": s["kwh_per_car"], "mwh_a_day": s["chargers_mwh_a_day"], "peak_kw": s["chargers_peak_kw"],
        "battery": s["battery_stock_pct"], "rest_day": s.get("most_parked_in_the_city_day", s["most_resting_elsewhere_day"]), "rest_night": s.get("most_parked_in_the_city_night", s["most_resting_elsewhere_night"]), "asked_least_pct": round(100 * min(s["asked_by_hour"]) / s["fleet"], 1),
        "upkeep": {"ahead": s["upkeep_ahead"], "done": sum(s["upkeep_done"].values()), "needed": s["upkeep_needed"]}, "broke_down_inside": len(s["broke_down_inside"]),
        "gate_hour": s["gate_busiest_hour"], "longest_out_h": s["longest_out_h"], "out_over_25h": s["cars_out_over_25_h"], "not_seen": s["cars_not_seen"], "at_gate_under_5": s["at_gate_under_5_pct"], "emptiest": s["emptiest_at_gate_pct"], "why": s["why"], "called_to_charge": s.get("called_to_charge"),
        "left_with_a_fault": s.get("left_with_a_fault_open"), "left": s["departures"], "faults": s.get("faults"), "towed": s.get("towed_after_a_collision"),
        "from_the_need": wait(s.get("charge_wait_from_the_need")), "sensors_due": s.get("sensors_due") and {"cars": s["sensors_due"]["cars_a_day"], "called_late": s["sensors_due"]["called_later_than_due"], "wait": wait(s["sensors_due"]["wait"])},
        "drives_home": s.get("drives_home"),
        "late_evening": [s["rider_hours_met_by_hour"][h] for h in LATE_EVENING], "all_riders_met": s.get("met_of_all_riders_pct"), "hours_over_90": s.get("hours_riders_ask_for_more_than_90_pct"), "out_of_work": s.get("cars_out_of_work_after_a_collision"),
    }


def together(fleet: int, days: list[dict], near: list[dict], bays: list[dict]) -> dict:
    """One fleet size of one kind of day in the full twin, judged on all its days. near: the base arm's days of any kind within NEAR cars of it, for the bays."""
    def share(k: str) -> float:
        n = sum(x[k]["n"] for x in days if x[k])
        return round(100 - 100 * sum(x["over"][OVER[k]] for x in days) / n, 2) if n else 100.0
    jobs = sum(x[k]["n"] for x in days for k in OVER if x[k])
    every = round(100 - 100 * sum(sum(x["over"].values()) for x in days) / max(1, jobs), 2)
    other = sorted({f for x in days for f in x["fails_on"] if f not in ("charge", "wash", "every job", "battery stock")})
    low = [name for name, s in (("charge", share("charge")), ("wash", share("wash")), ("every job", every)) if s < PASS]
    n, late = sum(x["bay_came"]["n"] for x in near if x["bay_came"]), sum(x["bay_late"] for x in near)      # planned upkeep goes to an empty bay
    calc, (lo, hi) = bay_share(bays, fleet), leaves_open(late, n)
    if calc is None or calc > 100 - PASS or lo > 100 - PASS:
        low.append("service bay")
    return {"fleet": fleet, "days": len(days), "pass": not other and not low, "fails_on": low + other, "charge_within": share("charge"), "wash_within": share("wash"), "every_job_within": every,
            "bay": {"late_pct": None if calc is None else round(calc, 1), "seen_n": n, "seen_late": late, "seen_days": len(near), "seen_low_pct": lo, "seen_high_pct": hi, "fits": calc is not None and lo <= calc <= hi},
            "over_a_day": round(sum(x["over"]["charge"] + x["over"]["wash"] + x["bay_late"] for x in days) / len(days), 2), "avg": round(sum(x["charge"]["avg"] * x["charge"]["n"] for x in days) / max(1, sum(x["charge"]["n"] for x in days)), 1),
            "max": max(x["charge"]["max"] for x in days)}


def pooled(a: dict, b: dict) -> dict:
    """Two rows of sweep.py for the same size and rule, as one row over all their days."""
    n, m, out = a["days"], b["days"], dict(a)
    weigh = {"within_30_pct": "charges_a_day", "wait_mean": "charges_a_day", "over_60_pct": "charges_a_day", "gate_within_30_pct": "charges_a_day", "wash_within_30_pct": "washes_a_day"}
    for k, v in a.items():
        if k in ("fleet", "week", "why", "states_pct", "holds", "days_hold_pct"):
            continue
        if k in ("days", "days_hold", "flat"):
            out[k] = v + b[k]
        elif k in ("longest_any_day", "most_inside", "sensor_held_max"):
            out[k] = max(v, b[k])
        elif k in ("worst_day_within_30_pct", "lowest_battery_at_gate"):
            out[k] = min(v, b[k])
        else:
            p, q = n * a.get(weigh.get(k, ""), 1), m * b.get(weigh.get(k, ""), 1)
            out[k] = (v * p + b[k] * q) / (p + q)       # rounded where it is shown, and only there
    out["days_hold_pct"] = round(100 * out["days_hold"] / out["days"], 1)
    if "week" in a:
        out["week"] = {d: pooled(v, b["week"][d]) for d, v in a["week"].items()}
        out["holds"] = min(v["days_hold"] / v["days"] for v in out["week"].values()) >= 0.95
        out["states_pct"] = {k: round((v * n + b["states_pct"][k] * m) / (n + m), 2) for k, v in a["states_pct"].items()}
        out["why"] = {}
        for k in dict.fromkeys([*a["why"], *b["why"]]):
            x, y = a["why"].get(k, [0, 0, 0]), b["why"].get(k, [0, 0, 0])
            p, q = x[0] * n, y[0] * m
            out["why"][k] = [round((p + q) / (n + m), 1), *(round((x[i] * p + y[i] * q) / (p + q), 1) for i in (1, 2))]
    return out


def broken_in_both(outage: list[dict], fast: list[dict]) -> str:
    """The day that lost a transformer in the full twin, beside the fast model's days with the same failure at the nearest size."""
    trip = next((b for b in fast if "transformer" in b["what"]), None)
    if not outage or not trip:
        return "The full twin has not played one."
    o, x = outage[0], min(trip["rows"], key=lambda r: abs(r["fleet"] - outage[0]["fleet"]))
    said = f"The full twin played one with {o['fleet']} cars" + ("" if (o["rules"] or 0) >= 10 else f" under rules {o['rules']:g}") + f": {o['with']['within']:g} in 100 within 30 minutes and {o['with']['max']:.0f} minutes at most (see \"A transformer fails\"). The fast model has {x['within']:.1f} and {x['max']:.0f} minutes for {x['fleet']} cars"
    return (said + (", so read these sizes as the upper end." if o["with"]["within"] < x["within"] - 1 else ".")
            + f" The two do not break the same: the fast model takes away the 5 chargers of a transformer, and the full twin's failure stopped {o['posts_stopped']} that worked and left about {o['posts_left']:.0f} of 30.")


def by_chance(rows: list[dict]) -> list[dict]:
    """The fast model's days of one season, by size, in the words of this table. `week`: each day of the week by itself. `why`: trips home a day, and the battery at the call: average, middle."""
    say = lambda x: {"days": x["days"], "days_pass": x["days_hold"], "within": round(x["within_30_pct"], 2), "worst_day_within": x["worst_day_within_30_pct"], "avg": round(x["wait_mean"], 1), "p95": round(x["wait_p95"]), "max": round(x["longest"]), "max_middle": round(x["longest_median"]),
                     "charges": round(x["charges_a_day"])}
    return [{"fleet": x["fleet"], "pass": x["holds"], **say(x), "over_a_day": round(x["over_30_a_day"], 2), "days_nobody_over_pct": round(x["days_nobody_over_30_pct"], 1), "longest_any_day": round(x["longest_any_day"]), "visits_a_car": round(x["visits_a_car"], 2), "flat": x["flat"], "days_riders_short": round(x["days_riders_under_97_pct"] * x["days"] / 100), "kwh_a_car": round(x["kwh_a_car"], 1),
             "miles_a_car": round(x["miles_a_car"]), "called_at": round(x["called_at_median"]), "gate_to_ready": round(x["gate_to_ready_mean"]), "out_pct": x["states_pct"]["out"], "ready_pct": x["states_pct"]["ready"], "posts_charging": round(x["posts_charging"], 1),
             "visits": round(x["visits_a_day"]), "sensor_calls": round(x["sensor_calls_a_day"]), "sensor_within": round(x["sensor_within_30_pct"], 2), "work_hours": round(x["fleet"] * x["hours_working_a_car"]), "work_hours_a_car": round(x["hours_working_a_car"], 1), "riders_pct": round(x["riders_served_pct"], 1),
             "why": x["why"], "week": {d: say(v) for d, v in x["week"].items()}} for x in rows]


def weakest(x: dict) -> tuple[str, dict]:
    """The day of the week that holds least often at one size of the fast model."""
    return min(x["week"].items(), key=lambda kv: (kv[1]["days_pass"] / kv[1]["days"], kv[1]["within"]))


def verdict(full: dict[int, dict], chance: list[dict], bays: list[dict]) -> dict:
    """The size that holds, the first that does not and why, and the size at which hardly anybody waits."""
    fast = {x["fleet"]: x for x in chance}

    def fails(n: int) -> str:
        if n in full and not full[n]["pass"]:
            return "in the full twin: " + ", ".join(full[n]["fails_on"])
        late = bay_share(bays, n)
        if late is None or late > 100 - PASS:
            return "the service bays"
        if n in fast and not fast[n]["pass"]:
            d, v = weakest(fast[n])
            return f"in the fast model it holds on {v['days_pass']} of {v['days']} {d.capitalize()}s"
        return ""
    # a small fleet can miss with nobody waiting: one car that runs flat in the cold, or riders' hours a little short, is a whole day of it. While a larger one holds, that is not the depot
    calm = [n for n in sorted(fast) if not fast[n]["pass"] and n not in full and fast[n]["longest_any_day"] <= 30 and any(m > n and fast[m]["pass"] for m in fast)]
    first = next(((n, fails(n)) for n in sorted({*full, *fast}) if fails(n) and n not in calm), (None, ""))
    best = max((n for n in full if n in fast and (first[0] is None or n < first[0])), default=None)
    few = None
    for n in sorted(fast):
        if best is None or n > best or fast[n]["over_a_day"] + (bay_share(bays, n, "late_a_day") or 0) >= 1:
            break
        few = n
    return {"largest": best, "holds_in_the_fast_model": max((n for n in fast if fast[n]["pass"] and (first[0] is None or n < first[0])), default=None), "first_that_fails": first[0], "fails_because": first[1], "few": few,
            "misses_with_no_wait": [{"fleet": n, "day": weakest(fast[n])[0], "days_pass": weakest(fast[n])[1]["days_pass"], "days": weakest(fast[n])[1]["days"], "longest": fast[n]["longest_any_day"]} for n in calm]}


def gate(d: dict) -> str:
    """How empty the cars come in, and which of them were called for a charge alone with more than 20% battery."""
    xs = [x for x in d["levels"] if x["arm"] == ""]
    if not xs:
        return ""
    low, visits = sum(x["at_gate_under_5"] for x in xs), sum(x["visits"] for x in xs)
    calls = [x["called_to_charge"] for x in xs if x.get("called_to_charge")]
    n, over = sum(c["n"] for c in calls), sum(round(c["over_20_pct"] * c["n"] / 100) for c in calls)
    return (f" A car keeps 5% of its battery for the gate, or more in the cold. " + (f"{low} of the {visits:,} visits came in with less than 5%, the emptiest with {min(x['emptiest'] for x in xs)}%." if low else f"None of the {visits:,} visits came in with less than 5%.")
            + (f" {over} of the {n:,} calls for a charge alone came above 20% battery, the highest at {max(c['most'] for c in calls)}%: cars with a small battery or a long way home, which need more of it to get there in the cold. None of them was called early." if over else ""))


def seen(d: dict) -> str:
    """How often the depot sees a car, at the largest size: a car whose battery lasts longer than a day can be out longer than a day."""
    x = [v for v in d["levels"] if not v["arm"] and v["fleet"] == d["largest"]]
    return (f"The full twin played this size on {len(x)} day{'s' if len(x) > 1 else ''}. " + ("On the average of them, " if len(x) > 1 else "On that day ") + f"{round(sum(v['out_over_25h'] for v in x) / len(x))} of its {d['largest']} cars were out for more than 25 hours at one time, "
            f"and {round(sum(v['not_seen'] for v in x) / len(x))} did not come to the depot in the 24 hours. The longest time out was {max(v['longest_out_h'] for v in x)} hours." if sum(v["out_over_25h"] + v["not_seen"] for v in x) else
            f"The full twin played this size on {len(x)} day{'s' if len(x) > 1 else ''}. No car was out for more than 25 hours at one time, and each came to the depot in the 24 hours. The longest time out was {max(v['longest_out_h'] for v in x)} hours.")



def wet(x: dict) -> str:
    """A day with rain says so, and how many drives home came late in it."""
    h = x.get("drives_home") or {}
    return f" It was a wet day too: {h['rain_mm']:.0f} mm of rain, and {h['late_pct']:.0f} in 100 drives home came late, where a dry day has 18." if (h.get("rain_mm") or 0) >= 1 else ""


def rain(x: dict) -> str:
    mm = (x.get("drives_home") or {}).get("rain_mm") or 0
    return f", {mm:.0f} mm of rain" if mm >= 1 else ""


def in_the_fast_model(x: dict) -> str:
    """What the fast model says of the same day, from the same cars at 6 AM."""
    f = x.get("fast")
    if not f:
        return ""
    no, dry = f["plays"] - f["passes"], f.get("passes_usual_delays")
    return f" From the same cars at 6 AM the fast model misses the mark in {no} of {f['plays']} plays" + (f", and in {f['plays'] - dry} of {f['plays']} with the delays of a dry day" if dry is not None else "") + "."


def strict_year(doc: dict, whole: int | None) -> str:
    """The year by the test that the sizes of a season pass: each day of the week by itself."""
    sizes = {x["fleet"]: x["weekdays_pct"] for x in (doc.get("year") or {}).get("sizes", []) if x.get("weekdays_pct")}
    each = max((n for n, w in sizes.items() if min(w.values()) >= 95), default=None)
    if not whole or whole == each or whole not in sizes:
        return ""
    low, day = min((v, k.capitalize()) for k, v in sizes[whole].items())
    return f" That counts all days together. By the test of the sizes above, each day of the week by itself, it is {each or 'smaller than any size played'}: with {whole} cars {low:.0f} in 100 {day}s of the year hold."


def over_a_year(doc: dict) -> str:
    """What the size to promise, the size to plan with and the most do over a whole year, winter included."""
    at = {x["fleet"]: x["days_pct"] for x in (doc.get("year") or {}).get("sizes", [])}
    sizes = [(doc.get(k) or {}).get("fleet") for k in ("promise", "plan_with")] + [(doc.get("week") or {}).get("largest")]
    if not all(n in at for n in sizes):
        return ""
    whole = max((n for n, v in at.items() if v >= 95), default=None)
    return (f"Over a whole year with its winter, {sizes[0]} cars meet the standard on {at[sizes[0]]:g}% of the days, {sizes[1]} on {at[sizes[1]]:g}% and {sizes[2]} on {at[sizes[2]]:g}%."
            + (f" {whole} is the largest size played that does so on 95 of 100 days of the year." if whole else "") + strict_year(doc, whole))


def chance_between(e: dict) -> str:
    """All three changes at once can hold a size that the washes called ahead alone miss by a few days: then the size between them is chance, and the table says so."""
    ahead, both = (next((x for x in e["rows"] if x["what"].startswith(w)), None) for w in ("a wash that falls due calls the car home, and", "all three"))
    if not ahead or not both or not ahead["largest"] or not both["largest"] or both["largest"] <= ahead["largest"]:
        return ""
    one, two = (next((y["weakest"] for y in x["sizes"] if y["fleet"] == both["largest"]), None) for x in (ahead, both))
    if not one or not two or one[0] != two[0]:
        return ""
    return (f"\n{both['largest']} cars hold with all three and not with the washes called ahead alone: {two[1]} and {one[1]} of {e['weeks']} {two[0].capitalize()}s, and the mark is {-(-e['weeks'] * 95 // 100)}. "
            f"So chance decides between {ahead['largest']} and {both['largest']} cars there.\n")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--scores", default=os.path.join(HERE, "scores.jsonl"))
    ap.add_argument("--surge", default=os.path.join(HERE, "surge.jsonl"))
    ap.add_argument("--outage", default=os.path.join(HERE, "outage.jsonl"))
    ap.add_argument("--out-dir", default=HERE)
    ap.add_argument("--any", action="store_true")
    a = ap.parse_args()
    newest = {}
    for s in map(json.loads, open(a.scores)):
        newest[s["db"], s["from"]] = s              # a weekend is one run and three days
    rules = max((s["rules"].get("rules", 0) for s in newest.values() if "rules" in s), default=0)
    counts = [s for s in newest.values() if "rules" in s and "over_30_by_job" in s and s["hours"] >= 23.9 and (a.any or (s["rules"]["minutes_a_tick"] == 1 and s["rules"].get("rules", 0) == rules))]
    if not counts:
        raise SystemExit("no day that counts in " + a.scores)
    print(f"{len(counts)} days under rules {rules:g}")
    bays = bays_alone(os.path.join(HERE, "sweeps", "bays_alone.txt"))
    fast = {SEASON[k]: v["rows"] for k, v in json.load(open(os.path.join(HERE, "sweeps", "weeks.json"))).items()}
    edge = json.load(open(p)) if os.path.exists(p := os.path.join(HERE, "sweeps", "limit.json")) else None
    if edge:         # the sizes at the edge under the same rule: the 48 weeks of the others and 96 more
        more = {x["fleet"]: x for x in edge["rows"] if x["limit"] == BASE["ahead_max_pct"] and not x["also"]}
        fast[ORDER[0]] = [{**x, **more[x["fleet"]]} if x["fleet"] in more else x for x in fast[ORDER[0]]]
    path = os.path.join(HERE, "sweeps", "seasons.json")
    if os.path.exists(path):         # July and January were played again at the edge too
        for season, rows in json.load(open(path))["seasons"].items():
            k, more = next(k for k in ORDER if k.lower().startswith(season)), {x["fleet"]: x for x in rows}
            fast[k] = [pooled(x, more[x["fleet"]]) if x["fleet"] in more else x for x in fast[k]]
    year = json.load(open(os.path.join(HERE, "sweeps", "year.json")))
    # a lab dial's usual value: what most of the days ran with
    usual = {}
    for k in {k for s in counts for k in s["rules"]}:
        vs = [s["rules"].get(k) for s in counts if s["rules"].get(k) is not None]
        usual[k] = max(set(vs), key=vs.count)
    # one day at another air than the season's average cannot judge a size: it tests the fast model on the kind of day that decides one
    aside = [{"kind": kind(s), "air_c": s["rules"].get("air_mean_c"), **level(s, usual)} for s in counts if kind(s) not in ORDER]
    counts = [s for s in counts if kind(s) in ORDER]
    days = {}
    for s in counts:
        days.setdefault(kind(s), {"air_c": AIR.get(kind(s), s["rules"].get("air_mean_c")), "levels": []})["levels"].append(level(s, usual))
    for k in fast:                                   # a season that no full day was played for has the fast model's days alone
        days.setdefault(k, {"air_c": AIR.get(k), "levels": []})
    out, every_day = [], [x for d in days.values() for x in d["levels"] if not x["arm"]]
    for k in sorted(days, key=lambda k: (ORDER.index(k) if k in ORDER else 99, k)):
        d = days[k]
        d["levels"].sort(key=lambda x: (x["arm"] != "", x["arm"], x["fleet"], x["seed"], DAYS.index(x["day"])))
        size, sizes = {}, []
        for x in d["levels"]:
            if not x["arm"]:
                size.setdefault(x["fleet"], []).append(x)
        for f in sorted(size):
            sizes.append(together(f, size[f], [x for x in every_day if abs(x["fleet"] - f) <= NEAR], bays))
        chance = by_chance(fast[k]) if k in fast else []
        v = verdict({z["fleet"]: z for z in sizes}, chance, bays)
        with_bay = [x for x in d["levels"] if x["bay_came"] and not x["arm"]]          # a day under another rule stands by itself
        jobs, planned = sum(x["bay_came"]["n"] for x in with_bay), sum(x["upkeep"]["ahead"] for x in with_bay)
        out.append({"kind": k, "air_c": d["air_c"], **v, "days_at_largest": len(size.get(v["largest"], [])), "sizes": sizes, "chance": chance,
                    "bay": {"n": jobs, "days": len(with_bay), "within": round(100 - 100 * sum(x["bay_late"] for x in with_bay) / jobs, 1), "max": max(x["bay_came"]["max"] for x in with_bay), "planned": planned} if jobs else None, "levels": d["levels"]})
    surge = []
    if os.path.exists(a.surge):
        got = {}
        for s in map(json.loads, open(a.surge)):
            if isinstance(s.get("rules"), dict):  # the older lines (2026-12-28, other rules, a 5-minute clock) have none
                got[s["db"]] = s                  # every surge goes on from one day, so they share its run
        surge = sorted(({"run": s["run"], "rules": s["rules"].get("rules"), "fleet": s["fleet"], "cars": s["surge_cars"], "battery": s["battery_when_called"], "avg": s["called"]["avg"], "p95": s["called"]["p95"], "max": s["called"]["max"],
                         "within": round(100 * s["called"]["within_30"] / max(1, s["called"]["n"]), 1), "others_max": s["others"].get("max"), "clear_min": s["clear_min"]} for s in got.values()),
                       key=lambda x: (x["fleet"], x["cars"]))
        surge = [x for x in surge if (x["rules"] or 0) == max(y["rules"] or 0 for y in surge)]       # the newest rules only, like the days
    # a day that lost a transformer, beside the same day without it (transformer_out.sql on a copy; score_day.py --out outage.jsonl): both have one run
    outage = []
    if os.path.exists(a.outage):
        got = {}
        for s in map(json.loads, open(a.outage)):
            got[s["db"]] = s
        same = {s["run"]: s for s in got.values() if not s["power_trips"]}
        side = lambda s: {"avg": s["charge_wait"]["mean"], "max": s["charge_wait"]["max"], "within": s["charge_wait"]["within_30_pct"], "over": s["over_30_by_job"]["charge"], "rider_hours_met": s["rider_hours_met_pct"], "at_gate_under_5": s["at_gate_under_5_pct"], "left_short": s["left_short"]}
        outage = [{"run": s["run"], "rules": s["rules"].get("rules"), "day": datetime.fromisoformat(s["from"]).astimezone(CT).strftime("%A"), "fleet": s["fleet"], "from": s["power_trips"][0]["tripped"], "to": s["power_trips"][0]["back"], "posts_stopped": s["power_trips"][0]["posts_stopped"], "posts_left": s["power_trips"][0]["posts_left"],
                   "with": side(s), "without": side(same[s["run"]])} for s in got.values() if s["power_trips"] and s["run"] in same]
        outage = [x for x in outage if (x["rules"] or 0) == max(y["rules"] or 0 for y in outage)]
    once = json.load(open(os.path.join(HERE, "sweeps", "surge.json"))) if os.path.exists(os.path.join(HERE, "sweeps", "surge.json")) else None
    n = {}
    for x in json.load(open(os.path.join(HERE, "ridehail", "chicago_tnp_2024-09-08_to_2024-10-05_by_hour_dow.json"))):
        if 2 <= int(x["dow"]) <= 4:
            n[int(x["hh"])] = n.get(int(x["hh"]), 0) + float(x["n"])
    site = {"posts": 30, "wash_bays": 3, "service_bays": 2, "places": 131, "riders_least_pct": round(90 * min(n.values()) / max(n.values()), 1)}      # the quietest hour of a midweek night: this share of the fleet is out for riders
    busiest = bays_alone(os.path.join(HERE, "sweeps", "bays_alone.txt"), "a Saturday alone")          # the marks above are for the average day of the week, and more jobs come on a Saturday
    two_bays = {"days": bays_days(os.path.join(HERE, "sweeps", "bays_alone.txt")), "sizes": bays, "largest": mark(bays), "saturday": {"largest": mark(busiest), "sizes": [{k: x[k] for k in ("fleet", "jobs_a_day", "late_pct")} for x in busiest]}}
    doc = {"v": 5, "rules": rules, "read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "standard_min": 30, "pass_pct": PASS, "riders_pct": 97, "site": site, "days": out, "surge": surge, "outage": outage, "bays": two_bays, "assumes": ASSUMES}
    path = os.path.join(HERE, "sweeps", "bays_alone.txt")         # what the bays carry, by where a fault is put right
    said = next(s for s in ASSUMES if "had a fault about once in 3 weeks" in s)
    played = [x for d in out for x in d["levels"] if not x["arm"] and x["faults"]]
    calls = [x["faults"]["called"] for x in played if x["faults"]["called"]["n"]]
    weeks = sum(x["fleet"] for x in played) / max(1, sum(x["faults"]["came_up"] for x in played)) / 7
    if not 2.5 <= weeks < 3.5:
        raise SystemExit(f"the list of assumptions says '{said}', and on the days of the full twin it is once in {weeks:.1f} weeks")
    doc["codes"] = {"days": len(played), "car_days": sum(x["fleet"] for x in played), "came_up": sum(x["faults"]["came_up"] for x in played), "in_a_bay": sum(x["faults"]["by_work"].get("fault_repair", 0) for x in played), "messages": sum(x["faults"]["messages"] for x in played),
                    "called_longest": max((c["max"] for c in calls), default=None), "not_called": sum(x["faults"]["not_called"] for x in played), "towed": sum(x["towed"] or 0 for x in played), "on_the_way_home_already": sum(x["faults"]["on_the_way_home_already"] for x in played),
                    "left": sum(x["left"] for x in played), "left_with_a_fault": sum(x["left_with_a_fault"] or 0 for x in played), "rows": [
        {"what": what, "two_bays": mark(bays_alone(path, two)), "three_bays": mark(bays_alone(path, three)) if three else None, "says": [mark_words(bays_alone(path, two)), mark_words(bays_alone(path, three)) if three else "-"]} for what, two, three in (
            ("only the faults that need hands on the car take a bay, the others end at the charging post (here)", "The rules here:", "a third bay"),
            ("every fault takes a bay", "Every fault is put right in a service bay", "a third bay, and every fault"),
            ("every code does, the messages too", "Every code is, the messages too", None),
            ("as here, and a car with a battery or power fault, one repair in ten, waits there and charges after its repair (proposed)", "A car with a battery or power fault", None),
            ("as here, and every car whose fault needs a bay waits there and charges after its repair", "Every car whose fault needs a service bay waits", None),
            ("one or two small codes may stay open, and the third takes a bay (rules 10, and the live twin today)", "One or two small codes may stay open", None))]}
    if once:         # by fleet size, the fast model: the most cars that can be called home in one minute with 95 in 100 of them on a charger within 30 minutes
        doc["at_once"] = {"days": once["rows"][0]["days"], "most": [{"fleet": int(n), "cars": c} for n, c in once["most_at_once"].items()],
                          "rows": [{"fleet": x["fleet"], "cars": x["cars"], "battery": x["battery"], "avg": x["wait_mean"], "max": x["wait_max"], "within": x["within_30_pct"]} for x in once["rows"]]}
    if once and once.get("outage"):         # an evening on which something breaks, by fleet size, the fast model: the largest fleet that still meets the standard, and every smaller one too
        doc["when_broken"] = []
        for what, day in dict.fromkeys((x["what"], x["day"]) for x in once["outage"]):
            rows = sorted((x for x in once["outage"] if (x["what"], x["day"]) == (what, day)), key=lambda x: x["fleet"])
            ok = [x["days_hold"] >= 0.95 * x["days"] for x in rows]
            doc["when_broken"].append({"what": f"{what}, on a {day.capitalize()}", "days": rows[0]["days"], "holds": max((x["fleet"] for i, x in enumerate(rows) if all(ok[:i + 1])), default=0),
                                       "rows": [{"fleet": x["fleet"], "days_pass": x["days_hold"], "within": x["within_30_pct"], "worst_day_within": x["worst_day_within_30_pct"], "avg": x["wait_mean"], "max": x["wait_max"]} for x in rows]})
    path = os.path.join(HERE, "sweeps", "policy.json")
    if os.path.exists(path):         # what the planner is worth: the same depot, cars and riders, and only the way a car is called home changes
        arms = json.load(open(path))
        doc["planning"] = {"kind": ORDER[0], "steps": []}
        for no, what in CALLS:
            x = next(v for k, v in arms.items() if k.startswith(no + " "))
            rows = sorted(x["rows"], key=lambda r: r["fleet"])
            at, past = next((r for r in rows if r["fleet"] == x["holds"]), None), next((r for r in rows if r["fleet"] > (x["holds"] or 0)), None)
            doc["planning"]["steps"].append({"what": what, "largest": x["holds"], "days": max(r["days"] for r in rows), "days_pass": at and at["days_hold"], "within": at and at["within_30_pct"],
                                             "next": past and {"fleet": past["fleet"], "days": past["days"], "days_pass": past["days_hold"], "within": past["within_30_pct"]}})
    held = {d["kind"]: d["largest"] for d in out}
    if held.get("mild week"):
        doc["week"] = {"largest": held["mild week"], "kinds": ["mild week"]}         # one fleet, every day of a mild week
    doc["year"] = {"days": year["rows"][0]["days"], "years": year["years"], "sizes": [{"fleet": x["fleet"], "days_pct": x["days_hold_pct"], "within": x["within_30_pct"], "avg": x["wait_mean"], "longest_bad_run_days": x["longest_bad_run_days"], "flat_a_year": round(x["flat"] / year["years"], 1), "weekdays_pct": {k: v["days_hold_pct"] for k, v in x["week"].items()},
                                                                                    "months_pct": {m: v["days_hold_pct"] for m, v in x["month"].items()}, "months_within": {m: v["within_30_pct"] for m, v in x["month"].items()}} for x in year["rows"]]}
    path = os.path.join(HERE, "sweeps", "year_measured_heat.json")
    if os.path.exists(path):         # cold is what limits a fleet over a year, and the engine's cabin heat is a formula: the same days with the heat measured on two standing cars
        warm = {x["fleet"]: x for x in json.load(open(path))["rows"]}
        for x in doc["year"]["sizes"]:
            if x["fleet"] in warm:
                x["days_pct_measured_heat"], x["within_measured_heat"] = warm[x["fleet"]]["days_hold_pct"], warm[x["fleet"]]["within_30_pct"]
    if edge:
        doc["limit"] = {"kind": ORDER[0], "sizes": list(edge["sizes"]), "weeks": edge["weeks"],
                        "rows": [{"at_most": x["limit"], "also": x["also"], "fleet": x["fleet"], "pass": x["holds"], "days_pass_pct": x["days_hold_pct"], "within": x["within_30_pct"], "avg": x["wait_mean"], "called_at": x["called_at_median"],
                                  "weakest": min(((v["days_hold"], k) for k, v in x["week"].items()))[::-1]} for x in edge["rows"]]}
        # 48 weeks cannot tell a day that holds 95 times in 100 from one that holds 93: where the sizes at the edge were played over 144 weeks, those weeks decide
        path = os.path.join(HERE, "sweeps", "ways.json")
        others = json.load(open(path))["rows"] if os.path.exists(path) else []
        for (no, _), step in zip(CALLS, doc["planning"]["steps"]):
            key = {"3": (0.0, ""), "5": (25.0, "an hour early")}.get(no)
            got = {x["fleet"]: x for x in edge["rows"] if key and (x["limit"], x["also"]) == key} or {x["fleet"]: x for x in others if x["arm"] == no}
            if no == THE_RULE:                       # the rule of this table has the most weeks of all: the first test's
                got = {x["fleet"]: {"holds": x["pass"], "days": x["days"], "days_hold": x["days_pass"], "within_30_pct": x["within"]} for x in next(d for d in out if d["kind"] == ORDER[0])["chance"]}
            if not got or not step["largest"]:
                continue
            fails = min((n for n, x in got.items() if not x["holds"]), default=None)
            held = max((n for n in got if fails is None or n < fails), default=None)
            if held is None:
                raise SystemExit(f"{step['what']}: {step['largest']} cars hold over 48 weeks and no size at the edge does over 144. Play the size below too.")
            x = got[held]
            step.update(largest=held, days=x["days"], days_pass=x["days_hold"], within=x["within_30_pct"],
                        next={"fleet": fails, "days": got[fails]["days"], "days_pass": got[fails]["days_hold"], "within": got[fails]["within_30_pct"]} if fails
                        else step["next"] if step["next"] and step["next"]["fleet"] > held else None)         # no size at the edge fails: the next larger one of the 48 weeks stands, if one was played
        mine = [x for x in doc["limit"]["rows"] if x["at_most"] == BASE["ahead_max_pct"] and not x["also"]]
        for x in mine:                               # the line of the rule itself has the same weeks as the table above it, so it must say the same
            if doc.get("week") and x["pass"] != (x["fleet"] <= doc["week"]["largest"]):
                raise SystemExit(f"sweeps/limit.json: {x['fleet']} cars {'hold' if x['pass'] else 'do not hold'}, and the table's fleet is {doc['week']['largest']}")
    path = os.path.join(HERE, "sweeps", "inputs.json")
    if os.path.exists(path):         # dirty sensors: the rule, and what it stands on
        arms = json.load(open(path))
        doc["sensors"] = {"kind": ORDER[0], "rows": []}
        for key, what in (("base", "the rule of this table"), ("cars with dirty sensors held", "a car with dirty sensors is held in the city until the chargers have room, as OTTO-Q does today, and its wait counts"), ("sensors cleaned only when due", "no car comes early for a clean"),
                          ("a sensor clean due at 0.50", "a car is called at 50% dirt, not 35%"), ("no car home for dirty sensors", "no car ever comes home for dirty sensors alone"), ("rain dirties the sensors", "rain dirties the sensors by the twin's own rule (10 mm makes a day 6 times as dirty)"),
                          ("... by a tenth of it", "rain dirties them by a tenth of that")):
            x = next(v for k, v in arms.items() if k.startswith(key))
            past = next((r for r in sorted(x["rows"], key=lambda r: r["fleet"]) if r["fleet"] > (x["holds"] or 0) and not r["holds"]), None)
            doc["sensors"]["rows"].append({"what": what, "largest": x["holds"], "days": max(r["days"] for r in x["rows"]), "next": past and {"fleet": past["fleet"], "days": past["days"], "days_pass": past["days_hold"], "within": past["within_30_pct"]}})
    path = os.path.join(HERE, "sweeps", "cases.json")
    if os.path.exists(path):         # many inputs off at once: what may be planned with, and promised
        r = json.load(open(path))
        held = lambda n: sum(x["holds"] >= n for x in r["sets"])
        doc["range"] = {"kind": ORDER[0], "sets": len(r["sets"]), "weeks": r["weeks"], "days": max(z["days"] for x in r["sets"] for z in x["rows"]), "low": r["one_in_ten_below"], "middle": r["median"], "high": r["one_in_ten_above"], "least": r["least"], "most": r["most"], "between": sum(r["one_in_ten_below"] <= x["holds"] <= r["one_in_ten_above"] for x in r["sets"]),
                        "held": [{"fleet": n, "cases": held(n)} for n in range(r["least"], r["most"] + 26, 25)],
                        "inputs": [{"input": INPUT[k], "low": r["ranges"][k][0], "used": r["ranges"][k][1], "high": r["ranges"][k][2], "moves": m} for k, m in r["moves"].items()]}
        for name, n in (("plan_with", r["median"]), ("promise", r["one_in_ten_below"])):
            doc[name] = {"fleet": n, "cases": held(n), "of": len(r["sets"])}
        if doc.get("week") and not doc["promise"]["fleet"] < doc["plan_with"]["fleet"] < doc["week"]["largest"]:
            print("LOOK: the size to promise, the size to plan with and the largest size are not in this order", doc["promise"], doc["plan_with"], doc["week"]["largest"])
    else:
        print("LOOK: sweeps/cases.json is not there, so there is no size to promise")
    doc["money"] = {"low": FARE[0], "high": FARE[1], "unit": "dollars for an hour that a car works", "from": "one operator's public figures of 2025, before any cost"}
    path = os.path.join(HERE, "sweeps", "wear.json")
    if os.path.exists(path):         # batteries that hold less than new ones
        rows = json.load(open(path))
        held = {}
        for left in sorted({x["battery_holds"] for x in rows["rows"]}, reverse=True):
            mine = sorted((x for x in rows["rows"] if x["battery_holds"] == left), key=lambda x: x["fleet"])
            bad = min((x["fleet"] for x in mine if not x["holds"]), default=None)
            held[left] = max((x["fleet"] for x in mine if bad is None or x["fleet"] < bad), default=None)
            if held[left] is None or bad is None:
                print(f"LOOK: batteries that hold {left:.0%}: the sizes of sweep.py wear do not reach both sides of the edge ({[(x['fleet'], x['holds']) for x in mine]})")
        doc["wear"] = {"kind": ORDER[0], "weeks": rows["weeks"], "holds": [{"battery_pct": round(100 * k), "largest": v} for k, v in held.items()],
                       "rows": [{"battery_pct": round(100 * x["battery_holds"]), "fleet": x["fleet"], "pass": x["holds"], "days": x["days"], "days_pass": x["days_hold"], "within": x["within_30_pct"], "avg": round(x["wait_mean"], 1),
                                 "weakest": min(((v["days_hold"], k) for k, v in x["week"].items()))[::-1]} for x in rows["rows"]]}
        if all(held.values()):
            doc["assumes"] = [y for x in ASSUMES for y in ([x, "Each battery holds as much as a new one. In the fast model a mild week holds " + ", and ".join(f"{v}{'' if i else ' cars'} with {round(100 - 100 * k)}% less" for i, (k, v) in enumerate(held.items())) + "."] if x == "Each car charges to 100%." else [x])]
    path = os.path.join(HERE, "sweeps", "edge.json")
    if os.path.exists(path):         # the same weeks at the edge, and only the charge changes
        played = json.load(open(path))
        rows = played["rows"]
        doc["edge"] = {"kind": ORDER[0], "weeks": played["weeks"], "rows": [{"what": x["what"], "fleet": x["fleet"], "pass": x["holds"], "days_pass_pct": x["days_hold_pct"], "within": x["within_30_pct"], "avg": round(x["wait_mean"], 1), "weakest": min(((v["days_hold"], k) for k, v in x["week"].items()))[::-1]} for x in rows]}
        if doc.get("wear") and doc.get("week"):
            tests = [[x for x in doc["edge"]["rows"] if x["what"] == w] for w in dict.fromkeys(x["what"] for x in doc["edge"]["rows"])] + [[x for x in doc["wear"]["rows"] if x["battery_pct"] == 96]]
            top = [max((x["fleet"] for x in rows if x["pass"] and all(y["pass"] for y in rows if y["fleet"] < x["fleet"])), default=0) for rows in tests]
            say = {"own_speed": "each car has its own charging speed and energy use", "every charge 3% longer": "every charge takes 3% longer", "every charge 3% longer, and each car its own speed and thirst": "both of these together"}
            names = [*dict.fromkeys(x["what"] for x in doc["edge"]["rows"]), "each battery holds 4% less than a new one"]
            say[next(k for k in names if k.startswith("each car its own"))] = say.pop("own_speed")
            checks = [{"if": say.get(k, k), "largest": v} for k, v in zip(names, top) if k in say or k == names[-1]]          # the arm "as it is" and the quicker change of cars are no errors on the hard side
            single = [x for x in checks if x["if"] != "both of these together"]
            n = min([doc["week"]["largest"], *(x["largest"] for x in single)])
            doc["margin"] = {"fleet": n, "also_if": [x["if"] for x in single if x["largest"] == n < doc["week"]["largest"]], "checks": checks}      # the size that one of these errors is enough to lower it to, and which ones do
            if not n:
                print("LOOK: no size of the edge sweep holds in every check", checks)
            path = os.path.join(HERE, "sweeps", "bays_alone.txt")
            doc["margin"]["bays"] = [{"if": what, "largest": mark(bays_alone(path, block))} for block, what in (("every job takes a tenth longer", "every job there takes a tenth longer"), ("a repair takes 90 minutes on average, not 75", "a repair takes 90 minutes on average, not 75"))]
    path = os.path.join(HERE, "sweeps", "all_weeks.json")
    if os.path.exists(path):         # every mild week that was drawn to judge the edge: how near the mark each size stands
        r = json.load(open(path))
        top = next((x for x in r["rows"] if doc.get("week") and x["fleet"] == doc["week"]["largest"]), r["rows"][0])
        day = min(top["week"], key=lambda k: top["week"][k]["days_hold"])      # the day of the week that decides
        part = lambda xs, q: sorted(xs)[min(len(xs) - 1, int(q * len(xs)))]
        doc["all_weeks"] = {"kind": ORDER[0], "weeks": r["weeks"], "judge": r["sets"]["weeks"] + r["sets"]["limit"], "sets": r["sets"], "day": day, "rows": []}
        for x in r["rows"]:
            bad = [m for m in x["missed"] if m["day"] == day]
            doc["all_weeks"]["rows"].append({"fleet": x["fleet"], "days": x["days"], "days_pass": x["days_hold"], "held": x["week"][day]["days_hold"], "held_pct": round(100 * x["week"][day]["days_hold"] / r["weeks"], 1),
                                             "by_day": {k: v["days_hold"] for k, v in x["week"].items()}, "by_set": {k: q["days_hold"][day] for k, q in x["sets"].items()}, "within": x["within_30_pct"], "all_missed": len(x["missed"]), "flat": sum(m["flat"] for m in x["missed"]),
                                             "missed": {"n": len(bad), "for_the_wait": sum(min(m["within_30_pct"], m["wash_within_30_pct"]) < PASS for m in bad), "air_low": part([m["air"] for m in bad], 0.1), "air_high": part([m["air"] for m in bad], 0.9),
                                                        "within_least": min(m["within_30_pct"] for m in bad), "within_most": max(m["within_30_pct"] for m in bad), "longest_least": min(m["longest"] for m in bad), "longest_most": max(m["longest"] for m in bad),
                                                        "cars_least": min(m["over_30"] for m in bad), "cars_most": max(m["over_30"] for m in bad)} if bad else None})
            if len(bad) != r["weeks"] - x["week"][day]["days_hold"]:
                raise SystemExit(f"sweeps/all_weeks.json: {x['fleet']} cars miss {r['weeks'] - x['week'][day]['days_hold']} {day}s, and {len(bad)} are listed")
        for x in doc["all_weeks"]["rows"]:       # how many of the missed days had the air of the text
            if x["missed"]:
                lo, hi = (round(x["missed"][k]) for k in ("air_low", "air_high"))
                x["missed"]["in_that_air"] = sum(lo - 0.5 <= m["air"] < hi + 0.5 for z in r["rows"] if z["fleet"] == x["fleet"] for m in z["missed"] if m["day"] == day)
    path = os.path.join(HERE, "sweeps", "kind.json")
    if os.path.exists(path):         # three things that the twin leaves out or takes the easy way, turned around
        r, rows = json.load(open(path)), []
        weak = lambda x: min(((v["days_hold"], k) for k, v in x["week"].items()))[::-1]
        names = {"a car whose wash is due is called home at once": "a wash that falls due calls the car home at that minute", "and before that, while chargers and wash bays have room": "a wash that falls due calls the car home, and a car may come for it ahead of time while chargers and wash bays have room",
                 "all three, with the washes planned": "all three, with the washes called ahead"}
        for what in dict.fromkeys(x["what"] for x in r["rows"]):
            mine = sorted((x for x in r["rows"] if x["what"] == what), key=lambda x: x["fleet"])
            ok, past = [x for i, x in enumerate(mine) if all(y["holds"] for y in mine[: i + 1])], next((x for x in mine if not x["holds"]), None)
            rows.append({"what": names.get(what, what), "largest": ok[-1]["fleet"] if ok else None, "weakest": weak(ok[-1]) if ok else None, "next": {"fleet": past["fleet"], "weakest": weak(past)} if past else None,
                         "sizes": [{"fleet": x["fleet"], "pass": x["holds"], "weakest": weak(x), "riders": x["riders_pct"], "visits": x["visits_a_car"], "kwh": x["kwh_a_car"], "washes_on_time": x.get("wash_due_within_30_pct")} for x in mine]})
        doc["easy"] = {"kind": ORDER[0], "weeks": r["weeks"], "rows": rows}
    path = os.path.join(HERE, "sweeps", "crowds.json")
    if os.path.exists(path):         # many cars at once, at any hour
        got = json.load(open(path))
        doc["any_hour"] = {"days": max(x["days"] for x in got["rows"]), "tried": got["tried"], "rows": got["most"],
                           "least": [{"fleet": n, "day": d, "within_30": min(x["within_30"] for x in got["most"] if (x["fleet"], x["day"]) == (n, d)), "within_10": min(x["within_10"] for x in got["most"] if (x["fleet"], x["day"]) == (n, d))} for n, d in dict.fromkeys((x["fleet"], x["day"]) for x in got["most"])]}
    path = os.path.join(HERE, "both.json")
    if os.path.exists(path):         # the same days in both programs, from the same cars at 6 AM (fast_model.py check --out both.json)
        doc["both"] = json.load(open(path))
    if aside:
        again = {(x["run"], x["day"]): x for x in doc.get("both", [])}         # there a cold day is judged against what the same cars give riders with a charger each
        doc["other_air"] = [{**x, "fast": y["fast"] if y else None, "holds": y["full"]["pass"] if y else x["pass"], "riders_day": y["full"].get("riders") if y else None}
                            for x in sorted(aside, key=lambda x: (x["air_c"], x["fleet"], x["run"])) for y in [again.get((x["run"], x["day"]))]]
    q = next((x for x in next(d for d in out if d["kind"] == ORDER[0])["chance"] if doc.get("week") and x["fleet"] == doc["week"]["largest"]), None)
    calls = q and sum(q["why"].get(k, [0])[0] for k in ("sensor clean", "sensor clean, before a rush"))          # how often that is, by the fast model's weeks at the size of this table
    doc["assumes"] = [x.replace("{often}", f"With {q['fleet']} cars that is about {round(calls)} visits a day. So each car comes for a clean about once in {round(q['fleet'] / calls)} days. " if calls else "") for x in doc["assumes"]]
    # miles, energy and early calls: the fast model's weeks at the size of this table, and the full twin's Fridays and Saturdays at it
    near, ahead = (q["why"].get(k, [0])[0] if q else 0 for k in ("battery", "ahead of a rush"))
    ends = [x["why"] for d in out if d["kind"] == ORDER[0] for x in d["levels"] if q and not x["arm"] and x["fleet"] == q["fleet"] and x["day"] in ("Friday", "Saturday")]
    busy = [sum(w.get(k, {}).get("visits", 0) for w in ends) for k in ("low_soc_reserve", "ahead_of_rush")]
    early = (f"With {q['fleet']} cars that is {round(10 * ahead / (ahead + near))} in 10 over a week" + (f", and {round(10 * busy[1] / sum(busy))} in 10 on a Friday or Saturday" if sum(busy) else "") + ". ") if near + ahead else ""
    if near + ahead:
        doc["early_calls"] = {"fleet": q["fleet"], "week_pct": round(100 * ahead / (ahead + near)), "weekend_pct": round(100 * busy[1] / sum(busy)) if sum(busy) else None}
    put = {"{early}": early, "{miles}": str(q["miles_a_car"]) if q else "a few more", "{energy}": f"A car then uses {q['kwh_a_car'] / q['miles_a_car']:.2f} kWh a mile in all, with its computer and its cabin." if q else ""}
    for k, v in put.items():
        doc["assumes"] = [x.replace(k, v).strip() for x in doc["assumes"]]
    way = next((x for x in (doc.get("easy") or {}).get("rows", []) if x["what"].startswith("a car drives to the riders first")), None)
    said = f"With 11 to 12 minutes for it after each visit, and no delays, the most is {way['largest']} cars." if way and way["largest"] else ""
    doc["assumes"] = [x.replace(" {back}", " " + said if said else "") for x in doc["assumes"]]
    path = os.path.join(HERE, "input_sheet.json")
    if os.path.exists(path):         # the drive home, as the full twin's days had it: it comes before the 30 minutes
        home = json.load(open(path))["minutes_from_the_call_to_the_gate"]
        doc["home"] = {"trips": home["n"], "avg": home["mean"], "p5": home["p5"], "p95": home["p95"]}
    drive = f"{doc['home']['avg']:.0f} minutes on average, and {doc['home']['p5']:.0f} to {doc['home']['p95']:.0f} for 90 of 100 cars" if doc.get("home") else ""
    doc["assumes"] = [y for x in doc["assumes"] for y in ([x, f"The drive home comes before the 30 minutes. It takes {drive}."] if drive and x.startswith("OTTO-Q knows how many minutes each drive home takes") else [x])]
    asis = next((x for r in (doc.get("easy") or {}).get("rows", []) if r["what"] == "as it is" for x in r["sizes"] if doc.get("week") and x["fleet"] == doc["week"]["largest"]), None)
    due = f"{asis['washes_on_time']:.0f} of 100" if asis and asis.get("washes_on_time") else ""
    doc["assumes"] = [x.replace(" {due}", f" Counted from the minute it falls due, {due} washes start within 30 minutes." if due else "") for x in doc["assumes"]]
    json.dump(doc, open(os.path.join(a.out_dir, "capacity.json"), "w"), indent=1, allow_nan=False)
    with open(os.path.join(a.out_dir, "capacity.md"), "w") as f:
        f.write("# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays\n\nSimulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.\n"
                "The standard is 30 minutes at most for a charge or a service to start. A wait for a charger counts from the minute the car could first have had one: at the gate, or, if it had\n"
                "to stand parked in the city at its calling line first or drove on with sensors that were due for a clean, from there. "
                + (f"The drive home comes before that and is not in the 30 minutes:\n{drive}. " if drive else "") + "A wash is timed from the minute the car is at the depot and free for it. One that falls due on the road waits for the car's next visit"
                + (f" (timed\nfrom the minute it fell due, {due} start within 30 minutes)" if due else "") + ".\n\nOne fleet works every day of the week, so a size holds in a season when it passes three tests:\n\n"
                "1. The fast model, 48 weeks or more (runs of 12 weeks without a break): each day of the week holds at least 95 times in 100. A day holds when at least 95% of its charges\n"
                "   and of its washes start within 30 minutes, riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM, and no car runs flat. What riders ask for is counted\n"
                "   up to 90% of the fleet at one time. Where the same cars would give them less even in a depot with a charger for every car (a cold day, thirsty cars), it is 97% of that.\n"
                "2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car is left at the gate, leaves short or with\n"
                "   work open.\n"
                f"3. The two service bays, by a calculation of {two_bays['days']:,} days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes, on the average day of the week.\n")
        f.write("\n## The largest fleet, by season\n\n| season | average air | largest fleet that holds | days it holds in the fast model | charges within 30 min in the fast model | charge wait in the fast model: average / 95 of 100 / longest, each on an average day; the longest on any day | days in the full twin (listed below) | fewer than one car a day over 30 min up to (fast model and bay calculation) | the next size |\n|---|---|---|---|---|---|---|---|---|\n")
        for d in out:
            size = d["largest"] or d["holds_in_the_fast_model"]
            q = next((x for x in d["chance"] if x["fleet"] == size), None)
            f.write(f"| {d['kind']} | {d['air_c']:g} °C | **{size or 'none of these'}**{'' if d['largest'] or not size else ' (fast model only)'} | {str(q['days_pass']) + ' of ' + str(q['days']) if q else '-'} | {str(q['within']) + '%' if q else '-'} | {str(q['avg']) + ' / ' + str(q['p95']) + ' / ' + str(q['max']) + ' min; ' + str(q['longest_any_day']) + ' min' if q else '-'} | "
                    f"{d.get('days_at_largest') or 'none'} | {d.get('few') or '-'} | {str(d['first_that_fails']) + ': ' + d['fails_because'] if d.get('first_that_fails') else '-'} |\n")
        for d in out:
            for x in d["misses_with_no_wait"]:
                f.write(f"\nIn a {d['kind']} a fleet of {x['fleet']} cars holds on {x['days_pass']} of {x['days']} {x['day'].capitalize()}s, and larger fleets hold more often. On none of its days does a car wait over {x['longest']} minutes. It misses on the riders' hours, or with one car that ran flat in the cold. "
                        f"One car is {100 / x['fleet']:.1f}% of such a fleet, so that is not the depot, and the size is not taken for the limit.\n")
        for d in out:
            if d["largest"] and (d["holds_in_the_fast_model"] or 0) > d["largest"]:
                f.write(f"\nIn a {d['kind']} the fast model alone holds {d['holds_in_the_fast_model']} cars too. The full twin has not played that size, so the table gives {d['largest']}.\n")
        at = [(d, next((x for x in d["chance"] if x["fleet"] == (d["largest"] or d["holds_in_the_fast_model"])), None)) for d in out]
        flat = [f"{q['flat']} in a {d['kind']} with {q['fleet']} cars" for d, q in at if q and q["flat"]]
        if flat:
            f.write(f"\nCars that ran flat, on all of these days of the fast model together: {', '.join(flat)}. Each such day counts as a day that does not hold.\n")
        for d, q in at:
            if q and q["days_riders_short"]:
                f.write(f"\nIn a {d['kind']} with {q['fleet']} cars riders got less than 97% of the hours they ask for on {q['days_riders_short']} of the {q['days']:,} days. On those days the same cars would give no more in a depot with a charger for each of them, so the depot is judged against that.\n")
        if doc.get("all_weeks") and doc.get("week"):
            w, n, day = doc["all_weeks"], doc["week"]["largest"], doc["all_weeks"]["day"].capitalize()
            back = next((x for x in (doc.get("easy") or {}).get("rows", []) if x["what"].startswith("a car drives to the riders first")), None)
            q = next(x for x in w["rows"] if x["fleet"] == n); judged, least = q["by_set"]["weeks"] + q["by_set"]["limit"], math.ceil(PASS / 100 * w["judge"])
            f.write(f"\n## How near the mark {n} cars stand\n\nIn the fast model a size at an edge is judged on {w['judge']} weeks. {n} cars hold on {judged} of those {w['judge']} {day}s" + (", the least that passes" if judged == least else f", where {least} pass")
                    + f". So the sizes at the edge were played on every mild week that was drawn to judge them: those {w['judge']}, {w['sets']['more']} more, {w['sets']['reviewer']} that a separate check inside this project drew after that, and {w['sets']['second_reviewer']} that a second check fixed before the first of them was played. {day} is the day that decides. How many of them hold:\n\n"
                    f"| cars | the {w['judge']} weeks that judge | {w['sets']['more']} more weeks | {w['sets']['reviewer']} weeks of a first check | {w['sets']['second_reviewer']} weeks of a second check | all {w['weeks']} weeks |\n|---|---|---|---|---|---|\n"
                    + "".join(f"| {'**' + str(x['fleet']) + '**' if x['fleet'] == n else x['fleet']} | {x['by_set']['weeks'] + x['by_set']['limit']} | {x['by_set']['more']} | {x['by_set']['reviewer']} | {x['by_set']['second_reviewer']} | {x['held']}: {x['held_pct']:.1f} in 100 |\n" for x in w["rows"]))
            below, m = [x for x in w["rows"] if x["fleet"] < n], q["missed"]
            f.write(f"\nThe mark is {PASS:.0f} in 100. " + (f"With {n} cars about 1 {day} in {w['weeks'] / (w['weeks'] - q['held']):.0f} misses it: **{n} is the edge itself**" if q["held_pct"] < 100 else f"With {n} cars no {day} misses it")
                    + (f", and {below[-1]['fleet']} cars hold with some room (1 in {w['weeks'] / (w['weeks'] - below[-1]['held']):.0f} misses)" if below and below[-1]["held_pct"] < 100 else "") + ". "
                    + (f"None of this counts the minutes of the drive back to the riders. With 11 to 12 minutes for it after each visit, and no delays on it, the most is **{back['largest']}** cars in the fast model. " if back and back["largest"] else "")
                    + (f"On {m['for_the_wait']} of the {m['n']} {day}s that {n} cars missed too many charges started late" + (f", and on the other {m['n'] - m['for_the_wait']} a car ran out of battery" if m['n'] > m['for_the_wait'] else "") + f". Over the {m['n']}, {m['within_least']:.1f} to {m['within_most']:.1f} in 100 charges started within 30 minutes, {m['cars_least']:.0f} to {m['cars_most']:.0f} cars waited longer, and the longest wait of the day was {m['longest_least']:.0f} to {m['longest_most']:.0f} minutes. "
                       f"{m['in_that_air']} of those {m['n']} days had {m['air_low']:.0f} to {m['air_high']:.0f} °C outside: a cool day on which the cabins need heat, and the chargers have no hours left for it. "
                       + (" ".join(f"The full twin played one such {day}, at {x['air_c']:g} °C with {x['fleet']} cars: {x['charge']['within']:g}% of its {x['charge']['n']} charges started within 30 minutes, and the longest wait was {x['charge']['max']:.0f} minutes." + wet(x) + in_the_fast_model(x) for x in cool)
                          if (cool := [x for x in doc.get("other_air", []) if x["day"] == day and x["fleet"] == n and not x["arm"] and round(m["air_low"]) - 0.5 <= x["air_c"] < round(m["air_high"]) + 0.5 and "January" not in x["kind"]]) else "The full twin has not played such a day: its mild days have the average air of the season.") + "\n" if m else "\n"))
        cold = next((d for d in out if d["kind"] == ORDER[-1]), None)
        lv = [x for x in cold["levels"] if not x["arm"] and x["fleet"] == cold["largest"]] if cold else []
        if lv:
            icy = [x for x in aside if "January" in x["kind"] and not x["arm"]]
            thin = [x for x in doc.get("other_air", []) if "January" in x["kind"] and x["fast"] and x["fast"].get("riders_with_a_charger_each")]        # on so cold a day the cars themselves are the limit
            f.write(f"\n**January is the least sure size.** Its coldest days set it, and the full twin " + ("has played " + " and ".join(f"one with {x['fleet']} cars at {x['air_c']:g} °C ({x['charge']['within']:g}% of the charges within 30 minutes, the longest wait {x['charge']['max']:g})" for x in icy) if icy else "has not played one of those") + f". Its January {'day' if len(lv) == 1 else 'days'} with {cold['largest']} cars had the average air, {cold['air_c']:g} °C, and {sum(x['posts_charging'] for x in lv) / len(lv):.0f} of the 30 chargers were at work on average. "
                    f"Between 8 PM and 1 AM riders were up to {100 - min(min(x['late_evening']) for x in lv):.0f} in 100 short of cars in an hour, though no car waited more than {max(2, *(x['charge']['max'] for x in lv)):.0f} minutes for a charger: too many were in to charge, which a larger depot does not change."
                    + "".join(f" On the day at {x['air_c']:g} °C riders got {x['riders_day']}% of the car-hours they ask for from 8 AM to 10 PM. With a charger for every car the same cars would give them {x['fast']['riders_with_a_charger_each']}% (the fast model). So the cold takes those hours, not the depot. Between 8 PM and 1 AM up to {100 - min(x['late_evening']):.0f} in 100 of the cars that riders ask for were missing in an hour. In that cold {x['called_to_charge']['over_20_pct']:.0f} in 100 calls for a charge came above 20% battery, the highest at {x['called_to_charge']['most']:.0f}%, so that no car runs flat in traffic, and {x['at_gate_under_5']} cars still reached the gate with less than 5%." for x in thin if x["holds"]) + "\n")
        mild = [x for x in next(d for d in out if d["kind"] == ORDER[0])["levels"] if not x["arm"]]
        chain = {}
        for x in mild:
            if x["day"] in ("Friday", "Saturday", "Sunday"):
                chain.setdefault((x["fleet"], x["run"]), {})[x["day"]] = x["battery"]
        chain = {k: v for k, v in chain.items() if len(v) > 1}
        if chain:
            f.write("\n## What a weekend takes out of the batteries, and what Sunday gives back\n\nThe battery of the whole fleet at 6 AM, in percent of all that it can hold, on the weekends of the full twin. A single day passes only if the fleet ends it with about as much as it began. In a real week a Friday and a Saturday may take more, because lighter days follow, "
                    "so no row here was failed for its battery. The fast model plays that for 12 weeks without a break.\n\n| cars | run | Friday 6 AM | Saturday 6 AM | Sunday 6 AM | Monday 6 AM |\n|---|---|---|---|---|---|\n")
            for (n, run), v in sorted(chain.items()):
                at = {**{k: v[k][0] for k in v}, **{e: v[k][1] for k, e in (("Friday", "Saturday"), ("Saturday", "Sunday"), ("Sunday", "Monday")) if k in v}}
                f.write(f"| {n} | `{run[:8]}` | " + " | ".join(f"{at[k]:.1f}%" if k in at else "not played" for k in ("Friday", "Saturday", "Sunday", "Monday")) + " |\n")
            after = [x for x in mild if x["day"] == "Sunday" and (x["fleet"], x["run"]) in chain]
            if after:
                f.write(f"\nOn a Sunday riders ask for fewer cars than there are, so the chargers catch up. On {'this Sunday' if len(after) == 1 else 'these Sundays'} {' and '.join(str(x['charge']['n']) for x in after)} charges waited "
                        f"{' and '.join(format(x['charge']['avg'], 'g') for x in after)} minutes on average and {max(x['charge']['max'] for x in after):.0f} at most.\n")
        f.write(f"\n## How long cars wait, by the size of the fleet\n\nThe fast model, the average day of a season. `Hours of work` are the hours that all cars together drive for riders in a day, and the last column is what they would earn at ${FARE[0]} to ${FARE[1]} an hour: "
                "an estimate from one operator's public figures (`db/migrations/0569`), before any cost, and not a result of the simulation. More cars work more hours also past the size that holds: the 30 minutes set the size, not the income.\n")
        for d in out:
            if d["chance"]:
                f.write(f"\n**{d['kind']}**\n\n| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |\n|" + "---|" * 9 + "\n"
                        + "".join(f"| {'**' + str(x['fleet']) + '**' if x['fleet'] == (d['largest'] or d['holds_in_the_fast_model']) else x['fleet']} | {x['avg']} min | {x['p95']} min | {x['max']} min | {x['longest_any_day']} min | {x['days_nobody_over_pct']:.0f}% | {x['visits']} | {x['work_hours']:,} | "
                                  f"${round(x['work_hours'] * FARE[0] / 1000):,},000 to ${round(x['work_hours'] * FARE[1] / 1000):,},000 |\n" for x in d["chance"]))
        f.write("\n## Each day of the week, fast model\n\nHow many of that day hold, the average wait for a charger, and how many in 100 charges start within 30 minutes. A size has 48 weeks, and 144 where the last column says 1,008 days.\n")
        for d in out:
            f.write(f"\n**{d['kind']}**\n\n| cars | " + " | ".join(DAYS) + " | all days |\n|" + "---|" * 9 + "\n")
            for x in d["chance"]:
                f.write(f"| {'**' + str(x['fleet']) + '**' if x['fleet'] == d['largest'] else x['fleet']} | " + " | ".join(f"{v['days_pass']}, {v['avg']} min, {v['within']:.2f}%" for v in x["week"].values()) + f" | {x['days_pass']:,} of {x['days']:,}, {x['avg']} min, {x['within']:.2f}% |\n")
        f.write(f"\n## A whole year\n\n{doc['year']['years']} Nashville years in the fast model, each 365 days without a break: each day has its own cold, heat and rain, and the riders of its day of the week. Rain makes the drives home later here, but it sends no car home for a sensor clean. All days count together here, not each day of the week by itself as for the sizes above.\n\n| cars | " + " | ".join(str(x["fleet"]) for x in doc["year"]["sizes"]) + " |\n|" + "---|" * (len(doc["year"]["sizes"]) + 1)
                + "\n| days that hold | " + " | ".join(f"{x['days_pct']:.1f}%" for x in doc["year"]["sizes"]) + " |\n| charges that start within 30 minutes | " + " | ".join(f"{x['within']:.2f}%" for x in doc["year"]["sizes"]) + " |\n| average wait, minutes | " + " | ".join(f"{x['avg']:.1f}" for x in doc["year"]["sizes"])
                + " |\n| longest run of days that do not hold | " + " | ".join(str(x["longest_bad_run_days"]) for x in doc["year"]["sizes"]) + " |\n| the weakest day of the week, days that hold | " + " | ".join("{1} {0:.1f}%".format(*min((v, k.capitalize()[:3]) for k, v in x["weekdays_pct"].items())) for x in doc["year"]["sizes"])
                + " |\n| cars that ran flat, a year | " + " | ".join(f"{x['flat_a_year']:.0f}" for x in doc["year"]["sizes"]) + " |\n"
                + ("| days that hold if a cabin takes the heat measured on two standing cars, 0.10 kW a degree and not 0.15 | " + " | ".join(f"{x['days_pct_measured_heat']:.1f}%" if "days_pct_measured_heat" in x else "" for x in doc["year"]["sizes"]) + " |\n" if any("days_pct_measured_heat" in x for x in doc["year"]["sizes"]) else ""))
        f.write("\nBy month, the share of days that hold:\n\n| cars | " + " | ".join(datetime(2026, m, 1).strftime("%b") for m in range(1, 13)) + " |\n|" + "---|" * 13 + "\n" + "".join(f"| {x['fleet']} | " + " | ".join(f"{v:.1f}%" for v in x["months_pct"].values()) + " |\n" for x in doc["year"]["sizes"]))
        if "limit" in doc:
            r = doc["limit"]
            way = lambda x: ("never" if not x["at_most"] else f"{x['at_most']:g}%") + (", and up to an hour early whenever a charger is open" if "hour" in x["also"] else "") + (", and a check of each car once in 24 hours" if "daily" in x["also"] else "") + (", and no car early for a sensor clean" if "sensor" in x["also"] else "")
            ways = list(dict.fromkeys(way(x) for x in r["rows"]))
            at = {(way(x), x["fleet"]): x for x in r["rows"]}
            tell = lambda x: f"{'holds' if x['pass'] else 'no'}: {x['weakest'][0].capitalize()} {x['weakest'][1]} of {r['weeks']}, {x['days_pass_pct']:.1f}% of all days, {x['avg']:.1f} min"
            mine = {w: sorted(n for v, n in at if v == w) for w in ways}          # a line that fails at the smallest size of the table was played with smaller ones too
            answer = lambda w: max((n for n in mine[w] if all(at[w, m]["pass"] for m in mine[w] if m <= n)), default=None)
            missed = lambda w: next(n for n in mine[w] if not at[w, n]["pass"])
            lucky = [(w, n) for w in ways for n in r["sizes"] if at[w, n]["pass"] and n > (answer(w) or 0)]
            f.write(f"\n## How early may a car be called home?\n\nThe sizes at the edge in a {r['kind']}, {r['weeks']} weeks each in the fast model, the same weeks for every line. A car that only needs a charge is called before it is near 10% only when OTTO-Q sees that the chargers will be full later. "
                    f"The lines differ in the most battery at which it may be called early for a charge. Three lines change one thing more. A car whose sensors are due comes at once in every line. A size holds when its weakest day of the week holds {-(-95 * r['weeks'] // 100)} of {r['weeks']} times.\n\n| called early at most at | half of the cars are called under | " + " | ".join(f"{n} cars: the weakest day of the week, all days, average wait" for n in r["sizes"]) + " | the answer |\n|" + "---|" * (3 + len(r["sizes"])) + "\n"
                    + "".join(f"| {w} | {at[w, r['sizes'][0]]['called_at']:.0f}% | " + " | ".join(tell(at[w, n]) for n in r["sizes"]) + f" | **{answer(w) or 'under ' + str(mine[w][0])}** |\n" for w in ways)
                    + "\nThe answer of a line is the largest size with every smaller size of the line holding too. The lines that fail at " + str(r["sizes"][0]) + " cars were played with smaller fleets as well."
                    + "".join(f" Called early at {w} at most, {n} cars pass and {missed(w)} do not: so near the edge that is chance, and the answer is {answer(w)}." for w, n in lucky) + "\n")
        hold = lambda x: f"{'holds' if x['pass'] else 'no'}: {x['weakest'][0].capitalize()} {x['weakest'][1]}"
        if "edge" in doc:
            ns = list(dict.fromkeys(x["fleet"] for x in doc["edge"]["rows"]))
            f.write(f"\n## How close the edge is\n\nThe sizes at the edge in a {doc['edge']['kind']}, {doc['edge']['weeks']} weeks each in the fast model, the same weeks for every line, and only the charge changes. In the full twin each car has its own charging speed and uses its own share of energy. "
                    f"A size holds when its weakest day of the week holds {-(-95 * doc['edge']['weeks'] // 100)} of {doc['edge']['weeks']} times: that day stands beside the answer.\n\n| what changes | " + " | ".join(f"{n} cars" for n in ns) + " |\n|" + "---|" * (1 + len(ns)) + "\n"
                    + "".join(f"| {w} | " + " | ".join(hold(next(x for x in doc["edge"]["rows"] if (x["what"], x["fleet"]) == (w, n))) for n in ns) + " |\n" for w in dict.fromkeys(x["what"] for x in doc["edge"]["rows"])))
        if "wear" in doc:
            r = doc["wear"]
            ns = sorted({x["fleet"] for x in r["rows"]})
            at = {(x["battery_pct"], x["fleet"]): x for x in r["rows"]}
            f.write(f"\n## If the batteries are not new\n\nIn both programs a battery holds as much as a new one. The twin gives each car a battery that is 88 to 100% healthy, 96% on average, and lets that slow its charge, but not what it holds. The fast model with batteries that hold less, {r['weeks']} weeks a size in a {r['kind']}: "
                    f"a size holds when its weakest day of the week holds {-(-95 * r['weeks'] // 100)} of {r['weeks']} times.\n\n| a battery holds | " + " | ".join(f"{n} cars" for n in ns) + " | largest that holds |\n|" + "---|" * (2 + len(ns)) + "\n"
                    + "".join(f"| {h['battery_pct']}% of a new one | " + " | ".join(hold(at[h["battery_pct"], n]) if (h["battery_pct"], n) in at else "" for n in ns) + f" | **{h['largest'] or 'none of these'}** |\n" for h in r["holds"]))
        if doc.get("margin") and doc["margin"]["fleet"]:
            f.write(f"\n**What one small error does to the {doc['week']['largest']} cars**, from the last two tables, in the fast model: " + "; ".join(f"{x['largest'] or 'none of the sizes played'} if {x['if']}" for x in doc["margin"]["checks"]) + ". "
                    + (f"The two service bays carry about {two_bays['largest']} cars as they are, by the calculation of {two_bays['days']:,} days: " + "; ".join(f"about {x['largest']} if {x['if']}" for x in doc["margin"]["bays"]) + ".\n" if doc["margin"].get("bays") else "\n"))
        if "range" in doc:
            r = doc["range"]
            f.write(f"\n## What to plan with, and what to promise\n\n**In mild weather, plan with {doc['plan_with']['fleet']} cars and promise {doc['promise']['fleet']}, while nobody has measured the inputs.** " + (f"A January week holds far fewer: {cold['largest']} with every input as it stands, and no such cases were played for it. " if cold and cold["largest"] else "")
                    + f"{doc['week']['largest']} is the most in mild weather with every input as it stands in inputs.md. {len(r['inputs'])} of them nobody has measured for this depot. "
                    f"Here they are off at the same time, for better or for worse: {r['sets']} cases, each with its own set of inputs drawn between a low and a high end, and the largest fleet that holds in a {r['kind']} in each case (the fast model, {r['weeks']} weeks a size). "
                    f"{doc['plan_with']['fleet']} cars hold in {doc['plan_with']['cases']} of the {r['sets']} cases, and {doc['promise']['fleet']} in {'all ' if doc['promise']['cases'] == doc['promise']['of'] else ''}{doc['promise']['cases']}. {r['between']} of the {r['sets']} cases give {r['low']} to {r['high']}, the least is {r['least']} and the most {r['most']}. {over_a_year(doc)}\n\n"
                    "| fleet | " + " | ".join(str(x["fleet"]) for x in r["held"]) + " |\n|" + "---|" * (1 + len(r["held"])) + f"\n| holds in, of {r['sets']} cases | " + " | ".join(str(x["cases"]) for x in r["held"]) + " |\n\n"
                    f"Not in these cases: the two service bays (with twice the repairs they reach their limit at about {mark_words(bays_alone(os.path.join(HERE, 'sweeps', 'bays_alone.txt'), 'repairs twice as often'))} cars), a depot where a car waits for a technician, the riders at the busiest hour, the mix of cars, a charge to less than 100%, the early calls, wrong drive times, cold and rain, a wash that calls a car home, dirt that stays on a parked car, "
                    "energy lost in a charger, power that a car takes while it stands in the depot, and the time to send a car's data. None of these sizes counts the drive back to the riders either.\n\n"
                    "| input | low end | used here | high end | how much it moves the answer (-1 to 1) |\n|---|---|---|---|---|\n" + "".join(f"| {x['input']} | {x['low']:g} | {x['used']:g} | {x['high']:g} | {x['moves']:+.2f} |\n" for x in r["inputs"])
                    + f"\nThe last column is the rank correlation of the input with the answer, over {r['sets']} cases. Chance alone gives up to {1.96 / math.sqrt(r['sets'] - 1):.2f} either way, so only the inputs beyond that show clearly ({sum(abs(x['moves']) > 1.96 / math.sqrt(r['sets'] - 1) for x in r['inputs'])} of the {len(r['inputs'])}).\n")
        if doc.get("easy"):
            e = doc["easy"]
            f.write(f"\n## Three things that the twin takes the easy way\n\nIn both programs a car that leaves the depot can take a rider at once, a wash that falls due on the road calls no car home, and dirt dries off the sensors of a parked car. Here each of them is turned around, and then all three. A {e['kind']}, {e['weeks']} weeks a size, the fast model.\n"
                    "Called home at the very minute, the washes come in waves, mostly on a Tuesday, three days after the weekend's: the three wash bays are late then at sizes that the chargers carry with ease. So a second line lets OTTO-Q bring a car in ahead of time.\n\n"
                    "| what changes | largest fleet that holds | its weakest day | the next size |\n|---|---|---|---|\n"
                    + "".join(f"| {x['what']} | **{x['largest'] or 'none of the sizes played'}** | {str(x['weakest'][1]) + ' of ' + str(e['weeks']) + ' ' + x['weakest'][0].capitalize() + 's' if x['weakest'] else '-'} | {str(x['next']['fleet']) + ': ' + str(x['next']['weakest'][1]) + ' of ' + str(e['weeks']) + ' ' + x['next']['weakest'][0].capitalize() + 's' if x['next'] else '-'} |\n" for x in e["rows"])
                    + chance_between(e)
                    + "\nThe miles of the drive back are in the days all the same: a car drives as many miles a day here as the published figure, which has every mile in it. Only its minutes are not.\n")
        if "planning" in doc:
            f.write(f"\n## What it is worth to plan each call home\n\nThe same depot, cars and riders in a {doc['planning']['kind']}, and only the way a car is called home changes. From the fourth line on, each line adds to the one above it.\n"
                    "The first line is not today's depot. It has every other fix of README.md, and it calls cars at 10% battery where today's software calls them at 40 to 45%. The fast model.\n\n| how a car is called home | largest fleet that holds | its days | the next size |\n|---|---|---|---|\n"
                    + "".join(f"| {x['what']} | **{x['largest'] or 'none'}** | {(str(x['days_pass']) + ' of ' + format(x['days'], ',')) if x['largest'] else '-'} | " + (f"{x['next']['fleet']}: {x['next']['days_pass']} of {x['next']['days']} days, {x['next']['within']:.1f}% within 30 minutes" if x["next"] else "-") + " |\n" for x in doc["planning"]["steps"]))
        if "sensors" in doc:
            old = [s for s in newest.values() if (s.get("rules") or {}).get("rules") == 9 and s["fleet"] > 400 and s.get("sensors_due") and s["sensors_due"]["wait"]]
            held = [100 - s["sensors_due"]["wait"]["within_30_pct"] for s in old if s["fleet"] == 475]
            f.write("\n## Cars with dirty sensors\n\nUntil rules 9 the engine's own gate stood in front of this call: while the depot looked busy, a car whose sensors were due for a clean was refused, minute after minute, and worked on. " + (f"On {len(held)} days with 475 cars that held about half of them ({min(held):.0f} to {max(held):.0f} in 100) for more than 30 minutes, the longest for {max(s['sensors_due']['wait']['max'] for s in old if s['fleet'] == 475) / 60:.1f} hours, " if held else "")
                    + "and no figure showed it. An independent check found it. Now such a car is called at once. The planner sees the dirt coming, as it sees a battery run down, and before a rush for the chargers a car may come a little early for its clean, from 25% dirt. "
                    f"The largest fleet that holds in a {doc['sensors']['kind']}, each line on {max(x['days'] for x in doc['sensors']['rows']) // 7} weeks of the fast model:\n\n| what changes | largest fleet that holds | the next size |\n|---|---|---|\n"
                    + "".join(f"| {x['what']} | **{x['largest'] or 'none of the sizes played'}** | " + (f"{x['next']['fleet']}: {x['next']['days_pass']} of {x['next']['days']} days, {x['next']['within']:.1f}% within 30 minutes" if x["next"] else "-") + " |\n" for x in doc["sensors"]["rows"])
                    + "\nThe twin's rule for rain never works (it looks for the day under another name), and the days of the full twin that count for a size were dry. So these sizes hold for days on which rain sends no car home for a sensor clean. How often a real robotaxi needs a clean that its own washers cannot do, dry and wet, is the thing to ask an operator.\n")
        c = doc["codes"]
        f.write("\n## Faults, and where each is put right\n\nNo car works with an open fault, and none leaves the depot with one (Chase, 2026-12-30; `CLAUDE.md`, rule 9). "
                + (f"On the {c['days']} days of the full twin here {c['came_up']:,} faults came up, 1 for each {c['car_days'] / c['came_up']:.0f} days of a car. {c['on_the_way_home_already']} came while the car was on its way home already, and each of the others called its car within {c['called_longest']:g} minute{'' if c['called_longest'] == 1 else 's'}"
                   + (f", but for {c['not_called']}" + (" whose car could not drive after a collision and was towed" if c["not_called"] == c["towed"] else "") if c["not_called"] else "") + f". {c['in_a_bay']} needed a service bay. {'No car' if not c['left_with_a_fault'] else str(c['left_with_a_fault'])} of the {c['left']:,} that left had one open. " if c["came_up"] else "")
                + "The twin's list has 22 codes and counts all of them alike. `p4_codes.sql` sorts them: 17 are faults, and 5 are messages, such as \"software update available\" or \"heavy rain\", for which no car comes home. **The sorting is ours, until a car maker gives its own.** It decides what the depot carries (the calculation of " + f"{two_bays['days']:,}" + " days):\n\n"
                  "| rule | cars at which 5 in 100 jobs start late: two bays | with a third bay |\n|---|---|---|\n"
                + "".join(f"| {x['what']} | {x['says'][0]} | {x['says'][1]} |\n" for x in c["rows"])
                + "\nHow often is the twin's own rate, 0.0001 a driving minute, from the disengagement reports of California's test cars. Nobody publishes how often a robotaxi has a fault.\n")
        f.write(f"\n## The two service bays, by a calculation of {two_bays['days']:,} days\n\nAt most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. On the average day of the week the two bays reach that mark at about {two_bays['largest']} cars. A Saturday alone has more jobs, and there they reach it at about {two_bays['saturday']['largest']}" + "".join(f": with {x['fleet']} cars {x['jobs_a_day']:g} jobs come and {x['late_pct']:g} in 100 are late" for x in two_bays['saturday']['sizes'] if x['fleet'] == n) + f".\n\n"
                "| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |\n|---|---|---|---|---|---|---|---|\n")
        for b in bays:
            near = [x for x in every_day if abs(x["fleet"] - b["fleet"]) <= NEAR]
            n, late = sum(x["bay_came"]["n"] for x in near if x["bay_came"]), sum(x["bay_late"] for x in near)
            lo, hi = leaves_open(late, n)
            f.write(f"| {b['fleet']} | {b['jobs_a_day'] if b['jobs_a_day'] is not None else '-'} | {str(b['late_pct']) + '%' if b['jobs_a_day'] is not None else 'the bays cannot keep up'} | {str(b['avg']) + ' min' if b['avg'] is not None else '-'} | {b['ahead_a_day'] if b['ahead_a_day'] is not None else '-'} | {b['busy_pct']:g}% | "
                    f"{f'{late} of {n} on {len(near)} day' + 's' * (len(near) > 1) if n else 'none yet'} | {f'{lo} to {hi}%' if n else '-'} |\n")
        if doc.get("both"):
            f.write("\n## The same days in both programs\n\nEach full day played again in the fast model, from the same cars with the same batteries at 6 AM, the same riders and the same rules, 16 times with other chances. On the days under rules 10 each car also keeps its own energy use and charging speed. The share within 30 minutes is of all charges of the day. "
                    f"Days of older rules stand here for this comparison only: they do not count for a size.\n\n"
                    "| rules | cars | day | full twin: average / 95th / longest wait | within 30 min | fast model: average / 95th / longest | within 30 min, the least and the most of 16 | the day passes in the full twin; in the fast model | run |\n|---|---|---|---|---|---|---|---|---|\n"
                    + "".join(f"| {x['rules']:g} | {x['fleet']} | {x['day']}, {x['air_c']:g} °C | {x['full']['avg']:.1f} / {x['full']['p95']:.0f} / {x['full']['max']:.0f} min | {x['full']['within']}% of {x['full']['charges']} | {x['fast']['avg']:.1f} / {x['fast']['p95']:.0f} / {x['fast']['max']:.0f} min | {x['fast']['within']}% ({x['fast']['within_least']} to {x['fast']['within_most']}) | {'yes' if x['full']['pass'] else 'no'}; {x['fast']['passes']} of {x['fast']['plays']} | `{x['run'][:8]}` |\n" for x in sorted(doc["both"], key=lambda x: (-x["rules"], x["air_c"], x["fleet"], x["run"]))))
            own = [x for x in sorted(doc["both"], key=lambda x: (x["air_c"], x["fleet"], x["run"])) if x["full"].get("own_cars")]
            if own:
                f.write("\nThe energy of the same days, for the days whose cars bring their own energy use and charging speed:\n\n| cars | day | a car used: full twin / fast model | the fleet's battery at the end: full twin | fast model, and the least and the most of 16 | run |\n|---|---|---|---|---|---|\n"
                        + "".join(f"| {x['fleet']} | {x['day']}, {x['air_c']:g} °C | {x['full']['kwh_a_car']:.1f} / {x['fast']['kwh_a_car']:.1f} kWh | {x['full']['battery_end']:.1f}% | {x['fast']['battery_end']['avg']:.1f}% ({x['fast']['battery_end']['least']:.1f} to {x['fast']['battery_end']['most']:.1f}) | `{x['run'][:8]}` |\n" for x in own))
        for d in out:
            if not d["levels"]:
                continue
            f.write(f"\n## The full twin's days: {d['kind']}\n\n"
                    + ((f"Service bays, all these days together: {d['bay']['within']}% of the {d['bay']['n']} jobs that came by themselves started within 30 minutes, the longest wait {d['bay']['max']} minutes" if d["bay"]["n"] > 1 else f"Service bays: the one job that came by itself started after {d['bay']['max']:.0f} minutes")
                       + f" ({d['bay']['planned']} jobs more were upkeep that started ahead of its day). " if d["bay"] else "")
                    + (seen(d) if d["largest"] else "") + gate(d) + "\n\n"
                    "| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n")
            for x in d["levels"]:
                c, w, b, h = x["charge"], x["wash"], x["bay_came"], x["hours"]
                f.write(f"| {x['fleet']} | {x['day']} | {x['arm'] or 'base'} | {'yes' if x['pass'] else 'no: ' + ', '.join(x['fails_on'])} | {c['avg']} / {c['p95']} / {c['max']} min | {c['within']}% of {c['n']} | {x['at_gate']['avg']} / {x['at_gate']['max']} min | "
                        f"{w['avg']} / {w['max']} min | {b['within'] if b else '-'}% of {b['n'] if b else 0} | {x['over']['charge']}, {x['over']['wash']}, {x['bay_late']} | {x['upkeep']['done']} / {x['upkeep']['needed']:g} | {x['rider_hours_met']}% | {round(h['out'] + h['ready'], 1)}% | {x['posts_charging']} | {x['mwh_a_day']} MWh / {round(x['peak_kw'] / 1000, 1)} MW | {x['miles_a_car']} | "
                        f"{x['battery'][0]} to {x['battery'][1]}% | `{x['run'][:8]}` |\n")
            harder = [x for x in d["levels"] if x["from_the_need"] and x["sensors_due"]]
            if harder:
                f.write("\nThe same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, "
                        "if what they ask for above 90% of the fleet counts too.\n\n| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |\n|"
                        + "---|" * 12 + "\n" + "".join(f"| {x['fleet']} | {x['day']} | {x['from_the_need']['avg']} / {x['from_the_need']['max']} min | {x['from_the_need']['within']}% | {x['sensors_due']['cars']}: {x['sensors_due']['called_late']} | "
                                                        + (f"{x['sensors_due']['wait']['avg']} / {x['sensors_due']['wait']['max']} min" if x["sensors_due"]["wait"] else "-") + f" | " + (f"{x['faults']['came_up']} ({x['faults']['by_work'].get('fault_repair', 0)})" if x["faults"] else "-") + f" | {x['rider_hours_met']}% | {x['all_riders_met']}% | {x['hours_over_90']} | {x['rest_night']} | `{x['run'][:8]}` |\n" for x in harder))
        if doc.get("other_air"):
            f.write("\n## Single days at another air, in the full twin\n\nOne day cannot judge a size, so none of these counts above. They test the fast model on the kind of day that decides a size. The fast model played each of them again from the same cars at 6 AM, 16 times with other chances.\n\n"
                    "Riders' hours are those from 8 AM to 10 PM. In brackets, on a day on which riders got less than 97% of them: what the same cars would give them in a depot with a charger for every car, by the fast model. The day is judged against that.\n\n"
                    "| cars | day | average air | holds in the full twin | charge wait: average / 95th / longest | within 30 | riders' hours met | battery | fast model: passes, average wait, within 30 (the least and the most of 16) | run |\n|---|---|---|---|---|---|---|---|---|---|\n"
                    + "".join(f"| {x['fleet']} | {x['day']}, {x['kind'].split()[-2]} | {x['air_c']:g} °C{rain(x)} | {'yes' if x['holds'] else 'no: ' + ', '.join(x['fails_on'])} | {x['charge']['avg']} / {x['charge']['p95']} / {x['charge']['max']} min | {x['charge']['within']}% of {x['charge']['n']} | {x['rider_hours_met'] if x['riders_day'] is None else x['riders_day']}%{" ({}%)".format(x["fast"]["riders_with_a_charger_each"]) if x["fast"] and x["fast"].get("riders_with_a_charger_each") else ""} | {x['battery'][0]} to {x['battery'][1]}% | "
                              + (f"{x['fast']['passes']} of {x['fast']['plays']}, {x['fast']['avg']:.1f} min, {x['fast']['within']}% ({x['fast']['within_least']} to {x['fast']['within_most']})" if x["fast"] else "-") + f" | `{x['run'][:8]}` |\n" for x in doc["other_air"]))
        if once:
            f.write(f"\n## Many cars at once, by fleet size\n\nAt 5 PM on a mild Wednesday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, {doc['at_once']['days']} days a line.\n"
                    "The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.\n\n")
            many = sorted({x["cars"] for x in doc["at_once"]["rows"]})
            f.write("| cars in the fleet | " + " | ".join(f"{c} at once" for c in many) + " | the most at once with 95 in 100 within 30 minutes |\n|" + "---|" * (len(many) + 2) + "\n")
            for m in doc["at_once"]["most"]:
                f.write(f"| {m['fleet']} | " + " | ".join(next(f"{x['avg']} min, {x['within']:.0f}" for x in doc["at_once"]["rows"] if x["fleet"] == m["fleet"] and x["cars"] == c) for c in many) + f" | **{m['cars'] or 'under ' + str(many[0])}** |\n")
        if doc.get("any_hour"):
            r, hours = doc["any_hour"], sorted({x["hour"] for x in doc["any_hour"]["rows"]})
            clock = lambda h: datetime(2026, 9, 16, h).strftime("%-I %p")
            f.write(f"\n## Many cars at once, at any hour\n\nThe emptiest cars on the road are all called home in one minute, on top of the day's own calls. The most of them with 95 in 100 on a charger within 30 minutes of the gate, and in brackets within 10 minutes. The fast model, {r['days']} days a number; the numbers tried are {', '.join(map(str, r['tried']))}. 0 means fewer than {r['tried'][0]}. A day begins at 6 AM, so 12 AM and 3 AM are the night after it.\n\n"
                    "| cars in the fleet | day | " + " | ".join(clock(h) for h in hours) + " | at any hour |\n|" + "---|" * (len(hours) + 3) + "\n")
            for z in r["least"]:
                f.write(f"| {z['fleet']} | {z['day'].capitalize()} | " + " | ".join(next(f"{x['within_30']} ({x['within_10']})" for x in r["rows"] if (x["fleet"], x["day"], x["hour"]) == (z["fleet"], z["day"], h)) for h in hours) + f" | **{z['within_30']}** ({z['within_10']}), {100 * z['within_30'] / z['fleet']:.0f} in 100 of the fleet |\n")
        if doc.get("when_broken"):
            f.write(f"\n## When something breaks, by fleet size\n\nA mild day with a failure at 5 PM. The fast model, {doc['when_broken'][0]['days']} days a line: how many in 100 of the day's charges start within 30 minutes, the longest wait of the average day, and how many days pass. "
                    + broken_in_both(outage, doc["when_broken"]) + "\n\n"
                    "| cars in the fleet | " + " | ".join(b["what"] for b in doc["when_broken"]) + " |\n|" + "---|" * (len(doc["when_broken"]) + 1) + "\n")
            for i, x in enumerate(doc["when_broken"][0]["rows"]):
                f.write(f"| {x['fleet']} | " + " | ".join(f"{b['rows'][i]['within']:.1f}, {b['rows'][i]['max']:.0f} min, {b['rows'][i]['days_pass']}" for b in doc["when_broken"]) + " |\n")
            f.write("| **the largest fleet that still holds on that day** | " + " | ".join(f"**{b['holds'] or 'under ' + str(b['rows'][0]['fleet'])}**" + (", the largest tried" if b["holds"] == b["rows"][-1]["fleet"] else "") for b in doc["when_broken"]) + " |\n")
        if surge:
            f.write("\n## Many cars at once, in the full twin\n\nThe same at 5 PM on a mild Wednesday of the full twin (2026-09-16), one day for each number of cars. " + old_rules(surge) + "\n\n"
                    "| rules | fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |\n|---|---|---|---|---|---|---|---|---|\n")
            for s in surge:
                f.write(f"| {s['rules']:g} | {s['fleet']} | {s['cars']} | {s['battery']}% | {s['avg']} / {s['p95']} / {s['max']} min | {s['within']}% | {s['others_max']} min | {s['clear_min'] or 'none did'} | `{s['run'][:8]}` |\n")
        if outage:
            hm = lambda t: datetime.fromisoformat(t).astimezone(CT).strftime("%-I:%M %p")
            f.write("\n## A transformer fails\n\nThe same day of the full twin twice, with and without the failure. " + old_rules(outage) + "\n\n"
                    "| rules | fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |\n|---|---|---|---|---|---|---|---|---|\n")
            for o in outage:
                for name, x in (("with it", o["with"]), ("without it", o["without"])):
                    f.write(f"| {o['rules']:g} | {o['fleet']} | {o['posts_stopped']} working chargers stop from {hm(o['from'])} to {hm(o['to'])}; about {o['posts_left']:.0f} of 30 work | {name} | {x['avg']} / {x['max']} min | {x['within']}% | {x['over']} | {x['rider_hours_met']}% | `{o['run'][:8]}` |\n")
        f.write("\n## What these days stand on\n\n" + "".join(f"- {x}\n" for x in doc["assumes"]))
    for d in out:
        print(d["kind"], "largest", d["largest"], "fewer than one car a day over 30", d["few"], "first fail", d["first_that_fails"], [(x["fleet"], x["arm"], x["pass"]) for x in d["levels"]])


if __name__ == "__main__":
    main()

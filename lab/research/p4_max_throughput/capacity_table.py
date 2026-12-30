#!/usr/bin/env python3
"""The capacity table: how many cars the standard depot looks after, by kind of day.

Three tests, and a size must pass them all:
  the full twin   lab days played minute by minute by production's engine with the lab's planner (scores.jsonl). A day counts when it was run from the
                  committed files at one minute a tick (run_p4.sh --step 1), under the newest rules of those files (their number is RULES in run_p4.sh, and
                  each run keeps the one it had). The newest row of a run wins, so every figure has the run it came from. A day takes an hour and a half.
  the fast model  48 days of each kind and size, with other chances each (sweeps/chance.json, sweep.py chance). One full day cannot tell a size that holds
                  nearly always from one that holds two days in three: on 2026-12-30 two days of 650 cars passed and one failed, on more broken posts.
  the two bays    a calculation of 2,000 days of the two service bays alone (sweeps/bays_alone.txt, the block "The rules here"): of the jobs that come by themselves
                  (repairs, tires, upkeep that had fallen due) at most 5 in 100 may wait over 30 minutes. About 15 such jobs come in a day, so a day cannot tell 5 in
                  100 from 15. The full days are the check on that calculation: all base days within 50 cars of a size together, how many of their jobs were late, and
                  the range that count leaves open (Wilson, 95 in 100, drawn 1.4 times wider: jobs come in bunches, and days of one seed share their random events).

  arm       the rules of the day: when a car is called home (look ahead, daily check, battery only), the charge target, and any lab dial that is not at its own
            default. The base arm is the one the headline uses: look ahead, 100%, no other change.
  passes    in the full twin a size is judged on all its days together: of all its charges, of all its washes, and of all its jobs, at least 95 in 100 started
            within 30 minutes. The battery stock too is judged over the days together, because a settled fleet moves by 1 to 2 points a day by chance.
            Everything else a day must do (nobody left at the gate, nobody short or with work open, riders served) it must do on every one of them.
            In the fast model a size passes when at least 95 in 100 of its days do, each judged by itself: 46 of 48.
  largest   the largest fleet that the full twin played and that passes every test, with no smaller size failing any.
  first_that_fails   the smallest size that fails a test, and which.
  few       the largest size, up to that one, at which fewer than one car a day waits over 30 minutes for anything: posts and washes from the fast model's days,
            the service bays from the long calculation.
  year      the share of a Nashville year's 365 days that each size holds, in the fast model (sweeps/year.json, sweep.py year).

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
ORDER = ["mild weekday", "mild Friday", "mild Saturday", "mild Sunday", "July weekday", "January weekday", "January Saturday"]
WEEK = ORDER[:4]         # one fleet must do every day of a week
USUAL_AIR = {1: 4.2, 7: 27.1, 9: 19.8}             # the month's average day (run_p4.sh)
# dials that say what KIND of day it is or follow from it, so they name no arm
OF_THE_DAY = {"air_mean_c", "plan_burn_kw", "rules"}
BASE = {"look_ahead_h": 24, "ahead_max_pct": 35, "checkin_h": 24, "charge_target_pct": 100}
NEAR = 50             # cars: engine days within this many cars of a size are read together for the service bays
WORDS = {                                            # what a dial of the lab files means, when a day changes it
    "whatif_all_waymo": lambda v: "one operator's two car models, half each", "whatif_ipace_slow": lambda v: "one car model takes 2 hours for its last 20%",
    "whatif_no_planning": lambda v: "no look at the chargers before it comes", "whatif_todays_calls": lambda v: "OTTO-Q calls cars as it does today, at a 10% line",
    "whatif_computer_15": lambda v: "each car's computer uses 1.5 kW, not 1", "standby_kw": lambda v: f"a parked car uses {v:g} kW, not 0.5",
    "work_kmh": lambda v: f"{round(143 * v / 16.8):g} miles a car a day, not 143", "night_calls": lambda v: "no calls at night for cars that riders do not need",
    "late_cars": lambda v: "no car is late on its way home", "code_wait_min": lambda v: "a third small trouble code calls a car at once", "delay_reserve_min": lambda v: "a car keeps 5% at the gate in any weather",
    "early_min": lambda v: f"a car comes at most {v:g} minutes before its charger is free, not 15", "ahead_slack_min": lambda v: f"a busy hour is prepared {v:g} minutes ahead, not 60",
}
# How the cars are called home, step by step: the arm of sweeps/policy.json, and its words for the reader of the table
CALLS = [("1", "The software today: a car comes home at 10% battery, and many come in waves at night"),
         ("1c", "Each car comes home near 10% battery, and nothing looks at the chargers first"),
         ("2", "OTTO-Q calls each car near 10% battery, when a charger will be free for it"),
         ("4", "OTTO-Q also checks each car once in 24 hours"),
         ("6", "OTTO-Q also calls cars early before a busy hour, at 35% battery or less")]
# What every day here stands on, for the reader of the table (the cockpit draws these as they are: short, plain sentences). Where each comes from:
# README.md, "What the number stands on".
ASSUMES = [
    "Each car drives about 143 miles on a weekday, and 150 miles a day over the week.",
    "Riders ask for at most 90% of the fleet at one time. The hours follow a month of real trips in Chicago.",
    "The fleet has the live twin's mix of cars. No operator has this exact mix.",
    "A car comes home near 10% battery. In cold air it comes a little earlier, so that it can stand 90 minutes in traffic.",
    "After 24 hours out, OTTO-Q calls a car for a check. It does this only when a charger is free and no emptier car needs it. After 48 hours it calls the car in any case.",
    "OTTO-Q can call a car early, at 35% battery or less, before a busy hour. The live depot does not do this yet.",
    "On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.",
    "Each car charges to 100%.",
    "Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.",
    "The computer and the sensors of a car use 1 kW. A parked car uses 0.5 kW.",
    "A robot connects the charger and cleans the cabin at the charger. A wash takes 6.5 minutes. The robots do not break down.",
    "The site has power for every charger at full speed. A charger breaks down about once in 2 days, and its repair takes 1 to 3 hours.",
    "When riders ask for fewer cars, some cars park away from the depot. The depot has places for 131 cars.",
    "January and July are average days. A colder or a hotter day holds fewer cars.",
    "Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. The live depot does not do this yet.",
    "About 1 car in 100 breaks down each day. This is an assumption, not a measurement.",
    "A third small trouble code sends a car to a service bay when a bay is free. Until then the car works, for 4 hours at most.",
    "A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. Technicians and parts are there day and night.",
    "The time for a car to send its driving data is not in these days.",
    "A car that leaves can take a rider at once. The drive back to the riders is not counted.",
    "Cars never block one another inside the depot, and there is no line at the gate itself.",
]


def bays_alone(path: str) -> list[dict]:
    """The long calculation of the two service bays, by fleet size: its first block is the rules of these files."""
    out, here = [], False
    for line in open(path):
        if line.startswith("The rules here:"):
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
        raise SystemExit("no block 'The rules here' in " + path)
    return out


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
    day = {4: "Friday", 5: "Saturday", 6: "Sunday"}.get(d.weekday(), "weekday")
    off = s["rules"].get("air_mean_c", USUAL_AIR.get(d.month, 0)) - USUAL_AIR.get(d.month, 0)
    return ("cold " if off < -1 else "hot " if off > 1 else "") + f"{MONTH.get(d.month, d.strftime('%B'))} {day}"


def arm(s: dict, usual: dict) -> str:
    """The rules in words. "" is the base arm."""
    r, out = s["rules"], []
    strict = not r.get("look_ahead_h") and not r.get("checkin_h")
    if strict:
        out.append("a car comes home for its battery only")
    elif not r.get("look_ahead_h"):
        out.append("no early calls before a busy hour")
    elif r.get("ahead_max_pct") != BASE["ahead_max_pct"]:
        out.append(f"early calls only at {r['ahead_max_pct']:g}% battery or less")
    if r.get("checkin_h") and r["checkin_h"] != BASE["checkin_h"]:
        out.append(f"a check each {r['checkin_h']:g} hours")
    if r["charge_target_pct"] != BASE["charge_target_pct"]:
        out.append(f"cars charge to {r['charge_target_pct']:g}%")
    if not r.get("battery_cooled_while_charging"):
        out.append("warm air slows a charge as in the live twin")
    for k, v in r.items():
        if k in OF_THE_DAY or k in BASE or (strict and k == "night_calls") or (k == "early_min" and r.get("whatif_no_planning")):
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
        "fleet": s["fleet"], "run": s["run"], "seed": int(s["db"].removeprefix("ottoq_cap_normal_day_").split("_")[1]), "arm": arm(s, usual), "pass": s["pass"], "fails_on": s["fails_on"],
        "charge": wait(s["charge_wait"]), "wash": wait(s["wash_wait"]), "bay": wait(s["bay_wait"]), "bay_came": wait(s.get("bay_wait_not_planned") or s["bay_wait"]), "bay_late": s["bay_over_30_not_planned"], "every_job_within": s["any_wait_within_30_pct"], "over": s["over_30_by_job"], "by_owner": {o: wait(w) for o, w in s["charge_wait_by_owner"].items()},
        "gate_to_ready": s["gate_to_ready"]["mean"], "visits": s["visits"], "visits_a_car": s["visits_per_car"], "washes": s["washes"], "charges": s["charges"],
        "hours": {"out": h.get("out", 0), "ready": h.get("ready, not needed yet", 0), "charging": h.get("charging", 0), "home": h.get("driving home", 0),
                  "work": h.get("being cleaned, checked or repaired", 0), "waiting": h.get("waiting", 0), "towed": h.get("being towed", 0)},
        "rider_hours_met": s["rider_hours_met_pct"], "posts_charging": s["posts_charging"], "miles_a_car": s["miles_per_car"], "kwh_a_car": s["kwh_per_car"], "mwh_a_day": s["chargers_mwh_a_day"], "peak_kw": s["chargers_peak_kw"], "grid_peak_kw": s["grid_peak_kw"],
        "battery": s["battery_stock_pct"], "rest_day": s["most_resting_elsewhere_day"], "rest_night": s["most_resting_elsewhere_night"],
        "upkeep": {"ahead": s["upkeep_ahead"], "done": sum(s["upkeep_done"].values()), "needed": s["upkeep_needed"]}, "broke_down_inside": len(s["broke_down_inside"]),
        "gate_hour": s["gate_busiest_hour"], "longest_out_h": s["longest_out_h"], "out_over_25h": s["cars_out_over_25_h"], "not_seen": s["cars_not_seen"], "at_gate_under_5": s["at_gate_under_5_pct"], "why": s["why"],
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
    if sum(x["battery"][0] - x["battery"][1] for x in days) / len(days) > STOCK / math.sqrt(len(days)):
        low.append("battery stock")
    return {"fleet": fleet, "days": len(days), "pass": not other and not low, "fails_on": low + other, "charge_within": share("charge"), "wash_within": share("wash"), "every_job_within": every,
            "bay": {"late_pct": None if calc is None else round(calc, 1), "seen_n": n, "seen_late": late, "seen_days": len(near), "seen_low_pct": lo, "seen_high_pct": hi, "fits": calc is not None and lo <= calc <= hi},
            "over_a_day": round(sum(x["over"]["charge"] + x["over"]["wash"] + x["bay_late"] for x in days) / len(days), 2), "avg": round(sum(x["charge"]["avg"] * x["charge"]["n"] for x in days) / max(1, sum(x["charge"]["n"] for x in days)), 1),
            "max": max(x["charge"]["max"] for x in days)}


def by_chance(rows: list[dict]) -> list[dict]:
    """The fast model's days of one kind, by size, in the words of this table."""
    return [{"fleet": x["fleet"], "days": x["days"], "days_pass": x["days_pass"], "pass": x["pass"], "within": x["within_30_pct"], "worst_day_within": x["worst_day_within_30_pct"], "avg": round(x["wait_mean"], 1),
             "p95": round(x["wait_p95"]), "max": round(x["wait_max"]), "over_a_day": x["cars_over_30_a_day"], "days_nobody_over": x["days_nobody_over_30"], "visits_a_car": x["visits_a_car"], "kwh_a_car": round(x["kwh_a_car"], 1)} for x in rows]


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
            return f"{fast[n]['days_pass']} of {fast[n]['days']} days pass in the fast model"
        return ""
    first = next(((n, fails(n)) for n in sorted({*full, *fast}) if fails(n)), (None, ""))
    best = max((n for n in full if n in fast and (first[0] is None or n < first[0])), default=None)
    few = None
    for n in sorted(fast):
        if best is None or n > best or fast[n]["over_a_day"] + (bay_share(bays, n, "late_a_day") or 0) >= 1:
            break
        few = n
    return {"largest": best, "first_that_fails": first[0], "fails_because": first[1], "few": few}


def seen(d: dict) -> str:
    """How often the depot sees a car, at the largest size: a car whose battery lasts longer than a day can be out longer than a day."""
    x = [v for v in d["levels"] if not v["arm"] and v["fleet"] == d["largest"]]
    return (f"The full twin played this size on {len(x)} day{'s' if len(x) > 1 else ''}. Of its {d['largest']} cars {round(sum(v['out_over_25h'] for v in x) / len(x))} were out for more than 25 hours at one time, "
            f"the longest {max(v['longest_out_h'] for v in x)} hours, and {round(sum(v['not_seen'] for v in x) / len(x))} did not come to the depot in the 24 hours.")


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
        newest[s["run"]] = s
    rules = max((s["rules"].get("rules", 0) for s in newest.values() if "rules" in s), default=0)
    counts = [s for s in newest.values() if "rules" in s and "over_30_by_job" in s and s["hours"] >= 23.9 and (a.any or (s["rules"]["minutes_a_tick"] == 1 and s["rules"].get("rules", 0) == rules))]
    if not counts:
        raise SystemExit("no day that counts in " + a.scores)
    print(f"{len(counts)} days under rules {rules:g}")
    bays = bays_alone(os.path.join(HERE, "sweeps", "bays_alone.txt"))
    fast = json.load(open(os.path.join(HERE, "sweeps", "chance.json")))
    year = json.load(open(os.path.join(HERE, "sweeps", "year.json")))
    # a lab dial's usual value: what most of the days ran with
    usual = {}
    for k in {k for s in counts for k in s["rules"]}:
        vs = [s["rules"].get(k) for s in counts if s["rules"].get(k) is not None]
        usual[k] = max(set(vs), key=vs.count)
    days = {}
    for s in counts:
        days.setdefault(kind(s), {"air_c": s["rules"].get("air_mean_c"), "levels": []})["levels"].append(level(s, usual))
    out, every_day = [], [x for d in days.values() for x in d["levels"] if not x["arm"]]
    for k in sorted(days, key=lambda k: (ORDER.index(k) if k in ORDER else 99, k)):
        d = days[k]
        d["levels"].sort(key=lambda x: (x["arm"] != "", x["arm"], x["fleet"], x["seed"]))
        size, sizes = {}, []
        for x in d["levels"]:
            if not x["arm"]:
                size.setdefault(x["fleet"], []).append(x)
        for f in sorted(size):
            sizes.append(together(f, size[f], [x for x in every_day if abs(x["fleet"] - f) <= NEAR], bays))
        chance = by_chance(fast[k]["rows"]) if k in fast else []
        v = verdict({z["fleet"]: z for z in sizes}, chance, bays)
        with_bay = [x for x in d["levels"] if x["bay_came"]]
        jobs, planned = sum(x["bay_came"]["n"] for x in with_bay), sum(x["upkeep"]["ahead"] for x in with_bay)
        out.append({"kind": k, "air_c": d["air_c"], **v, "days_at_largest": len(size.get(v["largest"], [])), "sizes": sizes, "chance": chance,
                    "bay": {"n": jobs, "days": len(with_bay), "within": round(100 - 100 * sum(x["bay_late"] for x in with_bay) / jobs, 1), "max": max(x["bay_came"]["max"] for x in with_bay), "planned": planned} if jobs else None, "levels": d["levels"]})
    surge = []
    if os.path.exists(a.surge):
        got = {}
        for s in map(json.loads, open(a.surge)):
            if isinstance(s.get("rules"), dict):  # the older lines (2026-12-28, other rules, a 5-minute clock) have none
                got[s["db"]] = s                  # every surge goes on from one day, so they share its run
        surge = sorted(({"run": s["run"], "fleet": s["fleet"], "cars": s["surge_cars"], "battery": s["battery_when_called"], "avg": s["called"]["avg"], "p95": s["called"]["p95"], "max": s["called"]["max"],
                         "within": round(100 * s["called"]["within_30"] / max(1, s["called"]["n"]), 1), "others_max": s["others"].get("max"), "clear_min": s["clear_min"]} for s in got.values()),
                       key=lambda x: (x["fleet"], x["cars"]))
    # a day that lost a transformer, beside the same day without it (transformer_out.sql on a copy; score_day.py --out outage.jsonl): both have one run
    outage = []
    if os.path.exists(a.outage):
        got = {}
        for s in map(json.loads, open(a.outage)):
            got[s["db"]] = s
        same = {s["run"]: s for s in got.values() if not s["power_trips"]}
        side = lambda s: {"avg": s["charge_wait"]["mean"], "max": s["charge_wait"]["max"], "within": s["charge_wait"]["within_30_pct"], "over": s["over_30_by_job"]["charge"], "rider_hours_met": s["rider_hours_met_pct"], "at_gate_under_5": s["at_gate_under_5_pct"], "left_short": s["left_short"]}
        outage = [{"run": s["run"], "fleet": s["fleet"], "from": s["power_trips"][0]["tripped"], "to": s["power_trips"][0]["back"], "posts_stopped": s["power_trips"][0]["posts_stopped"], "posts_left": s["power_trips"][0]["posts_left"],
                   "with": side(s), "without": side(same[s["run"]])} for s in got.values() if s["power_trips"] and s["run"] in same]
    once = json.load(open(os.path.join(HERE, "sweeps", "surge.json"))) if os.path.exists(os.path.join(HERE, "sweeps", "surge.json")) else None
    site = {"posts": 30, "wash_bays": 3, "service_bays": 2}
    hold = [b for b in bays if b["late_pct"] <= 100 - PASS]
    fail = next((b for b in bays if b["late_pct"] > 100 - PASS), None)
    two_bays = {"days": 2000, "sizes": bays, "largest": round((hold[-1]["fleet"] + (100 - PASS - hold[-1]["late_pct"]) / (fail["late_pct"] - hold[-1]["late_pct"]) * (fail["fleet"] - hold[-1]["fleet"])) / 10) * 10 if hold and fail else None}
    doc = {"v": 4, "read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "standard_min": 30, "pass_pct": PASS, "site": site, "days": out, "surge": surge, "outage": outage, "bays": two_bays, "assumes": ASSUMES}
    if once:         # by fleet size, the fast model: the most cars that can be called home in one minute with 95 in 100 of them on a charger within 30 minutes
        doc["at_once"] = {"days": once["rows"][0]["days"], "most": [{"fleet": int(n), "cars": c} for n, c in once["most_at_once"].items()],
                          "rows": [{"fleet": x["fleet"], "cars": x["cars"], "battery": x["battery"], "avg": x["wait_mean"], "max": x["wait_max"], "within": x["within_30_pct"]} for x in once["rows"]]}
    if once and once.get("outage"):         # an evening on which something breaks, by fleet size, the fast model: the largest fleet that still meets the standard, and every smaller one too
        doc["when_broken"] = []
        for what in dict.fromkeys(x["what"] for x in once["outage"]):
            rows = sorted((x for x in once["outage"] if x["what"] == what), key=lambda x: x["fleet"])
            ok = [x["days_pass"] >= 0.95 * x["days"] for x in rows]
            doc["when_broken"].append({"what": what, "days": rows[0]["days"], "holds": max((x["fleet"] for i, x in enumerate(rows) if all(ok[:i + 1])), default=0),
                                       "rows": [{"fleet": x["fleet"], "days_pass": x["days_pass"], "within": x["within_30_pct"], "worst_day_within": x["worst_day_within_30_pct"], "avg": x["wait_mean"], "max": x["wait_max"], "over": x["cars_over_30"]} for x in rows]})
    path = os.path.join(HERE, "sweeps", "policy.json")
    if os.path.exists(path):         # what the planner is worth: the same depot, cars and riders, and only the way a car is called home changes
        arms = json.load(open(path))
        doc["planning"] = {"kind": ORDER[0], "steps": []}
        for no, what in CALLS:
            x = next(v for k, v in arms.items() if k.startswith(no + " "))
            rows = sorted(x["rows"], key=lambda r: r["fleet"])
            at, past = next((r for r in rows if r["fleet"] == x["holds"]), None), next((r for r in rows if r["fleet"] > (x["holds"] or 0)), None)
            doc["planning"]["steps"].append({"what": what, "largest": x["holds"], "days": max(r["days"] for r in rows), "days_pass": at and at["days_pass"],
                                             "next": past and {"fleet": past["fleet"], "days": past["days"], "days_pass": past["days_pass"], "within": past["within_30_pct"]}})
    held = {d["kind"]: d["largest"] for d in out}
    if all(held.get(k) for k in WEEK):
        doc["week"] = {"largest": min(held[k] for k in WEEK), "kinds": WEEK}         # one fleet, every day of a mild week
    doc["year"] = {"days": len(year["days"]), "sizes": [{"fleet": int(n), "days_pct": p} for n, p in year["share_of_days_pct"].items()]}
    path = os.path.join(HERE, "sweeps", "year_measured_heat.json")
    if os.path.exists(path):         # cold is what limits a fleet over a year, and the engine's cabin heat is a formula: the same days with the heat measured on two standing cars
        warm = json.load(open(path))["share_of_days_pct"]
        for x in doc["year"]["sizes"]:
            x["days_pct_measured_heat"] = warm[str(x["fleet"])]
    # kinds of day that no full day was played for
    only = {k: by_chance(v["rows"]) for k, v in fast.items() if k not in days}
    doc["fast_model_only"] = [{"kind": k, "largest": max((x["fleet"] for i, x in enumerate(rows) if all(y["pass"] for y in rows[:i + 1])), default=None), "chance": rows} for k, rows in only.items()]
    json.dump(doc, open(os.path.join(a.out_dir, "capacity.json"), "w"), indent=1, allow_nan=False)
    with open(os.path.join(a.out_dir, "capacity.md"), "w") as f:
        f.write("# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays\n\nSimulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.\n"
                "The standard is 30 minutes at most for a charge or a service to start. A size holds when it passes three tests:\n\n"
                "1. The fast model, 48 days with other chances each: at least 95 in 100 of the days pass. A day passes when at least 95% of its charges and of its washes start within\n"
                "   30 minutes, no car is left waiting, and riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM.\n"
                "2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car leaves short or with work open,\n"
                "   none runs flat, and the fleet's battery ends the day at most 2.5 points under where it began (over n days, 2.5 divided by the square root of n).\n"
                "3. The two service bays, by a calculation of 2,000 days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes.\n")
        f.write("\n## The largest fleet, by kind of day\n\n| kind of day | air | largest fleet that holds | days of 48 it passes (fast model) | days in the full twin | charge wait: average / longest of the average day | cars a day over 30 min for a post or a wash | fewer than one car a day over 30 min up to | the next size |\n|---|---|---|---|---|---|---|---|---|\n")
        for d in out:
            q = next((x for x in d["chance"] if x["fleet"] == d["largest"]), None)
            f.write(f"| {d['kind']} | {d['air_c']:g} °C | **{d['largest'] or 'none yet'}** | {str(q['days_pass']) + ' of ' + str(q['days']) if q else '-'} | {d['days_at_largest'] or '-'} | {str(q['avg']) + ' / ' + str(q['max']) + ' min' if q else '-'} | {q['over_a_day'] if q else '-'} | "
                    f"{d['few'] or '-'} | {str(d['first_that_fails']) + ' fails: ' + d['fails_because'] if d['first_that_fails'] else '-'} |\n")
        if "week" in doc:
            f.write(f"\nOne fleet for every day of a mild week: **{doc['week']['largest']}** cars.\n")
        if only:
            f.write("\nIn the fast model only, no day of them played in the full twin: " + ", ".join(f"{d['kind']} {d['largest'] or 'none'}" for d in doc["fast_model_only"]) + ".\n")
        f.write(f"\n## The share of a year's days that a fleet holds\n\n{doc['year']['days']} days of a Nashville year in the fast model: each day's cold, heat and rain, and its riders by day of the week.\n\n| cars | " + " | ".join(str(x["fleet"]) for x in doc["year"]["sizes"]) + " |\n|" + "---|" * (len(doc["year"]["sizes"]) + 1)
                + "\n| days it holds | " + " | ".join(f"{x['days_pct']:.0f}%" for x in doc["year"]["sizes"]) + " |\n"
                + ("| the same, if a cabin takes the heat measured on two standing cars, 0.10 kW a degree and not 0.15 | " + " | ".join(f"{x['days_pct_measured_heat']:.0f}%" for x in doc["year"]["sizes"]) + " |\n" if "days_pct_measured_heat" in doc["year"]["sizes"][0] else ""))
        if "planning" in doc:
            f.write(f"\n## What it is worth to plan each call home\n\nThe same depot, cars and riders on a {doc['planning']['kind']}, and only the way a car is called home changes. Each line keeps the ones above it from the third on.\n"
                    f"The fast model, {max(x['days'] for x in doc['planning']['steps'])} days a size around the limit.\n\n| how a car is called home | largest fleet that holds | the next size |\n|---|---|---|\n"
                    + "".join(f"| {x['what']} | **{x['largest'] or 'none'}** | " + (f"{x['next']['fleet']}: {x['next']['days_pass']} of {x['next']['days']} days, {x['next']['within']:.1f}% within 30 minutes" if x["next"] else "-") + " |\n" for x in doc["planning"]["steps"]))
        f.write("\n## The wait by fleet size, fast model, 48 days a size\n\nAverage / longest wait for a post on the average day, and how many of 48 days pass.\n\n")
        kinds = [d for d in out + doc["fast_model_only"] if d["chance"]]
        f.write("| cars | " + " | ".join(d["kind"] for d in kinds) + " |\n|" + "---|" * (len(kinds) + 1) + "\n")
        for n in sorted({x["fleet"] for d in kinds for x in d["chance"]}):
            row = [next((x for x in d["chance"] if x["fleet"] == n), None) for d in kinds]
            f.write(f"| {n} | " + " | ".join(f"{x['avg']} / {x['max']} min, {x['days_pass']}" if x else "" for x in row) + " |\n")
        f.write(f"\n## The two service bays, by a calculation of 2,000 days\n\nAt most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. The two bays reach that mark at about {two_bays['largest']} cars.\n\n"
                "| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |\n|---|---|---|---|---|---|---|---|\n")
        for b in bays:
            near = [x for x in every_day if abs(x["fleet"] - b["fleet"]) <= NEAR]
            n, late = sum(x["bay_came"]["n"] for x in near if x["bay_came"]), sum(x["bay_late"] for x in near)
            lo, hi = leaves_open(late, n)
            f.write(f"| {b['fleet']} | {b['jobs_a_day'] if b['jobs_a_day'] is not None else '-'} | {str(b['late_pct']) + '%' if b['jobs_a_day'] is not None else 'the bays cannot keep up'} | {str(b['avg']) + ' min' if b['avg'] is not None else '-'} | {b['ahead_a_day'] if b['ahead_a_day'] is not None else '-'} | {b['busy_pct']:g}% | "
                    f"{f'{late} of {n} on {len(near)} day' + 's' * (len(near) > 1) if n else 'none yet'} | {f'{lo} to {hi}%' if n else '-'} |\n")
        for d in out:
            f.write(f"\n## The full twin's days: {d['kind']}, {d['air_c']:g} °C average\n\n"
                    + (f"Service bays, all these days together: {d['bay']['within']}% of the {d['bay']['n']} jobs that came by themselves started within 30 minutes, the longest wait {d['bay']['max']} minutes ({d['bay']['planned']} jobs more were upkeep done ahead). " if d["bay"] else "")
                    + (seen(d) if d["largest"] else "") + "\n\n"
                    "| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n")
            for x in d["levels"]:
                c, w, b, h = x["charge"], x["wash"], x["bay_came"], x["hours"]
                f.write(f"| {x['fleet']} | {x['arm'] or 'base'} | {'yes' if x['pass'] else 'no: ' + ', '.join(x['fails_on'])} | {c['avg']} / {c['p95']} / {c['max']} min | {c['within']}% of {c['n']} | "
                        f"{w['avg']} / {w['max']} min | {b['within'] if b else '-'}% of {b['n'] if b else 0} | {x['over']['charge']}, {x['over']['wash']}, {x['bay_late']} | {x['upkeep']['done']} / {x['upkeep']['needed']:g} | {x['rider_hours_met']}% | {round(h['out'] + h['ready'], 1)}% | {x['posts_charging']} | {x['mwh_a_day']} MWh / {round(x['peak_kw'] / 1000, 1)} MW | {x['miles_a_car']} | "
                        f"{x['battery'][0]} to {x['battery'][1]}% | `{x['run'][:8]}` |\n")
        if once:
            f.write(f"\n## Many cars at once, by fleet size\n\nAt 5 PM on a mild weekday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, {doc['at_once']['days']} days a line.\n"
                    "The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.\n\n")
            many = sorted({x["cars"] for x in doc["at_once"]["rows"]})
            f.write("| cars in the fleet | " + " | ".join(f"{c} at once" for c in many) + " | the most at once with 95 in 100 within 30 minutes |\n|" + "---|" * (len(many) + 2) + "\n")
            for m in doc["at_once"]["most"]:
                f.write(f"| {m['fleet']} | " + " | ".join(next(f"{x['avg']} min, {x['within']:.0f}" for x in doc["at_once"]["rows"] if x["fleet"] == m["fleet"] and x["cars"] == c) for c in many) + f" | **{m['cars'] or 'under ' + str(many[0])}** |\n")
        if doc.get("when_broken"):
            f.write(f"\n## When something breaks, by fleet size\n\nThe same mild weekday with a failure at 5 PM. The fast model, {doc['when_broken'][0]['days']} days a line: how many in 100 of the day's charges start within 30 minutes, the longest wait of the average day, and how many days pass.\n\n"
                    "| cars in the fleet | " + " | ".join(b["what"] for b in doc["when_broken"]) + " |\n|" + "---|" * (len(doc["when_broken"]) + 1) + "\n")
            for i, x in enumerate(doc["when_broken"][0]["rows"]):
                f.write(f"| {x['fleet']} | " + " | ".join(f"{b['rows'][i]['within']:.1f}, {b['rows'][i]['max']:.0f} min, {b['rows'][i]['days_pass']}" for b in doc["when_broken"]) + " |\n")
            f.write("| **the largest fleet that still holds** | " + " | ".join(f"**{b['holds'] or 'under ' + str(b['rows'][0]['fleet'])}**" for b in doc["when_broken"]) + " |\n")
        if surge:
            f.write("\n## Many cars at once, in the full twin\n\nThe same at 5 PM on a normal day of the full twin. This day was played under rules 5, where no car is late on its way home.\n\n"
                    "| fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |\n|---|---|---|---|---|---|---|---|\n")
            for s in surge:
                f.write(f"| {s['fleet']} | {s['cars']} | {s['battery']}% | {s['avg']} / {s['p95']} / {s['max']} min | {s['within']}% | {s['others_max']} min | {s['clear_min']} | `{s['run'][:8]}` |\n")
        if outage:
            hm = lambda t: datetime.fromisoformat(t).astimezone(CT).strftime("%-I:%M %p")
            f.write("\n## A transformer fails\n\nThe same day of the full twin twice, with and without the failure. Played under rules 5, where no car is late on its way home.\n\n"
                    "| fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |\n|---|---|---|---|---|---|---|---|\n")
            for o in outage:
                for name, x in (("with it", o["with"]), ("without it", o["without"])):
                    f.write(f"| {o['fleet']} | {o['posts_stopped']} chargers stop from {hm(o['from'])} to {hm(o['to'])}; {o['posts_left']} of 30 work | {name} | {x['avg']} / {x['max']} min | {x['within']}% | {x['over']} | {x['rider_hours_met']}% | `{o['run'][:8]}` |\n")
        f.write("\n## What these days stand on\n\n" + "".join(f"- {x}\n" for x in ASSUMES))
    for d in out:
        print(d["kind"], "largest", d["largest"], "fewer than one car a day over 30", d["few"], "first fail", d["first_that_fails"], [(x["fleet"], x["arm"], x["pass"]) for x in d["levels"]])


if __name__ == "__main__":
    main()

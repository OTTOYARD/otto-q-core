#!/usr/bin/env python3
"""The capacity table: every finished lab day that counts, by kind of day and fleet size, and the largest fleet that met the
standard on each kind of day.

A day counts when it was run from the committed files at one minute a tick (run_p4.sh --step 1), under the newest rules of those
files (their number is RULES in run_p4.sh, and each run keeps the one it had). Its rows are score_day.py's (scores.jsonl; the newest
row of a run wins), so every figure here has the run it came from. Nothing is worked out twice: this file picks, sorts and names, and
leaves out what a row does not have.

  arm      the rules of the day: when a car is called home (look ahead, daily check, battery only), the charge target, and any lab
           dial that is not at its own default. The base arm is the one the headline uses: look ahead, 100%, no other change.
  passes   a size is judged on all its days together: of all its charges, of all its washes, and of all its jobs, at least 95 in 100
           started within 30 minutes. The battery stock too is judged over the days together, because a settled fleet moves by 1 to 2 points a
           day by chance. Everything else a day must do (nobody left at the gate, nobody short or with work open, riders served) it must
           do on every one of them.
  bays     the two service bays are judged by the long calculation, 2,000 days of the two bays alone (sweeps/bays_alone.txt, the block
           "The rules here"): of the jobs that come by themselves (repairs, tires, upkeep that had fallen due) at most 5 in 100 may wait over
           30 minutes. Only about 15 such jobs come in a day, so an engine day cannot tell 5 in 100 from 15: a depot with 20 in 100 late
           would pass such a day two times in five. The engine days are the check on the calculation: all days of within 50 cars of a
           size together, how many of their jobs were late, the range that count leaves open (95 in 100, Wilson), and whether the calculated
           share lies inside it. A size also fails when the days themselves show it: even the low end of that range is over 5 in 100.
  largest  of the base arm's days of one kind: the largest fleet that passed with no smaller fleet of that kind failing under it.
           It is the largest size TESTED that passed. The true limit lies between it and the next size, which is given beside it.
  few      the largest of those at which fewer than one car a day waited over 30 minutes for anything: the posts and the washes on the
           average of its days, the service bays from the long calculation.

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
ORDER = ["mild weekday", "July weekday", "January weekday", "mild Friday", "mild Saturday", "January Saturday"]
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
}
# What every day here stands on, for the reader of the table (the cockpit draws these as they are: short, plain sentences). Where each comes from:
# README.md, "What the number stands on".
ASSUMES = [
    "Each car drives about 143 miles on a weekday.",
    "Riders ask for at most 90% of the fleet at one time. The hours follow a month of real trips in Chicago.",
    "The fleet has the live twin's mix of cars. No operator has this exact mix.",
    "A car comes home near 10% battery.",
    "After 24 hours out, OTTO-Q calls a car for a check. It does this only when a charger is free and no emptier car needs it. After 48 hours it calls the car in any case.",
    "OTTO-Q can call a car early, at 35% battery or less, before a busy hour. The live depot does not do this yet.",
    "Each car charges to 100%.",
    "Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.",
    "The computer and the sensors of a car use 1 kW. A parked car uses 0.5 kW.",
    "A robot connects the charger and cleans the cabin at the charger. A wash takes 6.5 minutes.",
    "The site has power for every charger at full speed.",
    "When riders ask for fewer cars, some cars park away from the depot.",
    "January and July are average days. A colder or a hotter day holds fewer cars.",
    "Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. The live depot does not do this yet.",
    "About 1 car in 100 breaks down each day. This is an assumption, not a measurement.",
    "A third small trouble code sends a car to a service bay. This makes more than a third of the bay jobs that come by themselves.",
    "A repair takes 76 minutes, a calibration 60 and a maintenance job 40. Technicians and parts are there day and night.",
    "A day starts with no broken car in line. Days with the same seed share the same random events.",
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


def bay_share(bays: list[dict], fleet: float, k: str = "late_pct") -> float:
    """The calculated value at any size, on a straight line between the two sizes beside it."""
    lo = max((b for b in bays if b["fleet"] <= fleet), key=lambda b: b["fleet"], default=bays[0])
    hi = min((b for b in bays if b["fleet"] >= fleet), key=lambda b: b["fleet"], default=bays[-1])
    a, b = lo[k] if lo[k] is not None else math.inf, hi[k] if hi[k] is not None else math.inf
    return a if lo is hi or a == b else a + (b - a) * (fleet - lo["fleet"]) / (hi["fleet"] - lo["fleet"])


def leaves_open(late: int, n: int) -> tuple[float, float]:
    """The range of true shares that `late` of `n` leaves open, 95 in 100 (Wilson)."""
    if not n:
        return 0.0, 100.0
    z, p = 1.96, late / n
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
        if k in OF_THE_DAY or k in BASE or (strict and k == "night_calls"):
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
    """One fleet size of one kind of day, judged on all its days. near: the days of any kind and arm within NEAR cars of it, for the bays."""
    def share(k: str) -> float:
        n = sum(x[k]["n"] for x in days if x[k])
        return round(100 - 100 * sum(x["over"][OVER[k]] for x in days) / n, 2) if n else 100.0
    jobs = sum(x[k]["n"] for x in days for k in OVER if x[k])
    every = round(100 - 100 * sum(sum(x["over"].values()) for x in days) / max(1, jobs), 2)
    other = sorted({f for x in days for f in x["fails_on"] if f not in ("charge", "wash", "every job", "battery stock")})
    low = [name for name, s in (("charge", share("charge")), ("wash", share("wash")), ("every job", every)) if s < PASS]
    n, late = sum(x["bay_came"]["n"] for x in near if x["bay_came"]), sum(x["bay_late"] for x in near)      # planned upkeep goes to an empty bay
    calc, (lo, hi) = bay_share(bays, fleet), leaves_open(late, n)
    if calc > 100 - PASS or lo > 100 - PASS:
        low.append("service bay")
    if sum(x["battery"][0] - x["battery"][1] for x in days) / len(days) > STOCK / math.sqrt(len(days)):
        low.append("battery stock")
    return {"fleet": fleet, "days": len(days), "pass": not other and not low, "fails_on": low + other, "charge_within": share("charge"), "wash_within": share("wash"), "every_job_within": every,
            "bay": {"late_pct": round(calc, 1), "avg": round(bay_share(bays, fleet, "avg"), 1), "seen_n": n, "seen_late": late, "seen_days": len(near), "seen_low_pct": lo, "seen_high_pct": hi, "fits": lo <= calc <= hi},
            "over_a_day": round(sum(x["over"]["charge"] + x["over"]["wash"] for x in days) / len(days) + bay_share(bays, fleet, "late_a_day"), 2), "avg": round(sum(x["charge"]["avg"] * x["charge"]["n"] for x in days) / max(1, sum(x["charge"]["n"] for x in days)), 1),
            "max": max(x["charge"]["max"] for x in days)}


def seen(d: dict) -> str:
    """How often the depot sees a car, at the largest size: a car whose battery lasts longer than a day can be out longer than a day."""
    x = [v for v in d["levels"] if not v["arm"] and v["fleet"] == d["largest"]]
    return (f"The largest size was tested on {len(x)} day{'s' if len(x) > 1 else ''}. Of its {d['largest']} cars {round(sum(v['out_over_25h'] for v in x) / len(x))} were out for more than 25 hours at one time, "
            f"the longest {max(v['longest_out_h'] for v in x)} hours, and {round(sum(v['not_seen'] for v in x) / len(x))} did not come to the depot in the 24 hours.")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--scores", default=os.path.join(HERE, "scores.jsonl"))
    ap.add_argument("--surge", default=os.path.join(HERE, "surge.jsonl"))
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
    # a lab dial's usual value: what most of the days ran with
    usual = {}
    for k in {k for s in counts for k in s["rules"]}:
        vs = [s["rules"].get(k) for s in counts if s["rules"].get(k) is not None]
        usual[k] = max(set(vs), key=vs.count)
    days = {}
    for s in counts:
        days.setdefault(kind(s), {"air_c": s["rules"].get("air_mean_c"), "levels": []})["levels"].append(level(s, usual))
    out, every_day = [], [x for d in days.values() for x in d["levels"]]
    for k in sorted(days, key=lambda k: (ORDER.index(k) if k in ORDER else 99, k)):
        d = days[k]
        d["levels"].sort(key=lambda x: (x["arm"] != "", x["arm"], x["fleet"], x["seed"]))
        size, sizes = {}, []
        for x in d["levels"]:
            if not x["arm"]:
                size.setdefault(x["fleet"], []).append(x)
        for f in sorted(size):
            sizes.append(together(f, size[f], [x for x in every_day if abs(x["fleet"] - f) <= NEAR], bays))
        best = first_fail = few = None
        for z in sizes:
            if not z["pass"]:
                first_fail = z["fleet"]
                break
            best = z["fleet"]
        for z in sizes:
            if not z["pass"] or z["over_a_day"] >= 1:
                break
            few = z["fleet"]
        with_bay = [x for x in d["levels"] if x["bay_came"]]
        jobs, planned = sum(x["bay_came"]["n"] for x in with_bay), sum(x["bay"]["n"] - x["bay_came"]["n"] for x in with_bay)
        out.append({"kind": k, "air_c": d["air_c"], "largest": best, "few": few, "first_that_fails": first_fail, "days_at_largest": len(size.get(best, [])), "sizes": sizes,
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
    site = {"posts": 30, "wash_bays": 3, "service_bays": 2}
    hold = [b for b in bays if b["late_pct"] <= 100 - PASS]
    fail = next((b for b in bays if b["late_pct"] > 100 - PASS), None)
    two_bays = {"days": 2000, "sizes": bays, "largest": round((hold[-1]["fleet"] + (100 - PASS - hold[-1]["late_pct"]) / (fail["late_pct"] - hold[-1]["late_pct"]) * (fail["fleet"] - hold[-1]["fleet"])) / 10) * 10 if hold and fail else None}
    doc = {"v": 4, "read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "standard_min": 30, "pass_pct": PASS, "site": site, "days": out, "surge": surge, "bays": two_bays, "assumes": ASSUMES}
    json.dump(doc, open(os.path.join(a.out_dir, "capacity.json"), "w"), indent=1)
    with open(os.path.join(a.out_dir, "capacity.md"), "w") as f:
        f.write("# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays\n\nSimulated lab days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py; every row has its run.\n"
                "A fleet size passes when at least 95% of its charges, of its washes and of all its jobs start within 30 minutes, over all its days together, and on every one of\n"
                "them no car is left at the gate, none leaves short or with work open, none runs flat, riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM,\n"
                "and the fleet's battery ends the day at most 2.5 points under where it began (a settled fleet moves by 1 to 2 points a day by chance; over n days the\n"
                "limit is 2.5 divided by the square root of n). The two service bays are judged by a calculation of 2,000 days, because an engine day has only about 15\n"
                "jobs that come to them by themselves (repairs, tires, upkeep that had fallen due). The engine days are the check on it: see the first table.\n")
        f.write(f"\n## The two service bays, by a calculation of 2,000 days\n\nAt most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. The two bays reach that mark at about {two_bays['largest']} cars.\n\n"
                "| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the engine days within 50 cars: late of all | the true share those leave open |\n|---|---|---|---|---|---|---|---|\n")
        for b in bays:
            near = [x for x in every_day if abs(x["fleet"] - b["fleet"]) <= NEAR]
            n, late = sum(x["bay_came"]["n"] for x in near if x["bay_came"]), sum(x["bay_late"] for x in near)
            lo, hi = leaves_open(late, n)
            f.write(f"| {b['fleet']} | {b['jobs_a_day'] if b['jobs_a_day'] is not None else '-'} | {str(b['late_pct']) + '%' if b['jobs_a_day'] is not None else 'the bays cannot keep up'} | {str(b['avg']) + ' min' if b['avg'] is not None else '-'} | {b['ahead_a_day'] if b['ahead_a_day'] is not None else '-'} | {b['busy_pct']:g}% | "
                    f"{f'{late} of {n} on {len(near)} day' + 's' * (len(near) > 1) if n else 'none yet'} | {f'{lo} to {hi}%' if n else '-'} |\n")
        for d in out:
            f.write(f"\n## {d['kind']}, {d['air_c']:g} C average: largest fleet tested that passes: {d['largest'] or 'none'}" + (f" (the next size, {d['first_that_fails']}, fails)" if d["first_that_fails"] else "") + "\n\n"
                    f"Fewer than one car a day waited over 30 minutes for anything up to {d['few'] or 'no size tested'}{' cars' if d['few'] else ''}. "
                    + (f"Service bays, all days together: {d['bay']['within']}% of the {d['bay']['n']} jobs that came by themselves started within 30 minutes, the longest wait {d['bay']['max']} minutes ({d['bay']['planned']} jobs more were upkeep done ahead). " if d["bay"] else "")
                    + (seen(d) if d["largest"] else "") + "\n\n"
                    "| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n")
            for x in d["levels"]:
                c, w, b, h = x["charge"], x["wash"], x["bay_came"], x["hours"]
                f.write(f"| {x['fleet']} | {x['arm'] or 'base'} | {'yes' if x['pass'] else 'no: ' + ', '.join(x['fails_on'])} | {c['avg']} / {c['p95']} / {c['max']} min | {c['within']}% of {c['n']} | "
                        f"{w['avg']} / {w['max']} min | {b['within'] if b else '-'}% of {b['n'] if b else 0} | {x['over']['charge']}, {x['over']['wash']}, {x['bay_late']} | {x['upkeep']['done']} / {x['upkeep']['needed']:g} | {x['rider_hours_met']}% | {round(h['out'] + h['ready'], 1)}% | {x['posts_charging']} | {x['mwh_a_day']} MWh / {round(x['peak_kw'] / 1000, 1)} MW | {x['miles_a_car']} | "
                        f"{x['battery'][0]} to {x['battery'][1]}% | `{x['run'][:8]}` |\n")
        if surge:
            f.write("\n## Many cars at once\n\nThe emptiest cars on the road are called home in one minute, at 5 PM on a normal day.\n\n"
                    "| fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |\n|---|---|---|---|---|---|---|---|\n")
            for s in surge:
                f.write(f"| {s['fleet']} | {s['cars']} | {s['battery']}% | {s['avg']} / {s['p95']} / {s['max']} min | {s['within']}% | {s['others_max']} min | {s['clear_min']} | `{s['run'][:8]}` |\n")
        f.write("\n## What these days stand on\n\n" + "".join(f"- {x}\n" for x in ASSUMES))
    for d in out:
        print(d["kind"], "largest", d["largest"], "fewer than one car a day over 30", d["few"], "first fail", d["first_that_fails"], [(x["fleet"], x["arm"], x["pass"]) for x in d["levels"]])


if __name__ == "__main__":
    main()

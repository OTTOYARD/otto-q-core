#!/usr/bin/env python3
"""The capacity table: every finished lab day that counts, by kind of day and fleet size, and the largest fleet that met the
standard on each kind of day.

A day counts when it was run from the committed files at one minute a tick, with the battery cooled while it charges
(run_p4.sh --step 1). Its rows are score_day.py's (scores.jsonl; the newest row of a run wins), so every figure here has the run it
came from. Nothing is worked out twice: this file picks, sorts and names, and leaves out what a row does not have.

  arm      the rules of the day: when a car is called home (look ahead, daily check, battery only), the charge target, and any lab
           dial that is not at its own default. The base arm is the one the headline uses: look ahead, 100%, no other change.
  largest  of the base arm's days of one kind: the largest fleet that passed with no smaller fleet of that kind failing under it.
           It is the largest size TESTED that passed. The true limit lies between it and the next size, which is given beside it.

Writes capacity.json (what the cockpit's Capacity tab and findings/P4.sql carry) and capacity.md.
Usage: python3 -I capacity_table.py [--scores scores.jsonl] [--surge surge.jsonl] [--out-dir .] [--any]     (--any: also 5-minute days)
"""
from __future__ import annotations

import argparse
import json
import os
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
CT = ZoneInfo("America/Chicago")
MONTH = {1: "January", 7: "July", 9: "mild"}
ORDER = ["mild weekday", "July weekday", "January weekday", "mild Friday", "mild Saturday", "January Saturday"]
USUAL_AIR = {1: 4.2, 7: 27.1, 9: 19.8}             # the month's average day (run_p4.sh)
# dials that say what KIND of day it is or follow from it, so they name no arm
OF_THE_DAY = {"air_mean_c", "plan_burn_kw"}
BASE = {"look_ahead_h": 24, "ahead_max_pct": 35, "checkin_h": 24, "charge_target_pct": 100}
WORDS = {                                            # what a dial of the lab files means, when a day changes it
    "whatif_all_waymo": lambda v: "one operator's two car models, half each", "whatif_ipace_slow": lambda v: "one car model takes 2 hours for its last 20%",
    "whatif_computer_15": lambda v: "each car's computer uses 1.5 kW, not 1", "standby_kw": lambda v: f"a parked car uses {v:g} kW, not 0.5",
    "work_kmh": lambda v: f"{round(143 * v / 16.8):g} miles a car a day, not 143", "night_calls": lambda v: "no calls at night for cars that riders do not need",
}
# What every day here stands on, for the reader of the table (the cockpit draws these as they are: short, plain sentences). Where each comes from:
# README.md, "What the number stands on".
ASSUMES = [
    "Each car drives about 143 miles on a weekday.",
    "Riders ask for at most 90% of the fleet at one time. The hours follow a month of real trips in Chicago.",
    "The fleet has the live twin's mix of cars. No operator has this exact mix.",
    "A car comes home near 10% battery. It also comes home one time in 24 hours for a check.",
    "OTTO-Q can call a car early, at 35% battery or less, before a busy hour. The live depot does not do this yet.",
    "Each car charges to 100%.",
    "Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.",
    "The computer and the sensors of a car use 1 kW. A parked car uses 0.5 kW.",
    "A robot connects the charger and cleans the cabin at the charger. A wash takes 6.5 minutes.",
    "The site has power for every charger at full speed.",
    "When riders ask for fewer cars, some cars park away from the depot.",
    "January and July are average days. A colder or a hotter day holds fewer cars.",
]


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
        "charge": wait(s["charge_wait"]), "wash": wait(s["wash_wait"]), "bay": wait(s["bay_wait"]), "every_job_within": s["any_wait_within_30_pct"], "over": s["over_30"],
        "gate_to_ready": s["gate_to_ready"]["mean"], "visits": s["visits"], "visits_a_car": s["visits_per_car"], "washes": s["washes"], "charges": s["charges"],
        "hours": {"out": h.get("out", 0), "ready": h.get("ready, not needed yet", 0), "charging": h.get("charging", 0), "home": h.get("driving home", 0),
                  "work": h.get("being cleaned, checked or repaired", 0), "waiting": h.get("waiting", 0), "towed": h.get("being towed", 0)},
        "rider_hours_met": s["rider_hours_met_pct"], "posts_charging": s["posts_charging"], "miles_a_car": s["miles_per_car"], "kwh_a_car": s["kwh_per_car"],
        "battery": s["battery_stock_pct"], "rest_day": s["most_resting_elsewhere_day"], "rest_night": s["most_resting_elsewhere_night"],
        "gate_hour": s["gate_busiest_hour"], "longest_out_h": s["longest_out_h"], "not_seen": s["cars_not_seen"], "at_gate_under_5": s["at_gate_under_5_pct"], "why": s["why"],
    }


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
    counts = [s for s in newest.values() if "rules" in s and (a.any or (s["rules"]["minutes_a_tick"] == 1 and s["hours"] >= 23.9))]
    if not counts:
        raise SystemExit("no day that counts in " + a.scores)
    # a lab dial's usual value: what most of the days ran with
    usual = {}
    for k in {k for s in counts for k in s["rules"]}:
        vs = [s["rules"].get(k) for s in counts if s["rules"].get(k) is not None]
        usual[k] = max(set(vs), key=vs.count)
    days = {}
    for s in counts:
        days.setdefault(kind(s), {"air_c": s["rules"].get("air_mean_c"), "levels": []})["levels"].append(level(s, usual))
    out = []
    for k in sorted(days, key=lambda k: (ORDER.index(k) if k in ORDER else 99, k)):
        d = days[k]
        d["levels"].sort(key=lambda x: (x["arm"] != "", x["arm"], x["fleet"], x["seed"]))
        size = {}
        for x in d["levels"]:
            if not x["arm"]:
                size.setdefault(x["fleet"], []).append(x["pass"])
        best, first_fail = None, None
        for f in sorted(size):
            if not all(size[f]):
                first_fail = f
                break
            best = f
        out.append({"kind": k, "air_c": d["air_c"], "largest": best, "first_that_fails": first_fail, "levels": d["levels"]})
    surge = []
    if os.path.exists(a.surge):
        got = {}
        for s in map(json.loads, open(a.surge)):
            if isinstance(s.get("rules"), dict):  # the older lines (2026-12-28, other rules, a 5-minute clock) have none
                got[s["run"]] = s
        surge = sorted(({"run": s["run"], "fleet": s["fleet"], "cars": s["surge_cars"], "battery": s["battery_when_called"], "avg": s["called"]["avg"], "p95": s["called"]["p95"], "max": s["called"]["max"],
                         "within": round(100 * s["called"]["within_30"] / max(1, s["called"]["n"]), 1), "others_max": s["others"].get("max"), "clear_min": s["clear_min"]} for s in got.values()),
                       key=lambda x: (x["fleet"], x["cars"]))
    site = {"posts": 30, "wash_bays": 3, "service_bays": 2}
    doc = {"v": 2, "read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "standard_min": 30, "pass_pct": 95, "site": site, "days": out, "surge": surge, "assumes": ASSUMES}
    json.dump(doc, open(os.path.join(a.out_dir, "capacity.json"), "w"), indent=1)
    with open(os.path.join(a.out_dir, "capacity.md"), "w") as f:
        f.write("# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays\n\nSimulated lab days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py; every row has its run.\n"
                "A day passes when at least 95% of charges, of washes and of all jobs start within 30 minutes, no car is left at the gate, riders have at\nleast 97% of the car-hours they ask for from 8 AM to 10 PM, no car leaves short or with work open, and the fleet's battery does not end\n"
                "more than 1 point under where it began.\n")
        for d in out:
            f.write(f"\n## {d['kind']}, {d['air_c']:g} C average: largest fleet tested that passes: {d['largest'] or 'none'}" + (f" (the next size, {d['first_that_fails']}, fails)" if d["first_that_fails"] else "") + "\n\n"
                    "| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | riders' hours met | out + ready | posts charging | miles a car | battery | run |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|\n")
            for x in d["levels"]:
                c, w, b, h = x["charge"], x["wash"], x["bay"], x["hours"]
                f.write(f"| {x['fleet']} | {x['arm'] or 'base'} | {'yes' if x['pass'] else 'no: ' + ', '.join(x['fails_on'])} | {c['avg']} / {c['p95']} / {c['max']} min | {c['within']}% of {c['n']} | "
                        f"{w['avg']} / {w['max']} min | {b['within'] if b else '-'}% of {b['n'] if b else 0} | {x['rider_hours_met']}% | {round(h['out'] + h['ready'], 1)}% | {x['posts_charging']} | {x['miles_a_car']} | "
                        f"{x['battery'][0]} to {x['battery'][1]}% | `{x['run'][:8]}` |\n")
        if surge:
            f.write("\n## Many cars at once\n\nThe emptiest cars on the road are called home in one minute, at 5 PM on a normal day.\n\n"
                    "| fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |\n|---|---|---|---|---|---|---|---|\n")
            for s in surge:
                f.write(f"| {s['fleet']} | {s['cars']} | {s['battery']}% | {s['avg']} / {s['p95']} / {s['max']} min | {s['within']}% | {s['others_max']} min | {s['clear_min']} | `{s['run'][:8]}` |\n")
        f.write("\n## What these days stand on\n\n" + "".join(f"- {x}\n" for x in ASSUMES))
    for d in out:
        print(d["kind"], "largest", d["largest"], "first fail", d["first_that_fails"], [(x["fleet"], x["arm"], x["pass"]) for x in d["levels"]])


if __name__ == "__main__":
    main()

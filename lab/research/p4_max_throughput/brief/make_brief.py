#!/usr/bin/env python3
"""The data files of the one-page capacity brief (index.html beside this file), from capacity.json and the fast model's sweeps. No figure is typed.

Usage: python3 -I make_brief.py [--capacity ../capacity.json] [--out-dir data]
Writes one file a dataset, {"rows": [...], "meta": [...]}: headline, waits, kinds, year, hours, calls, planner, surge, outage, broken, range, needs, bays, assumptions, outside. The page is an artifact of the "Data"
type on claude.ai: each file goes up as an attached file of the dataset with its name, and index.html as the page.
A row that the table does not have is left out, never filled in. The rows of `outside` are other people's published figures: each has its address and the
day it was read.

The headline is the fleet that meets the standard on every day of a mild week, with the figures of its hardest day played in the full twin: a depot has one fleet all
week. The weekday's larger size stands beside it.
"""
from __future__ import annotations

import argparse
import json
import os
import re
from datetime import datetime
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
P4 = os.path.dirname(HERE)
MILD = "mild weekday"
KIND = {MILD: "Mild weekday, 68 °F", "July weekday": "July weekday, 81 °F", "January weekday": "January weekday, 40 °F", "mild Friday": "Mild Friday",
        "mild Saturday": "Mild Saturday", "mild Sunday": "Mild Sunday", "January Saturday": "January Saturday, 40 °F", "heat wave, 32 C": "Heat wave, 90 °F", "cold snap, -5 C": "Cold snap, 23 °F"}
FAHRENHEIT = lambda s: re.sub(r"(-?\d+) °C", lambda m: f"{round(int(m[1]) * 9 / 5 + 32)} °F ({m[1]} °C)", s)          # the readers of this page are in the United States
PART = [("out", "Out on the road, for riders"), ("ready", "Charged and ready for the next rider"), ("charging", "At a charger"), ("home", "On its way to the depot"),
        ("work", "In a wash, a check or a repair"), ("waiting", "In line for a charger or a service")]
RULE = {"": "The planner: each call home is an appointment with a free charger", "a car comes home for its battery only": "Appointments, but only for a low battery",
        "a car comes home for its battery only, no look at the chargers before it comes": "Each car comes home when its battery is low, and nobody looks at the chargers",
        "no early calls before a busy hour, OTTO-Q calls cars as it does today, at a 10% line": "The rules in the software today: a low battery, a night wave, wash nights"}
PEOPLE = 15            # on duty at every minute in the twin: 10 general technicians, 3 service technicians, 2 at the wash
RANGE = [               # what is changed, its value in these days, the other value, the sweep's group and arm
    ("Miles a car drives in a day", "143", "100", "miles", "100 miles a day"), ("Miles a car drives in a day", "143", "208", "miles", "208 miles a day"),
    ("How full each car is charged", "100%", "80%", "days_80", MILD), ("How full each car is charged", "100%", "90%", "days_90", MILD),
    ("Computer and sensors of a car", "1 kW", "2 kW", "inputs", "computer 2 kW"), ("Computer and sensors of a car", "1 kW", "0.7 kW", "inputs", "computer 0.7 kW, not 1.0"),
    ("The cars", "a mix of 8 models", "all Jaguar I-PACE", "mix", "all I-PACE"), ("The cars", "a mix of 8 models", "half Ojai, half I-PACE", "mix", "half Ojai, half I-PACE (Waymo)"),
    ("Minutes to change cars at a charger", "5.7", "10", "inputs", "10 min of post change-over, not 5.7"), ("Broken chargers at a time", "1.4", "3", "inputs", "3 posts down, not 1.4"),
    ("The most cars riders want at once", "90%", "100%", "inputs", "100% at the peak"),
]
OUTSIDE = [
    {"what": "cars_per_charger_industry", "value": 6, "words": "About 1 charging bay for each 6 robotaxis", "who": "the chief executive of Rocsys, a maker of charging robots",
     "url": "https://safety21.cmu.edu/2026/01/06/who-will-recharge-all-those-robotaxis-more-robots-one-ceo-says/", "read": "2026-12-29"},
    {"what": "cars_per_charger_paper", "value": 7, "words": "Chargers for about 14.3% of the fleet, so 1 for each 7 cars", "who": "a 2026 research paper on robotaxi charging", "url": "https://arxiv.org/abs/2611.07699", "read": "2026-12-29"},
    {"what": "rides_a_car_a_day", "value": 18.9, "words": "More than 925,000 paid rides a week on more than 7,000 cars", "who": "press reports on Waymo, December 2026",
     "url": "https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/", "read": "2026-12-29"},
]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--capacity", default=os.path.join(P4, "capacity.json"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "data"))
    a = ap.parse_args()
    c = json.load(open(a.capacity))
    os.makedirs(a.out_dir, exist_ok=True)
    code = open(os.path.abspath(__file__)).read()

    def write(name: str, rows: list[dict], says: str) -> None:
        if not rows:
            print(f"{name}: no rows, left out")
            return
        meta = [{"label": "What it is", "value": says}, {"label": "Lab table read at", "value": c["read_at"]}, {"label": "make_brief.py", "value": code, "type": "code", "lang": "python"}]
        json.dump({"rows": rows, "meta": meta}, open(os.path.join(a.out_dir, name + ".json"), "w"), indent=1, ensure_ascii=False)
        print(f"{name}: {len(rows)} rows")

    days = {d["kind"]: d for d in c["days"]}
    mild = days[MILD]
    fails = mild["first_that_fails"]
    write("waits", [{"cars": x["fleet"], "days": x["days"], "days that met the standard": x["days_pass"], "average": x["avg"], "95 of 100": x["p95"], "longest": x["max"], "within 30 minutes": x["within"], "over 30 minutes a day": x["over_a_day"],
                     "meets the standard": "yes" if x["pass"] else "no"} for x in mild["chance"] if fails is None or x["fleet"] <= fails + 50],
          "The wait for a charger on a simulated mild weekday, by fleet size: the average day of the days played for each size in the fast model. Up to 50 cars past the size that no longer meets the standard.")

    def met(d: dict, fleet: int | None) -> dict:
        return next((x for x in d["chance"] if x["fleet"] == fleet), {})
    kinds = [{"kind": k, "day": KIND.get(k, k), "air": d["air_c"], "largest": d["largest"], "days that met the standard": met(d, d["largest"]).get("days_pass"), "of days": met(d, d["largest"]).get("days"), "days in the full twin": d["days_at_largest"],
              "under one a day": d["few"], "next size, fails": d["first_that_fails"], "played in": "the full twin and the fast model"} for k, d in days.items() if d["largest"]]
    kinds += [{"kind": d["kind"], "day": KIND.get(d["kind"], d["kind"]), "air": None, "largest": d["largest"], "days that met the standard": met(d, d["largest"]).get("days_pass"), "of days": met(d, d["largest"]).get("days"), "days in the full twin": 0,
               "under one a day": None, "next size, fails": next((x["fleet"] for x in d["chance"] if x["fleet"] > d["largest"]), None), "played in": "the fast model only"} for d in c["fast_model_only"] if d["largest"]]
    write("kinds", kinds, "The largest fleet that met the standard, by kind of day, on how many of the fast model's days it did, and the next size, which did not.")
    write("year", [{"cars": x["fleet"], "days of 100": x["days_pct"]} for x in c["year"]["sizes"] if x["fleet"] % 50 == 0],
          f"The {c['year']['days']} days of one Nashville year in the fast model, each with its own heat, cold and rain and the riders of its day of the week: the percent of them on which a fleet of this size met the standard.")

    # the hardest day of the week that was played at the size of the week, else the weekday at its own size
    week = c.get("week", {}).get("largest")
    at = lambda k, n: [x for x in days[k]["levels"] if not x["arm"] and x["fleet"] == n]
    hard = [(min(x["every_job_within"] for x in at(k, week)), k) for k in c["week"]["kinds"] if at(k, week)] if week else []
    size, kind = (week, min(hard)[1]) if hard else (mild["largest"], MILD)
    top = at(kind, size) if size else []
    if top:
        n = len(top)
        mean = lambda f: sum(f(x) for x in top) / n
        runs = ", ".join(x["run"][:8] for x in top)
        said = kind
        write("hours", [{"part": w, "share of the day": round(mean(lambda x: x["hours"][k]), 1), "minutes a day": round(mean(lambda x: x["hours"][k]) * 14.4)} for k, w in PART],
              f"Where the 24 hours of an average car go, at {size} cars on a {said}. Mean of {n} simulated day(s) in the full twin: {runs}.")
        jobs = sum(x["charge"]["n"] for x in top)
        write("headline", [{"cars": size, "day": said, "on a weekday": mild["largest"], "chargers": c["site"]["posts"], "cars a charger": round(size / c["site"]["posts"], 1), "average wait": round(sum(x["charge"]["avg"] * x["charge"]["n"] for x in top) / jobs, 1),
                            "longest wait": max(x["charge"]["max"] for x in top), "within 30 minutes": round(sum(x["charge"]["within"] * x["charge"]["n"] for x in top) / jobs, 1), "charges a day": round(mean(lambda x: x["charges"])),
                            "washes a day": round(mean(lambda x: x["washes"])), "visits a day": round(mean(lambda x: x["visits"])), "available": round(mean(lambda x: x["hours"]["out"] + x["hours"]["ready"]), 1),
                            "chargers in use": round(mean(lambda x: x["posts_charging"]), 1), "energy a day": round(mean(lambda x: x["mwh_a_day"]), 1), "highest power": round(mean(lambda x: x["peak_kw"]) / 1000, 1),
                            "rider hours met": round(mean(lambda x: x["rider_hours_met"]), 1), "most inside in an hour": round(mean(lambda x: x["gate_hour"]["both"])), "runs": runs}],
              f"The fleet that met the standard on every day of a mild week, and what the depot did on a {said} with it, in the full twin (runs {runs}).")
        write("needs", [
            {"what": "Places to park away from the depot, at night", "value": round(max(x["rest_night"] for x in top)), "unit": "cars", "note": "The depot has places for 131 cars. At 3 AM riders need few cars, so the rest park elsewhere."},
            {"what": "Places to park away from the depot, by day", "value": round(max(x["rest_day"] for x in top)), "unit": "cars", "note": "The most at one time between the busy hours."},
            {"what": "People on duty, day and night", "value": PEOPLE, "unit": "people", "note": "An assumption of the twin: 10 general technicians, 3 service technicians and 2 at the wash. No measurement stands behind it."},
            {"what": "Power for the chargers in the highest quarter hour", "value": round(max(x["peak_kw"] for x in top) / 1000, 1), "unit": "MW", "note": "The chargers alone. A depot of this size needs a utility service for it."},
            {"what": "Cars through the gate, in or out, in the busiest hour", "value": round(max(x["gate_hour"]["both"] for x in top)), "unit": "cars", "note": "The twin has no line at the gate itself."}],
              f"What a depot needs around it for {size} cars, from the full twin's days with them ({runs}). The people are an assumption.")
    once = c.get("at_once") or {"rows": [], "most": [], "days": 0}
    write("surge", [{"cars": m["fleet"], **{f"{x['cars']} at once": x["within"] for x in once["rows"] if x["fleet"] == m["fleet"]}, "most at once": m["cars"], "days": once["days"]} for m in once["most"]],
          f"Many cars at once: at 5 PM on a mild weekday the emptiest cars on the road are all called home in one minute. Of 100 such cars, how many had a charger within 30 minutes, by the size of the fleet, and the most at once with at least 95 of 100. The fast model, {once['days']} days for each number.")
    clock = lambda t: datetime.fromisoformat(t).astimezone(ZoneInfo("America/Chicago")).strftime("%-I:%M %p")
    write("outage", [{"cars": o["fleet"], "chargers stopped": o["posts_stopped"], "from": clock(o["from"]), "to": clock(o["to"]), "within 30 minutes": o["with"]["within"], "within 30 minutes without it": o["without"]["within"], "longest": o["with"]["max"], "longest without it": o["without"]["max"],
                      "rider hours met": o["with"]["rider_hours_met"], "run": o["run"][:8]} for o in c.get("outage", [])],
          "One simulated day in the full twin with a transformer that failed, and the same day without the failure. In this pair no car is late on its way home.")
    write("broken", [{"failure": b["what"], "cars": x["fleet"], "within 30 minutes": x["within"], "average": x["avg"], "longest": x["max"], "days that met the standard": x["days_pass"], "of days": b["days"], "largest that holds": b["holds"] or None}
                     for b in c.get("when_broken", []) for x in b["rows"]],
          "A mild weekday with a failure at 5 PM, by fleet size, in the fast model: how many in 100 of the day's charges started within 30 minutes, and on how many days the standard still held.")
    rows = []
    for x in mild["levels"]:
        if x["arm"] in RULE and (x["arm"] or any(y["arm"] in RULE and y["arm"] and y["fleet"] == x["fleet"] for y in mild["levels"])):
            rows.append({"rule": RULE[x["arm"]], "planner": "yes" if not x["arm"] else "no", "cars": x["fleet"], "average": x["charge"]["avg"], "longest": x["charge"]["max"], "within 30 minutes": x["charge"]["within"], "meets the standard": "yes" if x["pass"] else "no", "run": x["run"][:8]})
    # what the answer would be if an input is wrong: the fast model, 24 days a size around the limit
    found = {}
    for g in ("inputs", "miles", "mix", "days_90", "days_80", "policy"):
        path = os.path.join(P4, "sweeps", g + ".json")
        found[g] = json.load(open(path)) if os.path.exists(path) else {}
    got = lambda g, arm: found[g].get(arm, {}).get("holds")
    base_size = got("inputs", "base")
    out = [{"input": what, "in these days": used, "if it is": other, "cars": got(g, arm), "against": base_size, "difference": got(g, arm) - base_size} for what, used, other, g, arm in RANGE if got(g, arm) and base_size]
    write("range", sorted(out, key=lambda r: r["cars"]), "The largest fleet on a mild weekday if one input is different, all others as they are. The fast model, 24 days for each size around the limit. Steps of 25 cars.")
    write("planner", sorted(rows, key=lambda r: (r["cars"], r["planner"] != "yes", r["rule"])), "The same depot, cars and day under other rules for calling a car home. One simulated day a row.")
    write("calls", [{"step": i + 1, "how a car is called home": x["what"], "cars": x["largest"], "days that met the standard": x["days_pass"], "of days": x["days"], "next size, fails": x["next"] and x["next"]["fleet"],
                     "days the next size met it": x["next"] and x["next"]["days_pass"], "days of the next size": x["next"] and x["next"]["days"]} for i, x in enumerate(c.get("planning", {}).get("steps", [])) if x["largest"]],
          "The largest fleet that met the standard on a mild weekday, by the way a car is called home. The depot, the cars and the riders are the same. From the third row on, each row keeps the rule above it. The fast model, 24 days for each size around the limit.")
    write("bays", [{"cars": b["fleet"], "over 30 minutes": b["late_pct"], "jobs a day": b["jobs_a_day"]} for b in c["bays"]["sizes"] if b["jobs_a_day"]], "The 2 service bays alone, a calculation of 2,000 days for each size: of the jobs that come by themselves, the share that waits over 30 minutes.")
    write("assumptions", [{"no": i + 1, "assumption": FAHRENHEIT(s)} for i, s in enumerate(c["assumes"])], "What every simulated day stands on.")
    write("outside", OUTSIDE, "Figures that others have published, for scale. Each has its address and the day it was read.")


if __name__ == "__main__":
    main()

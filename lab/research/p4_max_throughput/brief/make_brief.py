#!/usr/bin/env python3
"""The data files of the one-page capacity brief (index.html beside this file), from capacity.json and the fast model's sweeps. No figure is typed.

Usage: python3 -I make_brief.py [--capacity ../capacity.json] [--out-dir data]
Writes one file a dataset, {"rows": [...], "meta": [...]}: waits, kinds, hours, surge, planner, inputs, outside. The page is an artifact of the "Data"
type on claude.ai: each file goes up as an attached file of the dataset with its name, and index.html as the page.
A row that the table does not have is left out, never filled in. The rows of `outside` are other people's published figures: each has its address and the
day it was read.
"""
from __future__ import annotations

import argparse
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
P4 = os.path.dirname(HERE)
MILD = "mild weekday"
KIND = {MILD: "Mild weekday, 20 °C", "July weekday": "July weekday, 27 °C", "January weekday": "January weekday, 4 °C", "mild Friday": "Mild Friday",
        "mild Saturday": "Mild Saturday", "January Saturday": "January Saturday, 4 °C"}
PART = [("out", "Out on the road, for riders"), ("ready", "Charged and ready for the next rider"), ("charging", "At a charger"), ("home", "On its way to the depot"),
        ("work", "In a wash, a check or a repair"), ("waiting", "In line for a charger or a service")]
RULE = {"": "The planner: each call home is an appointment with a free charger", "a car comes home for its battery only": "Appointments, but only for a low battery",
        "a car comes home for its battery only, no look at the chargers before it comes": "Each car comes home when its battery is low, and nobody looks at the chargers",
        "no early calls before a busy hour, OTTO-Q calls cars as it does today, at a 10% line": "The rules in the software today: a low battery, a night wave, wash nights"}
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
    base = [x for x in mild["levels"] if not x["arm"]]
    write("waits", [{"cars": z["fleet"], "days": z["days"], "average": z["avg"], "95 of 100": round(sum(x["charge"]["p95"] for x in base if x["fleet"] == z["fleet"]) / z["days"], 1), "longest": z["max"],
                     "within 30 minutes": z["charge_within"], "over 30 minutes a day": z["over_a_day"], "meets the standard": "yes" if z["pass"] else "no", "runs": ", ".join(x["run"][:8] for x in base if x["fleet"] == z["fleet"])} for z in mild["sizes"]],
          "The wait for a charger on a simulated mild weekday, by fleet size. One row a size, all its days together: the average of all charges, the mean of the days' 95th of 100, and the longest wait of any car.")
    write("kinds", [{"kind": k, "day": KIND.get(k, k), "air": d["air_c"], "largest": d["largest"], "under one a day": d["few"], "next size, fails": d["first_that_fails"], "days at the largest": d["days_at_largest"]} for k, d in days.items() if d["largest"]],
          "The largest fleet tested that met the standard, by kind of day, and the next size, which did not.")
    top = [x for x in base if x["fleet"] == mild["largest"]]
    if top:
        n = len(top)
        write("hours", [{"part": w, "share of the day": round(sum(x["hours"][k] for x in top) / n, 1), "minutes a day": round(sum(x["hours"][k] for x in top) / n * 14.4)} for k, w in PART],
              f"Where the 24 hours of an average car go, at {mild['largest']} cars on a mild weekday. Mean of {n} simulated day(s): {', '.join(x['run'][:8] for x in top)}.")
        mean = lambda f: round(sum(f(x) for x in top) / n, 1)
        write("headline", [{"cars": mild["largest"], "chargers": c["site"]["posts"], "cars a charger": round(mild["largest"] / c["site"]["posts"], 1), "charges a day": round(mean(lambda x: x["charges"])), "washes a day": round(mean(lambda x: x["washes"])),
                            "visits a day": round(mean(lambda x: x["visits"])), "available": round(mean(lambda x: x["hours"]["out"] + x["hours"]["ready"]), 1), "chargers in use": mean(lambda x: x["posts_charging"]), "energy a day": mean(lambda x: x["mwh_a_day"]),
                            "highest power": round(mean(lambda x: x["peak_kw"]) / 1000, 1), "rider hours met": mean(lambda x: x["rider_hours_met"]), "most inside in an hour": round(mean(lambda x: x["gate_hour"]["both"])), "under one a day": mild["few"]}],
              "The largest fleet that met the standard on a mild weekday, and what the depot did on its days (the mean of them).")
    write("surge", [{"cars called at once": s["cars"], "battery": s["battery"], "average": s["avg"], "95 of 100": s["p95"], "longest": s["max"], "within 30 minutes": s["within"], "minutes until clear": s["clear_min"], "fleet": s["fleet"]} for s in c["surge"]],
          "Many cars at once: the emptiest cars on the road are all called home in one minute, at 5 PM on a normal day.")
    rows = []
    for x in mild["levels"]:
        if x["arm"] in RULE and (x["arm"] or any(y["arm"] in RULE and y["arm"] and y["fleet"] == x["fleet"] for y in mild["levels"])):
            rows.append({"rule": RULE[x["arm"]], "planner": "yes" if not x["arm"] else "no", "cars": x["fleet"], "average": x["charge"]["avg"], "longest": x["charge"]["max"], "within 30 minutes": x["charge"]["within"], "meets the standard": "yes" if x["pass"] else "no", "run": x["run"][:8]})
    write("planner", sorted(rows, key=lambda r: (r["cars"], r["planner"] != "yes", r["rule"])), "The same depot, cars and day under other rules for calling a car home. One simulated day a row.")
    write("bays", [{"cars": b["fleet"], "over 30 minutes": b["late_pct"], "jobs a day": b["jobs_a_day"]} for b in c["bays"]["sizes"] if b["jobs_a_day"]], "The 2 service bays alone, a calculation of 2,000 days for each size: of the jobs that come by themselves, the share that waits over 30 minutes.")
    write("assumptions", [{"no": i + 1, "assumption": s} for i, s in enumerate(c["assumes"])], "What every simulated day stands on.")
    write("outside", OUTSIDE, "Figures that others have published, for scale. Each has its address and the day it was read.")


if __name__ == "__main__":
    main()

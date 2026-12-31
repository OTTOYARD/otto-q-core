#!/usr/bin/env python3
"""The table Chase asked for on 2026-12-29: fleet size against the wait for a post, on the depot as built.

"The metric to test for is the longest wait time vs amount of vehicles ... 100 AVs = no wait, 200 AVs = avg of 8 mins
wait ... Keep our standard depot numbers as the benchmark and baseline." So: one row per fleet size and duty cycle, the
standard depot only (rows with stalls added are left out), with
  cars serviced       distinct cars that came in and left ready in the 24 hours
  visits              car visits in the 24 hours
  average / p95 / longest wait   minutes from the gate to plug-in, arrivals after the day's start-up (the lab day opens
                      with the whole fleet at the depot at 6 AM, which no real day does); a car still in line when the day
                      ended counts with its wait so far
  out working         share of the fleet's car-hours deployed, 8 AM to 10 PM Central: the revenue side (the twin's work
                      side asks about 85-100 of every 116 cars out through those hours, and almost none at 3 AM)
  waiting             share of those car-hours parked or at the gate waiting for service
Duty cycles: as run (the twin today: charge recall at 45%, charge to 100%), deep (recall at 15%), deep80 / deep90 (recall
at 15%, charge to 80% / 90%). Ranges are across seeds.

Usage: python3 -I lab/research/p4_max_throughput/wait_table.py [--days days.jsonl] [--json wait_table.json]
"""
from __future__ import annotations

import argparse
import json
import os
import re
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
DUTY = {"": "as run today (home at 45%, charge to 100%)", "deep": "home at 15%, charge to 100%",
        "deep90": "home at 15%, charge to 90%", "deep80": "home at 15%, charge to 80%",
        "rh": "ride-hail duty cycle v1 (home at 10%, measured demand by hour, soil at real mileage, charge to 80%), second day",
        "rhp": "ride-hail duty cycle v1 plus pull recall (emptiest cars called home when a post is free), second day",
        "rh2": "ride-hail duty cycle v1, deploy floor 75 (the 80% what-if's artefact removed), second day",
        "rhp2": "ride-hail duty cycle v1 plus pull recall at 50%, deploy floor 75, second day",
        "rhp30": "ride-hail duty cycle v1 plus pull recall at 30% or below, second day",
        "rhp3": "ride-hail, deploy floor 75, pull recall that stands down while a car waits at home; charger faults at the stress setting; second day",
        "rh4": "ride-hail, deploy floor 75, charger faults depot-grade (ports up more than 97%); second day",
        "rhp4": "ride-hail, deploy floor 75, pull recall that stands down while a car waits, charger faults depot-grade; second day",
        "rhp5": "ride-hail at real mileage (about 141 miles a car a day), pull recall that stands down while a car waits, charger faults depot-grade, deploy floor 75; second day",
        "rhp6": "as the row above, with the morning release cap raised from 6 to 20 cars a tick (a car out every 15 seconds); second day",
        "rh6": "real mileage, release cap 20, NO pull recall: a car comes home to charge only at 10% or below; any charge above that rides along with another reason for the visit; second day",
        "rh7": "rh6 plus a realistic, varied drive back to the depot (mean about 17 minutes); second day"}
STANDARD = {"posts": 30, "wash_bays": 3, "service_bays": 2}


def rng(xs: list) -> str:
    xs = [x for x in xs if x is not None]
    if not xs:
        return "-"
    a, b = min(xs), max(xs)
    return f"{a:g}" if a == b else f"{a:g}-{b:g}"


def rows(days: list[dict]) -> list[dict]:
    newest = {d["db"]: d for d in days}
    groups: dict[tuple, list[dict]] = defaultdict(list)
    for d in newest.values():
        if any(d["site"].get(k) != v for k, v in STANDARD.items()):
            continue
        m = re.search(r"_(\d+)_(\d+)(?:_(.+))?$", d["db"])
        tag = (m.group(3) or "") if m else ""
        if tag not in DUTY:
            continue
        d["seed"] = int(m.group(2))
        groups[(tag, d["fleet"])].append(d)
    out = []
    for (tag, fleet), ds in sorted(groups.items(), key=lambda kv: (list(DUTY).index(kv[0][0]), kv[0][1])):
        st = [d["steady"] for d in ds]
        day = [d["steady"] if d.get("run_hours", 24) > 24.5 else d["whole_day"] for d in ds]   # a two-day run: its second day
        w = [s["wait_counting_cars_still_waiting_min"] or {} for s in st]
        up = [d["uptime"].get("8am_to_10pm_ct", {}) for d in ds]
        out.append({
            "duty": tag, "duty_words": DUTY[tag], "fleet": fleet, "seeds": sorted(d["seed"] for d in ds),
            "run_ids": [d["run"] for d in ds],
            "cars_serviced": [x["cars_serviced"] for x in day],
            "visits": [x["visits"] for x in day],
            "left_ready": [x["left_ready"] for x in day],
            "wait_mean": [x.get("mean") for x in w], "wait_p95": [x.get("p95") for x in w],
            "wait_max": [x.get("max") for x in w],
            "wait_p50": [s["wait_from_gate_min"]["p50"] for s in st],
            "within_30_pct": [s["within_contract_wait_pct"] for s in st],
            "never_plugged_in": [x["never_plugged_in"] for x in day],
            "out_working_pct": [u.get("out_working_pct") for u in up],
            "waiting_pct": [u.get("waiting_for_service_pct") for u in up],
            "charging_pct": [u.get("charging_pct") for u in up],
            "session_min": [round(d["posts"]["session_minutes"] / max(1, d["posts"]["sessions"]), 1) for d in ds],
            "kwh_per_visit": [s["kwh_per_charged_visit"] for s in st],
            "visits_per_car": [d["visits_per_car_per_day"] for d in ds],
            "left_short": sum(x["left_below_target"] + x["left_with_needed_service_open"] for x in day),
            "demand_met_pct": [(d.get("demand") or {}).get("demand_met_8am_to_10pm_ct_pct") for d in ds],
            "worst_hour_met_pct": [(d.get("demand") or {}).get("worst_hour_met_pct") for d in ds],
            "soc_at_plug_in": [(d.get("sessions_measured_day") or {}).get("soc_at_plug_in") for d in ds],
            "most_at_gate_one_hour_pct": [d.get("most_of_fleet_at_gate_in_one_hour_pct") for d in ds],
            "visits_per_car_measured": [round(x["visits"] / d["fleet"] * 24.0 / x["hours"], 2) for x, d in zip(day, ds)],
        })
    return out


def markdown(rs: list[dict]) -> str:
    lines = []
    duty = None
    for r in rs:
        if r["duty"] != duty:
            duty = r["duty"]
            lines += ["", f"### {r['duty_words']}", "",
                      "| fleet | seeds | cars serviced | visits | wait: average | p95 | longest (min) | within 30 min | "
                      "demand met (8 AM-10 PM) | worst hour | out working | waiting | post minutes a charge | visits a car | battery at plug-in | most of fleet home in one hour | left short |",
                      "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"]
        lines.append(f"| {r['fleet']} | {len(r['seeds'])} | {rng(r['cars_serviced'])} | {rng(r['visits'])} | "
                     f"{rng(r['wait_mean'])} | {rng(r['wait_p95'])} | {rng(r['wait_max'])} | {rng(r['within_30_pct'])}% | "
                     f"{rng(r['demand_met_pct'])}% | {rng(r['worst_hour_met_pct'])}% | {rng(r['out_working_pct'])}% | {rng(r['waiting_pct'])}% | {rng(r['session_min'])} | "
                     f"{rng(r['visits_per_car_measured'])} | {rng(r['soc_at_plug_in'])}% | {rng(r['most_at_gate_one_hour_pct'])}% | {r['left_short']} |")
    return "\n".join(lines).strip()


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--days", default=os.path.join(HERE, "days.jsonl"))
    ap.add_argument("--json", default=os.path.join(HERE, "wait_table.json"))
    a = ap.parse_args()
    with open(a.days) as f:
        rs = rows([json.loads(line) for line in f if line.strip()])
    with open(a.json, "w") as f:
        json.dump({"standard_depot": STANDARD, "duty_cycles": DUTY, "rows": rs}, f, indent=1)
        f.write("\n")
    md = markdown(rs)
    with open(os.path.join(os.path.dirname(a.json), "wait_table.md"), "w") as f:
        f.write(md + "\n")
    print(md)


if __name__ == "__main__":
    main()

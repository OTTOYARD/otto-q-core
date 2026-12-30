#!/usr/bin/env python3
"""The input sheet: what the simulated days stand on, where each figure is from, how sure we are of it, and how many cars the depot would hold if it is something else.

Usage: python3 -I input_table.py [--out-dir .]      writes inputs.md and inputs.json

No fleet size here is typed. The last column is read from sweep.py's files (the fast model, 24 days for each size around the limit, on a mild weekday unless the
words say another day) and from the calculation of the two service bays (sweeps/bays_alone.txt). It says which inputs matter. A what-if whose sweep has not been
played is left out and named on the screen. "Measured" values come from input_sheet.json, what cars and stations did on a finished day of the full twin.
"""
from __future__ import annotations

import argparse
import json
import os
import re
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
MILD = "mild weekday"
DOE = "https://www.energy.gov/sites/default/files/2024-10/Impact_of_Cold_Ambient_Temperature_on_BEV_Performance_v15_TechEditFinal_12Sep2024__0.pdf"

# input, what the days have ({x} is measured), where it is from, how sure, the what-ifs (words, sweep, its arm)
ROWS = [
    ("Miles a car drives in a day", "143 on a weekday, 150 a day over the week",
     "More than 7 million miles a week on more than 7,000 Waymo cars, [December 2026](https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/)",
     "Published, but the division is ours. Cars in California drive about 208", [("100", "miles", "100 miles a day"), ("125", "miles", "125 miles a day"), ("157", "miles", "157 miles a day"), ("172", "miles", "172 miles a day"), ("208", "miles", "208 miles a day")]),
    ("The mix of cars", "a copy of the live twin's 116: 41% Waymo (half Ojai, half I-PACE), 28% Tesla, 26% Zoox, 5% Lucid Gravity", "the twin", "No operator has this mix",
     [("half Ojai, half I-PACE", "mix", "half Ojai, half I-PACE (Waymo)"), ("all I-PACE", "mix", "all I-PACE"), ("all Ojai", "mix", "all Ojai"), ("all Model Y", "mix", "all Model Y"), ("all Zoox", "mix", "all Zoox"),
      ("all Cybercab, with the 48 kWh battery and 0.165 kWh a mile in all", "mix", "all Cybercab (48 kWh, 0.165 kWh a mile)")]),
    ("How full a car is charged", "100%", "Chase, 2026-09-27", "His to set. Owners' contracts allow 80 to 100%", [("90%", "days_90", MILD), ("80%", "days_80", MILD), ("90%, a January weekday", "days_90", "January weekday"), ("80%, a January weekday", "days_80", "January weekday")]),
    ("Minutes on a charger", "{charge}, each model by its own curve", "the twin's charging curves (finding R-20)", "The last 20% of an I-PACE, 52 minutes here, is the least sure",
     [("that last 20% in 74 minutes", "mix", "lab mix, the I-PACE's last 20% in 74 min, not 52"), ("in 120 minutes", "mix", "lab mix, the I-PACE's last 20% in 120 min")]),
    ("The computer and the sensors", "1 kW while the car is out", "an analyst's estimate for Waymo (address in `p4_road.sql`). The same page has 1.5 to 3 kW for the industry", "One source",
     [("0.7 kW", "inputs", "computer 0.7 kW, not 1.0"), ("1.5 kW", "inputs", "computer 1.5 kW"), ("2 kW", "inputs", "computer 2 kW")]),
    ("Energy to move the car", "0.28 kWh a mile, about 0.45 with the computer and the cabin", "the engine's formula. Reported for cars with self-driving hardware: 0.40 to 0.53 in all", "Fair",
     [("0.31 to move", "inputs", "0.31 kWh a mile to move, not 0.28"), ("0.35", "inputs", "0.35 kWh a mile")]),
    ("Heat and cold in the cabin", "0.5 kW, and 0.15 kW for each degree outside 17 to 27 °C: 2.4 kW at 4 °C", f"the engine's formula. Two cars that stood still in a [U.S. Department of Energy cold chamber]({DOE}) used 1.8 and 2.9 kW at −7 °C, where the formula has 4.1",
     "On the careful side, for cars that stand still with closed doors", [("as those two cars, a January weekday", "january", "the cabin's heat as measured on two standing cars"), ("half as much again, a January weekday", "january", "the cabin's heat half as much again")]),
    ("A car parked away from the depot", "0.5 kW", "none found", "An assumption", [("1 kW", "inputs", "parked car 1.0 kW, not 0.5"), ("1.5 kW", "inputs", "parked car 1.5 kW")]),
    ("Weather", "the month's average day in Nashville", "NOAA normals 1991 to 2020", "Good, but a real month has colder and hotter days", [("a day of 32 °C", "chance", "heat wave, 32 C"), ("a day of −5 °C", "chance", "cold snap, -5 C")]),
    ("What heat does to a charge", "5% longer at 40 °C", "[eight cars measured by U.S. national laboratories](https://www.osti.gov/servlets/purl/3013242), 4%", "Good",
     [("the twin's present rule, twice as long at 40 °C", "days_100_engine_heat", MILD), ("the same, a July weekday", "days_100_engine_heat", "July weekday")]),
    ("When riders ask for cars", "the hours of a month of 7.0 million trips in Chicago", "the city's open data (`ridehail/demand_shape.py`)", "Good for the shape. Nashville's own is not public", [("a Friday", "chance", "mild Friday"), ("a Saturday", "chance", "mild Saturday")]),
    ("Riders at the busiest hour", "ask for 90% of the fleet at one time", "the twin's setting", "An assumption", [("80%", "inputs", "riders ask for 80% of the fleet at the peak, not 90%"), ("100%", "inputs", "100% at the peak")]),
    ("The battery at which a car comes home to charge", "near 10%", "Chase, 2026-12-29", "His rule", [("12%", "inputs", "called at 12% plus its drive home, not 8.5%"), ("20%", "inputs", "at 20%")]),
    ("Calls ahead of a busy hour", "at 35% battery or less", "a rule of these lab files", "**Chase's to decide**",
     [("at 20% or less", "policy", "5 ... + called early before the posts fill, at or under 20% battery"), ("at 50% or less", "policy", "7 ... at or under 50%"), ("never", "policy", "4 ... + daily check-in"),
      ("20% or less, a January Saturday", "days_100_cap20", "January Saturday"), ("never, a January Saturday", "days_checkin", "January Saturday")]),
    ("A check of each car once a day", "after 24 hours out, when a charger is free for it", "the twin's present rule, by appointment", "Chase's to decide", [("no daily check", "policy", "10 as 6, no daily check-in")]),
    ("The drive home", "within 5 km. {home}, with the rider dropped off first", "an assumption", "The place of the depot decides it", [("within 10 km", "inputs", "home within 10 km, not 5")]),
    ("Cars that come home late", "18 of 100, by 5 to 90 minutes", "the twin's own card for a trip", "An assumption", [("none", "inputs", "no car late on its way home"), ("30 of 100", "inputs", "30 drives home in 100 late, not 18")]),
    ("Minutes to change cars at a charger", "5.7: 2 to drive in and connect, the rest to finish, disconnect and leave", "the arm's own times, and 328 changes measured in the engine", "Good for the twin. No real depot is measured", [("10", "inputs", "10 min of post change-over, not 5.7")]),
    ("Broken chargers", "1.4 of 30 at a time, 1.8 hours each", "the twin: 3 of 100 charges end in a fault", "An assumption. A broken robot arm counts the same, and here no arm breaks",
     [("none", "inputs", "no post ever down"), ("3 at a time", "inputs", "3 posts down, not 1.4"), ("6 hours for each repair", "inputs", "a post's repair takes 6 hours, not 1.8")]),
    ("A wash", "6.5 minutes, about every third day, on a visit that the car makes anyway", "the twin's wash program. Every third night is Chase's rule", "The minutes are a maker's kind of figure", [("10 minutes", "inputs", "10 min a wash, not 6.5"), ("every day", "inputs", "wash every day, not every third")]),
    ("Riders' reports of a dirty car", "3 of 100 cars a day", "none found. Only the fees are public", "An assumption", [("10 of 100", "inputs", "rider reports 10% a day, not 3")]),
    ("Repairs, tires and trouble codes", "{jobs}", "the engine's fault rates and job minutes. Upkeep once in 90 days is Chase's rule", "An assumption, with technicians and parts there day and night",
     [("the two bays alone, as they are", "bays", "The rules here"), ("... repairs twice as often", "bays", "repairs twice as often"), ("... every job a quarter longer", "bays", "every job takes a quarter longer"), ("... one repair in ten 6 hours longer", "bays", "one repair in ten"),
      ("... a third small trouble code sends no car to a bay", "bays", "a third small trouble code sends no car"), ("... one bay shut", "bays", "one bay")]),
    ("Data that a car must unload at the depot", "none", "no operator has said how much", "**To ask**", [("45 minutes at the charger", "data", "a car keeps its charger 45 minutes at least, to unload its data"), ("60 minutes", "data", "a car keeps its charger 60 minutes at least, to unload its data"),
                                                                                                             ("90 minutes", "data", "a car keeps its charger 90 minutes at least, to unload its data")]),
    ("The drive from the depot back to the riders", "not counted: a car that leaves can take a rider at once", "", "It costs about 15 minutes a visit", []),
    ("Trips home", "{trips}", "comes out of the days: miles, battery and services", "Measured in the full twin", []),
    ("Power", "enough for every charger at full speed. {power}", "the twin's site: 12.25 MW", "To confirm with the utility", []),
    ("The depot itself", "30 chargers, 3 wash bays, 2 service bays", "the standard depot", "", [("28 chargers", "inputs", "28 posts"), ("40 chargers", "inputs", "40 posts")]),
]


def bay_marks(path: str, tops: dict) -> dict[str, int | None]:
    """The calculation of the two bays: for each block of rules, the fleet at which 5 of 100 jobs wait over 30 minutes, on a straight line between two sizes, down to 10 cars."""
    out, name, rows = {}, None, []

    def close() -> None:
        if not name or not rows:
            return
        rows.sort()
        tops[name] = rows[-1][0]
        if rows[0][1] > 5:
            out[name] = -rows[0][0]                                   # already late at the smallest size
            return
        for (a, x), (b, y) in zip(rows, rows[1:]):
            if y > 5:
                out[name] = int((a + (5 - x) / (y - x) * (b - a)) // 10 * 10)
                return
        out[name] = None                                              # never late at the sizes played
    for line in open(path):
        if m := re.match(r"\s*(\d+) cars\s+came by themselves.*?,\s+([\d.]+)% over 30 min", line):
            rows.append((int(m[1]), float(m[2])))
        elif m := re.match(r"\s*(\d+) cars\s+the bays cannot keep up", line):
            rows.append((int(m[1]), 100.0))
        elif line.strip():
            close()
            name, rows = line.strip(), []
    close()
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=HERE)
    a = ap.parse_args()
    load = lambda n: json.load(open(p)) if os.path.exists(p := os.path.join(HERE, "sweeps", n + ".json")) else {}
    files = {n: load(n) for n in {w[1] for r in ROWS for w in r[4]} - {"bays"}}
    tops, missing = {}, []
    marks = bay_marks(os.path.join(HERE, "sweeps", "bays_alone.txt"), tops)
    sheet = json.load(open(p)) if os.path.exists(p := os.path.join(HERE, "input_sheet.json")) else {}

    def got(group: str, arm: str):
        if group == "bays":
            k = next((k for k in marks if arm.lower() in k.lower()), None)
            if k is None:
                missing.append(f"bays: {arm}")
                return None
            v = marks[k]
            return "more than " + str(tops[k]) if v is None else f"under {-v}" if v < 0 else v
        x = files[group].get(arm)
        if not x or x.get("holds") is None:
            missing.append(f"{group}: {arm}")
            return None
        return x["holds"]
    base = got("inputs", "base")
    s = dict(sheet.get("say", {}))
    # a day of the two bays at 650 cars, and the chargers' highest quarter hour on the mild weekdays of the full twin at their largest size
    for line in open(os.path.join(HERE, "sweeps", "bays_alone.txt")):
        if m := re.match(r"\s*650 cars.*?ahead\s+([\d.]+).*?repairs ([\d.]+), third codes ([\d.]+), tires ([\d.]+)", line):
            up, rep, codes, tires = map(float, m.groups())
            s["jobs"] = f"at 650 cars about {rep:.0f} repairs, {codes:.0f} cars with a third small trouble code, {tires:.0f} sets of tires and {up:.0f} upkeep jobs a day"
            break
    if os.path.exists(p := os.path.join(HERE, "capacity.json")):
        d = next((d for d in json.load(open(p))["days"] if d["kind"] == MILD), None)
        top = [x["peak_kw"] for x in d["levels"] if not x["arm"] and x["fleet"] == d["largest"]] if d else []
        if top:
            s["power"] = f"The chargers draw at most {max(top) / 1000:.1f} MW in a quarter hour with {d['largest']} cars"
    rows = []
    for what, has, source, sure, ifs in ROWS:
        has = re.sub(r"\{(\w+)\}", lambda m: s.get(m[1], "(to be measured)"), has)
        rows.append({"input": what, "value": has, "from": source, "sure": sure, "if": [{"is": w, "fleet": v} for w, g, arm in ifs if (v := got(g, arm)) is not None]})
    doc = {"read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "base": base, "rows": rows}
    json.dump(doc, open(os.path.join(a.out_dir, "inputs.json"), "w"), indent=1, ensure_ascii=False)
    with open(os.path.join(a.out_dir, "inputs.md"), "w") as f:
        f.write("# What the simulated days stand on\n\nMade by `input_table.py` from the sweeps. The last column says how many cars the depot would hold on a mild weekday if that one input is something else, "
                f"all others as they are. With the inputs here it is **{base} cars**. These sizes are the fast model's alone, 24 days for each size around the limit, in steps of 25. They say which inputs matter. "
                "The sizes to quote are in `capacity.md`.\n\n| input | in these days | from | how sure | cars, if it is something else |\n|---|---|---|---|---|\n")
        for r in rows:
            f.write(f"| {r['input']} | {r['value']} | {r['from']} | {r['sure']} | " + ". ".join(f"{x['is'][0].upper() + x['is'][1:] if not x['is'].startswith('...') else x['is']}: {x['fleet']}" for x in r["if"]) + " |\n")
    print(f"{len(rows)} inputs, base {base}" + (f"; not played yet, left out: {'; '.join(missing)}" if missing else ""))


if __name__ == "__main__":
    main()

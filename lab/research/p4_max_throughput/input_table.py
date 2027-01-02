#!/usr/bin/env python3
"""The input sheet: what the simulated days stand on, where each figure is from, how sure we are of it, and how many cars the depot would hold if it is something else.

Usage: python3 -I input_table.py [--out-dir .]      writes inputs.md and inputs.json

No fleet size here is typed. The last column is read from sweep.py's files (the fast model: 48 weeks for each size around the limit,
144 for a size that the 48 leave open and for the rules on early calls) and from the calculation of the two service bays (sweeps/bays_alone.txt). It says which inputs matter. A what-if whose sweep has not
been played is left out and named on the screen. "Measured" values come from input_sheet.json, what cars and stations did on the finished days of the full twin.
"""
from __future__ import annotations

import argparse
import json
import os
import re
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
MILD = "mild week"
DOE = "https://www.energy.gov/sites/default/files/2024-10/Impact_of_Cold_Ambient_Temperature_on_BEV_Performance_v15_TechEditFinal_12Sep2024__0.pdf"

# input, what the days have ({x} is measured), where it is from, how sure, the what-ifs (words, sweep, its arm)
ROWS = [
    ("Miles a car drives in a day", "143 on a midweek day, about 180 on a Friday or a Saturday, 150 a day over the week. {miles}",
     "More than 7 million miles a week on more than 7,000 Waymo cars, [December 2026](https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/)",
     "Published, but the division is ours. Cars in California drive about 208", [(f"{m} on a midweek day", "miles", f"{m} miles a car a day on a midweek day") for m in (100, 125, 157, 172, 208)]),
    ("The mix of cars", "copies of the live twin's 116 cars. With 400 cars: 38% Waymo (about half Ojai, half I-PACE), 30% Tesla (most of them Model Y), 26% Zoox, 6% Lucid Gravity", "the twin", "No operator has this mix",
     [("half Ojai, half I-PACE", "mix", "half Ojai, half I-PACE (Waymo)"), ("all I-PACE", "mix", "all I-PACE"), ("all I-PACE, and called from 30% battery down before a rush, not from 20%", "mix", "all I-PACE, called from 30% down"), ("all I-PACE, charged to 90% at most", "mix", "all I-PACE, charged to 90%"), ("half Ojai, half I-PACE, the I-PACEs to 90%", "mix", "half Ojai, half I-PACE (Waymo), the I-PACEs charged to 90%"), ("all Ojai", "mix", "all Ojai"), ("all Model Y", "mix", "all Model Y"), ("all Zoox", "mix", "all Zoox"),
      ("all Cybercab, with the 48 kWh battery and about 0.24 kWh a mile in all", "mix", "all Cybercab (48 kWh, 0.10 kWh a mile to move, 0.5 kW computer)")]),
    ("How full a car is charged", "100%", "Chase, 2026-09-27", "Chase's to set. Owners' contracts allow 80 to 100%. Jaguar asks for 90% at most on the I-PACE of 2020 and 2021 until its recall is repaired ([NHTSA 26V-067](https://static.nhtsa.gov/odi/rcl/2026/RCAK-26V067-3237.pdf), February 2026)",
     [("90%", "target", "charge to 90%"), ("80%", "target", "charge to 80%"), ("90% for the I-PACEs alone", "mix", "lab mix, the I-PACEs charged to 90%")]),
    ("Minutes on a charger", "{charge} ({measured}), each model by its own curve", "the twin's own charging curves", "The last 20% of an I-PACE, 52 minutes here, is the least sure: nobody has published a measurement, and finding R-20 reads the public models as about 2 hours. The top speeds of the Ojai (200 kW) and of the Zoox (100 kW) are assumptions. "
     "{same_charge}{slower}", [("that last 20% in 74 minutes", "mix", "lab mix, the I-PACE's last 20% in 74 min, not 52"), ("in 2 hours, as finding R-20 has it", "mix", "lab mix, the I-PACE's last 20% in 120 min")]),
    ("How much a battery still holds", "as much as a new one. The twin's batteries are 88 to 100% healthy, 96% on average, and that only slows their charge", "the twin, which does not take it from the range of a car (`TO_PRODUCTION.md`, part 2)",
     "An assumption on the kind side. The wear and the age of a fleet's batteries are the owner's to say", [("4% less than a new one", "wear", "0.96"), ("10% less", "wear", "0.9")]),
    ("Energy lost in the charger", "none", "the twin counts none", "An assumption on the kind side. Three small ones go the same way: a car inside the depot and off its charger uses no energy, 0.4% of each charge is counted but not delivered, and a car can take up to 0.45% more power than its own limit. An independent reader put them, with the energy of the drive back to the riders, at about 3.5% of the chargers' time. The miles of that drive are in the day's already", [("one tenth", "inputs", "one tenth of the energy lost in charging, not 0")]),
    ("The computer and the sensors", "1 kW while the car works or drives home. Parked in the city, a car uses 0.5 kW in all (see below)", "an analyst's estimate for Waymo (address in `p4_road.sql`). The same page has 1.5 to 3 kW for the industry", "One source",
     [("0.7 kW", "inputs", "computer 0.7 kW, not 1.0"), ("1.5 kW", "inputs", "computer 1.5 kW"), ("2 kW", "inputs", "computer 2 kW")]),
    ("Energy to move the car", "0.28 kWh a mile. {mile}", "the engine's formula. Reported for cars with self-driving hardware: 0.40 to 0.53 in all", "Fair",
     [("0.31 to move", "inputs", "0.31 kWh a mile to move, not 0.28"), ("0.35", "inputs", "0.35 kWh a mile")]),
    ("Heat and cold in the cabin", "0.5 kW, and 0.15 kW for each degree outside 17 to 27 °C: 2.4 kW at 4 °C", f"the engine's formula. Two cars that stood still in a [U.S. Department of Energy cold chamber]({DOE}) used 1.8 and 2.9 kW at −7 °C, where the formula has 4.1",
     "On the careful side, for cars that stand still with closed doors", [("as here, a January week", "january", "base"), ("as those two cars, a January week", "january", "the cabin's heat as measured on two standing cars"),
                                                                       ("half as much again, a January week", "january", "the cabin's heat half as much again")]),
    ("The battery in the cold", "nothing warms it before the charge", "the twin's charging curves by temperature", "Some models warm it on the way to a charger", [("a car warms its battery on the way home, a January week", "january", "a car warms its battery on the way home")]),
    ("A car parked away from the depot", "0.5 kW", "the twin's setting. No published figure found", "An assumption", [("1 kW", "inputs", "a car parked in the city 1.0 kW, not 0.5"), ("1.5 kW", "inputs", "a car parked in the city 1.5 kW")]),
    ("A car parked in the depot", "switched off", "the twin counts no energy inside", "An assumption", [("0.5 kW, and a car that stands there until 90% is charged again", "inputs", "a car parked in the depot 0.5 kW, not 0")]),
    ("Weather", "a mild week, about 20 °C. In the fast model each day has its own air and rain. The full twin's days that count for a size have the average air of their season", "NOAA normals 1991 to 2020 and the station's daily record, Nashville", "Good", [("a week in July", "weeks", "july"), ("a week in January", "weeks", "january")]),
    ("What heat does to a charge", "5% longer at 40 °C", "eight cars measured by U.S. national laboratories ([six at Argonne](https://www.osti.gov/servlets/purl/2572891), [two at NREL](https://www.osti.gov/servlets/purl/3013242)): 4% on average", "Good. The twin's own rule, twice as long at 40 °C, is not used here (finding G186)", []),
    ("When riders ask for cars", "the hours of a month of 7.0 million trips in Chicago, for each day of the week", "the city's open data (`ridehail/demand_shape.py`)", "Good for the shape. Nashville's own is not public",
     [("riders counted by their hours, not by their trips", "inputs", "riders counted by their hours, not their trips")]),
    ("Riders at the busiest hour", "ask for 90% of the fleet at one time", "the twin's setting", "An assumption", [("80% (each car then drives as many miles a day in fewer hours)", "inputs", "riders ask for 80% of the fleet at the peak, not 90%")]),
    ("The battery at which a car comes home to charge", "between 15 and 20%: at 15% at once, whatever the chargers do, and from 20% down only before a rush (next row). A car with a small battery in hard cold, or far out, comes earlier, so that it reaches the depot. {called}", "Chase, 2026-12-31", "Chase's standing rule. Each car owner may name another percentage: the depot then holds a number between these lines",
     [("between 20 and 25%", "returns", "20 25"), ("between 25 and 30%", "returns", "25 30"), ("between 30 and 35%", "returns", "30 35"), ("between 40 and 45%, about where the live twin called until 2027-01-01", "returns", "40 45"), ("near 10%, or early at 20% at most, the rule of these files until 2026-12-30", "returns", "10 20"),
      ("between 15 and 20%, but a car at 15% works on until its charger is about to open", "returns", "15 20 works on")]),
    ("Calls before a rush for the chargers", "from 20% battery down, and only when the day's plan moves the car's charge forward. {early}", "the upper end of Chase's 15 to 20%. That only a rush makes a call early is a rule of these lab files", "The window is Chase's. The plan is ours: it looks 24 hours ahead",
     [("never, and with no plan: each car comes at 15%", "limit", "0"), ("from 20% down while a charger stands open for the car, with no plan", "simple", "mild"), ("at any hour, not only before a rush", "limit", "20 at any hour, not only before a rush"), ("from 25% down", "returns", "15 25"), ("from 30% down", "returns", "15 30")]),
    ("A check of each car once a day", "none", "the twin has one after 24 hours", "Chase's to decide", [("after 24 hours out, when a charger is free for it", "limit", "20 daily check")]),
    ("Dirty sensors", "a car comes home for a clean as soon as the dirt passes the twin's line, 0.35, or from 0.25 before a rush for the chargers. It charges on the same visit, and each visit cleans the sensors. {sensors}", "the twin's dirt rate and line. Here dirt dries half as fast as in the depot's own setting (`run_p4.sh`), also on a car that stands parked", "**To ask**: an assumption. A real robotaxi has its own washers and wipers",
     [("no car comes home for that alone", "inputs", "no car home for dirty sensors alone"), ("a line of 0.50", "inputs", "a sensor clean due at 0.50"), ("dirt twice as fast", "inputs", "sensors dirty twice as fast"), ("only when due, never early", "inputs", "sensors cleaned only when due"),
      ("dirt stays on a parked car", "kind", "a parked car keeps its dirt"),
      ("such a car held in the city until the chargers have room, as OTTO-Q did until 2027-01-01", "inputs", "cars with dirty sensors held")]),
    ("Rain and the sensors", "rain does not dirty them", "the twin has a rule for it, 1 + 0.5 times the day's millimeters, that never works (it looks for the day under another name)", "**To ask first of all**: if rain sends cars home for a clean, the wet days set the size", [("the twin's own rule", "inputs", "rain dirties the sensors"), ("a tenth of it", "inputs", "... by a tenth of it")]),
    ("The order at the chargers", "first come, first served. Minutes that a car stood parked in the city count", "a rule of these lab files (rule 14)", "Chase's to confirm", [("the engine's own order", "inputs", "the engine's order at the chargers, not first come first served")]),
    ("The drive home", "within 5 km. {home} ({measured}), with the rider dropped off first", "an assumption", "The place of the depot decides it", [("within 10 km", "inputs", "home within 10 km, not 5")]),
    ("Cars that come home late", "18 of 100, by 5 to 90 minutes", "the twin's own card for a trip", "An assumption", [("none", "inputs", "no car late on its way home"), ("30 of 100", "inputs", "30 drives home in 100 late, not 18")]),
    ("How well OTTO-Q knows the drive home", "to the minute, but for those delays", "the lab's planner reads the very minutes that the drive will take, and then the delays come. In the full twin's days {plan}", "**To measure**: how far the arrival times that the cars report miss. An assumption, on the kind side",
     [("each drive misses its planned minutes by a quarter more", "inputs", "each drive home misses its planned minutes by a quarter"), ("the same, and a car keeps 7% for the gate, not 5%", "inputs", "the same, and a car keeps 7%"),
      ("by half, and a car keeps 10%", "inputs", "each drive home misses its planned minutes by half"), ("only the average drive is known, not where each car is, and a car keeps 8%", "inputs", "the plan knows only the average drive home")]),
    ("Minutes to change cars at a charger", "5.7: 2 to drive in and connect, the rest to finish, disconnect and leave", "the arm's own times{same_change}", "Good for the twin, and on the careful side. No real depot is measured", [("10", "inputs", "10 min of charger change-over, not 5.7")]),
    ("Broken chargers", "1.4 of 30 at a time. Half of the repairs take under an hour, 1 in 20 more than 7 hours", "the twin: 3 of 100 charges end in a fault, and its own draw of a repair", "An assumption. A broken robot arm counts the same, and here no arm breaks",
     [("none out for repair (3 of 100 charges still break off)", "inputs", "no charger ever down"), ("3 at a time", "inputs", "3 chargers down, not 1.4")]),
    ("A wash", "6.5 minutes, about every third day, on a visit that the car makes anyway", "the twin's wash program. Chase's rule is every third night. Here it is every third day, at any hour", "**Chase's to confirm**. The minutes are a maker's kind of figure. A wash that falls due while the car is out waits for its next visit",
     [("a due wash calls the car home at that minute", "kind", "a car whose wash is due"), ("... and the car may come ahead of time, while chargers and wash bays have room", "kind", "and before that, while chargers"), ("10 minutes", "inputs", "10 min a wash, not 6.5"), ("every day", "inputs", "wash every day, not every third")]),
    ("A car that is known to be dirty", "riders report 3 of 100 cars a day, and the cabin camera finds as many more. Each comes home at once", "the first is the twin's setting, the second is ours. No published figure found, only the fees are public", "An assumption", [("10 of 100 by riders", "inputs", "riders report 10% of the cars a day as dirty"), ("no camera looks for dirt", "inputs", "no camera looks for dirt")]),
    ("Faults, repairs and tires", "{jobs}. One open fault calls its car home. A lens is cleaned, a system restarted and a door looked at while the car charges, and the rest takes a service bay. A bay needs 3 minutes to change cars", "one fault is enough: Chase, 2026-12-30. The rates and the job minutes are the engine's, and the sorting of its 22 codes is the lab's (`p4_codes.sql`). Upkeep once in 90 days is Chase's rule", "An assumption, with technicians and parts there day and night. **To ask**: the car maker's own list of codes",
     [("what the chargers and the wash bays hold with twice the repairs", "inputs", "twice the repairs"), ("... when each message calls the car home too", "inputs", "every message calls the car home too"), ("... when a car works on with one or two small codes, as in the live twin until 2027-01-01", "inputs", "a car works on with 1 or 2 small error codes"),
      ("the two bays alone, as they are", "bays", "The rules here"), ("... a repair takes 90 minutes on average, not 75", "bays", "a repair takes 90 minutes"), ("... every job a tenth longer", "bays", "every job takes a tenth longer"),
      ("... repairs twice as often", "bays", "repairs twice as often"), ("... one repair in ten 6 hours longer", "bays", "one repair in ten"), ("... technicians from 6 AM to 10 PM only", "bays", "technicians only from"),
      ("... every fault takes a bay", "bays", "Every fault is put right in a service bay"), ("... every code does, the messages too", "bays", "Every code is, the messages too"), ("... one or two small codes may stay open and the third takes a bay, as in the live twin until 2027-01-01", "bays", "One or two small codes may stay open"), ("... one bay shut", "bays", "one bay is shut"), ("... a third bay", "bays", "a third bay")]),
    ("Data that a car must unload at the depot", "none", "no operator has said how much", "**To ask**", [(f"{m} minutes at the charger", "data", f"a car keeps its charger {m} minutes at least, to unload its data") for m in (45, 60, 90)]),
    ("Where cars rest when riders need few", "near the riders. The depot has places for 131", "a rule of these lab files", "**To arrange**: most of the fleet at night", []),
    ("The drive from the depot back to the riders", "its minutes are not counted: a car that leaves can take a rider at once. Its miles are in the day's, because the published miles have every mile in them", "a rule of the twin", "An assumption on the kind side. From the fast model's distances the drive back is 11 to 12 minutes a visit when nothing delays it",
     [("11 to 12 minutes after each visit, and no delays", "kind", "a car drives to the riders first"), ("that, due washes that call a car home (planned), and dirt that stays on a parked car, all three", "kind", "all three")]),
    ("Trips home", "{trips} ({measured}). {visits}", "comes out of the days: miles, battery and services", "Counted in both programs", []),
    ("Power", "enough for every charger at full speed. {power}", "the twin's site: 12.25 MW", "To confirm with the utility", []),
    ("The depot itself", "30 chargers, 3 wash bays, 2 service bays", "the standard depot", "", [("28 chargers", "inputs", "28 chargers"), ("40 chargers", "inputs", "40 chargers")]),
]


def bay_marks(path: str, tops: dict) -> dict[str, int | None]:
    """The calculation of the two bays: for each block of rules, the fleet at which 5 of 100 jobs wait over 30 minutes, on a straight line between two sizes, to the nearest 10 cars."""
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
                out[name] = int((a + (5 - x) / (y - x) * (b - a)) / 10 + 0.5) * 10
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
    files = {n: load(n) for n in {w[1] for r in ROWS for w in r[4]} - {"bays"} | {"policy"}}
    tops, missing = {}, []
    marks = bay_marks(os.path.join(HERE, "sweeps", "bays_alone.txt"), tops)
    sheet = json.load(open(p)) if os.path.exists(p := os.path.join(HERE, "input_sheet.json")) else {}
    table = json.load(open(p)) if os.path.exists(p := os.path.join(HERE, "capacity.json")) else {}

    def got(group: str, arm: str):
        if group == "bays":
            k = next((k for k in marks if k.lower().startswith(arm.lower())), None)      # "a third bay" has blocks of its own that go on after a comma
            if k is None:
                missing.append(f"bays: {arm}")
                return None
            v = marks[k]
            return "more than " + str(tops[k]) if v is None else f"under {-v}" if v < 0 else v
        if group == "weeks":
            day = next((d for d in table.get("days", []) if d["kind"].lower().startswith(arm)), {})          # as capacity.md has it
            return day.get("holds_in_the_fast_model") or files[group].get(arm, {}).get("holds") or missing.append(f"weeks: {arm}")
        if group == "limit":                                          # the sizes at the edge again: "25", or "20 daily check"
            most, _, also = arm.partition(" ")
            here = sorted((x for x in files[group].get("rows", []) if x["limit"] == float(most) and x["also"] == also), key=lambda x: x["fleet"])
            fails = next((x["fleet"] for x in here if not x["holds"]), None)
            if not here:
                return missing.append(f"limit: {arm}")
            if fails is None:
                return f"{here[-1]['fleet']} or more"
            return max((x["fleet"] for x in here if x["fleet"] < fails), default=None) or f"under {here[0]['fleet']}"
        if group == "simple":                                         # the engine's simple rule, without the planner
            here = sorted((x for x in files[group].get("rows", []) if (x["season"], x["way"], x["reserve"]) == (arm, "simple", "lab")), key=lambda x: x["fleet"])
            fails = next((x["fleet"] for x in here if not x["holds"]), None)
            if not here or fails is None:
                return missing.append(f"simple: {arm}, on both sides of the edge")
            return max(x["fleet"] for x in here if x["fleet"] < fails)
        if group == "returns":                                        # another window for every car: "20 25", or "15 20 works on". A mild week
            low, high, also = (arm.split(" ", 2) + [""])[:3]
            here = sorted((x for x in files[group].get("rows", []) if (x["season"], x["latest"], x["earliest"], x["also"]) == ("mild", float(low), float(high), also)), key=lambda x: x["fleet"])
            fails = next((x["fleet"] for x in here if not x["holds"]), None)
            if not here or fails is None:
                return missing.append(f"returns: {arm}, on both sides of the edge")
            return max((x["fleet"] for x in here if x["fleet"] < fails), default=None) or f"under {here[0]['fleet']}"
        if group == "wear":                                           # batteries that hold less than new ones
            here = sorted((x for x in files[group].get("rows", []) if x["battery_holds"] == float(arm)), key=lambda x: x["fleet"])
            fails = next((x["fleet"] for x in here if not x["holds"]), None)
            if not here or fails is None or here[0]["fleet"] == fails:
                return missing.append(f"wear: {arm}, on both sides of the edge")
            return max(x["fleet"] for x in here if x["fleet"] < fails)
        if group == "kind":                                           # what the twin takes the easy way, turned around
            here = sorted((x for x in files[group].get("rows", []) if x["what"].startswith(arm)), key=lambda x: x["fleet"])
            fails = next((x["fleet"] for x in here if not x["holds"]), None)
            if not here or fails is None or here[0]["fleet"] == fails:
                return missing.append(f"kind: {arm}, on both sides of the edge")
            return max(x["fleet"] for x in here if x["fleet"] < fails)
        x = files[group].get(arm) or next((v for k, v in files[group].items() if k.startswith(arm)), None)
        if not x:
            missing.append(f"{group}: {arm}")
            return None
        sizes = sorted(r["fleet"] for r in x["rows"])
        return x["holds"] or f"none of the sizes played, {sizes[0]} to {sizes[-1]}" + (f", and none by much: {min(r['within_30_pct'] for r in x['rows']):.1f} to {max(r['within_30_pct'] for r in x['rows']):.1f}% of the charges start in time" if min(r["within_30_pct"] for r in x["rows"]) >= 95 else "")
    base = got("inputs", "base")
    s = dict(sheet.get("say", {}))
    # a day of the two bays at the size that holds, and the chargers' highest quarter hour on the mild days of the full twin at their largest size
    here = files.get("weeks", {}).get("mild", {}).get("holds")
    for line in open(os.path.join(HERE, "sweeps", "bays_alone.txt")):
        if m := re.match(rf"\s*{here} cars.*?ahead\s+([\d.]+).*?repairs ([\d.]+), small codes ([\d.]+), tires ([\d.]+)", line):
            up, rep, codes, tires = map(float, m.groups())
            s["jobs"] = f"at {here} cars about {rep:g} repairs of serious faults and {codes:g} of small ones, {tires:g} sets of tires and {up:.0f} upkeep jobs a day, by the calculation of the two bays"
            break
    edge = [x for x in load("edge").get("rows", []) if x["what"].startswith("every charge 3% longer")]
    pure = min({x["what"] for x in edge}, key=len, default=None)              # that alone, not with each car's own speed and energy use
    ok = [x["fleet"] for x in edge if x["what"] == pure and x["holds"]]
    s["slower"] = (f"With each charge 3% longer the fleet is {max(ok)} cars" if ok else "") + (", the same" if ok and max(ok) == here else "")
    if os.path.exists(p := os.path.join(HERE, "capacity.json")):
        d = next((d for d in json.load(open(p))["days"] if d["kind"] == MILD), None)
        top = [x["peak_kw"] for x in d["levels"] if not x["arm"] and x["fleet"] == d["largest"]] if d else []
        if top:
            s["power"] = f"The chargers draw at most {max(top) / 1000:.1f} MW in a quarter hour with {d['largest']} cars"
    # who comes home, and at what battery, at the size that holds: the weeks that judge the edge, or those of the sweep where the edge was not played
    judged = [x for x in files.get("limit", {}).get("rows", []) if x["limit"] == 20 and not x["also"]]
    if x := next((x for x in judged + files.get("weeks", {}).get("mild", {}).get("rows", []) if x["fleet"] == here), None):
        weeks = x["days"] // 7
        s["miles"] = f"With the drives home it is {x['miles_a_car']:.0f} a day"
        s["mile"] = f"With the computer, the cabin and the hours that a car stands parked it is {x['kwh_a_car'] / x['miles_a_car']:.2f} in all"
        s["visits"] = f"Over a mild week it is {x['visits_a_day'] / x['fleet']:.2f} (the fast model, {x['fleet']} cars, {weeks} weeks)"
        low, early, dirty, soon = (x["why"].get(k, [0, 0, 0]) for k in ("battery", "ahead of a rush", "sensor clean", "sensor clean, before a rush"))
        s["called"] = f"With {x['fleet']} cars, {low[0]:.0f} calls a day come at {low[2]:.0f}% (the fast model, a mild week)"
        s["early"] = f"With {x['fleet']} cars that is {early[0]:.0f} calls a day, at {early[2]:.0f}% in the middle, against {low[0]:.0f} at {low[2]:.0f}% (the fast model, a mild week)"
        s["sensors"] = f"With {x['fleet']} cars that is {dirty[0]:.0f} a day when due, at {dirty[2]:.0f}% battery in the middle, and {soon[0]:.0f} before a rush, at {soon[2]:.0f}% (the fast model, a mild week)"
    # the days that the measured values are from: every whole day of the runs that input_sheet.py read
    order, days = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"), {}
    for d in sheet.get("days", []):
        hits = [(order.index(x["day"]), k["kind"].split()[0], x["fleet"]) for k in table.get("days", []) for x in k["levels"] if x["run"] == d["run"] and x["day"] == d["day"]]
        if hits:
            day, kind, fleet = max(hits)
            days[kind, order[day], fleet] = days.get((kind, order[day], fleet), 0) + 1
    if sheet:
        if sum(days.values()) != len(sheet["days"]):
            raise SystemExit("input_sheet.json has a day that capacity.json does not know: build the table first")
        one = {day for _, day, _ in days}
        s["measured"] = f"the full twin, {len(sheet['days'])} {one.pop() + 's' if len(one) == 1 else 'days'}"
        named = [f"{n} {kind} {day}{'s' if n > 1 else ''} with {fleet} cars" for (kind, day, fleet), n in sorted(days.items(), key=lambda kv: (-kv[0][2], order.index(kv[0][1])))]
    p = os.path.join(HERE, "parts.json")          # the two programs part by part, on the days of the table (compare_parts.py)
    g = json.load(open(p))["together"] if os.path.exists(p) else None
    s["same_charge"] = f"The two programs agree on the charge: from the plug-in on, {g['charges']:,} charges of {g['days']:g} days of the full twin took {g['charge_ratio']:.2f} times the fast model's minutes for the same car, battery and air. " if g else ""
    s["same_change"] = f". In {g['changes']:,} changes over {g['days']:g} days of the full twin it was {g['change_min']:.1f}" if g else ""
    rows, fill = [], lambda t: re.sub(r"\{(\w+)\}", lambda m: s.get(m[1], "(to be measured)"), t)
    for what, has, source, sure, ifs in ROWS:
        has, source, sure = fill(has), fill(source), fill(sure)
        rows.append({"input": what, "value": has, "from": source, "sure": sure, "if": [{"is": w, "fleet": v} for w, g, arm in ifs if (v := got(g, arm)) is not None]})
    # the January rows on one input have fewer weeks than the January size itself
    jan, whole = files.get("january", {}).get("base"), got("weeks", "january")
    cold = (f"The January rows on the cabin and on the battery have {min(x['days'] for x in jan['rows']) // 7} weeks a size or more" + (f". On those weeks the size as it is here comes out at {jan['holds']} cars, where the weeks that judge the size have {whole}. So compare these rows with {jan['holds']}. " if jan["holds"] != whole else ". ")) if jan and whole else ""
    doc = {"read_at": datetime.now(timezone.utc).isoformat(timespec="seconds"), "base": base, "rows": rows}
    json.dump(doc, open(os.path.join(a.out_dir, "inputs.json"), "w"), indent=1, ensure_ascii=False)
    with open(os.path.join(a.out_dir, "inputs.md"), "w") as f:
        f.write("# What the simulated days stand on\n\nMade by `input_table.py` from the sweeps. The last column says how many cars the depot would hold in a mild week if that one input is something else, "
                f"all others as they are. With the inputs here it is **{base} cars**. These sizes are from the fast model alone: 48 weeks for each size, and 144 or 336 where the 48 leave it open, in steps of 25, so a difference of 25 may be chance. They say which inputs matter. "
                "The rows on the two service bays are a calculation of " + f"{table['bays']['days']:,}" + " days that leaves the chargers out. "
                + cold + (f"\"{s['measured'][0].upper() + s['measured'][1:]}\" stands for {', '.join(named[:-1])} and {named[-1]}. " if sheet and len(named) > 1 else "") +
                "The sizes to quote are in `capacity.md`.\n\n| input | in these days | from | how sure | cars, if it is something else |\n|---|---|---|---|---|\n")
        for r in rows:
            f.write(f"| {r['input']} | {r['value']} | {r['from']} | {r['sure']} | " + ". ".join(f"{x['is'][0].upper() + x['is'][1:] if not x['is'].startswith('...') else x['is']}: {x['fleet']}" for x in r["if"]) + " |\n")
        # how often a car comes home, by the miles it drives and by how full it is charged
        kinds = (("at 15% battery, or a little early before a rush", ("battery", "ahead of a rush")), ("dirty sensors", ("sensor clean", "sensor clean, before a rush")), ("a rider's report or a fault", ("rider's report", "fault")))
        lines = []
        for g, arm, words in [("miles", f"{m} miles a car a day on a midweek day", f"{m} miles on a midweek day, charged to 100%") for m in (100, 125, 143, 157, 172, 208)] + [("target", f"charge to {t}%", f"143 miles on a midweek day, charged to {t}%") for t in (90, 80)]:
            y = files.get(g, {}).get(arm)
            x = y and next((x for x in y.get("rows", []) if x["fleet"] == y["holds"]), None)
            if not x:
                missing.append(f"visits: {g}, {arm}")
                continue
            lines.append(f"| {words} | {x['miles_a_car']:.0f} | {x['kwh_a_car']:.0f} | **{x['visits_a_car']:.2f}** | " + " | ".join(f"{sum(x['why'].get(k, [0])[0] for k in ks) / x['fleet']:.2f}" for _, ks in kinds) + f" | {x['fleet']} |")
        if lines:
            f.write("\n## How often a car comes home\n\nVisits a car a day over a mild week, in the fast model, at the largest fleet that holds. A car that comes for another reason than its battery charges on the same visit, so it needs fewer visits for a charge alone.\n\n"
                    "| miles and charge | miles a day over the week | energy a day, kWh | visits a car a day | " + " | ".join(f"for {w}" for w, _ in kinds) + " | cars |\n|---|---|---|---|---|---|---|---|\n" + "\n".join(lines) + "\n")
    print(f"{len(rows)} inputs, base {base}" + (f"; not played yet, left out: {'; '.join(missing)}" if missing else ""))


if __name__ == "__main__":
    main()

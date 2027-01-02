#!/usr/bin/env python3
"""The data files of the one-page capacity brief (index.html beside this file), from capacity.json and the fast model's sweeps. No figure is typed.

Usage: python3 -I make_brief.py [--capacity ../capacity.json] [--out-dir data]
Writes one file a dataset, {"rows": [...], "meta": [...]}: headline, edge, held, waits, wear, visits, anyhour, week, kinds, january, year, months, hours, calls, limit, returns, planner, surge, outage, crowd, broken, range, conditions, overall, needs, bays, twins, assumptions,
outside. The page is an artifact of the "Data" type on claude.ai: each file goes up as an attached file of the dataset with its name, and index.html as the page.
A row that the table does not have is left out, never filled in. The rows of `outside` are other people's published figures: each has its address and the
day it was read. The page names no operator and no car model of the simulated fleet: the cars are the twin's own mix, and no operator has it.

The headline is the fleet that meets the standard in a mild week, each day of the week at least 95 times in 100: a depot has one fleet all week. Its figures are those of the hardest day of the week that the
full twin has played with it, all runs of that day together.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
from datetime import datetime
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
P4 = os.path.dirname(HERE)
sys.path.insert(0, P4)
from input_table import bay_marks  # noqa: E402  (the two service bays, by what is different)
MILD = "mild week"
KIND = {MILD: "A mild week, 68 °F", "July week": "A week in July, 81 °F", "January week": "A week in January, about 40 °F on average"}
WEEK = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
MONTHS = ("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")
FAHRENHEIT = lambda s: re.sub(r"(\d+) km\b", lambda m: f"{round(int(m[1]) * 0.6214)} miles ({m[1]} km)", re.sub(r"(-?\d+) °C", lambda m: f"{round(int(m[1]) * 9 / 5 + 32)} °F ({m[1]} °C)", s))      # the readers of this page are in the United States
DATES = lambda s: re.sub(r"\b(20\d\d)-(\d\d)-(\d\d)\b(?!T)", lambda m: f"{MONTHS[int(m[2]) - 1]} {int(m[3])}, {m[1]}", s)      # a date that readers of the page see
PART = [("out", "Away from the depot: at work for riders, or parked until one calls"), ("ready", "Charged and ready for the next rider"), ("charging", "At a charger"), ("home", "On its way to the depot"),
        ("work", "In a wash, a check or a repair"), ("waiting", "In line for a charger or a service")]
RULE = {"": "The planner of this page: between 15 and 20% battery, early only before a rush for the chargers", "no early calls before a busy hour": "At 15% battery, and never early",
        "no planner: each car comes home at its lowest battery, whatever the chargers do": "No planner: each car comes home at 15% battery, and nothing looks at the chargers first",
        "cars come in waves at night as until 2027-01-01, but at a low battery": "As the software called cars until January 1, 2027, in waves at night, but at 15% battery and not at 40 to 45%"}
PEOPLE = 15            # on duty at every minute in the twin: 10 general technicians, 3 service technicians, 2 at the wash
RANGE = [               # what is changed, its value in these days, the other value, the sweep and its arm
    ("Miles a car drives on a midweek day, without the drive home", "143", "100", "miles", "100 miles a car a day on a midweek day"), ("Miles a car drives on a midweek day, without the drive home", "143", "208", "miles", "208 miles a car a day on a midweek day"),
    ("How full each car is charged", "100%", "80%", "target", "charge to 80%"), ("How full each car is charged", "100%", "90%", "target", "charge to 90%"),
    ("Computer and sensors of a car", "1 kW", "2 kW", "inputs", "computer 2 kW"), ("Computer and sensors of a car", "1 kW", "0.7 kW", "inputs", "computer 0.7 kW, not 1.0"),
    ("The cars", "a mix of 6 models", "all of one model (85 kWh, charges at up to 104 kW)", "mix", "all I-PACE"), ("The cars", "a mix of 6 models", "half of that model, half of one with 93 kWh and up to 200 kW", "mix", "half Ojai, half I-PACE (Waymo)"),
    ("Minutes to change cars at a charger", "5.7", "10", "inputs", "10 min of charger change-over, not 5.7"), ("Broken chargers at a time", "1.4", "3", "inputs", "3 chargers down, not 1.4"),
    ("Energy to move a car one mile", "0.28 kWh", "0.35 kWh", "inputs", "0.35 kWh a mile"), ("The most cars riders want at once, for the same miles a day", "90% of the fleet", "80%", "inputs", "riders ask for 80% of the fleet at the peak, not 90%"),
    ("How often the sensors need a clean", "about every {days} days", "twice as often", "inputs", "sensors dirty twice as fast"),
    ("Minutes to drive back to the riders", "0", "11 to 12", "kind", "a car drives to the riders first, 11 to 12 minutes after each visit"),
]
OUTSIDE = [
    {"what": "cars_per_charger_industry", "value": 6, "words": "The ratio of vehicles to charging bays is about one to six. For 6,000 vehicles, around 1,000 charging bays. The vehicles are running 24/7, three to four times per day",
     "who": "the chief executive of a maker of charging robots, December 2025", "url": "https://ca.news.yahoo.com/recharge-those-robotaxis-more-robots-091401852.html", "read": "2026-12-30"},
    {"what": "cars_per_charger_paper", "value": 7, "words": "In the paper's model the chargers stop being the limit when about 14.3% of the fleet can charge at once, so 1 for each 7 cars. A car works for six hours at most, and a visit takes one hour",
     "who": "a research paper on robotaxi fleets, November 2026", "url": "https://arxiv.org/abs/2611.07699", "read": "2026-12-30"},
    {"what": "fares_a_car_a_day", "value": 384, "words": "An annualized revenue run rate of $350 million as of December 2025, and about 2,500 cars in November 2025", "who": "a review of the year that cites press reports, December 2025. The price a car is our own division",
     "url": "https://www.thedriverlessdigest.com/p/waymos-2025-year-in-review-the-year", "read": "2026-12-30"},
    *({"what": f"fares_an_hour_{k}", "value": v, "words": "An annualized revenue run rate of $350 million as of December 2025, and about 2,500 cars in November 2025: about $384 a car a day. That is $16 for each hour of a day of 24 hours in service, and $24 for each hour of 16",
       "who": "a review of the year that cites press reports, December 2025. The price an hour is our own division", "url": "https://www.thedriverlessdigest.com/p/waymos-2025-year-in-review-the-year", "read": "2026-12-30"} for k, v in (("low", 16), ("high", 24))),
    {"what": "rides_a_car_a_day", "value": 18.9, "words": "More than 925,000 rides a week on more than 7,000 cars", "who": "press reports on one large service, December 2026",
     "url": "https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/", "read": "2026-12-29"},
]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--capacity", default=os.path.join(P4, "capacity.json"))
    ap.add_argument("--sweeps", default=os.path.join(P4, "sweeps"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "data"))
    a = ap.parse_args()
    c = json.load(open(a.capacity))
    os.makedirs(a.out_dir, exist_ok=True)

    def write(name: str, rows: list[dict], says: str) -> None:
        if not rows:
            print(f"{name}: no rows, left out")
            return
        rows = [{k: DATES(v) if isinstance(v, str) and k not in ("read", "url") else v for k, v in r.items()} for r in rows]
        meta = [{"label": "What it is", "value": DATES(says)}, {"label": "Lab table read at", "value": c["read_at"]}]
        json.dump({"rows": rows, "meta": meta}, open(os.path.join(a.out_dir, name + ".json"), "w"), indent=1, ensure_ascii=False)
        print(f"{name}: {len(rows)} rows")

    if [r["value"] for r in OUTSIDE if r["what"].startswith("fares_an_hour")] != [c["money"]["low"], c["money"]["high"]]:
        raise SystemExit("the page and the table have different prices for an hour of work")
    days = {d["kind"]: d for d in c["days"]}
    mild = days[MILD]
    size = mild["largest"]
    if not size:
        raise SystemExit("no fleet has passed a mild week in both instruments: there is no headline to write")
    fails = mild["first_that_fails"]
    met = lambda d, fleet: next((x for x in d["chance"] if x["fleet"] == fleet), {})
    here = met(mild, size)
    write("waits", [{"cars": x["fleet"], "days": x["days"], "days that met the standard": x["days_pass"], "average": x["avg"], "95 of 100": x["p95"], "longest": x["max"], "within 30 minutes": x["within"], "over 30 minutes a day": x["over_a_day"],
                     "visits a day": x["visits"], "hours of work a day": x["work_hours"], "hours of work a car": x["work_hours_a_car"], "fares a day, low": round(x["work_hours"] * c["money"]["low"], -3), "fares a day, high": round(x["work_hours"] * c["money"]["high"], -3),
                     "meets the standard": "yes" if x["pass"] else "no"} for x in mild["chance"] if fails is None or x["fleet"] <= fails + 50],
          "The wait for a charger in a simulated mild week, by fleet size: the average day of 48 weeks for each size in the fast model, in four runs of 12 weeks without a break (up to 336 weeks for the sizes at the edge). Up to 50 cars past the size that no longer meets the standard. `longest` is the longest wait of an average day. The hours of work are the hours that all cars drive for riders. The fares are an estimate and not a result: those hours at the price an hour of the dataset `outside`, before any cost.")
    every = c.get("all_weeks") or {}          # the sizes at the edge: every mild week that was drawn, as in the page's first lines, not only the weeks they are judged on
    drawn = {x["fleet"]: x["by_day"] for x in every.get("rows") or []}
    write("week", [{"cars": x["fleet"], **{w: drawn[x["fleet"]][w.lower()] if x["fleet"] in drawn else x["week"][w.lower()]["days_pass"] for w in WEEK}, "of": every["weeks"] if x["fleet"] in drawn else x["week"]["monday"]["days"],
                    "meets the standard": "yes" if x["pass"] else "no"} for x in mild["chance"] if size - 50 <= x["fleet"] <= size + 75],
          f"Mild weeks in the fast model by day of the week: of so many Mondays, Tuesdays and so on (`of`), how many met the standard. The sizes at the edge have every mild week that was drawn{', ' + str(every['weeks']) + ' of them' if every else ''}, the others 48. A size counts when each day of the week does at least 95 times in 100.")
    promise, plan, margin = ((c.get(k) or {}).get("fleet") for k in ("promise", "plan_with", "margin"))
    worn, edges = (c.get("wear") or {}).get("holds") or [], (c.get("edge") or {}).get("rows") or []
    if not promise or not plan or not margin or not worn or not edges:
        raise SystemExit("no size to promise: the sweeps `range`, `cases`, `edge` and `wear` are not all in the table")
    if not promise < plan < size:
        raise SystemExit(f"the page says that the size to promise is under the size to plan with, and that under the most, and they are {promise}, {plan}, {size}")
    longer = next((x["largest"] for x in c["margin"]["checks"] if x["if"] == "every charge takes 3% longer"), None)
    if not longer:
        raise SystemExit("the sweep `edge` has no size for charges that take 3% longer")
    small = []          # one input off by a little, by itself
    for g, arm, words in (("miles", "157 miles a car a day on a midweek day", "157 miles on a midweek day and not 143"), ("inputs", "0.31 kWh a mile to move, not 0.28", "0.31 kWh to move a car one mile and not 0.28"), ("inputs", "one tenth of the energy lost in charging, not 0", "a tenth of the energy lost in charging")):
        small.append({"one small change": words, "cars": json.load(open(os.path.join(a.sweeps, g + ".json")))[arm]["holds"]})
    write("wear", [{"holds less, %": 100 - x["battery_pct"], "cars": x["largest"]} for x in worn] + [{"every charge longer, %": 3, "cars": longer}] + small,
          "The largest fleet for a mild week if each battery holds less than a new one, if every charge takes longer, or if one other input is off by a little. The fast model, 48 weeks for each size, and up to 336 around the limit.")
    WHY = [("Its battery is at 15%", ("battery",)), ("A little early, before the chargers fill up", ("ahead of a rush",)), ("Its sensors are due for a clean", ("sensor clean",)), ("A little early for that clean, before the chargers fill up", ("sensor clean, before a rush",)), ("A rider or the cabin camera reports a mess", ("rider's report",)),
           ("It has a fault that ends at the charger", ("a fault fixed at the charger",)), ("It has a fault for a service bay", ("fault",))]
    left_out = set(here["why"]) - {k for _, ks in WHY for k in ks}
    if left_out:
        raise SystemExit(f"cars come home for reasons that the page does not name: {left_out}")
    every_visit = sum(v[0] for v in here["why"].values())
    write("visits", [{"why": w, "of 100 visits": round(100 * sum(here["why"][k][0] for k in ks if k in here["why"]) / every_visit, 1), "battery at the call": round(sum(here["why"][k][0] * here["why"][k][1] for k in ks) / sum(here["why"][k][0] for k in ks), 1), "visits a day": round(sum(here["why"][k][0] for k in ks), 1)}
                     for w, ks in WHY if any(k in here["why"] for k in ks)], f"Why a car comes home, of 100 visits on an average day of a mild week with {size} cars, and its battery when it is called. A car that comes for another reason charges on the same visit. The fast model.")
    w = c.get("all_weeks")
    if not w or not any(x["fleet"] == size and x["missed"] for x in w["rows"]):
        raise SystemExit("the page says how near the mark the fleet stands, and the sweep `all_weeks` is not in the table")
    write("hard", [{"day": x["day"], "cars": x["fleet"], "air, F": round(x["air_c"] * 9 / 5 + 32), "rain, mm": (x.get("drives_home") or {}).get("rain_mm"), "meets the standard": "yes" if x["holds"] else "no",
                    "charges": x["charge"]["n"], "within 30 minutes": x["charge"]["within"], "longest": x["charge"]["max"], "run": x["run"][:8]} for x in c.get("other_air", []) if not x["arm"]],
          "Days of the full twin in air far from the usual air of their season. They count for no fleet size. One simulated day a row.")
    judged = {x["fleet"]: x["judging"] for x in next(d for d in c["days"] if d["kind"] == "mild week")["chance"] if "judging" in x}          # a size right on the mark: it has to hold on the weeks that judge every size as well
    write("edge", [{"cars": x["fleet"], "day": w["day"].capitalize(), "weeks": w["weeks"], "weeks drawn in two later checks": w["sets"]["reviewer"] + w["sets"]["second_reviewer"], "times it met the standard": x["held"], "of 100": x["held_pct"], "one in": round(w["weeks"] / (w["weeks"] - x["held"])) if x["held"] < w["weeks"] else None,
                    **({"days it missed": x["missed"]["n"], "of them for late charges": x["missed"]["for_the_wait"], "within 30 minutes on a day it missed, least": round(x["missed"]["within_least"], 1), "within 30 minutes on a day it missed, most": round(x["missed"]["within_most"], 1), "longest wait on a day it missed, least": round(x["missed"]["longest_least"]), "longest wait on a day it missed, most": round(x["missed"]["longest_most"])} if x["missed"] else {}),
                    **({"weeks that judge a size near the mark": judged[x["fleet"]]["weeks"], "times it met it there": judged[x["fleet"]]["days_pass"], "needed there": judged[x["fleet"]]["mark"]} if x["fleet"] in judged else {})} for x in w["rows"]],
          f"How near the mark the sizes at the edge stand: all {w['weeks']} mild weeks that were drawn to judge them in the fast model, {w['sets']['reviewer'] + w['sets']['second_reviewer']} of them in two later checks inside this project. {w['day'].capitalize()} is the hardest day of the week. `one in`: one such day in so many missed the standard. A day it missed and not for late charges is one on which a car ran out of battery. The standard asks for 95 of 100. A size right on that mark has to reach it on the first 336 weeks too, those that judge a size near the mark in the other tables.")
    write("anyhour", [{"cars": x["fleet"], "day": x["day"].capitalize(), "at once, within 30 minutes": x["within_30"], "at once, within 10 minutes": x["within_10"], "hours tested": len({y["hour"] for y in c["any_hour"]["rows"]}), "least tried": min(c["any_hour"]["tried"])} for x in (c.get("any_hour") or {}).get("least", []) if x["fleet"] <= size],
          "The emptiest cars on the road are all called home in one minute, on top of the calls of the day: the most of them with at least 95 in 100 on a charger within 30 minutes, and within 10, at the hour of the day at which that number is least (every third hour was played; 0 is fewer than the least that was tried). The fast model, 24 days for each number.")
    kinds = []
    for k, d in days.items():
        n = d["largest"] or d["holds_in_the_fast_model"]
        if n:
            kinds.append({"kind": k, "day": KIND.get(k, k), "air": d["air_c"], "largest": n, "days that met the standard": met(d, n).get("days_pass"), "of days": met(d, n).get("days"), "days in the full twin": d["days_at_largest"], "next size, fails": d["first_that_fails"],
                          "played in": "the full twin and the fast model" if d["largest"] else "the fast model only"})
    write("kinds", kinds, "The largest fleet that met the standard by season, each day of the week at least 95 times in 100, on how many of the fast model's days it did, and the next size, which did not.")
    path = os.path.join(a.sweeps, "january.json")
    cold = {k: v.get("holds") or 0 for k, v in json.load(open(path)).items()} if os.path.exists(path) else {}
    heat = lambda words: next(v for k, v in cold.items() if words in k)
    if cold and cold["base"] != days["January week"]["largest"]:
        raise SystemExit(f"the sweep `january` holds {cold['base']} cars as it is, and the table {days['January week']['largest']}")
    write("january", [{"cars": cold["base"], "with half as much heat again": heat("half as much again"), "with less heat, a warm battery and 80%": heat("all three"), "days in the full twin": days["January week"]["days_at_largest"] or 0}] if cold else [],
          "A week in January again in the fast model, 48 weeks for each size and up to 336 around the limit, and only the heat of a car or its charge changes: " + "; ".join(f"{k}, {v or 'fewer than the smallest size played'}" for k, v in cold.items()) + ".")
    write("year", [{"cars": x["fleet"], "days of 100": x["days_pct"], "January days of 100": x["months_pct"]["1"], "within 30 minutes": x["within"]} for x in c["year"]["sizes"]],
          f"{c['year']['years']} Nashville years in the fast model, {c['year']['days']} days without a break, each with its own heat, cold and rain and the riders of its day of the week: the percent of them on which a fleet of this size met the standard, and the percent of all its charges that started within 30 minutes.")
    year = next((x for x in c["year"]["sizes"] if x["fleet"] == size), None)
    write("months", [{"month": m, "cars": size, "days of 100": year["months_pct"][str(i + 1)]} for i, m in enumerate(MONTHS)] if year else [], f"The same years by month, for a fleet of {size} cars: the percent of the month's days that met the standard.")

    # one size for the whole year, which is what a contract names (Chase, 2026-12-31)
    y = c.get("all_year")
    if not y or not y.get("size"):
        raise SystemExit("capacity.json has no size for the whole year: play `year`, `year_plan` and `year_sure` first")
    miss, p = lambda x: x and x["missed"], y["plan"]
    hides = lambda x: {} if not x else {"days of 100": x["days_pct"], "January days of 100": x["january"]["days_pct"], "January days a year that miss": x["january"]["missed"], **{f"{w}s of 100": x["weekdays_pct"][w.lower()] for w in WEEK},
                                        "misses": x["misses"], "misses on cold days": x["misses_under_5"], "longest wait on a day that misses, hours": x["on_a_missed_day"] and round(x["on_a_missed_day"]["longest"] / 60, 1), "cars that run flat a year": x["flat_a_year"],
                                        "most missed days in a row": x["longest_run"], "days a year riders get under 97 in 100": x["riders_under_97_a_year"], "of them counted as met": x["of_them_held"]}
    write("contract", [{"cars": x["fleet"], "size for a contract": y["size"], "days a year that miss": miss(x["as_it_is"]), "with the plan for cold days": miss(x["with_plan"]), "with the plan and 5 more chargers": miss(x["with_plan_35"]), "with the plan and 10 more chargers": miss(x["with_plan_40"]),
                        "within 30 minutes on a day that misses": x["as_it_is"] and x["as_it_is"]["on_a_missed_day"] and round(x["as_it_is"]["on_a_missed_day"]["within"]), **hides(x["as_it_is"]), **{f"{k}, with the plan": v for k, v in hides(x["with_plan"]).items()}} for x in y["rows"]],
          f"One fleet all year, {y['years']} Nashville years of 365 days in the fast model: on how many days a year it misses the standard, as the rules are, with a plan for cold days that is {'agreed' if p['agreed'] else 'only proposed'}, and with that plan and more chargers. Beside it stands what the average of a year hides: January by itself, each day of the week by itself, the cold days, and the worst of a day that misses. On a very cold day the cars cannot give riders 97 in 100 of their hours even with a charger for each, and the day then counts as met at 97 in 100 of what they could give.")
    write("coldplan", [{"agreed": "yes" if p["agreed"] else "no", "under, F": round(p["under_c"] * 1.8 + 32), "early calls from, %": p["early_from_pct"], "charge stops at, %": p["charge_to_pct"], "days a year in force": round(p["days_a_year"]), "early calls begin": "the evening before", "freezing days a year": round(y["days_a_year_under"]["0"]), "years": y["years"]}],
          "The plan for cold days: below which average of the day it is in force, from which battery a car may be called early, where a charge stops, and on how many days of an average Nashville year that is. The early calls begin twelve hours before such a day, at 6 PM.")
    write("contractsure", [{"cars": x["fleet"], "with the plan": "yes" if x["way"].startswith("with") else "no", "middle case": x["middle"], "one case in ten over": x["one_in_ten_over"], "most": x["most"], "cases": y["sure"]["sets"], "cases that meet the standard on 95 of 100 days": x["holds_95_of_100"]} for x in y["sure"]["rows"]],
          "Days a year that miss the standard when every uncertain input is off at the same time, as the rules are and with the plan for cold days, and in how many of these cases the fleet still meets the standard on 95 of 100 days of the year.")
    f = y.get("twin")
    write("freezing", [{"rules": w, "cars": f[k]["fleet"], "charges": f[k]["charges"], "within 30 minutes": f[k]["within"], "average wait": f[k]["avg"], "longest wait": round(f[k]["longest"]), "visits a car": f[k]["visits"], "riders, 8 AM to 10 PM, of 100": next((x["riders_day"] for x in c.get("other_air", []) if x["run"] == f[k]["run"]), None), "run": f[k]["run"][:8]} for k, w in (("as_it_is", "as the rules are"), ("with_plan", "with the plan for cold days"))] if f else [],
          "One freezing Saturday in the full twin, the same cars and the same weather, without and with the plan for cold days.")
    g = y.get("personal")
    write("personal", [{"personal cars": round(x["cars"]), "robotaxis": g["fleet"], "days a year that miss": x["missed"], "charges a night": int(x["charges_a_night"] + 0.5), "charged the same night, of 100": x["same_night_pct"], "robotaxis in another lot at night": x.get("parked_away"), "at most": x.get("parked_away_most"), "without personal cars": (y.get("parking") or {}).get("most_a_night"), "without personal cars, at most": (y.get("parking") or {}).get("most"), "places": (y.get("parking") or {}).get("places")} for x in g["rows"]] if g else [],
          "Personal cars that live at the depot beside the robotaxis, each with its own parking place and a charge at night on a charger that no robotaxi needs: the days a year on which the robotaxis miss the standard, with the plan for cold days, and how many robotaxis find no place at the depot at night and stand in another lot, on an average night and at most.")

    # the hardest day of the week that the full twin played at this size: the one with the longest average wait, all runs of that day together
    mean = lambda xs, f: sum(f(x) for x in xs) / len(xs)
    played = [x for x in mild["levels"] if not x["arm"] and x["fleet"] == size]
    if any(x["fails_on"] for x in played):
        raise SystemExit("the page says that each full day in the usual air met the standard")
    every_day = played + [x for x in c.get("other_air", []) if x["fleet"] == size and not x["arm"]]          # and the days in air far from the usual: they count for no size, and a depot needs its power and its places on them too
    by_day = {w: [x for x in played if x["day"] == w] for w in WEEK}
    said = max((w for w in WEEK if by_day[w]), key=lambda w: mean(by_day[w], lambda x: x["charge"]["avg"]))
    top = by_day[said]
    n, runs = len(top), ", ".join(x["run"][:8] for x in top)
    write("hours", [{"part": w, "share of the day": round(mean(top, lambda x: x["hours"][k]), 1), "minutes a day": round(mean(top, lambda x: x["hours"][k]) * 14.4)} for k, w in PART],
          f"Where the 24 hours of an average car go, at {size} cars on a {said}. Mean of {n} simulated day(s) in the full twin: {runs}.")
    jobs = sum(x["charge"]["n"] for x in top)
    calls = [x["called_to_charge"] for x in played if x.get("called_to_charge")]
    trips = lambda k: [x["why"][k] for x in played if k in x["why"]]                 # trips home for a charge alone: at 15%, and early
    count = lambda k: sum(w["visits"] for w in trips(k))
    at = lambda k: round(sum(w["battery_at_call"] * w["visits"] for w in trips(k)) / count(k), 1) if count(k) else None
    early, near = count("ahead_of_rush"), count("low_soc_reserve")
    usual = [x for x in mild["levels"] if not x["arm"]]          # every mild day of the full twin under this page's own rule, whatever its size
    late = lambda k: sum(round(x[k]["n"] * (1 - x[k]["within"] / 100)) for x in played)          # jobs of all these days that waited over 30 minutes
    named = [f"{len(by_day[w])} {w}{'s' if len(by_day[w]) > 1 else ''}" for w in WEEK if by_day[w]]
    names = " and ".join([", ".join(named[:-1]), named[-1]] if len(named) > 1 else named)
    drive = json.load(open(os.path.join(os.path.dirname(os.path.abspath(a.capacity)), "input_sheet.json")))["minutes_from_the_call_to_the_gate"]          # measured on the days of the full twin
    without = round(c["site"]["places"] / (1 - c["site"]["riders_least_pct"] / 100) / 5) * 5          # cars that the depot could keep with no parking elsewhere: the quietest hour of a midweek night
    write("headline", [{"cars": size, "size to plan with": plan, "size to promise": promise, "day": said, "chargers": c["site"]["posts"], "cars a charger": round(size / c["site"]["posts"], 1), "average wait": round(sum(x["charge"]["avg"] * x["charge"]["n"] for x in top) / jobs, 1),
                        "longest wait": max(x["charge"]["max"] for x in top), "within 30 minutes": round(sum(x["charge"]["within"] * x["charge"]["n"] for x in top) / jobs, 1), "charges a day": round(mean(top, lambda x: x["charges"])),
                        "washes a day": round(mean(top, lambda x: x["washes"])), "visits a day": round(mean(top, lambda x: x["visits"])), "available": round(mean(top, lambda x: x["hours"]["out"] + x["hours"]["ready"]), 1),
                        "chargers in use": round(mean(top, lambda x: x["posts_charging"]), 1), "energy a day": round(mean(top, lambda x: x["mwh_a_day"]), 1), "highest power": round(max(x["peak_kw"] for x in every_day) / 1000, 1),
                        "rider hours met": round(mean(top, lambda x: x["rider_hours_met"]), 1), "of all riders, least": int(min(x["all_riders_met"] for x in every_day)), "of all riders, most": round(max(x["all_riders_met"] for x in every_day)), "ready after the gate": round(mean(top, lambda x: x["gate_to_ready"])), "minutes to drive home": round(drive["mean"]), "minutes to drive home, 95 of 100": round(drive["p95"]), "minutes on a charger": round(mean(top, lambda x: x["posts_charging"] * 1440 / x["charges"])), "most inside in an hour": round(max(x["gate_hour"]["both"] for x in every_day)), "runs": runs, "days played": len(every_day), "days in the usual air": len(played),
                        "days of the fast model": here.get("days"), "of them met the standard": here.get("days_pass"), "average wait, fast model": here.get("avg"), "longest wait of any day, fast model": here.get("longest_any_day"), "within 30 minutes, fast model": here.get("within"), "charges a day, fast model": here.get("charges"),
                        "chargers in use, fast model": here.get("posts_charging"), "visits a car a day, fast model": here.get("visits_a_car"), "miles a car a day, fast model": here.get("miles_a_car"), "weeks of the fast model": here["week"]["monday"]["days"],
                        "called early, of 100": round(100 * early / (early + near)) if early + near else None, "called early over a week, of 100": (c.get("early_calls") or {}).get("week_pct"),
                        "days played, by name": names, "days of this name": n, "longest charge wait of all days": max(x["charge"]["max"] for x in played), "charges over 30 minutes": late("charge"), "washes over 30 minutes": late("wash"), "longest wash wait": max(x["wash"]["max"] for x in played),
                        "bay jobs over 30 minutes": sum(x["bay_late"] for x in played), "bay jobs": sum(x["bay_came"]["n"] for x in played), "bay jobs of all mild days": sum(x["bay_came"]["n"] for x in usual), "of them over 30 minutes": sum(x["bay_late"] for x in usual), "mild days": len(usual), "longest bay wait": max(x["bay_came"]["max"] for x in played), "battery at an early call": at("ahead_of_rush"), "battery at the other calls": at("low_soc_reserve"), "fleet without other parking": without,
                        "battery at the call, middle": round(sum(x["median"] * x["n"] for x in calls) / sum(x["n"] for x in calls), 1) if calls else None, "battery at the call, most": max(x["most"] for x in calls) if calls else None,
                        "called over 20% battery, of 100": round(sum(x["over_20_pct"] * x["n"] for x in calls) / sum(x["n"] for x in calls), 1) if calls else None}],
          f"The largest fleet that met the standard in a mild week, each day of the week at least 95 times in 100, and what the depot did on a {said} with it, in the full twin (runs {runs}). The highest power and the busiest hour at the gate are of all {len(every_day)} days played with it, also the one that missed the standard. The waits and the calls are of the {len(played)} days in the usual air of the season. The jobs for a service bay are those that come by themselves, not the planned upkeep. The fast model's figures are the average day of {here['week']['monday']['days']} weeks.")
    nights = y["parking"]["by_fleet"][str(size)]
    write("needs", [
        {"what": "Places to park away from the depot, at night", "value": max(round(max(x["rest_night"] for x in every_day)), nights["most"]), "average": nights["most_a_night"], "unit": "cars", "note": f"The depot has places for {c['site']['places']} cars. At 3 AM riders need few cars, so the rest park elsewhere: {nights['most_a_night']} on an average night, and this many at most."},
        {"what": "Places to park away from the depot, by day", "value": round(max(x["rest_day"] for x in every_day)), "unit": "cars", "note": "The most at one time between the busy hours."},
        {"what": "People on duty at every hour", "value": PEOPLE, "unit": "people", "note": f"An assumption, not a result: 10 general technicians, 3 service technicians and 2 at the wash. At every hour of the week that is about {round(PEOPLE * 168 / 40)} full-time jobs of 40 hours."},
        {"what": "Power for the chargers in the highest quarter hour", "value": round(max(x["peak_kw"] for x in every_day) / 1000, 1), "unit": "MW", "note": "The chargers alone, as the simulation counts them. A depot of this size needs a utility service for it."},
        {"what": "Cars through the gate, in or out, in the busiest hour", "value": round(max(x["gate_hour"]["both"] for x in every_day)), "unit": "cars", "note": "The twin has no line at the gate itself."}],
        f"What a depot needs around it for {size} cars: the most of the {len(every_day)} days that the full twin played with them, and for the parking at night the most of {y['parking']['nights']} nights of the fast model. The people are an assumption.")
    once = c.get("at_once") or {"rows": [], "most": [], "days": 0}
    write("surge", [{"cars": m["fleet"], **{f"{x['cars']} at once": x["within"] for x in once["rows"] if x["fleet"] == m["fleet"]}, "most at once": m["cars"], "days": once["days"]} for m in once["most"]],
          f"Many cars at once: at 5 PM on a mild weekday the emptiest cars on the road are all called home in one minute. Of 100 such cars, how many had a charger within 30 minutes, by the size of the fleet, and the most at once with at least 95 of 100. The fast model, {once['days']} days for each number.")
    clock = lambda t: datetime.fromisoformat(t).astimezone(ZoneInfo("America/Chicago")).strftime("%-I:%M %p")
    def last(rows):      # the days under the newest rules, and of them the largest fleet: an older day says nothing about this page
        new = [x for x in rows or [] if x["rules"] == max(y["rules"] or 0 for y in rows)]
        return [x for x in new if x["fleet"] == max(y["fleet"] for y in new)]
    write("outage", [{"cars": o["fleet"], "day": o["day"], "chargers stopped": o["posts_stopped"], "from": clock(o["from"]), "to": clock(o["to"]), "within 30 minutes": o["with"]["within"], "within 30 minutes without it": o["without"]["within"], "longest": o["with"]["max"], "longest without it": o["without"]["max"],
                      "rider hours met": o["with"]["rider_hours_met"], "run": o["run"][:8]} for o in last(c.get("outage"))],
          "One simulated day in the full twin with a transformer that failed, and the same day without the failure.")
    write("crowd", [{"cars": s["cars"], "fleet": s["fleet"], "average": s["avg"], "longest": s["max"], "within 30 minutes": s["within"], "minutes until no car waits over 30": s["clear_min"], "run": s["run"][:8]} for s in last(c.get("surge"))],
          "Many cars at once in the full twin, with the largest fleet that it played this with (`fleet`): at 5 PM on a Wednesday the emptiest cars on the road are all called home in one minute.")
    write("broken", [{"failure": b["what"], "cars": x["fleet"], "within 30 minutes": x["within"], "average": x["avg"], "longest": x["max"], "days that met the standard": x["days_pass"], "of days": b["days"], "largest that holds": b["holds"] or None}
                     for b in c.get("when_broken", []) for x in b["rows"]],
          "A mild day with a failure at 5 PM, by fleet size, in the fast model (a transformer is 5 chargers there, for 4 hours): how many in 100 of the day's charges started within 30 minutes, and on how many days the standard still held.")
    rows = []
    for x in mild["levels"]:
        if x["arm"] in RULE and (x["arm"] or any(y["arm"] in RULE and y["arm"] and (y["fleet"], y["day"], y["seed"]) == (x["fleet"], x["day"], x["seed"]) for y in mild["levels"])):
            rows.append({"rule": RULE[x["arm"]], "planner": "yes" if not x["arm"] else "no", "cars": x["fleet"], "day": x["day"], "average": x["charge"]["avg"], "longest": x["charge"]["max"], "within 30 minutes": x["charge"]["within"], "meets the standard": "yes" if x["pass"] else "no", "run": x["run"][:8]})
    # what the answer would be if one input is wrong: the fast model, 48 weeks a size around the limit, and 144 or 336 where the 48 leave it open
    found = {}
    for g in ("inputs", "miles", "mix", "target"):
        path = os.path.join(a.sweeps, g + ".json")
        found[g] = json.load(open(path)) if os.path.exists(path) else {}
    found["kind"] = {x["what"]: {"holds": x["largest"]} for x in (c.get("easy") or {}).get("rows", [])}
    got = lambda g, arm: found[g].get(arm, {}).get("holds")
    base_size = got("inputs", "base")
    ruled = next((x["largest"] for x in c.get("planning", {}).get("steps", []) if "the rule of this table" in x["what"]), None)
    for part, n_ in (("the chart of the calls", ruled), ("the chart of other inputs", base_size)):
        if n_ and n_ != size:
            raise SystemExit(f"{part} stands on {n_} cars and the page on {size}: one sweep contradicts another. Play the sizes at the edge over more weeks first.")
    why = next(x for x in next(d for d in c["days"] if d["kind"] == "mild week")["chance"] if x["fleet"] == size)["why"]
    every = str(round(size / sum(why.get(k, [0])[0] for k in ("sensor clean", "sensor clean, before a rush"))))
    out = [{"input": what, "in these days": used.replace("{days}", every), "if it is": other, "cars": got(g, arm), "against": base_size, "difference": got(g, arm) - base_size} for what, used, other, g, arm in RANGE if got(g, arm) and base_size]
    write("range", sorted(out, key=lambda r: r["cars"]), "The largest fleet for a mild week if one input is different, all others as they are. The fast model, 48 weeks or more for each size around the limit. Steps of 25 cars.")
    dirt, codes = {x["what"]: x for x in c["sensors"]["rows"]}, {x["what"]: x for x in c["codes"]["rows"]}
    find = lambda d, words: next(x for k, x in d.items() if words in k)
    shift = next(v for k, v in bay_marks(os.path.join(a.sweeps, "bays_alone.txt"), {}).items() if "technicians only from 6 AM" in k) or 0          # under zero: late at that size already
    alone = sorted(v["holds"] for k, v in found["mix"].items() if k in ("all Ojai", "all Model Y", "all Zoox") or k.startswith("all Cybercab"))          # each of them the whole fleet
    write("conditions", [{"condition": what, "cars": n, "fewer than": less} for what, n, less in (
            ("every car is one model of the mix, with 85 kWh and at up to 104 kW on a charger", got("mix", "all I-PACE"), None),
            ("half of the cars are that model, and half are one with 93 kWh and up to 200 kW", got("mix", "half Ojai, half I-PACE (Waymo)"), None),
            ("every car is one other model of the mix: the least of the four that were played", alone[0], None),
            ("every car is one other model of the mix: the most of the four that were played", alone[-1], None),
            ("rain sends cars home for a sensor clean, by the twin's own rule", find(dirt, "twin's own rule")["largest"], (find(dirt, "twin's own rule")["next"] or {}).get("fleet")),
            ("rain does it by a tenth of that rule", find(dirt, "by a tenth")["largest"], (find(dirt, "by a tenth")["next"] or {}).get("fleet")),
            ("dirty sensors wait until the chargers have room, as in the software until January 1, 2027", find(dirt, "OTTO-Q did until")["largest"], (find(dirt, "OTTO-Q did until")["next"] or {}).get("fleet")),
            ("a fault takes a service bay only if it needs hands on the car, as in these days", find(codes, "only the faults that need hands")["two_bays"], None),
            ("every fault takes a service bay", find(codes, "every fault takes a bay")["two_bays"], None),
            ("every code takes a service bay, the messages too", find(codes, "every code does")["two_bays"], None),
            ("technicians work from 6 AM to 10 PM only", max(shift, 0) or None, -min(shift, 0) or None))],
          "Cars and rules of these days that change the number most if a real fleet has other ones. The first seven are the largest fleet for a mild week in the fast model, 48 weeks or more for each size around the limit. The last four are the fleet at which 5 in 100 jobs for the 2 service bays wait over 30 minutes, a calculation of " + f"{c['bays']['days']:,}" + " days. `fewer than` is the size that did not hold where no size that was played held.")
    r, bays = c.get("range"), os.path.join(a.sweeps, "bays_alone.txt")
    twice = next((v for k, v in bay_marks(bays, {}).items() if "repairs twice as often" in k and (v or 0) > 0), None) if os.path.exists(bays) else None
    easy = {x["what"]: x["largest"] for x in (c.get("easy") or {}).get("rows", [])}
    kind_of = lambda words: next((v for k, v in easy.items() if k.startswith(words)), None)
    back = next((x for x in (c.get("easy") or {}).get("rows", []) if x["what"].startswith("a car drives to the riders first")), {"sizes": []})["sizes"]; most_back = next((x for x in back[::-1] if x["pass"]), None)
    sure_back = max((x["fleet"] for x in back if x["pass"] and x["weakest"][1] > math.ceil(0.95 * x["weeks"])), default=None)          # a size that stands right on the mark is not a size to name alone
    write("overall", [{"sets": r["sets"], "between": r["between"], "with the drive back": kind_of("a car drives to the riders first"), "with the drive back, clear of the mark": sure_back, **({"with the drive back, weakest day": most_back["weakest"][0].capitalize(), "times it met the standard": most_back["weakest"][1], "weeks": most_back["weeks"]} if most_back else {}), "a due wash calls the car": kind_of("a wash that falls due calls the car home at that minute"), "a due wash calls the car, planned ahead": kind_of("a wash that falls due calls the car home, and"), "low": r["low"], "middle": r["middle"], "high": r["high"], "least": r["least"], "most": r["most"], "inputs": len(r["inputs"]), "service bays, twice the repairs": twice}] if r else [],
          "The largest fleet for a mild week when these inputs, which nobody has measured for this depot, are off at the same time. The mix of cars, the charge target, the cold and the early calls stay as they are. Each set draws every input between a low and a high end. `between` of the sets give `low` to `high`. The sets leave out the drive back to the riders and a wash that calls a car home: the most with each of these, by itself, is beside them (144 weeks for each size). These sizes count the chargers and the wash bays. The last field is the fleet at which 5 in 100 jobs for the 2 service bays wait over 30 minutes when repairs come twice as often.")
    write("held", [{"cars": x["fleet"], "cases": x["cases"], "of": r["sets"]} for x in r["held"]] if r else [],
          f"Of {r['sets'] if r else 0} cases, each with {len(r['inputs']) if r else 0} inputs off at the same time, in how many each fleet meets the standard in a mild week, each day of the week at least 95 times in 100. The size to plan with holds in at least half of them and the size to promise in at least 9 of 10. The fast model, {r['weeks'] if r else 0} weeks a size, the chargers and the wash bays only.")
    many = {(x["fleet"], x["way"]): x["week"] for x in json.load(open(os.path.join(a.sweeps, "unplanned.json")))["rows"]}          # one day says little about a size
    for r in rows:
        w = (many.get((r["cars"], "planner" if r["planner"] == "yes" else "never early")) or {}).get(r["day"].lower()) if r["rule"] in (RULE[""], next(v for k, v in RULE.items() if k.startswith("no planner"))) else None
        r.update({"weeks of the fast model": w["days"], "such days that met it there": w["days_hold"]} if w else {})
    write("planner", sorted(rows, key=lambda r: (r["cars"], r["day"], r["planner"] != "yes", r["rule"])), "The same depot, cars and day under other rules for calling a car home. One simulated day a row, in the full twin. Beside it stands on how many of such days of many weeks the same fleet met the standard under the same rule, in the fast model.")
    write("calls", [{"step": i + 1, "how a car is called home": x["what"].replace(": the rule of this table", ""), "rule of this page": "yes" if "the rule of this table" in x["what"] else "no", "cars": x["largest"], "days that met the standard": x["days_pass"], "of days": x["days"], "next size, fails": x["next"] and x["next"]["fleet"],
                     "days the next size met it": x["next"] and x["next"]["days_pass"], "days of the next size": x["next"] and x["next"]["days"]} for i, x in enumerate(c.get("planning", {}).get("steps", [])) if x["largest"]],
          "The largest fleet that met the standard in a mild week, each day of the week at least 95 times in 100, by the way a car is called home. The depot, the cars and the riders are the same. The fast model, 48 weeks or more for each size around the limit.")
    r = c.get("limit")
    write("limit", [{"called early at most at": x["at_most"], "and": x["also"] or ("" if x["at_most"] else "without a plan, each car at 15%"), "cars": x["fleet"], "meets the standard": "yes" if x["pass"] else "no", "days of 100": x["days_pass_pct"], "weakest day": x["weakest"][0].capitalize(), "times it met the standard": x["weakest"][1], "of": x["weeks"], "visits a car a day": x["visits"],
                     "average": x["avg"]} for x in r["rows"]] if r else [],
          "The sizes at the edge again, and only the rule changes by which the planner may call a car home before its battery is at 15% (0 is never). The fast model, 48 mild weeks a line, and 144 or 336 where that does not settle it.")
    chosen = (c.get("returns") or {}).get("rows") or []          # each owner may name another percentage
    if not chosen:
        raise SystemExit("no table of the return percentages: play sweep.py returns first")
    window = lambda x: "Near 10%, or early at 20% at most" if x["latest"] == 10 else f"At exactly {x['latest']}%, never earlier for a charge" if x["latest"] == x["earliest"] else f"Between {x['latest']} and {x['earliest']}%" + (", but at the lower one a car works on until its charger is about to open" if x["also"] else "")
    near_it = {}          # sizes that an exact percentage just misses in a mild week: of 100 Saturdays, from the first size that fails up to the page's own
    for x in json.load(open(os.path.join(a.sweeps, "returns.json")))["rows"]:
        if x["season"] == "mild" and x["latest"] == x["earliest"] and not x["holds"] and x["fleet"] < size:
            near_it.setdefault(x["latest"], {})[x["fleet"]] = 100 * x["week"]["saturday"]["days_hold"] / x["week"]["saturday"]["days"]
    just = lambda x: near_it.get(x["latest"]) if x["latest"] == x["earliest"] and min((near_it.get(x["latest"]) or {0: 0}).values()) > 90 else None
    write("returns", [{"a car comes home for a charge": window(x), **({"misses by a little from": min(just(x)), "to": max(just(x)), "Saturdays of 100, least": round(min(just(x).values())), "Saturdays of 100, most": round(max(just(x).values()))} if just(x) else {}), "at the latest": x["latest"], "from": x["earliest"], "works on": "yes" if x["also"] else "no", "rule of this page": "yes" if x["rule"] else "no",
                       **{f"cars, {k}": v["largest"] for k, v in x["seasons"].items()}, "visits a car a day": x["seasons"][MILD]["visits"], "hours of work a car": x["seasons"][MILD]["work_hours_a_car"], "average wait": x["seasons"][MILD]["avg"]} for x in chosen],
          "What another return percentage costs: the largest fleet that met the standard, each day of the week at least 95 times in 100, if every car came home for a charge in this window of battery. OTTO-Q picks the minute from the upper end down, and calls the car at once at the lower end. An owner who names one number gets exactly that number, and OTTO-Q then cannot bring the car home before a rush. The owner of a car decides. The fast model, 48 weeks or more for each size around the limit. The visits, the hours of work and the wait are those of a mild week.")
    sat = {x["fleet"]: x for x in c["bays"]["saturday"]["sizes"]}
    if size not in sat:
        raise SystemExit(f"the calculation of the bays on a Saturday alone has no line for {size} cars")
    write("bays", [{"cars": b["fleet"], "over 30 minutes": b["late_pct"], "jobs a day": b["jobs_a_day"], "days": c["bays"]["days"], **({"over 30 minutes on a Saturday": sat[b["fleet"]]["late_pct"], "jobs on a Saturday": sat[b["fleet"]]["jobs_a_day"], "limit on a Saturday": c["bays"]["saturday"]["largest"]} if b["fleet"] in sat else {})} for b in c["bays"]["sizes"] if b["jobs_a_day"]], f"The 2 service bays alone, a calculation of {c['bays']['days']:,} days for each size: of the jobs that come by themselves, the share that waits over 30 minutes, on the average day of the week and on a Saturday alone, which has more jobs.")
    pairs = c.get("both") or []
    agree = lambda x: x["full"]["pass"] == (2 * x["fast"]["passes"] >= x["fast"]["plays"])          # half of its plays counts as a pass of the fast model, as in README.md
    same, ours = sum(map(agree, pairs)), [x for x in pairs if x["rules"] == max(y["rules"] for y in pairs)]          # ours: the days under the rules of this page
    write("twins", [{"days": len(pairs), "same verdict": same, "days by these rules": len(ours), "same verdict by these rules": sum(map(agree, ours)), "failed in the full twin only": sum(not x["full"]["pass"] and not agree(x) for x in pairs), "failed in the full twin": sum(not x["full"]["pass"] for x in pairs), "of them failed in both": sum(not x["full"]["pass"] and agree(x) for x in pairs), "failed in the full twin by these rules": sum(not x["full"]["pass"] for x in ours)}] if pairs else [],
          "The same days in both programs, each from the same start: on how many the two gave the same verdict, pass or fail. The fast model plays each day 16 times with other chances, and passes it when at least half of them do. `by these rules`: the days under the rules of this page, the others are older ones.")
    write("assumptions", [{"no": i + 1, "assumption": FAHRENHEIT(s)} for i, s in enumerate(c["assumes"])], "What every simulated day stands on.")
    write("outside", OUTSIDE, "Figures that others have published, for scale. Each has its address and the day it was read.")


if __name__ == "__main__":
    main()

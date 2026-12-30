#!/usr/bin/env python3
"""Sweep the fast model over fleets, kinds of day, inputs and policies, many days a size, and find the largest fleet that holds.

The pass line is Chase's: no charge or service waits longer than 30 minutes. A simulated day passes when at least 95 of 100 charges and 95 of 100 washes
start within 30 minutes of asking, no car is left waiting at its end, and riders get at least 97% of the car-hours they ask for from 8 AM to 10 PM
(score_day.py's rule). A size holds when at least 95 in 100 of its days pass, 23 of 24 or 46 of 48, and every smaller size does too. (Before rules 6 the
average of 12 days was judged, and a size could hold that failed one day in three.) Beside it stands the stricter size: the largest fleet at which fewer than
one car a day waits longer than 30 minutes for a post or a wash.
The two service bays are not judged here: they have about 15 jobs a day, which 24 days cannot judge. bays_alone.c does, over 2,000 days.

Usage: python3 sweep.py <name> [name ...]    a group of ARMS, 24 days a size around the limit; "all" for every group      writes sweeps/<name>.json
       python3 sweep.py chance               each kind of day, 48 days a size, none of them a day the rules were chosen on    writes sweeps/chance.json
       python3 sweep.py year                 the 365 days of a Nashville year, and the largest fleet each of them takes       writes sweeps/year.json
       python3 sweep.py year_measured_heat   the same days, with the cabin's heat as measured on two standing cars            writes sweeps/year_measured_heat.json
       python3 sweep.py surge                10 to 80 cars called home in the same minute, and an evening without a transformer, by fleet size    writes sweeps/surge.json
"""
import json
import math
import os
import random
import sys
from concurrent.futures import ThreadPoolExecutor

import fast_model as f

SEEDS = range(1, 25)            # the settings of the planner were chosen on these days
FRESH = range(25, 73)           # ... and not on these
MEANS = ("visits_a_car", "wait_mean", "wait_p95", "wait_max", "within_30_pct", "within_10_pct", "wash_wait_mean", "wash_within_30_pct", "bay_jobs", "bay_within_30_pct", "every_wait_within_30_pct", "gate_to_ready_mean",
         "gate_to_ready_p95", "ready_to_leaving_mean", "posts_charging", "posts_held", "riders_served_pct", "riders_served_8am_10pm_pct",
         "miles_a_car", "kwh_a_car", "waiting_pct", "most_inside", "charged_to_mean", "charges", "never_plugged", "hours_working_a_car", "line_max", "lowest_battery_at_gate")


def passes(x: dict) -> bool:
    """One day."""
    return bool(min(x["within_30_pct"], x["wash_within_30_pct"]) >= 95 and x["riders_served_8am_10pm_pct"] >= 97 and x["never_plugged"] < 0.5)


def over_30(x: dict) -> float:
    return x["charges"] * (100 - x["within_30_pct"]) / 100 + x["wash_jobs"] * (100 - x["wash_within_30_pct"]) / 100


def together(xs: list[dict]) -> dict:
    """The days of one size."""
    y = {"fleet": xs[0]["fleet"], "days": len(xs), "days_pass": sum(map(passes, xs))}
    y["pass"] = y["days_pass"] >= 0.95 * len(xs)
    y["worst_day_within_30_pct"] = min(min(x["within_30_pct"], x["wash_within_30_pct"]) for x in xs)
    y["cars_over_30_a_day"] = round(sum(map(over_30, xs)) / len(xs), 2)
    y["days_nobody_over_30"] = sum(max(x["wait_max"], x["wash_wait_max"]) <= 30 for x in xs)
    y["longest_any_day"] = max(max(x["wait_max"], x["wash_wait_max"]) for x in xs)
    y.update({k: round(sum(x[k] for x in xs) / len(xs), 2) for k in MEANS})
    y["lowest_battery_any_day"] = min(x["lowest_battery_at_gate"] for x in xs)
    why: dict = {}
    for x in xs:
        for k, (c, soc) in x["why"].items():
            a = why.setdefault(k, [0, 0.0]); a[0] += c; a[1] += c * soc
    y["why"] = {k: [round(c / len(xs), 1), round(s / c, 1)] for k, (c, s) in sorted(why.items(), key=lambda kv: -kv[1][0])}
    y["arrivals_by_hour"] = [round(sum(c) / len(xs), 1) for c in zip(*(x["arrivals_by_hour"] for x in xs))]
    return y


def play(kw: dict, fleets, seeds, pool) -> list[dict]:
    res = list(pool.map(lambda j: f.run(f.Rules(fleet=j[0], seed=j[1], **kw)), [(n, s) for n in fleets for s in seeds]))
    return [together(res[i: i + len(seeds)]) for i in range(0, len(res), len(seeds))]


def holds(rows: list[dict]) -> int:
    """The largest fleet that passes, with every smaller one passing too."""
    best = 0
    for x in sorted(rows, key=lambda x: x["fleet"]):
        if not x["pass"]:
            break
        best = x["fleet"]
    return best


def under_one(rows: list[dict]) -> int:
    """The largest fleet that passes and leaves fewer than one car a day over 30 minutes for a post or a wash, with every smaller one the same."""
    return holds([dict(x, **{"pass": x["pass"] and x["cars_over_30_a_day"] < 1}) for x in rows])


def sweep(kw: dict, pool) -> list[dict]:
    """Every 100 cars with 4 days until one size fails badly or two in a row fail; then every 25 cars around the limit with 24 days, down until one holds."""
    rows, failed = {}, 0
    for n in range(100, 1301, 100):
        x = rows[n] = play(kw, [n], SEEDS[:4], pool)[0]
        failed = 0 if x["pass"] else failed + 1
        if failed == 2 or (failed and x["within_30_pct"] < 60):
            break
    top = holds(rows.values()) + 50
    rows[top] = play(kw, [top], SEEDS[:4], pool)[0]
    n = holds(rows.values()) + 25
    while n >= 25:                                      # up while it holds, then down until it does
        x = rows[n] = play(kw, [n], SEEDS, pool)[0]
        if x["pass"] and rows.get(n + 25, {}).get("days") == len(SEEDS):
            break
        n += 25 if x["pass"] else -25
        while rows.get(n, {}).get("days") == len(SEEDS) and n >= 25 and not rows[n]["pass"]:
            n -= 25
        if rows.get(n, {}).get("days") == len(SEEDS):
            break
    return sorted(rows.values(), key=lambda x: x["fleet"])


AHEAD = dict(look_ahead_h=24.0, ahead_max_battery=35.0)
STRICT = dict(night_surplus=False, timer_h=0.0)
JANUARY = dict(air_mean=4.2, plan_burn_kw=11.0)
# the measured day: average January and July weather in Nashville (NOAA normals 1991-2020), the lab's September day for "mild". Riders by day of the week: Chicago, September 2024 (p4_road.sql, demand_*.sql)
DAYS = {
    "mild weekday": dict(), "mild Friday": dict(demand="friday"), "mild Saturday": dict(demand="saturday"), "mild Sunday": dict(demand="sunday"),
    "July weekday": dict(air_mean=27.1), "January weekday": JANUARY, "January Saturday": dict(JANUARY, demand="saturday"),
    "heat wave, 32 C": dict(air_mean=32.0), "cold snap, -5 C": dict(air_mean=-5.0, plan_burn_kw=13.0, weather=1.4),
}
FIVE = {k: DAYS[k] for k in ("mild weekday", "mild Saturday", "July weekday", "January weekday", "January Saturday")}
COLD = {k: DAYS[k] for k in ("January weekday", "January Saturday", "cold snap, -5 C")}
ARMS = {
    "days_strict": {k: dict(v, **STRICT) for k, v in FIVE.items()},                        # called for battery only, near 10%
    "days_checkin": {k: dict(v) for k, v in FIVE.items()},                                 # + the daily check-in and cars no rider needs at night
    "days_100_cap20": {k: dict(v, **AHEAD) | dict(ahead_max_battery=20.0) for k, v in FIVE.items()},   # + the look-ahead, for cars at or under 20% only
    "days_90": {k: dict(v, target=90.0, **AHEAD) for k, v in FIVE.items()},
    "days_80": {k: dict(v, target=80.0, **AHEAD) for k, v in FIVE.items()},
    "days_100_engine_heat": {k: dict(v, cooled_pack=False, **AHEAD) for k, v in FIVE.items() if "Saturday" not in k},     # the twin's present battery, which warm air slows
    "days_100_warm": {k: dict(v, warm_battery=True, **AHEAD) for k, v in COLD.items()},   # a car warms its battery on the way home
    "policy": {                                                                             # what each behaviour of the planner is worth, on the mild day
        "1 as OTTO-Q calls today: at 10%, and night waves": dict(timing_appointment=False, own_drive=False, call_at=10.0),
        "1b ... without the night waves": dict(timing_appointment=False, own_drive=False, call_at=10.0, night_surplus=False),
        "1c for the battery only, near 10%, and nobody looks at the posts": dict(STRICT, timing_appointment=False),
        "2 for the battery only, near 10%, by appointment": dict(STRICT),
        "3 ... + cars no rider needs at night": dict(timer_h=0.0),
        "4 ... + daily check-in": dict(),
        "5 ... + called early before the posts fill, at or under 20% battery": dict(AHEAD, ahead_max_battery=20.0),
        "6 ... at or under 35% (the lab's rule)": dict(AHEAD),
        "7 ... at or under 50%": dict(AHEAD, ahead_max_battery=50.0),
        "8 as 6, cars called to the minute, a rush started half an hour ahead": dict(AHEAD, early_min=0.0, ahead_slack_min=30.0),
        "9 as 6, cars 5 minutes early, a rush started half an hour ahead (rules 5)": dict(AHEAD, early_min=5.0, ahead_slack_min=30.0),
        "10 as 6, no daily check-in": dict(AHEAD, timer_h=0.0),
    },
    "miles": {f"{m} miles a day": dict(AHEAD, miles_a_day=float(m)) for m in (100, 125, 157, 172, 208)},
    "inputs": {k: dict(v, **AHEAD) for k, v in {
        "base": dict(), "10 min of post change-over, not 5.7": dict(before_charge=5.0, after_charge=5.0, plan_before=5.0, plan_after=5.0),
        "3 posts down, not 1.4": dict(posts_down=3.0), "no post ever down": dict(posts_down=0.0), "a post's repair takes 6 hours, not 1.8": dict(repair_h=6.0),
        "first come, first served": dict(wait_floor_min=0.0), "28 posts": dict(posts=28), "40 posts": dict(posts=40),
        "no car late on its way home": dict(late_trips=0.0), "30 drives home in 100 late, not 18": dict(late_trips=0.30),
        "computer 0.7 kW, not 1.0": dict(accessory_kw=0.7), "computer 1.5 kW": dict(accessory_kw=1.5, plan_burn_kw=7.0), "computer 2 kW": dict(accessory_kw=2.0, plan_burn_kw=7.5),
        "parked car 1.0 kW, not 0.5": dict(standby_kw=1.0), "parked car 1.5 kW": dict(standby_kw=1.5),
        "0.31 kWh a mile to move, not 0.28": dict(kwh_mile=0.31), "0.35 kWh a mile": dict(kwh_mile=0.35),
        "riders ask for 80% of the fleet at the peak, not 90%": dict(peak=0.80), "100% at the peak": dict(peak=1.0),
        "home within 10 km, not 5": dict(home_radius_km=10.0),
        "wash every day, not every third": dict(wash_every_days=1.0), "10 min a wash, not 6.5": dict(wash_min=10.0), "no parking limit": dict(yard_legal=False),
        "rider reports 10% a day, not 3": dict(flag_trips=0.10), "twice the repairs": dict(fault_trips=0.0164, code_trips=0.0218, bay_a_day=0.0487),
        "called at 12% plus its drive home, not 8.5%": dict(call_at=12.0), "at 20%": dict(call_at=20.0)}.items()},
    "mix": {k: dict(v, **AHEAD) for k, v in {
        "half Ojai, half I-PACE (Waymo)": dict(mix="waymo"), "all I-PACE": dict(mix="ipace"), "all Ojai": dict(mix="ojai"), "all Model Y": dict(mix="modely"),
        "all Zoox": dict(mix="zoox"), "all Cybercab (48 kWh, 0.165 kWh a mile)": dict(mix="cybercab", kwh_mile=0.10, accessory_kw=0.5),
        "lab mix, the I-PACE's last 20% in 74 min, not 52": dict(mix="lab_slow_ipace"), "lab mix, the I-PACE's last 20% in 120 min": dict(mix="lab_slowest_ipace")}.items()},
    "january": {k: dict(JANUARY, **AHEAD, **v) for k, v in {
        # the cabin's heat is the engine's formula, 0.15 kW a degree. Two cars held at 22 C while they stood still in the U.S. Department of Energy's cold chamber (Program Record of
        # 12 September 2024, table 2, https://www.energy.gov/sites/default/files/2024-10/Impact_of_Cold_Ambient_Temperature_on_BEV_Performance_v15_TechEditFinal_12Sep2024__0.pdf, read
        # 2026-12-30) drew 1.8 and 2.9 kW at -7 C, 3.4 and 3.7 at -18 C, and 0.4 or less for all else: 0.08 to 0.11 kW a degree. A car whose doors open all day needs more than that
        "base": dict(), "the cabin's heat as measured on two standing cars": dict(cabin=0.65), "the cabin's heat half as much again": dict(cabin=1.5),
        "all I-PACE": dict(mix="ipace"), "half Ojai, half I-PACE (Waymo)": dict(mix="waymo")}.items()},
    "data": {f"a car keeps its charger {m} minutes at least, to unload its data": dict(AHEAD, post_min=float(m)) for m in (45, 60, 90, 120)},
}

# the sizes of the chance table: the whole curve on a normal weekday, and around the limit on the other days
CHANCE = {k: (300, 350, 400, 450, 500, 525, 550, 575, 600, 625, 650) for k in ("mild Friday", "mild Saturday", "mild Sunday", "July weekday")}
CHANCE.update({"mild weekday": (100, 200, 300, 350, 400, 450, 500, 550, 575, 600, 625, 650, 675, 700, 750), "January weekday": (300, 350, 400, 425, 450, 475, 500), "January Saturday": (250, 300, 325, 350, 375, 400),
               "heat wave, 32 C": (400, 450, 475, 500, 525, 550), "cold snap, -5 C": (150, 200, 225, 250, 275, 300)})


def chance(pool) -> dict:
    out = {}
    for day, kw in DAYS.items():
        rows = play(dict(kw, **AHEAD), CHANCE[day], FRESH, pool)
        out[day] = dict(rules=dict(kw, **AHEAD), holds=holds(rows), holds_under_one_a_day=under_one(rows), rows=rows)
        show(day, rows)
    return out


# Nashville by month: days, mean of a day's air and how far one day lies from the mean (C), wet days in 100. The twin's own weather (ottoq_feed_plan: NOAA normals and the station's daily record)
MONTHS = [(31, 4.2, 6.1, 35), (28, 6.3, 5.7, 38), (31, 10.8, 5.3, 37), (30, 16.0, 4.6, 37), (31, 20.7, 3.7, 38), (30, 25.1, 2.6, 36), (31, 27.1, 2.1, 33), (31, 26.5, 2.4, 30), (30, 22.8, 3.3, 26), (31, 16.5, 4.3, 27),
          (30, 10.2, 4.9, 30), (31, 5.9, 5.5, 37)]
RAIN = (.3, .4, .5, 1, 1.3, 1.8, 2.3, 2.9, 3.7, 4.7, 6, 7.5, 9.3, 10.9, 12.7, 15.1, 20.1, 24.8, 35.4, 60)      # mm on a wet day, twenty equal parts


def year(pool, **more) -> dict:
    """One row a day: its weather and riders drawn, and the largest fleet that day takes, by halving between 150 and 900 cars. Rain and cold bring more delays on the
    way home (the twin's own rule); that rain also slows charging, dirties sensors or brings more riders is not in it. `year_measured_heat` plays the same days with
    the cabin's heat as measured on two standing cars (see "january" above): cold is what limits a fleet over a year, so the year is given with both."""
    rng, days, near = random.Random(2026), [], 0.0
    for m, (n, mean, sd, wet) in enumerate(MONTHS, 1):
        for d in range(n):
            near = 0.72 * near + math.sqrt(1 - 0.72 ** 2) * rng.gauss(0, 1)                # a cold day follows a cold day (ar1_phi of the same plan)
            air, mm, wd = mean + sd * near, rng.choice(RAIN) if rng.random() * 100 < wet else 0.0, (3 + len(days)) % 7          # 1 January 2026 is a Thursday
            days.append(dict(month=m, day=d + 1, riders={4: "friday", 5: "saturday", 6: "sunday"}.get(wd, "midweek"), air=round(air, 1), rain_mm=mm, seed=1000 + len(days),
                             weather=round(1 + 0.6 * min(1, max(0, (5 - air) / 15)) + min(1, mm / 15), 2)))

    def most(x: dict) -> dict:
        kw = dict(AHEAD, air_mean=x["air"], demand=x["riders"], weather=x["weather"], plan_burn_kw=min(13.0, 6.5 + 0.33 * max(0.0, 18 - x["air"])), **more)
        lo, hi = 150, 900                       # 150 is taken as held, 900 as not
        while hi - lo > 25:
            mid = (lo + hi) // 50 * 25
            if passes(f.run(f.Rules(fleet=mid, seed=x["seed"], **kw))):
                lo = mid
            else:
                hi = mid
        return dict(x, takes=lo)
    rows = list(pool.map(most, days))
    share = {n: round(100 * sum(x["takes"] >= n for x in rows) / len(rows), 1) for n in range(200, 801, 25)}
    print("share of the year's days that a fleet holds: " + ", ".join(f"{n} {s:.0f}%" for n, s in share.items()))
    return dict(share_of_days_pct=share, days=rows)


def surge(pool) -> dict:
    """At 5 PM on a mild weekday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. How many of them have a charger within 30
    minutes of the gate, and the largest number at which 95 in 100 do. The full twin's two such days (surge.jsonl: 600 cars, rules 5) check it: 30 cars waited 37 minutes
    on average there and 34 here, 60 cars 70 and 65."""
    rows, most, hours = [], {}, []
    play = lambda n, cars, hour: list(pool.map(lambda s: f.run(f.Rules(fleet=n, seed=s, surge_pct=100 * cars / n, surge_empty=False, surge_hour=hour, **AHEAD)), SEEDS))
    for n in (100, 200, 300, 350, 400, 450, 500, 550, 600, 625):
        for cars in (10, 20, 30, 40, 60, 80):
            xs = play(n, cars, 17)
            called = sum(x["surge"]["cars"] for x in xs)
            rows.append(dict(fleet=n, cars=cars, days=len(xs), battery=round(sum(x["why"]["surge"][1] for x in xs) / len(xs), 1), wait_mean=round(sum(x["surge"]["wait_mean"] * x["surge"]["cars"] for x in xs) / called, 1),
                             wait_max=round(sum(x["surge"]["wait_max"] for x in xs) / len(xs)), within_10_pct=round(100 * sum(x["surge"]["within_10"] for x in xs) / called, 1),
                             within_30_pct=round(100 * sum(x["surge"]["within_30"] for x in xs) / called, 1), whole_day_within_30_pct=round(sum(x["within_30_pct"] for x in xs) / len(xs), 1)))
            if rows[-1]["within_30_pct"] >= 95 and most.get(n, 0) == max([0] + [r["cars"] for r in rows[:-1] if r["fleet"] == n]):
                most[n] = cars
            most.setdefault(n, 0)
        print(f"{n} cars: {most[n]} at once with 95 in 100 of them on a charger within 30 minutes; " + ", ".join(f"{r['cars']}: {r['wait_mean']} min, {r['within_30_pct']:.0f}%" for r in rows if r["fleet"] == n))
        sys.stdout.flush()
    for n in (300, 450, 625):                                                           # 10 cars at other hours: the chargers are full by plan late in the evening
        for hour in range(0, 24, 3):
            xs = [x["surge"] for x in play(n, 10, hour) if x["surge"]]
            hours.append(dict(fleet=n, cars=10, hour=hour, days=len(xs), wait_mean=round(sum(x["wait_mean"] * x["cars"] for x in xs) / sum(x["cars"] for x in xs), 1), within_30_pct=round(100 * sum(x["within_30"] for x in xs) / sum(x["cars"] for x in xs), 1)))
        print(f"{n} cars, 10 at once: " + ", ".join(f"{r['hour']}:00 {r['within_30_pct']:.0f}%" for r in hours if r["fleet"] == n))
        sys.stdout.flush()
    outage = []                                                                         # a bad evening: one transformer (5 posts) out from 5 PM to 9 PM, and the whole site out from 5 PM to 6 PM
    for what, kw in {"one transformer out for 4 hours": dict(trip_posts=5, trip_hours=4.0), "every charger out for 1 hour": dict(trip_posts=30, trip_hours=1.0)}.items():
        for n in (200, 300, 350, 400, 450, 500, 550, 600, 625):
            x = together(list(pool.map(lambda s: f.run(f.Rules(fleet=n, seed=s, **AHEAD, **kw)), SEEDS)))
            outage.append(dict(what=what, fleet=n, days=x["days"], days_pass=x["days_pass"], within_30_pct=x["within_30_pct"], worst_day_within_30_pct=x["worst_day_within_30_pct"], wait_mean=x["wait_mean"],
                               wait_max=x["wait_max"], cars_over_30=x["cars_over_30_a_day"], riders_pct=x["riders_served_8am_10pm_pct"], lowest_battery_any_day=x["lowest_battery_any_day"]))
        print(f"{what}: " + ", ".join(f"{r['fleet']} cars {r['within_30_pct']:.1f}% ({r['days_pass']} of {r['days']} days pass)" for r in outage if r["what"] == what))
        sys.stdout.flush()
    return dict(most_at_once=most, rows=rows, hours=hours, outage=outage)


def show(name: str, rows: list[dict]) -> None:
    best = holds(rows)
    print(f"\n{name}: holds {best}; with fewer than one car a day over 30 minutes for a post or a wash {under_one(rows)}")
    for x in rows:
        if x["fleet"] in (300, best, best + 25, best + 50):
            w = ", ".join(f"{k} {c:.0f}@{s:.0f}" for k, (c, s) in list(x["why"].items())[:4])
            print(f"  {x['fleet']:4d} {x['days_pass']:2d} of {x['days']} days, worst {x['worst_day_within_30_pct']:5.1f}  avg {x['wait_mean']:5.1f}  95th {x['wait_p95']:5.0f}  longest {x['wait_max']:4.0f}  over 30: {x['cars_over_30_a_day']:5.1f} a day  in30 {x['within_30_pct']:5.1f}  "
                  f"wash30 {x['wash_within_30_pct']:5.1f}  bay30 {x['bay_within_30_pct']:5.1f} of {x['bay_jobs']:.0f}  riders {x['riders_served_8am_10pm_pct']:5.1f}  posts {x['posts_charging']:4.1f}+{x['posts_held']:.1f}  visits/car {x['visits_a_car']:.2f}  kWh {x['kwh_a_car']:.0f}  {w}")
    sys.stdout.flush()


def main() -> None:
    names = list(ARMS) if sys.argv[1:] == ["all"] else sys.argv[1:]
    folder = os.path.join(f.HERE, "sweeps")
    os.makedirs(folder, exist_ok=True)
    with ThreadPoolExecutor(int(os.environ.get("THREADS", 4))) as pool:
        for name in names:
            print(f"\n=== {name}")
            if name in ("chance", "year", "year_measured_heat", "surge"):
                json.dump({"chance": chance, "year": year, "year_measured_heat": lambda p: year(p, cabin=0.65), "surge": surge}[name](pool), open(os.path.join(folder, name + ".json"), "w"), indent=0)
                continue
            done = {}
            for arm, kw in ARMS[name].items():
                rows = sweep(kw, pool)
                show(arm, rows)
                done[arm] = dict(rules=kw, holds=holds(rows), rows=rows)
                json.dump(done, open(os.path.join(folder, name + ".json"), "w"), indent=0)


if __name__ == "__main__":
    main()

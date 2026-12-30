#!/usr/bin/env python3
"""Sweep the fast model over fleets, inputs and policies, many seeds each, and find the largest fleet that passes.

The pass line is Chase's: no charge or service waits longer than 30 minutes. A fleet passes when, on the average of its
seeds, at least 95 of 100 charges, 95 of 100 washes and 95 of 100 of all jobs together (charges, washes and service-bay work)
start within 30 minutes of asking, no car is left waiting at the end of the day, and riders get no more than a point less of
the car-hours they ask for from 8 AM to 10 PM than with 100 cars. Beside it stands the stricter size: the largest fleet at which
fewer than one car a day waits longer than 30 minutes for a post or a wash. The service bays' own share is written beside
both: they have a few jobs a day, and a fault does not come by appointment.

Usage: python3 sweep.py <name> [name ...]      (names: see ARMS; "all" for every one)     writes sweeps/<name>.json
"""
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import fast_model as f

SEEDS = range(1, 13)
MEANS = ("visits_a_car", "wait_mean", "wait_p95", "wait_max", "within_30_pct", "within_10_pct", "wash_wait_mean", "wash_within_30_pct", "bay_jobs", "bay_within_30_pct", "every_wait_within_30_pct", "gate_to_ready_mean",
         "gate_to_ready_p95", "ready_to_leaving_mean", "posts_charging", "posts_held", "riders_served_pct", "riders_served_8am_10pm_pct",
         "miles_a_car", "kwh_a_car", "waiting_pct", "most_inside", "charged_to_mean", "charges", "never_plugged", "hours_working_a_car", "line_max")


def passes(x: dict, riders: float) -> bool:
    """riders: what 100 cars give them."""
    return bool(min(x["within_30_pct"], x["wash_within_30_pct"], x["every_wait_within_30_pct"]) >= 95 and x["riders_served_8am_10pm_pct"] >= riders - 1 and x["never_plugged"] < 0.5)


def mean(xs: list[dict], riders: float) -> dict:
    y = {k: round(sum(x[k] for x in xs) / len(xs), 2) for k in MEANS}
    y["longest_any_seed"] = max(max(x["wait_max"], x["wash_wait_max"]) for x in xs)
    y["days_over_30"] = sum(max(x["wait_max"], x["wash_wait_max"]) > 30 for x in xs)      # days on which some car waited longer than that for a post or a wash
    y["cars_over_30_a_day"] = round(sum(x["charges"] * (100 - x["within_30_pct"]) / 100 + x["wash_jobs"] * (100 - x["wash_within_30_pct"]) / 100 for x in xs) / len(xs), 2)
    y["days"] = len(xs)
    y["fleet"] = xs[0]["fleet"]
    why: dict = {}
    for x in xs:
        for k, (c, soc) in x["why"].items():
            a = why.setdefault(k, [0, 0.0]); a[0] += c; a[1] += c * soc
    y["why"] = {k: [round(c / len(xs), 1), round(s / c, 1)] for k, (c, s) in sorted(why.items(), key=lambda kv: -kv[1][0])}
    y["arrivals_by_hour"] = [round(sum(c) / len(xs), 1) for c in zip(*(x["arrivals_by_hour"] for x in xs))]
    y["pass"] = passes(y, riders)
    return y


def sweep(kw: dict, pool) -> list[dict]:
    """Every 100 cars with 4 seeds until two sizes in a row fail; the 50 between; every 25 cars around the limit, and 300, with 12 seeds;
    then down from the limit, 25 cars at a time, until fewer than one car a day waits over 30 minutes at two sizes in a row."""
    def play(fleets, seeds):
        res = list(pool.map(lambda j: f.run(f.Rules(fleet=j[0], seed=j[1], **kw)), [(n, s) for n in fleets for s in seeds]))
        return [mean(res[i: i + len(seeds)], riders) for i in range(0, len(res), len(seeds))]
    riders, rows, failed = 0.0, {}, 0
    riders = play([100], SEEDS[:4])[0]["riders_served_8am_10pm_pct"]
    for n in range(100, 1301, 100):
        x = rows[n] = play([n], SEEDS[:4])[0]
        failed = 0 if x["pass"] else failed + 1
        if failed == 2 or (failed and x["within_30_pct"] < 60):
            break
    top = largest(sorted(rows.values(), key=lambda x: x["fleet"]))
    rows[top + 50] = play([top + 50], SEEDS[:4])[0]
    top = largest(sorted(rows.values(), key=lambda x: x["fleet"])) or 50
    near = sorted({n for n in (300, 400, top - 25, top, top + 25, top + 50) if n > 0})
    rows.update((x["fleet"], x) for x in play(near, SEEDS))
    n, clean = largest(sorted(rows.values(), key=lambda x: x["fleet"])), 0
    while n >= 50 and clean < 2:
        if n not in rows or rows[n]["days"] < len(SEEDS):
            rows[n] = play([n], SEEDS)[0]
        clean = clean + 1 if rows[n]["pass"] and rows[n]["cars_over_30_a_day"] < 1 else 0
        n -= 25
    return sorted(rows.values(), key=lambda x: x["fleet"])


def largest(rows: list[dict]) -> int:
    """The largest fleet with every smaller one passing too."""
    best = 0
    for x in rows:
        if not x["pass"]:
            break
        best = x["fleet"]
    return best


def under_one(rows: list[dict]) -> int:
    """The largest fleet that passes and leaves fewer than one car a day over 30 minutes for a post or a wash, with the size 25 cars below it the same."""
    ok = {x["fleet"] for x in rows if x["pass"] and x["cars_over_30_a_day"] < 1 and x["days"] == len(SEEDS)}
    return max((n for n in ok if n - 25 in ok), default=0)


LULL = dict(lull=True)
AHEAD = dict(look_ahead_h=24.0, ahead_max_battery=35.0)
STRICT = dict(night_surplus=False, timer_h=0.0)
# the measured day: average January and July weather in Nashville (NOAA normals 1991-2020), the lab's September day for "mild"
DAYS = {
    "mild weekday, 20 C": dict(), "July weekday, 27 C": dict(air_mean=27.1), "heat wave, 32 C": dict(air_mean=32.0),
    "January weekday, 4 C": dict(air_mean=4.2, plan_burn_kw=11.0), "cold snap, -5 C": dict(air_mean=-5.0, plan_burn_kw=13.0),
    "mild Friday": dict(demand="friday"), "mild Saturday": dict(demand="saturday"), "January Saturday": dict(demand="saturday", air_mean=4.2, plan_burn_kw=11.0),
}
ARMS = {
    "days_strict": {k: dict(v, **STRICT) for k, v in DAYS.items()},                        # called for battery only, near 10%
    "days_checkin": {k: dict(v) for k, v in DAYS.items()},                                 # + the daily check-in and cars no rider needs at night
    "days_100": {k: dict(v, **AHEAD) for k, v in DAYS.items()},                            # + the look-ahead
    "days_100_cap20": {k: dict(v, **AHEAD, ) | dict(ahead_max_battery=20.0) for k, v in DAYS.items()},
    "days_90": {k: dict(v, target=90.0, **AHEAD) for k, v in DAYS.items()},
    "days_80": {k: dict(v, target=80.0, **AHEAD) for k, v in DAYS.items()},
    "days_100_engine_heat": {k: dict(v, cooled_pack=False, **AHEAD) for k, v in DAYS.items()},     # the twin's present battery, which warm air slows
    "days_80_engine_heat": {k: dict(v, cooled_pack=False, target=80.0, **AHEAD) for k, v in DAYS.items()},
    "days_100_warm": {k: dict(v, warm_battery=True, **AHEAD) for k, v in DAYS.items() if "air_mean" in v},
    "days_90_warm": {k: dict(v, warm_battery=True, target=90.0, **AHEAD) for k, v in DAYS.items() if "air_mean" in v},
    "policy": {                                                                             # what each behaviour of the planner is worth, on the mild day
        "1 engine rules, right inputs: called at 10%, night calls paced": dict(timing_appointment=False, own_drive=False, call_at=10.0),
        "2 appointments, called for the battery only, near 10%": dict(STRICT),
        "3 ... + cars no rider needs at night": dict(timer_h=0.0),
        "4 ... + daily check-in": dict(),
        "5 ... + called early before the posts fill, at or under 20% battery": dict(AHEAD, ahead_max_battery=20.0),
        "6 ... at or under 35% (the lab's rule)": dict(AHEAD),
        "7 ... at or under 50%": dict(AHEAD, ahead_max_battery=50.0),
        "8 ... at any battery": dict(AHEAD, ahead_max_battery=100.0),
        "9 as 6, a finished car leaves at night to make room for one that needs a charge": dict(AHEAD, night_swap=True),
        "10 as 6, one average drive home for every car": dict(AHEAD, own_drive=False, call_at=10.0),
        "11 as 6, cars called to the minute": dict(AHEAD, early_min=0.0),
        "12 as 6, cars up to 10 minutes early": dict(AHEAD, early_min=10.0),
        "13 as 6, check-in after 16 hours": dict(AHEAD, timer_h=16.0),
        "14 as 6, no daily check-in": dict(AHEAD, timer_h=0.0),
    },
    "target": {k: dict(v, **AHEAD) for k, v in {
        "100%": dict(), "95%": dict(target=95.0), "90%": dict(target=90.0), "80%": dict(target=80.0),
        "100%, 90% while cars wait": dict(busy_target=90.0), "100%, 80% while cars wait": dict(busy_target=80.0)}.items()},
    "miles": {f"{m} miles a day": dict(AHEAD, miles_a_day=float(m)) for m in (100, 125, 143, 157, 172, 208)},
    "inputs": {k: dict(v, **AHEAD) for k, v in {
        "base": dict(), "10 min of post change-over, not 5.7": dict(before_charge=5.0, after_charge=5.0, plan_before=5.0, plan_after=5.0), "8 min": dict(before_charge=4.0, after_charge=4.0, plan_before=4.0, plan_after=4.0),
        "3 posts down, not 1.4": dict(posts_down=3.0), "no post ever down": dict(posts_down=0.0), "a repair takes 6 hours, not 1.8": dict(repair_h=6.0), "first come, first served": dict(wait_floor_min=0.0), "28 posts": dict(posts=28), "40 posts": dict(posts=40),
        "computer 0.7 kW, not 1.0": dict(accessory_kw=0.7), "computer 1.3 kW": dict(accessory_kw=1.3), "computer 1.5 kW": dict(accessory_kw=1.5, plan_burn_kw=7.0), "computer 2 kW": dict(accessory_kw=2.0, plan_burn_kw=7.5),
        "parked car 1.0 kW, not 0.5": dict(standby_kw=1.0), "parked car 1.5 kW": dict(standby_kw=1.5),
        "0.31 kWh a mile to move, not 0.28": dict(kwh_mile=0.31), "0.35 kWh a mile": dict(kwh_mile=0.35),
        "riders ask for 80% of the fleet at the peak, not 90%": dict(peak=0.80), "100% at the peak": dict(peak=1.0),
        "home within 10 km, not 5": dict(home_radius_km=10.0), "home within 15 km": dict(home_radius_km=15.0),
        "wash every day, not every third": dict(wash_every_days=1.0), "10 min a wash, not 6.5": dict(wash_min=10.0), "no parking limit": dict(yard_legal=False),
        "no rider reports, not 3% a day": dict(flag_trips=0.0), "rider reports 6% a day": dict(flag_trips=0.06), "rider reports 10% a day": dict(flag_trips=0.10),
        "called at 7% plus its drive home, not 8.5%": dict(call_at=7.0), "at 12%": dict(call_at=12.0), "at 15%": dict(call_at=15.0), "at 20%": dict(call_at=20.0)}.items()},
    "mix": {k: dict(v, **AHEAD) for k, v in {
        "lab mix": dict(), "half Ojai, half I-PACE (Waymo)": dict(mix="waymo"), "all I-PACE": dict(mix="ipace"), "all Ojai": dict(mix="ojai"), "all Model Y": dict(mix="modely"),
        "all Zoox": dict(mix="zoox"), "all Cybercab (48 kWh, 0.165 kWh a mile)": dict(mix="cybercab", kwh_mile=0.10, accessory_kw=0.5),
        "lab mix, the I-PACE's last 20% in 26 min, not 52": dict(mix="lab_quick_ipace"), "lab mix, the I-PACE's last 20% in 74 min": dict(mix="lab_slow_ipace"),
        "lab mix, the I-PACE's last 20% in 120 min": dict(mix="lab_slowest_ipace"), "lab mix, Zoox takes 200 kW, not 100": dict(mix="lab_quick_zoox")}.items()},
}


def show(name: str, rows: list[dict]) -> None:
    best, clean = largest(rows), under_one(rows)
    print(f"\n{name}: largest fleet that passes = {best}; with fewer than one car a day over 30 minutes for a post or a wash = {clean}")
    for x in rows:
        if x["fleet"] in (300, clean, best, best + 25, best + 75):
            w = ", ".join(f"{k} {c:.0f}@{s:.0f}" for k, (c, s) in list(x["why"].items())[:4])
            print(f"  {x['fleet']:4d} {'pass' if x['pass'] else 'FAIL'} avg {x['wait_mean']:5.1f}  95th {x['wait_p95']:5.0f}  longest {x['longest_any_seed']:4.0f}  over 30: {x['cars_over_30_a_day']:5.1f} a day, {x['days_over_30']} of {x['days']} days  in30 {x['within_30_pct']:5.1f}  "
                  f"wash30 {x['wash_within_30_pct']:5.1f}  bay30 {x['bay_within_30_pct']:5.1f} of {x['bay_jobs']:.0f}  riders {x['riders_served_8am_10pm_pct']:5.1f}  posts {x['posts_charging']:4.1f}+{x['posts_held']:.1f}  visits/car {x['visits_a_car']:.2f}  kWh {x['kwh_a_car']:.0f}  {w}")


def main() -> None:
    names = list(ARMS) if sys.argv[1:] == ["all"] else sys.argv[1:]
    os.makedirs(os.path.join(f.HERE, "sweeps"), exist_ok=True)
    with ThreadPoolExecutor(int(os.environ.get("THREADS", 4))) as pool:
        for name in names:
            print(f"\n=== {name}")
            done = {}
            for arm, kw in ARMS[name].items():
                rows = sweep(kw, pool)
                show(arm, rows)
                sys.stdout.flush()
                done[arm] = dict(rules=kw, largest=largest(rows), largest_under_one_a_day=under_one(rows), rows=rows)
                json.dump(done, open(os.path.join(f.HERE, "sweeps", name + ".json"), "w"), indent=0)


if __name__ == "__main__":
    main()

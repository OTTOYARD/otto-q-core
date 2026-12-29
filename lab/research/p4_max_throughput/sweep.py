#!/usr/bin/env python3
"""Sweep the fast model over fleets, inputs and policies, many seeds each, and find the largest fleet that passes.

The pass line is Chase's: no charge or service waits longer than 30 minutes. A fleet passes when, on the average of its
seeds, at least 95 of 100 charges and 95 of 100 washes start within 30 minutes of asking, no car is left waiting at the
end of the day, and riders get at least 97% of the car-hours they ask for from 8 AM to 10 PM.

Usage: python3 sweep.py <name> [name ...]      (names: see ARMS; "all" for every one)     writes sweeps/<name>.json
"""
import json
import os
import sys
from concurrent.futures import ThreadPoolExecutor

import fast_model as f

SEEDS = range(1, 13)
COARSE = range(150, 1201, 50)
MEANS = ("visits_a_car", "wait_mean", "wait_p95", "wait_max", "within_30_pct", "within_10_pct", "wash_wait_mean", "wash_within_30_pct", "gate_to_ready_mean",
         "gate_to_ready_p95", "ready_to_leaving_mean", "posts_charging", "posts_held", "riders_served_pct", "riders_served_8am_10pm_pct",
         "miles_a_car", "kwh_a_car", "waiting_pct", "most_inside", "charged_to_mean", "charges", "never_plugged", "hours_working_a_car", "line_max")


def passes(x: dict) -> bool:
    return x["within_30_pct"] >= 95 and x["wash_within_30_pct"] >= 95 and x["riders_served_8am_10pm_pct"] >= 97 and x["never_plugged"] < 0.5


def mean(xs: list[dict]) -> dict:
    y = {k: round(sum(x[k] for x in xs) / len(xs), 2) for k in MEANS}
    y["longest_any_seed"] = max(x["wait_max"] for x in xs)
    y["fleet"] = xs[0]["fleet"]
    why: dict = {}
    for x in xs:
        for k, (c, soc) in x["why"].items():
            a = why.setdefault(k, [0, 0.0]); a[0] += c; a[1] += c * soc
    y["why"] = {k: [round(c / len(xs), 1), round(s / c, 1)] for k, (c, s) in sorted(why.items(), key=lambda kv: -kv[1][0])}
    y["arrivals_by_hour"] = [round(sum(c) / len(xs), 1) for c in zip(*(x["arrivals_by_hour"] for x in xs))]
    y["pass"] = passes(y)
    return y


def sweep(kw: dict, pool) -> list[dict]:
    """Every 50 cars with 4 seeds until two sizes in a row fail; then every 25 cars around the limit, and 300, with 12."""
    def play(fleets, seeds):
        res = list(pool.map(lambda j: f.run(f.Rules(fleet=j[0], seed=j[1], **kw)), [(n, s) for n in fleets for s in seeds]))
        return [mean(res[i: i + len(seeds)]) for i in range(0, len(res), len(seeds))]
    rows, failed = {}, 0
    for n in COARSE:
        x = rows[n] = play([n], SEEDS[:4])[0]
        failed = 0 if x["pass"] else failed + 1
        if failed == 2:
            break
    top = largest(sorted(rows.values(), key=lambda x: x["fleet"])) or 125
    near = [n for n in (300, top - 25, top, top + 25, top + 50, top + 75) if n > 0]
    rows.update((x["fleet"], x) for x in play(near, SEEDS))
    return sorted(rows.values(), key=lambda x: x["fleet"])


def largest(rows: list[dict]) -> int:
    """The largest fleet with every smaller one passing too."""
    best = 0
    for x in rows:
        if not x["pass"]:
            break
        best = x["fleet"]
    return best


SITE = dict()
LULL = dict(lull=True)
ARMS = {
    "policy": {
        "1 engine rules, right inputs: called at 10%, night calls paced": dict(timing_appointment=False),
        "2 appointments, called only at 10% (no other charge trips)": dict(night_surplus=False, timer_h=0.0),
        "3 appointments + cars no rider needs at night": dict(timer_h=0.0),
        "4 appointments + night + daily check-in": dict(),
        "5 ... + cars no rider needs by day, at or under 20%": dict(LULL, lull_max_battery=20.0),
        "6 ... + cars no rider needs by day, at or under 30%": dict(LULL, lull_max_battery=30.0),
        "7 ... + cars no rider needs by day, at or under 50%": dict(LULL, lull_max_battery=50.0),
        "8 ... + cars no rider needs by day, any battery": dict(LULL),
        "9 same as 4, check-ins on the fixed timer (as the engine does)": dict(timer_h=25.0, timer_slack_h=0.0),
    },
    "target": {
        "100%": dict(), "90%": dict(target=90.0), "80%": dict(target=80.0), "100%, 90% while cars wait": dict(busy_target=90.0),
        "100%, 80% while cars wait": dict(busy_target=80.0), "100% + lull": dict(LULL), "90% + lull": dict(LULL, target=90.0), "80% + lull": dict(LULL, target=80.0),
    },
    "miles": {f"{m} miles a day": dict(miles_a_day=float(m)) for m in (100, 125, 143, 172, 208)},
    "inputs": {
        "base": dict(), "10 min of post change-over, not 4": dict(before_charge=5.0, after_charge=5.0), "6 min": dict(before_charge=3.0, after_charge=3.0),
        "2 posts down": dict(posts_down=2.0), "no post ever down": dict(posts_down=0.0), "computer 0.3 kW": dict(accessory_kw=0.3), "computer 1.5 kW": dict(accessory_kw=1.5),
        "home within 10 km": dict(home_radius_km=10.0), "home within 15 km": dict(home_radius_km=15.0), "wash every day": dict(wash_every_days=1.0),
        "standby 1 kW": dict(standby_kw=1.0), "called at 15%": dict(call_at=15.0), "called at 20%": dict(call_at=20.0), "no parking limit": dict(yard_legal=False),
        "28 posts": dict(posts=28), "40 posts": dict(posts=40),
    },
    "mix": {"lab mix": dict(), "all I-Pace": dict(mix="ipace"), "all Ojai": dict(mix="ojai"), "half and half": dict(mix="waymo"), "all Model Y": dict(mix="modely"),
            "all Zoox": dict(mix="zoox"), "all Cybercab (48 kWh, 0.165 kWh a mile)": dict(mix="cybercab", kwh_mile=0.10, accessory_kw=0.5)},
}


def show(name: str, rows: list[dict]) -> None:
    best = largest(rows)
    print(f"\n{name}: largest fleet that passes = {best}")
    for x in rows:
        if x["fleet"] in (300, best, best + 25, best + 75):
            w = ", ".join(f"{k} {c:.0f}@{s:.0f}" for k, (c, s) in list(x["why"].items())[:4])
            print(f"  {x['fleet']:4d} {'pass' if x['pass'] else 'FAIL'} avg {x['wait_mean']:5.1f}  95th {x['wait_p95']:5.0f}  longest {x['longest_any_seed']:4.0f}  in30 {x['within_30_pct']:5.1f}  "
                  f"wash30 {x['wash_within_30_pct']:5.1f}  riders {x['riders_served_8am_10pm_pct']:5.1f}  posts {x['posts_charging']:4.1f}+{x['posts_held']:.1f}  visits/car {x['visits_a_car']:.2f}  kWh {x['kwh_a_car']:.0f}  {w}")


def main() -> None:
    names = list(ARMS) if sys.argv[1:] == ["all"] else sys.argv[1:]
    os.makedirs(os.path.join(f.HERE, "sweeps"), exist_ok=True)
    with ThreadPoolExecutor(4) as pool:
        for name in names:
            print(f"\n=== {name}")
            done = {}
            for arm, kw in ARMS[name].items():
                rows = sweep(kw, pool)
                show(arm, rows)
                sys.stdout.flush()
                done[arm] = dict(rules=kw, largest=largest(rows), rows=rows)
                json.dump(done, open(os.path.join(f.HERE, "sweeps", name + ".json"), "w"), indent=0)


if __name__ == "__main__":
    main()

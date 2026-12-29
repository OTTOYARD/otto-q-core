#!/usr/bin/env python3
"""Turn the day records of read_day.py (days.jsonl) into the capacity curve: one row per site and fleet size, the
verdict (where the 30-minute contract wait holds, where it strains, where it breaks), and the depot's saturated rate.

Reads days.jsonl (one record per lab day; the newest record of a database wins) and writes
  capacity_curve.json   what the cockpit's Capacity tab and findings/P4.sql carry
  capacity_curve.md     the same as a table, for the README and the PR

Bands (this file's own words, stated wherever they are shown; the contract is each owner's 30 minutes from the gate to
plug-in, ottoq_fleet_operator_slas.max_queue_wait_minutes):
  comfortable   every seed charged >= 95% of its steady-window visits within the contract wait
  strained      every seed >= 80%, not all >= 95%
  broken        any seed below 80%
The steady window is the day past its start-up and early enough to finish (read_day.py: arrivals from 3 h after the
6 AM start to 1 h before the end). The lab day STARTS with the whole fleet at the depot at once, which no real day
does, so whole-day waits are given beside the window but the verdict is the window's.

The saturated rate is the most cars the posts started in any clock hour after the start-up (hours 3..22) of any day at
that site, and the steady-window mean of the busiest fleet; times 24 it is what the site would take in a day if cars
arrived evenly round the clock, which a robotaxi day does not (nobody comes home at 3 AM, everybody wants the evening).

Usage: python3 -I lab/research/p4_max_throughput/curve.py [--days days.jsonl] [--out-dir .]
Reads files only.
"""
from __future__ import annotations

import argparse
import json
import os
import re
from collections import defaultdict
from datetime import datetime, timezone

HERE = os.path.dirname(os.path.abspath(__file__))
COMFORT, STRAIN = 95.0, 80.0


def site_key(d: dict) -> str:
    s = d["site"]
    return f"{s['posts']} posts, {s['wash_bays']} wash bays, {s['service_bays']} service bays"


def rng(xs: list) -> list | None:
    xs = [x for x in xs if x is not None]
    return [min(xs), max(xs)] if xs else None


def mean(xs: list, nd: int = 1) -> float | None:
    xs = [x for x in xs if x is not None]
    return round(sum(xs) / len(xs), nd) if xs else None


def band(pcts: list[float]) -> str:
    if all(p >= COMFORT for p in pcts):
        return "comfortable"
    if all(p >= STRAIN for p in pcts):
        return "strained"
    return "broken"


def level(days: list[dict]) -> dict:
    st = [d["steady"] for d in days]
    wd = [d["whole_day"] for d in days]
    pcts = [s["within_contract_wait_pct"] for s in st]
    late_hours = [h["plugged_in"] for d in days for h in d["by_hour"] if 3 <= h["hour"] <= 22]
    return {
        "fleet": days[0]["fleet"],
        "tag": days[0].get("tag") or "",
        "seeds": [d.get("seed") for d in days],
        "run_ids": [d["run"] for d in days],
        "dbs": [d["db"] for d in days],
        "band": band(pcts),
        "visits_a_day": rng([w["visits"] for w in wd]),
        "left_ready_a_day": rng([w["left_ready"] for w in wd]),
        "visits_per_car_per_day": rng([d["visits_per_car_per_day"] for d in days]),
        "steady_visits_per_hour": rng([s["visits_per_hour"] for s in st]),
        "within_contract_wait_pct": rng(pcts),
        "within_contract_wait_pct_mean": mean(pcts),
        "within_contract_wait_pct_whole_day": rng([w["within_contract_wait_pct"] for w in wd]),
        "wait_from_gate_min": {k: rng([s["wait_from_gate_min"][k] for s in st])
                               for k in ("mean", "p50", "p90", "p95", "p99", "max")},
        "wait_p50_mean": mean([s["wait_from_gate_min"]["p50"] for s in st]),
        "wait_p95_mean": mean([s["wait_from_gate_min"]["p95"] for s in st]),
        "gate_to_leaving_min": {k: rng([s["gate_to_leaving_min"][k] for s in st]) for k in ("p50", "p90", "p95")},
        "best_30_min": {k: rng([d["best_30_min"][k]["count"] for d in days])
                        for k in ("left_ready", "plugged_in", "through_the_gate")},
        "best_60_min": {k: rng([d["best_60_min"][k]["count"] for d in days]) for k in ("left_ready", "plugged_in")},
        "busiest_hour_after_start_up_plugged_in": max(late_hours) if late_hours else None,
        "posts_charging_share_pct": rng([d["posts"]["charging_share_pct"] for d in days]),
        "most_charging_at_once": rng([d["posts"]["most_charging_at_once"] for d in days]),
        "posts_while_5_or_more_waited": {
            k: mean([d.get("post_states", {}).get("mean_posts_while_5_or_more_waited", {}).get(k) for d in days])
            for k in ("charging", "held_not_charging", "reserved_empty", "free_after_fault", "free")},
        "ticks_5_or_more_waited": rng([d.get("post_states", {}).get("ticks_5_or_more_waited") for d in days]),
        "kwh_a_day": rng([d["posts"]["kwh"] for d in days]),
        "kwh_per_charged_visit": rng([s["kwh_per_charged_visit"] for s in st]),
        "line_for_a_post": {"max": rng([d["line_for_a_post"]["max"] for d in days]),
                            "mean": rng([d["line_for_a_post"]["mean"] for d in days])},
        "still_waiting_for_a_post_at_end": rng([d["still_waiting_for_a_post_at_end"] for d in days]),
        "still_inside_at_end": rng([d["still_inside_at_end"] for d in days]),
        "left_below_target": sum(w["left_below_target"] for w in wd),
        "left_with_needed_service_open": sum(w["left_with_needed_service_open"] for w in wd),
        "service_bay": {"cars": rng([d["booked"].get("service_bay", {}).get("cars", 0) for d in days]),
                        "minutes": rng([d["booked"].get("service_bay", {}).get("minutes", 0) for d in days])},
        "wash_bay": {"cars": rng([d["booked"].get("wash_bay", {}).get("cars", 0) for d in days]),
                     "minutes": rng([d["booked"].get("wash_bay", {}).get("minutes", 0) for d in days])},
        # one day's shape for the charts: the first seed's
        "shape": {"seed": days[0].get("seed"), "sim_start": days[0]["sim_start"],
                  "line_for_a_post": days[0]["line_for_a_post"]["every_30_min"],
                  "cars_inside": days[0]["cars_inside"]["every_30_min"],
                  "charging_at_once": days[0]["charging_at_once"]["every_30_min"],
                  "by_hour": [{k: h.get(k) for k in ("hour", "at_gate", "plugged_in", "left_ready", "wait_p50",
                                                     "wait_p95", "within_contract", "charged")}
                              for h in days[0]["by_hour"]]},
    }


def build(days: list[dict]) -> dict:
    newest: dict[str, dict] = {}
    for d in days:
        newest[d["db"]] = d
    groups: dict[tuple, list[dict]] = defaultdict(list)
    for d in newest.values():
        # ottoq_cap_<scenario>_<fleet>_<seed>[_<tag>]: the seed and the what-if tag are in the replica's name
        m = re.search(r"_(\d+)_(\d+)(?:_(.+))?$", d["db"])
        d.setdefault("seed", int(m.group(2)) if m else None)
        d.setdefault("tag", (m.group(3) or "") if m else "")
        groups[(site_key(d), d.get("tag") or "", d["fleet"])].append(d)
    sites: dict[str, list[dict]] = defaultdict(list)
    for (site, _tag, _fleet), ds in sorted(groups.items(), key=lambda kv: (kv[0][0], kv[0][1], kv[0][2])):
        ds.sort(key=lambda d: d.get("seed") or 0)
        sites[site].append(level(ds))
    out_sites = []
    for site, levels in sites.items():
        base = [lv for lv in levels if not lv["tag"]] or levels
        comfortable = [lv["fleet"] for lv in base if lv["band"] == "comfortable"]
        broken = [lv["fleet"] for lv in base if lv["band"] == "broken"]
        # the largest comfortable fleet below the first fleet that is not
        first_not = min((lv["fleet"] for lv in base if lv["band"] != "comfortable"), default=None)
        largest_ok = max((f for f in comfortable if first_not is None or f < first_not), default=None)
        sat_hour = max((lv["busiest_hour_after_start_up_plugged_in"] or 0 for lv in base), default=0)
        sat_steady = max((lv["steady_visits_per_hour"][1] for lv in base), default=0)
        most_visits = max((lv["visits_a_day"][1] for lv in base), default=0)
        ok_level = next((lv for lv in base if lv["fleet"] == largest_ok), None)
        out_sites.append({
            "site": site,
            "levels": levels,
            "verdict": {
                "largest_comfortable_fleet": largest_ok,
                "visits_a_day_at_largest_comfortable_fleet": ok_level["visits_a_day"] if ok_level else None,
                "first_fleet_not_comfortable": first_not,
                "first_broken_fleet": min(broken) if broken else None,
                "most_visits_in_any_day": most_visits,
                "saturated": {"busiest_clock_hour_after_start_up": sat_hour,
                              "busiest_steady_window_mean_per_hour": sat_steady,
                              "times_24_busiest_hour": sat_hour * 24,
                              "times_24_steady_mean": round(sat_steady * 24)},
            },
        })
    any_day = next(iter(newest.values()))
    return {
        "what": "OTTO-Q capacity curve, research lab (a private copy of production's engine run unpaced). "
                "RESEARCH, NOT LIVE.",
        "read_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "engine_ledger_newest": any_day.get("engine_ledger_newest"),
        "scenario": "normal_day", "day": "24 h from 6 AM Central, 5-minute ticks",
        "contract_wait_min": 30,
        "bands": {"comfortable": f">= {COMFORT:.0f}% of steady-window visits plugged in within the contract wait, every seed",
                  "strained": f">= {STRAIN:.0f}%, every seed", "broken": f"any seed below {STRAIN:.0f}%"},
        "days": len(newest),
        "sites": out_sites,
    }


def r(x: list | None, unit: str = "") -> str:
    if not x:
        return "-"
    a, b = x
    return f"{a:g}{unit}" if a == b else f"{a:g}-{b:g}{unit}"


def markdown(c: dict) -> str:
    lines = [f"Read {c['read_at']}; engine ledger newest {c['engine_ledger_newest']}; {c['days']} lab days; "
             f"{c['day']}; contract wait {c['contract_wait_min']} min from the gate. Ranges are across seeds.", ""]
    for s in c["sites"]:
        v = s["verdict"]
        lines += [f"### {s['site']}", "",
                  "| fleet (seeds) | band | visits a day | visits/h, steady | within 30 min, steady (whole day) | "
                  "wait p50 / p95 / max (min) | gate to leaving p50 / p95 (min) | best 30 min: plugged in / left ready | "
                  "posts charging | line for a post, max | still waiting at end | left short (rule 9) |",
                  "|---|---|---|---|---|---|---|---|---|---|---|---|"]
        for lv in s["levels"]:
            w, g = lv["wait_from_gate_min"], lv["gate_to_leaving_min"]
            name = f"{lv['fleet']}" + (f" [{lv['tag']}]" if lv["tag"] else "") + f" ({len(lv['seeds'])})"
            lines.append(
                f"| {name} | {lv['band']} | {r(lv['visits_a_day'])} | {r(lv['steady_visits_per_hour'])} | "
                f"{r(lv['within_contract_wait_pct'], '%')} ({r(lv['within_contract_wait_pct_whole_day'], '%')}) | "
                f"{r(w['p50'])} / {r(w['p95'])} / {r(w['max'])} | {r(g['p50'])} / {r(g['p95'])} | "
                f"{r(lv['best_30_min']['plugged_in'])} / {r(lv['best_30_min']['left_ready'])} | "
                f"{r(lv['posts_charging_share_pct'], '%')} | {r(lv['line_for_a_post']['max'])} | "
                f"{r(lv['still_waiting_for_a_post_at_end'])} | "
                f"{lv['left_below_target'] + lv['left_with_needed_service_open']} |")
        sat = v["saturated"]
        lines += ["", f"Largest comfortable fleet: **{v['largest_comfortable_fleet']}** "
                      f"({r(v['visits_a_day_at_largest_comfortable_fleet'])} visits a day). "
                      f"First not comfortable: {v['first_fleet_not_comfortable']}. First broken: {v['first_broken_fleet']}. "
                      f"Most visits in any day: {v['most_visits_in_any_day']}. Saturated: {sat['busiest_clock_hour_after_start_up']} "
                      f"plug-ins in the busiest clock hour after start-up (x24 = {sat['times_24_busiest_hour']}), "
                      f"{sat['busiest_steady_window_mean_per_hour']} visits/h steady mean at the busiest fleet "
                      f"(x24 = {sat['times_24_steady_mean']}).", ""]
    return "\n".join(lines)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--days", default=os.path.join(HERE, "days.jsonl"))
    ap.add_argument("--out-dir", default=HERE)
    a = ap.parse_args()
    with open(a.days) as f:
        days = [json.loads(line) for line in f if line.strip()]
    c = build(days)
    with open(os.path.join(a.out_dir, "capacity_curve.json"), "w") as f:
        json.dump(c, f, indent=1)
        f.write("\n")
    md = markdown(c)
    with open(os.path.join(a.out_dir, "capacity_curve.md"), "w") as f:
        f.write(md + "\n")
    print(md)


if __name__ == "__main__":
    main()

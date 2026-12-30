#!/usr/bin/env python3
"""The two instruments part by part: what the parts of a visit took in the full twin's days, beside what the fast model uses for the same part.

Usage: python3 -I compare_parts.py DB [DB ...] [--out parts.json]
For each run, from its thirteenth hour on (the first twelve let the engine find its rhythm):
  charge       minutes of each full charge after the plug-in, against the fast model's own curve for the same car, the same battery at the start and the same hour's air
  change       with a car already waiting: minutes from the power going off to the next car having the charger. Two more go by until its power flows
  drive home   minutes from the call to the gate
  broken       chargers out of work, on average at one time
  full hours   for each whole day from 6 AM: the hours in which at most one working charger stood open
A line for all runs together comes last. Reads only.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fast_model as f  # noqa: E402

RUN = "WITH r AS (SELECT sim_run_id AS run, sim_clock_start + interval '12 hours' AS t0, sim_clock_current AS t1 FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1)"
CHARGES = RUN + """
SELECT json_build_object('car', v.make || ' ' || v.model, 'kwh', v.battery_capacity_kwh, 'min', EXTRACT(EPOCH FROM o.ended_at - o.started_at) / 60, 'from', o.soc_start, 'to', o.soc_end, 'why', o.stopped_reason,
                         'hour', EXTRACT(HOUR FROM o.started_at AT TIME ZONE 'America/Chicago'))
  FROM ocpp_sessions o JOIN r ON o.sim_run_id = r.run JOIN vehicles v ON v.id = o.vehicle_id WHERE o.ended_at IS NOT NULL AND o.started_at > r.t0"""
CHANGES = RUN + """, s AS (SELECT o.*, lag(o.ended_at) OVER w AS free_at, lag(o.vehicle_id) OVER w AS car_before FROM ocpp_sessions o JOIN r ON o.sim_run_id = r.run WINDOW w AS (PARTITION BY o.stall_id ORDER BY o.started_at))
SELECT json_build_object('min', EXTRACT(EPOCH FROM s.started_at - s.free_at) / 60)
  FROM s CROSS JOIN r WHERE s.started_at > r.t0 AND s.car_before <> s.vehicle_id AND s.started_at < s.free_at + interval '30 minutes'
   AND (SELECT max(d.actual_return_at) FROM ottoq_vehicle_dispatches d WHERE d.vehicle_id = s.vehicle_id AND d.sim_run_id = r.run AND d.actual_return_at <= s.started_at) <= s.free_at - interval '1 minute'"""
HOME = RUN + """
SELECT json_build_object('min', EXTRACT(EPOCH FROM d.actual_return_at - d.returning_started_at) / 60) FROM ottoq_vehicle_dispatches d JOIN r ON d.sim_run_id = r.run WHERE d.actual_return_at > r.t0 AND d.returning_started_at IS NOT NULL"""
REST = RUN + """
SELECT json_build_object('run', r.run, 'days', EXTRACT(EPOCH FROM r.t1 - r.t0) / 86400, 'air', (SELECT avg(w.ambient_temp_c) FROM ottoq_weather_snapshots w WHERE w.sim_run_id = r.run AND w.sim_clock_at > r.t0),
                         'broken', (SELECT avg(30 - p.posts) FROM lab.plan_log p WHERE p.at > r.t0)) FROM r"""

FULL = RUN + """
SELECT json_build_object('day', trim(to_char((r.t0 + g.k * interval '1 day') AT TIME ZONE 'America/Chicago', 'Day')), 'hours', round(24.0 * count(*) FILTER (WHERE p.open_now <= 1) / count(*), 1))
  FROM r CROSS JOIN generate_series(0, 6) g(k) JOIN lab.plan_log p ON p.at >= r.t0 + g.k * interval '1 day' AND p.at < r.t0 + (g.k + 1) * interval '1 day'
 WHERE r.t1 >= r.t0 + (g.k + 1) * interval '1 day' - interval '2 minutes' GROUP BY g.k, r.t0 ORDER BY g.k"""


def ask(db: str, sql: str) -> list[dict]:
    env = {**os.environ, "PGOPTIONS": "-c default_transaction_read_only=on -c search_path=twin,ottoq,public,lab,extensions"}
    out = subprocess.run(["psql", "-h", "/var/tmp", "-p", "55433", "-U", "postgres", "-d", db, "-At", "-v", "ON_ERROR_STOP=1", "-c", sql], env=env, capture_output=True, text=True)
    if out.returncode:
        raise SystemExit(f"{db}: {out.stderr.strip()[:400]}")
    return [json.loads(x) for x in out.stdout.splitlines()]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dbs", nargs="+")
    ap.add_argument("--out")
    a = ap.parse_args()
    curve = {k: f.charge_minutes(*v) for k, v in f.MODELS.items()}
    until = lambda car, x: np.interp(x, range(101), curve[car])
    out, twin, model, changes, homes = [], 0.0, 0.0, [], []
    print("| run | days | air | full charges, minutes after the plug-in: full twin, fast model | ratio | changes of cars with one waiting | minutes from power off to power on | drives home | average, 5 / 50 / 95 in 100, minutes | chargers out of work |\n|---|---|---|---|---|---|---|---|---|---|")
    for db in a.dbs:
        rest = ask(db, REST)[0]
        slow = f.weather(float(rest["air"]), False, True)[1]                                  # by hour from midnight: how much longer a charge takes in that air
        pairs = [(float(x["min"]) - 2, (until(c, 100) - until(c, float(x["from"]))) * slow[int(float(x["hour"]))]) for x in ask(db, CHARGES)
                 if x["why"] == "completed" and float(x["to"]) >= 99.5 and float(x["from"]) < 60 and (c := f.model_of({"model": x["car"], "kwh": x["kwh"]}))]
        t, m = (sum(p[i] for p in pairs) for i in (0, 1))
        gap, home = [float(x["min"]) + 2 for x in ask(db, CHANGES)], [float(x["min"]) for x in ask(db, HOME)]
        twin, model, changes, homes = twin + t, model + m, changes + gap, homes + home
        five = [round(float(v)) for v in np.percentile(home, [5, 50, 95])]
        row = {"db": db, "run": rest["run"], "days": round(float(rest["days"]), 1), "air_c": round(float(rest["air"]), 1), "charges": len(pairs), "charge_twin_min": round(t / len(pairs), 1), "charge_fast_min": round(m / len(pairs), 1), "charge_ratio": round(t / m, 3),
               "changes": len(gap), "change_min": round(float(np.mean(gap)), 2) if gap else None, "homes": len(home), "home_min": round(float(np.mean(home)), 1), "home_5_50_95": five, "broken": round(float(rest["broken"]), 2), "full_hours": [{"day": x["day"], "hours": float(x["hours"])} for x in ask(db, FULL)]}
        out.append(row)
        print(f"| `{row['run'][:8]}` | {row['days']} | {row['air_c']} °C | {row['charges']}: {row['charge_twin_min']}, {row['charge_fast_min']} | {row['charge_ratio']} | {row['changes']} | {row['change_min'] or 'no car waited'} | {row['homes']} | {row['home_min']}, {' / '.join(map(str, five))} | {row['broken']} |")
    r, days = f.Rules(), sum(x["days"] for x in out)
    total = {"charges": sum(x["charges"] for x in out), "charge_ratio": round(twin / model, 3), "changes": len(changes), "change_min": round(float(np.mean(changes)), 2) if changes else None, "homes": len(homes), "home_min": round(float(np.mean(homes)), 1), "days": round(days, 1),
             "broken": round(sum(x["broken"] * x["days"] for x in out) / days, 2), "change_fast_min": r.before_charge + r.after_charge}
    print(f"\nTogether, {total['days']} days: {total['charges']} full charges took {total['charge_ratio']} times the fast model's minutes. {total['changes']} changes of cars took {total['change_min']} minutes from power off to power on, and {total['change_fast_min']:g} in the fast model. "
          f"{total['homes']} drives home took {total['home_min']} minutes. {total['broken']} chargers were out of work at a time.")
    if a.out:
        json.dump({"together": total, "runs": out}, open(a.out, "w"), indent=1)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Many cars at once: how long the called cars waited, and what it did to everybody else.

Reads a kept replica that continue_day.py --surge made: N of the emptiest cars on the road were all called home in one minute, on top of
a normal day. A wait is that of score_day.py: from the gate to the start of the car's first charge, less the minutes it was in a wash or a
service bay on the way, plus the minutes it stood parked in the city at its calling line. For the called cars, and for every other car
that reached the gate from that minute on: how many, the average, 95 of 100, the longest, and how many started within 10 and 30 minutes.
"clear" is the minutes from the call until the last wait over 30 minutes began its charge: when the depot is itself again.
(Until 2026-12-30 the minutes in a bay counted: a car under repair for 40 minutes read as one that had waited for a charger, hours after the crowd was served.)

Usage: /var/tmp/ottoq_lab_venv/bin/python -I surge_read.py DB [DB ...] [--out surge.jsonl]          Reads the replica only; adds a line a replica to the file
"""
from __future__ import annotations

import argparse
import json
import math
import os
from zoneinfo import ZoneInfo

import psycopg

HERE = os.path.dirname(os.path.abspath(__file__))
CT, TWIN, LIMIT = ZoneInfo("America/Chicago"), "11111111-1111-1111-1111-111111111111", 30.0
ROWS = """
SELECT d.vehicle_id::text, d.returning_started_at, d.actual_return_at, s.dispatch_id IS NOT NULL AS surge, s.soc,
       (SELECT min(c.started_at) FROM ocpp_sessions c WHERE c.sim_run_id = d.sim_run_id AND c.vehicle_id = d.vehicle_id AND c.started_at >= d.actual_return_at) AS plug,
       COALESCE((SELECT q.parked_min FROM lab.at_line q WHERE q.dispatch_id = d.dispatch_id), 0) AS parked
  FROM ottoq_vehicle_dispatches d LEFT JOIN lab.surge s USING (dispatch_id)
 WHERE d.sim_run_id = %s AND (s.dispatch_id IS NOT NULL OR d.actual_return_at >= %s)"""

# who stood on which stall, from the minute of the call on
SEATS = """
SELECT entity_id::text, sim_clock_at, payload->'diff'->'current_vehicle_id'->>'from', payload->'diff'->'current_vehicle_id'->>'to'
  FROM ottoq_events WHERE entity_type = 'stall' AND event_type = 'stall.state_changed' AND payload->'diff' ? 'current_vehicle_id' AND sim_clock_at >= %s ORDER BY event_seq"""


def shape(w: list[float]) -> dict:
    w = sorted(w)
    return {"n": 0} if not w else {"n": len(w), "avg": round(sum(w) / len(w), 1), "p95": round(w[math.ceil(0.95 * len(w)) - 1], 1), "max": round(w[-1], 1),
                                   "within_10": sum(x <= 10 for x in w), "within_30": sum(x <= LIMIT for x in w)}


def read(db: str) -> dict:
    with psycopg.connect(host="/var/tmp", port=55433, user="postgres", dbname=db) as c:
        c.execute("SET default_transaction_read_only = on")
        run, now = c.execute("SELECT sim_run_id, sim_clock_current FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1").fetchone()
        at = c.execute("SELECT max(at) FROM lab.surge").fetchone()[0]
        fleet = c.execute("SELECT count(*) FROM vehicles WHERE home_depot_id = %s AND category = 'autonomous'", (TWIN,)).fetchone()[0]
        rows = c.execute(ROWS, (run, at)).fetchall()
        bays = {x for x, in c.execute("SELECT id::text FROM stalls WHERE stall_type::text IN ('service_bay', 'wash_bay', 'detail_bay')")}
        here, stood = {}, {}                           # a bay -> (its car, since when), and a car -> its stays in a bay
        for stall, t, old, new in c.execute(SEATS, (at,)):
            if stall in bays:
                if old and here.get(stall, ("",))[0] == old:
                    stood.setdefault(old, []).append((here.pop(stall)[1], t))
                if new:
                    here[stall] = (new, t)
        for car, t in here.values():
            stood.setdefault(car, []).append((t, now))
        out = c.execute("SELECT count(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s AND dispatched_at <= %s AND (returning_started_at IS NULL OR returning_started_at >= %s)", (run, at, at)).fetchone()[0]
        rules = {k.removeprefix("lab_"): float(v) for k, v in c.execute("""SELECT c.param_key, COALESCE(p.param_value, c.default_value) FROM ottoq_policy_param_catalog c
                     LEFT JOIN ottoq_policy_params p ON p.param_key = c.param_key AND p.scope_type = 'run' AND p.scope_id = %s WHERE c.param_key LIKE 'lab\\_%%' ORDER BY 1""", (run,))}
    mins = lambda a, b: (b - a).total_seconds() / 60
    called, others, late = [], [], [at]
    for car, turned, gate, surge, soc, plug, parked in rows:
        if gate is None:
            continue
        end = plug or now                              # still in line at the end: the wait so far
        w = mins(gate, end) - sum(max(0.0, mins(max(a, gate), min(b, end))) for a, b in stood.get(car, [])) + float(parked)
        if plug is None and w <= LIMIT:
            continue                                   # came in the last half hour, or for no charge
        (called if surge else others).append(w)
        if w > LIMIT:
            late.append(plug or now)
    s = [r for r in rows if r[3]]
    return {"db": db, "run": str(run), "rules": rules, "fleet": fleet, "out_at_call": out, "called_at": at.astimezone(CT).strftime("%Y-%m-%d %H:%M CT"), "until": now.astimezone(CT).strftime("%Y-%m-%d %H:%M CT"),
            "surge_cars": len(s), "battery_when_called": round(sum(float(r[4]) for r in s) / max(1, len(s)), 1), "home_min": round(sum(mins(r[1], r[2]) for r in s if r[1] and r[2]) / max(1, sum(1 for r in s if r[1] and r[2])), 1),
            "never_arrived": sum(r[2] is None for r in s), "called": shape(called), "others": shape(others), "clear_min": round(mins(at, max(late))), "still_waiting": sum(r[5] is None and r[2] is not None and mins(r[2], now) > LIMIT for r in rows)}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("db", nargs="+")
    ap.add_argument("--out", default=os.path.join(HERE, "surge.jsonl"))
    a = ap.parse_args()
    for db in a.db:
        r = read(db)
        with open(a.out, "a") as f:
            f.write(json.dumps(r) + "\n")
        print(json.dumps({k: v for k, v in r.items() if k != "rules"}, indent=1))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Go on with a kept lab day from the minute it stopped, on a copy of it: one long lead-in, many what-ifs from the same instant.

The surge question ("what if 60 cars come home at once?") needs a fleet that has worked a normal day until 5 PM. Playing those 23
hours again for every size of surge would cost a day of engine time; here the day is played once (run_p4.sh ... --ticks 1379), its
replica is copied for each size, and only the hours after the surge are played.

Usage: /var/tmp/ottoq_lab_venv/bin/python -I continue_day.py FROM_DB TO_TAG --ticks N [--surge CARS] [--sql FILE ...] [--set key=value ...]
  FROM_DB   a kept replica nobody is using. It is not changed
  TO_TAG    the copy is FROM_DB with this tag added. With - there is no copy: the run goes on where it is (a weekend that goes on to a whole week)
  --surge   that many of the emptiest cars on the road are called home in the first tick (surge_now.sql)
  --sql     lab files run on the copy before the first tick; --set: run-scoped dials set after them
The step of the clock is the one the day was started with. Touches the lab server only.
"""
from __future__ import annotations

import argparse
import os
import sys
import time

import psycopg

HERE = os.path.dirname(os.path.abspath(__file__))
HOST, PORT = os.environ.get("LAB_HOST", "/var/tmp"), int(os.environ.get("LAB_PORT", "55433"))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("tag")
    ap.add_argument("--ticks", type=int, required=True)
    ap.add_argument("--surge", type=int, default=0, metavar="CARS")
    ap.add_argument("--sql", action="append", default=[])
    ap.add_argument("--set", action="append", default=[], metavar="key=value")
    a = ap.parse_args()
    here = a.tag == "-"
    db = a.source if here else f"{a.source}_{a.tag}"
    if not a.source.startswith("ottoq_cap_") or len(db) > 63:
        sys.exit(f"not a lab replica, or a name over 63 letters: {db}")
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname="postgres", autocommit=True) as admin:
        if not here:
            if admin.execute("SELECT count(*) FROM pg_database WHERE datname = %s", (db,)).fetchone()[0]:
                sys.exit(f"{db} is there already")
            admin.execute(f'CREATE DATABASE "{db}" TEMPLATE "{a.source}" STRATEGY FILE_COPY')
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        run, clock = c.execute("SELECT sim_run_id, sim_clock_current FROM ottoq_sim_runs WHERE run_by = 'ab_harness' AND status = 'running' ORDER BY started_at DESC LIMIT 1").fetchone()
        c.execute("SELECT set_config('lab_dial.epoch', '1', false)")       # this session remembers the dials it reads (p4_quick.sql)
        if a.surge:
            c.execute("SELECT set_config('lab.surge_cars', %s, false)", (str(a.surge),))
        for f in ([os.path.join(HERE, "surge_now.sql")] if a.surge else []) + a.sql:
            c.execute(open(f).read())
        for kv in a.set:
            k, _, v = kv.partition("=")
            c.execute("""INSERT INTO ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', %s, %s, %s, 'continue_day.py')
                         ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value, updated_by = EXCLUDED.updated_by""", (run, k, float(v)))
        c.commit()
        print(f"{db}: run {run} goes on from {clock}", flush=True)
        t0 = time.time()
        for k in range(a.ticks):
            if c.execute("SELECT status FROM ottoq_sim_runs WHERE sim_run_id = %s", (run,)).fetchone()[0] != "running":
                break
            c.execute("SELECT count(*) FROM public.ottoq_sim_advance_tick(%s)", (run,))
            c.commit()
            if (k + 1) % 12 == 0:
                print(f"tick {k + 1}/{a.ticks} at {time.time() - t0:.0f} s", flush=True)
        end = c.execute("SELECT sim_clock_current FROM ottoq_sim_runs WHERE sim_run_id = %s", (run,)).fetchone()[0]
        print(f"done at {end} in {time.time() - t0:.0f} s; error None", flush=True)


if __name__ == "__main__":
    main()

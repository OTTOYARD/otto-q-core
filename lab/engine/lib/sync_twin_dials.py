#!/usr/bin/env python3
"""Set a lab database's twin-depot dials to a recorded reading of production's (export/<date>/twin_depot_dials.json).

A finished change is switched on at the twin depot by setting its dial at depot scope (CLAUDE.md rule 12), often by
hand and not by a migration file, so a lab advanced from migration files alone (advance_from_repo.py) runs with
switches production has since turned on still off. This writes the recorded settings and removes none; a dial the lab
holds and the reading does not is listed and left.

  /var/tmp/ottoq_lab_venv/bin/python -I lab/engine/lib/sync_twin_dials.py --db ottoq_lab \
      --dials lab/engine/export/2026-12-29/twin_depot_dials.json
Nothing here touches production.
"""
import argparse
import json
import os
import re

import psycopg

TWIN = "11111111-1111-1111-1111-111111111111"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default=os.environ.get("LAB_DB", "ottoq_lab"))
    ap.add_argument("--host", default=os.environ.get("LAB_HOST", "/var/tmp"))
    ap.add_argument("--port", type=int, default=int(os.environ.get("LAB_PORT", "55433")))
    ap.add_argument("--dials", required=True)
    a = ap.parse_args()
    if not re.match(r"^ottoq_(lab|cap|cur)", a.db):
        raise SystemExit(f"refusing: {a.db} is not a lab database")
    rec = json.load(open(a.dials))
    want = {k: float(v) for k, v in rec["dials"].items()}
    by = f"lab: production's reading of {rec['read_at_utc']}"
    with psycopg.connect(host=a.host, port=a.port, user="postgres", dbname=a.db) as c:
        have = {k: float(v) for k, v in c.execute(
            "SELECT param_key, param_value FROM ottoq_policy_params WHERE scope_type = 'depot' AND scope_id = %s", (TWIN,))}
        added = {k: v for k, v in want.items() if k not in have}
        changed = {k: [have[k], v] for k, v in want.items() if k in have and have[k] != v}
        for k, v in want.items():
            c.execute("""INSERT INTO ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
                         VALUES ('depot', %s, %s, %s, %s)
                         ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE
                           SET param_value = EXCLUDED.param_value, updated_by = EXCLUDED.updated_by
                         WHERE ottoq_policy_params.param_value IS DISTINCT FROM EXCLUDED.param_value""", (TWIN, k, v, by))
        c.commit()
    print(json.dumps({"db": a.db, "added": added, "changed": changed,
                      "lab_only_left_as_is": sorted(set(have) - set(want)), "total_now": len(set(have) | set(want))}))


if __name__ == "__main__":
    main()

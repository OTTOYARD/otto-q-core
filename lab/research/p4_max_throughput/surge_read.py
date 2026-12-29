"""Read the surge cohort out of a kept replica: the cars the surge rung called home in one tick (surge_return.sql).
Wait = arrival at the gate to the start of the car's first charge session after it. Appends one line to surge.jsonl."""
import json, sys, psycopg
SQL = """
WITH run AS (SELECT sim_run_id FROM ottoq_sim_runs ORDER BY started_at DESC LIMIT 1),
c AS (SELECT d.vehicle_id, d.returning_started_at, d.actual_return_at, (d.return_evidence->>'soc_at_decision')::numeric AS soc
        FROM ottoq_vehicle_dispatches d, run
       WHERE d.sim_run_id = run.sim_run_id
         AND COALESCE(d.return_evidence->>'surge', d.return_evidence#>>'{recall_evidence,surge}') = 'true'),
w AS (SELECT c.*, (SELECT min(s.started_at) FROM ocpp_sessions s, run
                    WHERE s.sim_run_id = run.sim_run_id AND s.vehicle_id = c.vehicle_id AND s.started_at >= c.actual_return_at) AS plug
        FROM c)
SELECT (SELECT sim_run_id::text FROM run), count(*), min(returning_started_at)::text, round(avg(soc),1),
       count(*) FILTER (WHERE actual_return_at IS NULL), count(*) FILTER (WHERE actual_return_at IS NOT NULL AND plug IS NULL),
       round(avg(extract(epoch FROM plug - actual_return_at)/60)::numeric,1),
       percentile_cont(0.5) WITHIN GROUP (ORDER BY extract(epoch FROM plug - actual_return_at)/60),
       percentile_cont(0.95) WITHIN GROUP (ORDER BY extract(epoch FROM plug - actual_return_at)/60),
       max(extract(epoch FROM plug - actual_return_at)/60),
       count(*) FILTER (WHERE plug - actual_return_at <= interval '10 min'),
       count(*) FILTER (WHERE plug - actual_return_at <= interval '30 min'),
       count(*) FILTER (WHERE plug - actual_return_at <= interval '60 min'),
       round(avg(extract(epoch FROM actual_return_at - returning_started_at)/60)::numeric,1)
  FROM w"""
K = ["run", "surge_cars", "called_at", "battery_when_called", "never_arrived", "arrived_never_plugged", "wait_mean", "wait_p50",
     "wait_p95", "wait_max", "within_10", "within_30", "within_60", "trip_home_min"]
for db in sys.argv[1:]:
    with psycopg.connect(f"host=/var/tmp port=55433 user=postgres dbname={db}") as c:
        r = dict(zip(K, c.execute(SQL).fetchone())); r["db"] = db
        r["fleet"] = c.execute("SELECT count(*) FROM vehicles WHERE home_depot_id='11111111-1111-1111-1111-111111111111' AND category='autonomous'").fetchone()[0]
    r = {k: (float(v) if hasattr(v, "as_tuple") else v) for k, v in r.items()}
    open(__file__.rsplit("/", 1)[0] + "/surge.jsonl", "a").write(json.dumps(r) + "\n"); print(json.dumps(r))

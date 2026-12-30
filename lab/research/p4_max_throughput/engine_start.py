#!/usr/bin/env python3
"""Export a finished lab day so the fast model can be checked against it like for like.

Writes one JSON file: every car's model, battery and place at the start of the measured day (6 AM CT, 24 hours before the
run ends). fast_model.py's `check` starts from the same cars and must land on the engine's answers for the day that follows
(scores.jsonl holds those).

Usage: /var/tmp/ottoq_lab_venv/bin/python -I engine_start.py <replica database> <out.json>
Reads only.
"""
import json
import sys

import psycopg

# a car that is out reports its battery in packets; a car inside has the battery its last charge left, or, if it has not
# charged since it came in, the battery it came in with (its last packet)
START = """
WITH r AS (SELECT sim_run_id run FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1),
v AS (SELECT id, make || ' ' || model AS model, battery_capacity_kwh AS kwh FROM vehicles
       WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous')
SELECT v.model, v.kwh, p.soc_pct, o.dispatched_at, o.returning_started_at, l.actual_return_at,
       s.started_at, s.ended_at, s.soc_start, s.soc_end, w.done_at, n.next_wash, x.next_out, b.kind
  FROM v CROSS JOIN r
  LEFT JOIN LATERAL (SELECT soc_pct FROM ottoq_telemetry_packets t WHERE t.vehicle_id = v.id AND t.sim_run_id = r.run
        AND t.sim_clock_at <= %(at)s AND t.soc_pct IS NOT NULL ORDER BY t.sim_clock_at DESC LIMIT 1) p ON true
  LEFT JOIN LATERAL (SELECT dispatched_at, returning_started_at FROM ottoq_vehicle_dispatches d WHERE d.vehicle_id = v.id
        AND d.sim_run_id = r.run AND d.dispatched_at <= %(at)s AND (d.actual_return_at IS NULL OR d.actual_return_at > %(at)s)
        ORDER BY d.dispatched_at DESC LIMIT 1) o ON true
  LEFT JOIN LATERAL (SELECT max(actual_return_at) AS actual_return_at FROM ottoq_vehicle_dispatches d WHERE d.vehicle_id = v.id
        AND d.sim_run_id = r.run AND d.actual_return_at <= %(at)s) l ON true
  LEFT JOIN LATERAL (SELECT started_at, ended_at, soc_start, soc_end FROM ocpp_sessions c WHERE c.vehicle_id = v.id
        AND c.started_at <= %(at)s ORDER BY c.started_at DESC LIMIT 1) s ON true
  LEFT JOIN LATERAL (SELECT min(dispatched_at) AS next_out FROM ottoq_vehicle_dispatches d WHERE d.vehicle_id = v.id
        AND d.sim_run_id = r.run AND d.dispatched_at > %(at)s) x ON true
  LEFT JOIN LATERAL (SELECT max(upper(b.during)) AS done_at FROM ottoq_stall_bookings b JOIN stalls z ON z.id = b.stall_id
        WHERE b.vehicle_id = v.id AND b.sim_run_id = r.run AND z.stall_type = 'wash_bay' AND b.state = 'done'
          AND upper(b.during) <= %(at)s) w ON true
  LEFT JOIN LATERAL (SELECT min(lower(b.during)) AS next_wash FROM ottoq_stall_bookings b JOIN stalls z ON z.id = b.stall_id
        WHERE b.vehicle_id = v.id AND b.sim_run_id = r.run AND z.stall_type = 'wash_bay' AND b.state = 'done'
          AND lower(b.during) > %(at)s) n ON true
  LEFT JOIN LATERAL (SELECT z.stall_type::text AS kind FROM ottoq_stall_bookings b JOIN stalls z ON z.id = b.stall_id
        WHERE b.vehicle_id = v.id AND b.sim_run_id = r.run AND z.stall_type IN ('wash_bay', 'service_bay')
          AND b.during @> %(at)s::timestamptz LIMIT 1) b ON true
"""


def main() -> None:
    db, out = sys.argv[1], sys.argv[2]
    with psycopg.connect(host="/var/tmp", port=55433, user="postgres", dbname=db) as c:
        c.execute("SET default_transaction_read_only = on")
        # 24 hours before the end: score_day.py measures those same hours
        at = c.execute("SELECT sim_clock_current - interval '24 hours' FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1").fetchone()[0]
        rows = c.execute(START, {"at": at}).fetchall()
        target = float(c.execute("SELECT percentile_disc(0.5) WITHIN GROUP (ORDER BY target_soc) FROM vehicles WHERE category = 'autonomous'").fetchone()[0])
    cars = []
    for model, kwh, soc, left, turned, back, s0, s1, a, b, washed, wash_next, next_out, bay in rows:
        soc = float(soc if soc is not None else 50)
        if left is not None:
            place = "home" if turned is not None and turned <= at else "out"
        else:
            charged = s0 is not None and (back is None or s0 >= back)
            if charged and s1 is not None and s1 <= at:
                soc, place = float(b), "ready"
            elif charged:
                part = (at - s0) / ((s1 or at) - s0) if s1 and s1 > s0 else 0.5
                soc, place = float(a) + part * (float(b if b is not None else target) - float(a)), "charging"
            else:
                place = "waiting for a post" if soc < target - 3 else "ready"
            if bay is not None:
                place = "washing" if bay == "wash_bay" else "in service"
            elif place == "ready" and wash_next is not None and (next_out is None or wash_next < next_out):
                place = "waiting for a wash"
        cars.append(dict(model=model, kwh=float(kwh), soc=round(soc, 1), place=place,
                         out_min=None if left is None else round((at - left).total_seconds() / 60),
                         washed_min=None if washed is None else round((at - washed).total_seconds() / 60)))
    json.dump(dict(db=db, at=at.isoformat(), target=target, cars=cars), open(out, "w"), indent=0)
    n: dict = {}
    for x in cars:
        n.setdefault(x["place"], []).append(x["soc"])
    print(db, at, len(cars), {k: (len(v), round(sum(v) / len(v), 1)) for k, v in n.items()})


if __name__ == "__main__":
    main()

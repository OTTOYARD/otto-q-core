#!/usr/bin/env python3
"""Export a finished lab day so the fast model can be checked against it like for like.

Writes one JSON file: every car's model, battery, place, the dirt on its sensors, its own thirst and its own charging speed at the start of the measured day (6 AM CT: 24 hours before the
run ends, or the instant given, for the first days of a weekend). fast_model.py's `check` starts from the same cars and must land on the engine's answers for the day that follows
(scores.jsonl holds those).

Usage: /var/tmp/ottoq_lab_venv/bin/python -I engine_start.py <replica database> <out.json> [2026-09-18T11:00:00+00:00]
Reads only.
"""
import json
import sys

import psycopg

# a car that is out reports its battery in packets; a car inside has the battery its last charge left, or, if it has not
# charged since it came in, the battery it came in with (its last packet)
START = """
WITH r AS (SELECT sim_run_id run, sim_clock_start began FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1),
v AS (SELECT id, make || ' ' || model AS model, battery_capacity_kwh AS kwh, COALESCE(NULLIF(config->>'soil_rate', '')::numeric, 1) AS rate,
              NULLIF(config->>'consumption_scalar', '')::numeric AS use, NULLIF(config->>'charge_curve_scalar', '')::numeric AS speed FROM vehicles
       WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous')
SELECT v.model, v.kwh, p.soc_pct, o.dispatched_at, o.returning_started_at, l.actual_return_at,
       s.started_at, s.ended_at, s.soc_start, s.soc_end, w.done_at, n.next_wash, x.next_out, b.kind, q.soil, q.rate, pr.wash_interval_h, pr.last_wash_at, vb.came, vb.before, r.began, v.use, v.speed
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
  LEFT JOIN vehicle_need_profile pr ON pr.vehicle_id = v.id
  LEFT JOIN LATERAL (SELECT max(actual_return_at) AS came, (array_agg(actual_return_at ORDER BY actual_return_at DESC))[2] AS before FROM ottoq_vehicle_dispatches d WHERE d.vehicle_id = v.id
        AND d.sim_run_id = r.run AND d.actual_return_at <= n.next_wash) vb ON true
  LEFT JOIN LATERAL (SELECT z.stall_type::text AS kind FROM ottoq_stall_bookings b JOIN stalls z ON z.id = b.stall_id
        WHERE b.vehicle_id = v.id AND b.sim_run_id = r.run AND z.stall_type IN ('wash_bay', 'service_bay')
          AND b.during @> %(at)s::timestamptz LIMIT 1) b ON true
  -- the dirt that OTTO-Q read when it last looked at the car on this trip. A car that is here is clean, or will be before it leaves
  LEFT JOIN LATERAL (SELECT v.rate, (SELECT (k.inputs->>'soil')::numeric FROM ottoq_recall_decisions k WHERE k.vehicle_id = v.id AND k.sim_run_id = r.run
        AND k.decided_at_sim <= %(at)s AND k.decided_at_sim >= o.dispatched_at ORDER BY k.decided_at_sim DESC LIMIT 1) AS soil) q ON true
"""


def washed_ago(at, washed, wash_next, every, last, came, before, began) -> int | None:
    """Minutes since the car's last wash. The run writes over the start's own figure when it washes the car, so for a car whose first wash came later it is read from that wash: it is due from 0.83 of the car's own
    interval and done on the first visit after that, so at the visit it was between that age and the same age and the time since the visit before."""
    minutes = lambda a, b: (a - b).total_seconds() / 60
    if washed is not None:
        return round(minutes(at, washed))
    if wash_next is None:
        return None if last is None else round(minutes(at, last))      # no wash in the whole run: the start's own figure still stands
    if came is None or every is None:
        return None
    least = 0.83 * 60 * float(every) - minutes(came, at)
    return round(max(minutes(at, began), least + minutes(came, max(before or began, began)) / 2))


def main() -> None:
    db, out = sys.argv[1], sys.argv[2]
    with psycopg.connect(host="/var/tmp", port=55433, user="postgres", dbname=db) as c:
        c.execute("SET default_transaction_read_only = on")
        # 24 hours before the end: score_day.py measures those same hours
        at = c.execute("SELECT COALESCE(%s::timestamptz, sim_clock_current - interval '24 hours') FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1", (sys.argv[3] if len(sys.argv) > 3 else None,)).fetchone()[0]
        rows = c.execute(START, {"at": at}).fetchall()
        target = float(c.execute("SELECT percentile_disc(0.5) WITHIN GROUP (ORDER BY target_soc) FROM vehicles WHERE category = 'autonomous'").fetchone()[0])
    cars = []
    for model, kwh, soc, left, turned, back, s0, s1, a, b, washed, wash_next, next_out, bay, soil, rate, every, last, came, before, began, use, speed in rows:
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
                         washed_min=washed_ago(at, washed, wash_next, every, last, came, before, began), wash_h=float(every or 0),
                         soil=round(float(soil or 0), 4), soil_rate=round(float(rate), 4),
                         use=round(float(use or 0), 4), speed=round(float(speed or 0), 4)))      # its own thirst and charging speed, as the engine drew them. The files of days before rules 10 that were not made again have no dirt: fast_model.py draws it
    json.dump(dict(db=db, at=at.isoformat(), target=target, cars=cars), open(out, "w"), indent=0)
    n: dict = {}
    for x in cars:
        n.setdefault(x["place"], []).append(x["soc"])
    print(db, at, len(cars), {k: (len(v), round(sum(v) / len(v), 1)) for k, v in n.items()})


if __name__ == "__main__":
    main()

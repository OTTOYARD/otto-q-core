#!/usr/bin/env python3
"""Read one finished lab day (a replica kept by p2_capacity/capacity_day.py --keep) as a throughput record.

p2_capacity's readers answer "how many charged within the contract wait". The question here is the whole shape of a
day at a fleet size: how many cars the depot took in and sent out ready, hour by hour and in its best half hour, how
long each waited for a post from the gate, how long each was in the depot, how deep the line for a post stood through
the day, and whether the line was still growing when the day ended (a depot past its capacity does not send cars out
short, rule 9; it keeps them, so the count still inside at the end is the measure of "broken").

Every visit is read the way p2_capacity/steady_state.py reads it, and for the same reasons:
  - the wait and the turnaround run from the car's arrival at the GATE, not from the call home (G522);
  - a visit the twin opened while its car was still out at work, and which never departed, is not a visit (G520).
The window for rates and waits is the day past its start-up and early enough to finish (--skip-h 3 --tail-h 1 of a
24-hour day, as the capacity curve of 2026-11-06 was read); whole-day counts are given beside it.

Usage:
  /var/tmp/ottoq_lab_venv/bin/python -I lab/research/p4_max_throughput/read_day.py DB [DB ...] [--out days.jsonl]
Reads only. Nothing here touches production.
"""
from __future__ import annotations

import argparse
import json
import math
import os
from collections import Counter
from datetime import datetime, timedelta

import psycopg

HOST, PORT = os.environ.get("LAB_HOST", "/var/tmp"), int(os.environ.get("LAB_PORT", "55433"))
HERE = os.path.dirname(os.path.abspath(__file__))
TWIN = "11111111-1111-1111-1111-111111111111"

VISITS_SQL = """
WITH r AS (SELECT sim_run_id AS run FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1),
o0 AS (SELECT x.* FROM r, public.ottoq_visit_outcomes(r.run) x),
st AS (  -- each car's state changes, once
  SELECT e.entity_id AS vehicle_id, e.sim_clock_at AS at, e.event_seq,
         COALESCE(e.payload->>'to', e.payload->'diff'->'current_state'->>'to') AS to_state
    FROM ottoq_events e
   WHERE e.entity_type = 'vehicle' AND e.event_type = 'vehicle.state_changed'
     AND (e.payload ? 'to' OR e.payload->'diff' ? 'current_state')),
o AS (SELECT o0.*,
             (SELECT s.to_state FROM st s WHERE s.vehicle_id = o0.vehicle_id AND s.at <= o0.arrived_at
               ORDER BY s.at DESC, s.event_seq DESC LIMIT 1) AS state_at_open
        FROM o0),
sla AS (SELECT DISTINCT ON (s.fleet_operator_id) s.fleet_operator_id, s.max_queue_wait_minutes
          FROM ottoq_fleet_operator_slas s WHERE s.status = 'active' ORDER BY s.fleet_operator_id, s.version DESC)
SELECT o.visit_id, o.vehicle_id, fo.name AS owner, sla.max_queue_wait_minutes AS contract_wait,
       o.arrived_at AS called_at, o.departed_at, o.due_at, o.on_time, o.soc_out, o.target_soc,
       o.needed_open_at_departure, o.in_depot_at_horizon, o.state_at_open,
       -- a car already inside when its visit opened is at the gate from the start. Read FIRST here (steady_state.py
       -- reads it second): a boot visit of a car already charging that the twin never closed would otherwise take the
       -- gate arrival of that car's NEXT trip home, hours later, and read as a negative wait (5 of 418 visits on the
       -- 116-car day of 2026-12-29).
       CASE WHEN o.state_at_open NOT IN ('deployed', 'en_route_to_depot', 'en_route_to_deployment', 'offline',
                                         'tow_requested') THEN o.arrived_at
            ELSE (SELECT min(s.at) FROM st s WHERE s.vehicle_id = o.vehicle_id AND s.to_state = 'arrived_at_gate'
                     AND s.at >= o.arrived_at AND (o.departed_at IS NULL OR s.at <= o.departed_at)) END AS gate_at,
       (SELECT min(s.started_at) FROM ocpp_sessions s, r
         WHERE s.sim_run_id = r.run AND s.vehicle_id = o.vehicle_id AND s.started_at >= o.arrived_at
           AND (o.departed_at IS NULL OR s.started_at <= o.departed_at)) AS plugged_at,
       (SELECT sum(s.energy_delivered_kwh) FROM ocpp_sessions s, r
         WHERE s.sim_run_id = r.run AND s.vehicle_id = o.vehicle_id AND s.started_at >= o.arrived_at
           AND (o.departed_at IS NULL OR s.started_at <= o.departed_at)) AS kwh,
       -- the visit still owes its car a charge (a car parked overnight with nothing left to do is not in line)
       EXISTS (SELECT 1 FROM ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                WHERE vn.visit_id = o.visit_id AND a->>'svc' = 'charge'
                  AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')) AS charge_open
  FROM o JOIN vehicles v ON v.id = o.vehicle_id
  JOIN fleet_operators fo ON fo.id = v.fleet_operator_id
  LEFT JOIN sla ON sla.fleet_operator_id = v.fleet_operator_id
 WHERE NOT (o.departed_at IS NULL AND o.state_at_open IN ('deployed', 'en_route_to_deployment'))   -- G520
 ORDER BY o.arrived_at, o.visit_id
"""

SESSIONS_SQL = """
SELECT s.started_at, COALESCE(s.ended_at, r.sim_clock_current) AS ended_at, s.energy_delivered_kwh, s.status
  FROM ocpp_sessions s JOIN ottoq_sim_runs r ON r.sim_run_id = s.sim_run_id
 WHERE r.run_by = 'ab_harness' ORDER BY 1
"""

BOOKED_SQL = """
SELECT s.stall_type::text AS kind, count(DISTINCT k.vehicle_id) AS cars, count(*) AS bookings,
       round(sum(extract(epoch FROM (LEAST(upper(k.during), r.sim_clock_current) - lower(k.during))) / 60.0)::numeric, 0) AS minutes
  FROM ottoq_stall_bookings k JOIN stalls s ON s.id = k.stall_id
  JOIN ottoq_sim_runs r ON r.sim_run_id = k.sim_run_id
 WHERE r.run_by = 'ab_harness' AND k.state IN ('active', 'done', 'interrupted') AND s.depot_id = %(depot)s
 GROUP BY 1 ORDER BY 1
"""


def pct(xs: list[float], q: float) -> float | None:
    """Nearest-rank percentile: a wait some car actually had (load/README.md's rule)."""
    if not xs:
        return None
    s = sorted(xs)
    return round(s[min(len(s) - 1, max(0, math.ceil(q * len(s)) - 1))], 1)


def minutes(a: datetime | None, b: datetime | None) -> float | None:
    return None if a is None or b is None else (b - a).total_seconds() / 60.0


def best_window(times: list[datetime], width_min: float) -> dict:
    """The most events inside any window of that width, and when it began."""
    ts = sorted(t for t in times if t is not None)
    best, at, j = 0, None, 0
    for i, t in enumerate(ts):
        while ts[i] - ts[j] >= timedelta(minutes=width_min):
            j += 1
        if i - j + 1 > best:
            best, at = i - j + 1, ts[j]
    return {"count": best, "from": at.isoformat() if at else None}


def post_states(db: str) -> dict:
    """What the posts were doing each 5-minute tick (post_states.sql), summed: over the whole day, and over the ticks
    when at least one car was waiting for its first charge (the posts' real capacity when it mattered)."""
    with open(os.path.join(HERE, "post_states.sql")) as f:
        sql = f.read()
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        rows = [r[0] for r in c.execute(sql).fetchall()]
    keys = ("charging", "held_not_charging", "reserved_empty", "free_after_fault", "free")

    def avg(rs: list[dict]) -> dict:
        return {k: round(sum(r[k] for r in rs) / len(rs), 1) for k in keys} if rs else {}
    waited = [r for r in rows if r["waiting"] > 0]
    deep = [r for r in rows if r["waiting"] >= 5]
    return {"ticks": len(rows), "mean_posts_all_day": avg(rows),
            "ticks_a_car_waited": len(waited), "mean_posts_while_a_car_waited": avg(waited),
            "ticks_5_or_more_waited": len(deep), "mean_posts_while_5_or_more_waited": avg(deep),
            "every_30_min": [{k: r[k] for k in ("waiting",) + keys} for r in rows[::6]]}


UPTIME_SQL = """
WITH r0 AS (SELECT sim_run_id, sim_clock_start AS t0, sim_clock_current AS t1 FROM ottoq_sim_runs
            WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1),
r AS (  -- d0: where the run's last day begins (a two-day run is read on its second day)
  SELECT r0.*, t0 + make_interval(hours => 24 * GREATEST(0, ceil(extract(epoch FROM (t1 - t0)) / 86400.0)::int - 1)) AS d0 FROM r0),
st AS (SELECT e.entity_id AS vehicle_id, e.sim_clock_at AS at, e.event_seq,
              COALESCE(e.payload->>'to', e.payload->'diff'->'current_state'->>'to') AS to_state,
              COALESCE(e.payload->>'from', e.payload->'diff'->'current_state'->>'from') AS from_state
         FROM ottoq_events e, r
        WHERE e.entity_type = 'vehicle' AND e.event_type = 'vehicle.state_changed'
          AND (e.payload ? 'to' OR e.payload->'diff' ? 'current_state')
          AND e.entity_id IN (SELECT id FROM vehicles WHERE home_depot_id = %(depot)s)),
seg AS (  -- each car's stretches in one state, the first from the run's start in the state its first change left
  SELECT vehicle_id, to_state AS state, at AS a,
         lead(at) OVER (PARTITION BY vehicle_id ORDER BY at, event_seq) AS b FROM st
  UNION ALL
  SELECT f.vehicle_id, f.from_state, (SELECT t0 FROM r), f.at
    FROM (SELECT DISTINCT ON (vehicle_id) vehicle_id, from_state, at FROM st ORDER BY vehicle_id, at, event_seq) f),
cut AS (SELECT state, GREATEST(a, w.lo) AS a, LEAST(COALESCE(b, (SELECT t1 FROM r)), w.hi) AS b, w.name
          FROM seg, r, LATERAL (VALUES ('whole_day', r.t0, r.t1),
                                       ('after_start_up', r.t0 + interval '3 hours', r.t1),
                                       ('last_day', r.d0, r.t1),
                                       ('8am_to_10pm_ct', r.d0 + interval '2 hours', r.d0 + interval '16 hours')) w(name, lo, hi))
SELECT name, state, round(sum(extract(epoch FROM (b - a)) / 3600.0)::numeric, 1)
  FROM cut WHERE b > a GROUP BY 1, 2
"""


DEMAND_SQL = UPTIME_SQL.split("cut AS")[0] + """
hrs AS (SELECT g AS a, g + interval '1 hour' AS b FROM r, generate_series(r.d0, r.t1 - interval '1 hour', interval '1 hour') g)
SELECT h.a,
       public.ottoq_deploy_target_now((SELECT sim_run_id FROM r), %(depot)s, h.a) AS asked,
       round(COALESCE(sum(extract(epoch FROM (LEAST(COALESCE(seg.b, (SELECT t1 FROM r)), h.b) - GREATEST(seg.a, h.a))) / 3600.0)
                      FILTER (WHERE seg.state = 'deployed'), 0)::numeric, 1) AS out_working
  FROM hrs h LEFT JOIN seg ON seg.a < h.b AND COALESCE(seg.b, (SELECT t1 FROM r)) > h.a
 GROUP BY 1 ORDER BY 1
"""


def demand(db: str) -> dict:
    """The measured day, hour by hour: the cars riders asked for (the dispatcher's own deploy target at that hour) and the
    cars that were out working. demand_met_pct is the share of the asked car-hours that were worked; an hour with more cars
    out than asked counts as met, not more."""
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        rows = [(a, int(k or 0), float(o)) for a, k, o in c.execute(DEMAND_SQL, {"depot": TWIN}).fetchall()]
    asked = sum(k for _, k, _ in rows)
    met = sum(min(k, o) for _, k, o in rows)
    day = [(a, k, o) for a, k, o in rows if 2 <= (a - rows[0][0]).total_seconds() / 3600.0 < 16] if rows else []
    return {"demand_met_pct": round(100.0 * met / asked, 1) if asked else None,
            "demand_met_8am_to_10pm_ct_pct": round(100.0 * sum(min(k, o) for _, k, o in day) / sum(k for _, k, _ in day), 1) if day and sum(k for _, k, _ in day) else None,
            "asked_car_hours": asked, "worst_hour_met_pct": round(min((100.0 * min(k, o) / k for _, k, o in rows if k), default=0), 1),
            "by_hour": [{"from": a.isoformat(), "asked": k, "out_working": o} for a, k, o in rows]}


def uptime(db: str, fleet: int) -> dict:
    """Where the fleet's car-hours went, by car state: over the whole day, after the start-up, and 8 AM to 10 PM Central
    (the lab day starts at 6 AM Central). 'out_working_pct' is the share deployed: the revenue side of the day."""
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        rows = c.execute(UPTIME_SQL, {"depot": TWIN}).fetchall()
    out: dict = {}
    for name, state, h in rows:
        out.setdefault(name, {})[state or "unknown"] = float(h)
    res = {}
    for name, by in out.items():
        tot = sum(by.values())
        waiting = by.get("staged_awaiting_service", 0) + by.get("arrived_at_gate", 0)
        res[name] = {"car_hours": round(tot, 1),
                     "out_working_pct": round(100.0 * by.get("deployed", 0) / tot, 1) if tot else None,
                     "driving_to_or_from_pct": round(100.0 * (by.get("en_route_to_depot", 0) + by.get("en_route_to_deployment", 0)) / tot, 1) if tot else None,
                     "waiting_for_service_pct": round(100.0 * waiting / tot, 1) if tot else None,
                     "charging_pct": round(100.0 * by.get("charging_dcfc", 0) / tot, 1) if tot else None,
                     "ready_and_parked_pct": round(100.0 * by.get("staged_for_departure", 0) / tot, 1) if tot else None,
                     "hours_by_state": dict(sorted(by.items(), key=lambda kv: -kv[1]))}
    return res


def read(db: str, skip_h: float = 3.0, tail_h: float = 1.0) -> dict:
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        run = c.execute("""SELECT sim_run_id, sim_clock_start, sim_clock_current, tick_count, scenario_id IS NOT NULL,
                                  payload->'lab_capacity'
                             FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1""").fetchone()
        if run is None:
            raise SystemExit(f"{db}: no finished lab day")
        run_id, t0, t1, ticks, _, labcap = run
        fleet = c.execute("SELECT count(*) FROM vehicles WHERE home_depot_id = %s AND category = 'autonomous'", (TWIN,)).fetchone()[0]
        stalls = dict(c.execute("SELECT stall_type::text, count(*) FROM stalls WHERE depot_id = %s GROUP BY 1", (TWIN,)).fetchall())
        cur = c.execute(VISITS_SQL)
        cols = [d.name for d in cur.description]
        visits = [dict(zip(cols, r)) for r in cur.fetchall()]
        sessions = c.execute(SESSIONS_SQL).fetchall()
        cur = c.execute(BOOKED_SQL, {"depot": TWIN})
        cols = [d.name for d in cur.description]
        booked = {r[0]: dict(zip(cols[1:], (int(x) for x in r[1:]))) for r in cur.fetchall()}
        engine = c.execute("SELECT max(version) FROM supabase_migrations.schema_migrations").fetchone()[0]
        # why each car turned for home, and at what battery (the dispatch ledger's own trigger)
        trips_home = [{"why": r[0], "pull": r[1], "trips": r[2], "soc_mean": float(r[3]) if r[3] is not None else None}
                      for r in c.execute("""SELECT COALESCE(return_trigger, 'none'),
                                                    COALESCE(return_evidence->>'pull', return_evidence#>>'{recall_evidence,pull}') = 'true',
                                                    count(*), round(avg((return_evidence->>'soc_at_decision')::numeric), 1)
                                               FROM ottoq_vehicle_dispatches
                                              WHERE sim_run_id = %s AND returning_started_at >= %s
                                              GROUP BY 1, 2 ORDER BY 3 DESC""",
                                         (run_id, t0 + timedelta(hours=24 * (math.ceil(((t1 - t0).total_seconds() / 3600.0) / 24.0) - 1)))).fetchall()]
        plug_soc = c.execute("""SELECT round(avg(soc_start), 1), round(avg(soc_end), 1), count(*) FROM ocpp_sessions
                                 WHERE sim_run_id = %s AND started_at >= %s""",
                             (run_id, t0 + timedelta(hours=24 * (math.ceil(((t1 - t0).total_seconds() / 3600.0) / 24.0) - 1)))).fetchone()

    hours = (t1 - t0).total_seconds() / 3600.0
    lo, hi = t0 + timedelta(hours=skip_h), t1 - timedelta(hours=tail_h)
    if hours > 24.5:     # a run of more than a day is read on its last day: the fleet's own state, not a full depot
        lo, hi = t0 + timedelta(hours=24 * (math.ceil(hours / 24.0) - 1)), t1
    for v in visits:
        v["wait"] = minutes(v["gate_at"], v["plugged_at"])
        v["turn"] = minutes(v["gate_at"], v["departed_at"])

    def block(vs: list[dict], span_h: float) -> dict:
        charged = [v for v in vs if v["plugged_at"] is not None and v["gate_at"] is not None]
        waits = [v["wait"] for v in charged]
        left = [v for v in vs if v["departed_at"] is not None]
        turns = [v["turn"] for v in left if v["turn"] is not None]
        within = sum(1 for v in charged if v["wait"] <= float(v["contract_wait"] or 30))
        # at the gate, wanting a charge (the visit closed with none is not waiting), never plugged in by the day's end
        unplugged = [v for v in vs if v["gate_at"] is not None and v["plugged_at"] is None and v["departed_at"] is None
                     and v.get("until") is None and v["charge_open"]]
        open_waits = [minutes(v["gate_at"], t1) for v in unplugged]
        return {
            "hours": round(span_h, 2), "visits": len(vs), "visits_per_hour": round(len(vs) / span_h, 1) if span_h else None,
            "cars": len({v["vehicle_id"] for v in vs}),
            "left_ready": len(left), "left_ready_per_hour": round(len(left) / span_h, 1) if span_h else None,
            "charged": len(charged), "within_contract_wait": within,
            "within_contract_wait_pct": round(100.0 * within / len(charged), 1) if charged else None,
            "waited_under_min": {str(m): sum(1 for w in waits if w <= m) for m in (0, 5, 15, 30, 60, 120)},
            "wait_from_gate_min": {"mean": round(sum(waits) / len(waits), 1) if waits else None, "p50": pct(waits, 0.5),
                                   "p90": pct(waits, 0.9), "p95": pct(waits, 0.95), "p99": pct(waits, 0.99),
                                   "max": round(max(waits), 1) if waits else None},
            "gate_to_leaving_min": {"mean": round(sum(turns) / len(turns), 1) if turns else None, "p50": pct(turns, 0.5),
                                    "p90": pct(turns, 0.9), "p95": pct(turns, 0.95), "max": round(max(turns), 1) if turns else None},
            # cars through the gate that never reached a post before the day ended: their wait so far, counted in
            "never_plugged_in": len(unplugged),
            "wait_counting_cars_still_waiting_min": (
                {"mean": round(sum(waits + open_waits) / len(waits + open_waits), 1),
                 "p95": pct(waits + open_waits, 0.95), "max": round(max(waits + open_waits), 1)}
                if waits or open_waits else None),
            "cars_serviced": len({v["vehicle_id"] for v in left}),
            "kwh_per_charged_visit": round(sum(float(v["kwh"] or 0) for v in charged) / len(charged), 1) if charged else None,
            # rule 9, read on every day: a car that left below its target or with a needed service open
            "left_below_target": sum(1 for v in left if v["soc_out"] is not None and v["target_soc"] is not None
                                     and float(v["soc_out"]) < float(v["target_soc"]) - 1),
            "left_with_needed_service_open": sum(1 for v in left if (v["needed_open_at_departure"] or 0) > 0),
            "with_due_time": sum(1 for v in vs if v["due_at"] is not None), "on_time": sum(1 for v in vs if v["on_time"]),
        }

    # visits by when the car reached the gate (a visit with no gate arrival is counted by its call)
    def when(v: dict) -> datetime:
        return v["gate_at"] or v["called_at"]

    # an open visit the twin never closed ends, for the line and the count inside, when its car's next visit opens
    nxt = {}
    for v in reversed(visits):
        v["until"] = v["departed_at"] or nxt.get(v["vehicle_id"])
        nxt[v["vehicle_id"]] = v["called_at"]
    steady = [v for v in visits if lo <= when(v) < hi]
    # the line for a post, every half hour: cars through the gate whose first charge has not begun (and that have not left)
    line, inside, on_post = [], [], []
    t = t0
    while t <= t1:
        line.append(sum(1 for v in visits if v["gate_at"] is not None and v["gate_at"] <= t
                        and (v["plugged_at"] is None or v["plugged_at"] > t)
                        and (v["until"] is None or v["until"] > t)
                        # a visit that never charges (wash only, a short stop) is not in the line for a post
                        and (v["plugged_at"] is not None or v["until"] is None)))
        inside.append(len({v["vehicle_id"] for v in visits if v["gate_at"] is not None and v["gate_at"] <= t
                           and (v["until"] is None or v["until"] > t)}))
        on_post.append(sum(1 for s in sessions if s[0] <= t < s[1]))
        t += timedelta(minutes=30)
    by_hour = []
    for h in range(int(math.ceil(hours))):
        a, b = t0 + timedelta(hours=h), t0 + timedelta(hours=h + 1)
        hv = [v for v in visits if v["gate_at"] is not None and a <= v["gate_at"] < b]
        hw = [v["wait"] for v in hv if v["wait"] is not None]
        by_hour.append({"hour": h, "from": a.isoformat(), "at_gate": len(hv),
                        "plugged_in": sum(1 for v in visits if v["plugged_at"] is not None and a <= v["plugged_at"] < b),
                        "left_ready": sum(1 for v in visits if v["departed_at"] is not None and a <= v["departed_at"] < b),
                        "wait_p50": pct(hw, 0.5), "wait_p95": pct(hw, 0.95),
                        "within_contract": sum(1 for v in hv if v["wait"] is not None and v["wait"] <= float(v["contract_wait"] or 30)),
                        "charged": len(hw)})
    # cars inside when the day ended: by each car's LAST visit (an earlier visit the twin never closed is not the car)
    last = {}
    for v in visits:
        last[v["vehicle_id"]] = v
    still_inside = sum(1 for v in last.values() if v["departed_at"] is None and v["gate_at"] is not None)
    n_half = len(line)
    late = line[-max(2, n_half // 6):]           # the day's last sixth
    early = line[n_half // 3: n_half // 3 + len(late)]
    posts = stalls.get("dcfc", 0)
    sess_min = sum((s[1] - s[0]).total_seconds() / 60.0 for s in sessions)
    return {
        "db": db, "run": str(run_id), "engine_ledger_newest": engine, "fleet": fleet, "lab_capacity": labcap,
        "site": {"posts": posts, "wash_bays": stalls.get("wash_bay", 0), "service_bays": stalls.get("service_bay", 0),
                 "staging": stalls.get("staging", 0), "parking": stalls.get("parking", 0)},
        "sim_start": t0.isoformat(), "sim_end": t1.isoformat(), "run_hours": round(hours, 2), "ticks": ticks,
        "window": {"skip_h": skip_h, "tail_h": tail_h, "from": lo.isoformat(), "to": hi.isoformat()},
        "whole_day": block(visits, hours),
        "steady": block(steady, (hi - lo).total_seconds() / 3600.0),
        "visits_per_car_per_day": round(len(visits) / fleet * 24.0 / hours, 2) if fleet and hours else None,
        "still_inside_at_end": still_inside,
        "still_waiting_for_a_post_at_end": line[-1] if line else None,
        "best_30_min": {"left_ready": best_window([v["departed_at"] for v in visits], 30),
                        "plugged_in": best_window([v["plugged_at"] for v in visits], 30),
                        "through_the_gate": best_window([v["gate_at"] for v in visits], 30)},
        "best_60_min": {"left_ready": best_window([v["departed_at"] for v in visits], 60),
                        "plugged_in": best_window([v["plugged_at"] for v in visits], 60)},
        "posts": {"sessions": len(sessions), "session_minutes": round(sess_min),
                  "charging_share_pct": round(100.0 * sess_min / (posts * hours * 60.0), 1) if posts and hours else None,
                  "most_charging_at_once": max(on_post) if on_post else None,
                  "kwh": round(sum(float(s[2] or 0) for s in sessions)),
                  "ended_in_fault": sum(1 for s in sessions if (s[3] or "").lower() in ("faulted", "fault", "interrupted"))},
        "booked": booked,
        "line_for_a_post": {"every_30_min": line, "max": max(line) if line else None,
                            "mean": round(sum(line) / len(line), 1) if line else None,
                            "mean_mid_day": round(sum(early) / len(early), 1) if early else None,
                            "mean_last_sixth": round(sum(late) / len(late), 1) if late else None},
        "cars_inside": {"every_30_min": inside, "max": max(inside) if inside else None},
        "charging_at_once": {"every_30_min": on_post},
        "post_states": post_states(db),
        "uptime": uptime(db, fleet),
        "demand": demand(db),
        "by_hour": by_hour,
        "trips_home_measured_day": trips_home,
        "sessions_measured_day": {"count": plug_soc[2], "soc_at_plug_in": float(plug_soc[0]) if plug_soc[0] is not None else None,
                                  "soc_at_unplug": float(plug_soc[1]) if plug_soc[1] is not None else None},
        "most_of_fleet_at_gate_in_one_hour_pct": round(100.0 * max((h["at_gate"] for h in by_hour if lo <= datetime.fromisoformat(h["from"]) < hi), default=0) / fleet, 1) if fleet else None,
        "owners": dict(Counter(v["owner"] for v in visits)),
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dbs", nargs="+")
    ap.add_argument("--skip-h", type=float, default=3.0)
    ap.add_argument("--tail-h", type=float, default=1.0)
    ap.add_argument("--out", default=os.path.join(HERE, "days.jsonl"))
    a = ap.parse_args()
    for db in a.dbs:
        d = read(db, a.skip_h, a.tail_h)
        with open(a.out, "a") as f:
            f.write(json.dumps(d, default=str) + "\n")
        s, w = d["steady"], d["whole_day"]
        print(f"{db.removeprefix('ottoq_cap_')}: fleet {d['fleet']}, {w['visits']} visits ({d['visits_per_car_per_day']} a car a day), "
              f"{w['left_ready']} left ready; steady {s['visits_per_hour']}/h, {s['within_contract_wait_pct']}% within the contract "
              f"wait, wait p50/p95/max {s['wait_from_gate_min']['p50']}/{s['wait_from_gate_min']['p95']}/{s['wait_from_gate_min']['max']} min, "
              f"gate to leaving p50/p95 {s['gate_to_leaving_min']['p50']}/{s['gate_to_leaving_min']['p95']}; "
              f"best 30 min out {d['best_30_min']['left_ready']['count']}; line max {d['line_for_a_post']['max']}, "
              f"at end {d['still_waiting_for_a_post_at_end']}; inside at end {d['still_inside_at_end']}; "
              f"below target {w['left_below_target']}, service open {w['left_with_needed_service_open']}", flush=True)


if __name__ == "__main__":
    main()

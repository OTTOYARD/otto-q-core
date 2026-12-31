#!/usr/bin/env python3
"""Score the last 24 hours of a finished lab day against the owner's standard, straight from the engine's own ledgers.

The standard (Chase, 2026-12-29): "20 to 30 minutes or 30 minutes max for a charge or service to occur." So every wait a
car has is read on its own, from the minute the car could have started that work to the minute it did:
  charge   from the gate to plugged in, and before that the minutes the car stood parked in the city at or under its own calling line, with no rider,
           until OTTO-Q called it: it was waiting for a charger there too. A car that drove on with sensors that were due for a clean waited from the minute
           they were due (until rules 9 such cars were held in the city for hours, and this file did not see it: an outside check did, 2026-12-30). A car
           whose post fails under it waits again, from the cut to its next post
  wash     from the end of the car's last other work, or the gate, or the minute the wash came due, whichever is latest, to
           the wash bay
  bay      the same, to the service bay; a repair the technician would not sign off is asked for again when he says so
A job can come due while a car stands parked for the night; p4_asked.sql keeps the minute (a day run without it falls back to
the gate, and then a parked night can read as a wait).
A day passes when at least 95 of 100 charges, of washes and of all jobs together start within 30 minutes, no car is left waiting
or leaves short or with work open, none runs flat, and riders have 97% of the car-hours they ask for from 8 AM to 10 PM. A day that stands for
every day alike must also end with the fleet's battery where it began. A named day of the week need not (a Friday and a Saturday take more out of the
batteries than a day can put back, and a Sunday pays it back): there the days that follow it are played too. The service bays' own share is printed on its own line and does not decide one day: about 13
jobs a day come to the two bays by themselves at 450 cars, and one or two late ones by chance would. capacity_table.py judges it over many
days together (upkeep that OTTO-Q does ahead goes to an empty bay, never waits, and is not in that share).
A car that breaks down inside the depot is brought to the bays first, 25 minutes in the twin. Those minutes are not a wait for a bay: they
are printed on their own line, from the breakdown to the repair. A car that has to be towed after a collision on the road makes no visit: the twin stands it in the
yard, out of work, to the end of the run. It is counted apart.
A second, harder reading stands beside the wait for the charge and does not decide a day: from the first minute the car was at its calling line or its sensors were
due, whether it was still earning then or not (`charge_wait_from_the_need`).

And beside them what the owner pays for: the hours a car was out, the hours it was needed, and where every other hour
went. Nothing is taken from a label: a car's hours are rebuilt from the vehicle state events, the stall events, the
charging sessions and the itinerary legs.

Two older readings are replaced here (read_day.py keeps them for the older arms):
  - "left ready" there counts only visits that begin AND end inside the measured day; here a departure is a departure;
  - "waiting for service" there counts a finished car the dispatcher has not released yet; here that car is on its own line.

Usage: /var/tmp/ottoq_lab_venv/bin/python -I score_day.py DB [DB ...] [--hours 24] [--out scores.jsonl] [--long]
       score_day.py DB --clock --out FILE                     also every job's start and wait, the chargers' power each minute, and how many cars riders would take: what a recorded day's charts show
       score_day.py DB --as-it-goes 3 --out scores.jsonl      a run of several days: each is scored as its 6 AM comes, on one unmoving view of the database
Reads only. Nothing here touches production.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import time
from bisect import bisect_right
from collections import Counter, defaultdict
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import psycopg

HOST, PORT = os.environ.get("LAB_HOST", "/var/tmp"), int(os.environ.get("LAB_PORT", "55433"))
HERE = os.path.dirname(os.path.abspath(__file__))
TWIN = "11111111-1111-1111-1111-111111111111"
LIMIT = 30.0          # minutes: the owner's standard
PLACES = 136          # parking 101, posts 30, bays 5. The 12 inspection spaces are for arriving cars; the 10 retired stalls are not used

CT = ZoneInfo("America/Chicago")
PASS = 95.0           # of 100 waits of each kind, how many must be within LIMIT for a fleet size to count as looked after
RIDERS = 97.0         # of 100 car-hours riders ask for from 8 AM to 10 PM, how many must have a car
STOCK = 2.5           # points the fleet's battery may end the day below where it began: more, and the day ran on yesterday's charge. A settled fleet
                      # moves by 0.8 to 1.7 points (one standard deviation) from one 6 AM to the next by chance alone: 456 days of the fast model

AWAY = {"deployed", "en_route_to_deployment"}
ROAD = AWAY | {"en_route_to_depot", "tow_requested"}
BAYS = ("service_bay", "wash_bay", "detail_bay")
WORK_LEGS = ("wash", "service", "detail", "interior_tidy", "item_retrieval", "sensor_clean", "inspect", "triage_check",
             "remote_diagnostics", "software_update", "perimeter_walkaround")


def pct(xs, q):
    """Nearest-rank percentile: a wait some car actually had."""
    if not xs:
        return None
    s = sorted(xs)
    return round(s[min(len(s) - 1, max(0, math.ceil(q * len(s)) - 1))], 1)


def mins(a, b):
    return (b - a).total_seconds() / 60.0


def shape(xs):
    return {"n": len(xs), "mean": round(sum(xs) / len(xs), 1) if xs else None, "p50": pct(xs, .5), "p95": pct(xs, .95),
            "max": round(max(xs), 1) if xs else None,
            "within_30_pct": round(100.0 * sum(x <= LIMIT for x in xs) / len(xs), 1) if xs else None}


def overlap(a, b, lo, hi):
    return max(0.0, mins(max(a, lo), min(b, hi)))


CHARGE_ONLY = ("low_soc_reserve", "critical_reserve", "ahead_of_rush", "surplus_to_demand")      # calls with no other reason than the battery


def called(xs: list) -> dict | None:
    """The battery of the cars that were called home for a charge and nothing else, at the minute of the call."""
    if not xs:
        return None
    at = lambda q: round(xs[min(len(xs) - 1, int(q * len(xs)))], 1)
    return {"n": len(xs), "median": at(0.5), "p5": at(0.05), "p95": at(0.95), "most": round(xs[-1], 1), "over_20_pct": round(100.0 * sum(x > 20 for x in xs) / len(xs), 1)}


def riders_each_minute(lo: datetime, t1: datetime, n: int, fleet: int, peak: float, shares: dict) -> list[int]:
    """How many cars riders would take at each of n instants from lo to t1 if the fleet had no end. The lab asks for no more than `peak` of the cars (p4_week.sql)."""
    at = [(lo + (t1 - lo) * i / max(1, n - 1)).astimezone(CT) for i in range(n)]
    return [round(fleet * peak * shares[(t.isoweekday() % 7, t.hour)]) for t in at]


def home_delays(c, run: str, lo: datetime, t1: datetime) -> dict | None:
    """The delays that the twin's own card gave the drives home of these hours: its factor for rain and cold (1 on a mild, dry day), the most rain of a day in mm, and how many came late."""
    n, late, factor, rain = c.execute("""SELECT count(*), count(*) FILTER (WHERE (k.meta->>'will_delay')::boolean), avg((k.meta->>'weather_mult')::numeric), max((k.meta->>'precip_mm')::numeric)
                                           FROM public.ottoq_variability_cards k JOIN public.ottoq_vehicle_dispatches d ON d.dispatch_id::text = k.scope_instance
                                          WHERE k.sim_run_id = %s AND k.var_key = 'eta_delay' AND d.actual_return_at >= %s AND d.actual_return_at <= %s""", (run, lo, t1)).fetchone()
    return {"n": n, "late_pct": round(100 * late / n, 1), "factor": round(float(factor), 3), "rain_mm": float(rain)} if n else None


def read(db: str, hours: float, until: datetime | None = None, clock: bool = False) -> dict:
    """The hours before the run's clock, or before `until`: a day of a longer run that is already past, read as it stood at its end.
    clock: with every job's start and wait, and the chargers' power each minute (record_day.py packs them for the cockpit's charts)."""
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        c.isolation_level, c.read_only = psycopg.IsolationLevel.REPEATABLE_READ, True      # every query sees the same minute, also in a run that is still going
        c.execute("SET timezone = 'UTC'")
        run, t0, t1, ticks = c.execute("""SELECT sim_run_id, sim_clock_start, sim_clock_current, tick_count FROM ottoq_sim_runs
                                           WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1""").fetchone()
        if until and until < t1:
            ticks, t1 = round(ticks * mins(t0, until) / mins(t0, t1)), until
        lo = max(t0, t1 - timedelta(hours=hours))
        cars = [r[0] for r in c.execute("SELECT id FROM vehicles WHERE home_depot_id = %s AND category = 'autonomous' ORDER BY id", (TWIN,))]
        cap = {r[0]: float(r[1]) for r in c.execute("SELECT id, battery_capacity_kwh FROM vehicles WHERE home_depot_id = %s", (TWIN,))}
        states = defaultdict(list)
        for v, at, f, t in c.execute("""SELECT entity_id, sim_clock_at, payload->'diff'->'current_state'->>'from', payload->'diff'->'current_state'->>'to'
                                          FROM ottoq_events WHERE entity_type = 'vehicle' AND event_type = 'vehicle.state_changed'
                                           AND payload->'diff' ? 'current_state' AND (sim_clock_at <= %s OR sim_clock_at IS NULL) ORDER BY event_seq""", (t1,)):
            states[v].append((at, f, t))
        now = dict(c.execute("SELECT id, current_state::text FROM vehicles WHERE home_depot_id = %s", (TWIN,)).fetchall())
        # the fleet's battery stock when the measured day began and ended: a day that ends lower than it began ran on yesterday's charge
        soc = {}
        for v, at, x in c.execute("""SELECT entity_id, sim_clock_at, (payload->'diff'->'current_soc'->>'to')::numeric FROM ottoq_events
                                      WHERE entity_type = 'vehicle' AND event_type = 'vehicle.state_changed' AND payload->'diff' ? 'current_soc' AND (sim_clock_at <= %s OR sim_clock_at IS NULL) ORDER BY event_seq""", (t1,)):
            if x is not None:
                soc.setdefault(v, [None, None])
                soc[v][1] = float(x)
                if at is None or at <= lo:
                    soc[v][0] = float(x)
        stock = [round(100.0 * sum(soc[v][i] / 100 * cap[v] for v in cars if v in soc and soc[v][i] is not None)
                       / sum(cap[v] for v in cars if v in soc and soc[v][i] is not None), 2) for i in (0, 1)] if soc else [None, None]
        stock_kwh = sum((soc[v][1] - soc[v][0]) / 100 * cap[v] for v in cars if v in soc and None not in soc[v])
        kind = dict(c.execute("SELECT id, stall_type::text FROM stalls WHERE depot_id = %s", (TWIN,)).fetchall())
        seat = defaultdict(list)            # car -> [(from, to, kind)]
        cur = {}
        for s, at, f, t in c.execute("""SELECT entity_id, sim_clock_at, payload->'diff'->'current_vehicle_id'->>'from', payload->'diff'->'current_vehicle_id'->>'to'
                                          FROM ottoq_events WHERE entity_type = 'stall' AND event_type = 'stall.state_changed'
                                           AND payload->'diff' ? 'current_vehicle_id' AND (sim_clock_at <= %s OR sim_clock_at IS NULL) ORDER BY event_seq""", (t1,)):
            if f:
                a = cur.pop(s, (f, t0))[1]
                seat[f].append((a, at, kind.get(s)))
            if t:
                cur[s] = (t, at)
        for s, (v, a) in cur.items():
            seat[v].append((a, t1, kind.get(s)))
        sess = defaultdict(list)
        for v, a, b, s0, s1, kwh, st in c.execute("""SELECT vehicle_id::text, started_at, COALESCE(ended_at, %s), soc_start, soc_end, energy_delivered_kwh, status
                                                       FROM ocpp_sessions WHERE sim_run_id = %s AND started_at <= %s ORDER BY started_at""", (t1, run, t1)):
            if b > t1:                      # still charging at the last minute that is read: what the battery had taken by then
                car = next(k for k in soc if str(k) == v)
                b, s1, kwh = t1, soc[car][1], (soc[car][1] - float(s0 or 0)) / 100 * cap[car]
            sess[v].append((a, b, float(s0 or 0), float(s1 or 0), float(kwh or 0), st))
        legs = defaultdict(list)
        for v, k, a, b, svc in c.execute("""SELECT vehicle_id::text, leg_type, actual_start_sim, COALESCE(actual_end_sim, %s), duration_basis->>'atom' FROM ottoq_itinerary_legs
                                        WHERE sim_run_id = %s AND status IN ('done', 'in_progress', 'active') AND actual_start_sim <= %s
                                          AND leg_type = ANY (%s) ORDER BY 3""", (t1, run, t1, list(WORK_LEGS))):
            legs[v].append((a, b, k, svc))
        trips = defaultdict(list)
        for r in c.execute("""SELECT vehicle_id::text, dispatched_at, CASE WHEN returning_started_at <= %s THEN returning_started_at END, CASE WHEN actual_return_at <= %s THEN actual_return_at END, COALESCE(return_trigger, 'none'),
                                     (return_evidence->>'soc_at_decision')::numeric, soc_at_dispatch_pct, energy_consumed_kwh, miles_driven, soc_at_return_pct,
                                     return_evidence->'lab_appointment', status, dispatch_id
                                FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s AND dispatched_at <= %s ORDER BY dispatched_at""", (t1, t1, run, t1)):
            trips[r[0]].append(r[1:])
        model = dict(c.execute("SELECT id::text, make || ' ' || model FROM vehicles WHERE id = ANY (%s)", (cars,)).fetchall())
        owner = dict(c.execute("SELECT v.id::text, COALESCE(o.name, 'none') FROM vehicles v LEFT JOIN fleet_operators o ON o.id = v.fleet_operator_id WHERE v.id = ANY (%s)", (cars,)).fetchall())
        done = defaultdict(list)            # the visit's work, by car
        due, later = defaultdict(list), defaultdict(list)      # (car, job) -> the minutes it was first asked for; later: after the last minute that is read
        try:
            for v, svc, at in c.execute("SELECT vehicle_id::text, svc, at FROM lab.asked ORDER BY at"):
                (due if at <= t1 else later)[v, svc].append(at)
        except psycopg.Error:
            c.rollback()

        def then(v, arr, y):                # a job of a visit as it stood at the last minute that is read: open if it was done later, none if it was asked for later
            if y.get("done_at") and datetime.fromisoformat(y["done_at"]) <= t1:
                return y
            if later[v, y.get("svc")] and not any(x >= arr - timedelta(hours=3) for x in due[v, y.get("svc")]):
                return None
            return dict(y, status="pending") if y.get("status") == "done" and y.get("done_at") else y
        for v, arr, atoms, target in c.execute("SELECT vehicle_id::text, arrived_at, atoms, target_soc FROM ottoq_visit_needs WHERE sim_run_id = %s AND arrived_at <= %s ORDER BY arrived_at", (run, t1)):
            done[v].append((arr, [z for y in atoms if (z := then(v, arr, y))], target))
        flags = c.execute("SELECT vehicle_id::text, raised_at_sim_clock, why LIKE '%%camera%%' FROM ottoq_rider_cleaning_flags WHERE sim_run_id = %s AND raised_at_sim_clock <= %s ORDER BY 2, 1", (run, t1)).fetchall()
        report = defaultdict(list)          # (car, job) -> the minutes a rider's report asked for it
        for v, svc, at in c.execute("SELECT vehicle_id::text, service_atom, raised_at_sim_clock FROM ottoq_rider_cleaning_flags WHERE sim_run_id = %s AND raised_at_sim_clock <= %s ORDER BY 3", (run, t1)):
            report[v, svc].append(at)
        ahead = defaultdict(list)           # car -> the minutes OTTO-Q sent it to a bay for upkeep that was not due yet (p4_bays.sql)
        try:
            for v, at in c.execute("SELECT vehicle_id::text, at FROM lab.upkeep_done_ahead WHERE at <= %s ORDER BY at", (t1,)):
                ahead[v].append(at)
        except psycopg.Error:
            c.rollback()
        dials = {k: float(v) for k, v in c.execute("SELECT param_key, param_value FROM ottoq_policy_params WHERE scope_type = 'run' AND scope_id = %s ORDER BY 1", (run,))}
        # the rules the day ran under, as the engine itself reads them: a figure without its rules says nothing
        rules = {k.removeprefix("lab_"): float(v) for k, v in c.execute("""SELECT c.param_key, COALESCE(p.param_value, c.default_value) FROM ottoq_policy_param_catalog c
                     LEFT JOIN ottoq_policy_params p ON p.param_key = c.param_key AND p.scope_type = 'run' AND p.scope_id = %s WHERE c.param_key LIKE 'lab\\_%%' ORDER BY 1""", (run,))}
        lo_t, hi_t = c.execute("SELECT min(x), max(x) FROM (SELECT public.ottoq_effective_target_soc_at(id, %s) x FROM vehicles WHERE id = ANY (%s)) q", (t1, cars)).fetchone()
        rules.update(charge_target_pct=float(hi_t), charge_target_lowest_pct=float(lo_t), minutes_a_tick=round((t1 - t0).total_seconds() / 60 / ticks, 2),
                     battery_cooled_while_charging=c.execute("SELECT to_regprocedure('lab.pack_most(numeric)') IS NOT NULL OR to_regprocedure('lab.pack_most(double precision)') IS NOT NULL").fetchone()[0])
        # the wait in the city: minutes parked with no rider (a working car's packets never read under 12 km/h) at or under the car's own line, before the call
        # (today's OTTO-Q calls a car the minute it reads 10%, so nobody waits at a line there). The line is that of a parked car: its own drive home (eta_min), with no
        # rider to drop off first. Until 2026-12-30 this file took the drive of the minute of the call. A car that takes a rider then has a longer way home and a higher
        # line, and the hours it had stood parked over its own line counted as a wait: 14 of 17 such waits on three days, up to 131 minutes. The planner's log has none of them.
        street = {} if rules.get("whatif_todays_calls") else dict(c.execute("""
            WITH trip AS (SELECT d.dispatch_id, d.vehicle_id, d.dispatched_at AS a, d.returning_started_at AS z,
                                 GREATEST(%s, %s + GREATEST(0, COALESCE((d.return_evidence->'lab_appointment'->>'keeps')::numeric, %s) - %s)
                                 + %s * CEIL(COALESCE((d.return_evidence->>'eta_min')::numeric, (d.return_evidence->'lab_appointment'->>'drive_min')::numeric, d.return_eta_minutes, 20)) / 60.0 / v.battery_capacity_kwh * 100.0) AS line
                            FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id WHERE d.sim_run_id = %s AND d.returning_started_at IS NOT NULL)
            SELECT t.dispatch_id, count(*) * %s FROM trip t JOIN ottoq_telemetry_packets q ON q.sim_run_id = %s AND q.vehicle_id = t.vehicle_id AND q.sim_clock_at >= t.a AND q.sim_clock_at < t.z
             WHERE q.speed_kmh < 1 AND q.soc_pct <= t.line GROUP BY 1""",
            (rules.get("return_by_pct", 0.0), rules.get("call_at_pct", 8.5), rules.get("floor_pct", 5.0), rules.get("floor_pct", 5.0), rules.get("plan_burn_kw", 6.5), run, rules["minutes_a_tick"], run)).fetchall())
        try:                                 # the planner's own count of the same minutes (rules 7), as a check
            noted = dict(c.execute("SELECT dispatch_id, parked_min FROM lab.at_line").fetchall())
        except psycopg.Error:
            c.rollback()
            noted = {}
        try:
            plan = c.execute("SELECT at, posts, open_now, waiting, homebound, inside, asked, out, called FROM lab.plan_log WHERE at >= %s AND at <= %s ORDER BY at", (lo, t1)).fetchall()
        except psycopg.Error:
            c.rollback()
            plan = []
        asked = c.execute("""SELECT g, public.ottoq_deploy_target_now(%s, %s, g) FROM generate_series(%s::timestamptz, %s::timestamptz - interval '5 min', interval '5 min') g""",
                          (run, TWIN, lo, t1)).fetchall()
        outcomes = c.execute("""SELECT vehicle_id::text, arrived_at, departed_at, soc_out, target_soc, needed_open_at_departure FROM public.ottoq_visit_outcomes(%s) WHERE departed_at IS NULL OR departed_at <= %s""", (run, t1)).fetchall()
        # the chargers' own meters, minute by minute. (The site's reading, which this file used until 2026-12-30, counts a car at full power in the two minutes it
        # is still connecting: 6 to 7% too much a day and in the highest quarter hour.) The twin loses nothing between the utility and the battery; a real site does
        power = c.execute("""SELECT sum(kw) / 60.0 * %s, max(kw15) FROM (SELECT kw, avg(kw) OVER (ORDER BY at RANGE BETWEEN interval '14 minutes 59 seconds' PRECEDING AND CURRENT ROW) AS kw15
                                FROM (SELECT g.at, COALESCE(sum((x->>'value')::numeric), 0) AS kw FROM generate_series(%s::timestamptz + make_interval(mins => %s), %s::timestamptz, make_interval(mins => %s)) g(at)
                                        LEFT JOIN ottoq_ocpp_messages m ON m.sim_run_id = %s AND m.message_type = 'TransactionEvent' AND m.payload->>'eventType' = 'Updated' AND m.sim_clock_at = g.at
                                        LEFT JOIN LATERAL jsonb_array_elements(m.payload#>'{meterValue,0,sampledValue}') x ON x->>'measurand' = 'Power.Active.Import' GROUP BY 1) k) q""",
                          (round(rules["minutes_a_tick"]), lo, round(rules["minutes_a_tick"]), t1, round(rules["minutes_a_tick"]), run)).fetchone()
        minute_kw = c.execute("""SELECT COALESCE(sum((x->>'value')::numeric), 0) FROM generate_series(%s::timestamptz, %s::timestamptz, make_interval(mins => %s)) g(at)
                                    LEFT JOIN ottoq_ocpp_messages m ON m.sim_run_id = %s AND m.message_type = 'TransactionEvent' AND m.payload->>'eventType' = 'Updated' AND m.sim_clock_at = g.at
                                    LEFT JOIN LATERAL jsonb_array_elements(m.payload#>'{meterValue,0,sampledValue}') x ON x->>'measurand' = 'Power.Active.Import' GROUP BY g.at ORDER BY g.at""",
                              (lo, t1, round(rules["minutes_a_tick"]), run)).fetchall() if clock else []
        # a transformer that was tripped on purpose (transformer_out.sql): from when to when, the posts it stopped, and how many of the 30 were left meanwhile
        outages = [dict(node=n, tripped=a.isoformat(), back=b.isoformat(), posts_stopped=p, cars_on_them=k, posts_left=round(sum(r[1] for r in plan if a <= r[0] <= b) / max(1, sum(a <= r[0] <= b for r in plan)), 1))
                 for n, a, b, p, k in c.execute("SELECT node_code, tripped_at_sim, recovers_at_sim, posts_faulted, sessions_stopped FROM ottoq_power_node_trips WHERE sim_run_id = %s AND tripped_at_sim >= %s AND tripped_at_sim <= %s ORDER BY tripped_at_sim", (run, lo, t1))]
        drives_home = home_delays(c, run, lo, t1)
        faults = c.execute("SELECT count(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s AND status IN ('towed', 'stranded', 'incident') AND dispatched_at <= %s", (run, t1)).fetchone()[0]
        # sensors: the first minute of each trip in which OTTO-Q read them as due
        dirty = float(c.execute("SELECT public.ottoq_policy_get(%s, 'sensor_soil_threshold', 0.35)", (run,)).fetchone()[0])
        due_since = dict(c.execute("""SELECT d.dispatch_id, min(k.at) FROM (SELECT vehicle_id, decided_at_sim AS at FROM ottoq_recall_decisions WHERE sim_run_id = %s AND decided_at_sim <= %s AND (inputs->>'soil')::numeric >= %s) k
                                         JOIN ottoq_vehicle_dispatches d ON d.vehicle_id = k.vehicle_id AND d.sim_run_id = %s AND k.at >= d.dispatched_at AND k.at <= COALESCE(d.returning_started_at, %s) GROUP BY 1""", (run, t1, dirty, run, t1)).fetchall())
        try:                                 # ... and all the minutes it was at its calling line, earning or parked
            at_line = dict(c.execute("SELECT dispatch_id, at_min FROM lab.at_line").fetchall())
        except psycopg.Error:
            c.rollback()
            at_line = {}
        crashed = dict(c.execute("SELECT vehicle_id::text, min(occurred_at) FROM ottoq_vehicle_incidents WHERE sim_run_id = %s AND requires_tow AND occurred_at <= %s GROUP BY 1", (run, t1)).fetchall())
        crashes, towed_in = c.execute("SELECT count(*), count(*) FILTER (WHERE requires_tow) FROM ottoq_vehicle_incidents WHERE sim_run_id = %s AND occurred_at > %s AND occurred_at <= %s", (run, lo, t1)).fetchone()      # a towed car works no more on that run
        # the miles the cars drove, from their own speed readings: avg skips the 3% of readings lost on the way, count keeps them. (A trip's miles
        # spread evenly over the trip, as this file had it until 2026-12-30, loses the day's miles of a car that works by day and stands by night:
        # 133.2 a car on run 733cce1e, against 145.6 driven.)
        road = c.execute("SELECT COALESCE(avg(speed_kmh) * count(*), 0) FROM ottoq_telemetry_packets WHERE sim_run_id = %s AND sim_clock_at > %s AND sim_clock_at <= %s", (run, lo, t1)).fetchone()[0]
        miles = float(road) * 0.621371 * (t1 - t0).total_seconds() / 3600 / ticks
        # the cars that stand in the city with no rider, from the same readings, minute by minute, the lost ones made up for. (`most_resting_elsewhere` below is the cars out less the cars asked for, a count
        # every five minutes: 256 on run c9a67dcb, where 270 stood.)
        standing = [(at, float(x)) for at, x in c.execute("""SELECT date_trunc('minute', sim_clock_at), count(*) FILTER (WHERE speed_kmh < 1) * count(*) / GREATEST(count(speed_kmh), 1)::numeric FROM ottoq_telemetry_packets
                                                             WHERE sim_run_id = %s AND sim_clock_at > %s AND sim_clock_at <= %s AND vehicle_state = 'deployed' GROUP BY 1""", (run, lo, t1))]
        # the cars that left with an open trouble code of their own. Rules 11: with any open fault, the number counts faults only. Before: a serious one, or a third small one, is a repair still needed (rules 8 write them down)
        each = c.execute("SELECT to_regclass('lab.open_codes')").fetchone()[0] is not None
        faulty, small_codes, moderate_codes = c.execute("""SELECT count(*) FILTER (WHERE codes >= 1 AND (%s OR worst <= 1 OR codes >= 3)), count(*) FILTER (WHERE NOT %s AND worst > 1 AND codes BETWEEN 1 AND 2), count(*) FILTER (WHERE NOT %s AND worst = 2 AND codes BETWEEN 1 AND 2)
                                                             FROM lab.left_with WHERE sim_run_id = %s AND at >= %s AND at < %s""", (each, each, each, run, lo, t1)).fetchone() if c.execute("SELECT to_regclass('lab.left_with')").fetchone()[0] else (None, None, None)
        # every fault that came up in the day (rules 11): the work that closes it, when it came, when its car turned for home and was at the gate, and when it was put right
        codes = c.execute("""SELECT o.fault, o.service, o.since, d.returning_started_at, d.actual_return_at, o.closed_at
                                 FROM lab.open_codes o LEFT JOIN LATERAL (SELECT x.returning_started_at, x.actual_return_at FROM ottoq_vehicle_dispatches x WHERE x.sim_run_id = o.sim_run_id AND x.vehicle_id = o.vehicle_id
                                                                             AND x.dispatched_at <= o.since AND (x.actual_return_at IS NULL OR x.actual_return_at >= o.since) ORDER BY x.dispatched_at DESC LIMIT 1) d ON true
                                WHERE o.sim_run_id = %s AND o.since >= %s AND o.since < %s ORDER BY o.since, o.vehicle_id, o.code""", (run, lo, t1)).fetchall() if each else None
        # what riders would ask for if the fleet had no end: the lab never asks for more than 90 in 100 of the cars (p4_week.sql)
        shares = {(int(a), int(b)): float(x) for a, b, x in c.execute("SELECT dow, hour, share FROM lab.riders_week")} if rules.get("real_week") and c.execute("SELECT to_regclass('lab.riders_week')").fetchone()[0] else {}
        peak = float(c.execute("SELECT public.ottoq_deploy_peak_fraction(%s)", (run,)).fetchone()[0])

    ids = [str(v) for v in cars]
    H = (t1 - lo).total_seconds() / 3600.0
    # each car's stretches in one state
    seg = {}
    for v in cars:
        s = states.get(v, [])
        out, a, st = [], t0, (s[0][1] if s else now[v])
        for at, f, t in s:
            if at > a:
                out.append((a, at, st))
            a, st = at, t
        out.append((a, t1, st))
        seg[str(v)] = [x for x in out if x[1] > x[0]]

    def state_at(v, t):
        for a, b, st in seg[v]:
            if a <= t < b:
                return st
        return seg[v][-1][2]

    # stays: gate arrival to leaving. A stretch 'offline' (no contact) belongs to the stay or the road it interrupts.
    stays = []
    for v in ids:
        inside = None
        prev_road = True
        for a, b, st in seg[v]:
            if st == "offline":
                continue
            road = st in ROAD and not (st == "tow_requested" and inside is not None)      # a car that breaks down inside the depot has not left it
            if not road and inside is None:
                inside = a
            if road and inside is not None:
                stays.append([v, inside, a, prev_start])
                inside = None
            if not road and prev_road:
                prev_start = a > t0          # True: we saw it arrive (False: it stood here when the run began)
            prev_road = road
        if inside is not None:
            stays.append([v, inside, None, prev_start])

    # a car that breaks down inside the depot is towed to a place first. The bay cannot take it until then, so its wait for the bay begins there
    # (the whole time from the breakdown to the repair is in broke_down_inside)
    towed = lambda v, a, t: max([y for x, y, st in seg[v] if st == "tow_requested" and a <= y <= t], default=a)

    rec = []
    for v, a, b, seen in stays:
        end = b or t1
        ss = [x for x in sess[v] if a <= x[0] <= end]
        lg = [x for x in legs[v] if a <= x[0] <= end]
        # a job that is cut short (a second breakdown in the bay) and started again leaves no finished step: the car's minutes on a bay's stall say it was in there. One Friday's
        # longest wait read 83 minutes for such a car; it was 24
        lost = [(x, y) for x, y, k in seat[v] if k in BAYS and a <= x <= end and not any(w[0] < y and w[1] > x for w in lg)]

        def ask(svc, start):                # when a job that began at start was asked for; the gate when nobody noted it
            at = [x for x in due.get((v, svc), []) if a - timedelta(hours=3) <= x <= start]
            # a report about a car that stands here with that very job already done asks for it again, and lab.asked keeps only the first request of a visit
            at += [x for x in report.get((v, svc), []) if x <= start and any(w[3] == svc and w[1] <= x for w in lg)]
            return max(a, max(at)) if at else a
        st = [x for x in seat[v] if a <= x[0] <= end]
        work = sorted([(x[0], x[1], a) for x in ss] + [(x[0], x[1], ask(x[3], x[0])) for x in lg] + [(x, y, a) for x, y in lost])
        visit = [w for w in done[v] if w[0] <= end and w[0] >= a - timedelta(hours=3)]
        atoms = [y for w in visit for y in w[1]]
        r = {"car": v, "gate": a, "left": b, "seen": seen, "crash": v in crashed and abs(mins(crashed[v], a)) <= 10,  "plug": ss[0][0] if ss else None,
             "soc_in": ss[0][2] if ss else None, "soc_out": ss[-1][3] if ss else None, "kwh": sum(x[4] for x in ss),
             "charge_open": any(y.get("svc") == "charge" and (y.get("status") or "pending") not in ("done", "cancelled", "skipped") for y in atoms)}
        for name, k in (("wash", "wash_bay"), ("bay", "service_bay")):
            t = next((x[0] for x in st if x[2] == k), None)
            r[name] = t
            if t is not None:
                before = [w for w in work if w[0] < t]
                j = next((w for w in lg if w[2] in (("wash", "detail") if name == "wash" else ("service",)) and abs(mins(w[0], t)) <= 10), None)
                # a job still going on when the day ends has no step on record yet: its own request says when it was asked for
                since = ask(j[3], t) if j else ask("exterior_wash", t) if name == "wash" else min([ask(y["svc"], t) for y in atoms if y.get("requires_bay") == "service_bay"] or [a])
                r[name + "_wait"] = mins(max([since, towed(v, a, t)] + [min(w[1], t) for w in before]), t)
        # the wait for the charge: from the gate to the post, less the minutes the car was in a wash or service bay on the way. A
        # car that is under repair for an hour and then plugs in at once did not wait an hour for its charge.
        if ss:
            in_bay, reach = 0.0, a
            for x, y, k in sorted((max(w[0], a), min(w[1], ss[0][0]), w[2]) for w in seat[v] if w[2] in BAYS and w[1] > a and w[0] < ss[0][0]):
                if y > max(x, reach):
                    in_bay += mins(max(x, reach), y)
                    reach = y
            r["charge_wait"] = mins(a, ss[0][0]) - in_bay
            r["again_at"] = [q[0] for q in ss[1:]]
            r["again"] = [mins(p[1], q[0]) - sum(overlap(w[0], w[1], p[1], q[0]) for w in seat[v] if w[2] in BAYS) for p, q in zip(ss, ss[1:])]
        # back in a service bay on the same stay, more than ten minutes after it left one: work of its own, asked for when it was reopened or found
        r["bay_again"], seats = [], [x for x in st if x[2] == "service_bay"]
        for p, q in zip(seats, seats[1:]):
            if mins(p[1], q[0]) > 10:
                again = [datetime.fromisoformat(z["at"]) for y in atoms for z in y.get("reopened") or [] if z.get("at")]
                j = next((w for w in lg if w[2] == "service" and abs(mins(w[0], q[0])) <= 10), None)
                r["bay_again"].append((q[0], mins(max([p[1], towed(v, a, q[0]), ask(j[3], q[0]) if j else a] + [x for x in again if p[1] <= x <= q[0]] + [min(w[1], q[0]) for w in work if p[1] <= w[0] < q[0]]), q[0])))
        svc = "exterior_wash"
        r["wash_open"] = any(y.get("svc") == svc and (y.get("status") or "pending") not in ("done", "cancelled", "skipped") for y in atoms) if b is None else False
        # ready: the end of the work asked for by then. What the car stands after it is release, not service, and a job that
        # comes due later (a wash on a car parked for the night) is a job of its own
        ready, rest = a, list(work)
        while True:
            more = [w for w in rest if w[2] <= ready]
            if not more:
                break
            ready, rest = max([ready] + [min(w[1], end) for w in more]), [w for w in rest if w[2] > ready]
        r["last_work"] = ready
        r["asks"] = [(w[2], w[0]) for w in work if w[0] > w[2]]
        if r["wash_open"]:
            r["asks"].append((ask(svc, end), end + timedelta(minutes=1)))
        if r["charge_open"] and b is None:
            r["asks"].append((a if not ss else ready, end + timedelta(minutes=1)))
        # cut off by a broken post and still without another when the day ends
        r["cut_off"] = ss[-1][1] if ss and r["charge_open"] and b is None and ss[-1][1] < end and state_at(v, end) not in ("in_service_bay", "in_wash_bay", "in_detail_bay") else None
        # still waiting for a service bay when the day ends: since its other work was done, or since the job was asked for
        wants = [ask(y["svc"], end) for y in atoms if y.get("requires_bay") == "service_bay" and (y.get("status") or "pending") not in ("done", "cancelled", "skipped")] if b is None and state_at(v, end) != "in_service_bay" else []
        r["bay_open"] = max(ready, min(wants)) if wants else None
        # minutes with some work going on
        busy, reach = 0.0, a
        for x, y, _ in work:
            x, y = max(x, reach), min(y, ready)
            if y > x:
                busy += mins(x, y)
                reach = y
        r["busy"] = busy
        tr = [x for x in trips[v] if x[2] is not None and abs(mins(x[2], a)) <= 10] or [x for x in trips[v] if x[1] is not None and x[1] <= a and mins(x[1], a) < 180]
        x = tr[-1] if tr else None
        r["street"], r["street_noted"] = (float(street.get(x[11], 0)), float(noted.get(x[11], 0))) if x else (0.0, 0.0)
        r["due"] = bool(x) and x[11] in due_since                                   # it came with sensors that were due
        r["held"] = max(0.0, mins(due_since[x[11]], x[1])) if r["due"] and x[1] else 0.0      # ... and this long after they were
        r["before"] = max(r["street"], r["held"])
        r["need"] = max(r["before"], float(at_line.get(x[11], 0)) - rules["minutes_a_tick"] if x else 0.0)      # the planner's count begins at one tick, in the minute the car reaches its line
        if ss:
            r["gate_wait"], r["charge_wait"] = r["charge_wait"], r["charge_wait"] + r["before"]
        r["why"] = x[3] if x else ("here at the start" if not seen else "none")
        r["soc_call"] = float(x[4]) if x and x[4] is not None else None
        r["called"] = x[1] if x else None
        rec.append(r)

    rec = [r for r in rec if not r["crash"]]                  # towed after a collision: no visit, no work, and it stands there to the end
    day = [r for r in rec if r["gate"] >= lo and r["seen"]]
    # waits: finished ones, and the ones still running when the day ended (counted only once past the limit, so a car that
    # arrived a minute before the end is not a failure and not a pass)
    charge = [x for r in day if r["plug"] for x in (r["charge_wait"], *r["again"])]
    # (a car in a bay when the day ends is not waiting for its post, nor for its wash)
    dry = lambda r, a: mins(a, t1) - sum(overlap(x, y, a, t1) for x, y, k in seat[r["car"]] if k in BAYS)
    stuck = [x for r in day if not r["plug"] and r["left"] is None and r["charge_open"] and (x := dry(r, r["gate"]) + r["before"]) > LIMIT]
    stuck += [mins(r["cut_off"], t1) for r in day if r["cut_off"] and mins(r["cut_off"], t1) > LIMIT]
    wash = [r["wash_wait"] for r in rec if r["wash"] and r["wash"] >= lo]
    wash_stuck = [dry(r, max(r["last_work"], r["asks"][-1 if not r["charge_open"] else -2][0], lo)) for r in rec if r["left"] is None and r["wash_open"] and not r["wash"]]
    wash_stuck = [x for x in wash_stuck if x > LIMIT]
    bay_stuck = [(r["car"], t1, w) for r in rec if r["bay_open"] and (w := mins(max(r["bay_open"], lo), t1)) > LIMIT]
    seats = [(r["car"], at, w) for r in rec for at, w in ([(r["bay"], r["bay_wait"])] if r["bay"] else []) + r["bay_again"] if at >= lo] + bay_stuck
    # upkeep that is not due is sent to an empty bay by OTTO-Q itself, so it never waits: the bays are judged on the jobs that came by themselves. Its minutes count from the turn that OTTO-Q gave it
    # (a job that is still under way when the day ends has no step on record yet, and the clock above then starts at an earlier job of the same stay: 188 minutes on one Saturday, for a car that nobody kept waiting)
    turn_at = lambda v, at: min((m for x in ahead[v] if 0 <= (m := mins(x, at)) <= 10), default=None)
    planned = lambda v, at: turn_at(v, at) is not None
    seats = [(v, at, min(w, turn_at(v, at)) if planned(v, at) else w) for v, at, w in seats]
    bay = [w for _, _, w in seats]
    came = [w for v, at, w in seats if not planned(v, at)]
    early = [(a, b) for v in ids for a, b, k in seat[v] if k == "service_bay" and planned(v, a)]          # the bays' stays for upkeep ahead
    # upkeep done in the counted hours, and what the schedule needs: each car one maintenance and one calibration in about 89 days
    upkeep = [y["svc"] for v in ids for w in done[v] for y in w[1] if y.get("svc") in ("mechanical_pm", "sensor_calibration") and y.get("done_at") and lo <= datetime.fromisoformat(y["done_at"]) <= t1]
    # broken down inside the depot: from the breakdown to the repair
    inside_break = []
    for v in ids:
        for (_, _, before), (a, _, st) in zip(seg[v], seg[v][1:]):
            if st == "tow_requested" and before not in ROAD and a >= lo:
                t = next((x for x, _, k in sorted(seat[v]) if k == "service_bay" and x >= a), None)
                inside_break.append({"car": v[:8], "at": a.astimezone(CT).strftime("%d %H:%M"), "min": round(mins(a, t or t1)), "still_waiting": t is None})
    turn = [mins(r["gate"], r["left"]) for r in day if r["left"]]
    ready = [mins(r["gate"], r["last_work"]) for r in day if r["left"]]
    idle = [mins(r["gate"], r["last_work"]) - r["busy"] for r in day if r["left"]]

    # where every hour went, tick by tick (5 minutes)
    grid = [lo + timedelta(minutes=5 * i) for i in range(int(H * 12))]
    tot = Counter()
    inside_at, nostall_at, out_at = [0] * len(grid), [0] * len(grid), [0] * len(grid)
    bycar = {}
    for r in rec:
        bycar.setdefault(r["car"], []).append(r)
    for v in ids:
        sg, si = seg[v], 0
        sts = sorted(seat[v])
        wk = sorted([(x[0], x[1], "charging") for x in sess[v]] + [(x[0], x[1], "being cleaned, checked or repaired") for x in legs[v]]
                    + [(x, y, "being cleaned, checked or repaired") for x, y, k in seat[v] if k in BAYS and not any(w[0] < y and w[1] > x for w in legs[v])])
        for i, t in enumerate(grid):
            while si < len(sg) - 1 and sg[si][1] <= t:
                si += 1
            st = sg[si][2]
            j = si
            while st == "offline" and j > 0:
                j -= 1
                st = sg[j][2]
            if st in AWAY:
                tot["out"] += 1
                out_at[i] += 1
                continue
            if st == "en_route_to_depot":
                tot["driving home"] += 1
                continue
            if st == "tow_requested":
                tot["being towed"] += 1
                continue
            inside_at[i] += 1
            if v in crashed and t >= crashed[v]:
                tot["towed after a collision, out of work"] += 1
                continue
            if not any(a <= t < b for a, b, _ in sts):
                nostall_at[i] += 1
            w = [k for a, b, k in wk if a <= t < b]
            if w:
                tot["charging" if "charging" in w else w[0]] += 1
                continue
            r = next((r for r in reversed(bycar.get(v, [])) if r["gate"] <= t), None)
            if r and not any(x <= t < y for x, y in r["asks"]):
                tot["ready, not needed yet"] += 1
            else:
                tot["waiting"] += 1
    n = sum(tot.values()) or 1
    ask = [min(len(ids), int(k or 0)) for _, k in asked][:len(grid)]
    met = sum(min(a, o) for a, o in zip(ask, out_at)) / max(1, sum(ask))
    busy_hours = [(a, o) for a, o, t in zip(ask, out_at, grid) if 8 <= t.astimezone(CT).hour < 22]
    met_day = sum(min(a, o) for a, o in busy_hours) / max(1, sum(a for a, _ in busy_hours))
    full = [len(ids) * peak * shares[(w.isoweekday() % 7, w.hour)] for w in (t.astimezone(CT) for t in grid)] if shares else []      # riders with no end of cars
    left = [r for r in rec if r["left"] and r["left"] >= lo]
    out_ok = {(o[0], o[2]) for o in outcomes if o[2] is not None}
    short = sum(1 for o in outcomes if o[2] is not None and o[2] >= lo and o[3] is not None and o[4] is not None and float(o[3]) < float(o[4]) - 1)
    opened = sum(1 for o in outcomes if o[2] is not None and o[2] >= lo and (o[5] or 0) > 0)
    # what each car had left when it plugged in, and the emptiest any car ran on the road
    low = []
    for v in ids:
        for x in trips[v]:
            if x[2] is not None and x[2] >= lo and x[5] is not None and x[6] is not None:
                low.append(float(x[5]) - float(x[6]) / cap[next(k for k in cap if str(k) == v)] * 100.0)
    why = Counter(r["why"] for r in day)
    posts_busy = sum(overlap(a, b, lo, t1) for v in ids for a, b, *_ in sess[v]) / (H * 60)
    held = sum(overlap(a, b, lo, t1) for v in ids for a, b, k in seat[v] if k == "dcfc") / (H * 60)
    washes = sum(1 for r in rec if r["wash"] and r["wash"] >= lo)
    allw = charge + stuck + wash + wash_stuck + bay
    # how long a car goes without the depot seeing it: every stretch off site that touches the measured day, by its length. A car that was
    # already out when the run began has the hour it left from its trip (settle.py)
    away = {v: 0.0 for v in ids}
    for v in ids:
        gate = min([x[0] for x in trips[v] if x[0] <= t0], default=t0) if state_at(v, t0) in ROAD else None
        for r in bycar.get(v, []):
            if gate is not None and r["gate"] > lo:
                away[v] = max(away[v], mins(gate, r["gate"]) / 60)
            gate = r["left"]
        if gate is not None:
            away[v] = max(away[v], mins(gate, t1) / 60)
    # the gate in its busiest clock hour, each way
    gate_in, gate_out = Counter(r["gate"].replace(minute=0, second=0, microsecond=0) for r in day), Counter(r["left"].replace(minute=0, second=0, microsecond=0) for r in left)
    # cars off site that riders do not ask for: they rest somewhere that is not this depot
    spare = [max(0, o - a) for a, o in zip(ask, out_at)]
    by_day = [x for x, t in zip(spare, grid) if 9 <= t.astimezone(CT).hour < 21]
    by_night = [x for x, t in zip(spare, grid) if not 9 <= t.astimezone(CT).hour < 21]
    within = lambda xs: 100.0 if not xs else 100.0 * sum(x <= LIMIT for x in xs) / len(xs)
    # every job of the day once: when it began, what it was, the minutes it had waited, the car. A job still waiting at the last minute stands there, marked
    jobs = [(r["plug"], "charge", r["charge_wait"], r["car"]) for r in day if r["plug"]] + [(at, "charge", x, r["car"]) for r in day if r["plug"] for at, x in zip(r["again_at"], r["again"])]
    jobs += [(r["wash"], "wash", r["wash_wait"], r["car"]) for r in rec if r["wash"] and r["wash"] >= lo] + [(at, "bay", w, v) for v, at, w in seats if at < t1]
    ended = [("charge", x) for x in stuck] + [("wash", x) for x in wash_stuck] + [("bay", w) for _, at, w in seats if at >= t1]
    assert sorted(x for _, _, x, _ in jobs) + sorted(x for _, x in ended) == sorted(charge + wash + [w for _, at, w in seats if at < t1]) + sorted(stuck + wash_stuck + [w for _, at, w in seats if at >= t1])
    checks = {"charge": within(charge + stuck) >= PASS, "wash": within(wash + wash_stuck) >= PASS, "every job": within(allw) >= PASS, "no car left at the gate": not stuck,
              "riders, 8 AM to 10 PM": 100 * met_day >= RIDERS, "battery stock": bool(rules.get("real_week")) or (None not in stock and stock[1] >= stock[0] - STOCK), "no car left short or with work open": not short and not opened and not faulty, "no car ran flat": not low or min(low) > 1}
    return {
        "pass": all(checks.values()), "fails_on": [k for k, x in checks.items() if not x], "power_trips": outages,
        **({"clock": {"jobs": [[round((at - lo).total_seconds()), k, round(x, 1), v] for at, k, x, v in sorted(jobs, key=lambda j: (j[0], j[1], j[3]))], "still_waiting": [[k, round(x, 1)] for k, x in ended], "kw": [round(float(x)) for x, in minute_kw],
                      **({"riders": riders_each_minute(lo, t1, len(minute_kw), len(ids), peak, shares)} if shares else {})}} if clock else {}),
        "db": db, "run": str(run), "fleet": len(ids), "rules": rules, "dials": dials, "ticks": ticks, "from": lo.isoformat(), "to": t1.isoformat(), "hours": round(H, 2),
        "charge_wait": shape(charge + stuck), "charge_wait_from_the_need": shape([x for r in day if r["plug"] for x in (r["gate_wait"] + r["need"], *r["again"])] + stuck), "gate_wait": shape([x for r in day if r["plug"] for x in (r["gate_wait"], *r["again"])]), "street_wait": shape([r["street"] for r in day if r["street"] > 0]),
        "sensors_due": {"cars_a_day": sum(r["due"] for r in day), "called_later_than_due": sum(r["due"] and r["held"] > 0 for r in day), "held": shape([r["held"] for r in day if r["due"]]), "wait": shape([r["charge_wait"] for r in day if r["due"] and r["plug"]]),
                        "still_out_at_the_end": sum(1 for v in ids for x in trips[v] if x[10] == "active" and x[11] in due_since)},
        "street_wait_noted_by_the_planner": shape([r["street_noted"] for r in day if r["street_noted"] > 0]), "never_plugged": len(stuck), "second_posts": shape([x for r in day if r["plug"] for x in r["again"]]),
        "charge_wait_by_owner": {o: shape([r["charge_wait"] for r in day if r["plug"] and owner.get(r["car"]) == o]) for o in sorted({owner.get(r["car"], "none") for r in day})},
        "charge_wait_by_model": {m: shape([r["charge_wait"] for r in day if r["plug"] and model[r["car"]] == m]) for m in sorted({model[r["car"]] for r in day if r["plug"]})}, "wash_wait": shape(wash + wash_stuck), "never_washed": len(wash_stuck),
        "bay_wait": shape(bay), "bay_wait_not_planned": shape(came), "bay_over_30_not_planned": sum(x > LIMIT for x in came), "never_in_a_bay": len(bay_stuck),
        "bay_wait_by_owner": {o: shape([w for v, at, w in seats if owner.get(v) == o and not planned(v, at)]) for o in sorted({owner.get(v, "none") for v, at, _ in seats if not planned(v, at)})},
        "upkeep_done": dict(Counter(upkeep)), "upkeep_needed": round(len(ids) * 2 / 89 * H / 24, 1), "upkeep_ahead": sum(lo <= x <= t1 for v in ids for x in ahead[v]), "broke_down_inside": inside_break, "any_wait_within_30_pct": round(100.0 * sum(x <= LIMIT for x in allw) / len(allw), 1) if allw else None,
        "over_30": sum(x > LIMIT for x in allw), "over_30_by_job": {"charge": sum(x > LIMIT for x in charge + stuck), "wash": sum(x > LIMIT for x in wash + wash_stuck), "service bay": sum(x > LIMIT for x in bay)},
        "longest_wait": round(max(allw), 1) if allw else None,
        "visits": len(day), "visits_per_car": round(len(day) / len(ids) * 24 / H, 2), "cars_seen": len({r["car"] for r in day}),
        "departures": len(left), "washes": washes, "washes_per_car": round(washes / len(ids) * 24 / H, 2),
        "gate_to_ready": shape(ready), "gate_to_leaving": shape(turn), "idle_before_ready": shape(idle),
        "hours_pct": {k: round(100.0 * x / n, 1) for k, x in tot.most_common()},
        "rider_hours_met_pct": round(100 * met, 1), "rider_hours_met_8am_10pm_pct": round(100 * met_day, 1),
        "rider_hours_met_by_hour": [round(100.0 * sum(min(a, o) for a, o in zip(ask[i:i + 12], out_at[i:i + 12])) / max(1, sum(ask[i:i + 12])), 1) for i in range(0, len(grid), 12)],
        "hours_riders_ask_for_more_than_90_pct": round(sum(shares[(w.isoweekday() % 7, w.hour)] > 1 for w in (t.astimezone(CT) for t in grid)) / 12, 1) if shares else None,
        "met_of_all_riders_pct": round(100 * sum(min(a, o) for a, o in zip(full, out_at)) / sum(full), 1) if full else None,
        "met_of_all_riders_8am_10pm_pct": round(100 * sum(min(a, o) for a, o, t in zip(full, out_at, grid) if 8 <= t.astimezone(CT).hour < 22) / sum(a for a, t in zip(full, grid) if 8 <= t.astimezone(CT).hour < 22), 1) if full else None,
        "asked_by_hour": [round(sum(ask[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "out_by_hour": [round(sum(out_at[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "inside_by_hour": [round(sum(inside_at[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "most_inside": max(inside_at), "over_places_ticks": sum(x > PLACES for x in inside_at), "most_without_a_stall": max(nostall_at),
        "most_resting_elsewhere": max(max(0, o - a) for a, o in zip(ask, out_at)),
        "most_resting_elsewhere_day": max(by_day, default=0), "most_resting_elsewhere_night": max(by_night, default=0),
        "most_parked_in_the_city_day": round(max((x for t, x in standing if 9 <= t.astimezone(CT).hour < 21), default=0)), "most_parked_in_the_city_night": round(max((x for t, x in standing if not 9 <= t.astimezone(CT).hour < 21), default=0)),
        "resting_elsewhere_by_hour": [round(sum(spare[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "gate_busiest_hour": {"in": max(gate_in.values(), default=0), "out": max(gate_out.values(), default=0), "both": max((gate_in[h] + gate_out[h] for h in {*gate_in, *gate_out}), default=0)},
        "longest_out_h": round(max(away.values(), default=0.0), 1), "cars_out_over_25_h": sum(x > 25 for x in away.values()), "cars_not_seen": len(ids) - len({r["car"] for r in rec if (r["left"] or t1) >= lo}),
        "car_hours_without_a_stall": round(sum(nostall_at) / 12, 1),
        "posts_charging": round(posts_busy, 1), "posts_held": round(held, 1), "charges": sum(1 for v in ids for x in sess[v] if x[0] >= lo),
        "kwh_per_car": round(sum(x[4] * overlap(x[0], x[1], lo, t1) / max(1e-9, mins(x[0], x[1])) for v in ids for x in sess[v]) / len(ids) * 24 / H, 1),
        "miles_per_car": round(miles / len(ids) * 24 / H, 1),
        "chargers_mwh_a_day": round(float(power[0]) / 1000 * 24 / H, 1) if power[0] is not None else None, "chargers_peak_kw": round(float(power[1])) if power[1] is not None else None,
        "battery_stock_pct": stock, "battery_stock_change_kwh_per_car": round(stock_kwh / len(ids), 1),
        "why": {k: {"visits": m, "battery_at_call": round(sum(r["soc_call"] for r in day if r["why"] == k and r["soc_call"] is not None) / max(1, sum(1 for r in day if r["why"] == k and r["soc_call"] is not None)), 1),
                    "battery_at_plug": round(sum(r["soc_in"] for r in day if r["why"] == k and r["soc_in"] is not None) / max(1, sum(1 for r in day if r["why"] == k and r["soc_in"] is not None)), 1),
                    "wait": shape([r["charge_wait"] for r in day if r["why"] == k and r["plug"]])["mean"]} for k, m in why.most_common()},
        "called_to_charge": called(sorted(r["soc_call"] for r in day if r["why"] in CHARGE_ONLY and r["soc_call"] is not None)),
        "drives_home": drives_home,
        "posts_down": round(30 - sum(p[1] for p in plan) / len(plan), 2) if plan else None, "emptiest_at_gate_pct": round(min(low), 1) if low else None, "at_gate_under_5_pct": sum(x < 5 for x in low),
        "towed_or_stranded": faults, "collisions": crashes, "towed_after_a_collision": towed_in, "cars_out_of_work_after_a_collision": len(crashed), "left_short": short, "left_with_work_open": opened, "left_with_a_fault_open": faulty,
        "left_with_one_or_two_small_codes_open": small_codes, "left_with_a_moderate_code_open": moderate_codes, "faults": faults_of(codes, t1), "reports": reports_of(flags, trips, lo, t1),
        "planner_ticks": len(plan), "most_waiting": max((p[3] for p in plan), default=None),
        "long_waits": sorted([{"car": r["car"][:8], "gate": r["gate"].astimezone(CT).strftime("%d %H:%M"), "why": r["why"], "min": round(max(r["charge_wait"], *r["again"]) if r["plug"] and r["again"] else r["charge_wait"] if r["plug"] else dry(r, r["gate"]))}
                              for r in day if (r["plug"] and max([r["charge_wait"], *r["again"]]) > LIMIT) or (not r["plug"] and r["left"] is None and r["charge_open"] and dry(r, r["gate"]) > LIMIT)], key=lambda x: -x["min"])[:40],
        "long_washes": sorted([{"car": r["car"][:8], "at": r["wash"].astimezone(CT).strftime("%d %H:%M"), "why": r["why"], "min": round(r["wash_wait"])} for r in rec if r["wash"] and r["wash"] >= lo and r["wash_wait"] > LIMIT], key=lambda x: -x["min"])[:40],
        "long_bays": sorted([{"car": v[:8], "at": at.astimezone(CT).strftime("%d %H:%M"), "min": round(w), "still_waiting": at == t1, "a_bay_did_upkeep_ahead": any(a < at and b > at - timedelta(minutes=w) for a, b in early)} for v, at, w in seats if w > LIMIT], key=lambda x: -x["min"]),
    }


def reports_of(flags: list, trips: dict, lo, end) -> dict:
    """The cars that a rider or the cabin camera reported dirty that day: the minutes from the report to the turn for home, for those that were out and not on their way already."""
    out = {"riders": 0, "camera": 0, "at_the_depot": 0, "on_the_way_home_already": 0, "not_called": 0}
    waits = []
    for v, at, camera in flags:
        if not lo < at <= end:
            continue
        out["camera" if camera else "riders"] += 1
        trip = next((t for t in reversed(trips[v]) if t[0] <= at), None)
        if not trip or (trip[2] and trip[2] <= at):
            out["at_the_depot"] += 1
        elif trip[1] and trip[1] < at:
            out["on_the_way_home_already"] += 1
        elif trip[1]:
            waits.append((trip[1] - at).total_seconds() / 60)
        elif (end - at).total_seconds() > 120:
            out["not_called"] += 1
    return {**out, "called": shape(waits)}


def faults_of(codes: list | None, end) -> dict | None:
    """The faults of the day, by the work that closes them. `called` is the minutes from the code to the turn for home, for the cars that were not on their way already; `right` the minutes from the gate (or from the code, when it came later) to the end of the work."""
    if codes is None:
        return None
    mine = [x for x in codes if x[0]]
    minutes = lambda a, b: (b - a).total_seconds() / 60
    return {"came_up": len(mine), "by_work": dict(Counter(x[1] for x in mine).most_common()), "messages": len(codes) - len(mine), "on_the_way_home_already": sum(1 for x in mine if x[3] and x[3] <= x[2]),
            "called": shape([minutes(x[2], x[3]) for x in mine if x[3] and x[3] > x[2]]), "not_called": sum(1 for x in mine if not x[3] and minutes(x[2], end) > 2),
            "right": {k: shape([minutes(max(x[2], x[4]), x[5]) for x in mine if x[1] == k and x[4] and x[5]]) for k in sorted({x[1] for x in mine})}, "open_at_the_end": sum(1 for x in mine if x[4] and not x[5])}


def line(d: dict) -> str:
    c, w, b = d["charge_wait"], d["wash_wait"], d["bay_wait"]
    r = d["reports"]
    g = d["gate_busiest_hour"]
    return (f"{d['db'].removeprefix('ottoq_cap_normal_day_')}  run {d['run'][:8]}  {d['fleet']} cars, last {d['hours']} h ({d['ticks']} ticks)   {'PASS' if d['pass'] else 'FAIL on ' + ', '.join(d['fails_on'])}; waits over 30 minutes: {', '.join(f'{k} {n}' for k, n in d['over_30_by_job'].items())}, the longest {d['longest_wait']}\n"
            f"  charge wait  avg {c['mean']}  95th {c['p95']}  longest {c['max']}  within 30: {c['within_30_pct']}% of {c['n']} (never plugged {d['never_plugged']}; a second post after a fault {d['second_posts']['n']}, longest {d['second_posts']['max']})\n"
            f"    of it at the gate  avg {d['gate_wait']['mean']}  longest {d['gate_wait']['max']}  within 30: {d['gate_wait']['within_30_pct']}%;  parked in the city at its line: {d['street_wait']['n']} cars, avg {d['street_wait']['mean']}, longest {d['street_wait']['max']} (the planner's own count: {d['street_wait_noted_by_the_planner']['n']}, {d['street_wait_noted_by_the_planner']['mean']}, {d['street_wait_noted_by_the_planner']['max']})\n"
            f"    from the first minute of the need, still earning or not: avg {d['charge_wait_from_the_need']['mean']}  longest {d['charge_wait_from_the_need']['max']}  within 30: {d['charge_wait_from_the_need']['within_30_pct']}%;  cars with sensors due {d['sensors_due']['cars_a_day']}: called later than that {d['sensors_due']['called_later_than_due']} (longest {d['sensors_due']['held']['max']}), wait avg {d['sensors_due']['wait']['mean']} longest {d['sensors_due']['wait']['max']}\n"
            f"    by owner: " + ", ".join(f"{o} {x['mean']} avg {x['max']} longest, {x['within_30_pct']}% of {x['n']} within 30" for o, x in d["charge_wait_by_owner"].items()) + "\n"
            f"    by car: " + ", ".join(f"{o} {x['mean']} avg {x['max']} longest, {x['within_30_pct']}% of {x['n']}" for o, x in d["charge_wait_by_model"].items()) + "\n"
            f"  wash wait    avg {w['mean']}  95th {w['p95']}  longest {w['max']}  within 30: {w['within_30_pct']}% of {w['n']}   bay wait avg {b['mean']} longest {b['max']} within 30: {b['within_30_pct']}% of {b['n']} (not planned ahead: {d['bay_wait_not_planned']['within_30_pct']}% of {d['bay_wait_not_planned']['n']}; still waiting at the end {d['never_in_a_bay']})\n"
            f"  every wait within 30: {d['any_wait_within_30_pct']}%   gate to ready avg {d['gate_to_ready']['mean']} 95th {d['gate_to_ready']['p95']}   standing idle in it avg {d['idle_before_ready']['mean']}   gate to leaving avg {d['gate_to_leaving']['mean']}\n"
            f"  visits {d['visits']} ({d['visits_per_car']} a car), departures {d['departures']}, washes {d['washes']} ({d['washes_per_car']} a car), charges {d['charges']}, posts charging {d['posts_charging']} held {d['posts_held']}, {d['kwh_per_car']} kWh and {d['miles_per_car']} miles a car, chargers {d['chargers_mwh_a_day']} MWh a day and {d['chargers_peak_kw']} kW in their highest quarter hour, fleet battery {d['battery_stock_pct'][0]}% -> {d['battery_stock_pct'][1]}% ({d['battery_stock_change_kwh_per_car']:+} kWh a car)\n"
            f"  hours: {d['hours_pct']}   rider hours met {d['rider_hours_met_pct']}% (worst hour {min(d['rider_hours_met_by_hour'])}%); of all that riders would take {d['met_of_all_riders_pct']}%\n"
            f"  most inside {d['most_inside']} (over {PLACES} on {d['over_places_ticks']} ticks), most without a stall {d['most_without_a_stall']} ({d['car_hours_without_a_stall']} car-hours), most parked in the city: day {d['most_parked_in_the_city_day']}, night {d['most_parked_in_the_city_night']}\n"
            f"  gate, busiest hour: {g['in']} in, {g['out']} out, {g['both']} both ways; longest off site {d['longest_out_h']} h, {d['cars_out_over_25_h']} cars over 25 h, {d['cars_not_seen']} not at the depot all day\n"
            f"  why home: " + ", ".join(f"{k} {x['visits']} @{x['battery_at_call']}%" for k, x in d["why"].items()) + "\n"
            f"  emptiest at the gate {d['emptiest_at_gate_pct']}%, under 5%: {d['at_gate_under_5_pct']}, flat or stranded {d['towed_or_stranded']}, collisions {d['collisions']} (towed, out of work from then on: {d['towed_after_a_collision']}), left short {d['left_short']}, left with work open {d['left_with_work_open']}, with a fault open {d['left_with_a_fault_open']}, with one or two small codes open {d['left_with_one_or_two_small_codes_open']} (moderate: {d['left_with_a_moderate_code_open']})"
            + (f"\n  faults that came up {f['came_up']} (" + ", ".join(f"{k} {n}" for k, n in f["by_work"].items()) + f"; messages {f['messages']}): called home after {f['called']['mean']} minutes, longest {f['called']['max']} ({f['on_the_way_home_already']} on their way already, {f['not_called']} not called); from the gate to put right: "
               + ", ".join(f"{k} avg {x['mean']} longest {x['max']}" for k, x in f["right"].items() if x["n"]) + f"; open at the end {f['open_at_the_end']}" if (f := d.get("faults")) else "")
            + f"\n  reported dirty by riders {r['riders']}, by the camera {r['camera']}: called home after {r['called']['mean']} minutes, longest {r['called']['max']} of {r['called']['n']} ({r['at_the_depot']} stood at the depot, {r['on_the_way_home_already']} on their way already, {r['not_called']} not called)")


def follow(db: str, days: int, out: str, first: int = 1) -> None:
    """Score each day of a longer run at its own end: 12 hours to settle, then 24 at a time. first: the days before it are scored already."""
    k = first
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db, autocommit=True) as c:
        c.read_only = True
        while k <= days:
            t0, t1, status = c.execute("SELECT sim_clock_start, sim_clock_current, status FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1").fetchone()
            if t1 < t0 + timedelta(hours=12 + 24 * k):
                if status not in ("running", "completed"):
                    raise SystemExit(f"the run is {status} at {t1}")
                time.sleep(0.5)
                continue
            d = read(db, 24.0)
            d["day_of_run"] = k
            with open(out, "a") as f:
                f.write(json.dumps(d, default=str) + "\n")
            print(line(d), flush=True)
            k += 1


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dbs", nargs="+")
    ap.add_argument("--hours", type=float, default=24.0)
    ap.add_argument("--out")
    ap.add_argument("--long", action="store_true")
    ap.add_argument("--as-it-goes", type=int, default=0, metavar="DAYS")
    ap.add_argument("--first", type=int, default=1, metavar="DAY", help="with --as-it-goes: the first day of the run to score")
    ap.add_argument("--clock", action="store_true", help="also every job's start and wait, the chargers' power each minute, and how many cars riders would take")
    ap.add_argument("--until", type=datetime.fromisoformat, help="the last minute to read, with its hour from UTC: a day of a longer run that is already past")
    a = ap.parse_args()
    if a.as_it_goes:
        return follow(a.dbs[0], a.as_it_goes, a.out, a.first)
    for db in a.dbs:
        d = read(db, a.hours, a.until, a.clock)
        if a.out:
            with open(a.out, "a") as f:
                f.write(json.dumps(d, default=str) + "\n")
        print(line(d))
        print("  by hour from", d["from"][11:16], "UTC: asked", d["asked_by_hour"], "\n    out", d["out_by_hour"], "\n    inside", d["inside_by_hour"])
        if a.long:
            print("  long charge waits:", d["long_waits"], "\n  long wash waits:", d["long_washes"], "\n  long service bay waits:", d["long_bays"])


if __name__ == "__main__":
    main()

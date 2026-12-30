#!/usr/bin/env python3
"""Score the last 24 hours of a finished lab day against the owner's standard, straight from the engine's own ledgers.

The standard (Chase, 2026-12-29): "20 to 30 minutes or 30 minutes max for a charge or service to occur." So every wait a
car has is read on its own, from the minute the car could have started that work to the minute it did:
  charge   from the gate to plugged in; a car whose post fails under it waits again, from the cut to its next post
  wash     from the end of the car's last other work, or the gate, or the minute the wash came due, whichever is latest, to
           the wash bay
  bay      the same, to the service bay; a repair the technician would not sign off is asked for again when he says so
A job can come due while a car stands parked for the night; p4_asked.sql keeps the minute (a day run without it falls back to
the gate, and then a parked night can read as a wait).
A day passes when at least 95 of 100 charges, of washes and of all jobs together start within 30 minutes, no car is left waiting
or leaves short or with work open, none runs flat, riders have 97% of the car-hours they ask for from 8 AM to 10 PM, and the
fleet's battery ends the day where it began. The service bays' own share is printed on its own line and does not decide one day: about 15
jobs a day come to the two bays by themselves at 650 cars, and one or two late ones by chance would. capacity_table.py judges it over many
days together (upkeep that OTTO-Q does ahead goes to an empty bay, never waits, and is not in that share).
A car that breaks down inside the depot is brought to the bays first, 25 minutes in the twin. Those minutes are not a wait for a bay: they
are printed on their own line, from the breakdown to the repair.

And beside them what the owner pays for: the hours a car was out, the hours it was needed, and where every other hour
went. Nothing is taken from a label: a car's hours are rebuilt from the vehicle state events, the stall events, the
charging sessions and the itinerary legs.

Two older readings are replaced here (read_day.py keeps them for the older arms):
  - "left ready" there counts only visits that begin AND end inside the measured day; here a departure is a departure;
  - "waiting for service" there counts a finished car the dispatcher has not released yet; here that car is on its own line.

Usage: /var/tmp/ottoq_lab_venv/bin/python -I score_day.py DB [DB ...] [--hours 24] [--out scores.jsonl] [--long]
Reads only. Nothing here touches production.
"""
from __future__ import annotations

import argparse
import json
import math
import os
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


def read(db: str, hours: float) -> dict:
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db) as c:
        c.execute("SET default_transaction_read_only = on")
        c.execute("SET timezone = 'UTC'")
        run, t0, t1, ticks = c.execute("""SELECT sim_run_id, sim_clock_start, sim_clock_current, tick_count FROM ottoq_sim_runs
                                           WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1""").fetchone()
        lo = max(t0, t1 - timedelta(hours=hours))
        cars = [r[0] for r in c.execute("SELECT id FROM vehicles WHERE home_depot_id = %s AND category = 'autonomous' ORDER BY id", (TWIN,))]
        cap = {r[0]: float(r[1]) for r in c.execute("SELECT id, battery_capacity_kwh FROM vehicles WHERE home_depot_id = %s", (TWIN,))}
        states = defaultdict(list)
        for v, at, f, t in c.execute("""SELECT entity_id, sim_clock_at, payload->'diff'->'current_state'->>'from', payload->'diff'->'current_state'->>'to'
                                          FROM ottoq_events WHERE entity_type = 'vehicle' AND event_type = 'vehicle.state_changed'
                                           AND payload->'diff' ? 'current_state' ORDER BY event_seq"""):
            states[v].append((at, f, t))
        now = dict(c.execute("SELECT id, current_state::text FROM vehicles WHERE home_depot_id = %s", (TWIN,)).fetchall())
        # the fleet's battery stock when the measured day began and ended: a day that ends lower than it began ran on yesterday's charge
        soc = {}
        for v, at, x in c.execute("""SELECT entity_id, sim_clock_at, (payload->'diff'->'current_soc'->>'to')::numeric FROM ottoq_events
                                      WHERE entity_type = 'vehicle' AND event_type = 'vehicle.state_changed' AND payload->'diff' ? 'current_soc' ORDER BY event_seq"""):
            if x is not None:
                soc.setdefault(v, [None, None])
                soc[v][1] = float(x)
                if at is None or at <= lo:
                    soc[v][0] = float(x)
        stock = [round(100.0 * sum(soc[v][i] / 100 * cap[v] for v in cars if v in soc and soc[v][i] is not None)
                       / sum(cap[v] for v in cars if v in soc and soc[v][i] is not None), 1) for i in (0, 1)] if soc else [None, None]
        stock_kwh = sum((soc[v][1] - soc[v][0]) / 100 * cap[v] for v in cars if v in soc and None not in soc[v])
        kind = dict(c.execute("SELECT id, stall_type::text FROM stalls WHERE depot_id = %s", (TWIN,)).fetchall())
        seat = defaultdict(list)            # car -> [(from, to, kind)]
        cur = {}
        for s, at, f, t in c.execute("""SELECT entity_id, sim_clock_at, payload->'diff'->'current_vehicle_id'->>'from', payload->'diff'->'current_vehicle_id'->>'to'
                                          FROM ottoq_events WHERE entity_type = 'stall' AND event_type = 'stall.state_changed'
                                           AND payload->'diff' ? 'current_vehicle_id' ORDER BY event_seq"""):
            if f:
                a = cur.pop(s, (f, t0))[1]
                seat[f].append((a, at, kind.get(s)))
            if t:
                cur[s] = (t, at)
        for s, (v, a) in cur.items():
            seat[v].append((a, t1, kind.get(s)))
        sess = defaultdict(list)
        for v, a, b, s0, s1, kwh, st in c.execute("""SELECT vehicle_id::text, started_at, COALESCE(ended_at, %s), soc_start, soc_end, energy_delivered_kwh, status
                                                       FROM ocpp_sessions WHERE sim_run_id = %s ORDER BY started_at""", (t1, run)):
            sess[v].append((a, b, float(s0 or 0), float(s1 or 0), float(kwh or 0), st))
        legs = defaultdict(list)
        for v, k, a, b, svc in c.execute("""SELECT vehicle_id::text, leg_type, actual_start_sim, COALESCE(actual_end_sim, %s), duration_basis->>'atom' FROM ottoq_itinerary_legs
                                        WHERE sim_run_id = %s AND status IN ('done', 'in_progress', 'active') AND actual_start_sim IS NOT NULL
                                          AND leg_type = ANY (%s) ORDER BY 3""", (t1, run, list(WORK_LEGS))):
            legs[v].append((a, b, k, svc))
        trips = defaultdict(list)
        for r in c.execute("""SELECT vehicle_id::text, dispatched_at, returning_started_at, actual_return_at, COALESCE(return_trigger, 'none'),
                                     (return_evidence->>'soc_at_decision')::numeric, soc_at_dispatch_pct, energy_consumed_kwh, miles_driven, soc_at_return_pct,
                                     return_evidence->'lab_appointment', status
                                FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s ORDER BY dispatched_at""", (run,)):
            trips[r[0]].append(r[1:])
        model = dict(c.execute("SELECT id::text, make || ' ' || model FROM vehicles WHERE id = ANY (%s)", (cars,)).fetchall())
        owner = dict(c.execute("SELECT v.id::text, COALESCE(o.name, 'none') FROM vehicles v LEFT JOIN fleet_operators o ON o.id = v.fleet_operator_id WHERE v.id = ANY (%s)", (cars,)).fetchall())
        done = defaultdict(list)            # the visit's work, by car
        for v, arr, atoms, target in c.execute("SELECT vehicle_id::text, arrived_at, atoms, target_soc FROM ottoq_visit_needs WHERE sim_run_id = %s ORDER BY arrived_at", (run,)):
            done[v].append((arr, atoms, target))
        due = defaultdict(list)             # (car, job) -> the minutes it was first asked for
        try:
            for v, svc, at in c.execute("SELECT vehicle_id::text, svc, at FROM lab.asked ORDER BY at"):
                due[v, svc].append(at)
        except psycopg.Error:
            c.rollback()
        report = defaultdict(list)          # (car, job) -> the minutes a rider's report asked for it
        for v, svc, at in c.execute("SELECT vehicle_id::text, service_atom, raised_at_sim_clock FROM ottoq_rider_cleaning_flags WHERE sim_run_id = %s ORDER BY 3", (run,)):
            report[v, svc].append(at)
        ahead = defaultdict(list)           # car -> the minutes OTTO-Q sent it to a bay for upkeep that was not due yet (p4_bays.sql)
        try:
            for v, at in c.execute("SELECT vehicle_id::text, at FROM lab.upkeep_done_ahead ORDER BY at"):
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
        try:
            plan = c.execute("SELECT at, posts, open_now, waiting, homebound, inside, asked, out, called FROM lab.plan_log WHERE at >= %s ORDER BY at", (lo,)).fetchall()
        except psycopg.Error:
            c.rollback()
            plan = []
        asked = c.execute("""SELECT g, public.ottoq_deploy_target_now(%s, %s, g) FROM generate_series(%s::timestamptz, %s::timestamptz - interval '5 min', interval '5 min') g""",
                          (run, TWIN, lo, t1)).fetchall()
        outcomes = c.execute("""SELECT vehicle_id::text, arrived_at, departed_at, soc_out, target_soc, needed_open_at_departure FROM public.ottoq_visit_outcomes(%s)""", (run,)).fetchall()
        # the site's meter, minute by minute: what the chargers drew, and what the utility saw with the site battery's help
        power = c.execute("""SELECT avg(ev), max(ev15), max(grid15) FROM (SELECT total_ev_charging_kw AS ev,
                                    avg(total_ev_charging_kw) OVER w AS ev15, avg(grid_import_kw) OVER w AS grid15 FROM site_energy_snapshots
                                     WHERE sim_run_id = %s AND "timestamp" > %s WINDOW w AS (ORDER BY "timestamp" RANGE BETWEEN interval '14 minutes 59 seconds' PRECEDING AND CURRENT ROW)) q""", (run, lo)).fetchone()
        # a transformer that was tripped on purpose (transformer_out.sql): from when to when, the posts it stopped, and how many of the 30 were left meanwhile
        outages = [dict(node=n, tripped=a.isoformat(), back=b.isoformat(), posts_stopped=p, cars_on_them=k, posts_left=round(sum(r[1] for r in plan if a <= r[0] <= b) / max(1, sum(a <= r[0] <= b for r in plan)), 1))
                 for n, a, b, p, k in c.execute("SELECT node_code, tripped_at_sim, recovers_at_sim, posts_faulted, sessions_stopped FROM ottoq_power_node_trips WHERE sim_run_id = %s AND tripped_at_sim >= %s ORDER BY tripped_at_sim", (run, lo))]
        faults = c.execute("SELECT count(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s AND status IN ('towed', 'stranded', 'incident')", (run,)).fetchone()[0]
        # the miles the cars drove, from their own speed readings: avg skips the 3% of readings lost on the way, count keeps them. (A trip's miles
        # spread evenly over the trip, as this file had it until 2026-12-30, loses the day's miles of a car that works by day and stands by night:
        # 133.2 a car on run 733cce1e, against 145.6 driven.)
        road = c.execute("SELECT COALESCE(avg(speed_kmh) * count(*), 0) FROM ottoq_telemetry_packets WHERE sim_run_id = %s AND sim_clock_at > %s AND sim_clock_at <= %s", (run, lo, t1)).fetchone()[0]
        miles = float(road) * 0.621371 * (t1 - t0).total_seconds() / 3600 / ticks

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

        def ask(svc, start):                # when a job that began at start was asked for; the gate when nobody noted it
            at = [x for x in due.get((v, svc), []) if a - timedelta(hours=3) <= x <= start]
            # a report about a car that stands here with that very job already done asks for it again, and lab.asked keeps only the first request of a visit
            at += [x for x in report.get((v, svc), []) if x <= start and any(w[3] == svc and w[1] <= x for w in lg)]
            return max(a, max(at)) if at else a
        st = [x for x in seat[v] if a <= x[0] <= end]
        work = sorted([(x[0], x[1], a) for x in ss] + [(x[0], x[1], ask(x[3], x[0])) for x in lg])
        visit = [w for w in done[v] if w[0] <= end and w[0] >= a - timedelta(hours=3)]
        atoms = [y for w in visit for y in w[1]]
        r = {"car": v, "gate": a, "left": b, "seen": seen, "plug": ss[0][0] if ss else None,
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
            for x, y, k in sorted((w[0], min(w[1], ss[0][0]), w[2]) for w in lg if w[2] in ("wash", "detail", "service") and w[0] < ss[0][0]):
                if y > max(x, reach):
                    in_bay += mins(max(x, reach), y)
                    reach = y
            r["charge_wait"] = mins(a, ss[0][0]) - in_bay
            r["again"] = [mins(p[1], q[0]) - sum(overlap(w[0], w[1], p[1], q[0]) for w in lg if w[2] in ("wash", "detail", "service")) for p, q in zip(ss, ss[1:])]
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
        r["why"] = x[3] if x else ("here at the start" if not seen else "none")
        r["soc_call"] = float(x[4]) if x and x[4] is not None else None
        r["called"] = x[1] if x else None
        rec.append(r)

    day = [r for r in rec if r["gate"] >= lo and r["seen"]]
    # waits: finished ones, and the ones still running when the day ended (counted only once past the limit, so a car that
    # arrived a minute before the end is not a failure and not a pass)
    charge = [x for r in day if r["plug"] for x in (r["charge_wait"], *r["again"])]
    # (a car in a bay when the day ends is not waiting for its post, nor for its wash)
    dry = lambda r, a: mins(a, t1) - sum(overlap(x, y, a, t1) for x, y, k in seat[r["car"]] if k in ("service_bay", "wash_bay", "detail_bay"))
    stuck = [x for r in day if not r["plug"] and r["left"] is None and r["charge_open"] and (x := dry(r, r["gate"])) > LIMIT]
    stuck += [mins(r["cut_off"], t1) for r in day if r["cut_off"] and mins(r["cut_off"], t1) > LIMIT]
    wash = [r["wash_wait"] for r in rec if r["wash"] and r["wash"] >= lo]
    wash_stuck = [dry(r, max(r["last_work"], r["asks"][-1 if not r["charge_open"] else -2][0], lo)) for r in rec if r["left"] is None and r["wash_open"] and not r["wash"]]
    wash_stuck = [x for x in wash_stuck if x > LIMIT]
    bay_stuck = [(r["car"], t1, w) for r in rec if r["bay_open"] and (w := mins(max(r["bay_open"], lo), t1)) > LIMIT]
    seats = [(r["car"], at, w) for r in rec for at, w in ([(r["bay"], r["bay_wait"])] if r["bay"] else []) + r["bay_again"] if at >= lo] + bay_stuck
    bay = [w for _, _, w in seats]
    # upkeep that is not due is sent to an empty bay by OTTO-Q itself, so it never waits: the bays are judged on the jobs that came by themselves
    planned = lambda v, at: any(0 <= mins(x, at) <= 10 for x in ahead[v])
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
        wk = sorted([(x[0], x[1], "charging") for x in sess[v]] + [(x[0], x[1], "being cleaned, checked or repaired") for x in legs[v]])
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
    # how long a car goes without the depot seeing it: every stretch off site that touches the measured day, by its length. One
    # that began before the run is counted from the run's start, so it is at least this long
    away = {v: 0.0 for v in ids}
    for v in ids:
        gate = t0 if state_at(v, t0) in ROAD else None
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
    checks = {"charge": within(charge + stuck) >= PASS, "wash": within(wash + wash_stuck) >= PASS, "every job": within(allw) >= PASS, "no car left at the gate": not stuck,
              "riders, 8 AM to 10 PM": 100 * met_day >= RIDERS, "battery stock": None not in stock and stock[1] >= stock[0] - STOCK, "no car left short or with work open": not short and not opened, "no car ran flat": not low or min(low) > 1}
    return {
        "pass": all(checks.values()), "fails_on": [k for k, x in checks.items() if not x], "power_trips": outages,
        "db": db, "run": str(run), "fleet": len(ids), "rules": rules, "dials": dials, "ticks": ticks, "from": lo.isoformat(), "to": t1.isoformat(), "hours": round(H, 2),
        "charge_wait": shape(charge + stuck), "never_plugged": len(stuck), "second_posts": shape([x for r in day if r["plug"] for x in r["again"]]),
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
        "asked_by_hour": [round(sum(ask[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "out_by_hour": [round(sum(out_at[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "inside_by_hour": [round(sum(inside_at[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "most_inside": max(inside_at), "over_places_ticks": sum(x > PLACES for x in inside_at), "most_without_a_stall": max(nostall_at),
        "most_resting_elsewhere": max(max(0, o - a) for a, o in zip(ask, out_at)),
        "most_resting_elsewhere_day": max(by_day, default=0), "most_resting_elsewhere_night": max(by_night, default=0),
        "resting_elsewhere_by_hour": [round(sum(spare[i:i + 12]) / 12) for i in range(0, len(grid), 12)],
        "gate_busiest_hour": {"in": max(gate_in.values(), default=0), "out": max(gate_out.values(), default=0), "both": max((gate_in[h] + gate_out[h] for h in {*gate_in, *gate_out}), default=0)},
        "longest_out_h": round(max(away.values(), default=0.0), 1), "cars_out_over_25_h": sum(x > 25 for x in away.values()), "cars_not_seen": len(ids) - len({r["car"] for r in rec if (r["left"] or t1) >= lo}),
        "car_hours_without_a_stall": round(sum(nostall_at) / 12, 1),
        "posts_charging": round(posts_busy, 1), "posts_held": round(held, 1), "charges": sum(1 for v in ids for x in sess[v] if x[0] >= lo),
        "kwh_per_car": round(sum(x[4] * overlap(x[0], x[1], lo, t1) / max(1e-9, mins(x[0], x[1])) for v in ids for x in sess[v]) / len(ids) * 24 / H, 1),
        "miles_per_car": round(miles / len(ids) * 24 / H, 1),
        "chargers_mwh_a_day": round(float(power[0]) * 24 / 1000, 1) if power[0] is not None else None, "chargers_peak_kw": round(float(power[1])) if power[1] is not None else None,
        "grid_peak_kw": round(float(power[2])) if power[2] is not None else None,
        "battery_stock_pct": stock, "battery_stock_change_kwh_per_car": round(stock_kwh / len(ids), 1),
        "why": {k: {"visits": m, "battery_at_call": round(sum(r["soc_call"] for r in day if r["why"] == k and r["soc_call"] is not None) / max(1, sum(1 for r in day if r["why"] == k and r["soc_call"] is not None)), 1),
                    "battery_at_plug": round(sum(r["soc_in"] for r in day if r["why"] == k and r["soc_in"] is not None) / max(1, sum(1 for r in day if r["why"] == k and r["soc_in"] is not None)), 1),
                    "wait": shape([r["charge_wait"] for r in day if r["why"] == k and r["plug"]])["mean"]} for k, m in why.most_common()},
        "emptiest_at_gate_pct": round(min(low), 1) if low else None, "at_gate_under_5_pct": sum(x < 5 for x in low),
        "towed_or_stranded": faults, "left_short": short, "left_with_work_open": opened,
        "planner_ticks": len(plan), "most_waiting": max((p[3] for p in plan), default=None),
        "long_waits": sorted([{"car": r["car"][:8], "gate": r["gate"].astimezone(CT).strftime("%d %H:%M"), "why": r["why"], "min": round(max(r["charge_wait"], *r["again"]) if r["plug"] and r["again"] else r["charge_wait"] if r["plug"] else dry(r, r["gate"]))}
                              for r in day if (r["plug"] and max([r["charge_wait"], *r["again"]]) > LIMIT) or (not r["plug"] and r["left"] is None and r["charge_open"] and dry(r, r["gate"]) > LIMIT)], key=lambda x: -x["min"])[:40],
        "long_washes": sorted([{"car": r["car"][:8], "at": r["wash"].astimezone(CT).strftime("%d %H:%M"), "why": r["why"], "min": round(r["wash_wait"])} for r in rec if r["wash"] and r["wash"] >= lo and r["wash_wait"] > LIMIT], key=lambda x: -x["min"])[:40],
        "long_bays": sorted([{"car": v[:8], "at": at.astimezone(CT).strftime("%d %H:%M"), "min": round(w), "still_waiting": at == t1, "a_bay_did_upkeep_ahead": any(a < at and b > at - timedelta(minutes=w) for a, b in early)} for v, at, w in seats if w > LIMIT], key=lambda x: -x["min"]),
    }


def line(d: dict) -> str:
    c, w, b = d["charge_wait"], d["wash_wait"], d["bay_wait"]
    g = d["gate_busiest_hour"]
    return (f"{d['db'].removeprefix('ottoq_cap_normal_day_')}  run {d['run'][:8]}  {d['fleet']} cars, last {d['hours']} h ({d['ticks']} ticks)   {'PASS' if d['pass'] else 'FAIL on ' + ', '.join(d['fails_on'])}; waits over 30 minutes: {', '.join(f'{k} {n}' for k, n in d['over_30_by_job'].items())}, the longest {d['longest_wait']}\n"
            f"  charge wait  avg {c['mean']}  95th {c['p95']}  longest {c['max']}  within 30: {c['within_30_pct']}% of {c['n']} (never plugged {d['never_plugged']}; a second post after a fault {d['second_posts']['n']}, longest {d['second_posts']['max']})\n"
            f"    by owner: " + ", ".join(f"{o} {x['mean']} avg {x['max']} longest, {x['within_30_pct']}% of {x['n']} within 30" for o, x in d["charge_wait_by_owner"].items()) + "\n"
            f"    by car: " + ", ".join(f"{o} {x['mean']} avg {x['max']} longest, {x['within_30_pct']}% of {x['n']}" for o, x in d["charge_wait_by_model"].items()) + "\n"
            f"  wash wait    avg {w['mean']}  95th {w['p95']}  longest {w['max']}  within 30: {w['within_30_pct']}% of {w['n']}   bay wait avg {b['mean']} longest {b['max']} within 30: {b['within_30_pct']}% of {b['n']} (not planned ahead: {d['bay_wait_not_planned']['within_30_pct']}% of {d['bay_wait_not_planned']['n']}; still waiting at the end {d['never_in_a_bay']})\n"
            f"  every wait within 30: {d['any_wait_within_30_pct']}%   gate to ready avg {d['gate_to_ready']['mean']} 95th {d['gate_to_ready']['p95']}   standing idle in it avg {d['idle_before_ready']['mean']}   gate to leaving avg {d['gate_to_leaving']['mean']}\n"
            f"  visits {d['visits']} ({d['visits_per_car']} a car), departures {d['departures']}, washes {d['washes']} ({d['washes_per_car']} a car), charges {d['charges']}, posts charging {d['posts_charging']} held {d['posts_held']}, {d['kwh_per_car']} kWh and {d['miles_per_car']} miles a car, chargers {d['chargers_mwh_a_day']} MWh a day and {d['chargers_peak_kw']} kW in their highest quarter hour, fleet battery {d['battery_stock_pct'][0]}% -> {d['battery_stock_pct'][1]}% ({d['battery_stock_change_kwh_per_car']:+} kWh a car)\n"
            f"  hours: {d['hours_pct']}   rider hours met {d['rider_hours_met_pct']}% (worst hour {min(d['rider_hours_met_by_hour'])}%)\n"
            f"  most inside {d['most_inside']} (over {PLACES} on {d['over_places_ticks']} ticks), most without a stall {d['most_without_a_stall']} ({d['car_hours_without_a_stall']} car-hours), most resting elsewhere: day {d['most_resting_elsewhere_day']}, night {d['most_resting_elsewhere_night']}\n"
            f"  gate, busiest hour: {g['in']} in, {g['out']} out, {g['both']} both ways; longest off site {d['longest_out_h']} h, {d['cars_out_over_25_h']} cars over 25 h, {d['cars_not_seen']} not at the depot all day\n"
            f"  why home: " + ", ".join(f"{k} {x['visits']} @{x['battery_at_call']}%" for k, x in d["why"].items()) + "\n"
            f"  emptiest at the gate {d['emptiest_at_gate_pct']}%, under 5%: {d['at_gate_under_5_pct']}, towed or stranded {d['towed_or_stranded']}, left short {d['left_short']}, left with work open {d['left_with_work_open']}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dbs", nargs="+")
    ap.add_argument("--hours", type=float, default=24.0)
    ap.add_argument("--out")
    ap.add_argument("--long", action="store_true")
    a = ap.parse_args()
    for db in a.dbs:
        d = read(db, a.hours)
        if a.out:
            with open(a.out, "a") as f:
                f.write(json.dumps(d, default=str) + "\n")
        print(line(d))
        print("  by hour from", d["from"][11:16], "UTC: asked", d["asked_by_hour"], "\n    out", d["out_by_hour"], "\n    inside", d["inside_by_hour"])
        if a.long:
            print("  long charge waits:", d["long_waits"], "\n  long wash waits:", d["long_washes"], "\n  long service bay waits:", d["long_bays"])


if __name__ == "__main__":
    main()

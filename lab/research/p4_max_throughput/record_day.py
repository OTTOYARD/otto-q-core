#!/usr/bin/env python3
"""Record a lab day the way the cockpit would have seen it, so that a day with hundreds of cars can be played back.

  follow   while an engine day runs, read public.ottoq_twin_snapshot (the function the cockpit itself reads) once after
           every tick and write what changed, one JSON line a tick. Read-only: the run cannot tell it is watched. Started again
           on the same file, it goes on from the last line: also on a copy of the day made by continue_day.py, which keeps the run.
  pack     turn those lines, the depot's layout and the day's score into the one file the cockpit's recorded-day page plays. A score made with
           score_day.py --clock also carries each job's start and wait, the chargers' power each minute and how many cars riders would take, for the page's moving charts.
           With --db (the day's database) a car that the engine is done with is packed as ready, also where it stands among the cars that wait (see `ready`).

Only what the yard draws is kept: each car's state, stall and battery; its bay seat; the arm's work in its cabin; the timed
legs of cars on site; and stalls held, faulted or on the arm. Nothing is worked out here that the engine did not say.

Usage: /var/tmp/ottoq_lab_venv/bin/python -I record_day.py follow DB --out FILE.jsonl
       /var/tmp/ottoq_lab_venv/bin/python -I record_day.py pack FILE.jsonl --name NAME [--score scores.jsonl] [--from INSTANT --hours H] [--db DB] --out FILE.json
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time

HOST, PORT = os.environ.get("LAB_HOST", "/var/tmp"), int(os.environ.get("LAB_PORT", "55433"))
TWIN = "11111111-1111-1111-1111-111111111111"
AWAY = ("deployed", "offline", "en_route_to_deployment")
LEG = ("leg_id", "vehicle_id", "seq", "leg_type", "intent", "kind", "from_stall", "to_stall", "start_sim", "end_sim", "duration_s", "status", "geometry")
STALL = ("status", "vehicle_id", "tethered", "tether_direction", "tether_phase", "reserved_by", "charger_state", "fault_code", "fault_until")


def cabin(v: dict) -> list | None:
    """The atoms the stall's arm works on (or a cabin stop): the only part of a visit the yard draws."""
    a = [x for x in (v.get("visit") or {}).get("atoms") or [] if x.get("robot_stall_id") or x.get("cabin_stop_stall_id")]
    return [{k: x.get(k) for k in ("svc", "status", "performed_by", "started_at", "ends_at", "done_at", "robot_stall_id", "cabin_stop_stall_id") if x.get(k) is not None} for x in a] or None


def prune(s: dict) -> dict:
    cars = {}
    for v in s["fleet"]["vehicles"]:
        c = [v["state"], v.get("stall_id"), round(v["soc"]) if v.get("soc") is not None else None]
        if v["state"] not in AWAY:
            seat, arm = v.get("bay_seat"), cabin(v)
            if seat or arm:
                c.append(seat)
            if arm:
                c.append(arm)
        cars[v["id"]] = c
    here = {k: c[1] for k, c in cars.items() if c[0] not in AWAY}
    legs = {}
    for x in s.get("legs") or []:
        if x["vehicle_id"] not in here:
            continue
        # a drive under way, or work under way at the stall the car stands on
        if x["status"] == "active" and (x["kind"] == "travel" or x.get("to_stall") == here[x["vehicle_id"]] or x.get("from_stall") == here[x["vehicle_id"]]):
            legs[x["leg_id"]] = {k: x.get(k) for k in LEG if x.get(k) is not None}
    stalls = {}
    for x in s.get("stalls_status") or []:
        y = {k: x[k] for k in STALL if x.get(k) not in (None, False)}
        if y.get("tether_direction") != "charging" and x.get("tether_until") and x.get("tethered"):
            y["tether_until"] = x["tether_until"]
        stalls[x["id"]] = y
    return {"cars": cars, "legs": legs, "stalls": stalls}


def diff(a: dict, b: dict) -> dict:
    """What to set, and what is gone (null)."""
    return {**{k: v for k, v in b.items() if a.get(k) != v}, **{k: None for k in a if k not in b}}


def put(now: dict, line: dict) -> None:
    """Bring a full picture up to date with one recorded line."""
    for p in now:
        for k, v in line[p].items():
            now[p].pop(k, None) if v is None else now[p].__setitem__(k, v)


def follow(db: str, out: str) -> None:
    import psycopg
    last, seen, wrote, first = None, {"cars": {}, "legs": {}, "stalls": {}}, 0, None
    for line in open(out) if os.path.exists(out) else ():
        x = json.loads(line)
        first, last = first or x["head"]["run"], x["k"]
        put(seen, x)
    with psycopg.connect(host=HOST, port=PORT, user="postgres", dbname=db, autocommit=True) as c, open(out, "a") as f:
        c.execute("SET default_transaction_read_only = on")
        c.execute("SET timezone = 'UTC'")
        run = None
        while run is None:
            r = c.execute("SELECT sim_run_id FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1").fetchone()
            run = r[0] if r else time.sleep(2)
        if first and first != str(run):
            raise SystemExit(f"{out} holds run {first}, and {db} is run {run}")
        while True:
            tick, status = c.execute("SELECT tick_count, status FROM ottoq_sim_runs WHERE sim_run_id = %s", (run,)).fetchone()
            if status != "running":        # the last frame of a finished run is an emptied depot, so it is not kept
                break
            if tick == last:
                time.sleep(0.2)
                continue
            s = c.execute("SELECT public.ottoq_twin_snapshot(%s)", (run,)).fetchone()[0]
            if not s or s["run"]["status"] != "running":
                break
            now = prune(s)
            asked = c.execute("SELECT public.ottoq_deploy_target_now(%s, %s, %s)", (run, TWIN, s["run"]["sim_clock"])).fetchone()[0]
            line = {"k": s["run"]["tick_count"], "t": s["run"]["sim_clock"], "asked": int(asked or 0), **{p: diff(seen[p], now[p]) for p in now}}
            if first is None:
                first = str(run)
                layout = c.execute("SELECT public.ottoq_twin_depot_layout(%s)", (TWIN,)).fetchone()[0]
                line["head"] = {"run": str(run), "db": db, "seed": s["run"]["seed"], "layout": layout, "arm": (s.get("arm") or {}).get("timings"),
                                "roster": [{k: v.get(k) for k in ("id", "av_id", "make", "model", "platform", "port")} for v in s["fleet"]["vehicles"]]}
            f.write(json.dumps(line, separators=(",", ":")) + "\n")
            f.flush()
            seen, last, wrote = now, s["run"]["tick_count"], wrote + 1
    print(f"{db}: {wrote} ticks recorded to {out}", file=sys.stderr)


SCORE = ("charge_wait", "wash_wait", "bay_wait", "any_wait_within_30_pct", "over_30", "never_plugged", "visits", "visits_per_car", "departures", "washes",
         "gate_to_ready", "hours_pct", "rider_hours_met_pct", "met_of_all_riders_pct", "posts_charging", "charges", "kwh_per_car", "miles_per_car", "battery_stock_pct", "why",
         "emptiest_at_gate_pct", "towed_or_stranded", "left_short", "left_with_work_open", "most_resting_elsewhere", "most_inside", "from", "to",
         "pass", "fails_on", "rules", "left_with_one_or_two_small_codes_open", "most_resting_elsewhere_day", "most_resting_elsewhere_night", "most_parked_in_the_city_day", "most_parked_in_the_city_night", "longest_out_h", "cars_not_seen",
         "faults", "reports", "left_with_a_fault_open")


def ready(day: dict, db: str) -> None:
    """A car that the engine is done with can stand in staged_awaiting_service: the engine's top-off for idle cars (twin.ottoq_opportunistic_scan) puts it there, its own step for the car says "ready", and
    the dispatcher may send it out at once (ottoq.ottoq_plan_dispatch_tick). The page would count it among the cars that wait for a charger. So it is packed as what it is, ready: staged_for_departure.
    The step is not in the snapshot. It is read from the run's own events."""
    import psycopg
    from datetime import datetime
    wait, done = (day["states"].index(x) if x in day["states"] else None for x in ("staged_awaiting_service", "staged_for_departure"))
    if wait is None:
        return
    if done is None:
        day["states"].append("staged_for_departure"); done = len(day["states"]) - 1
    t0, steps = datetime.fromisoformat(day["from"]).timestamp(), {c[0]: [] for c in day["cars"]}
    with psycopg.connect(f"dbname={db} host={HOST} port={PORT} user=postgres", autocommit=True) as c:
        c.execute("SET default_transaction_read_only = on")
        for car, at, step in c.execute("""SELECT entity_id::text, extract(epoch FROM sim_clock_at), payload->'diff'->'config'->'to'->>'svc_step' FROM public.ottoq_events
                                           WHERE event_type = 'vehicle.state_changed' AND sim_run_id = %s AND payload->'diff'->'config'->'to' IS NOT NULL ORDER BY event_seq""", (day["run"],)):
            if car in steps and (not steps[car] or steps[car][-1][1] != step):
                steps[car].append((float(at) - t0, step))
    if not any(steps.values()):
        raise SystemExit(f"{db} has no events of run {day['run']}")
    cur, pos = {}, [0] * len(day["cars"])
    for tick in day["ticks"]:
        told, tick[2] = {tick[2][i]: tick[2][i + 1:i + 4] for i in range(0, len(tick[2]), 4)}, []
        for i, c in enumerate(day["cars"]):
            mine = steps[c[0]]
            while pos[i] < len(mine) and mine[pos[i]][0] <= tick[0]:
                pos[i] += 1
            was = cur.get(i)
            real = told[i] if i in told else was[0]
            shown = [done, *real[1:]] if real[0] == wait and pos[i] and mine[pos[i] - 1][1] == "ready" else list(real)
            if was is None or shown != was[1]:
                tick[2] += [i, *shown]
            cur[i] = (real, shown)


def pack(src: str, name: str, scores: str, start: str | None, hours: float, out: str, db: str | None = None) -> None:
    """One file the page can play: whole numbers for cars and stalls, seconds from the start for clocks, and only what changes."""
    from datetime import datetime, timedelta
    lines = [json.loads(x) for x in open(src)]
    head = lines[0]["head"]
    clock = lambda x: datetime.fromisoformat(x.replace("Z", "+00:00"))
    # a weekend has one score a day, all under one run: the day is the one that starts at --from
    score = next((r for r in map(json.loads, reversed(open(scores).readlines())) if r["run"] == head["run"] and (start is None or clock(r["from"]) == clock(start))), None)
    if score is None:
        raise SystemExit(f"no score for run {head['run']}{' from ' + start if start else ''} in {scores}: score the day first")
    lo = clock(start) if start else clock(score["from"])
    hi = lo + timedelta(hours=hours)
    car = {r["id"]: i for i, r in enumerate(head["roster"])}
    stall = {x["id"]: i for i, x in enumerate(head["layout"]["stalls"])}
    states, ports, legs = [], [], {}

    def index(xs: list, x) -> int:
        if x not in xs:
            xs.append(x)
        return xs.index(x)
    sec = lambda x: None if x is None else round((clock(x) - lo).total_seconds(), 1)
    at = lambda x: -1 if x is None else stall.get(x, -1)

    def small(kind: str, k: str, v):
        """One change, in the file's short form."""
        if kind == "legs":
            n = legs.setdefault(k, len(legs))
            if v is None:
                return [n]
            return [n, car[v["vehicle_id"]], v["seq"], v["leg_type"], v.get("intent"), v["kind"], at(v.get("from_stall")), at(v.get("to_stall")),
                    sec(v.get("start_sim")), sec(v.get("end_sim")), v.get("duration_s"), v["geometry"]]
        if v is None:
            return [stall[k]]
        y = {a: b for a, b in v.items() if a not in ("vehicle_id", "reserved_by", "tether_until", "fault_until")}
        y.update({a: car[v[a]] for a in ("vehicle_id", "reserved_by") if v.get(a) in car})
        y.update({a: sec(v[a]) for a in ("tether_until", "fault_until") if v.get(a)})
        return [stall[k], y]

    def work(c: list) -> list:
        """A car's bay seat and the arm's jobs in its cabin."""
        seat, arm = c[3] if len(c) > 3 else None, c[4] if len(c) > 4 else None
        if seat:
            seat = {**seat, "since": sec(seat.get("since")), "ends_at": sec(seat.get("ends_at"))}
        if arm:
            arm = [{**{a: b for a, b in x.items() if not a.endswith(("_at", "_stall_id"))}, **{a: sec(x[a]) for a in ("started_at", "ends_at", "done_at") if x.get(a)},
                    **{a: at(x[a]) for a in ("robot_stall_id", "cabin_stop_stall_id") if x.get(a)}} for x in arm]
        return [seat, arm]

    def frame(cars: dict, lg: dict, st: dict, clk: str, asked) -> list:
        flat, extra = [], []
        for k, c in cars.items():
            if c is None:
                continue
            flat += [car[k], index(states, c[0]), at(c[1]), -1 if c[2] is None else c[2]]
            if len(c) > 3:
                extra.append([car[k], *work(c)])
        return [sec(clk), asked, flat, extra, [small("legs", k, v) for k, v in lg.items()], [small("stalls", k, v) for k, v in st.items() if k in stall]]
    now, ticks = {"cars": {}, "legs": {}, "stalls": {}}, []
    for n, x in enumerate(lines):
        t = clock(x["t"])
        if t > hi:
            break
        put(now, x)
        if t < lo:
            continue
        # the first kept tick carries everything, the rest what changed
        ticks.append(frame(now["cars"], now["legs"], now["stalls"], x["t"], x.get("asked")) if not ticks else frame(x["cars"], x["legs"], x["stalls"], x["t"], x.get("asked")))
    if not ticks:
        raise SystemExit("nothing was recorded in that window")
    day = {"v": 1, "name": name, "run": head["run"], "seed": head["seed"], "fleet": len(car), "from": lo.isoformat(), "clock_utc": lo.strftime("%H:%M"),
           "step_s": round(ticks[1][0] - ticks[0][0]), "arm": head["arm"], "layout": head["layout"],
           "cars": [[r["id"], r["av_id"], r["make"], r["model"], r["platform"], -1 if not r["port"] else index(ports, r["port"])] for r in head["roster"]],
           "ports": ports, "states": states, "score": {k: score.get(k) for k in SCORE}, "ticks": ticks}
    if score.get("clock"):
        kinds = {"charge": 0, "wash": 1, "bay": 2}
        day["jobs"] = [[at, kinds[k], x, car[v]] for at, k, x, v in score["clock"]["jobs"]]
        day["still_waiting"] = [[kinds[k], x] for k, x in score["clock"]["still_waiting"]]
        for k in ("kw", "riders"):          # one value a tick; riders: what they would take, where a tick's own `asked` stops at 90% of the fleet
            curve = score["clock"].get(k)
            if curve and len(curve) - len(ticks) not in (0, 1):          # a run that ends with its day has no frame of its last minute (see follow)
                raise SystemExit(f"{len(curve)} values of {k} for {len(ticks)} ticks: the recording has a gap")
            if curve:
                day[k] = curve[:len(ticks)]
    if db:
        ready(day, db)
    with open(out, "w") as f:
        json.dump(day, f, separators=(",", ":"))
    print(f"{name}: {len(ticks)} ticks from {lo:%H:%M} UTC, {os.path.getsize(out) / 1e6:.2f} MB, {len(states)} states, {len(ports)} inlets", file=sys.stderr)


def main() -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="what", required=True)
    a = sub.add_parser("follow")
    a.add_argument("db")
    a.add_argument("--out", required=True)
    b = sub.add_parser("pack")
    b.add_argument("src")
    b.add_argument("--name", required=True)
    b.add_argument("--score", default="scores.jsonl")
    b.add_argument("--from", dest="start", help="an instant, UTC (2026-09-02T11:00:00+00:00); the start of the day scored last by default. Give it for a day of a weekend")
    b.add_argument("--hours", type=float, default=24.0)
    b.add_argument("--db", help="the day's database, to pack a car as ready when the engine is done with it")
    b.add_argument("--out", required=True)
    x = ap.parse_args()
    if x.what == "follow":
        follow(x.db, x.out)
    else:
        pack(x.src, x.name, x.score, x.start, x.hours, x.out, x.db)


if __name__ == "__main__":
    main()

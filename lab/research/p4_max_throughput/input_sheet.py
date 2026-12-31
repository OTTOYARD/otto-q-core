#!/usr/bin/env python3
"""The input sheet of finished lab runs: what the cars and the stations really did in each of their whole days, 6 AM to 6 AM Central. How far, how long, how often.

score_day.py says how long cars waited. This says what they waited FOR: the drive home, the minutes on a charger by car model, every job's own
minutes, trips home and miles a day, and the battery at each step. It reads the engine's own records and works out nothing else.

Usage: /var/tmp/ottoq_lab_venv/bin/python -I input_sheet.py DB... [--out input_sheet.json]      (every whole day counts the same)
"""
from __future__ import annotations

import argparse
import json
from datetime import timedelta
from zoneinfo import ZoneInfo

import psycopg

TWIN = "11111111-1111-1111-1111-111111111111"
RUN = "(SELECT sim_run_id FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1)"
NAMES = {"wash": "robot wash, outside", "interior_tidy": "cabin clean by the arm, on the charger", "detail": "deep cabin clean", "sensor_clean": "sensor clean", "inspect": "walk-around check",
         "perimeter_walkaround": "yard check of a parked car", "item_retrieval": "lost item taken out", "software_update": "software update, on the charger", "remote_diagnostics": "remote check", "service": "job in a service bay"}


def shape(xs: list[float]) -> dict | None:
    xs = sorted(xs)
    if not xs:
        return None
    q = lambda p: xs[min(len(xs) - 1, int(p * len(xs)))]
    return {"n": len(xs), "mean": round(sum(xs) / len(xs), 1), "p5": round(q(.05), 1), "p50": round(q(.5), 1), "p95": round(q(.95), 1)}


def read(db: str) -> list[dict]:
    """Every whole day of the run, 6 AM to 6 AM. The first twelve hours, in which the engine finds its rhythm, are left out."""
    with psycopg.connect(host="/var/tmp", port=55433, user="postgres", dbname=db) as c:
        c.execute("SET default_transaction_read_only = on")
        run, t0, t1, fleet = c.execute(f"""SELECT sim_run_id, sim_clock_start + interval '12 hours', sim_clock_current, (SELECT count(*) FROM vehicles WHERE home_depot_id = '{TWIN}' AND category = 'autonomous')
                                             FROM ottoq_sim_runs WHERE sim_run_id = {RUN}""").fetchone()
        mix = c.execute(f"""SELECT v.make || ' ' || v.model, v.battery_capacity_kwh::float, v.inlet_max_kw::float, count(*) FROM vehicles v WHERE v.home_depot_id = '{TWIN}' AND v.category = 'autonomous' GROUP BY 1, 2, 3 ORDER BY 4 DESC""").fetchall()
        whole = round((t1 - t0).total_seconds() / 86400)
        if whole < 1 or abs((t1 - t0).total_seconds() - whole * 86400) > 120:
            raise SystemExit(f"{db}: the run does not end with a whole day ({t0} to {t1})")
        days = []
        for k in range(whole):
            span = (t0 + timedelta(days=k), t0 + timedelta(days=k + 1))
            # a trip: out of the gate, called, back at the gate
            trips = c.execute("""SELECT extract(epoch FROM returning_started_at - dispatched_at) / 3600.0, extract(epoch FROM actual_return_at - returning_started_at) / 60.0, miles_driven::float,
                                          (return_evidence->'lab_appointment'->>'drive_min')::float          -- what the planner took this drive to be, when it made the appointment
                                   FROM ottoq_vehicle_dispatches WHERE sim_run_id = %s AND actual_return_at > %s AND actual_return_at <= %s AND returning_started_at IS NOT NULL""", (run, *span)).fetchall()
            # a charge that ran to its end: minutes with power, battery before and after, energy, by car
            charges = c.execute("""SELECT v.make || ' ' || v.model, v.battery_capacity_kwh::float, v.inlet_max_kw::float, extract(epoch FROM s.ended_at - s.started_at) / 60.0, s.soc_start::float, s.soc_end::float, s.energy_delivered_kwh::float
                                     FROM ocpp_sessions s JOIN vehicles v ON v.id = s.vehicle_id JOIN stalls st ON st.id = s.stall_id
                                    WHERE s.sim_run_id = %s AND s.ended_at > %s AND s.ended_at <= %s AND st.stall_type = 'dcfc' AND s.soc_end - s.soc_start >= 3""", (run, *span)).fetchall()
            jobs = c.execute("""SELECT leg_type, COALESCE(duration_basis->>'atom', ''), extract(epoch FROM actual_end_sim - actual_start_sim) / 60.0 FROM ottoq_itinerary_legs
                                 WHERE sim_run_id = %s AND status = 'done' AND actual_end_sim > %s AND actual_end_sim <= %s AND actual_start_sim IS NOT NULL""", (run, *span)).fetchall()
            days.append({"db": db, "run": str(run), "fleet": fleet, "day": span[0].astimezone(ZoneInfo("America/Chicago")).strftime("%A"), "trips": trips, "charges": charges, "jobs": jobs, "mix": mix})
    return days


def sheet(days: list[dict]) -> dict:
    n = sum(d["fleet"] for d in days)
    trips, charges, jobs = ([x for d in days for x in d[k]] for k in ("trips", "charges", "jobs"))
    f = lambda xs, i: [float(x[i]) for x in xs if x[i] is not None]
    cars = {}
    for d in days:
        for m, kwh, kw, k in d["mix"]:
            key = (m, float(kwh), float(kw or 0))
            cars[key] = cars.get(key, 0) + k
    by = {}
    for m, kwh, kw, mins, s0, s1, e in charges:
        by.setdefault((m, float(kwh), float(kw or 0)), []).append((mins, s0, s1, e))
    kept = [(float(x[1]) - x[3], x[3]) for x in trips if x[3] is not None]          # minutes past the plan, and the plan
    late = [x for x, _ in kept if x > 3]
    out = {"days": [{"db": d["db"], "run": d["run"], "fleet": d["fleet"], "day": d["day"]} for d in days],
           "trips_home_a_car_a_day": round(len(trips) / n, 2), "hours_out_before_the_call": shape(f(trips, 0)), "minutes_from_the_call_to_the_gate": shape(f(trips, 1)), "miles_a_trip": shape(f(trips, 2)),
           "drives_against_the_plan": {"n": len(kept), "planned_min": round(sum(p for _, p in kept) / len(kept), 1), "over_it_on_average_min": round(sum(x for x, _ in kept) / len(kept), 1), "within_2_min_pct": round(100 * sum(abs(x) <= 2 for x, _ in kept) / len(kept)),
                                       "late_pct": round(100 * len(late) / len(kept)), "late_by_on_average_min": round(sum(late) / max(1, len(late)))} if kept else None,
           "charge": {"minutes": shape(f(charges, 3)), "battery_at_the_plug": shape(f(charges, 4)), "battery_when_done": shape(f(charges, 5)), "kwh": shape(f(charges, 6))},
           "charge_by_car": [{"car": m, "battery_kwh": kwh, "peak_kw": kw, "cars_in_100": round(100 * cars.get((m, kwh, kw), 0) / n, 1), "charges": len(xs), "minutes": round(sum(float(x[0]) for x in xs) / len(xs), 1),
                              "from_pct": round(sum(float(x[1]) for x in xs) / len(xs), 1), "to_pct": round(sum(float(x[2]) for x in xs) / len(xs), 1), "kwh": round(sum(float(x[3]) for x in xs) / len(xs), 1)}
                             for (m, kwh, kw), xs in sorted(by.items(), key=lambda kv: -len(kv[1]))],
           "jobs": {}}
    for leg, name in NAMES.items():
        xs = [float(m) for k, _, m in jobs if k == leg]
        if xs:
            out["jobs"][name] = {**shape(xs), "a_car_a_day": round(len(xs) / n, 3)}
    bay = {}
    for k, atom, m in jobs:
        if k == "service":
            bay.setdefault(atom or "not named", []).append(float(m))
    out["service_bay_jobs"] = {k: shape(v) for k, v in sorted(bay.items(), key=lambda kv: -len(kv[1]))}
    # the same in words, for input_table.py
    p = out["drives_against_the_plan"]
    span = lambda x: f"{x['mean']:.0f} minutes on average, {x['p5']:.0f} to {x['p95']:.0f} for 90 of 100"
    out["say"] = {"charge": span(out["charge"]["minutes"]), "home": span(out["minutes_from_the_call_to_the_gate"]).replace("minutes on average", "minutes from the call to the gate on average"), "trips": f"{out['trips_home_a_car_a_day']} a car a day",
                  "plan": f"{p['within_2_min_pct']} of 100 drives took the planned minutes, and {p['late_pct']} took longer, by {p['late_by_on_average_min']} minutes on average" if p else "not measured"}
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("db", nargs="+")
    ap.add_argument("--out")
    a = ap.parse_args()
    s = sheet([x for d in a.db for x in read(d)])
    if a.out:
        json.dump(s, open(a.out, "w"), indent=1)
    w = lambda x, u: "none" if not x else f"{x['mean']}{u} on average (5 in 100 under {x['p5']}, half under {x['p50']}, 95 in 100 under {x['p95']}; n {x['n']})"
    print("days:", ", ".join(f"{d['day']} {d['run'][:8]}, {d['fleet']} cars" for d in s["days"]))
    print("trips home a car a day:", s["trips_home_a_car_a_day"])
    print("out before the call:", w(s["hours_out_before_the_call"], " h"))
    print("from the call to the gate:", w(s["minutes_from_the_call_to_the_gate"], " min"))
    print("miles a trip:", w(s["miles_a_trip"], ""))
    print("drives home against the plan:", s["drives_against_the_plan"])
    for k, u in (("minutes", " min"), ("battery_at_the_plug", "%"), ("battery_when_done", "%"), ("kwh", " kWh")):
        print("charge,", k.replace("_", " ") + ":", w(s["charge"][k], u))
    for x in s["charge_by_car"]:
        print(f"  {x['car']} {x['battery_kwh']:g} kWh, {f"{x['peak_kw']:g} kW" if x['peak_kw'] else 'no peak power given'}, {x['cars_in_100']} in 100 cars: {x['minutes']} min from {x['from_pct']}% to {x['to_pct']}%, {x['kwh']} kWh ({x['charges']} charges)")
    for k, x in s["jobs"].items():
        print(f"{k}: {w(x, ' min')}, {x['a_car_a_day']} a car a day")
    for k, x in s["service_bay_jobs"].items():
        print(f"  service bay, {k}: {w(x, ' min')}")


if __name__ == "__main__":
    main()

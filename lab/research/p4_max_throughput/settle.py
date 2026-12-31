#!/usr/bin/env python3
"""Write the SQL that starts a lab day with a fleet that has already settled into its cycle.

A lab day begins with every car at 86 to 99% battery, so its first day is not a day a depot ever has, and the second still
carries the bunching of the first. fast_model.py plays five days of the same fleet and hands over each car as it stands at
6 PM: out (battery, hours out), driving home, on a post part way through its charge, or ready, how long since its last
wash, and how dirty its sensors are. The engine starts from there, runs twelve hours to settle into its own ways, and is measured over the next 24 (6 AM
to 6 AM Central).

  a car on a post begins at the gate with the battery it had reached, so the posts are taken at once and open at spread times
  a car that is out has used the energy its battery says since it left full

Usage: python3 settle.py <fleet> <seed> [--set key=value ...] > start.sql     (fast_model.py's inputs, e.g. target=90)
Then:  capacity_day.py --sim-start '2026-09-01 23:00:00+00' --run-hours 36 --ticks 432 ... --lab-sql start.sql (last)
"""
import sys
from dataclasses import fields, replace

import fast_model as f

HEAD = """-- Settled start: {n} cars at 6 PM, {what}. Written by settle.py {argv}. LAB ONLY.
CREATE TEMP TABLE lab_settled (m text, k int, place text, soc numeric, out_min numeric, wash_due numeric, home_in numeric, soil numeric) ON COMMIT DROP;
INSERT INTO lab_settled VALUES
{rows};
CREATE TEMP TABLE lab_seat ON COMMIT DROP AS
WITH r AS (SELECT sim_run_id, random_seed FROM public.ottoq_sim_runs WHERE run_by = 'ab_harness' AND status = 'running'),
-- the two fleets are matched model by model and, within a model, in the order in which their cars gather dirt (the twin draws that rate at random, like all else about a car)
e AS (SELECT q.*, row_number() OVER (PARTITION BY q.m ORDER BY q.dirt_rate, md5(q.id::text || r.random_seed::text)) AS k
        FROM (SELECT v.id, v.fleet_operator_id, v.battery_capacity_kwh AS kwh, v.target_soc, COALESCE(NULLIF(v.config->>'soil_rate', '')::numeric, 1) AS dirt_rate,
                     CASE WHEN v.make || ' ' || v.model = 'Jaguar I-PACE AV' THEN 'Waymo I-Pace' WHEN v.make = 'Zoox' THEN 'Zoox Robotaxi'
                          WHEN v.make || ' ' || v.model = 'Tesla Cybercab' THEN 'Tesla Cybercab 48'
                          WHEN v.make = 'Tesla' AND v.battery_capacity_kwh <> 75 THEN 'Model Y, other battery' ELSE v.make || ' ' || v.model END AS m      -- fast_model.py's MODELS
                FROM public.vehicles v WHERE v.home_depot_id = '11111111-1111-1111-1111-111111111111' AND v.category = 'autonomous') q, r),
j AS (SELECT e.id, e.fleet_operator_id, e.kwh, e.target_soc, s.place, s.soc, s.out_min, s.wash_due, s.home_in, s.soil,
             row_number() OVER (PARTITION BY (e.id IS NULL), (s.k IS NULL) ORDER BY e.id, s.m, s.k) AS q
        FROM e FULL JOIN lab_settled s ON s.m = e.m AND s.k = e.k)
SELECT id, fleet_operator_id, kwh, target_soc, place, soc, out_min, wash_due, home_in, soil FROM j WHERE id IS NOT NULL AND place IS NOT NULL
UNION ALL   -- a car or two more of one model than the fast model had: the nearest thing to hand
SELECT a.id, a.fleet_operator_id, a.kwh, a.target_soc, b.place, b.soc, b.out_min, b.wash_due, b.home_in, b.soil
  FROM j a JOIN j b ON b.q = a.q AND b.id IS NULL WHERE a.place IS NULL AND a.id IS NOT NULL;
DO $$ BEGIN
  IF (SELECT count(*) FROM lab_seat) <> (SELECT count(*) FROM public.vehicles WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous') THEN
    RAISE EXCEPTION 'settled start: % cars placed, fleet %', (SELECT count(*) FROM lab_seat), (SELECT count(*) FROM public.vehicles WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous');
  END IF;
END $$;
SELECT set_config('ottoq.skip_wash_bump', '1', true);
DELETE FROM public.ottoq_vehicle_dispatches d USING public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND d.sim_run_id = r.sim_run_id;
INSERT INTO public.ottoq_vehicle_dispatches (dispatch_id, vehicle_id, sim_run_id, fleet_operator_id, dispatched_at, scheduled_return_at,
       planned_duration_min, soc_at_dispatch_pct, energy_consumed_kwh, miles_driven, status, returning_started_at, return_eta_minutes,
       eta_refreshed_at, eta_source, return_trigger, return_evidence)
SELECT gen_random_uuid(), s.id, r.sim_run_id, s.fleet_operator_id, r.sim_clock_start - make_interval(mins => GREATEST(5, s.out_min)::int),
       r.sim_clock_start - make_interval(mins => GREATEST(5, s.out_min)::int) + interval '1 hour', 60, s.target_soc,
       GREATEST(0, s.target_soc - s.soc) / 100.0 * s.kwh, round((GREATEST(0, s.target_soc - s.soc) / 100.0 * s.kwh / 0.46)::numeric, 1),
       CASE s.place WHEN 'out' THEN 'active' ELSE 'returning' END,
       CASE s.place WHEN 'driving home' THEN r.sim_clock_start - make_interval(secs => (GREATEST(30, s.home_in) - s.home_in) * 60) END,
       CASE s.place WHEN 'driving home' THEN GREATEST(30, s.home_in) END, CASE s.place WHEN 'driving home' THEN r.sim_clock_start END,
       CASE s.place WHEN 'driving home' THEN 'fixture:settled_start' END, CASE s.place WHEN 'driving home' THEN 'prime_inbound' END,
       CASE s.place WHEN 'driving home' THEN jsonb_build_object('boot_prime', true, 'arrives_in_min', s.home_in) END
  FROM lab_seat s, public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND s.place IN ('out', 'driving home');
UPDATE public.vehicles v
   SET current_state = (CASE WHEN s.place = 'out' THEN 'deployed' WHEN s.place = 'driving home' THEN 'en_route_to_depot'
                             WHEN s.place = 'ready' THEN 'charge_complete_holding' ELSE 'arrived_at_gate' END)::public.vehicle_state,
       current_soc = round(LEAST(s.soc, s.target_soc))::int, current_stall_id = NULL, last_state_change = r.sim_clock_start - interval '1 minute' * (s.k % 60),
       current_soc_updated_at = r.sim_clock_start,
       config = COALESCE(v.config, '{{}}'::jsonb) - 'svc_step' - 'service_manifest' - 'service_manifest_meta'
  FROM (SELECT *, row_number() OVER (ORDER BY md5(id::text)) AS k FROM lab_seat) s, public.ottoq_sim_runs r
 WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.id = s.id;
UPDATE public.vehicle_need_profile p SET last_wash_at = r.sim_clock_start - make_interval(secs => (s.wash_due * p.wash_interval_h * 3600)::int)
  FROM lab_seat s, public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND p.vehicle_id = s.id;
-- sensors as dirty as the settled car's are. With every car clean at 6 PM their trips home for it came in one wave, on the measured morning. (Until rules 9 it
-- was 0.011 for each hour out, 0.34 at most: many cars stood just under the limit at 6 PM, and those that were sent home soon after came in a wave too.)
UPDATE public.ottoq_vehicle_wear w SET soil_index = s.soil
  FROM lab_seat s, public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND w.sim_run_id = r.sim_run_id AND w.vehicle_id = s.id;
"""


def main() -> None:
    n, seed, kw = int(sys.argv[1]), int(sys.argv[2]), {}
    kind = {x.name: x.type for x in fields(f.Rules)}
    for a in sys.argv[3:]:
        if a != "--set":
            k, v = a.split("=", 1)
            kw[k] = v if kind[k] == "str" else v.lower() in ("1", "true") if kind[k] == "bool" else int(v) if kind[k] == "int" else float(v)
    cars = f.run(replace(f.Rules(fleet=n, seed=seed, days=6, stop_min=720), **kw), end=True)
    seen: dict = {}
    rows, places = [], {}
    for c in sorted(cars, key=lambda c: c["soil_rate"]):
        m = "Waymo I-Pace" if c["model"].startswith("I-Pace,") else "Zoox Robotaxi" if c["model"].startswith("Zoox,") else c["model"]      # the what-if curves
        seen[m] = seen.get(m, 0) + 1
        places.setdefault(c["place"], []).append(c["soc"])
        rows.append(f"  ('{m}', {seen[m]}, '{c['place']}', {c['soc']}, {c['out_min']}, {c['wash_due']}, {c['home_in']}, {c['soil']})")
    what = ", ".join(f"{len(v)} {k} at {sum(v) / len(v):.0f}%" for k, v in sorted(places.items(), key=lambda q: -len(q[1])))
    print(HEAD.format(n=n, what=what, argv=" ".join(sys.argv[1:]), rows=",\n".join(rows)))


if __name__ == "__main__":
    main()

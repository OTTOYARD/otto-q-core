-- P4, riders' reports, and messes a camera sees, spread over the whole run. LAB ONLY; run last. Never applied to production.
--
-- What was missing: the twin draws each run's riders' reports of a dirty car (3% of the fleet a day, 7 in 10 of them the
-- cabin) inside the first 14 hours, so the measured day of a two-day run had none. The reports now come at even gaps
-- through the run, in a drawn order. The rate stays an assumption: operators publish their cleaning fees, not how often
-- they charge them.
--
-- Rules 11: and what the cabin camera sees. Chase, 2026-12-30: a cleaning that "a rider or camera confirmation" flags
-- brings the car home, a scheduled wash waits for the next visit. The twin counts litter in the cabin, and nobody who
-- decides reads it. So as many cars again, 3% a day, get such a flag from the camera, all of them for the cabin. AN
-- ASSUMPTION like the first. It goes the way of a rider's report from there on.
--
-- And how many. The twin draws the reports before the harness says how long the run is, so it drew every run's for 24
-- hours: the 36-hour days of rules 10 had 0.5 to 3.9% a day and the 84-hour weekends 1.1 and 1.7%. Drawn again here for
-- the run as it is, an even number of cars: 3% of the fleet a day by riders and 3% by the camera, no car twice.
--
-- And a report that comes while the car is parked asks for work of its own. The engine took a wash or a clean already done on
-- the same stay for the answer to it, so 5 of 20 such reports on one day (run 733cce1e) were ticked off by work done before them.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
WITH gone AS (DELETE FROM public.ottoq_rider_cleaning_flags q USING public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND q.sim_run_id = r.sim_run_id RETURNING q.vehicle_id)
UPDATE public.vehicle_need_profile n SET rider_flag_pending = false, rider_flag_kind = NULL, rider_flag_due_at = NULL FROM gone WHERE n.vehicle_id = gone.vehicle_id;
WITH c AS (SELECT r.sim_run_id, r.depot_id, r.random_seed AS seed, r.sim_clock_start AS at, v.id, row_number() OVER (ORDER BY twin.ottoq_sim_seeded_random(r.random_seed, 'dirty:' || v.id::text), v.id) AS k,
                  round(count(*) OVER () * 0.03 * EXTRACT(epoch FROM r.sim_clock_end - r.sim_clock_start) / 86400) AS n
             FROM public.ottoq_sim_runs r JOIN public.vehicles v ON v.home_depot_id = r.depot_id AND v.category = 'autonomous' AND v.is_active WHERE r.run_by = 'ab_harness' AND r.status = 'running'),
d AS (SELECT c.*, CASE WHEN k <= n AND twin.ottoq_sim_seeded_random(seed, 'rflagkind:' || id::text) >= 0.70 THEN 'exterior' ELSE 'interior' END AS kind FROM c WHERE k <= 2 * n),
made AS (INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, stall_type_required, raised_at_sim_clock, drawn_seed)
  SELECT d.sim_run_id, d.id, d.depot_id, d.kind, 'pending', CASE WHEN k <= n THEN 'LAB: a rider reported a dirty ' || CASE d.kind WHEN 'interior' THEN 'cabin.' ELSE 'car.' END ELSE 'LAB: the cabin camera shows a mess that the next rider must not find.' END,
         s.svc, ottoq.ottoq_svc_to_stall_type(s.svc, d.depot_id), d.at, d.seed FROM d CROSS JOIN LATERAL (SELECT CASE d.kind WHEN 'interior' THEN 'interior_deep_clean' ELSE 'exterior_wash' END AS svc) s
  RETURNING vehicle_id, flag_kind)
UPDATE public.vehicle_need_profile n SET rider_flag_pending = true, rider_flag_kind = made.flag_kind FROM made WHERE n.vehicle_id = made.vehicle_id;
WITH f AS (SELECT q.flag_id, q.vehicle_id, r.sim_clock_start + (r.sim_clock_end - r.sim_clock_start) * ((row_number() OVER (ORDER BY md5(q.vehicle_id::text || r.random_seed::text)) - 0.5) / count(*) OVER ()) AS at
             FROM public.ottoq_rider_cleaning_flags q JOIN public.ottoq_sim_runs r ON r.sim_run_id = q.sim_run_id AND r.status = 'running'),
p AS (UPDATE public.vehicle_need_profile n SET rider_flag_due_at = date_trunc('minute', f.at) FROM f WHERE n.vehicle_id = f.vehicle_id RETURNING 1)
UPDATE public.ottoq_rider_cleaning_flags q SET raised_at_sim_clock = date_trunc('minute', f.at) FROM f WHERE q.flag_id = f.flag_id;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_rider_flag_indepot_sweep'),
  'WHERE e->>''svc'' = v_svc) INTO v_has;',
  'WHERE e->>''svc'' = v_svc AND COALESCE(e->>''status'', ''pending'') NOT IN (''done'', ''cancelled'', ''skipped'')) INTO v_has;');

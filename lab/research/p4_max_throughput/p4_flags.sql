-- P4, riders' reports spread over the whole run. LAB ONLY; run last. Never applied to production.
--
-- What was missing: the twin draws each run's riders' reports of a dirty car (3% of the fleet a day, 7 in 10 of them the
-- cabin) inside the first 14 hours, so the measured day of a two-day run had none. The same reports, the same number of
-- cars, now come at even gaps through the run, in a drawn order. The rate stays an assumption: operators publish their
-- cleaning fees, not how often they charge them.
--
-- And a report that comes while the car is parked asks for work of its own. The engine took a wash or a clean already done on
-- the same stay for the answer to it, so 5 of 20 such reports on one day (run 733cce1e) were ticked off by work done before them.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
WITH f AS (SELECT q.flag_id, q.vehicle_id, r.sim_clock_start + (r.sim_clock_end - r.sim_clock_start) * ((row_number() OVER (ORDER BY md5(q.vehicle_id::text || r.random_seed::text)) - 0.5) / count(*) OVER ()) AS at
             FROM public.ottoq_rider_cleaning_flags q JOIN public.ottoq_sim_runs r ON r.sim_run_id = q.sim_run_id AND r.status = 'running'),
p AS (UPDATE public.vehicle_need_profile n SET rider_flag_due_at = date_trunc('minute', f.at) FROM f WHERE n.vehicle_id = f.vehicle_id RETURNING 1)
UPDATE public.ottoq_rider_cleaning_flags q SET raised_at_sim_clock = date_trunc('minute', f.at) FROM f WHERE q.flag_id = f.flag_id;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_rider_flag_indepot_sweep'),
  'WHERE e->>''svc'' = v_svc) INTO v_has;',
  'WHERE e->>''svc'' = v_svc AND COALESCE(e->>''status'', ''pending'') NOT IN (''done'', ''cancelled'', ''skipped'')) INTO v_has;');

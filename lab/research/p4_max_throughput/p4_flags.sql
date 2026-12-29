-- P4, riders' reports spread over the whole run. LAB ONLY; run last. Never applied to production.
--
-- What was missing: the twin draws each run's riders' reports of a dirty car (3% of the fleet a day, 7 in 10 of them the
-- cabin) inside the first 14 hours, so the measured day of a two-day run had none. The same reports, the same number of
-- cars, now come at even gaps through the run, in a drawn order. The rate stays an assumption: operators publish their
-- cleaning fees, not how often they charge them.
WITH f AS (SELECT q.flag_id, q.vehicle_id, r.sim_clock_start + (r.sim_clock_end - r.sim_clock_start) * ((row_number() OVER (ORDER BY md5(q.vehicle_id::text || r.random_seed::text)) - 0.5) / count(*) OVER ()) AS at
             FROM public.ottoq_rider_cleaning_flags q JOIN public.ottoq_sim_runs r ON r.sim_run_id = q.sim_run_id AND r.status = 'running'),
p AS (UPDATE public.vehicle_need_profile n SET rider_flag_due_at = date_trunc('minute', f.at) FROM f WHERE n.vehicle_id = f.vehicle_id RETURNING 1)
UPDATE public.ottoq_rider_cleaning_flags q SET raised_at_sim_clock = date_trunc('minute', f.at) FROM f WHERE q.flag_id = f.flag_id;

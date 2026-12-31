-- P4, the day's air. LAB ONLY; run after p4_road.sql and after the dial lab_air_mean_c is set (run_p4.sh does both). Holds the average of every day of the run at the dial lab_air_mean_c, in
-- place of the day the seed deals, so that a "January day" is January's average day and not the one the seed happened to draw.
-- The engine still adds the month's usual swing by hour. Nashville, NOAA normals 1991-2020: January 4.2, April 16.0,
-- July 27.1, September 22.8, year 17.7. Without the dial the file changes nothing.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_variability_cards (sim_run_id, var_key, scope_instance, lifespan, bucket_key, value, meta, active, drawn_at_clock, drawn_at_tick)
SELECT r.sim_run_id, 'ambient_temp_c', 'global', 'day', 'day:' || (d::date - DATE '2020-01-01'), p.param_value, '{"ar1": true, "lab": "p4_air.sql"}', d::date = (r.sim_clock_start AT TIME ZONE 'UTC')::date, r.sim_clock_start, 0
  FROM public.ottoq_sim_runs r JOIN public.ottoq_policy_params p ON p.scope_type = 'run' AND p.scope_id = r.sim_run_id AND p.param_key = 'lab_air_mean_c',
       generate_series((r.sim_clock_start AT TIME ZONE 'UTC')::date - 1, (r.sim_clock_start AT TIME ZONE 'UTC')::date + 5, interval '1 day') d
 WHERE r.run_by = 'ab_harness' AND r.status = 'running'
ON CONFLICT (sim_run_id, var_key, scope_instance, bucket_key) DO UPDATE SET value = EXCLUDED.value, meta = EXCLUDED.meta;

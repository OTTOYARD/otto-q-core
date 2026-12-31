-- P4, a bad evening: at this minute one transformer trips, and the five posts under it are out for four hours. LAB ONLY: for continue_day.py --sql, on a
-- copy of a day stopped at 4:59 PM. The twin's own door ends the charges on them and sends the cars back to the line. Never applied to production.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
SELECT public.ottoq_twin_trip_power_node(r.sim_run_id, (SELECT min(n.node_code) FROM public.ottoq_power_nodes n WHERE n.depot_id = r.depot_id AND n.kind = 'transformer'), 240, 'lab')
  FROM public.ottoq_sim_runs r WHERE r.run_by = 'ab_harness' AND r.status = 'running';

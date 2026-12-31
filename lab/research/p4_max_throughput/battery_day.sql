-- battery_day.sql: a test day with many battery faults, and with the I-PACEs held to 90% charge. LAB ONLY, on a copy of a start (continue_day.py --sql, or by hand).
--
-- It is no day to read a size from: codes come 20 times as often as the twin has them. It is there to see that the rule of p4_battery.sql (0895 in the live engine) acts.
--
--   1. The codes. The twin draws a code from six groups and never from the two that hold the battery, the inverter and low tires. Here these two take the place of
--      "perception" and "planning": of 100 codes about 28 are the coolant or the inverter, 5 the battery sensor and 20 a low tire.
--   2. The limit, a what-if. Jaguar's recall of 2026 (NHTSA 26V-067, for the 2020 and 2021 I-PACE, Waymo's among them) asks owners to charge the car to 90% at most until it
--      has its software update or its repair. The twin's I-PACEs carry the model years 2023 to 2026, so none of them falls under it: a partner's real cars are checked by their
--      vehicle identification number. In the engine such a limit is the owner's own (0539, 0605), set here for every I-PACE as an owner's command would set it.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;

SELECT lab.swap(lab.fn('twin', 'ottoq_sim_maybe_spawn_dtc'), $o$WHEN v_pick < 0.28 THEN 'perception'$o$, $n$WHEN v_pick < 0.28 THEN 'powertrain'$n$);
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_maybe_spawn_dtc'), $o$WHEN v_pick < 0.53 THEN 'planning'$o$, $n$WHEN v_pick < 0.53 THEN 'sensor'$n$);

DO $day$
DECLARE v_run uuid; v_depot uuid; v_clock timestamptz; v_owner uuid; v_who uuid; v_command uuid; v_cars jsonb; n int;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO STRICT v_run, v_depot, v_clock FROM public.ottoq_sim_runs r WHERE r.status = 'running' AND r.run_by = 'ab_harness';
  UPDATE public.ottoq_variability_profiles p SET knobs = COALESCE(p.knobs, '{}'::jsonb) || '{"_rates": {"dtc": 20}}'::jsonb WHERE p.sim_run_id = v_run;     -- the twin's own knob
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'battery day: % rows of knobs, not 1', n; END IF;

  FOR v_owner, v_cars IN
    SELECT v.fleet_operator_id, jsonb_agg(v.id ORDER BY v.id) FROM public.vehicles v
     WHERE v.home_depot_id = v_depot AND v.category = 'autonomous' AND v.is_active AND v.model ILIKE '%i-pace%' GROUP BY v.fleet_operator_id ORDER BY 1
  LOOP
    INSERT INTO public.ottoq_agent_principals (name, kind, depot_id, fleet_operator_id, capabilities, token_hash, token_prefix, note, created_by)
    VALUES ('lab-recall-limit-' || left(v_owner::text, 8), 'fleet_operator', v_depot, v_owner, ARRAY['read', 'owner_settings'], repeat('0', 64), 'oqa_00000000', 'battery_day.sql: an owner that sets a limit. Nobody holds a key for it', 'lab')
    RETURNING principal_id INTO v_who;
    INSERT INTO public.ottoq_owner_commands (principal_id, principal_name, fleet_operator_id, depot_id, sim_run_id, sim_clock, tool, mode, outcome, args, vehicles, summary)
    VALUES (v_who, 'lab-recall-limit-' || left(v_owner::text, 8), v_owner, v_depot, v_run, v_clock, 'set_charge_limit', 'apply', 'applied', '{"limit_pct": 90}', v_cars, 'The I-PACEs charge to 90% at most until the recall repair (NHTSA 26V-067)')
    RETURNING command_id INTO v_command;
    INSERT INTO public.ottoq_owner_settings (sim_run_id, depot_id, fleet_operator_id, vehicle_id, kind, charge_limit_pct, command_id, set_at_sim)
    SELECT v_run, v_depot, v_owner, c.id::uuid, 'charge_limit', 90, v_command, v_clock FROM jsonb_array_elements_text(v_cars) c(id);
  END LOOP;
  SELECT count(*) INTO n FROM public.ottoq_owner_settings o WHERE o.sim_run_id = v_run AND o.kind = 'charge_limit' AND o.status = 'active';
  IF n < 1 OR EXISTS (SELECT 1 FROM public.ottoq_owner_settings o WHERE o.sim_run_id = v_run AND public.ottoq_effective_target_soc_at(o.vehicle_id, v_clock) <> 90) THEN
    RAISE EXCEPTION 'battery day: the limit of 90%% does not hold for the I-PACEs (% set)', n;
  END IF;
  RAISE NOTICE 'battery day: codes 20 times as often, a third of them battery or power; % I-PACEs charge to 90%% at most', n;
END $day$;

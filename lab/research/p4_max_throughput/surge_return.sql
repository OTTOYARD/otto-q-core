-- Surge return. LAB ONLY (p2_capacity/capacity_day.py --lab-sql). The question it answers: the lab's days arrive
-- staggered, because batteries drain at different rates; what does the wait look like if a large share of the fleet
-- has to come home in the SAME five minutes (a storm, an event ending, a network outage)?
--
-- One rung in the recall rule. In the single tick that starts surge_hour_of_run hours after the run's start, the
-- emptiest working cars are called home together: as many as surge_pct percent of the whole fleet. They are the cars
-- that would have come home next anyway, so they arrive low and need a real charge. Evidence carries surge=true so the
-- cohort can be read apart from the day's other trips. With surge_pct absent or 0 the rule is unchanged.
--
-- This file registers both dials and sets 10 percent at hour 35 (5 PM Central on day two of a 6 AM start);
-- surge_pct_20.sql / surge_pct_30.sql / surge_pct_40.sql raise the share.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
DO $do$
DECLARE v_def text; v_new text;
  v_marker text := '  -- ===== 0018: RIDER-FLAGGED CLEANING RECALL =====';
  v_rung text := $r$
  -- LAB (surge_return.sql): the surge rung.
  IF ottoq_policy_get(p_sim_run_id,'surge_pct',0) > 0
     AND p_sim_clock_now >= (SELECT r.sim_clock_start FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id)
                            + make_interval(mins => (60 * ottoq_policy_get(p_sim_run_id,'surge_hour_of_run',35))::int)
     AND p_sim_clock_now <  (SELECT r.sim_clock_start FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id)
                            + make_interval(mins => (60 * ottoq_policy_get(p_sim_run_id,'surge_hour_of_run',35))::int + 5)
     AND (SELECT count(*) FROM ottoq_vehicle_dispatches d2 JOIN vehicles v2 ON v2.id = d2.vehicle_id
           WHERE d2.sim_run_id = p_sim_run_id AND d2.vehicle_id <> p_vehicle_id
             -- still out, or already called by this rung earlier in this same tick (the rule runs car by car)
             AND (d2.status = 'active' OR (d2.status = 'returning' AND d2.return_evidence->>'surge' = 'true'))
             AND (v2.current_soc < v_soc OR (v2.current_soc = v_soc AND v2.id < p_vehicle_id)))
         < ceil(ottoq_policy_get(p_sim_run_id,'surge_pct',0) / 100.0
                * (SELECT count(*) FROM vehicles f WHERE f.home_depot_id = v_depot AND f.category = 'autonomous')) THEN
    RETURN QUERY SELECT true,'low_soc_reserve','urgent',3::smallint,false,1::smallint,v_eta_min,
                        v_ev || jsonb_build_object('surge', true, 'why',
                          'Lab surge test: the emptiest working cars are all called home in the same five minutes.'); RETURN;
  END IF;

$r$;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'ottoq_recall_naive_threshold_v1';
  IF v_def IS NULL OR position(v_marker IN v_def) = 0 THEN
    RAISE EXCEPTION 'surge_return: the recall rule or its marker was not found';
  END IF;
  v_new := replace(v_def, v_marker, v_rung || v_marker);
  EXECUTE v_new;
END
$do$;

INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('surge_pct', 'LAB: share of the whole fleet called home in one tick by the surge rung. 0 is off.', 0, 0, 100, 'public.ottoq_recall_naive_threshold_v1 (lab patch)'),
       ('surge_hour_of_run', 'LAB: hours after the run start at which the surge rung fires, for one tick.', 35, 0, 1000, 'public.ottoq_recall_naive_threshold_v1 (lab patch)')
ON CONFLICT (param_key) DO NOTHING;
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'surge_pct', 10, 'lab_capacity'),
       ('depot', '11111111-1111-1111-1111-111111111111', 'surge_hour_of_run', 35, 'lab_capacity')
ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;

-- Pull recall. LAB ONLY (p2_capacity/capacity_day.py --lab-sql). The line is the depot-scoped dial opportunity_charge_soc,
-- which this file registers on the replica and sets to 50 (the dial catalog refuses a key it does not hold, so --dial
-- cannot carry it).
--
-- The kernel's recall rule pushes: a car comes home when its own battery crosses a line, whatever the posts are doing.
-- Cars that left together cross the line together, so they arrive as a wave and wait. This adds one rung that pulls:
-- when a post stands free and nobody is on the way to it, the emptiest working cars are called home, one per free post,
-- provided their battery is at or below opportunity_charge_soc. The posts are then fed all day instead of in waves, and a
-- car is charged before it has to be. The floor rung above it (reserve plus margin) is unchanged, so no car runs lower
-- than it does today. With the dial absent or 0 the rule is byte-for-byte the engine's.
--
-- 2026-12-29, second version: the rung also stands down while any car already home is still waiting for a post. The
-- first version looked only at free posts and cars on the road, so when faults took posts out and a line formed it kept
-- calling cars home into the line (300 cars, run tag rhp2: 53 cars at the gate in one hour with 9 posts in repair).
--
-- Written as a patch of the engine's own text, so it follows whatever version the template holds; it fails loudly if the
-- marker it inserts before is gone.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
DO $do$
DECLARE v_def text; v_new text;
  v_marker text := '  -- ===== 0018: RIDER-FLAGGED CLEANING RECALL =====';
  v_rung text := $r$
  -- LAB (ridehail_pull_recall.sql): the pull rung.
  IF ottoq_policy_get(p_sim_run_id,'opportunity_charge_soc',0) > 0
     AND v_soc <= ottoq_policy_get(p_sim_run_id,'opportunity_charge_soc',0)
     AND v_free_chargers - v_inbound >= 1
     AND (SELECT count(*) FROM ottoq_vehicle_dispatches d2 JOIN vehicles v2 ON v2.id = d2.vehicle_id
           WHERE d2.sim_run_id = p_sim_run_id AND d2.status = 'active' AND d2.vehicle_id <> p_vehicle_id
             AND (v2.current_soc < v_soc OR (v2.current_soc = v_soc AND v2.id < p_vehicle_id)))
         < v_free_chargers - v_inbound
     -- nobody already home is still waiting for a post (a staged car whose newest visit has a charge not yet done)
     AND NOT EXISTS (SELECT 1 FROM vehicles w WHERE w.home_depot_id = v_depot AND w.current_state = 'staged_awaiting_service'
           AND EXISTS (SELECT 1 FROM ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                        WHERE vn.sim_run_id = p_sim_run_id AND vn.vehicle_id = w.id
                          AND vn.arrived_at = (SELECT max(x.arrived_at) FROM ottoq_visit_needs x WHERE x.sim_run_id = p_sim_run_id AND x.vehicle_id = w.id)
                          AND a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled'))) THEN
    RETURN QUERY SELECT true,'low_soc_reserve','urgent',3::smallint,false,1::smallint,v_eta_min,
                        v_ev || jsonb_build_object('pull', true, 'why',
                          'A post is free and nobody is on the way to it; this is one of the emptiest cars working.'); RETURN;
  END IF;

$r$;
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'ottoq_recall_naive_threshold_v1';
  IF v_def IS NULL OR position(v_marker IN v_def) = 0 THEN
    RAISE EXCEPTION 'ridehail_pull_recall: the recall rule or its marker was not found';
  END IF;
  v_new := replace(v_def, v_marker, v_rung || v_marker);
  EXECUTE v_new;
END
$do$;

INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('opportunity_charge_soc', 'LAB: the pull rung of the recall rule calls the emptiest working cars home when a post is free, at or below this SoC. 0 is off.',
        0, 0, 100, 'public.ottoq_recall_naive_threshold_v1 (lab patch)')
ON CONFLICT (param_key) DO NOTHING;
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'opportunity_charge_soc', 50, 'lab_capacity')
ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;

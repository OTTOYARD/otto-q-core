-- migration-version: 20270102055521
-- migration-name:    0896_the_rule_that_no_car_goes_out_with_an_open_fault_stands_in_the_register
--
-- 0896  **Chase's rule that no car works with an open fault gets its line in the register of rules that the shield asks
--       before a car is sent out. As a draft, which nobody asks yet.**
--
-- WHY. Chase, 2026-12-30: "a vehicle with an [error code] should never stay out on the road and due to regulation and
--   safety concerns would need to be recalled and addressed immediately at the depot", and "these need to definitely be
--   addressed in the overall otto-Q rule base" (CLAUDE.md rule 9). 0872 builds it: such a car is called home at once, and
--   the door (public.ottoq_departure_clear) keeps it in until the fault is repaired, or checked and cleared. But the
--   engine's own register of rules (public.ottoq_rules, 30 active) does not know the rule. Six of its rules are asked
--   before a car is sent out. Four of them can refuse it, and none of the four is about a fault: enough battery, the
--   visit's services done, no open exception on a task, a battery reading that is not old. Whoever reads the register, or
--   the record of what was asked of it, does not find Chase's rule.
--
-- §1 WHAT THIS DOES. One line in the register, HW.008.no_open_fault_on_the_road, and the function that answers it. Asked
--   before a car is sent out (the context 'redeployment', which public.ottoq_decide_tick announces for every car it would
--   send), it says no for a car that broke down and is not repaired, and for a car with an open fault as
--   public.ottoq_open_faults (0872) lists them: a code from the road, a fault from before the run, one that its maker
--   reports. The reason names the codes.
--
-- CHASE DECIDED that a car with an error code does not go out. THE BUILD TRACK PROPOSES, and he has not confirmed, that a
--   plain message (an update waits, it rains) is not an error code in that sense, and which of the twin's 22 codes are
--   messages (5 of them, 0872). A message does not hold the car here. Its work is on the visit, and SLA.004 asks for
--   that. The line says which part is whose.
--
-- It is safety critical, it blocks, and nobody may override it. It is written as a DRAFT: the shield asks only active and
--   shadow rules, so nothing changes. Who sets the switch no_car_works_with_an_open_fault (0872) sets this line to active
--   with it.
--
-- RULE 9: nothing is put off and nothing is waived. The door says no first, for the same car and the same reason. The
--   register is the second lock, and it leaves a row in public.ottoq_rule_evaluations each time it is asked, which the
--   door does not. On the test day of 0895 it was asked 79 times and said yes each time: the door had kept every car with
--   a fault in.
--
-- §2 WHAT IT DOES NOT DO. It calls no car home: no function announces a call home to the register, so a rule for it would
--   never be asked. The call is the ladder's (0872). For the same reason the wash rule of the same evening has no line
--   here: that a scheduled wash calls no car home is a branch of the ladder (0874).
--
-- §3 OFF. The switch is read as the live run at the car's depot reads it, and without a live run from the depot's own
--   row, then the global one. While it is 0 the function says yes to every car that has not broken down, also when
--   somebody sets the line to active: before 0872 the engine counts plain messages as trouble codes, and a line that read
--   that count would keep cars in for a message.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 0872 is there and the function and the
--   line are not. P2 once. V3 on a finished run, rolled back: as a draft the line is not asked; active, with the switch
--   at 1, it says no for a car with a small fault open, for one with the mark of 0895 (and names its code, not a
--   breakdown), and for one that broke down, and yes for a car with a plain message, for one whose fault is closed, and
--   for a car without a code; with the switch at 0 it says yes for the car with the fault; and with no run live, the
--   switch on the depot's own row and the fault in the car's record, it says no.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: no function changes, and the shield does not ask
--   a draft. Who sets the line to active certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   DELETE FROM public.ottoq_rules WHERE rule_code = 'HW.008.no_open_fault_on_the_road' (set it to archived instead when
--   it has been asked, its evaluations name it); DROP FUNCTION
--   public.ottoq_eval_hw_008_no_open_fault_on_the_road(text,uuid,jsonb,jsonb); DELETE FROM public.ottoq_cert_lineage
--   WHERE name LIKE '0896_%'.
--
-- APPLIED 2027-01-02 at 05:55:21 UTC (11:55 PM CT on 2027-01-01), ledger 20270102055521, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 2ecb125b2c6f34557c5bab62cc476e42121e67895e5253eb77808ee9c183eec0,
--   16187 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0896 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0896 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_open_faults(uuid,uuid)') IS NULL THEN RAISE EXCEPTION '0896 P1: public.ottoq_open_faults(uuid,uuid) does not exist: apply 0872 first'; END IF;
  IF to_regprocedure('public.ottoq_eval_hw_008_no_open_fault_on_the_road(text,uuid,jsonb,jsonb)') IS NOT NULL THEN
    RAISE EXCEPTION '0896 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0896_%') THEN
    RAISE EXCEPTION '0896 P2: already applied';
  END IF;
END $pre$;

CREATE FUNCTION public.ottoq_eval_hw_008_no_open_fault_on_the_road(p_entity_type text, p_entity_id uuid, p_context jsonb, p_parameters jsonb) RETURNS public.ottoq_rule_result
LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE v_car uuid; v_config jsonb; v_depot uuid; v_run uuid; v_on boolean; f record;
BEGIN
  v_car := COALESCE(NULLIF(p_context->>'vehicle_id', '')::uuid, CASE WHEN p_entity_type = 'vehicle' THEN p_entity_id END);
  SELECT v.config, v.home_depot_id INTO v_config, v_depot FROM public.vehicles v WHERE v.id = v_car;
  IF jsonb_typeof(v_config->'exception') = 'object' THEN
    RETURN ROW(false, 'the car broke down and is not repaired yet', 'safety_critical',
               jsonb_strip_nulls(jsonb_build_object('vehicle_id', v_car, 'broke_down', v_config#>'{exception,fault_class}')), 'repair_it_first')::public.ottoq_rule_result;
  END IF;
  -- the run that the codes are kept for: the one that is live at the car's depot (none at a real depot: then only what the car's own record holds counts)
  SELECT r.sim_run_id INTO v_run FROM public.ottoq_sim_runs r WHERE r.status = 'running' AND r.depot_id = v_depot ORDER BY r.started_at DESC LIMIT 1;
  -- the switch as that run reads it. ottoq_policy_get finds a depot only through a run: without a live one the depot's own row is read here, and then the global one
  v_on := COALESCE(CASE WHEN v_run IS NOT NULL THEN public.ottoq_policy_get(v_run, 'no_car_works_with_an_open_fault', 0)
                        ELSE (SELECT p.param_value FROM public.ottoq_policy_params p WHERE p.param_key = 'no_car_works_with_an_open_fault'
                                 AND ((p.scope_type = 'depot' AND p.scope_id = v_depot) OR (p.scope_type = 'global' AND p.scope_id = '00000000-0000-0000-0000-000000000000'::uuid))
                               ORDER BY (p.scope_type = 'depot') DESC LIMIT 1) END, 0) >= 1;
  IF NOT v_on THEN
    RETURN ROW(true, 'faults are not kept by name: no_car_works_with_an_open_fault is 0', NULL, '{}'::jsonb, NULL)::public.ottoq_rule_result;
  END IF;
  SELECT o.faults, o.codes INTO f FROM public.ottoq_open_faults(v_run, v_car) o;
  IF COALESCE(f.faults, 0) > 0 THEN
    RETURN ROW(false, format('%s open fault(s): repaired, or checked and cleared, before the next ride', f.faults), 'safety_critical',
               jsonb_build_object('vehicle_id', v_car, 'codes', f.codes), 'repair_or_clear_it_first')::public.ottoq_rule_result;
  END IF;
  RETURN ROW(true, 'no open fault', NULL, '{}'::jsonb, NULL)::public.ottoq_rule_result;
END $fn$;
COMMENT ON FUNCTION public.ottoq_eval_hw_008_no_open_fault_on_the_road(text, uuid, jsonb, jsonb) IS
  '0896: the evaluator of HW.008.no_open_fault_on_the_road. False for a car that broke down and is not repaired, and, while no_car_works_with_an_open_fault is 1, for a car with an open fault (public.ottoq_open_faults). A message that is not a fault passes.';
REVOKE ALL ON FUNCTION public.ottoq_eval_hw_008_no_open_fault_on_the_road(text, uuid, jsonb, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_eval_hw_008_no_open_fault_on_the_road(text, uuid, jsonb, jsonb) TO service_role;
INSERT INTO public.ottoq_rules (rule_code, version, category, title, description, rationale, severity, enforcement, scope, evaluator_function, default_parameters, applies_to_actions, applies_to_entities,
                                introduced_in, external_references, override_allowed, status) VALUES
  ('HW.008.no_open_fault_on_the_road', 1, 'hardware_safety', 'No car goes out with an open fault',
   'A car with an open fault, however small, is not sent out again before the fault is repaired, or checked and cleared, with a record of it (0872). Proposed, not confirmed: a message that is not a fault does not hold the car here, its work is on the visit; and which codes are messages (ottoq_dtc_response).',
   'Chase, 2026-12-30: "a vehicle with an [error code] should never stay out on the road and due to regulation and safety concerns would need to be recalled and addressed immediately at the depot."',
   'safety_critical', 'block', 'system', 'ottoq_eval_hw_008_no_open_fault_on_the_road', '{}'::jsonb, ARRAY['redeployment'], ARRAY['vehicle'], '0896',
   '{"decided_by": "Chase, 2026-12-30: no car with an error code goes out", "proposed_by": "OTTOYARD build track, 2026-12-30: a message is not a fault, and which codes are messages", "confirmed_by": null, "rule_base": "CLAUDE.md rule 9", "read": ["docs/research/direct/2026-12-30-error-codes-and-dirty-cars.md"]}'::jsonb, false, 'draft');

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0896_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  c_rule constant text := 'HW.008.no_open_fault_on_the_road';
  v_run uuid; v_depot uuid; v_clock timestamptz; v_car uuid; v_case text; v_said text; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0896_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  -- a car that has nothing against it: no fault of its own, none counted, none from before the run
  SELECT y.id INTO v_car FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND NOT public.ottoq_vehicle_fault_open(y.config)
     AND (SELECT o.faults FROM public.ottoq_open_faults(v_run, y.id) o) = 0 AND EXISTS (SELECT 1 FROM public.vehicle_need_profile p WHERE p.vehicle_id = y.id) ORDER BY y.id LIMIT 1;
  IF v_car IS NULL THEN INSERT INTO _0896_selftest VALUES ('{"ran": false, "why": "every car of the newest finished run has a fault open"}'); RETURN; END IF;
  FOREACH v_case IN ARRAY ARRAY['as_a_draft', 'no_code', 'a_message', 'a_small_fault', 'the_fault_closed', 'a_marked_car', 'broke_down', 'the_switch_at_0', 'no_run_is_live'] LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE param_key = 'no_car_works_with_an_open_fault';
      IF v_case = 'no_run_is_live' THEN      -- the switch stands on the depot, and the fault in the car's own record
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('depot', v_depot, 'no_car_works_with_an_open_fault', 1, '0896 self-test');
        UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['AV-PT001'], worst_fault_severity = 1 WHERE vehicle_id = v_car;
      ELSE
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'no_car_works_with_an_open_fault', CASE v_case WHEN 'the_switch_at_0' THEN 0 ELSE 1 END, '0896 self-test');
        UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;
      END IF;
      IF v_case <> 'as_a_draft' THEN UPDATE public.ottoq_rules SET status = 'active' WHERE rule_code = c_rule; END IF;
      IF v_case = 'a_message' THEN
        INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank) VALUES (v_run, v_car, 'AV-W0001', v_clock, false, 5);
      ELSIF v_case IN ('as_a_draft', 'a_small_fault', 'the_fault_closed', 'the_switch_at_0') THEN
        INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service, closed_at, closed_by)
        VALUES (v_run, v_car, 'AV-P0001', v_clock - interval '30 minutes', true, 4, 'sensor_clean', CASE v_case WHEN 'the_fault_closed' THEN v_clock END, CASE v_case WHEN 'the_fault_closed' THEN 'sensor_clean' END);
      ELSIF v_case = 'a_marked_car' THEN     -- a battery fault with the mark of 0895 on the car: it did not break down
        INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES (v_run, v_car, 'AV-PT001', v_clock - interval '30 minutes', true, 1, 'fault_repair');
        UPDATE public.vehicles SET config = COALESCE(config, '{}'::jsonb) || '{"repair_before_charge": {"codes": ["AV-PT001"]}}' WHERE id = v_car;
      ELSIF v_case = 'broke_down' THEN
        UPDATE public.vehicles SET config = COALESCE(config, '{}'::jsonb) || '{"exception": {"fault_class": "steering"}}' WHERE id = v_car;
      END IF;
      SELECT CASE WHEN p.would_block THEN 'no: ' || split_part(p.reason, ':', 1) ELSE 'yes' END INTO v_said
        FROM public.ottoq_shield_probe('redeployment', 'vehicle', v_car, jsonb_build_object('vehicle_id', v_car, 'now_ts', v_clock, 'depot_id', v_depot), NULL, v_depot) p WHERE p.rule_code = c_rule;
      RAISE EXCEPTION USING ERRCODE = 'P0896', MESSAGE = COALESCE(v_said, 'not asked');
    EXCEPTION WHEN SQLSTATE 'P0896' THEN v_res := v_res || jsonb_build_object(v_case, SQLERRM); v_said := NULL;
    END;
  END LOOP;
  IF v_res IS DISTINCT FROM '{"as_a_draft": "not asked", "no_code": "yes", "a_message": "yes", "a_small_fault": "no: 1 open fault(s)", "the_fault_closed": "yes", "a_marked_car": "no: 1 open fault(s)",
                                  "broke_down": "no: the car broke down and is not repaired yet", "the_switch_at_0": "yes", "no_run_is_live": "no: 1 open fault(s)"}'::jsonb THEN
    RAISE EXCEPTION '0896 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0896 self-test') OR (SELECT status FROM public.ottoq_rules WHERE rule_code = c_rule) <> 'draft' THEN RAISE EXCEPTION '0896 V3: the self-test left something behind'; END IF;
  INSERT INTO _0896_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0896_the_rule_that_no_car_goes_out_with_an_open_fault_stands_in_the_register', false, false,
  '0896: the rule that no car goes out with an open fault (Chase, 2026-12-30) as the line HW.008.no_open_fault_on_the_road of the register, status draft, so nobody asks it and no certification is needed. Who sets no_car_works_with_an_open_fault (0872) sets it to active with it, and certifies then.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0896_selftest LIMIT 1), 'no result'), now());
COMMIT;

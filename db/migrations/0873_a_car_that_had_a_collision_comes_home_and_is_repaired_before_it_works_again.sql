-- migration-version: 20270102053631
-- migration-name:    0873_a_car_that_had_a_collision_comes_home_and_is_repaired_before_it_works_again
--
-- 0873  **A car that had a collision and can still drive comes home at once, and is looked over and repaired in a service
--       bay before it works again. Until now it was written down and the car drove on. Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rule 9, "EVERY SIMILAR NEED, READ AGAINST THE SAME TWO RULES", the row "It had a collision"). Chase,
--   2026-12-30, on error codes and dirty cars: "anything similar needs to be re-analyzed and confirmed as well. This goes
--   for simulation and actual otto-twin testing." A collision is similar. **The row itself is proposed and not yet
--   confirmed by him:** the car stops, and it is looked over and repaired before it works again.
--
-- What the engine does today, read in the code and on a lab copy (2026-12-31): twin.ottoq_sim_advance_deployed_telemetry
--   is the one place that writes public.ottoq_vehicle_incidents. For a collision that needs no tow it writes the row and
--   an event, and that is all. Nothing reads the row: the car is not called home, no visit gets a repair for it, and the
--   check at the door asks for none. The car goes on with riders.
--
-- §1 WHAT THIS DOES, with the switch collision_gets_its_repair at 1, and no_car_works_with_an_open_fault (0872) at 1 too.
--   (a) A new trigger on public.ottoq_vehicle_incidents writes the incident into the car's list of open codes
--       (public.ottoq_open_codes, 0872) as a fault for the service bay, under the incident's own name (collision_minor
--       and so on). From there on 0872 does the rest: the car is called home in the same tick (the telemetry step asks
--       the call rule for this car a few lines after it has written the incident), the visit carries the repair, the
--       check at the door holds the car until it is done, and the finished repair closes it.
--   (b) It does so for every kind of incident, a breakdown or a burst tire too. In the twin those cars are towed (below).
--   (c) An incident that comes while one of the same kind is still open on that car opens no second row. The trigger
--       never raises: if it fails, the tick goes on and a warning names it.
--
-- RULE 9: work is only added. RULE 14: no order between cars changes. RULE 15, service bays: the twin draws 10.3
--   collisions in a million miles, and 53 in 100 of them are towed (0696, from what Waymo filed), so 4.8 in a million
--   miles come home by themselves. 116 cars at 150 miles a day make 17,400 miles: one such car in 12 days.
--
-- §2 OFF. With either switch at 0 the trigger returns at once and writes nothing. No function of the engine is edited.
--
-- §3 WHAT THIS DOES NOT DO.
--   A car that has to be towed gets no visit in the twin, with or without this file: the telemetry step ends its trip as
--     aborted, the exception step brings it to the yard, and it stands there (emergency_staged) for the rest of the run.
--     With the switch on it carries the open fault, so it cannot leave with it. Its repair is a question of its own, for
--     Chase: who fetches it, and may its place in the yard be counted.
--   A real depot learns of a collision by another road. The partner's fault report (com.ottoyard.vehicle.fault.summary,
--     ottoq.ottoq_v2_apply) writes a row in public.exceptions, and no visit comes of it. That is a file of its own. This
--     one is for the twin: a row of public.ottoq_vehicle_incidents without a run opens nothing.
--   Who has to be told about a collision (the police, the regulator, the car maker), and what must be kept as evidence
--     before anybody repairs the car, is not in the engine.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 0872 is applied, no other trigger with
--   this name stands on the table, and the function does not exist. P2 once. V3 on a finished run, rolled back: with the
--   switch off an incident opens no code, calls nobody and holds nobody; with this switch on and 0872's off the same;
--   with both on it calls the car (fault_major) and the door asks for the repair; a second incident of the same kind
--   opens no second code; a finished repair closes it, and the car may go.
--
-- §5 EVIDENCE (lab copies of this engine, simulation only, lab/research/p4_max_throughput, rules 11, where p4_traps.sql,
--   7, and p4_codes.sql have the same rule). Three full days of 400 and 450 cars had four collisions after which the car
--   could still drive (played under rules 10, where the same rule stood in p4_traps.sql, 7): each car was called home in
--   the same simulated minute, was repaired, and only then went out again. The full days under rules 11 had none by
--   2026-12-31, only cars that had to be towed.
--
-- §6 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 nothing changes. Who turns the switch on
--   certifies with it on.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   DROP TRIGGER trg_incident_opens_a_fault ON public.ottoq_vehicle_incidents; DROP FUNCTION
--   twin.ottoq_sim_incident_opens_a_fault(); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('collision_gets_its_repair'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('collision_gets_its_repair'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0873_%'.
--
-- APPLIED 2027-01-02 at 05:36:31 UTC (11:36 PM CT on 2027-01-01), ledger 20270102053631, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 1d84d4c2e20f727b2c4041647ade44b9eab7c6b5e8493f0fbd0d67472be29c1a,
--   15301 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0873 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0873 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regclass('public.ottoq_open_codes') IS NULL THEN RAISE EXCEPTION '0873 P1: public.ottoq_open_codes does not exist: apply 0872 first'; END IF;
  IF to_regprocedure('public.ottoq_codes_recount(uuid,uuid)') IS NULL THEN RAISE EXCEPTION '0873 P1: public.ottoq_codes_recount(uuid,uuid) does not exist: apply 0872 first'; END IF;
  IF to_regprocedure('twin.ottoq_sim_incident_opens_a_fault()') IS NOT NULL THEN
    RAISE EXCEPTION '0873 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0873_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('collision_gets_its_repair')) THEN
    RAISE EXCEPTION '0873 P2: already applied';
  END IF;
END $pre$;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('collision_gets_its_repair', '0873 (CLAUDE.md rule 9, proposed): at 1 a car that had a collision and can still drive is called home at once and does not leave before it is repaired. It acts only together with no_car_works_with_an_open_fault (0872). At 0 the incident is written down and the car drives on, as before.', 0, 0, 1, 'ottoq_sim_incident_opens_a_fault', false);

-- ── an incident on the road is an open fault for the service bay. Never raises ──
CREATE FUNCTION twin.ottoq_sim_incident_opens_a_fault() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
BEGIN
  IF NEW.sim_run_id IS NULL
     OR COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'collision_gets_its_repair', 0), 0) < 1
     OR COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN
    RETURN NULL;
  END IF;
  INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
  SELECT NEW.sim_run_id, NEW.vehicle_id, NEW.incident_type, NEW.occurred_at, true, 1, 'fault_repair'
   WHERE NOT EXISTS (SELECT 1 FROM public.ottoq_open_codes o
                      WHERE o.sim_run_id = NEW.sim_run_id AND o.vehicle_id = NEW.vehicle_id AND o.code = NEW.incident_type AND o.closed_at IS NULL)
  ON CONFLICT DO NOTHING;
  PERFORM public.ottoq_codes_recount(NEW.sim_run_id, NEW.vehicle_id);
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'ottoq_sim_incident_opens_a_fault FAILED SAFELY for vehicle % in run %: % %', NEW.vehicle_id, NEW.sim_run_id, SQLSTATE, SQLERRM;
  RETURN NULL;
END $fn$;
COMMENT ON FUNCTION twin.ottoq_sim_incident_opens_a_fault() IS
  '0873: the trigger of public.ottoq_vehicle_incidents that puts an incident into the car''s open codes (0872). It acts only with collision_gets_its_repair and '
  'no_car_works_with_an_open_fault at 1.';
REVOKE ALL ON FUNCTION twin.ottoq_sim_incident_opens_a_fault() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION twin.ottoq_sim_incident_opens_a_fault() TO service_role;
CREATE TRIGGER trg_incident_opens_a_fault AFTER INSERT ON public.ottoq_vehicle_incidents
  FOR EACH ROW EXECUTE FUNCTION twin.ottoq_sim_incident_opens_a_fault();

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0873_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'collision_gets_its_repair';
  k2 constant text := 'no_car_works_with_an_open_fault';
  v_run uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_res jsonb; v jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id INTO v_run, v_clock, v_car, v_trip
    FROM public.ottoq_sim_runs r
    JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id
    JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running'
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN
    INSERT INTO _0873_selftest VALUES ('{"ran": false, "why": "no finished run with a trip in it"}');
    RETURN;
  END IF;
  BEGIN
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, k2);
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
    UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_trip;
    INSERT INTO public.ottoq_vehicle_incidents (vehicle_id, sim_run_id, occurred_at, incident_type, severity, description)
    VALUES (v_car, v_run, v_clock - interval '3 minutes', 'collision_minor', 'minor', '0873 self-test');
    v := v || jsonb_build_object('off_codes', (SELECT count(*) FROM public.ottoq_open_codes o WHERE o.sim_run_id = v_run),
                                 'off_call', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'off_door', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 1, '0873 self-test');
    INSERT INTO public.ottoq_vehicle_incidents (vehicle_id, sim_run_id, occurred_at, incident_type, severity, description)
    VALUES (v_car, v_run, v_clock - interval '2 minutes', 'collision_minor', 'minor', '0873 self-test');
    v := v || jsonb_build_object('alone_codes', (SELECT count(*) FROM public.ottoq_open_codes o WHERE o.sim_run_id = v_run));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k2, 1, '0873 self-test');
    INSERT INTO public.ottoq_vehicle_incidents (vehicle_id, sim_run_id, occurred_at, incident_type, severity, description)
    VALUES (v_car, v_run, v_clock - interval '1 minute', 'collision_minor', 'minor', '0873 self-test'),
           (v_car, v_run, v_clock, 'collision_minor', 'minor', '0873 self-test');
    v := v || jsonb_build_object('on_codes', (SELECT count(*) FROM public.ottoq_open_codes o WHERE o.sim_run_id = v_run AND o.closed_at IS NULL),
                                 'on_count', (SELECT w.open_dtc_count FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = v_car AND w.sim_run_id = v_run),
                                 'on_call', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'on_names', (SELECT q.evidence->'open_codes' FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'on_door', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'fault_repair', v_clock);
    v := v || jsonb_build_object('call_after_repair', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'door_after_repair', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    RAISE EXCEPTION USING ERRCODE = 'P0873', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0873' THEN
    v_res := SQLERRM::jsonb;
  END;
  IF (v_res->>'off_codes')::integer <> 0 OR (v_res->>'alone_codes')::integer <> 0 OR COALESCE(v_res->>'off_call', '') IN ('fault_major', 'fault_at_post') OR v_res->'off_door' ? 'fault_repair' THEN
    RAISE EXCEPTION '0873 V3: a switch is off and an incident opens a fault: %', v_res;
  END IF;
  IF (v_res->>'on_codes')::integer <> 1 OR (v_res->>'on_count')::integer <> 1 OR v_res->>'on_call' IS DISTINCT FROM 'fault_major' OR v_res->'on_names' IS DISTINCT FROM '["collision_minor"]'::jsonb
     OR NOT v_res->'on_door' ? 'fault_repair' OR COALESCE(v_res->>'call_after_repair', '') IN ('fault_major', 'fault_at_post') OR v_res->'door_after_repair' ? 'fault_repair' THEN
    RAISE EXCEPTION '0873 V3: both switches are on and the rule does not hold: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_open_codes) OR EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key IN (k, k2))
     OR EXISTS (SELECT 1 FROM public.ottoq_vehicle_incidents WHERE description = '0873 self-test') THEN
    RAISE EXCEPTION '0873 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0873_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0873_a_car_that_had_a_collision_comes_home_and_is_repaired_before_it_works_again', false, false,
  '0873: a car that had a collision and can still drive comes home at once and is repaired before it works again (CLAUDE.md rule 9, proposed), behind the switch collision_gets_its_repair, which is 0 and acts only together with 0872''s. At 0 the new trigger writes nothing, so no certification is needed. Who turns it on certifies with it on.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0873_selftest LIMIT 1), 'no result'), now());
COMMIT;

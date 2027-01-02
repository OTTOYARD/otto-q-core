-- migration-version: 20270102055416
-- migration-name:    0892_the_service_step_looks_at_every_waiting_car
--
-- 0892  **How many waiting cars the service step looks at in one tick becomes a setting. It stays at 40.**
--
-- WHY. The step that sends parked cars to the service bays (section 5 of public.ottoq_decide_tick) reads the 40 cars that
--   have waited longest. Cars that wait for a charger are among them. With 116 cars that is nearly always enough: on a
--   plain evening (run 5d7ae604-358b-4531-804d-4a005b0c324c, lab copy) exactly 40 stood waiting at 10 PM. With several
--   hundred cars it is not: on a simulated Wednesday with 450 (run 076de5b0-3380-49f8-84f6-007efd42617a, lab copy) up to
--   55 did. The 41st car is not looked at, also when it broke down in the depot and a service bay stands empty.
--
-- §1 WHAT THIS DOES. The number is read from service_step_batch: 40 by default, and never fewer than 40. A person who
--   puts more cars into a run sets it to the number of cars that can stand in the depot, 140 for the twin depot. The
--   question of 0891, whether a car should take an empty service bay before its charge
--   (public.ottoq_takes_empty_service_bay_first), goes by the same number, because this step has to seat that car.
--
-- RULE 9: a need is seen sooner. RULE 13: this is a limit in our own code that a large fleet would run into; now it can
--   be lifted. RULE 14: the longest wait still goes first.
--
-- §2 OFF. At 40 the step reads the same cars in the same order as before.
--
-- §3 WHAT TO KNOW BEFORE IT IS RAISED. Each car that the step reads costs a few milliseconds and one row in
--   ottoq_decisions.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the two bodies are the ones the files
--   before left. P2 once. V2 each old text stands once, and each function is stored as edited. V1 each function without
--   its edits is the one from before. V3 on a finished run, rolled back: a car that broke down in the depot, with 40 cars
--   or more that have waited longer, is passed over at 40 and seated in an empty service bay at 140; and with 0878 and
--   0891 on it keeps its post at 40 and takes the bay first at 140. It stages the cars it needs itself, so it also runs
--   after a demo that was ended, which leaves every car offline, every open trip aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0895, 0893 must be undone before this one, in that order (those of them that are
--   applied). They change the same functions or use what this file makes, and a snapshot holds a whole function: put back
--   too early it takes their changes out without a word, and their own rollback then brings this file's half back. Then
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0892_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('service_step_batch'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('service_step_batch'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0892_%'.
--
-- APPLIED 2027-01-02 at 05:54:16 UTC (11:54 PM CT on 2027-01-01), ledger 20270102055416, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 16013c407339c3a1932f071ab2dda524822b5ad859a0f82795abfd82689ee959,
--   18745 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0892 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0892 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)') IS NULL THEN RAISE EXCEPTION '0892 P1: public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz) does not exist: apply 0891 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM 'b5cfbac4482eb79b1e6bb95e148b0aed' THEN
    RAISE EXCEPTION '0892 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'a3063ed0df7a443845cc3070bf4e16bd' THEN
    RAISE EXCEPTION '0892 P1: public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0892_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('service_step_batch')) THEN
    RAISE EXCEPTION '0892 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0892_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_decide_tick(uuid)',
                    'public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('service_step_batch', '0892: how many parked cars the service step of ottoq_decide_tick reads in one tick, the longest wait first. At 40, the least, as before; 140 covers every car that can stand in the twin depot.', 40, 40, 10000, 'ottoq_decide_tick, ottoq_takes_empty_service_bay_first', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0892_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0892_patch VALUES
(1, 'public.ottoq_decide_tick(uuid)',
$o$  v_open_shop boolean := false;$o$,
$n$  v_step_batch int := 40;                                                                           /* 0892 */
  v_open_shop boolean := false;$n$),
(2, 'public.ottoq_decide_tick(uuid)',
$o$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
$o$,
$n$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
  v_step_batch := GREATEST(40, COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_step_batch', 40), 40))::int;   /* 0892 */
$n$),
(3, 'public.ottoq_decide_tick(uuid)',
$o$                                   AND a2->>'svc' IN ('tire_replacement','tire_rotation')
                                   AND COALESCE(a2->>'status','pending') NOT IN ('done','cancelled','skipped')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 40$o$,
$n$                                   AND a2->>'svc' IN ('tire_replacement','tire_rotation')
                                   AND COALESCE(a2->>'status','pending') NOT IN ('done','cancelled','skipped')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT v_step_batch   /* 0892: 40 */$n$),
(4, 'public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)',
$o$  -- the service step, which would seat it, reads the 40 cars that have stood parked longest: a car behind them keeps its post
$o$,
$n$  -- the service step, which would seat it, reads the cars that have stood parked longest, service_step_batch of them (0892): a car behind them keeps its post
$n$),
(5, 'public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)',
$o$< (v_since, p_vehicle_id))) >= 40 THEN RETURN false; END IF;
$o$,
$n$< (v_since, p_vehicle_id))) >= GREATEST(40, COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_step_batch', 40), 40)) THEN RETURN false; END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0892_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0892 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0892 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0892_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0892_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0892_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0892 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0892_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'service_step_batch'; v_run uuid; v_depot uuid; v_clock timestamptz; v_car uuid; v_bay uuid; v_before integer; v_on integer; v_first boolean; v jsonb; v_res jsonb := '{}'::jsonb;
  c_broken constant jsonb := '[{"svc": "charge", "est_min": 40, "must_do": true, "status": "pending", "target_soc": 100}, {"svc": "fault_repair", "est_min": 76, "must_do": true, "status": "pending"}]';
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0892_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  SELECT y.id INTO v_car FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) AND NOT public.ottoq_wheel_set_waits(y.id) AND NOT public.ottoq_tire_job_owed(y.id, v_clock) ORDER BY y.id LIMIT 1;
  SELECT s.id INTO v_bay FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL ORDER BY s.stall_code LIMIT 1;
  SELECT count(*) INTO v_before FROM public.vehicles y LEFT JOIN public.stalls s ON s.id = y.current_stall_id WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.id <> v_car AND (s.id IS NULL OR s.stall_kind::text = 'staging')
     AND NOT public.ottoq_wheel_set_waits(y.id) AND NOT public.ottoq_tire_job_owed(y.id, v_clock);
  IF v_car IS NULL OR v_bay IS NULL OR v_before < 60 THEN INSERT INTO _0892_selftest VALUES ('{"ran": false, "why": "the newest finished run has not a car out, a free service bay and 60 more cars that are out or parked"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      IF v_on = 1 THEN INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 140, '0892 self-test'); END IF;
      UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;
      UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) FROM public.stalls s WHERE s.id = b.stall_id AND s.stall_type::text = 'service_bay' AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
      UPDATE public.ottoq_itinerary_legs SET status = 'skipped' WHERE sim_run_id = v_run AND leg_type IN ('service', 'mechanical_pm', 'fault_repair', 'sensor_calibration', 'cosmetic_repair') AND status IN ('planned', 'active');   -- no bay is held ahead
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      -- up to 80 full cars with nothing to do have waited for an hour or longer, each parked in a place of its own (a demo that was ended left every car without one, and the tick would send some of them to a place first)
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service', current_soc = 100, config = config - 'exception' - 'bay_need' - 'service_done' WHERE id IN (SELECT y.id FROM public.vehicles y LEFT JOIN public.stalls s ON s.id = y.current_stall_id
         WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.id <> v_car AND (s.id IS NULL OR s.stall_kind::text = 'staging') AND NOT public.ottoq_wheel_set_waits(y.id) AND NOT public.ottoq_tire_job_owed(y.id, v_clock) ORDER BY y.id LIMIT 80);
      WITH car AS (SELECT x.id, row_number() OVER (ORDER BY x.id) AS n FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text = 'staged_awaiting_service' AND x.current_stall_id IS NULL AND x.id <> v_car),
           place AS (SELECT s.id, row_number() OVER (ORDER BY s.stall_code) AS n FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'staging' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL)
      UPDATE public.vehicles x SET current_stall_id = place.id FROM car JOIN place USING (n) WHERE x.id = car.id;
      UPDATE public.vehicles SET last_state_change = v_clock - interval '1 hour', current_soc = 100, config = (config - 'exception' - 'flagged_issue' - 'flagged_issue_type') || '{"svc_step": "ready"}'
       WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text = 'staged_awaiting_service' AND id <> v_car;
      -- no car owes anything of its own, whatever the last demo left on its card
      UPDATE public.vehicle_need_profile p SET brake_wear_pct = 0, exterior_soil_level = 0, cabin_condition = 'clean', last_wash_at = v_clock, last_deep_clean_at = v_clock, last_calibration_at = v_clock, software_version = sw_target_version, item_retrieval_pending = false, rider_flag_pending = false, km_at_last_pm = odometer_km, last_tire_rotation_at = v_clock, open_fault_codes = '{}', worst_fault_severity = 99 FROM public.vehicles x WHERE x.id = p.vehicle_id AND x.home_depot_id = v_depot;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      -- the car of the test broke down in the depot five minutes ago
      UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = c_broken
       WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service', current_soc = 40,
             config = (config - 'bay_need' - 'service_done') || jsonb_build_object('exception', jsonb_build_object('by', '0892 self-test', 'flagged_at', v_clock - interval '5 minutes')) WHERE id = v_car;
      UPDATE public.vehicles SET last_state_change = v_clock - interval '5 minutes' WHERE id = v_car;
      -- 0891 asks by the same number: with both switches on, would the car give its post back for the bay
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'service_bay_stay_by_work', 1, '0892 self-test'), ('run', v_run, 'service_bay_before_charge', 1, '0892 self-test')
        ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = 1;
      v_first := public.ottoq_takes_empty_service_bay_first(v_run, v_depot, v_car, v_clock);
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN ('service_bay_stay_by_work', 'service_bay_before_charge');
      PERFORM public.ottoq_decide_tick(v_run);
      SELECT jsonb_build_object('bay_before_charge', v_first, 'waiting_longer', (SELECT count(*) FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.last_state_change = v_clock - interval '1 hour'),
               'read_before_it', (SELECT count(*) FROM public.ottoq_decisions d JOIN public.vehicles x ON x.id = d.entity_id AND x.last_state_change = v_clock - interval '1 hour' WHERE d.sim_run_id = v_run AND d.sim_clock = v_clock AND d.created_at >= now() AND d.enacted_action->>'verb' = 'promote_ready'),
               'goes_to', (SELECT s.stall_type FROM public.ottoq_vehicle_commands c JOIN public.stalls s ON s.id = (c.payload->>'stall_id')::uuid WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock ORDER BY c.command_id DESC LIMIT 1)) INTO v;
      RAISE EXCEPTION USING ERRCODE = 'P0892', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0892' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'at_140' ELSE 'at_40' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF COALESCE((v_res#>>'{at_40,read_before_it}')::integer, 0) < 40 THEN INSERT INTO _0892_selftest VALUES (v_res || '{"ran": false, "why": "fewer than 40 of the waiting cars had nothing to do, so the car of the test was among the first 40"}'); RETURN; END IF;
  IF (v_res#>>'{at_40,waiting_longer}')::integer < 40 OR v_res#>>'{at_40,goes_to}' IS NOT NULL OR v_res#>>'{at_140,goes_to}' IS DISTINCT FROM 'service_bay'
     OR v_res#>>'{at_40,bay_before_charge}' IS DISTINCT FROM 'false' OR v_res#>>'{at_140,bay_before_charge}' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION '0892 V3: %', v_res; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0892 V3: the self-test left something behind'; END IF;
  INSERT INTO _0892_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0892_the_service_step_looks_at_every_waiting_car', false, false,
  '0892: the number of parked cars the service step reads in one tick is the setting service_step_batch, 40 as before, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0892_selftest LIMIT 1), 'no result'), now());
COMMIT;

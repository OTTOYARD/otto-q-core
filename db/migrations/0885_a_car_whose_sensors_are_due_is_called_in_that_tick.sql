-- migration-version: 20270102053917
-- migration-name:    0885_a_car_whose_sensors_are_due_is_called_in_that_tick
--
-- 0885  **A car whose sensors are over the line is called home in that minute, however busy the chargers are. Behind a
--       switch, which is off.**
--
-- WHY (CLAUDE.md rule 9, "A CAR THAT IS KNOWN TO BE DIRTY COMES HOME"; Chase, 2026-12-30: "or otherwise confirming that
--   the vehicle is dirty and needs to return"). A driverless car sees with its sensors. Today the rung for dirty sensors
--   stands behind a gate that asks whether a charger will be free. When more cars are on their way than the chargers can
--   take, a car over the line is not called at all and works on, and when it is called, the call may still be put off. A
--   sensor clean needs no charger to be free: a technician does it in five minutes.
--
-- §1 WHAT THIS DOES. With the switch recall_sensor_due_at_once at 1 the ladder asks for dirty sensors before that gate,
--   straight after a rider's report. The call is urgent and nobody may put it off. RULE 9: a need is answered sooner.
--   RULE 14: every owner's car has the same line. RULE 13: no limit on what a person can ask for.
--
-- §2 OFF. With the switch at 0 the new rung is false and the ladder goes on as before. The setting is read only for a car
--   over the line.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON.
--   It needs sensor_clean_every_visit (0884). The dirt fades a little on the drive home, so a car called at 0.350 can
--     read 0.342 at the gate, and under today's line the arch would send it out dirty again.
--   ottoq.ottoq_book_appointment gives every urgent car a fast charger. The twin depot has only fast ones. At a depot
--     with slow ones too, a car with nothing but dirty sensors would take a fast one: whether this call should stay
--     "urgent" is an open question.
--   A real car has no such reading yet: no partner's message says how dirty its sensors are. The dirt itself is the
--     twin's.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: a car out with riders at 0.35, every charger
--   taken and many cars on their way. With the switch at 0 it is not called, with it at 1 it is called at once and nobody
--   may put it off. At 0.349 the answer is the same both times.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889, 0886 must be undone before this one, in that order (those of
--   them that are applied). They change the same functions or use what this file makes, and a snapshot holds a whole
--   function: put back too early it takes their changes out without a word, and their own rollback then brings this
--   file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0885_pre'; DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('recall_sensor_due_at_once'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('recall_sensor_due_at_once'); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0885_%'.
--
-- APPLIED 2027-01-02 at 05:39:17 UTC (11:39 PM CT on 2027-01-01), ledger 20270102053917, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 54f03d22172ddbb3760cd63aa6e81a41664ff28a4a44e317dd11921c333b05ce,
--   12128 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0885 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0885 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM '865ab4c3b5de32a16aa14be459538978' THEN
    RAISE EXCEPTION '0885 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0885_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('recall_sensor_due_at_once')) THEN
    RAISE EXCEPTION '0885 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0885_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('recall_sensor_due_at_once', '0885 (CLAUDE.md rule 9): at 1 a car whose sensor dirt is at sensor_soil_threshold is called home in that tick, whatever the chargers are doing, and nobody may put the call off. At 0 it is called only while a charger is expected to be free, as before. Switch it on together with sensor_clean_every_visit.', 0, 0, 1, 'ottoq_recall_naive_threshold_v1', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0885_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0885_patch VALUES
(1, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  IF (v_pkt_age_min IS NULL$o$,
$n$  -- 0885: sensors that are due call the car in the tick they fall due, like a rider's report, whatever the chargers do
  IF COALESCE(v_w.soil_index, 0) >= v_sensor_soil
     AND COALESCE(ottoq_policy_get(p_sim_run_id, 'recall_sensor_due_at_once', 0), 0) >= 1 THEN
    RETURN QUERY SELECT true,'sensor_soil','urgent',5::smallint,false,0::smallint,v_eta_min,v_ev; RETURN;
  END IF;
  IF (v_pkt_age_min IS NULL$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0885_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0885 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0885 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0885_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0885_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0885_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0885 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0885_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'recall_sensor_due_at_once'; v_run uuid; v_depot uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id INTO v_run, v_depot, v_clock, v_car, v_trip
    FROM public.ottoq_sim_runs r JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running' AND NOT EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = r.sim_run_id AND f.vehicle_id = d.vehicle_id)
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0885_selftest VALUES ('{"ran": false, "why": "no finished run with a trip in it"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'sensor_soil_threshold', 'comms_stale_ticks', 'timer_backstop_min', 'contention_wait_cap_min');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0885 self-test'), ('run', v_run, 'sensor_soil_threshold', 0.35, '0885 self-test'),
        ('run', v_run, 'comms_stale_ticks', 1000000, '0885 self-test'), ('run', v_run, 'timer_backstop_min', 1000000, '0885 self-test'), ('run', v_run, 'contention_wait_cap_min', 1000000, '0885 self-test');
      UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_clock WHERE vehicle_id = v_car;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_trip;
      -- every charger taken, and every other car on its way
      UPDATE public.stalls SET status = 'occupied' WHERE depot_id = v_depot AND stall_type::text IN ('dcfc', 'l2');
      UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE home_depot_id = v_depot AND category = 'autonomous' AND id <> v_car;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0.35, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE vehicle_id = v_car AND sim_run_id = v_run;
      SELECT jsonb_build_object('at_the_line', q.return_trigger, 'urgency', q.urgency, 'may_wait', q.is_deferrable) INTO v FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0.349 WHERE vehicle_id = v_car AND sim_run_id = v_run;
      v := v || (SELECT jsonb_build_object('just_under', q.return_trigger) FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q);
      RAISE EXCEPTION USING ERRCODE = 'P0885', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0885' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{off,at_the_line}' IS NOT DISTINCT FROM 'sensor_soil' OR v_res#>>'{on,at_the_line}' IS DISTINCT FROM 'sensor_soil' OR v_res#>>'{on,urgency}' IS DISTINCT FROM 'urgent' OR (v_res#>>'{on,may_wait}')::boolean
     OR v_res#>>'{off,just_under}' IS DISTINCT FROM v_res#>>'{on,just_under}' OR v_res#>>'{on,just_under}' IS NOT DISTINCT FROM 'sensor_soil' THEN
    RAISE EXCEPTION '0885 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0885 V3: the self-test left something behind'; END IF;
  INSERT INTO _0885_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0885_a_car_whose_sensors_are_due_is_called_in_that_tick', false, false,
  '0885: a car whose sensors are over the line is called in that tick, before the gate that asks for a free charger, behind the switch recall_sensor_due_at_once, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0885_selftest LIMIT 1), 'no result'), now());
COMMIT;

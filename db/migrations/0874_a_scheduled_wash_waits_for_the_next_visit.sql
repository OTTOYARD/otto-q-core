-- migration-version: 20270102053645
-- migration-name:    0874_a_scheduled_wash_waits_for_the_next_visit
--
-- 0874  **A wash that only the calendar asks for calls no car home. It is done on the next visit the car makes for
--       another reason, and before it leaves. Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rule 9, "A SCHEDULED WASH WAITS FOR THE NEXT VISIT. A CAR THAT IS KNOWN TO BE DIRTY COMES HOME"). Chase,
--   2026-12-30, about 8:30 PM CT: "there are scheduled washes that occur based on timing and a next normal depot arrival,
--   and then flagged cleanings that need to occur based on a rider or camera confirmation, or otherwise confirming that
--   the vehicle is dirty and needs to return due to up time being affected."
--
-- What the engine does today, read in the code 2026-12-30: each car belongs to one of three wash groups, and each day of
--   the calendar belongs to one group (public.ottoq_recall_naive_threshold_v1). That day calls the car home in two ways:
--   (1) wash_cadence: between 9 PM and 7 AM, whenever the depot is not busy.
--   (2) overnight_prestage: the wash day counts as a need of the car, so the night waves (11 PM to 6 AM) call it too.
--   Neither looks at when the car was last washed. On a lab copy of this engine (run
--     5d7ae604-358b-4531-804d-4a005b0c324c, 116 cars, a Friday from 6 PM to 10 PM CT) 31 cars were called home for their
--     wash day in the first hour after 9 PM, with 73% of their battery left on average. 57 were called for a low battery.
--     At least 9 of the 31 had been washed less than 18 hours before. Played on to Saturday 6 PM, the wash day made 116
--     calls for 36 cars. 88 of them came within 5 minutes of the car's leaving the depot, with 99% battery and next to no
--     dirt: the car goes out, and the same rung calls it again that night, up to five times. 22 of the 41 night waves
--     took a car that had just left, too. The live twin's demo runs seldom reach these hours: one of the 26 kept there
--     since 2026-12-04 did.
--   The same day with Chase's rules on (this file, 0872, 0875, 0884, 0885 and the line of 0896; run
--     2fd0b888-5bba-4bef-8847-2e9d09f3f67d, the same cars from the same evening): no call for a wash day, no night wave
--     for a car that had just left, 389 calls home and not 512, 105 washes and not 134, and 1,420 car-hours at work and
--     not 1,383. It is one day of one seed.
--
-- §1 WHAT THIS DOES, with the switch scheduled_wash_waits_for_a_visit at 1: the car's wash day no longer counts as a need
--   in the night waves, and no longer makes the wash_cadence call. Two conditions of one function, and nothing else.
--
-- The wash is not lost. It is put on the car's next visit as before: on its wash night, at dirt 0.75, after nine visits,
--   or 90 hours after the last wash (ottoq.ottoq_derive_visit_needs). And from 72 hours on the check at the door asks for
--   it (public.ottoq_card_work_owed), so the departure recheck puts it on the visit and the car does not leave without it
--   (0869).
--
-- What still calls a car: a rider's report, sensors that are too dirty (sensor_soil), dirt over the wash mark (the other
--   half of wash_cadence), a low battery, a car that needs charge for the next day (the night waves), maintenance and
--   calibration.
--
-- RULE 9: no wash is skipped: a car that is due does not leave without it. It may be later than today by the time to the
--   car's next visit. RULE 14: no order between cars changes. RULE 13: no limit on what a person can ask for.
--
-- §2 OFF. With the switch at 0 both conditions read as before, word for word.
--
-- §3 WHAT THIS DOES NOT DO. A visit at night still gets a wash because it is the car's wash night, even when the car was
--   washed yesterday: 0887 goes by the car's own clock. The call for dirty sensors still waits while the depot is busy:
--   0885. A mess that the cabin camera sees calls nobody yet: 0875. The retired rule
--   public.ottoq_recall_interval_scheduled_v1 keeps its own wash days.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 each old text stands once, and the function is stored as edited. V1 the function without
--   its edits is the one from before. V3 on a finished run, rolled back, with a full battery and nothing else due: on the
--   car's wash day it is called at 9:30 PM (wash_cadence) and at 2 AM (overnight_prestage) with the switch off, and at
--   neither with the switch on. With the switch on, dirty sensors still call it, a battery under the deploy floor still
--   calls it at 2 AM, and the door still asks for a wash that is due.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 nothing changes. Who turns the switch on
--   certifies with it on.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889, 0887, 0886, 0885, 0882, 0879, 0875 must be undone before this
--   one, in that order (those of them that are applied). They change the same functions or use what this file makes, and
--   a snapshot holds a whole function: put back too early it takes their changes out without a word, and their own
--   rollback then brings this file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label =
--   '0874_pre'; DELETE FROM public.ottoq_policy_params WHERE param_key IN ('scheduled_wash_waits_for_a_visit'); DELETE
--   FROM public.ottoq_policy_param_catalog WHERE param_key IN ('scheduled_wash_waits_for_a_visit'); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0874_%'.
--
-- APPLIED 2027-01-02 at 05:36:45 UTC (11:36 PM CT on 2027-01-01), ledger 20270102053645, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 5cd945ef182e01c451260cdfc77d78a355d649d06fab69a4fc8899a1410f4003,
--   17422 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0874 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0874 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM '7d8f243c835d629d77a9f6a356ac975f' THEN
    RAISE EXCEPTION '0874 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0874_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('scheduled_wash_waits_for_a_visit')) THEN
    RAISE EXCEPTION '0874 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0874_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('scheduled_wash_waits_for_a_visit', '0874 (CLAUDE.md rule 9; Chase, 2026-12-30): at 1 a car''s wash day calls it home neither by itself (wash_cadence) nor in the night waves (overnight_prestage). The wash is done on the next visit, and a car whose wash is due does not leave without it. At 0 the wash day calls the car, as before.', 0, 0, 1, 'ottoq_recall_naive_threshold_v1', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0874_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0874_patch VALUES
(1, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_open RECORD;   -- 0872
$o$,
$n$  v_open RECORD;   -- 0872
  v_wash_waits boolean;   -- 0874
$n$),
(2, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_has_service_need := COALESCE(v_w.soil_index,0) >= v_sensor_soil
$o$,
$n$  -- 0874 (CLAUDE.md rule 9; Chase, 2026-12-30): with scheduled_wash_waits_for_a_visit at 1 the car's wash day calls nobody, here and in wash_cadence below
  v_wash_waits := ottoq_policy_get(p_sim_run_id, 'scheduled_wash_waits_for_a_visit', 0) >= 1;
  v_has_service_need := COALESCE(v_w.soil_index,0) >= v_sensor_soil
$n$),
(3, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$     OR (COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3));
$o$,
$n$     OR (NOT v_wash_waits AND COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3));
$n$),
(4, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$        OR COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3))
       AND (v_hour < 7 OR v_hour >= 21) THEN
$o$,
$n$        OR (NOT v_wash_waits AND COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3)))
       AND (v_hour < 7 OR v_hour >= 21) THEN
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0874_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0874 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0874 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0874_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0874_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0874_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0874 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0874_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'scheduled_wash_waits_for_a_visit';
  v_run uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_evening timestamptz; v_night timestamptz; v_floor numeric; v_res jsonb; v jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id INTO v_run, v_clock, v_car, v_trip
    FROM public.ottoq_sim_runs r
    JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id
    JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id AND p.wash_interval_h > 0
   WHERE r.status <> 'running'
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = r.sim_run_id AND f.vehicle_id = d.vehicle_id)
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN
    INSERT INTO _0874_selftest VALUES ('{"ran": false, "why": "no finished run with a trip in it"}');
    RETURN;
  END IF;
  -- the evening and the night after the run's last minute, by the depot's own clock
  v_evening := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 21 hours 30 minutes') AT TIME ZONE 'America/Chicago';
  v_night   := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '2 days 2 hours') AT TIME ZONE 'America/Chicago';
  BEGIN
    -- a car out with riders, full, healthy and clean, at a depot that is not busy; it is not taken for silent, though the run has ended
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run
       AND param_key IN (k, 'comms_stale_ticks', 'timer_backstop_min', 'contention_wait_cap_min', 'overnight_holdout_pct');
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES
      ('run', v_run, 'comms_stale_ticks', 1000000, '0874 self-test'), ('run', v_run, 'timer_backstop_min', 1000000, '0874 self-test'),
      ('run', v_run, 'contention_wait_cap_min', 0, '0874 self-test');
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_evening - make_interval(hours => 1 + wash_interval_h::integer) WHERE vehicle_id = v_car;
    UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_trip;
    UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99
     WHERE vehicle_id = v_car AND sim_run_id = v_run;
    v_floor := public.ottoq_effective_deploy_floor_at(v_car, v_night);
    UPDATE public.vehicles SET config = config || jsonb_build_object('wash_group', (v_evening::date - DATE '2020-01-01') % 3) WHERE id = v_car;
    v := v || jsonb_build_object('off_evening', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_evening, 30, 100) q));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 1, '0874 self-test');
    v := v || jsonb_build_object('on_evening', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_evening, 30, 100) q),
                                 'on_door', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_evening)));
    UPDATE public.vehicles SET config = config || jsonb_build_object('wash_group', (v_night::date - DATE '2020-01-01') % 3) WHERE id = v_car;
    v := v || jsonb_build_object('on_night', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_night, 30, 100) q),
                                 'on_night_short_of_charge', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_night, 30, v_floor - 1) q));
    UPDATE public.ottoq_policy_params SET param_value = 0 WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    v := v || jsonb_build_object('off_night', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_night, 30, 100) q));
    UPDATE public.ottoq_policy_params SET param_value = 1 WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    UPDATE public.ottoq_vehicle_wear SET soil_index = 0.99 WHERE vehicle_id = v_car AND sim_run_id = v_run;
    v := v || jsonb_build_object('on_dirty_sensors', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_evening, 30, 100) q));
    RAISE EXCEPTION USING ERRCODE = 'P0874', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0874' THEN
    v_res := SQLERRM::jsonb;
  END;
  IF v_res->>'off_evening' IS DISTINCT FROM 'wash_cadence' OR v_res->>'off_night' IS DISTINCT FROM 'overnight_prestage' THEN
    RAISE EXCEPTION '0874 V3: the switch is off and the wash day does not call as before: %', v_res;
  END IF;
  IF v_res->>'on_evening' IS NOT NULL OR v_res->>'on_night' IS NOT NULL OR v_res->>'on_night_short_of_charge' IS DISTINCT FROM 'overnight_prestage'
     OR v_res->>'on_dirty_sensors' IS DISTINCT FROM 'sensor_soil' OR NOT v_res->'on_door' ? 'exterior_wash' THEN
    RAISE EXCEPTION '0874 V3: the switch is on and the rule does not hold: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k OR updated_by = '0874 self-test') THEN
    RAISE EXCEPTION '0874 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0874_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0874_a_scheduled_wash_waits_for_the_next_visit', false, false,
  '0874: a wash that only the calendar asks for calls no car home; it is done on the next visit and before the car leaves (CLAUDE.md rule 9; Chase, 2026-12-30), behind the switch scheduled_wash_waits_for_a_visit, which is 0. At 0 the call rule answers as before, so no certification is needed. Who turns it on certifies with it on.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0874_selftest LIMIT 1), 'no result'), now());
COMMIT;

-- migration-version: 20270102053722
-- migration-name:    0877_a_car_driving_home_is_not_counted_as_out_with_riders
--
-- 0877  **The dispatcher counts only cars that are out with riders, not cars that are already driving home. Behind a
--       switch, which is off.**
--
-- WHY. Riders ask for a number of cars. twin.ottoq_sim_auto_dispatch_tick sends out as many as are missing. It counts a
--   car on its drive home as if it still worked, so the car that takes its place leaves only when the first one has come
--   through the gate, up to half an hour late. public.ottoq_decide_tick already counts the other way: only cars that are
--   out. The two should agree.
--
-- §1 WHAT THIS DOES. With the switch dispatch_counts_only_cars_out at 1 the dispatcher counts active trips only. A car
--   still leaves only when it is finished, checked and free to go (0543); this changes when the next one is asked for.
--   RULE 13: no limit on what a person can ask for. RULE 14: the order in which ready cars leave does not change.
--
-- §2 OFF. With the switch at 0 the old count stands, word for word, with a condition beside it that is true.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. The number "deployed" in the event twin.auto_dispatch_emit then leaves out the cars
--   driving home. The night's recall of surplus cars (overnight_recall_enabled, on by default) works from the same count,
--   so it calls fewer cars. The lab played every day with that recall switched off, so this second effect has not been
--   measured.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back, at noon of the next day with half of its trips on
--   the way home and ready cars in the depot: with the switch at 0 the dispatcher counts them, with it at 1 it does not,
--   and sends out at least as many cars. It stages the cars it needs itself, so it also runs after a demo that was ended,
--   which leaves every car offline, every open trip aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889, 0886, 0883 must be undone before this one, in that order
--   (those of them that are applied). They change the same functions or use what this file makes, and a snapshot holds a
--   whole function: put back too early it takes their changes out without a word, and their own rollback then brings this
--   file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0877_pre'; DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('dispatch_counts_only_cars_out'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('dispatch_counts_only_cars_out'); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0877_%'.
--
-- APPLIED 2027-01-02 at 05:37:22 UTC (11:37 PM CT on 2027-01-01), ledger 20270102053722, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 d1c853d6e078df684642ceaed70128476089abebec8e96bd3f117526e833db40,
--   12293 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0877 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0877 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'e6cccbe3b00d69dd0e07cb3c24378778' THEN
    RAISE EXCEPTION '0877 P1: twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0877_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('dispatch_counts_only_cars_out')) THEN
    RAISE EXCEPTION '0877 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0877_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('dispatch_counts_only_cars_out', '0877: at 1 twin.ottoq_sim_auto_dispatch_tick counts only cars that are out with riders when it asks how many are missing; a car on its drive home is not counted. At 0 it counts both, as before. At 1 the night''s recall of surplus cars also calls fewer cars (not measured).', 0, 0, 1, 'ottoq_sim_auto_dispatch_tick', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0877_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0877_patch VALUES
(1, 'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)',
$o$WHERE sim_run_id = p_sim_run_id AND status IN ('active', 'returning');$o$,
$n$WHERE sim_run_id = p_sim_run_id AND status IN ('active', 'returning')
     AND (status = 'active' OR (SELECT COALESCE(ottoq_policy_get(p_sim_run_id, 'dispatch_counts_only_cars_out', 0), 0) < 1));$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0877_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0877 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0877 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0877_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0877_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0877_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0877 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0877_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'dispatch_counts_only_cars_out'; v_run uuid; v_depot uuid; v_clock timestamptz; v_noon timestamptz; v_home integer; v_out integer; v_on integer; v_sent integer; v_res jsonb; v jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(*) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id AND d.status IN ('active', 'returning', 'aborted')) >= 4 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0877_selftest VALUES ('{"ran": false, "why": "no finished run with four cars out at its end"}'); RETURN; END IF;
  v_noon := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 12 hours') AT TIME ZONE 'America/Chicago';
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0877 self-test');
      -- a demo that was ended left every car offline and its open trips aborted: the cars of those trips are out again here
      UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE sim_run_id = v_run AND status = 'aborted' AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run AND d.status IN ('active', 'returning'));
      UPDATE public.vehicles x SET current_state = 'deployed' WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text = 'offline'
         AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status = 'active');
      -- half of the cars that are out turn for home
      UPDATE public.ottoq_vehicle_dispatches d SET status = 'returning'
       WHERE d.dispatch_id IN (SELECT x.dispatch_id FROM public.ottoq_vehicle_dispatches x WHERE x.sim_run_id = v_run AND x.status = 'active' ORDER BY x.dispatch_id
                                LIMIT (SELECT count(*) / 2 FROM public.ottoq_vehicle_dispatches y WHERE y.sim_run_id = v_run AND y.status = 'active'));
      SELECT count(*) FILTER (WHERE d.status = 'active'), count(*) FILTER (WHERE d.status = 'returning') INTO v_out, v_home FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run;
      -- the cars in the depot are full, clean, sound and parked for leaving
      UPDATE public.vehicles x SET current_state = 'staged_for_departure', current_soc = 100 WHERE x.home_depot_id = v_depot AND x.category = 'autonomous'
         AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status IN ('active', 'returning'));
      UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_noon, last_deep_clean_at = v_noon FROM public.vehicles x WHERE x.id = p.vehicle_id AND x.home_depot_id = v_depot;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      v_sent := twin.ottoq_sim_auto_dispatch_tick(v_run, v_noon, 1);
      v := jsonb_build_object('out', v_out, 'on_the_way_home', v_home, 'sent', v_sent,
             'counted', (SELECT (e.payload->>'deployed')::integer FROM public.ottoq_events e WHERE e.sim_run_id = v_run AND e.event_type = 'twin.auto_dispatch_emit' AND e.recorded_at >= now() ORDER BY e.event_seq DESC LIMIT 1));   -- of this test, not of the run's own noon; none is written when no car is sent
      RAISE EXCEPTION USING ERRCODE = 'P0877', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0877' THEN
      v_res := COALESCE(v_res, '{}'::jsonb) || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{off,counted}' IS NOT NULL AND (v_res#>>'{off,counted}')::integer <> (v_res#>>'{off,out}')::integer + (v_res#>>'{off,on_the_way_home}')::integer
     OR v_res#>>'{on,counted}' IS NOT NULL AND (v_res#>>'{on,counted}')::integer <> (v_res#>>'{on,out}')::integer OR (v_res#>>'{on,sent}')::integer < (v_res#>>'{off,sent}')::integer THEN
    RAISE EXCEPTION '0877 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0877 V3: the self-test left something behind'; END IF;
  INSERT INTO _0877_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0877_a_car_driving_home_is_not_counted_as_out_with_riders', false, false,
  '0877: the dispatcher counts only cars that are out with riders, behind the switch dispatch_counts_only_cars_out, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0877_selftest LIMIT 1), 'no result'), now());
COMMIT;

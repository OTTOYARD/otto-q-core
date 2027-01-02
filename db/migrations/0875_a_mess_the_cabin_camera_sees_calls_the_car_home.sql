-- migration-version: 20270102053657
-- migration-name:    0875_a_mess_the_cabin_camera_sees_calls_the_car_home
--
-- 0875  **A mess that the cabin camera shows calls the car home at once, like a rider's report, and the reasons say who
--       saw it. How often the twin's camera sees one is a setting, which is 0: until a person sets it, nothing changes.**
--
-- WHY (CLAUDE.md rule 9, "A SCHEDULED WASH WAITS FOR THE NEXT VISIT. A CAR THAT IS KNOWN TO BE DIRTY COMES HOME"). Chase,
--   2026-12-30, about 8:30 PM CT: "flagged cleanings that need to occur based on a rider or camera confirmation, or
--   otherwise confirming that the vehicle is dirty and needs to return due to up time being affected."
--
-- What the engine does today, read in the code 2026-12-30: a rider's report calls the car home at once (0018, rung
--   rider_flag_cleaning) and its cleaning goes on the visit. The camera has no such road. The twin counts litter in the
--   cabin (public.ottoq_vehicle_wear.cabin_litter_events, litter_p_per_active_min 0.004, so two or three pieces in ten
--   hours of driving), and no function that decides anything reads the count.
--
-- A piece of litter is not a mess: it is tidied on every visit (interior_tidy, always), and it would be wrong to call a
--   car home for each. **Where the line lies between litter and a mess is proposed, not decided by Chase, and a real
--   camera's own judgement will have to draw it.** So this file does not turn the count into calls. It gives a mess its
--   own road.
--
-- §1 WHAT THIS DOES.
--   (a) public.ottoq_rider_cleaning_flags gets a column seen_by: rider, camera, technician or partner. Every row there
--       is, and every row written as today, is a rider's.
--   (b) A new setting, camera_flag_daily_pct: how many cars in a hundred, a day, have a mess that the camera shows.
--       public.ottoq_run_boot_draw draws them at the start of a run the way it draws the riders' reports (own random
--       salts, the same first hours of the run, no car that has a rider's report already), always for the cabin. At 0 it
--       draws none.
--   (c) From there on such a flag goes the road of a rider's report, with no change to that road: the car is called at
--       once, nobody may put it off, the deep clean goes on the visit as a must-do, a car that is parked when the flag
--       comes gets the work without a trip (ottoq.ottoq_rider_flag_indepot_sweep), and no car leaves with it open.
--   (d) The three reasons that people read (the call, the job on the visit, the job for a parked car) say who saw it. For
--       a rider the words are the same as before, to the letter. For the others the call and the job also carry
--       flag_seen_by.
--
-- RULE 9: work is only added. RULE 14: no order between cars changes. RULE 13: no limit on what a person can ask for. The
--   wash bay stays for the outside of the car: a deep clean is done where 0816 puts it.
--
-- §2 OFF. With camera_flag_daily_pct at 0 the start of a run draws what it drew before, row for row, and returns the same
--   record. No flag that is not a rider's exists, so every reason reads as before.
--
-- §3 WHAT THIS DOES NOT DO.
--   How often a camera finds a mess is not known: no operator publishes it. The lab plays 3 cars in a hundred a day, as
--     many as the riders report (rider_flag_daily_pct 3), an ASSUMPTION like that one. In a run of several days all
--     reports still come in the first 14 hours (rider_flag_window_h), the riders' and the camera's.
--   A real depot has no door for it yet, for riders' reports either: none of the partner's messages that
--     ottoq.ottoq_v2_apply reads (telemetry, arrival, fault summary, departure, answer to a directive) says that a car is
--     dirty, and a row of this table needs a simulation run. That door is a file of its own.
--   The call keeps its name, rider_flag_cleaning, because eight functions and the cockpit know it by that name. The
--     cockpit's words for it ("a rider reports a dirty cabin") follow when the setting goes on. The retired rule
--     public.ottoq_recall_interval_scheduled_v1 keeps its old words.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the four bodies are those this file was
--   written against, and the column and the helper do not exist. P2 once. V2 each old text stands once, and each function
--   is stored as edited. V1 each function without its edits is the one from before. V3 on a finished run, rolled back:
--   with the setting at 0 the start draws only riders' reports; at 100 it draws the same riders' reports and one for the
--   camera on every other car, all for the cabin; a rider's report gives the words from before; a camera's calls the car,
--   puts the clean on its visit as a must-do and names the camera; a parked car gets the work too.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 nothing changes. Who sets the rate certifies
--   with it.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889, 0887, 0886, 0885, 0882, 0879 must be undone before this one,
--   in that order (those of them that are applied). They change the same functions or use what this file makes, and a
--   snapshot holds a whole function: put back too early it takes their changes out without a word, and their own rollback
--   then brings this file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0875_pre';
--   ALTER TABLE public.ottoq_rider_cleaning_flags DROP COLUMN seen_by (after the four functions are back); DROP FUNCTION
--   public.ottoq_flag_in_words(text,text); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('camera_flag_daily_pct'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('camera_flag_daily_pct'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0875_%'.
--
-- APPLIED 2027-01-02 at 05:36:57 UTC (11:36 PM CT on 2027-01-01), ledger 20270102053657, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 f373310112587ae3084d8d313d2e210badf0ee4859e8894f718da7ba9facf470,
--   29269 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0875 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0875 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_run_boot_draw(uuid)'))
     IS DISTINCT FROM '7ea19c5a97a2652e81f185d7dff5d545' THEN
    RAISE EXCEPTION '0875 P1: public.ottoq_run_boot_draw(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM 'a45d3ca546969f3bafa6eb1fd3e4e802' THEN
    RAISE EXCEPTION '0875 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM '2a4e81568456c8af22beda15e5202718' THEN
    RAISE EXCEPTION '0875 P1: ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '0cdb3f9833bc38a16bc3dbcc08dc98c1' THEN
    RAISE EXCEPTION '0875 P1: ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_flag_in_words(text,text)') IS NOT NULL THEN
    RAISE EXCEPTION '0875 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0875_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('camera_flag_daily_pct')) THEN
    RAISE EXCEPTION '0875 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0875_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_run_boot_draw(uuid)',
                    'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
                    'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
                    'ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('camera_flag_daily_pct', '0875 (CLAUDE.md rule 9; Chase, 2026-12-30): percent of the fleet per SIM-DAY that has a mess the cabin camera shows. Each such car is called home at once and cleaned, like a car with a rider''s report. public.ottoq_run_boot_draw draws them at a run''s start. 0 = none. The rate is an assumption: the lab plays 3, as for riders.', 0, 0, 100, 'ottoq_run_boot_draw', false);

-- ── who saw it ──
DO $col$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = 'public.ottoq_rider_cleaning_flags'::regclass AND attname = 'seen_by' AND NOT attisdropped) THEN
    RAISE EXCEPTION '0875 P1: public.ottoq_rider_cleaning_flags has a column seen_by already';
  END IF;
END $col$;
ALTER TABLE public.ottoq_rider_cleaning_flags
  ADD COLUMN seen_by text NOT NULL DEFAULT 'rider' CONSTRAINT chk_rcf_seen_by CHECK (seen_by IN ('rider', 'camera', 'technician', 'partner'));
COMMENT ON COLUMN public.ottoq_rider_cleaning_flags.seen_by IS
  '0875: who found the car dirty. All of them call it home at once (CLAUDE.md rule 9). The rows from before 0875 are riders'' reports.';

-- ── the first words of the reason that a person reads; for a rider the words from before 0875 ──
CREATE FUNCTION public.ottoq_flag_in_words(p_seen_by text, p_kind text) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT CASE p_seen_by
           WHEN 'camera'     THEN 'The cabin camera showed a mess'
           WHEN 'technician' THEN 'A technician found the car dirty (' || COALESCE(p_kind, 'interior') || ')'
           WHEN 'partner'    THEN 'The partner reported a dirty car (' || COALESCE(p_kind, 'interior') || ')'
           ELSE 'Rider-reported ' || COALESCE(p_kind, 'interior') || ' cleanliness issue' END
$fn$;
REVOKE ALL ON FUNCTION public.ottoq_flag_in_words(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_flag_in_words(text, text) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0875_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0875_patch VALUES
(1, 'public.ottoq_run_boot_draw(uuid)',
$o$  v_rf jsonb := jsonb_build_object('ok', false, 'skipped', true);
$o$,
$n$  v_rf jsonb := jsonb_build_object('ok', false, 'skipped', true);
  v_cam_rate numeric;   -- 0875
  v_cam_n int := 0;     -- 0875
$n$),
(2, 'public.ottoq_run_boot_draw(uuid)',
$o$      'window_h', v_rf_window_h);
$o$,
$n$      'window_h', v_rf_window_h);

    -- 0875 (CLAUDE.md rule 9; Chase, 2026-12-30): a mess that the cabin camera shows. Drawn like the riders' reports above, at its own rate
    -- (camera_flag_daily_pct, 0: none), always for the cabin, and for no car that has a rider's report. Its own handler, as above.
    v_cam_rate := ottoq_policy_get(p_sim_run_id, 'camera_flag_daily_pct', 0);
    IF v_cam_rate > 0 THEN
      BEGIN
        WITH drawn AS (
          SELECT v.id, v.home_depot_id,
                 v_run.sim_clock_start
                   + make_interval(mins => floor(v_rf_window_h * 60
                       * ottoq_sim_seeded_random(v_seed, 'cflagwhen:' || v.id::text))::int) AS due_at
            FROM vehicles v
           WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous' AND v.is_active
             AND ottoq_sim_seeded_random(v_seed, 'cflag:' || v.id::text) < LEAST(1.0, (v_cam_rate / 100.0) * v_rf_days)
             AND NOT EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags f
                              WHERE f.sim_run_id = p_sim_run_id AND f.vehicle_id = v.id)
        ), ins AS (
          INSERT INTO public.ottoq_rider_cleaning_flags
            (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, return_trigger,
             service_atom, stall_type_required, raised_at_sim_clock, drawn_seed, seen_by)
          SELECT p_sim_run_id, d.id, d.home_depot_id, 'interior', 'pending',
                 'The cabin camera showed a mess that the next rider must not find. Vehicle recalled to '
                   || 'depot for an interior detail before it carries another passenger.',
                 'rider_flag_cleaning', 'interior_deep_clean',
                 ottoq.ottoq_svc_to_stall_type('interior_deep_clean', d.home_depot_id), d.due_at, v_seed, 'camera'
            FROM drawn d
          ON CONFLICT (sim_run_id, vehicle_id) DO NOTHING
          RETURNING vehicle_id, flag_kind, raised_at_sim_clock
        ), upd AS (
          UPDATE public.vehicle_need_profile p
             SET rider_flag_pending = true, rider_flag_kind = i.flag_kind, rider_flag_due_at = i.raised_at_sim_clock
            FROM ins i
           WHERE p.vehicle_id = i.vehicle_id
          RETURNING p.vehicle_id
        )
        SELECT count(*)::int INTO v_cam_n FROM ins;
        v_rf := v_rf || jsonb_build_object('camera', v_cam_n, 'camera_daily_pct', v_cam_rate);
      EXCEPTION WHEN OTHERS THEN
        v_rf := v_rf || jsonb_build_object('camera_error', SQLERRM);
        RAISE WARNING 'boot_draw: camera flag draw failed SAFELY: % %', SQLSTATE, SQLERRM;
      END;
    END IF;
$n$),
(3, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$         f.raised_at_sim_clock   AS rider_flag_due_at
$o$,
$n$         f.raised_at_sim_clock   AS rider_flag_due_at,
         f.seen_by               AS flag_seen_by   -- 0875
$n$),
(4, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$                          'why', 'A ridehail rider reported a '
                                 || COALESCE(v_rf.rider_flag_kind,'interior')
                                 || ' cleanliness issue. Recalled to depot now rather '
                                 || 'than at its next natural return.'); RETURN;
$o$,
$n$                          'why', CASE WHEN v_rf.flag_seen_by <> 'rider'   -- 0875
                                      THEN public.ottoq_flag_in_words(v_rf.flag_seen_by, v_rf.rider_flag_kind)
                                 ELSE 'A ridehail rider reported a '
                                 || COALESCE(v_rf.rider_flag_kind,'interior')
                                 || ' cleanliness issue' END || '. Recalled to depot now rather '
                                 || 'than at its next natural return.')
                          || CASE WHEN v_rf.flag_seen_by <> 'rider'
                                  THEN jsonb_build_object('flag_seen_by', v_rf.flag_seen_by) ELSE '{}'::jsonb END; RETURN;
$n$),
(5, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$  v_rf_svc text; v_rf_min int;
$o$,
$n$  v_rf_svc text; v_rf_min int;
  v_rf_seen text;   -- 0875
$n$),
(6, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$    SELECT f.flag_id, f.flag_kind, f.status, f.recalled_visit_key, f.recalled_visit_id
      INTO v_rf_id, v_rf_kind, v_rf_status, v_rf_visit, v_rf_prev_visit_id
$o$,
$n$    SELECT f.flag_id, f.flag_kind, f.status, f.recalled_visit_key, f.recalled_visit_id, f.seen_by
      INTO v_rf_id, v_rf_kind, v_rf_status, v_rf_visit, v_rf_prev_visit_id, v_rf_seen
$n$),
(7, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$                                     'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
                                     'return_trigger', 'rider_flag_cleaning')
$o$,
$n$                                     'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
                                     'return_trigger', 'rider_flag_cleaning')
                                   || CASE WHEN v_rf_seen <> 'rider'   -- 0875
                                           THEN jsonb_build_object('flag_seen_by', v_rf_seen) ELSE '{}'::jsonb END
$n$),
(8, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$        v_m := v_m || jsonb_build_object(
          'svc', v_rf_svc, 'must_do', true, 'deferrable', false,
          'est_min', v_rf_min, 'concurrency', 'bay',
          'requires_bay', CASE WHEN v_rf_svc = 'exterior_wash' THEN 'wash_bay' ELSE 'detail' END,
          'carryover_eligible', false,
          'rider_flagged', true,
          'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
          'return_trigger', 'rider_flag_cleaning',
          'why', 'Rider-reported ' || COALESCE(v_rf_kind,'interior')
                 || ' cleanliness issue; vehicle was recalled for this.');
$o$,
$n$        v_m := v_m || (jsonb_build_object(
          'svc', v_rf_svc, 'must_do', true, 'deferrable', false,
          'est_min', v_rf_min, 'concurrency', 'bay',
          'requires_bay', CASE WHEN v_rf_svc = 'exterior_wash' THEN 'wash_bay' ELSE 'detail' END,
          'carryover_eligible', false,
          'rider_flagged', true,
          'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
          'return_trigger', 'rider_flag_cleaning',
          'why', public.ottoq_flag_in_words(v_rf_seen, v_rf_kind) || '; vehicle was recalled for this.')
          || CASE WHEN v_rf_seen <> 'rider'   -- 0875: who saw it
                  THEN jsonb_build_object('flag_seen_by', v_rf_seen) ELSE '{}'::jsonb END);
$n$),
(9, 'ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)',
$o$           v.current_state::text AS vstate
$o$,
$n$           v.current_state::text AS vstate, f.seen_by   -- 0875
$n$),
(10, 'ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)',
$o$      'why', 'Rider-reported ' || COALESCE(v_rec.flag_kind,'interior')
             || ' cleanliness issue. The vehicle was already in the depot when the '
             || 'report matured, so the cleaning was added to this visit rather than '
             || 'triggering a recall.');
$o$,
$n$      'why', public.ottoq_flag_in_words(v_rec.seen_by, v_rec.flag_kind)
             || '. The vehicle was already in the depot when the '
             || 'report matured, so the cleaning was added to this visit rather than '
             || 'triggering a recall.')
      || CASE WHEN v_rec.seen_by <> 'rider'   -- 0875: who saw it
              THEN jsonb_build_object('flag_seen_by', v_rec.seen_by) ELSE '{}'::jsonb END;
$n$),
(11, 'ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)',
$o$                                        'raised_in_depot', true)
$o$,
$n$                                        'raised_in_depot', true)
                                      || CASE WHEN v_rec.seen_by <> 'rider'   -- 0875
                                              THEN jsonb_build_object('flag_seen_by', v_rec.seen_by) ELSE '{}'::jsonb END
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0875_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0875 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0875 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0875_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0875_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0875_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0875 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0875_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'camera_flag_daily_pct';
  v_run uuid; v_depot uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_parked uuid; v_fleet integer; v_riders text; v_atoms jsonb; v_res jsonb; v jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id INTO v_run, v_depot, v_clock, v_car, v_trip
    FROM public.ottoq_sim_runs r
    JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id
    JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running'
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN
    INSERT INTO _0875_selftest VALUES ('{"ran": false, "why": "no finished run with a trip in it"}');
    RETURN;
  END IF;
  SELECT count(*) INTO v_fleet FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.is_active;
  BEGIN
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    -- the start of the run, drawn again: without the camera, then with a mess on every car
    DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
    v := v || jsonb_build_object('off_record', public.ottoq_run_boot_draw(v_run)->'rider_cleaning_flags' ? 'camera');
    SELECT md5(string_agg(f.vehicle_id::text || f.flag_kind || f.raised_at_sim_clock::text || f.why, ',' ORDER BY f.vehicle_id)) INTO v_riders
      FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = v_run AND f.seen_by = 'rider';
    v := v || (SELECT jsonb_build_object('off_riders', count(*) FILTER (WHERE f.seen_by = 'rider'), 'off_camera', count(*) FILTER (WHERE f.seen_by <> 'rider'))
                 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = v_run);
    DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 100, '0875 self-test');
    PERFORM public.ottoq_run_boot_draw(v_run);
    v := v || (SELECT jsonb_build_object('on_riders', count(*) FILTER (WHERE f.seen_by = 'rider'), 'on_camera', count(*) FILTER (WHERE f.seen_by = 'camera' AND f.flag_kind = 'interior'),
                                         'same_riders', md5(string_agg(f.vehicle_id::text || f.flag_kind || f.raised_at_sim_clock::text || f.why, ',' ORDER BY f.vehicle_id) FILTER (WHERE f.seen_by = 'rider')) IS NOT DISTINCT FROM v_riders)
                 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = v_run);
    -- one car out with riders: a rider's report, then the camera's
    DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
    UPDATE public.ottoq_vehicle_wear SET open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE vehicle_id = v_car AND sim_run_id = v_run;
    UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_trip;
    INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, raised_at_sim_clock)
    VALUES (v_run, v_car, v_depot, 'interior', 'pending', '0875 self-test', 'interior_deep_clean', v_clock - interval '1 minute');
    v := v || (SELECT jsonb_build_object('rider_call', q.return_trigger, 'rider_why', q.evidence->>'why', 'rider_seen_by', q.evidence->>'flag_seen_by')
                 FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q);
    UPDATE public.ottoq_rider_cleaning_flags SET seen_by = 'camera' WHERE sim_run_id = v_run AND vehicle_id = v_car;
    v := v || (SELECT jsonb_build_object('camera_call', q.return_trigger, 'camera_why', q.evidence->>'why', 'camera_seen_by', q.evidence->>'flag_seen_by', 'camera_may_wait', q.is_deferrable)
                 FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q);
    v_atoms := ottoq.ottoq_derive_visit_needs(v_car, v_run, v_run, v_clock, v_depot, '{"observer": "0875 self-test"}'::jsonb);
    v := v || jsonb_build_object('on_the_visit', (SELECT jsonb_build_object('must_do', a->'must_do', 'seen_by', a->>'flag_seen_by') FROM jsonb_array_elements(v_atoms) a WHERE a->>'svc' = 'interior_deep_clean'),
                                 'flag_is', (SELECT f.status FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = v_run AND f.vehicle_id = v_car));
    -- one car that is parked
    SELECT x.id INTO v_parked FROM public.vehicles x
     WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.id <> v_car AND x.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot')
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status IN ('active', 'returning'))
     ORDER BY x.id LIMIT 1;
    IF v_parked IS NOT NULL THEN
      INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, raised_at_sim_clock, seen_by)
      VALUES (v_run, v_parked, v_depot, 'interior', 'pending', '0875 self-test', 'interior_deep_clean', v_clock - interval '1 minute', 'camera');
      PERFORM ottoq.ottoq_rider_flag_indepot_sweep(v_run, v_depot, v_clock);
      v := v || jsonb_build_object('parked', (SELECT jsonb_build_object('must_do', a->'must_do', 'seen_by', a->>'flag_seen_by')
                                                FROM public.ottoq_rider_cleaning_flags f JOIN public.ottoq_visit_needs n ON n.visit_id = f.recalled_visit_id
                                               CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                               WHERE f.sim_run_id = v_run AND f.vehicle_id = v_parked AND a->>'svc' = 'interior_deep_clean' AND (a->>'rider_flagged')::boolean));
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'P0875', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0875' THEN
    v_res := SQLERRM::jsonb;
  END;
  IF (v_res->>'off_record')::boolean OR (v_res->>'off_camera')::integer <> 0 OR v_res->>'rider_call' IS DISTINCT FROM 'rider_flag_cleaning' OR v_res->>'rider_seen_by' IS NOT NULL
     OR v_res->>'rider_why' IS DISTINCT FROM 'A ridehail rider reported a interior cleanliness issue. Recalled to depot now rather than at its next natural return.' THEN
    RAISE EXCEPTION '0875 V3: without the camera something is not as before: %', v_res;
  END IF;
  IF NOT (v_res->>'same_riders')::boolean OR (v_res->>'on_riders')::integer + (v_res->>'on_camera')::integer <> v_fleet OR v_res->>'camera_call' IS DISTINCT FROM 'rider_flag_cleaning'
     OR v_res->>'camera_seen_by' IS DISTINCT FROM 'camera' OR (v_res->>'camera_may_wait')::boolean OR v_res->>'camera_why' NOT LIKE 'The cabin camera showed a mess.%'
     OR v_res->'on_the_visit' IS DISTINCT FROM '{"must_do": true, "seen_by": "camera"}'::jsonb OR v_res->>'flag_is' IS DISTINCT FROM 'recalled'
     OR (v_res ? 'parked' AND v_res->'parked' IS DISTINCT FROM '{"must_do": true, "seen_by": "camera"}'::jsonb) THEN
    RAISE EXCEPTION '0875 V3: with the camera the rule does not hold: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags WHERE seen_by <> 'rider' OR why = '0875 self-test') OR EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN
    RAISE EXCEPTION '0875 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0875_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run, 'fleet', v_fleet));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0875_a_mess_the_cabin_camera_sees_calls_the_car_home', false, false,
  '0875: a mess that the cabin camera shows calls the car home at once, like a rider''s report (CLAUDE.md rule 9; Chase, 2026-12-30). The new setting camera_flag_daily_pct is 0, so a run''s start draws what it drew before and no reason changes: no certification is needed. Who sets the rate certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0875_selftest LIMIT 1), 'no result'), now());
COMMIT;

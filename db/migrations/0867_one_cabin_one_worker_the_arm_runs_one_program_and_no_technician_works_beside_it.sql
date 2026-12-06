-- migration-version: 20261206054033
-- migration-name:    0867_one_cabin_one_worker_the_arm_runs_one_program_and_no_technician_works_beside_it
--
-- 0867  **The cleaning arm runs one program at a time in a car's cabin, and no technician works in that cabin while the
--        arm is in it: a tidy that becomes ready during the arm's deep clean rides with the deep clean, a technician's
--        cabin work waits for the arm, and the arm waits for a technician.**
--
-- WHY (G553). 0815 decided that the arm's deep program cleans the whole cabin, so a visit's interior tidy that is ready
--   when the deep clean starts runs with it and ends with it (with_deep_clean, one program, credited to both). Read on
--   2026-12-06 over the twin depot's runs of the last three days (ottoq_visit_needs.atoms, 10 runs):
--   (a) 41 tidies rode with a deep clean so, same start and same end, as 0815 meant.
--   (b) 25 more ran beside the arm's deep program without riding with it: 9 as a second program on the same arm (the
--       0758 branch, its 5.8-minute cycle wholly inside the deep clean) and 16 by a technician (3 to 5 minutes inside).
--       In all 25 the tidy was not ready when the deep clean started and became ready while it ran (14 carry a triage
--       verdict: the triage confirmed them). The starter checks for an arm at work only before it starts a deep clean;
--       its tidy branches and its technician branch never asked.
--   (c) More widely, a technician's cabin work overlapped an arm program on the same car 142 times (82 interior
--       inspections, 24 lost-item pickups, 20 triage checks, 16 tidies): 96 started while the arm was at work, and 46
--       were under way when the arm started. A robot arm and a person do not work in one cabin at once.
--   Nothing is skipped: work waits for the cabin to be free, or is done by the program already in it (rule 9).
--
-- §1 WHAT THIS DOES. public.ottoq_start_concurrent_atoms, eight anchored patches:
--   - reads, before its deep-clean gate, the arm's deep program under way on the car (its end, its post, its cycle),
--     whether any arm program is under way, and whether a technician is at work in the cabin (an in-progress cabin atom
--     with no performed_by: the charger's sensors and the arm each say who they are);
--   - the deep clean does not start while a technician is at work in the cabin;
--   - "the arm is in the cabin this pass": a program under way, the deep clean starting, or a must-do tidy going to the
--     arm by 0758's branch;
--   - a tidy that becomes ready while the arm's deep program is under way rides with it (with_deep_clean, ending when
--     the deep clean ends), exactly as 0815's own branch writes it;
--   - the arm does not start a tidy (0758's branch) while a technician is in the cabin or another program is under way;
--     the tidy waits for the arm;
--   - a technician's cabin work (not the charger's sensors') does not start while the arm is in the cabin;
--   - the arm's routine clean (0764) is not decided while a technician is at work in the cabin; it is decided when the
--     cabin is free.
--   No setting, no dial (10, 12). No ceiling (13). The work and the waits are the car's own; no owner's car moves in any
--   line (14). Service bays are not touched (15).
--
-- §2 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the body (md5 of
--   prosrc). P2 once. V1 each anchor matched once; the function is stored as patched, and with its patches reversed is
--   its snapshot. V2 a probe, rolled back, on the twin depot's newest run marked running, at its last clock: three cars
--   standing on three fast-charger posts with no charge under way (a cabin stop), technicians free:
--     M1 car X, the arm's deep clean under way, a tidy, a lost-item pickup and a software update ready. Before: the tidy
--        and the pickup started by technicians (the defect), the update started. After: the tidy rides with the deep
--        clean (the arm's, with_deep_clean, ending when it ends), the pickup waits, the update started.
--     M2 car Y, its deep clean ready at its stop, a technician's lost-item pickup under way. Before: the deep clean
--        started by the arm beside the technician. After: it waits.
--     M3 car W, its deep clean and a tidy ready at its stop, nothing at work. Before and after: both start, the tidy with
--        the deep clean, ending together (0815 unchanged).
--
-- §3 CLASSIFICATION. forces_recert TRUE: when cabin work starts and ends changes. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 05:40:33 UTC (11:40 PM CT on 2026-12-05), ledger 20261206054033, through apply_migration, on the
--   first send. No run was live. A dry run of the same statements, ending in a raise that rolled everything back, ran
--   first, on run 818f096f's clock. Before the patches: X's tidy and pickup started by technicians beside the arm's deep
--   clean, Y's deep clean started by the arm beside a technician's pickup, W's deep clean and tidy started together.
--   After: X's tidy on the arm with the deep clean (same post, same end), X's pickup waiting, X's update started; Y's
--   deep clean waiting; W unchanged. The ledger's statement has md5 e8fdb521f299270937f5cdb630f1ffad, which is this
--   file from its second line without its last newline. public.ottoq_start_concurrent_atoms: prosrc md5
--   945eb1352d036d62aeabcd34526b0df5 before, e8ceaafbbe193a5a66abac7c6f44a16d after (definition md5
--   a18ecf17fb0903ab11a5a7c5d9e85a9c before, d8857995c015a34087b86d000d262cbd after).
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0867_pre'; DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0867_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0867 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0867 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_start_concurrent_atoms(uuid,timestamptz)'))
     IS DISTINCT FROM '945eb1352d036d62aeabcd34526b0df5' THEN
    RAISE EXCEPTION '0867 P1: public.ottoq_start_concurrent_atoms is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0867_%') THEN
    RAISE EXCEPTION '0867 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0867_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_start_concurrent_atoms(uuid,timestamptz)']) AS f;

CREATE TEMP TABLE _0867_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0867_patch VALUES
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 1,
$o$  v_after_rule boolean := false;   -- 0831: 0827's rule applies to this car on this post
$o$,
$n$  v_after_rule boolean := false;   -- 0831: 0827's rule applies to this car on this post
  -- 0867 (G553): one cabin, one worker. The arm's deep program under way on this car (its end, post and cycle), whether
  -- any arm program is under way, whether a technician is at work in the cabin, and whether the arm is in it this pass
  v_deep_live_ends timestamptz; v_deep_live_stall text; v_deep_live_cycle numeric;
  v_arm_busy boolean := false; v_tech_in_cabin boolean := false; v_arm_now boolean := false;
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 2,
$o$  -- 0815: with cabin_robot_deep_clean on, the post's arm does the visit's interior deep clean as a longer program.
$o$,
$n$  -- 0867 (G553): what is at work in this car's cabin now. A technician's atom carries no performed_by; the charger's
  -- sensors and the arm each say who they are.
  SELECT (d->>'ends_at')::timestamptz, d->>'robot_stall_id', (d->>'robot_cycle_min')::numeric
    INTO v_deep_live_ends, v_deep_live_stall, v_deep_live_cycle
    FROM jsonb_array_elements(v_atoms) d
   WHERE d->>'svc' = 'interior_deep_clean' AND d->>'status' = 'in_progress' AND d->>'performed_by' = 'stall_cabin_robot'
   LIMIT 1;
  v_arm_busy := EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) b
                         WHERE b->>'status' = 'in_progress' AND b->>'performed_by' = 'stall_cabin_robot');
  v_tech_in_cabin := EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) b
                              WHERE b->>'status' = 'in_progress' AND b->>'concurrency' = 'cabin' AND NOT (b ? 'performed_by'));
  -- 0815: with cabin_robot_deep_clean on, the post's arm does the visit's interior deep clean as a longer program.
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 3,
$o$b->>'performed_by' = 'stall_cabin_robot') THEN
    v_deep_cycle :=$o$,
$n$b->>'performed_by' = 'stall_cabin_robot')
     -- 0867 (G553): nor while a technician is at work in the cabin; the deep clean waits for the cabin to be free
     AND NOT v_tech_in_cabin THEN
    v_deep_cycle :=$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 4,
$o$  FOR v_a IN SELECT * FROM jsonb_array_elements(v_atoms) LOOP
$o$,
$n$  -- 0867 (G553): the arm is in the cabin this pass if a program is under way, the deep clean starts, or a must-do tidy
  -- goes to the arm by 0758's branch below; a technician's cabin work then waits for it
  v_arm_now := v_arm_busy OR v_deep
               OR (v_robot AND NOT v_arm_waits AND NOT v_tech_in_cabin
                   AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) t
                                WHERE t->>'svc' = 'interior_tidy' AND COALESCE(t->>'status', 'pending') = 'pending'
                                  AND COALESCE((t->>'must_do')::boolean, false)
                                  AND NOT COALESCE((t->>'confirm_required')::boolean, false)));
  FOR v_a IN SELECT * FROM jsonb_array_elements(v_atoms) LOOP
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 5,
$o$      -- 0830: a car cleaned after its charge (0827) that still charges: its interior tidy waits for the post's arm,
$o$,
$n$      -- 0867 (G553): a tidy that becomes ready while the arm runs its deep program on this car (a triage confirmed it,
      -- or it was raised during the program) rides with that program and ends with it, as 0815's branch below writes
      -- it: the arm runs one program at a time, and no technician enters the cabin while it runs
      ELSIF v_deep_live_ends IS NOT NULL AND v_a->>'svc' = 'interior_tidy' THEN
        v_a := v_a || jsonb_build_object('status', 'in_progress', 'started_at', to_jsonb(p_clock),
                 'ends_at', to_jsonb(GREATEST(v_deep_live_ends, p_clock)), 'performed_by', 'stall_cabin_robot',
                 'robot_stall_id', v_deep_live_stall, 'robot_cycle_min', v_deep_live_cycle, 'with_deep_clean', true);
        v_started := v_started + 1;
      -- 0830: a car cleaned after its charge (0827) that still charges: its interior tidy waits for the post's arm,
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 6,
$o$      ELSIF v_robot AND v_a->>'svc' = 'interior_tidy' AND COALESCE((v_a->>'must_do')::boolean, false) THEN
$o$,
$n$      -- 0867 (G553): the post's arm takes the tidy when the cabin is free: not while a technician is in it, and not as
      -- a second program beside one under way
      ELSIF v_robot AND v_a->>'svc' = 'interior_tidy' AND COALESCE((v_a->>'must_do')::boolean, false)
            AND (v_tech_in_cabin OR v_arm_busy) THEN
        NULL;
      ELSIF v_robot AND v_a->>'svc' = 'interior_tidy' AND COALESCE((v_a->>'must_do')::boolean, false) THEN
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 7,
$o$      ELSIF v_a->>'concurrency' = 'digital' OR v_sensors OR v_free > 0 THEN
$o$,
$n$      -- 0867 (G553): a technician does not work in the cabin while the arm is in it, under way or starting this pass;
      -- the charger's sensors are not a person and still look
      ELSIF v_a->>'concurrency' = 'cabin' AND NOT v_sensors AND v_arm_now THEN
        NULL;
      ELSIF v_a->>'concurrency' = 'digital' OR v_sensors OR v_free > 0 THEN
$n$),
('public.ottoq_start_concurrent_atoms(uuid,timestamptz)', 8,
$o$                          AND d->>'status' IN ('in_progress', 'done')) THEN
$o$,
$n$                          AND d->>'status' IN ('in_progress', 'done'))
       -- 0867 (G553): nor while a technician is at work in the cabin; it is decided when the cabin is free
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) w
                        WHERE w->>'status' = 'in_progress' AND w->>'concurrency' = 'cabin' AND NOT (w ? 'performed_by')) THEN
$n$);

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0867_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_cars uuid[]; v_posts uuid[];
  v_x uuid; v_y uuid; v_w uuid; v_sx uuid; v_sy uuid; v_sw uuid; v_r jsonb := '{}'::jsonb; v_detail text;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot ORDER BY r.started_at DESC LIMIT 1;
  IF COALESCE(public.ottoq_policy_get(v_run, 'stall_cabin_robot', 0), 0) < 1
     OR COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_deep_clean', 0), 0) < 1 THEN
    RAISE EXCEPTION '0867 V2: the arm or its deep program is off at the twin depot; the probe reads nothing';
  END IF;
  IF COALESCE(public.ottoq_depot_staffing_count(c_depot, 'general_tech'), 0) < 3 THEN
    RAISE EXCEPTION '0867 V2: fewer than 3 technicians at the twin depot';
  END IF;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_cars FROM (
    SELECT v.id FROM public.vehicles v
     WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 3) s;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_posts FROM (
    SELECT st.id FROM public.stalls st WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' ORDER BY st.id LIMIT 3) s;
  v_x := v_cars[1]; v_y := v_cars[2]; v_w := v_cars[3]; v_sx := v_posts[1]; v_sy := v_posts[2]; v_sw := v_posts[3];
  IF v_w IS NULL OR v_sw IS NULL THEN RAISE EXCEPTION '0867 V2: not enough cars or posts to probe with'; END IF;
  BEGIN
    UPDATE public.ottoq_visit_needs SET status = 'complete'
     WHERE (vehicle_id = ANY (v_cars) OR sim_run_id = v_run) AND status IN ('open', 'in_progress');
    UPDATE public.vehicles
       SET current_state = 'charge_complete_holding'::vehicle_state,
           current_stall_id = CASE id WHEN v_x THEN v_sx WHEN v_y THEN v_sy ELSE v_sw END,
           robotic_tether_until = NULL, last_state_change = v_clock - interval '5 minutes'
     WHERE id = ANY (v_cars);
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    VALUES
      -- X: the arm's deep clean under way at its stop; a tidy, a lost-item pickup and a software update ready
      (v_x, v_run, c_depot, v_clock - interval '1 hour', v_x::text || ':0867probe', 'C_cabin_stop', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'interior_deep_clean', 'must_do', true, 'deferrable', false, 'est_min', 20,
                            'concurrency', 'bay', 'status', 'in_progress', 'confirm_required', false,
                            'started_at', v_clock - interval '2 minutes', 'ends_at', v_clock + interval '528 seconds',
                            'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_sx, 'robot_cycle_min', 10.8,
                            'deep_program', true, 'cabin_stop_stall_id', v_sx),
         jsonb_build_object('svc', 'interior_tidy', 'must_do', true, 'deferrable', false, 'est_min', 5,
                            'concurrency', 'cabin', 'status', 'pending', 'confirm_required', false),
         jsonb_build_object('svc', 'item_retrieval', 'must_do', true, 'deferrable', false, 'est_min', 4,
                            'concurrency', 'cabin', 'status', 'pending', 'confirm_required', false),
         jsonb_build_object('svc', 'software_update', 'must_do', true, 'deferrable', false, 'est_min', 30,
                            'concurrency', 'digital', 'status', 'pending')),
       'in_progress', 'cabin_post_stop', '{}'::jsonb),
      -- Y: its deep clean ready at its stop; a technician's lost-item pickup under way
      (v_y, v_run, c_depot, v_clock - interval '1 hour', v_y::text || ':0867probe', 'C_cabin_stop', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'interior_deep_clean', 'must_do', true, 'deferrable', false, 'est_min', 20,
                            'concurrency', 'bay', 'status', 'pending', 'confirm_required', false,
                            'cabin_stop_stall_id', v_sy),
         jsonb_build_object('svc', 'item_retrieval', 'must_do', true, 'deferrable', false, 'est_min', 4,
                            'concurrency', 'cabin', 'status', 'in_progress', 'confirm_required', false,
                            'started_at', v_clock - interval '1 minute', 'ends_at', v_clock + interval '3 minutes')),
       'in_progress', 'cabin_post_stop', '{}'::jsonb),
      -- W: its deep clean and a tidy ready at its stop, nothing at work
      (v_w, v_run, c_depot, v_clock - interval '1 hour', v_w::text || ':0867probe', 'C_cabin_stop', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'interior_deep_clean', 'must_do', true, 'deferrable', false, 'est_min', 20,
                            'concurrency', 'bay', 'status', 'pending', 'confirm_required', false,
                            'cabin_stop_stall_id', v_sw),
         jsonb_build_object('svc', 'interior_tidy', 'must_do', true, 'deferrable', false, 'est_min', 5,
                            'concurrency', 'cabin', 'status', 'pending', 'confirm_required', false)),
       'in_progress', 'cabin_post_stop', '{}'::jsonb);

    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);
    PERFORM public.ottoq_start_concurrent_atoms(v_x, v_clock);
    PERFORM public.ottoq_start_concurrent_atoms(v_y, v_clock);
    PERFORM public.ottoq_start_concurrent_atoms(v_w, v_clock);

    v_r := (
      SELECT jsonb_object_agg(l.lbl || '_' || (a->>'svc'), jsonb_build_object(
               'status', COALESCE(a->>'status', 'pending'), 'by', a->>'performed_by',
               'with_deep', COALESCE((a->>'with_deep_clean')::boolean, false),
               'ends_at', a->>'ends_at', 'post', a->>'robot_stall_id'))
        FROM (VALUES ('x', v_x), ('y', v_y), ('w', v_w)) l(lbl, id)
        JOIN public.ottoq_visit_needs n ON n.vehicle_id = l.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
        CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a);
    v_r := v_r || jsonb_build_object('run', v_run, 'clock', v_clock);

    RAISE EXCEPTION USING ERRCODE = 'OQ867', MESSAGE = '0867 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ867' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2a$
DECLARE v_r jsonb := pg_temp._0867_probe();
BEGIN
  -- the defect: technicians start X's tidy and pickup beside the arm's deep clean; the arm starts Y's beside a technician
  IF NOT (v_r #>> '{x_interior_tidy,status}' = 'in_progress' AND v_r #>> '{x_interior_tidy,by}' IS NULL
          AND v_r #>> '{x_item_retrieval,status}' = 'in_progress' AND v_r #>> '{x_item_retrieval,by}' IS NULL
          AND v_r #>> '{x_software_update,status}' = 'in_progress') THEN
    RAISE EXCEPTION '0867 V2a M1: X''s cabin work did not start beside the deep clean as it was: %', v_r;
  END IF;
  IF NOT (v_r #>> '{y_interior_deep_clean,status}' = 'in_progress' AND v_r #>> '{y_interior_deep_clean,by}' = 'stall_cabin_robot') THEN
    RAISE EXCEPTION '0867 V2a M2: Y''s deep clean did not start beside the technician as it was: %', v_r;
  END IF;
  IF NOT (v_r #>> '{w_interior_deep_clean,status}' = 'in_progress' AND v_r #>> '{w_interior_deep_clean,by}' = 'stall_cabin_robot'
          AND v_r #>> '{w_interior_tidy,status}' = 'in_progress' AND (v_r #>> '{w_interior_tidy,with_deep}')::boolean
          AND v_r #>> '{w_interior_tidy,ends_at}' = v_r #>> '{w_interior_deep_clean,ends_at}') THEN
    RAISE EXCEPTION '0867 V2a M3: W''s deep clean and tidy did not start together as 0815 wrote them: %', v_r;
  END IF;
  RAISE NOTICE '0867 V2a (before): %', v_r;
END $v2a$;

DO $patch$
DECLARE f text; p record; v_def text; v_rev text; n int;
BEGIN
  FOR f IN SELECT DISTINCT fn FROM _0867_patch ORDER BY fn LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0867_patch WHERE fn = f ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0867 V1: anchor % in % matches % times, not 1', p.ord, f, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(f)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0867 V1: % is not stored as patched', f;
    END IF;
    v_rev := v_def;
    FOR p IN SELECT * FROM _0867_patch WHERE fn = f ORDER BY ord DESC LOOP
      v_rev := replace(v_rev, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_rev) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0867_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0867 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $v2b$
DECLARE v_r jsonb := pg_temp._0867_probe();
BEGIN
  IF NOT (v_r #>> '{x_interior_tidy,status}' = 'in_progress' AND v_r #>> '{x_interior_tidy,by}' = 'stall_cabin_robot'
          AND (v_r #>> '{x_interior_tidy,with_deep}')::boolean
          AND v_r #>> '{x_interior_tidy,ends_at}' = v_r #>> '{x_interior_deep_clean,ends_at}'
          AND v_r #>> '{x_interior_tidy,post}' = v_r #>> '{x_interior_deep_clean,post}') THEN
    RAISE EXCEPTION '0867 V2b M1: X''s tidy did not ride with the deep clean under way: %', v_r;
  END IF;
  IF NOT (v_r #>> '{x_item_retrieval,status}' = 'pending' AND v_r #>> '{x_software_update,status}' = 'in_progress') THEN
    RAISE EXCEPTION '0867 V2b M1: X''s pickup did not wait for the arm, or its update did not start: %', v_r;
  END IF;
  IF NOT (v_r #>> '{y_interior_deep_clean,status}' = 'pending' AND v_r #>> '{y_item_retrieval,status}' = 'in_progress') THEN
    RAISE EXCEPTION '0867 V2b M2: Y''s deep clean did not wait for the technician: %', v_r;
  END IF;
  IF NOT (v_r #>> '{w_interior_deep_clean,status}' = 'in_progress' AND v_r #>> '{w_interior_deep_clean,by}' = 'stall_cabin_robot'
          AND v_r #>> '{w_interior_tidy,status}' = 'in_progress' AND (v_r #>> '{w_interior_tidy,with_deep}')::boolean
          AND v_r #>> '{w_interior_tidy,ends_at}' = v_r #>> '{w_interior_deep_clean,ends_at}') THEN
    RAISE EXCEPTION '0867 V2b M3: W''s deep clean and tidy no longer start together as 0815 writes them: %', v_r;
  END IF;
  RAISE NOTICE '0867 V2b (after): %', v_r;
END $v2b$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0867_one_cabin_one_worker_the_arm_runs_one_program_and_no_technician_works_beside_it', true, false,
        'One cabin, one worker (G553): in public.ottoq_start_concurrent_atoms a tidy that becomes ready while the arm runs '
        || 'its deep program rides with it (with_deep_clean, as 0815), the arm starts no second program and no program '
        || 'while a technician is in the cabin, and a technician''s cabin work waits while the arm is in it. Before, 25 '
        || 'tidies ran beside a deep clean outside 0815''s rule (9 on the arm, 16 by technicians) and technician cabin '
        || 'work overlapped an arm program 142 times over 10 runs. Pre-image 0867_pre.', now());
COMMIT;

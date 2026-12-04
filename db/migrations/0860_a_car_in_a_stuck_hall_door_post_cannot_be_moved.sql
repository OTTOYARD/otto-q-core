-- migration-version: 20261204080828
-- migration-name:    0860_a_car_in_a_stuck_hall_door_post_cannot_be_moved
--
-- 0860  **A car in a charging-hall post whose door is stuck shut cannot be moved by any mover: not by the dispatcher,
--        not by a seat or a bay, not by a direct write. It leaves when the door is freed.**
--
-- WHY. 0859 held such a car in one place only: public.ottoq_release_expired_tethers does not release its ended demate
--   tether while the door is stuck. But no mover reads the release. Every mover asks public.ottoq_vehicle_is_tethered
--   ("may this car move now"), and that read only robotic_tether_until > now. On the first demo run after 0859 (run
--   0a09b750, 2026-12-04) the car in the stuck post STALL-16 finished its charge (33% to 100%) and its cabin clean, and
--   at sim 12:18:56 twin.ottoq_sim_dispatch_vehicle set it 'deployed' with current_stall_id NULL while the stall still
--   named it as its car, with the door still stuck (it was freed at 12:59:20). The car could not have left. This file
--   puts the hold where the movers ask.
--
-- §1 WHAT THIS DOES. Three functions are patched to their stored pre-images (label 0860_pre). No dial: the hold exists
--   only while a door is stuck, and a door sticks only with 0859's dial hall_door_faults on (1 at the twin depot).
--   (a) public.ottoq_vehicle_is_tethered answers yes for a car whose demate tether has ended while the car is in that
--       tether's post and the post's door is stuck (public.ottoq_hall_door_stuck). Its callers all read it as "this car
--       cannot move now": ottoq.ottoq_plan_dispatch_tick (2), public.ottoq_decide_tick (4, of which 2 are the bay
--       walk-in under bay_walkin_waits_for_the_arm), ottoq.ottoq_activate_due_bay_reservations,
--       public.ottoq_cabin_post_stops and twin.ottoq_arm_refuse_move, which twin.ottoq_sim_advance_service_flow (3),
--       ottoq.ottoq_place_unplaced_vehicles and twin.ottoq_opportunistic_scan ask. "In that post": a car already out
--       with an old tether naming the post is not held. Demate only, as in 0859: a car still being plugged in is in its
--       post and charges there.
--   (b) public.ottoq_arm_interlock_guard, the trigger backstop on vehicles.current_stall_id, refuses the same move for a
--       car that is in the stuck post before the statement (OLD.current_stall_id), with its own message. If the door
--       cannot be read, the move goes through, as it does for every ended tether.
--   (c) twin.ottoq_sim_dispatch_vehicle asks twin.ottoq_arm_refuse_move first, as a third door before 0019 and 0544.
--       A refusal returns NULL (the function's refusal, which every caller already takes from 0019 and 0544) and is
--       recorded as arm.move_refused with mover 'twin_dispatcher'. This also turns a live tether's dispatch, which the
--       backstop used to refuse by raising, into a recorded refusal.
--
-- §2 RULES. 9: nothing here ends, shortens or skips a charge or a service; it keeps a finished car where it physically
--   is. 13 and 14: no ceiling and no order between owners. 12: no test program; the probe below is rolled back.
--
-- §3 WHAT WAS CHECKED BEFORE WRITING IT (2026-12-04). Every writer of vehicles.current_stall_id in public, twin and
--   ottoq: the live movers ask, or move only bay, gate-arch or staging cars, or wrap the move in a handler. The resets
--   that move every car either clear the tether in the same statement (benchmark reset, fleet build-out, tick
--   invariance) or clear every tether at the depot first (public.ottoq_sim_release_depot, called by
--   public.ottoq_sim_stop_and_reset), so a stop with a car held in a stuck post goes through. A run that stops with a
--   door stuck on an empty post leaves that post 'maintenance' and its charger 'Unavailable' until the next run starts:
--   twin.ottoq_sim_seed_fleet, which every run start calls, sets every charger and stall back, and 0859's tick closes
--   the old run's fault as 'run_ended'.
--
-- §4 WHAT IS NOT MODELED. An emergency for a car held in a stuck post (twin.ottoq_sim_vehicle_exception_handler: tow or
--   emergency staging) and an operator's move command (twin.ottoq_sim_confirm_commands) are refused by the backstop
--   until the door is freed, inside their own handlers. That is what the door does to the car; a faster repair for
--   such a car is not modeled. A charger fault with an emergency release during a stuck door is not modeled (0859 §4).
--
-- §5 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the bodies of the
--   three patched functions and of the two it reads (twin.ottoq_arm_refuse_move, public.ottoq_hall_door_stuck). P2 once.
--   V1 every anchor matched once, each function stored as patched, and each patch reversed gives its pre-image.
--   V2 a probe, rolled back, on the twin depot's newest finished run, set running for the probe. A live tether is a
--   hold and none is not. Car B is in post S2 with its demate tether ended a minute ago: before the door sticks it is
--   not held; after, is_tethered is true, the ask-first refuses a move out but not a move into S2, the dispatcher
--   returns NULL and leaves B in S2 with one arm.move_refused (mover twin_dispatcher) and no departure refusal, and a
--   direct write of current_stall_id raises the door's message. Car C, out with an ended tether naming S2, is not held
--   (false, not NULL: the first dry run returned NULL here, which every caller's NOT would have read as held) and can
--   be seated at a staging stall. The tick 31 minutes on frees the door; B is not held before the release runs,
--   and the release frees its tether.
--
-- §6 CLASSIFICATION. forces_recert TRUE: at the twin depot the dispatcher and every mover now hold a car in a stuck
--   post, and a live tether's dispatch is a recorded refusal instead of a raise, so a canon there would differ.
--   forces_dial_restart FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-04 at 08:08:28 UTC (2:08 AM CT), ledger 20261204080828, through apply_migration, on the first send,
--   with no run live anywhere. The ledger holds this whole file byte for byte as committed before this note and the
--   version line, without its final newline (md5 4c2dc45525dced006e5cde2dce0619fb). Two dry runs came first, rolled
--   back: the first returned NULL for car C, so is_tethered is now total (§5). V1 passed for all three patched functions.
--   V2 on the twin depot's newest finished run, rolled back, with NASH-DCFC-STALL-02 as post S2: a live tether held and
--   no tether did not; car B was not held before the stick and was held after (ask out true, ask into S2 false); the
--   dispatcher returned NULL, B stayed in S2 in the same state, with 1 arm.move_refused by twin_dispatcher, 0 departure
--   refusals and 0 dispatch rows; a direct write raised "arm interlock: vehicle ... is in stall ..., whose
--   charging-hall door is stuck shut ... It leaves when the door is freed."; car C, out with an ended tether naming S2,
--   was not held (false) and was seated at a staging stall; the tick 31 minutes on cleared 1 door, B was not held after
--   it, and the release then freed B's tether. The probe left nothing behind. Pre-image 0860_pre (3 functions).
--
-- CHECKED ON A DEMO RUN (run ab630894, busy_day at 8x, started 2026-12-04 08:11:35 UTC, stopped 08:23:04 UTC). The door
--   of NASH-DCFC-STALL-01 was stuck by the scenario injector at sim 11:54:13 with car 5fe5fe42 inside at 94%. Its charge
--   ran to 100% (12:03:07) and its demate tether ended at 12:03:32. From then until the repair (12:24:13, depot_tech)
--   the car was held in the post, with the stall naming it: 0 dispatches, 0 arm.move_refused and 0 interlock errors, so
--   no mover tried to take it. After the repair its tether was released and it went to staging NASH-STG-S019 (it still
--   owed an exterior wash and a readiness check), and car 4b179b26 was seated in STALL-01 at 12:24:44. On the same run an
--   empty-post stick (STALL-18, sim 12:30:47) found a different gap, fixed by 0861.
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0860_pre'; DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0860_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
DECLARE r record;
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0860 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0860 P0: a run is live at the twin depot; apply between runs';
  END IF;
  FOR r IN SELECT * FROM (VALUES
      ('public.ottoq_vehicle_is_tethered(uuid,timestamptz)',          '306c42afd9c974881402fdfc579ecf15'),
      ('public.ottoq_arm_interlock_guard()',                          'ac1e1c702521e4b2e0708ebef513071c'),
      ('twin.ottoq_sim_dispatch_vehicle(uuid,uuid,timestamptz)',      '23918b6b191aa4efbf0551f5d2ce0ebd'),
      ('twin.ottoq_arm_refuse_move(uuid,text,uuid,uuid,timestamptz)', '2ad95957c653b3a1ca8524d60e245a0e'),
      ('public.ottoq_hall_door_stuck(uuid)',                          NULL)
    ) AS t(fn, src_md5)
  LOOP
    IF to_regprocedure(r.fn) IS NULL THEN RAISE EXCEPTION '0860 P1: % does not exist', r.fn; END IF;
    IF r.src_md5 IS NOT NULL
       AND (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(r.fn)) IS DISTINCT FROM r.src_md5 THEN
      RAISE EXCEPTION '0860 P1: % is not the body this file was written against', r.fn;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0860_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_schema_snapshots WHERE label = '0860_pre') THEN
    RAISE EXCEPTION '0860 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0860_pre', 'function', n.nspname, p.proname, pg_get_functiondef(p.oid), md5(pg_get_functiondef(p.oid))
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE p.oid IN (to_regprocedure('public.ottoq_vehicle_is_tethered(uuid,timestamptz)'),
                 to_regprocedure('public.ottoq_arm_interlock_guard()'),
                 to_regprocedure('twin.ottoq_sim_dispatch_vehicle(uuid,uuid,timestamptz)'));

-- ──────────────────────────────────────────────────────────────────────────────────────── the patches
CREATE TEMP TABLE _0860_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0860_patch VALUES
-- (a) the movers' question
('public.ottoq_vehicle_is_tethered(uuid,timestamptz)', 1,
 $o$  v_until timestamptz;
  v_now   timestamptz;
$o$,
 $n$  v_until timestamptz;
  v_now   timestamptz;
  v_dir   text;   -- 0860
  v_stall uuid;   -- 0860
  v_cur   uuid;   -- 0860
$n$),
('public.ottoq_vehicle_is_tethered(uuid,timestamptz)', 2,
 $o$  SELECT robotic_tether_until INTO v_until
    FROM public.vehicles WHERE id = p_vehicle_id;

  IF v_until IS NULL THEN RETURN false; END IF;
  RETURN v_until > v_now;
$o$,
 $n$  SELECT robotic_tether_until, robotic_tether_direction, robotic_tether_stall_id, current_stall_id
    INTO v_until, v_dir, v_stall, v_cur
    FROM public.vehicles WHERE id = p_vehicle_id;

  IF v_until IS NULL THEN RETURN false; END IF;
  IF v_until > v_now THEN RETURN true; END IF;
  -- 0860: an ended demate tether still holds a car that is in that tether's post while the post's charging-hall door
  -- is stuck shut (0859). The car has finished and waits inside until the door is freed; public.ottoq_hall_doors_tick
  -- frees the door and public.ottoq_release_expired_tethers then frees the tether. A car already out with an old
  -- tether naming the post is not held. Never NULL: every caller writes NOT ottoq_vehicle_is_tethered(...), and NOT
  -- NULL would hold a car that is out (current_stall_id NULL) as if it were held.
  RETURN COALESCE(COALESCE(v_dir, 'demate') = 'demate' AND v_cur = v_stall AND public.ottoq_hall_door_stuck(v_stall),
                  false);
$n$),
-- (b) the trigger backstop
('public.ottoq_arm_interlock_guard()', 1,
 $o$DECLARE v_clock timestamptz;
$o$,
 $n$DECLARE v_clock timestamptz; v_door boolean;   -- 0860: v_door
$n$),
('public.ottoq_arm_interlock_guard()', 2,
 $o$  IF NEW.robotic_tether_until <= v_clock THEN RETURN NEW; END IF;   -- expired
$o$,
 $n$  -- 0860: an ended demate tether still holds a car that was in that tether's post before this statement while the
  -- post's charging-hall door is stuck shut (0859). If the door cannot be read, the move goes through, as it does for
  -- every ended tether. The trigger fires only when current_stall_id changes, so the car is leaving the post.
  IF NEW.robotic_tether_until <= v_clock THEN
    BEGIN
      v_door := COALESCE(NEW.robotic_tether_direction, 'demate') = 'demate'
                AND OLD.current_stall_id = NEW.robotic_tether_stall_id
                AND public.ottoq_hall_door_stuck(NEW.robotic_tether_stall_id);
    EXCEPTION WHEN OTHERS THEN v_door := false;
    END;
    IF NOT COALESCE(v_door, false) THEN RETURN NEW; END IF;   -- expired
    RAISE EXCEPTION
      'arm interlock: vehicle % is in stall %, whose charging-hall door is stuck shut (sim %) — refusing to move it to %. It leaves when the door is freed.',
      NEW.id, NEW.robotic_tether_stall_id, v_clock, COALESCE(NEW.current_stall_id::text, 'nowhere');
  END IF;
$n$),
-- (c) the dispatcher: the third door
('twin.ottoq_sim_dispatch_vehicle(uuid,uuid,timestamptz)', 1,
 $o$  -- ═══════════════════ 0019: THE DOOR, NOT JUST THE QUEUE ═══════════════════
$o$,
 $n$  -- ═══════════════ 0860: A CAR THAT CANNOT GET OUT OF ITS POST IS NOT SENT OUT ═══════════════
  -- The arm holds it, or its post's charging-hall door is stuck shut (0859). Asked here, where the dispatch row is
  -- written, so that a caller that does not ask also leaves the car where it is. Before 0860 the trigger backstop
  -- refused a live tether by raising, and an ended tether in a stuck post was not refused at all (run 0a09b750: a car
  -- left a stuck post at sim 12:18:56 with the stall still naming it). The refusal is recorded as arm.move_refused
  -- (mover 'twin_dispatcher'), and the next tick asks again.
  IF twin.ottoq_arm_refuse_move(p_vehicle_id, 'twin_dispatcher', NULL, p_sim_run_id, p_sim_clock_now) THEN
    RETURN NULL;
  END IF;

  -- ═══════════════════ 0019: THE DOOR, NOT JUST THE QUEUE ═══════════════════
$n$);

DO $patch$
DECLARE p record; v_fn text; v_def text; v_back text; n int; c_fn regprocedure;
BEGIN
  FOR v_fn IN SELECT DISTINCT t.fn FROM _0860_patch t ORDER BY 1 LOOP
    c_fn := v_fn::regprocedure;
    v_def := pg_get_functiondef(c_fn);
    FOR p IN SELECT * FROM _0860_patch t WHERE t.fn = v_fn ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0860 V1: % anchor % matches % times, not 1', v_fn, p.ord, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(c_fn) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0860 V1: % is not stored as patched', v_fn;
    END IF;
    v_back := v_def;
    FOR p IN SELECT * FROM _0860_patch t WHERE t.fn = v_fn ORDER BY ord DESC LOOP
      v_back := replace(v_back, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_back) IS DISTINCT FROM
       (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s
         WHERE s.label = '0860_pre' AND s.object_name = (SELECT pr.proname FROM pg_proc pr WHERE pr.oid = c_fn)
         ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0860 V1: % with the patch reversed is not the pre-image', v_fn;
    END IF;
  END LOOP;
END $patch$;

-- ──────────────────────────────────────────────────────── V2: the probe. It raises to roll its writes back.
CREATE FUNCTION pg_temp._0860_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_r jsonb := '{}'::jsonb; v_detail text; x jsonb; t jsonb; v_msg text;
  s2 uuid; ch2 uuid; s3 uuid; cb uuid; cc uuid; cd uuid; v_state text; v_d uuid;
  v_ref0 bigint; v_unf0 bigint; v_dsp0 bigint; v_faults0 bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0860 V2: a run is live somewhere; the interlock reads the newest running run''s clock';
  END IF;
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock FROM public.ottoq_sim_runs r
   WHERE r.depot_id = c_depot AND r.status <> 'running' AND r.sim_clock_current IS NOT NULL
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0860 V2: no finished run at the twin depot to probe with'; END IF;
  SELECT st.id, st.ocpp_charger_id INTO s2, ch2 FROM public.stalls st
   WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' AND st.ocpp_charger_id IS NOT NULL ORDER BY st.stall_code OFFSET 1 LIMIT 1;
  SELECT st.id INTO s3 FROM public.stalls st
   WHERE st.depot_id = c_depot AND st.stall_type::text = 'staging' AND st.current_vehicle_id IS NULL ORDER BY st.stall_code LIMIT 1;
  WITH c AS (SELECT v.id FROM public.vehicles v
              WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.current_stall_id IS NULL
                AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress'))
              ORDER BY v.id LIMIT 3)
  SELECT (array_agg(id))[1], (array_agg(id))[2], (array_agg(id))[3] INTO cb, cc, cd FROM c;
  IF s2 IS NULL OR s3 IS NULL OR cd IS NULL THEN RAISE EXCEPTION '0860 V2: not enough posts, stalls or cars to probe with'; END IF;
  SELECT count(*) INTO v_faults0 FROM public.ottoq_hall_door_faults;
  BEGIN
    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('run', v_run, 'hall_door_faults', 1, '0860 probe', now()),
           ('run', v_run, 'hall_door_stuck_per_1000_door_h', 0, '0860 probe', now());

    -- a live tether is a hold, and no tether is none
    UPDATE public.vehicles SET robotic_tether_until = v_clock + interval '5 minutes', robotic_tether_direction = 'mate'
     WHERE id = cd;
    v_r := v_r || jsonb_build_object('live_tether', public.ottoq_vehicle_is_tethered(cd, v_clock));
    UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_direction = NULL WHERE id = cd;
    v_r := v_r || jsonb_build_object('no_tether', public.ottoq_vehicle_is_tethered(cd, v_clock));

    -- the world: S2 with car B inside, its charge over and its demate tether ended a minute ago
    UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL,
                               robotic_tether_phase = NULL
     WHERE robotic_tether_stall_id = s2;
    UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = GREATEST(v_clock, booked_at_sim), release_reason = 'run_stopped'
     WHERE sim_run_id = v_run AND stall_id = s2 AND state IN ('held','active')
       AND during && tstzrange(v_clock - interval '1 day', v_clock + interval '1 day', '[)');
    UPDATE public.ottoq_ocpp_chargers SET station_state = 'Available' WHERE charger_id = ch2;
    UPDATE public.stalls SET current_vehicle_id = cb, reserved_by = cb, status = 'occupied' WHERE id = s2;
    UPDATE public.vehicles SET current_stall_id = s2, robotic_tether_stall_id = s2, robotic_tether_direction = 'demate',
                               robotic_tether_until = v_clock - interval '1 minute'
     WHERE id = cb;
    SELECT current_state::text INTO v_state FROM public.vehicles WHERE id = cb;
    v_r := v_r || jsonb_build_object('b_before_stick', public.ottoq_vehicle_is_tethered(cb, v_clock));

    -- the door sticks with B inside
    x := public.ottoq_hall_door_stick(v_run, s2, 30, 'scenario', v_clock);
    SELECT count(*) INTO v_ref0 FROM public.ottoq_events
     WHERE sim_run_id = v_run AND event_type = 'arm.move_refused' AND entity_id = cb AND payload ->> 'mover' = 'twin_dispatcher';
    SELECT count(*) INTO v_unf0 FROM public.ottoq_events
     WHERE sim_run_id = v_run AND event_type = 'twin.dispatch_refused_unfinished' AND entity_id = cb;
    SELECT count(*) INTO v_dsp0 FROM public.ottoq_vehicle_dispatches WHERE vehicle_id = cb AND sim_run_id = v_run;
    v_r := v_r || jsonb_build_object('stick', x,
      'b_held', public.ottoq_vehicle_is_tethered(cb, v_clock),
      'ask_out', twin.ottoq_arm_refuse_move(cb, '0860 probe', NULL, v_run, v_clock),
      'ask_into_post', twin.ottoq_arm_refuse_move(cb, '0860 probe', s2, v_run, v_clock));
    v_d := twin.ottoq_sim_dispatch_vehicle(cb, v_run, v_clock);
    v_r := v_r || jsonb_build_object('dispatch', v_d,
      'b_still_in', (SELECT v.current_stall_id = s2 AND st.current_vehicle_id = cb AND v.current_state::text = v_state
                       FROM public.vehicles v, public.stalls st WHERE v.id = cb AND st.id = s2),
      'refused_events', (SELECT count(*) FROM public.ottoq_events
                          WHERE sim_run_id = v_run AND event_type = 'arm.move_refused' AND entity_id = cb
                            AND payload ->> 'mover' = 'twin_dispatcher') - v_ref0,
      'unfinished_events', (SELECT count(*) FROM public.ottoq_events
                             WHERE sim_run_id = v_run AND event_type = 'twin.dispatch_refused_unfinished' AND entity_id = cb) - v_unf0,
      'dispatch_rows', (SELECT count(*) FROM public.ottoq_vehicle_dispatches WHERE vehicle_id = cb AND sim_run_id = v_run) - v_dsp0);
    BEGIN
      UPDATE public.vehicles SET current_stall_id = NULL WHERE id = cb;
      v_msg := 'moved';
    EXCEPTION WHEN OTHERS THEN v_msg := SQLERRM;
    END;
    v_r := v_r || jsonb_build_object('direct_write', v_msg);

    -- car C is out, with an ended demate tether that names S2: not held, and seated elsewhere
    UPDATE public.vehicles SET robotic_tether_stall_id = s2, robotic_tether_direction = 'demate',
                               robotic_tether_until = v_clock - interval '2 minutes'
     WHERE id = cc;
    v_r := v_r || jsonb_build_object('c_held', public.ottoq_vehicle_is_tethered(cc, v_clock));
    BEGIN
      UPDATE public.vehicles SET current_stall_id = s3 WHERE id = cc;
      v_msg := 'seated';
    EXCEPTION WHEN OTHERS THEN v_msg := SQLERRM;
    END;
    v_r := v_r || jsonb_build_object('c_seat', v_msg);

    -- 31 minutes on: the tick frees the door, then the release frees the tether
    t := public.ottoq_hall_doors_tick(v_run, v_clock, v_clock + interval '31 minutes');
    v_r := v_r || jsonb_build_object('tick', t,
      'b_after_door', public.ottoq_vehicle_is_tethered(cb, v_clock + interval '31 minutes'));
    PERFORM public.ottoq_release_expired_tethers(v_clock + interval '31 minutes');
    v_r := v_r || jsonb_build_object(
      'b_released', (SELECT robotic_tether_until IS NULL FROM public.vehicles WHERE id = cb),
      'b_after_release', public.ottoq_vehicle_is_tethered(cb, v_clock + interval '31 minutes'));
    RAISE EXCEPTION USING ERRCODE = 'OQ860', MESSAGE = '0860 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ860' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb || jsonb_build_object('faults_before', v_faults0);
  END;
END $f$;

CREATE TEMP TABLE _0860_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE v_r jsonb := pg_temp._0860_probe();
BEGIN
  IF (v_r ->> 'live_tether')::boolean IS DISTINCT FROM true OR (v_r ->> 'no_tether')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION '0860 V2: a live tether is not a hold, or no tether is one: %', v_r;
  END IF;
  IF (v_r ->> 'b_before_stick')::boolean IS DISTINCT FROM false OR (v_r #>> '{stick,ok}')::boolean IS DISTINCT FROM true
     OR (v_r #>> '{stick,made_unavailable}')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION '0860 V2: car B was held before the door stuck, or the stick did not work as 0859 says: %', v_r;
  END IF;
  IF (v_r ->> 'b_held')::boolean IS DISTINCT FROM true OR (v_r ->> 'ask_out')::boolean IS DISTINCT FROM true
     OR (v_r ->> 'ask_into_post')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION '0860 V2: a car in a stuck post is not held for the movers: %', v_r;
  END IF;
  IF jsonb_typeof(v_r -> 'dispatch') IS DISTINCT FROM 'null' OR (v_r ->> 'b_still_in')::boolean IS DISTINCT FROM true
     OR (v_r ->> 'refused_events')::int IS DISTINCT FROM 1 OR (v_r ->> 'unfinished_events')::int IS DISTINCT FROM 0
     OR (v_r ->> 'dispatch_rows')::int IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION '0860 V2: the dispatcher sent a car out of a stuck post, or refused it for the wrong reason: %', v_r;
  END IF;
  IF COALESCE(v_r ->> 'direct_write', '') NOT LIKE 'arm interlock:%stuck shut%' THEN
    RAISE EXCEPTION '0860 V2: a direct write moved a car out of a stuck post: %', v_r;
  END IF;
  IF (v_r ->> 'c_held')::boolean IS DISTINCT FROM false OR v_r ->> 'c_seat' IS DISTINCT FROM 'seated' THEN
    RAISE EXCEPTION '0860 V2: a car already out was held by an old tether naming a stuck post: %', v_r;
  END IF;
  IF (v_r #>> '{tick,cleared}')::int IS DISTINCT FROM 1 OR (v_r ->> 'b_after_door')::boolean IS DISTINCT FROM false
     OR (v_r ->> 'b_released')::boolean IS DISTINCT FROM true OR (v_r ->> 'b_after_release')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION '0860 V2: the repair did not let car B go: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0860 probe')
     OR (SELECT count(*) FROM public.ottoq_hall_door_faults) IS DISTINCT FROM (v_r ->> 'faults_before')::bigint
     OR EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0860 V2: the probe left something behind';
  END IF;
  INSERT INTO _0860_probe_result VALUES (v_r);
  RAISE NOTICE '0860 V2: %', v_r;
END $v2$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0860_a_car_in_a_stuck_hall_door_post_cannot_be_moved', true, false,
        'A car in a charging-hall post whose door is stuck shut (0859) is held for every mover: '
        || 'public.ottoq_vehicle_is_tethered answers yes for its ended demate tether while it is in that post, the '
        || 'trigger backstop refuses the move, and twin.ottoq_sim_dispatch_vehicle asks twin.ottoq_arm_refuse_move first '
        || '(a third door before 0019 and 0544). Found on demo run 0a09b750, where the dispatcher sent such a car out. '
        || 'Pre-image 0860_pre. V2 probe at apply (rolled back): '
        || COALESCE((SELECT result::text FROM _0860_probe_result LIMIT 1), 'no result'), now());
COMMIT;

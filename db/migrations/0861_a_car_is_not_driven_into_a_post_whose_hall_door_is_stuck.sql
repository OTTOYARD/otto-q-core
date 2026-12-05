-- migration-version: 20261204082718
-- migration-name:    0861_a_car_is_not_driven_into_a_post_whose_hall_door_is_stuck
--
-- 0861  **A command sent before a charging-hall door stuck shut does not drive its car into that post. The confirm
--        step refuses it, and the car is planned again.**
--
-- WHY. 0859 keeps a stuck post out of every plan made after the door sticks: the candidate source and the calendar
--   offer it to no one, its charger goes 'Unavailable', and a car reserved to it is sent elsewhere. A command already
--   issued into the post was not retracted. On demo run ab630894 (2026-12-04), at sim 12:30:47 the decide tick issued
--   begin_charge for car 229f655b into NASH-DCFC-STALL-18, and in the same sim second the door was stuck on the empty
--   post by the scenario injector. The stick released the post's reservation, and the post took the car's replan to
--   a temporary stall, as 0859 says. At the next tick (12:31:32) twin.ottoq_sim_confirm_commands executed the old
--   command: its stall check asks only "is another car in it, or reserved to it", and the stick had just cleared the
--   reservation, so the check passed. The car was put in the stuck post (stall 'maintenance' to 'occupied', which SM.003
--   flagged and, being advisory there, did not stop), and HW.002 refused its charge every tick for the 29 minutes until
--   the door was freed (13:00:47). Then the charger came back, the charge started a tick later and ran to target. No
--   charge was cut, but the car stood in a post it could not have entered, for half an hour, instead of in the charge
--   line. The twin's own draw cannot hit this (the tick confirms commands before it draws doors); a door stuck between
--   ticks can: the scenario injector, and in production an operator's report.
--
-- §1 WHAT THIS DOES. One function is patched to its stored pre-image (label 0861_pre). No dial: the refusal exists only
--   while a door is stuck, and a door sticks only with 0859's dial hall_door_faults on (1 at the twin depot).
--   twin.ottoq_sim_confirm_commands, the one place every stall-bearing command is checked before the twin moves a car,
--   adds to its stall check: not a post whose hall door is stuck (public.ottoq_hall_door_stuck), unless the car is
--   already in it. A command refused for that reason is recorded with reason_code 'resource_faulted' (a code the schema
--   already has) and refusal_reason 'hall_door_stuck', in the engine's row and, for a handed directive (0654), in the
--   twin's log. Every other refusal keeps its old code and reason. The car stays where it is; the next decide tick
--   plans it again from the candidates, which do not offer the stuck post.
--
-- §2 RULES. 9: nothing here ends, shortens or skips a charge or a service; the car keeps every need and is queued for a
--   post it can enter. 13 and 14: no ceiling and no order between owners. 12: no test program; the probe below is
--   rolled back.
--
-- §3 WHAT WAS CHECKED BEFORE WRITING IT (2026-12-04). The command's path on run ab630894 event by event (the begin_charge
--   row, the stick's events, the seat at 12:31:32, the HW.002 refusals, hall_door.cleared with stall_back false and
--   charger_back true, the arm's mate at 13:02:07). In the demo tick (public.ottoq_sim_advance_tick_world) and the cron
--   tick (twin.ottoq_world_advance) the confirm step runs before the doors tick, so a door the twin draws sticks after
--   the tick's commands are confirmed. A refused command is already the decide path's ordinary case (target_occupied,
--   superseded); nothing waits on a begin_charge being executed.
--
-- §4 WHAT IS NOT BUILT. The stick does not retract the command itself; the refusal comes at the next confirm, one tick
--   later. In production the car would find the door shut and be turned away at it; how a real vehicle reports that is
--   not modeled.
--
-- §5 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the body of the
--   patched function and of public.ottoq_hall_door_stuck. P2 once. V1 every anchor matched once, the function stored as
--   patched, and the patch reversed gives its pre-image. V2 a probe, rolled back, on the twin depot's newest finished
--   run, set running for the probe, with that run's other issued commands set aside: post A, empty, has its door stuck;
--   post B is free; post C has its door stuck with car Z inside. begin_charge for car X into A is refused
--   ('resource_faulted', 'hall_door_stuck') and X is not in A, which stays 'maintenance' with no car; begin_charge for
--   car Y into B is executed and Y is in B; begin_charge for car Z into C is executed and Z is still in C.
--
-- §6 CLASSIFICATION. forces_recert TRUE: at the twin depot a command into a stuck post is now refused, so a canon there
--   would differ. forces_dial_restart FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-04 at 08:27:18 UTC (2:27 AM CT), ledger 20261204082718, through apply_migration, on the first send,
--   with no run live anywhere (demo run ab630894 was stopped at 08:23:04 UTC). The ledger holds this whole file byte for
--   byte as committed before this note and the version line, without its final newline (md5
--   26832557c0b1af7eb8abe6bafd43e7a9). One dry run came first, rolled back, and passed. V1 passed. V2 on the twin
--   depot's newest finished run, rolled back: post A (NASH-DCFC-STALL-01) stuck empty, made 'maintenance' and
--   'Unavailable'; post C (NASH-DCFC-STALL-03) stuck with car Z inside, left as it was. begin_charge into A was refused
--   (resource_faulted, hall_door_stuck), the car was not in A, and A stayed 'maintenance' with no car; begin_charge into
--   the free post B was executed and its car was in B; begin_charge for Z into C was executed and Z was still in C. The
--   probe left nothing behind. Pre-image 0861_pre (1 function); the patched body's prosrc md5 is
--   86e27c5b5a70c20e4b6b53793ec22808.
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0861_pre'; DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0861_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
DECLARE r record;
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0861 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0861 P0: a run is live at the twin depot; apply between runs';
  END IF;
  FOR r IN SELECT * FROM (VALUES
      ('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 'f0b580e47658a7f51a62663095e07157'),
      ('public.ottoq_hall_door_stuck(uuid)',                '1e009c860d7dd80f8424989e5b732036')
    ) AS t(fn, src_md5)
  LOOP
    IF to_regprocedure(r.fn) IS NULL THEN RAISE EXCEPTION '0861 P1: % does not exist', r.fn; END IF;
    IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(r.fn)) IS DISTINCT FROM r.src_md5 THEN
      RAISE EXCEPTION '0861 P1: % is not the body this file was written against', r.fn;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0861_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_schema_snapshots WHERE label = '0861_pre') THEN
    RAISE EXCEPTION '0861 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0861_pre', 'function', n.nspname, p.proname, pg_get_functiondef(p.oid), md5(pg_get_functiondef(p.oid))
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE p.oid = to_regprocedure('twin.ottoq_sim_confirm_commands(uuid,timestamptz)');

-- ──────────────────────────────────────────────────────────────────────────────────────── the patches
CREATE TEMP TABLE _0861_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0861_patch VALUES
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 1,
 $o$  v_bay_end   timestamptz;$o$,
 $n$  v_door      boolean;      -- 0861: the command's post has its charging-hall door stuck shut
  v_bay_end   timestamptz;$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 2,
 $o$    v_stall_ok := true;
    v_vehicle_ok := true;$o$,
 $n$    v_stall_ok := true;
    v_vehicle_ok := true;
    v_door := false;   -- 0861$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 3,
 $o$               OR s.reservation_expires_at <= v_now)
      ) INTO v_stall_ok;$o$,
 $n$               OR s.reservation_expires_at <= v_now)
          -- 0861: nor a charging-hall post whose door is stuck shut (0859), for any car but the one already in it. A
          -- command issued before the door stuck is refused here, and the next decide tick plans the car again.
          AND (s.current_vehicle_id IS NOT DISTINCT FROM v_rec.vehicle_id
               OR NOT COALESCE(public.ottoq_hall_door_stuck(s.id), false))
      ) INTO v_stall_ok;
      v_door := NOT v_stall_ok
                AND COALESCE(public.ottoq_hall_door_stuck((v_rec.payload->>'stall_id')::uuid), false);   -- 0861$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 4,
 $o$CASE WHEN NOT v_stall_ok THEN 'target_occupied'$o$,
 $n$CASE WHEN NOT v_stall_ok AND v_door THEN 'resource_faulted' WHEN NOT v_stall_ok THEN 'target_occupied'$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 5,
 $o$CASE WHEN NOT v_stall_ok THEN 'stall_unavailable'$o$,
 $n$CASE WHEN NOT v_stall_ok AND v_door THEN 'hall_door_stuck' WHEN NOT v_stall_ok THEN 'stall_unavailable'$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 6,
 $o$             reason_code = CASE
               WHEN NOT v_stall_ok THEN 'target_occupied'$o$,
 $n$             reason_code = CASE
               WHEN NOT v_stall_ok AND v_door THEN 'resource_faulted'   -- 0861
               WHEN NOT v_stall_ok THEN 'target_occupied'$n$),
('twin.ottoq_sim_confirm_commands(uuid,timestamptz)', 7,
 $o$               'refusal_reason', CASE
                 WHEN NOT v_stall_ok THEN 'stall_unavailable'$o$,
 $n$               'refusal_reason', CASE
                 WHEN NOT v_stall_ok AND v_door THEN 'hall_door_stuck'   -- 0861
                 WHEN NOT v_stall_ok THEN 'stall_unavailable'$n$);

DO $patch$
DECLARE p record; v_fn text; v_def text; v_back text; n int; c_fn regprocedure;
BEGIN
  FOR v_fn IN SELECT DISTINCT t.fn FROM _0861_patch t ORDER BY 1 LOOP
    c_fn := v_fn::regprocedure;
    v_def := pg_get_functiondef(c_fn);
    FOR p IN SELECT * FROM _0861_patch t WHERE t.fn = v_fn ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0861 V1: % anchor % matches % times, not 1', v_fn, p.ord, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(c_fn) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0861 V1: % is not stored as patched', v_fn;
    END IF;
    v_back := v_def;
    FOR p IN SELECT * FROM _0861_patch t WHERE t.fn = v_fn ORDER BY ord DESC LOOP
      v_back := replace(v_back, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_back) IS DISTINCT FROM
       (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s
         WHERE s.label = '0861_pre' AND s.object_name = (SELECT pr.proname FROM pg_proc pr WHERE pr.oid = c_fn)
         ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0861 V1: % with the patch reversed is not the pre-image', v_fn;
    END IF;
  END LOOP;
END $patch$;

-- ──────────────────────────────────────────────────────── V2: the probe. It raises to roll its writes back.
CREATE FUNCTION pg_temp._0861_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_r jsonb := '{}'::jsonb; v_detail text; x jsonb; v_faults0 bigint;
  sa uuid; sb uuid; sc uuid; cx uuid; cy uuid; cz uuid; kx uuid; ky uuid; kz uuid;
BEGIN
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0861 V2: a run is live somewhere; the probe sets a finished run running';
  END IF;
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock FROM public.ottoq_sim_runs r
   WHERE r.depot_id = c_depot AND r.status <> 'running' AND r.sim_clock_current IS NOT NULL
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0861 V2: no finished run at the twin depot to probe with'; END IF;
  WITH p AS (SELECT st.id FROM public.stalls st
              WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' AND st.ocpp_charger_id IS NOT NULL
                AND st.current_vehicle_id IS NULL AND st.reserved_by IS NULL AND st.status::text = 'available'
              ORDER BY st.stall_code LIMIT 3)
  SELECT (array_agg(id))[1], (array_agg(id))[2], (array_agg(id))[3] INTO sa, sb, sc FROM p;
  WITH c AS (SELECT v.id FROM public.vehicles v
              WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.current_stall_id IS NULL
                AND v.robotic_tether_until IS NULL
                AND v.current_state::text NOT IN ('deployed','en_route_to_depot','completed','dead')
              ORDER BY v.id LIMIT 3)
  SELECT (array_agg(id))[1], (array_agg(id))[2], (array_agg(id))[3] INTO cx, cy, cz FROM c;
  IF sc IS NULL OR cz IS NULL THEN RAISE EXCEPTION '0861 V2: not enough free posts or cars to probe with'; END IF;
  SELECT count(*) INTO v_faults0 FROM public.ottoq_hall_door_faults;
  BEGIN
    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('run', v_run, 'hall_door_faults', 1, '0861 probe', now()),
           ('run', v_run, 'hall_door_stuck_per_1000_door_h', 0, '0861 probe', now());
    -- the run's own leftover commands are set aside, so the confirm walks only the probe's three
    UPDATE public.ottoq_vehicle_commands SET status = 'expired' WHERE sim_run_id = v_run AND status = 'issued';

    -- car Z is in post C, and C's door sticks with Z inside; post A's door sticks with A empty; post B is free
    UPDATE public.stalls SET current_vehicle_id = cz, status = 'occupied' WHERE id = sc;
    UPDATE public.vehicles SET current_stall_id = sc WHERE id = cz;
    x := public.ottoq_hall_door_stick(v_run, sc, 30, 'scenario', v_clock);
    v_r := v_r || jsonb_build_object('stick_c', x);
    x := public.ottoq_hall_door_stick(v_run, sa, 30, 'scenario', v_clock);
    v_r := v_r || jsonb_build_object('stick_a', x);

    INSERT INTO public.ottoq_vehicle_commands (sim_run_id, depot_id, vehicle_id, command_type, payload, issued_at, issued_by)
    VALUES (v_run, c_depot, cx, 'begin_charge',
            jsonb_build_object('stall_id', sa, 'new_state', 'charging_dcfc', 'stall_type', 'dcfc', 'requested_kw', '30.0'),
            v_clock, '0861 probe')
    RETURNING command_id INTO kx;
    INSERT INTO public.ottoq_vehicle_commands (sim_run_id, depot_id, vehicle_id, command_type, payload, issued_at, issued_by)
    VALUES (v_run, c_depot, cy, 'begin_charge',
            jsonb_build_object('stall_id', sb, 'new_state', 'charging_dcfc', 'stall_type', 'dcfc', 'requested_kw', '30.0'),
            v_clock, '0861 probe')
    RETURNING command_id INTO ky;
    INSERT INTO public.ottoq_vehicle_commands (sim_run_id, depot_id, vehicle_id, command_type, payload, issued_at, issued_by)
    VALUES (v_run, c_depot, cz, 'begin_charge',
            jsonb_build_object('stall_id', sc, 'new_state', 'charging_dcfc', 'stall_type', 'dcfc', 'requested_kw', '30.0'),
            v_clock, '0861 probe')
    RETURNING command_id INTO kz;

    PERFORM twin.ottoq_sim_confirm_commands(v_run, v_clock);

    v_r := v_r || jsonb_build_object(
      'x', (SELECT jsonb_build_object('status', c.status, 'code', c.reason_code, 'why', c.payload ->> 'refusal_reason')
              FROM public.ottoq_vehicle_commands c WHERE c.command_id = kx),
      'x_in_a', (SELECT current_stall_id IS NOT DISTINCT FROM sa FROM public.vehicles WHERE id = cx),
      'a_after', (SELECT jsonb_build_object('status', status::text, 'car', current_vehicle_id) FROM public.stalls WHERE id = sa),
      'y', (SELECT jsonb_build_object('status', c.status, 'code', c.reason_code, 'why', c.payload ->> 'refusal_reason')
              FROM public.ottoq_vehicle_commands c WHERE c.command_id = ky),
      'y_in_b', (SELECT st.current_vehicle_id IS NOT DISTINCT FROM cy FROM public.stalls st WHERE st.id = sb),
      'z', (SELECT jsonb_build_object('status', c.status, 'code', c.reason_code, 'why', c.payload ->> 'refusal_reason')
              FROM public.ottoq_vehicle_commands c WHERE c.command_id = kz),
      'z_in_c', (SELECT st.current_vehicle_id IS NOT DISTINCT FROM cz FROM public.stalls st WHERE st.id = sc));
    RAISE EXCEPTION USING ERRCODE = 'OQ861', MESSAGE = '0861 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ861' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb || jsonb_build_object('faults_before', v_faults0);
  END;
END $f$;

CREATE TEMP TABLE _0861_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE v_r jsonb := pg_temp._0861_probe();
BEGIN
  IF (v_r #>> '{stick_a,ok}')::boolean IS DISTINCT FROM true OR (v_r #>> '{stick_c,ok}')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION '0861 V2: a door did not stick as 0859 says: %', v_r;
  END IF;
  IF v_r #>> '{x,status}' IS DISTINCT FROM 'refused' OR v_r #>> '{x,code}' IS DISTINCT FROM 'resource_faulted'
     OR v_r #>> '{x,why}' IS DISTINCT FROM 'hall_door_stuck' OR (v_r ->> 'x_in_a')::boolean IS DISTINCT FROM false
     OR v_r #>> '{a_after,status}' IS DISTINCT FROM 'maintenance' OR jsonb_typeof(v_r #> '{a_after,car}') IS DISTINCT FROM 'null' THEN
    RAISE EXCEPTION '0861 V2: a command drove a car into an empty post whose door is stuck: %', v_r;
  END IF;
  IF v_r #>> '{y,status}' IS DISTINCT FROM 'executed' OR (v_r ->> 'y_in_b')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION '0861 V2: a command into a free post was not executed: %', v_r;
  END IF;
  IF v_r #>> '{z,status}' IS DISTINCT FROM 'executed' OR (v_r ->> 'z_in_c')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION '0861 V2: the car already in a stuck post was refused its own post: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0861 probe')
     OR EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands WHERE issued_by = '0861 probe')
     OR (SELECT count(*) FROM public.ottoq_hall_door_faults) IS DISTINCT FROM (v_r ->> 'faults_before')::bigint
     OR EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0861 V2: the probe left something behind';
  END IF;
  INSERT INTO _0861_probe_result VALUES (v_r);
  RAISE NOTICE '0861 V2: %', v_r;
END $v2$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0861_a_car_is_not_driven_into_a_post_whose_hall_door_is_stuck', true, false,
        'twin.ottoq_sim_confirm_commands refuses a stall-bearing command into a charging-hall post whose door is stuck '
        || 'shut (0859), for any car but the one already in it, as resource_faulted / hall_door_stuck; the next decide '
        || 'tick plans the car again. Found on demo run ab630894, where a begin_charge issued in the same sim second as an '
        || 'empty-post stick seated its car in the stuck post at the next confirm. Pre-image 0861_pre. V2 probe at apply '
        || '(rolled back): ' || COALESCE((SELECT result::text FROM _0861_probe_result LIMIT 1), 'no result'), now());
COMMIT;

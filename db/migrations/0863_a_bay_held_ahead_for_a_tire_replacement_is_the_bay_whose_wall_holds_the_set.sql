-- migration-version: 20261204222700
-- migration-name:    0863_a_bay_held_ahead_for_a_tire_replacement_is_the_bay_whose_wall_holds_the_set
--
-- 0863  **A service bay that the planner holds ahead for a car is the bay whose wheel wall holds the car's set, no bay is
--        held ahead for a car that waits for its set, and a hold that the set's place makes wrong is released.**
--
-- WHY. 0862's check on its demo run (a0002d98, 2026-12-04) found it. At the run's start (sim 14:00:07) the planner held
--   NASH-SVC-02 from 15:29 to 15:41 for car 03d72f9c's tire_replacement, while that car's set was in NASH-SVC-01's wall.
--   0862 gated the doors that SEND a car (the decide tick's two, and ottoq.ottoq_enact_space_assignment). It did not
--   gate the door that HOLDS a bay ahead: ottoq.ottoq_book_workflow_legs, through ottoq.ottoq_find_and_book_stall. I
--   had named a forward reservation in 0862 §1(d) and patched only where it is honoured, not where it is made.
--   0862's own enact gate would have refused to honour that hold and chosen NASH-SVC-01, so no car was seated wrong;
--   the cost was a bay held for a car that would not use it.
--
-- WHAT THIS DOES.
--   (a) ottoq.ottoq_find_and_book_stall passes over a service bay that public.ottoq_wheel_wall_admits refuses for the
--       car. Every forward booker that asks for a service bay goes through it.
--   (b) ottoq.ottoq_book_workflow_legs leaves a 'service' leg unbooked while public.ottoq_wheel_set_waits is true for the
--       car: no service bay is held for a car that cannot be seated yet (the rule 0558 made for a charger and a car with
--       an open fault). The next pass after its set is in a wall books it.
--   (c) public.ottoq_wheel_holds_follow_set(car): releases the car's HELD service-bay bookings that are now wrong (the
--       car waits for its set, or its set is in another bay's wall) and clears the leg's stall, so the planner books
--       again. A bay the car is already on its way into (the stall's pointer is reserved for it) is left alone. A
--       trigger on public.ottoq_wheel_sets calls it when a new set is written or its state or wall changes. It never
--       fails the write it follows.
--   Rules. 9: nothing here releases a car or skips a service; a waiting car still waits and is still owed its job.
--   13 and 14: no car is refused a bay for a limit or for another owner's car; a bay is only not held where the car
--   could not be served. 15: no visit is added.
--
-- PRECONDITIONS AND CHECKS. P0 no certification in flight, no live run at the twin depot. P1 the two patched functions
--   are the bodies this file was written against (md5). P2 once.
--   V1 each patched function is stored as its snapshot with exactly this file's substitutions, each matched once.
--   V2 probes on the twin depot's newest finished run, each rolled back, with both service bays' calendars clear:
--      a car whose due set is in NASH-SVC-01's wall is booked NASH-SVC-01 by ottoq_find_and_book_stall, and in
--      NASH-SVC-02's wall NASH-SVC-02; when the set is then put back to 'ordered' the hold is released.
--
-- CLASSIFICATION. forces_recert TRUE: which bay is held ahead, and whether one is, changes. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-04 at 22:27:00 UTC (4:27 PM CT), ledger 20261204222700, through apply_migration, on the first send.
--   The ledger's stored statement is this file as it was committed with `migration-version: PENDING`
--   (md5 4707eedfb7b61821d3230185e7e6c334). V1 and V2 passed at the apply, on run a0002d98.
--
-- ROLLBACK: for each function, EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0863_pre'. DROP TRIGGER
--   ottoq_wheel_sets_holds_follow ON public.ottoq_wheel_sets; DROP the two functions this file creates. DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0863_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0863 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0863 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(
        'ottoq.ottoq_find_and_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,text,text,uuid,uuid,text,text[])'))
     IS DISTINCT FROM 'd217136554fe8ea6792dde95847b453b' THEN
    RAISE EXCEPTION '0863 P1: ottoq.ottoq_find_and_book_stall is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(
        'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)'))
     IS DISTINCT FROM '6fd66cb3893bcc250d13a9e71758cf3b' THEN
    RAISE EXCEPTION '0863 P1: ottoq.ottoq_book_workflow_legs is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_wheel_sets') IS NULL THEN RAISE EXCEPTION '0863 P1: 0862 is not applied'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0863_%') THEN
    RAISE EXCEPTION '0863 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0863_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_find_and_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,text,text,uuid,uuid,text,text[])',
                    'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)']) AS f;

CREATE FUNCTION public.ottoq_wheel_holds_follow_set(p_vehicle_id uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0863: release this car's held service-bay bookings that its wheel set's place makes wrong, and clear their legs'
-- stalls so the planner books again. A bay the car is already on its way into is left alone.
DECLARE v_legs uuid[]; n integer;
BEGIN
  WITH gone AS (
    UPDATE public.ottoq_stall_bookings b
       SET state = 'released', released_at = now(),
           release_reason = '0863: the car''s wheel set is not in this bay''s wall'
      FROM public.stalls s
     WHERE s.id = b.stall_id AND s.stall_type::text = 'service_bay'
       AND b.vehicle_id = p_vehicle_id AND b.state = 'held'
       AND s.reserved_by IS DISTINCT FROM p_vehicle_id AND s.current_vehicle_id IS DISTINCT FROM p_vehicle_id
       AND (public.ottoq_wheel_set_waits(p_vehicle_id) OR NOT public.ottoq_wheel_wall_admits(p_vehicle_id, b.stall_id))
    RETURNING b.leg_id)
  SELECT array_agg(leg_id) FILTER (WHERE leg_id IS NOT NULL), count(*) INTO v_legs, n FROM gone;
  IF v_legs IS NOT NULL THEN
    UPDATE public.ottoq_itinerary_legs SET to_stall_id = NULL WHERE leg_id = ANY (v_legs) AND status = 'planned';
  END IF;
  RETURN COALESCE(n, 0);
END $f$;
COMMENT ON FUNCTION public.ottoq_wheel_holds_follow_set(uuid) IS
  '0863: releases a car''s held service-bay bookings that its wheel set''s place makes wrong (the car waits for its '
  'set, or the set is in another bay''s wall). Called by a trigger on ottoq_wheel_sets.';

CREATE FUNCTION public.ottoq_wheel_sets_holds_follow() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
BEGIN
  IF NEW.kind = 'new' THEN PERFORM public.ottoq_wheel_holds_follow_set(NEW.vehicle_id); END IF;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '0863 holds follow set for vehicle %: % %', NEW.vehicle_id, SQLSTATE, SQLERRM;
  RETURN NULL;
END $f$;
CREATE TRIGGER ottoq_wheel_sets_holds_follow AFTER INSERT OR UPDATE OF state, wall_stall_id ON public.ottoq_wheel_sets
  FOR EACH ROW EXECUTE FUNCTION public.ottoq_wheel_sets_holds_follow();

REVOKE ALL ON FUNCTION public.ottoq_wheel_holds_follow_set(uuid), public.ottoq_wheel_sets_holds_follow() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_holds_follow_set(uuid) TO service_role;

CREATE TEMP TABLE _0863_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0863_patch VALUES
(1, 'ottoq.ottoq_find_and_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,text,text,uuid,uuid,text,text[])',
$o$    v_booking := ottoq.ottoq_book_stall($o$,
$n$    -- 0863: a service bay is held for a due tire replacement only if its wheel wall holds the car's set (0862)
    CONTINUE WHEN p_stall_type = 'service_bay' AND NOT public.ottoq_wheel_wall_admits(p_vehicle_id, v_cand.stall_id);
    v_booking := ottoq.ottoq_book_stall($n$),
(2, 'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)',
$o$    v_purpose := CASE v_leg.leg_type$o$,
$n$    -- 0863 (0862): no service bay is held for a car that waits for its wheel set. The leg stays unbooked; the next
    -- pass after its set is in a wall books it, in that wall's bay.
    IF v_leg.leg_type = 'service' AND public.ottoq_wheel_set_waits(p_vehicle_id) THEN
      v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type, 'booked', false,
                    'stall_type', v_want_type, 'reason', 'wheel_set_not_in_wall');
      CONTINUE;
    END IF;

    v_purpose := CASE v_leg.leg_type$n$);

DO $patch$
DECLARE p record; v_def text; v_old text; n int;
BEGIN
  FOR p IN SELECT * FROM _0863_patch ORDER BY seq LOOP
    v_old := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_old) - length(replace(v_old, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0863 V1: anchor % in % matches % times, not 1', p.seq, p.fn, n; END IF;
    v_def := replace(v_old, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0863 V1: % is not stored as patched', p.fn;
    END IF;
    IF md5(replace(pg_get_functiondef(to_regprocedure(p.fn)), p.c_new, p.c_old)) IS DISTINCT FROM
       (SELECT def_md5 FROM public.ottoq_schema_snapshots WHERE label = '0863_pre' AND object_name = p.fn
         ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0863 V1: % with its patch reversed is not its snapshot', p.fn;
    END IF;
  END LOOP;
END $patch$;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0863_probe(p_wall text) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_a uuid; v_wall uuid; v_b uuid; v_r jsonb; v_detail text;
BEGIN
  SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.sim_clock_start) INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot AND r.status IN ('completed', 'stopped')
   ORDER BY r.started_at DESC LIMIT 1;
  SELECT v.id INTO v_a FROM public.vehicles v
   WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 1;
  SELECT s.id INTO v_wall FROM public.stalls s WHERE s.depot_id = c_depot AND s.stall_code = p_wall;
  IF v_run IS NULL OR v_a IS NULL OR v_wall IS NULL THEN RAISE EXCEPTION '0863 V2: no run, car or wall to probe with'; END IF;
  BEGIN
    UPDATE public.stalls SET current_vehicle_id = NULL, reserved_by = NULL, status = 'available'
     WHERE depot_id = c_depot AND stall_type::text = 'service_bay';
    UPDATE public.ottoq_stall_bookings b SET state = 'released'
      FROM public.stalls s WHERE s.id = b.stall_id AND s.depot_id = c_depot AND s.stall_type::text = 'service_bay'
       AND b.state IN ('held', 'active', 'interrupted');
    UPDATE public.ottoq_stall_bookings SET state = 'released'
     WHERE vehicle_id = v_a AND sim_run_id = v_run AND state IN ('held', 'active', 'interrupted');
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id = v_a;
    UPDATE public.vehicle_need_profile SET tire_tread_mm = 6.0 WHERE vehicle_id = v_a;
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id = v_a;
    UPDATE public.vehicle_need_profile SET tire_tread_mm = 2.6 WHERE vehicle_id = v_a;   -- orders a set
    UPDATE public.ottoq_wheel_sets SET state = 'ordered', wall_stall_id = NULL
     WHERE kind = 'new' AND state = 'in_wall' AND vehicle_id <> v_a;
    UPDATE public.ottoq_wheel_sets SET state = 'in_wall', wall_stall_id = v_wall, on_site_at = v_clock, loaded_at = v_clock
     WHERE vehicle_id = v_a AND kind = 'new';
    v_b := ottoq.ottoq_find_and_book_stall(v_run, c_depot, v_a, 'service', v_clock + interval '60 minutes',
                                           v_clock + interval '72 minutes', 'service_bay', NULL, NULL, NULL, 'otto_q', NULL);
    v_r := jsonb_build_object('held', (SELECT s.stall_code FROM public.ottoq_stall_bookings b
                                         JOIN public.stalls s ON s.id = b.stall_id WHERE b.booking_id = v_b AND b.state = 'held'));
    PERFORM public.ottoq_twin_wheel_set_not_delivered(v_a, '0863 probe');
    v_r := v_r || jsonb_build_object(
      'after_not_delivered', (SELECT b.state FROM public.ottoq_stall_bookings b WHERE b.booking_id = v_b),
      'waits', public.ottoq_wheel_set_waits(v_a),
      'held_while_waiting', ottoq.ottoq_find_and_book_stall(v_run, c_depot, v_a, 'service', v_clock + interval '60 minutes',
                              v_clock + interval '72 minutes', 'service_bay', NULL, NULL, NULL, 'otto_q', NULL) IS NOT NULL);
    RAISE EXCEPTION USING ERRCODE = 'OQ863', MESSAGE = '0863 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ863' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2$
DECLARE v_r jsonb; m text;
BEGIN
  FOREACH m IN ARRAY ARRAY['NASH-SVC-01', 'NASH-SVC-02'] LOOP
    v_r := pg_temp._0863_probe(m);
    IF (v_r ->> 'held') IS DISTINCT FROM m OR (v_r ->> 'after_not_delivered') IS DISTINCT FROM 'released'
       OR (v_r ->> 'waits') IS DISTINCT FROM 'true' THEN
      RAISE EXCEPTION '0863 V2: with the set in the wall of % the hold did not follow it: %', m, v_r;
    END IF;
  END LOOP;
END $v2$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0863_a_bay_held_ahead_for_a_tire_replacement_is_the_bay_whose_wall_holds_the_set', true, false,
        'ottoq_find_and_book_stall passes over a service bay whose wheel wall does not hold the due car''s set; '
        || 'ottoq_book_workflow_legs holds no service bay for a car that waits for its set; a hold the set''s place makes '
        || 'wrong is released (ottoq_wheel_holds_follow_set, by trigger on ottoq_wheel_sets). Pre-image 0863_pre.', now());
COMMIT;

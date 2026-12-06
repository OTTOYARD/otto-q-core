-- migration-version: 20261206165143
-- migration-name:    0865_a_free_service_bay_no_waiting_wheel_set_needs_is_offered_first
--
-- 0865  **When more than one service bay is free, the bay whose wheel wall holds no due car's set is offered first.**
--
-- WHY. G564 (db/checks/0503 §3, run 1723c09e, 2026-12-04). Car a24e3f67's replacement was due and its set was in
--   NASH-SVC-02's wall. Both service bays were free at sim 14:33:19 when car 44444820, with no tire job, was seated.
--   The candidate source (ottoq.ottoq_stall_free_between) orders stalls by distance from the entrance, NASH-SVC-02
--   (272) before NASH-SVC-01 (284), so 44444820 took NASH-SVC-02 for 45 minutes. a24e3f67 can be fitted only in the
--   bay whose wall holds its set (0862), so it waited about 44 sim-minutes with NASH-SVC-01 free.
--
-- WHAT THIS DOES.
--   (a) public.ottoq_wheel_wall_sets_due_at(stall): how many new sets stand in this bay's wall for cars whose
--       replacement is due. 0 for a stall with no wall.
--   (b) ottoq.ottoq_stall_free_between orders by that count first, for service bays only, then as before. It is the
--       candidate source of every door that chooses a service bay: ottoq.ottoq_enact_space_assignment (the seat),
--       ottoq.ottoq_find_and_book_stall (the hold ahead), ottoq.ottoq_activate_due_bay_reservations.
--   It is an order among FREE bays, not a gate. No bay is kept empty and no car is refused one: with one bay free, a
--   car takes it as before. The due car itself is not affected: 0862 and 0863 already give it only its wall's bay.
--   Rules. 9: no service is skipped or shortened. 13: no limit added. 14: no car waits for another owner's car; a car
--   is only given the other of two free bays. 15: no visit added. 12: on where a depot has wheel walls (the twin
--   depot's 2), from the apply; elsewhere every count is 0 and the order is what it was.
--
-- NOT DONE HERE, AND MEASURED. On run d18e75f2 (2026-12-05) car c3333333 waited 24.5 sim-minutes (16:46:36 to
--   17:11:16) for NASH-SVC-01, which car 44444820 had taken at 16:20:03. That is not this case: at 16:20:03
--   NASH-SVC-02 was in use (bfbaf0b2, 16:13:03 to 16:58:03) and c3333333 was still charging, so 44444820 took the
--   only free bay while no car waited for it. This file does not change that seat, and holding the bay empty for a
--   car still on charge would make a ready car wait for another car (rule 14).
--   A hold made ahead for a car with no tire job is not moved when a set is later loaded into that bay's wall.
--
-- PRECONDITIONS AND CHECKS. P0 no certification in flight, no live run at the twin depot. P1 the patched function is
--   the body this file was written against (md5). P2 once.
--   V1 the function is stored as its snapshot with exactly this file's substitution, matched once.
--   V2 probes on the twin depot's newest finished run, each rolled back, with both service bays' calendars clear:
--      with no due set in a wall the service bays come in the old order; with a due set in NASH-SVC-02's wall
--      NASH-SVC-01 comes first, and in NASH-SVC-01's wall NASH-SVC-02 first; a car with no tire job is then held the
--      bay that no set needs; and the order of every other stall type is what it was before this file.
--
-- CLASSIFICATION. forces_recert TRUE: which service bay a car is given can change. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 16:51:43 UTC (10:51 AM CT), ledger 20261206165143, through apply_migration. Two earlier sends
--   that day timed out on the connector's confirmation and changed nothing. The
--   ledger's stored statement is this file as it was committed with `migration-version: PENDING`
--   (md5 070d78701c27a3238006e43545116e26). V1 and V2 passed at the apply. Demo run: db/checks/0505.
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0865_pre'. DROP FUNCTION
--   public.ottoq_wheel_wall_sets_due_at(uuid). DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0865_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0865 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0865 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(
        'ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])'))
     IS DISTINCT FROM '3ed877643dddf79920773d017bfd93b6' THEN
    RAISE EXCEPTION '0865 P1: ottoq.ottoq_stall_free_between is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_wheel_sets') IS NULL THEN RAISE EXCEPTION '0865 P1: 0862 is not applied'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0865_%') THEN
    RAISE EXCEPTION '0865 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0865_pre', 'function', 'ottoq', f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])']) AS f;

-- the order of every stall type but the service bay, before the patch (V2 compares it after)
CREATE TEMP TABLE _0865_before ON COMMIT DROP AS
SELECT t.typ, (SELECT md5(COALESCE(string_agg(f.stall_id::text, ',' ORDER BY f.ord), ''))
                 FROM (SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.sim_clock_start) AS clk
                         FROM public.ottoq_sim_runs r
                        WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.status IN ('completed', 'stopped')
                        ORDER BY r.started_at DESC LIMIT 1) q,
                      LATERAL ottoq.ottoq_stall_free_between(q.sim_run_id, '11111111-1111-1111-1111-111111111111',
                                q.clk + interval '1 day', q.clk + interval '1 day 30 minutes', t.typ, NULL, 500, NULL)
                              WITH ORDINALITY AS f(stall_id, stall_code, stall_type, staging_role, zone, ord)) AS h
  FROM unnest(ARRAY['dcfc', 'l2', 'staging', 'wash_bay']) AS t(typ);

CREATE FUNCTION public.ottoq_wheel_wall_sets_due_at(p_stall_id uuid) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0865: the new sets in this bay's wall whose cars' replacement is due. Each such car can be fitted only here.
  SELECT count(*)::integer
    FROM public.ottoq_wheel_sets s JOIN public.vehicle_need_profile p ON p.vehicle_id = s.vehicle_id
   WHERE s.wall_stall_id = p_stall_id AND s.kind = 'new' AND s.state = 'in_wall'
     AND public.ottoq_tire_replacement_due(p.tire_tread_mm)
$f$;
COMMENT ON FUNCTION public.ottoq_wheel_wall_sets_due_at(uuid) IS
  '0865: how many new wheel sets stand in this service bay''s wall for cars whose replacement is due. Read by '
  'ottoq.ottoq_stall_free_between to offer first, among free service bays, the bay no such set needs. Not a gate.';
REVOKE ALL ON FUNCTION public.ottoq_wheel_wall_sets_due_at(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_wall_sets_due_at(uuid) TO service_role;

CREATE TEMP TABLE _0865_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0865_patch VALUES
(1, 'ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])',
$o$  ORDER BY s.distance_from_entrance NULLS LAST, s.stall_code$o$,
$n$  -- 0865 (G564): among free service bays, the bay whose wheel wall holds no due car's set comes first. A car with
  -- no tire job then leaves the other bay to the car that can be fitted only there. An order, not a gate.
  ORDER BY CASE WHEN s.stall_type::text = 'service_bay' THEN public.ottoq_wheel_wall_sets_due_at(s.id) ELSE 0 END,
           s.distance_from_entrance NULLS LAST, s.stall_code$n$);

DO $patch$
DECLARE p record; v_def text; v_old text; n int;
BEGIN
  FOR p IN SELECT * FROM _0865_patch ORDER BY seq LOOP
    v_old := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_old) - length(replace(v_old, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0865 V1: anchor % in % matches % times, not 1', p.seq, p.fn, n; END IF;
    v_def := replace(v_old, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0865 V1: % is not stored as patched', p.fn;
    END IF;
    IF md5(replace(pg_get_functiondef(to_regprocedure(p.fn)), p.c_new, p.c_old)) IS DISTINCT FROM
       (SELECT def_md5 FROM public.ottoq_schema_snapshots WHERE label = '0865_pre' AND object_name = p.fn
         ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0865 V1: % with its patch reversed is not its snapshot', p.fn;
    END IF;
  END LOOP;
END $patch$;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
-- p_wall: the bay whose wall holds car A's due set, or NULL for no due set in any wall.
CREATE FUNCTION pg_temp._0865_probe(p_wall text) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_a uuid; v_c uuid; v_wall uuid; v_b uuid; v_r jsonb; v_detail text;
BEGIN
  SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.sim_clock_start) INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot AND r.status IN ('completed', 'stopped')
   ORDER BY r.started_at DESC LIMIT 1;
  SELECT v.id INTO v_a FROM public.vehicles v
   WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 1;
  SELECT v.id INTO v_c FROM public.vehicles v
   WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id OFFSET 1 LIMIT 1;
  SELECT s.id INTO v_wall FROM public.stalls s WHERE s.depot_id = c_depot AND s.stall_code = p_wall;
  IF v_run IS NULL OR v_a IS NULL OR v_c IS NULL THEN RAISE EXCEPTION '0865 V2: no run or cars to probe with'; END IF;
  BEGIN
    UPDATE public.stalls SET current_vehicle_id = NULL, reserved_by = NULL, status = 'available'
     WHERE depot_id = c_depot AND stall_type::text = 'service_bay';
    UPDATE public.ottoq_stall_bookings b SET state = 'released'
      FROM public.stalls s WHERE s.id = b.stall_id AND s.depot_id = c_depot AND s.stall_type::text = 'service_bay'
       AND b.state IN ('held', 'active', 'interrupted');
    UPDATE public.ottoq_stall_bookings SET state = 'released'
     WHERE vehicle_id IN (v_a, v_c) AND sim_run_id = v_run AND state IN ('held', 'active', 'interrupted');
    -- no due set in any wall, and car C with no tire job
    UPDATE public.ottoq_wheel_sets SET state = 'ordered', wall_stall_id = NULL WHERE kind = 'new' AND state = 'in_wall';
    UPDATE public.vehicle_need_profile SET tire_tread_mm = 6.0 WHERE vehicle_id IN (v_a, v_c);
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id IN (v_a, v_c);
    IF v_wall IS NOT NULL THEN
      UPDATE public.vehicle_need_profile SET tire_tread_mm = 2.6 WHERE vehicle_id = v_a;   -- orders a set
      UPDATE public.ottoq_wheel_sets SET state = 'in_wall', wall_stall_id = v_wall, on_site_at = v_clock, loaded_at = v_clock
       WHERE vehicle_id = v_a AND kind = 'new';
    END IF;
    v_r := jsonb_build_object('order', (SELECT string_agg(f.stall_code, ',' ORDER BY f.ord)
             FROM ottoq.ottoq_stall_free_between(v_run, c_depot, v_clock + interval '1 day', v_clock + interval '1 day 12 minutes',
                    'service_bay', NULL, 10, NULL) WITH ORDINALITY AS f(stall_id, stall_code, stall_type, staging_role, zone, ord)));
    v_b := ottoq.ottoq_find_and_book_stall(v_run, c_depot, v_c, 'service', v_clock + interval '1 day',
                                           v_clock + interval '1 day 12 minutes', 'service_bay', NULL, NULL, NULL, 'otto_q', NULL);
    v_r := v_r || jsonb_build_object('held_for_c', (SELECT s.stall_code FROM public.ottoq_stall_bookings b
                                         JOIN public.stalls s ON s.id = b.stall_id WHERE b.booking_id = v_b AND b.state = 'held'));
    -- with the first bay taken, the car still gets the other one: an order, not a gate
    v_b := ottoq.ottoq_find_and_book_stall(v_run, c_depot, (SELECT v.id FROM public.vehicles v
              WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id OFFSET 2 LIMIT 1),
              'service', v_clock + interval '1 day', v_clock + interval '1 day 12 minutes', 'service_bay', NULL, NULL, NULL, 'otto_q', NULL);
    v_r := v_r || jsonb_build_object('held_for_next', (SELECT s.stall_code FROM public.ottoq_stall_bookings b
                                         JOIN public.stalls s ON s.id = b.stall_id WHERE b.booking_id = v_b AND b.state = 'held'));
    RAISE EXCEPTION USING ERRCODE = 'OQ865', MESSAGE = '0865 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ865' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2$
DECLARE v_r jsonb; t record; v_bad text;
BEGIN
  v_r := pg_temp._0865_probe(NULL);
  IF (v_r ->> 'order') IS DISTINCT FROM 'NASH-SVC-02,NASH-SVC-01' OR (v_r ->> 'held_for_c') IS DISTINCT FROM 'NASH-SVC-02' THEN
    RAISE EXCEPTION '0865 V2: with no due set in a wall the order is not the old one: %', v_r;
  END IF;
  v_r := pg_temp._0865_probe('NASH-SVC-02');
  IF (v_r ->> 'order') IS DISTINCT FROM 'NASH-SVC-01,NASH-SVC-02' OR (v_r ->> 'held_for_c') IS DISTINCT FROM 'NASH-SVC-01'
     OR (v_r ->> 'held_for_next') IS DISTINCT FROM 'NASH-SVC-02' THEN
    RAISE EXCEPTION '0865 V2: with a due set in NASH-SVC-02''s wall: %', v_r;
  END IF;
  v_r := pg_temp._0865_probe('NASH-SVC-01');
  IF (v_r ->> 'order') IS DISTINCT FROM 'NASH-SVC-02,NASH-SVC-01' OR (v_r ->> 'held_for_c') IS DISTINCT FROM 'NASH-SVC-02'
     OR (v_r ->> 'held_for_next') IS DISTINCT FROM 'NASH-SVC-01' THEN
    RAISE EXCEPTION '0865 V2: with a due set in NASH-SVC-01''s wall: %', v_r;
  END IF;
  SELECT string_agg(b.typ, ',') INTO v_bad
    FROM _0865_before b
   WHERE b.h IS DISTINCT FROM (SELECT md5(COALESCE(string_agg(f.stall_id::text, ',' ORDER BY f.ord), ''))
                 FROM (SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.sim_clock_start) AS clk
                         FROM public.ottoq_sim_runs r
                        WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.status IN ('completed', 'stopped')
                        ORDER BY r.started_at DESC LIMIT 1) q,
                      LATERAL ottoq.ottoq_stall_free_between(q.sim_run_id, '11111111-1111-1111-1111-111111111111',
                                q.clk + interval '1 day', q.clk + interval '1 day 30 minutes', b.typ, NULL, 500, NULL)
                              WITH ORDINALITY AS f(stall_id, stall_code, stall_type, staging_role, zone, ord));
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0865 V2: the order of % changed', v_bad; END IF;
END $v2$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0865_a_free_service_bay_no_waiting_wheel_set_needs_is_offered_first', true, false,
        'ottoq_stall_free_between orders free service bays by ottoq_wheel_wall_sets_due_at first (the bay whose wheel '
        || 'wall holds no due car''s set comes first), then as before. An order, not a gate. Pre-image 0865_pre.', now());
COMMIT;

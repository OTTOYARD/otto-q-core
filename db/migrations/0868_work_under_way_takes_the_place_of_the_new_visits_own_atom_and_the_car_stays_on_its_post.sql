-- migration-version: 20261206060109
-- migration-name:    0868_work_under_way_takes_the_place_of_the_new_visits_own_atom_and_the_car_stays_on_its_post
--
-- 0868  **When a car is given a new visit, work under way on the visit it replaces takes the place of the new visit's
--        own atom of that service: the arm's clean continues, the post keeps the car until it ends, no technician goes
--        into the cabin beside it, and nothing is begun again.**
--
-- WHY (G566, db/checks/0506). At the end of a charge, twin.ottoq_sim_wash_triage gives a car with no service_manifest
--   on its record (a car placed at the run's start, or one on a needs-card visit) a manifest from the deriver, and
--   ottoq.ottoq_derive_visit_needs supersedes every open visit of the car. 0698's carry (0841 gave it the wash triage's
--   run) brings owed work across only when the new visit lacks that service; the new visit derives its own deep clean,
--   pending, so the clean under way stays in progress on the superseded visit. 0760 holds a car on its post only while
--   an arm program is in progress on an OPEN visit, so the tether is released and the car leaves mid-clean; 0867's
--   starter reads the open visit, sees an empty cabin and sends a technician in; and the clean is owed again from the
--   start. Read on 2026-12-06: 123 arm programs cut on 9 of the twin depot's 10 runs before run 83430562, 8.0 minutes
--   left on average (111 deep cleans on cabin_post_stop visits); 59 deep cleans begun again from the start; on 83430562,
--   22 cut, 14 of them tidies on 0866's card visits. Rule 9 held (G552): no car left without its clean.
--
-- §1 WHAT THIS DOES. ottoq.ottoq_derive_visit_needs, two anchored patches to 0698's carry:
--   - it also reads an atom under way with a planned end (status in_progress and ends_at), required or not, since it is
--     work being done now and ends on its own (twin.ottoq_sim_advance_visit_atoms completes it at ends_at);
--   - such an atom takes the place of the new visit's own atom of its service, in that atom's position, keeping what it
--     was (performer, post, planned end, leg) and marked carried; it is required if either was. A second atom of the
--     same service under way is not carried twice. Everything else 0698 does is unchanged: owed work the new visit
--     lacks still comes across, and done work is still not carried (G567 stays open).
--   No setting, no dial (10, 12). No ceiling (13). The work is the car's own; no owner's car moves in any line (14).
--   Service bays are not touched (15).
--
-- §2 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the body (md5 of
--   prosrc). P2 once. V1 each anchor matched once; the function is stored as patched, and with its patches reversed is
--   its snapshot. V2 a probe, rolled back, on the twin depot's newest run marked running, at its last clock, calling the
--   deriver as the wash triage does (no run id of its own):
--     M1 car X on a fast-charger post (charger not faulted), its demate tether ended 5 minutes ago, the arm's deep clean
--        in progress with 9 minutes to go, a pending lost-item pickup, a done interior inspection; the observation draws
--        a deep clean and an inspection. Before: the new visit's deep clean is its own, pending; the pickup is carried;
--        the tether sweep releases the car. After: the new visit's one deep clean is the arm's, in progress, same end
--        and post, carried, required; the pickup is carried; the inspection is the new visit's own, pending (done work
--        is not carried, as before); the sweep keeps the car on its post.
--     M2 car Y, the arm's routine tidy in progress (not required); the observation draws a required tidy. Before: the
--        new visit's tidy is its own, pending. After: the tidy is the arm's, in progress, carried, required.
--     M3 car W, the arm's routine tidy in progress (not required); the observation draws none. Before: the new visit
--        has no tidy. After: the tidy is the arm's, in progress, carried, not required.
--
-- §3 CLASSIFICATION. forces_recert TRUE: a new visit's atoms change. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 06:01:09 UTC (12:01 AM CT), ledger 20261206060109, through apply_migration, on the first send.
--   No run was live. A dry run of the same statements, ending in a raise that rolled everything back, ran first, on run
--   83430562's clock. Before the patches: X's new visit had its own deep clean, pending, the pickup carried, and the
--   tether sweep released X from its post; Y's new visit had its own tidy, pending; W's had none. After: X's one deep
--   clean is the arm's, in progress, with its end (sim 15:26:44) and post, carried and required, the pickup carried,
--   the inspection the new visit's own (pending), and X kept on its post; Y's tidy is the arm's, carried and required;
--   W's tidy is the arm's, carried, not required. The ledger's statement has md5 b8e8135aacafe714dcb11802ee4c84c3,
--   which is this file from its second line without its last newline. ottoq.ottoq_derive_visit_needs: prosrc md5
--   75a13cf9c08c7585e9800482e105e5ac before, 87279530412c25f0d1cc3dbbe91a322c after (definition md5
--   1658c2f721fd3ecca8bb68cff6f6e939 before, 5be390ee0bb5a73ffa67ad2d101982bf after).
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0868_pre'; DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0868_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0868 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0868 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM '75a13cf9c08c7585e9800482e105e5ac' THEN
    RAISE EXCEPTION '0868 P1: ottoq.ottoq_derive_visit_needs is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0868_%') THEN
    RAISE EXCEPTION '0868 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0868_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)']) AS f;

CREATE TEMP TABLE _0868_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0868_patch VALUES
('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)', 1,
$o$       AND COALESCE((x.a->>'must_do')::boolean, false)
       AND COALESCE(x.a->>'status', 'pending') NOT IN ('done', 'cancelled')
$o$,
$n$       -- 0868 (G566): and an atom under way with a planned end, required or not: it is work being done now, and it
       -- ends on its own at its planned end
       AND (COALESCE((x.a->>'must_do')::boolean, false)
            OR (x.a->>'status' = 'in_progress' AND x.a ? 'ends_at'))
       AND COALESCE(x.a->>'status', 'pending') NOT IN ('done', 'cancelled')
$n$),
('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)', 2,
$o$    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_atom->>'svc') THEN
      v_m := v_m || v_atom;
    END IF;
  END LOOP;
$o$,
$n$    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_atom->>'svc') THEN
      v_m := v_m || v_atom;
    -- 0868 (G566): work under way takes the place of the new visit's own atom of its service, in that atom's place.
    -- Dropped for a pending copy, an arm's clean stayed in progress on the superseded visit: the post's hold (0760)
    -- reads open visits only, so the car left mid-clean, the starter (0867) saw an empty cabin and sent a technician
    -- in, and the clean was owed again from the start. It keeps what it was (performer, post, planned end, leg), and
    -- it is required if either was.
    ELSIF v_atom->>'status' = 'in_progress' AND v_atom ? 'ends_at'
          AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e
                           WHERE e->>'svc' = v_atom->>'svc' AND e->>'status' = 'in_progress') THEN
      v_m := (SELECT jsonb_agg(CASE WHEN z.k = f.k0
                                    THEN v_atom || CASE WHEN COALESCE((z.e->>'must_do')::boolean, false)
                                                        THEN jsonb_build_object('must_do', true) ELSE '{}'::jsonb END
                                    ELSE z.e END ORDER BY z.k)
                FROM jsonb_array_elements(v_m) WITH ORDINALITY AS z(e, k)
               CROSS JOIN (SELECT min(y.k) AS k0 FROM jsonb_array_elements(v_m) WITH ORDINALITY AS y(e, k)
                            WHERE y.e->>'svc' = v_atom->>'svc') f
               WHERE z.e->>'svc' IS DISTINCT FROM v_atom->>'svc' OR z.k = f.k0);
    END IF;
  END LOOP;
$n$);

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0868_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_cars uuid[]; v_posts uuid[];
  v_x uuid; v_y uuid; v_w uuid; v_sx uuid; v_sy uuid; v_sw uuid; v_r jsonb := '{}'::jsonb; v_detail text;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot ORDER BY r.started_at DESC LIMIT 1;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_cars FROM (
    SELECT v.id FROM public.vehicles v
     WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 3) s;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_posts FROM (
    SELECT st.id FROM public.stalls st
      JOIN public.ottoq_ocpp_chargers c ON c.charger_id = st.ocpp_charger_id
     WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' AND c.station_state IS DISTINCT FROM 'Faulted'
     ORDER BY st.id LIMIT 3) s;
  v_x := v_cars[1]; v_y := v_cars[2]; v_w := v_cars[3]; v_sx := v_posts[1]; v_sy := v_posts[2]; v_sw := v_posts[3];
  IF v_w IS NULL OR v_sw IS NULL THEN RAISE EXCEPTION '0868 V2: not enough cars or posts to probe with'; END IF;
  BEGIN
    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);
    UPDATE public.ottoq_visit_needs SET status = 'complete'
     WHERE vehicle_id = ANY (v_cars) AND status IN ('open', 'in_progress');
    UPDATE public.vehicles
       SET current_state = 'charge_complete_holding'::vehicle_state,
           current_stall_id = CASE id WHEN v_x THEN v_sx WHEN v_y THEN v_sy ELSE v_sw END,
           robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL,
           robotic_tether_phase = NULL, last_state_change = v_clock
     WHERE id = ANY (v_cars);
    -- X's charge ended and its demate window closed 5 minutes ago; the arm is still cleaning
    UPDATE public.vehicles
       SET robotic_tether_until = v_clock - interval '5 minutes', robotic_tether_stall_id = v_sx,
           robotic_tether_direction = 'demate', robotic_tether_phase = 'unlatch'
     WHERE id = v_x;
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    VALUES
      (v_x, v_run, c_depot, v_clock - interval '1 hour', v_x::text || ':0868probe', 'C_cabin_stop', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'charge', 'must_do', true, 'deferrable', false, 'concurrency', 'anchor', 'status', 'done'),
         jsonb_build_object('svc', 'interior_deep_clean', 'must_do', true, 'deferrable', false, 'est_min', 16,
                            'concurrency', 'bay', 'requires_bay', 'detail', 'status', 'in_progress',
                            'started_at', v_clock - interval '3 minutes', 'ends_at', v_clock + interval '9 minutes',
                            'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_sx, 'robot_cycle_min', 10.8,
                            'deep_program', true),
         jsonb_build_object('svc', 'item_retrieval', 'must_do', true, 'deferrable', false, 'est_min', 4,
                            'concurrency', 'cabin', 'status', 'pending'),
         jsonb_build_object('svc', 'interior_inspection', 'must_do', true, 'deferrable', false, 'est_min', 3,
                            'concurrency', 'cabin', 'status', 'done', 'done_at', v_clock - interval '20 minutes')),
       'in_progress', 'cabin_post_stop', '{}'::jsonb),
      (v_y, v_run, c_depot, v_clock - interval '1 hour', v_y::text || ':0868probe', 'std_mixed', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'interior_tidy', 'must_do', false, 'arm_routine', true, 'concurrency', 'cabin',
                            'status', 'in_progress', 'started_at', v_clock - interval '1 minute',
                            'ends_at', v_clock + interval '4 minutes', 'performed_by', 'stall_cabin_robot',
                            'robot_stall_id', v_sy, 'robot_cycle_min', 5.8)),
       'in_progress', 'needs_card_work', '{}'::jsonb),
      (v_w, v_run, c_depot, v_clock - interval '1 hour', v_w::text || ':0868probe', 'std_mixed', 'standard',
       jsonb_build_array(
         jsonb_build_object('svc', 'interior_tidy', 'must_do', false, 'arm_routine', true, 'concurrency', 'cabin',
                            'status', 'in_progress', 'started_at', v_clock - interval '1 minute',
                            'ends_at', v_clock + interval '4 minutes', 'performed_by', 'stall_cabin_robot',
                            'robot_stall_id', v_sw, 'robot_cycle_min', 5.8)),
       'in_progress', 'needs_card_work', '{}'::jsonb);

    -- as the wash triage calls it: no run id of its own, the run's clock
    PERFORM ottoq.ottoq_derive_visit_needs(v_x, NULL, v_run, v_clock, c_depot,
              jsonb_build_object('observer', '0868_probe', 'generator', '0868_probe',
                                 'deep_clean_drawn', true, 'interior_inspection', true));
    PERFORM ottoq.ottoq_derive_visit_needs(v_y, NULL, v_run, v_clock, c_depot,
              jsonb_build_object('observer', '0868_probe', 'generator', '0868_probe', 'interior_tidy', true));
    PERFORM ottoq.ottoq_derive_visit_needs(v_w, NULL, v_run, v_clock, c_depot,
              jsonb_build_object('observer', '0868_probe', 'generator', '0868_probe'));
    PERFORM public.ottoq_release_expired_tethers(v_clock);

    v_r := (
      SELECT jsonb_object_agg(l.lbl || '_' || (a->>'svc') || CASE WHEN o.n > 1 THEN '_' || o.n ELSE '' END,
               jsonb_build_object(
                 'status', COALESCE(a->>'status', 'pending'), 'by', a->>'performed_by',
                 'carried', COALESCE((a->>'carried')::boolean, false),
                 'must_do', COALESCE((a->>'must_do')::boolean, false),
                 'ends_at', a->>'ends_at', 'post', a->>'robot_stall_id'))
        FROM (VALUES ('x', v_x), ('y', v_y), ('w', v_w)) l(lbl, id)
        JOIN public.ottoq_visit_needs n ON n.vehicle_id = l.id AND n.status IN ('open', 'in_progress')
        CROSS JOIN LATERAL jsonb_array_elements(n.atoms) WITH ORDINALITY AS t(a, k)
        CROSS JOIN LATERAL (SELECT count(*) AS n FROM jsonb_array_elements(n.atoms) WITH ORDINALITY AS u(b, j)
                             WHERE u.b->>'svc' = t.a->>'svc' AND u.j <= t.k) o);
    v_r := v_r || jsonb_build_object(
      'run', v_run, 'clock', v_clock, 'x_end', v_clock + interval '9 minutes', 'x_post', v_sx,
      'x_open_visits', (SELECT count(*) FROM public.ottoq_visit_needs WHERE vehicle_id = v_x AND status IN ('open', 'in_progress')),
      'x_tethered', (SELECT robotic_tether_until IS NOT NULL AND current_stall_id = v_sx FROM public.vehicles WHERE id = v_x));

    RAISE EXCEPTION USING ERRCODE = 'OQ868', MESSAGE = '0868 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ868' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2a$
DECLARE v_r jsonb := pg_temp._0868_probe();
BEGIN
  -- the defect: the new visit's own deep clean, pending, in place of the arm's under way; the car released
  IF NOT (v_r #>> '{x_interior_deep_clean,status}' = 'pending' AND v_r #>> '{x_interior_deep_clean,by}' IS NULL
          AND NOT (v_r #>> '{x_interior_deep_clean,carried}')::boolean
          AND (v_r #>> '{x_item_retrieval,carried}')::boolean
          AND NOT (v_r ->> 'x_tethered')::boolean AND (v_r ->> 'x_open_visits')::int = 1) THEN
    RAISE EXCEPTION '0868 V2a M1: X was not as G566 describes: %', v_r;
  END IF;
  IF NOT (v_r #>> '{y_interior_tidy,status}' = 'pending' AND v_r #>> '{y_interior_tidy,by}' IS NULL) THEN
    RAISE EXCEPTION '0868 V2a M2: Y''s tidy was not the new visit''s own: %', v_r;
  END IF;
  IF v_r ? 'w_interior_tidy' THEN
    RAISE EXCEPTION '0868 V2a M3: W''s new visit had a tidy before: %', v_r;
  END IF;
  RAISE NOTICE '0868 V2a (before): %', v_r;
END $v2a$;

DO $patch$
DECLARE f text; p record; v_def text; v_rev text; n int;
BEGIN
  FOR f IN SELECT DISTINCT fn FROM _0868_patch ORDER BY fn LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0868_patch WHERE fn = f ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0868 V1: anchor % in % matches % times, not 1', p.ord, f, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(f)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0868 V1: % is not stored as patched', f;
    END IF;
    v_rev := v_def;
    FOR p IN SELECT * FROM _0868_patch WHERE fn = f ORDER BY ord DESC LOOP
      v_rev := replace(v_rev, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_rev) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0868_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0868 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $v2b$
DECLARE v_r jsonb := pg_temp._0868_probe();
BEGIN
  IF NOT (v_r #>> '{x_interior_deep_clean,status}' = 'in_progress' AND v_r #>> '{x_interior_deep_clean,by}' = 'stall_cabin_robot'
          AND (v_r #>> '{x_interior_deep_clean,carried}')::boolean AND (v_r #>> '{x_interior_deep_clean,must_do}')::boolean
          AND (v_r #>> '{x_interior_deep_clean,ends_at}')::timestamptz = (v_r ->> 'x_end')::timestamptz
          AND v_r #>> '{x_interior_deep_clean,post}' = v_r ->> 'x_post'
          AND NOT (v_r ? 'x_interior_deep_clean_2')) THEN
    RAISE EXCEPTION '0868 V2b M1: X''s deep clean under way did not take the new visit''s place: %', v_r;
  END IF;
  IF NOT ((v_r #>> '{x_item_retrieval,carried}')::boolean
          AND v_r #>> '{x_interior_inspection,status}' = 'pending'
          AND NOT (v_r #>> '{x_interior_inspection,carried}')::boolean) THEN
    RAISE EXCEPTION '0868 V2b M1: 0698''s carry of owed and done work changed: %', v_r;
  END IF;
  IF NOT (v_r ->> 'x_tethered')::boolean THEN
    RAISE EXCEPTION '0868 V2b M1: the tether sweep released X with the arm still cleaning: %', v_r;
  END IF;
  IF NOT (v_r #>> '{y_interior_tidy,status}' = 'in_progress' AND v_r #>> '{y_interior_tidy,by}' = 'stall_cabin_robot'
          AND (v_r #>> '{y_interior_tidy,carried}')::boolean AND (v_r #>> '{y_interior_tidy,must_do}')::boolean
          AND NOT (v_r ? 'y_interior_tidy_2')) THEN
    RAISE EXCEPTION '0868 V2b M2: Y''s routine under way did not take the new visit''s required tidy''s place: %', v_r;
  END IF;
  IF NOT (v_r #>> '{w_interior_tidy,status}' = 'in_progress' AND (v_r #>> '{w_interior_tidy,carried}')::boolean
          AND NOT (v_r #>> '{w_interior_tidy,must_do}')::boolean) THEN
    RAISE EXCEPTION '0868 V2b M3: W''s routine under way was not carried as it was: %', v_r;
  END IF;
  RAISE NOTICE '0868 V2b (after): %', v_r;
END $v2b$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0868_work_under_way_takes_the_place_of_the_new_visits_own_atom_and_the_car_stays_on_its_post', true, false,
        'Work under way takes the place of the new visit''s own atom (G566): in ottoq.ottoq_derive_visit_needs, 0698''s '
        || 'carry also reads an atom in progress with a planned end, required or not, and it replaces the new visit''s '
        || 'atom of its service in place, keeping its performer, post and end, required if either was. Before, the wash '
        || 'triage''s new visit at the end of a charge dropped the arm''s clean for a pending copy, the post''s hold (0760) '
        || 'released the car mid-clean, and the clean began again: 123 arm programs cut on 9 of 10 runs. '
        || 'Pre-image 0868_pre.', now());
COMMIT;

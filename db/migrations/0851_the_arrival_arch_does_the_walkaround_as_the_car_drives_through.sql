-- migration-version: 20261201195635
-- migration-name:    0851_the_arrival_arch_does_the_walkaround_as_the_car_drives_through
--
-- 0851  **With the arrival inspection arch, the arch does a car's perimeter walkaround as the car drives through the
--        gate: about 30 seconds, by the machine, and no technician walks round the car.**
--
-- WHY. ottoyarddepot-sim builds an arrival inspection arch over the inbound lane inside the gate (sitePlan.ARRIVAL_ARCH,
--   docs/ROBOT-VISION.md section 3, a design Chase approved on 2026-11-22; "Keep the 60 scanners, keep building",
--   2026-12-01). Its cameras photograph every arriving car's body all round, its underbody and its tires. That is the
--   perimeter walkaround (0383): until now a technician from the general_tech pool walked round each car that arrived at
--   night. Read 2026-12-01 on the twin depot's last five night runs (2026-10-15 to 2026-10-17): 49 to 66 walkarounds a
--   run, each 12.6 to 12.8 minutes of a technician's work, started 10.0 to 13.6 minutes after the car arrived (p90 20 to
--   35 minutes). The demo runs since start at 8 AM sim and have none: the step is derived only at night.
--
-- §1 WHAT THIS DOES. A dial, arrival_arch (default 0; 1 at the twin depot), and one function, public.ottoq_arrival_arch(run).
--   With it on, ottoq.ottoq_derive_visit_needs writes the walkaround as it did, required and not deferrable, and adds:
--   concurrency 'digital' (a machine's step: public.ottoq_start_concurrent_atoms starts it the tick after the car arrives,
--   wherever the car stands, and takes no technician from the pool), est_min 0.5, performed_by 'arrival_arch'. It is still
--   a step: it starts, it ends, its leg closes and leaves its record as before. Nothing else in the derive changes.
--   ASSUMPTION: 30 seconds, the car's drive through the arch and the arch's processing. No maker's figure was found.
--
-- §2 RULES. 9: the walkaround is still done before the car leaves, and still required; the arch does it, not nobody.
--   10: the dial is set under Chase's name, from the approved design. 12: no test or certification is run; a demo run
--   checks it. 13: no ceiling. 14: every owner's car alike.
--
-- §3 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the derive's body
--   (md5 of prosrc). P2 once. V1 each of the 2 anchors matched once, and the derive is stored as patched, from its
--   pre-image. V2 a probe, rolled back, on the twin depot's newest finished run: the derive at 02:00 CT for a car whose
--   observer says walkaround returns it as 'exterior', 12 minutes and no performer with the dial at 0, and as 'digital',
--   0.5 minutes, performed_by 'arrival_arch', still must_do and not deferrable, with the dial at 1, and the visit has as
--   many steps either way.
--
-- §4 CLASSIFICATION. forces_recert TRUE: at the twin depot it changes what the decide path's starter does with a step
--   (a canon at that depot would differ). forces_dial_restart FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-01 at 19:56:35 UTC (1:56 PM CT), ledger 20261201195635, through apply_migration, on the first send.
--   No run was live. Two dry runs ending in a forced raise came first. The first failed V2: the arch's keys were appended
--   to the visit as a step of their own (v_m || object || object), so the walkaround's object is now bracketed. The
--   ledger holds this whole file byte for byte as committed before this note and the version line (md5
--   ff2af1328dfcbd0bf0bdcb109589e4ba). V2 at the apply: dial 0 exterior, 12 min; dial 1 digital, 0.5 min, performed_by
--   arrival_arch, must_do, not deferrable; 3 steps either way. Read after: md5(prosrc) of ottoq.ottoq_derive_visit_needs
--   75a13cf9c08c7585e9800482e105e5ac (was 2cacfcda6808779415848a01933c1e49); arrival_arch 1 at the twin depot.
--
-- CHECKED ON A DEMO RUN 2026-12-01 (0c665fe5, busy_day, operator start at 21:00 CT sim, 8x live; started 1:56 PM CT,
--   stopped 2:06 PM CT, at sim 22:17 CT, times read from the run row). 102 walkarounds, every one performed_by arrival_arch, digital, 30 s of work,
--   all done. Measured from when the car reached the gate (its arrived_at_gate event) or its visit was made, whichever
--   was later: started a median 75 seconds after, p90 128, max 906 (n 102; 47 cars were on site at the start and have no
--   gate event in the run). On the measure the October night runs could be read with (from the visit's arrived_at, which
--   includes the drive home): 5.8 minutes on average, p90 21.3, against 10.0 to 13.6 on average and p90 20 to 35 then,
--   and 0.50 minutes of work each against 12.6 to 12.8 minutes of a technician. A different engine, a different month
--   and one run: the work and the technician saved are the change; the wait is only indicative.
--   A FIRST READING OF THIS RUN WAS WRONG, AND IS KEPT HERE SO IT IS NOT MADE AGAIN: measured from the visit's arrived_at,
--   the in-run cars read a median 1.47 minutes and a max 17.93, and I took the tail for the starter skipping cars on
--   their way from the gate to a stall. It was the drive home. The visit is made when the car is recalled
--   (deployed -> en_route_to_depot), so arrived_at is the recall's time; the 17.93-minute car reached the gate 17.5
--   minutes after it and its walkaround started 27 seconds after that. A visit's arrived_at is not the gate.
--   ONE THING IT FOUND, carried by 0852: perimeter_walkaround has no row in ottoq_operation_catalog, so its legs never
--   emit a service detail record, whoever performs the walkaround: on run 0c665fe5, 23 done walkaround legs and 0
--   records, while every other service leg on it and on runs aeb8bb35 and 0d96587e emitted one. The catalog has lacked
--   the row since 0383 declared the service, so the gap predates 0851.
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0851_pre'; DROP FUNCTION
--   public.ottoq_arrival_arch(uuid); DELETE FROM public.ottoq_policy_params WHERE param_key = 'arrival_arch'; DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key = 'arrival_arch'; DELETE FROM public.ottoq_cert_lineage WHERE name
--   LIKE '0851_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0851 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0851 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM '2cacfcda6808779415848a01933c1e49' THEN
    RAISE EXCEPTION '0851 P1: ottoq.ottoq_derive_visit_needs is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0851_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key = 'arrival_arch')
     OR to_regprocedure('public.ottoq_arrival_arch(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0851 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0851_pre', 'function', 'ottoq', 'ottoq_derive_visit_needs', pg_get_functiondef(f), md5(pg_get_functiondef(f))
  FROM (SELECT to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)') AS f) s;

INSERT INTO public.ottoq_policy_param_catalog
       (param_key, description, default_value, min_value, max_value, affects, agent_writable)
VALUES
  ('arrival_arch',
   '0851: 1 = the depot has an arrival inspection arch over its inbound lane (ottoyarddepot-sim sitePlan.ARRIVAL_ARCH). '
   'Its cameras do the perimeter walkaround as the car drives through: the step is a machine''s (concurrency digital), '
   'about 30 seconds, performed_by arrival_arch, and takes no technician. Still required before the car leaves. 0 = a '
   'technician walks round the car, as before 0851.',
   0, 0, 1, 'public.ottoq_arrival_arch; ottoq.ottoq_derive_visit_needs', false);

CREATE FUNCTION public.ottoq_arrival_arch(p_sim_run_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0851: the depot of this run has an arrival inspection arch (dial arrival_arch). Total: nothing here raises.
  SELECT COALESCE(public.ottoq_policy_get(p_sim_run_id, 'arrival_arch', 0), 0) >= 1
$f$;

COMMENT ON FUNCTION public.ottoq_arrival_arch(uuid) IS
  '0851: the run''s depot has an arrival inspection arch (dial arrival_arch), so its cameras do the perimeter walkaround.';

-- Two anchors, applied in order: the walkaround's object opens a bracket, and the bracket closes after the arch's keys
-- are merged into it. (Without the bracket, v_m || object || object appends the arch's keys as a step of their own:
-- the first dry run of this file did exactly that, and V2 caught it.)
CREATE TEMP TABLE _0851_patch (ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0851_patch VALUES
(1, $o$v_m := v_m || jsonb_build_object('svc','perimeter_walkaround',$o$,
    $n$v_m := v_m || (jsonb_build_object('svc','perimeter_walkaround',$n$),
(2, $o$'concurrency','exterior','at_perimeter',true);$o$,
    $n$'concurrency','exterior','at_perimeter',true)
      -- 0851: with the arrival inspection arch, its cameras do the walkaround as the car drives through the gate: a
      -- machine's step (digital: no technician from the pool), about 30 seconds (ASSUMPTION), still required
      || CASE WHEN public.ottoq_arrival_arch(COALESCE(p_sim_run_id, v_run))
              THEN jsonb_build_object('concurrency','digital','est_min',0.5,'performed_by','arrival_arch')
              ELSE '{}'::jsonb END);$n$);

DO $patch$
DECLARE p record; v_def text; v_back text; n int;
  c_fn CONSTANT regprocedure := 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'::regprocedure;
BEGIN
  v_def := pg_get_functiondef(c_fn);
  FOR p IN SELECT * FROM _0851_patch ORDER BY ord LOOP
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0851 V1: anchor % matches % times, not 1', p.ord, n; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
  END LOOP;
  EXECUTE v_def;
  IF pg_get_functiondef(c_fn) IS DISTINCT FROM v_def THEN
    RAISE EXCEPTION '0851 V1: the derive is not stored as patched';
  END IF;
  v_back := v_def;
  FOR p IN SELECT * FROM _0851_patch ORDER BY ord DESC LOOP
    v_back := replace(v_back, p.c_new, p.c_old);
  END LOOP;
  IF md5(v_back) IS DISTINCT FROM
     (SELECT def_md5 FROM public.ottoq_schema_snapshots WHERE label = '0851_pre' ORDER BY snapshot_id DESC LIMIT 1) THEN
    RAISE EXCEPTION '0851 V1: the patched definition with the patch reversed is not the pre-image';
  END IF;
END $patch$;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0851_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_car uuid; v_clock timestamptz; v_r jsonb := '{}'::jsonb; v_detail text; v_out jsonb; v_atom jsonb;
  c_obs CONSTANT jsonb := '{"perimeter_walkaround": true, "observer": "0851 probe", "generator": "0851 probe"}';
BEGIN
  SELECT r.sim_run_id INTO v_run FROM public.ottoq_sim_runs r
   WHERE r.depot_id = c_depot AND r.status = 'completed' ORDER BY r.started_at DESC LIMIT 1;
  SELECT v.id INTO v_car FROM public.vehicles v
   WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 1;
  IF v_run IS NULL OR v_car IS NULL THEN RAISE EXCEPTION '0851 V2: no run or car to probe with'; END IF;
  v_clock := (date_trunc('day', now() AT TIME ZONE 'America/Chicago') + interval '2 hours') AT TIME ZONE 'America/Chicago';
  BEGIN
    -- the derive returns the visit's steps (and writes them on the car's config, which the raise rolls back)
    v_out := ottoq.ottoq_derive_visit_needs(v_car, v_run, v_run, v_clock, c_depot, c_obs);
    SELECT a INTO v_atom FROM jsonb_array_elements(v_out) a WHERE a->>'svc' = 'perimeter_walkaround' LIMIT 1;
    v_r := v_r || jsonb_build_object('dial_0', v_atom, 'steps_0', jsonb_array_length(v_out));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('depot', c_depot, 'arrival_arch', 1, '0851 probe', now());
    v_out := ottoq.ottoq_derive_visit_needs(v_car, v_run, v_run, v_clock, c_depot, c_obs);
    SELECT a INTO v_atom FROM jsonb_array_elements(v_out) a WHERE a->>'svc' = 'perimeter_walkaround' LIMIT 1;
    v_r := v_r || jsonb_build_object('dial_1', v_atom, 'steps_1', jsonb_array_length(v_out));
    RAISE EXCEPTION USING ERRCODE = 'OQ851', MESSAGE = '0851 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ851' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0851_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE v_r jsonb := pg_temp._0851_probe(); a0 jsonb := v_r -> 'dial_0'; a1 jsonb := v_r -> 'dial_1';
BEGIN
  IF a0 IS NULL OR a1 IS NULL THEN RAISE EXCEPTION '0851 V2: the derive wrote no walkaround: %', v_r; END IF;
  IF a0->>'concurrency' IS DISTINCT FROM 'exterior' OR (a0->>'est_min')::numeric IS DISTINCT FROM 12 OR a0 ? 'performed_by' THEN
    RAISE EXCEPTION '0851 V2: with the dial at 0 the walkaround changed: %', a0;
  END IF;
  IF a1->>'concurrency' IS DISTINCT FROM 'digital' OR (a1->>'est_min')::numeric IS DISTINCT FROM 0.5
     OR a1->>'performed_by' IS DISTINCT FROM 'arrival_arch'
     OR (a1->>'must_do')::boolean IS DISTINCT FROM true OR (a1->>'deferrable')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION '0851 V2: with the dial at 1 the arch does not do the walkaround: %', a1;
  END IF;
  IF (v_r->>'steps_1') IS DISTINCT FROM (v_r->>'steps_0') THEN
    RAISE EXCEPTION '0851 V2: the arch added or removed a step: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0851 probe') THEN
    RAISE EXCEPTION '0851 V2: the probe left something behind';
  END IF;
  INSERT INTO _0851_probe_result VALUES (v_r);
  RAISE NOTICE '0851 V2: %', v_r;
END $v2$;

-- on at the twin depot, under the name of the person who decided it (rule 12)
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'arrival_arch', 1, 'Chase (delegated to Claude Code: 0851)', now());

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0851_the_arrival_arch_does_the_walkaround_as_the_car_drives_through', true, false,
        'arrival_arch (default 0, 1 at the twin depot): the arrival inspection arch does the perimeter walkaround as a '
        || 'machine''s step (digital, 0.5 min, performed_by arrival_arch), still required. Pre-image 0851_pre. V2 probe '
        || 'at apply (rolled back): ' || COALESCE((SELECT result::text FROM _0851_probe_result LIMIT 1), 'no result'), now());
COMMIT;

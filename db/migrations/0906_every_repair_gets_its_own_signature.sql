-- migration-version: PENDING
-- migration-name:    0906_every_repair_gets_its_own_signature
--
-- 0906  **Every repair gets a technician's signature of its own, a no undoes only the repair it is about, and a car stays
--       as long as a question about one of its repairs is open. Under the switch of 0872, which is 1 at the twin depot.**
--
-- WHY. A repaired car leaves only when a technician has signed (0753, Chase's rule 9). 0753 was written for one repair a
--   visit: one question, one answer. With the switch no_car_works_with_an_open_fault (0872) a visit can carry more than
--   one: a fault comes on the drive home, the car breaks down in the yard, the arch at the gate finds damage. Two
--   independent readers (2027-01-01 and 02) found what one question a visit then does:
--   (a) A car that was repaired and signed for, and then had a second repair on the same visit, left with the first
--       signature. The same when the second repair was done while the first question was still open: nobody asked about
--       the second one.
--   (b) A technician who says no puts every repair of the visit back to open, also one that was signed for before.
--   (c) The test before a departure reads the car's open visit. When another visit is written in the same stay (the wash
--       triage does it for a car that has finished its charge), the repair stays on the closed one, and the car could
--       leave while the question about it was still open. A no to it then reached nothing, because the visit was closed.
--   (d) A job that is reported finished before its planned end was written down as done at its planned end, which was
--       still to come. A signature for it then also counted for a repair that was done before that time.
--
-- §1 WHAT THIS DOES, with the switch of 0872 at 1.
--   (a) A question counts for a repair only if it was asked when that repair was done, or later
--       (public.ottoq_signed_after, on the run's clock). The trigger that puts the question
--       (public.ottoq_ask_repair_green_light) therefore puts one for each repair. Two repairs that are done at the same
--       time still share one. A car leaves when every repair on its open visit has a signature that counts for it and no
--       question is open, whichever visit it was asked on (public.ottoq_unsigned_repairs). The test before a departure
--       (public.ottoq_departure_clear) and the list that explains it (public.ottoq_departure_open_items) both ask that.
--   (b) A no undoes the repairs its question is about, and no other (public.ottoq_question_is_about): those that were
--       done when it was asked and that no earlier question, signed or still open, already counts for.
--   (c) If the visit of a declined repair is closed, the repair goes on the visit that is open now.
--   (d) A job that is reported finished before its planned end is done when the car leaves the bay
--       (twin.ottoq_sim_advance_service_flow). In the twin nobody reports that by himself: there a car leaves the bay at
--       its planned end or after it.
--   (e) The log entry of twin.ottoq_sim_departure_recheck says "in the yard" for a car that is parked there, and no
--       longer "at the gate" for every car that is not at a charger. Its number card_work_at_the_gate goes on counting
--       both.
--
-- §2 OFF. With the switch of 0872 at 0 one question serves the visit, a no undoes all its repairs, and no car in the yard
--   is read, as before. THE SWITCH IS 1 AT THE TWIN DEPOT SINCE 2027-01-02 (Chase's go-ahead): there this file acts from
--   the minute it is applied. It has no switch of its own, because it only makes 0872 and 0753 do what they say. It
--   refuses while a run is live or paused: a car whose second repair was done without a question before the apply would
--   wait for one that nobody puts.
--
-- §3 WHAT THIS DOES NOT DO. It does not change the order at the service bays: a car without a repair still goes before
--   one with a repair where Chase's order of 2026-10-17 says so (bay_order_uptime_first), and a routine job that has
--   waited longer can still go first. It leaves a visit's urgency and its leaving time alone when a repair joins it: the
--   service bays are not given out by them, and at the chargers it would cost a repaired car that has to leave soon its
--   place. Faults that are put right at the charging post (a camera that is cleaned, a computer that is started again, a
--   tire that is looked at) close without a signature, as before: whether they need one is a question for Chase. A
--   technician's delay in the twin is drawn as before, so a second signature takes the car up to an hour more. A question
--   that runs out without an answer (after two hours in the twin) is not put again, as before.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back, with the switch of 0872 at 0 and at 1.
--   One repair, its question and its signature. The same repair again an hour later, because the car broke down again,
--   with the second question open, run out and signed. Two jobs done ten minutes apart, answered in six ways: only the
--   first signed, only the second, both, the first signed and a no to the second, a no to the first, and that one done
--   again with a no to the second. Two jobs done at the same time, and a no to both. A second visit that the twin's own
--   writer writes while the question is open, with a yes and with a no. A job that is reported finished 70 minutes early.
--   And the recheck's log entry for a car at the gate and for one in the yard. The app's and the service's roles may run
--   what the test before a departure asks.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: with the switch of 0872 at 0 every new branch is
--   the old one. Where it is 1, who applies this file certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0906_pre'; DROP FUNCTION
--   public.ottoq_unsigned_repairs(uuid,uuid), public.ottoq_question_is_about(uuid,text),
--   public.ottoq_signed_after(uuid,timestamptz,text); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0906_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0906 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0906 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_ask_repair_green_light()'))
     IS DISTINCT FROM 'dc4719673781fd232e78611d6af8c147' THEN
    RAISE EXCEPTION '0906 P1: public.ottoq_ask_repair_green_light() is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_reopen_declined_repair()'))
     IS DISTINCT FROM '2e4541daf9ff76a4e811937b12332a9a' THEN
    RAISE EXCEPTION '0906 P1: public.ottoq_reopen_declined_repair() is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)'))
     IS DISTINCT FROM '01df6c1d11252c490dc184f7ffe4c946' THEN
    RAISE EXCEPTION '0906 P1: public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)'))
     IS DISTINCT FROM 'febdbdd33e9d9ba19ec815237f081e9f' THEN
    RAISE EXCEPTION '0906 P1: public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)'))
     IS DISTINCT FROM '7675f6df9cfd6ee7a433e2fdcb63ca8e' THEN
    RAISE EXCEPTION '0906 P1: twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)'))
     IS DISTINCT FROM '1f7de33b78aa3a78228b8fae88bfe4fc' THEN
    RAISE EXCEPTION '0906 P1: twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_unsigned_repairs(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_question_is_about(uuid,text)') IS NOT NULL
     OR to_regprocedure('public.ottoq_signed_after(uuid,timestamptz,text)') IS NOT NULL THEN
    RAISE EXCEPTION '0906 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0906_%') THEN
    RAISE EXCEPTION '0906 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0906_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_ask_repair_green_light()',
                    'public.ottoq_reopen_declined_repair()',
                    'public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)',
                    'public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)',
                    'twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)',
                    'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)']) AS f;

-- ── was this question asked when the repair was done, or later? True while the switch of 0872 is 0, and true for a repair without a time ──
CREATE FUNCTION public.ottoq_signed_after(p_sim_run_id uuid, p_asked_at timestamptz, p_done_at text) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 OR NULLIF(p_done_at, '') IS NULL THEN true
              ELSE COALESCE(p_asked_at >= p_done_at::timestamptz, false) END
$fn$;
COMMENT ON FUNCTION public.ottoq_signed_after(uuid, timestamptz, text) IS
  '0906: whether a technician''s question was asked when a repair was done or later, on the run''s clock, so that its answer counts for this repair and not for one before it. Always true while no_car_works_with_an_open_fault is 0.';
REVOKE ALL ON FUNCTION public.ottoq_signed_after(uuid, timestamptz, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_signed_after(uuid, timestamptz, text) TO anon, authenticated, service_role;   -- public.ottoq_departure_clear runs with the rights of its caller, and every role may call it

-- ── is this question about a repair that was done at this time? It was asked then or later, and no earlier question, signed or still open, counts for that repair ──
CREATE FUNCTION public.ottoq_question_is_about(p_approval_id uuid, p_done_at text) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT public.ottoq_signed_after(a.sim_run_id, a.requested_at, p_done_at)
         AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals b
                          WHERE b.vehicle_id = a.vehicle_id AND b.sim_run_id = a.sim_run_id AND b.approval_type = 'tech_greenlight' AND b.approval_id <> a.approval_id
                            AND b.status IN ('pending', 'approved') AND b.requested_at <= a.requested_at AND b.requested_at >= NULLIF(p_done_at, '')::timestamptz)
    FROM public.ottoq_ops_approvals a WHERE a.approval_id = p_approval_id
$fn$;
COMMENT ON FUNCTION public.ottoq_question_is_about(uuid, text) IS
  '0906: whether a technician''s question is the one about a repair that was done at this time: asked then or later, and no earlier question of the run, signed or still open, counts for it. public.ottoq_reopen_declined_repair asks it, so that a no undoes this repair and no other.';
REVOKE ALL ON FUNCTION public.ottoq_question_is_about(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_question_is_about(uuid, text) TO service_role;

-- ── the repairs of a car that still wait for a signature. No row while the switch of 0872 is 0: then 0753's own rule stands, one signature for the visit ──
CREATE FUNCTION public.ottoq_unsigned_repairs(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS TABLE (visit_id uuid, svc text)
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT DISTINCT x.visit_id, x.svc
    FROM (-- a repair that is done on an open visit and that no signature counts for
          SELECT n.visit_id, g->>'svc' AS svc
            FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) g
           WHERE n.vehicle_id = p_vehicle_id AND n.sim_run_id IS NOT DISTINCT FROM p_sim_run_id AND n.status IN ('open', 'in_progress')
             AND COALESCE((g->>'requires_tech_greenlight')::boolean, false) AND COALESCE(g->>'status', 'pending') = 'done'
             AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals a
                              WHERE a.vehicle_id = p_vehicle_id AND a.sim_run_id IS NOT DISTINCT FROM p_sim_run_id AND a.approval_type = 'tech_greenlight' AND a.status = 'approved'
                                AND a.created_at >= n.created_at AND public.ottoq_signed_after(p_sim_run_id, a.requested_at, g->>'done_at'))
          UNION ALL
          -- a question that nobody has answered, also when its visit was closed by another one in the same stay
          SELECT a.visit_id, a.payload->>'svc'
            FROM public.ottoq_ops_approvals a
           WHERE a.vehicle_id = p_vehicle_id AND a.sim_run_id IS NOT DISTINCT FROM p_sim_run_id AND a.approval_type = 'tech_greenlight' AND a.status = 'pending') x
   WHERE COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1 AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'repair_needs_its_green_light', 0), 0) >= 1
$fn$;
COMMENT ON FUNCTION public.ottoq_unsigned_repairs(uuid, uuid) IS
  '0906: the repairs of a car that still wait for a technician''s signature: done on an open visit without one that counts for them, or with a question that is still open. The test before a departure and the list that explains it ask this. No row while no_car_works_with_an_open_fault or repair_needs_its_green_light is 0.';
REVOKE ALL ON FUNCTION public.ottoq_unsigned_repairs(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_unsigned_repairs(uuid, uuid) TO anon, authenticated, service_role;   -- as above

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0906_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0906_patch VALUES
(1, 'public.ottoq_ask_repair_green_light()',
$o$    -- one question at a time for the car, and none once one made since this visit opened was approved
$o$,
$n$    -- one question at a time for the car, and none once one made since this visit opened was approved
    -- 0906: with the switch of 0872 that is so for each repair: a question that was asked before this one was done is about another
$n$),
(2, 'public.ottoq_ask_repair_green_light()',
$o$                             AND (ap.status = 'pending' OR (ap.status = 'approved' AND ap.created_at >= NEW.created_at)));
$o$,
$n$                             AND (ap.status = 'pending' OR (ap.status = 'approved' AND ap.created_at >= NEW.created_at))
                             AND public.ottoq_signed_after(NEW.sim_run_id, ap.requested_at, v_a ->> 'done_at'));   -- 0906
$n$),
(3, 'public.ottoq_reopen_declined_repair()',
$o$DECLARE v_atoms jsonb; v_new jsonb := '[]'::jsonb; v_a jsonb; v_n int := 0;
$o$,
$n$DECLARE v_atoms jsonb; v_new jsonb := '[]'::jsonb; v_a jsonb; v_n int := 0;
        v_own boolean := COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1;   -- 0906
$n$),
(4, 'public.ottoq_reopen_declined_repair()',
$o$  IF v_atoms IS NULL THEN
    RETURN NULL;
  END IF;
$o$,
$n$  IF v_atoms IS NULL THEN
    -- 0906: the visit was closed while the question was open, because another one was written in the same stay. What the technician declined goes on the visit that is open now
    IF v_own THEN
      BEGIN
        UPDATE public.ottoq_visit_needs n SET atoms = n.atoms || d.atoms
          FROM (SELECT jsonb_agg((x.a - 'done_at' - 'closed_at' - 'started_at' - 'ends_at' - 'performed_by')
                                 || jsonb_build_object('status', 'pending', 'carried', true, 'carried_from_visit', o.visit_key,
                                      'reopened', COALESCE(x.a -> 'reopened', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                                          'at', NEW.decided_at, 'reason', 'green_light_declined', 'approval_id', NEW.approval_id,
                                          'decided_by', NEW.decided_by, 'done_at', x.a -> 'done_at'))) ORDER BY x.k) AS atoms
                  FROM public.ottoq_visit_needs o CROSS JOIN LATERAL jsonb_array_elements(o.atoms) WITH ORDINALITY AS x(a, k)
                 WHERE o.visit_id = NEW.visit_id AND COALESCE((x.a ->> 'requires_tech_greenlight')::boolean, false)
                   AND COALESCE(x.a ->> 'status', 'pending') = 'done' AND public.ottoq_question_is_about(NEW.approval_id, x.a ->> 'done_at')) d
         WHERE d.atoms IS NOT NULL
           AND n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m
                              WHERE m.vehicle_id = NEW.vehicle_id AND m.sim_run_id = NEW.sim_run_id AND m.status IN ('open', 'in_progress')
                              ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '0906 a declined repair onto the open visit (vehicle %): % %', NEW.vehicle_id, SQLSTATE, SQLERRM;
      END;
    END IF;
    RETURN NULL;
  END IF;
$n$),
(5, 'public.ottoq_reopen_declined_repair()',
$o$    IF COALESCE((v_a ->> 'requires_tech_greenlight')::boolean, false) AND COALESCE(v_a ->> 'status', 'pending') = 'done' THEN
$o$,
$n$    IF COALESCE((v_a ->> 'requires_tech_greenlight')::boolean, false) AND COALESCE(v_a ->> 'status', 'pending') = 'done'
       AND (NOT v_own OR public.ottoq_question_is_about(NEW.approval_id, v_a ->> 'done_at')) THEN   -- 0906: only what the question is about
$n$),
(6, 'public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)',
$o$                                     AND ap.status = 'approved' AND ap.created_at >= vg.created_at)))
$o$,
$n$                                     AND ap.status = 'approved' AND ap.created_at >= vg.created_at)))
     -- 0906: and, with the switch of 0872, each repair has a signature of its own and no question is open, whichever visit it was asked on
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_unsigned_repairs(p_sim_run_id, v.id))
$n$),
(7, 'public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)',
$o$                          AND ap.status = 'approved' AND ap.created_at >= vg.created_at)
$o$,
$n$                          AND ap.status = 'approved' AND ap.created_at >= vg.created_at)
       AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1   -- 0906: else the next rows say it, repair by repair
    UNION ALL
    SELECT 7, jsonb_build_object('kind', 'repair_needs_green_light', 'visit_id', u.visit_id, 'svc', u.svc)
      FROM public.ottoq_unsigned_repairs(p_sim_run_id, p_vehicle_id) u   -- 0906
$n$),
(8, 'twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)',
$o$    v_end_ts := COALESCE((v_rec.config->>'service_ends_at')::timestamptz, p_sim_clock_now);
$o$,
$n$    v_end_ts := COALESCE((v_rec.config->>'service_ends_at')::timestamptz, p_sim_clock_now);
    -- 0906: with the switch of 0872 a job that was reported finished before its planned end is done now, and not at a time still to come
    IF v_end_ts > p_sim_clock_now AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1 THEN v_end_ts := p_sim_clock_now; END IF;
$n$),
(9, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$'when', CASE WHEN v_rec0.state LIKE 'charging%' THEN 'charging' ELSE 'at the gate' END));
$o$,
$n$'when', CASE WHEN v_rec0.state LIKE 'charging%' THEN 'charging' WHEN v_rec0.state = 'staged_awaiting_service' THEN 'in the yard' ELSE 'at the gate' END));   -- 0906
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0906_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0906 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0906 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0906_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0906_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0906_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0906 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0906_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'no_car_works_with_an_open_fault'; c_by constant text := '0906 self-test';
  i integer; v_run uuid; v_depot uuid; v_car uuid; v_clock timestamptz; v_visit uuid; v_new uuid; v_way text; v_path text := current_setting('search_path'); v jsonb; v_res jsonb := '{}'::jsonb; v_on jsonb; v_off jsonb;
  c_charge constant jsonb := '[{"svc": "charge", "status": "pending", "must_do": true, "est_min": 40}]';
  c_repair constant jsonb := '{"svc": "fault_repair", "status": "pending", "must_do": true, "deferrable": false, "est_min": 60, "requires_bay": "service_bay", "requires_tech_greenlight": true}';
  c_second constant jsonb := '{"svc": "sensor_calibration", "status": "pending", "must_do": true, "deferrable": false, "est_min": 45, "requires_bay": "service_bay", "requires_tech_greenlight": true}';
BEGIN
  IF EXISTS (SELECT 1 FROM (VALUES ('authenticated'), ('service_role'), ('anon')) r(who) CROSS JOIN (VALUES ('public.ottoq_signed_after(uuid,timestamptz,text)'), ('public.ottoq_unsigned_repairs(uuid,uuid)')) f(fn)
              WHERE has_function_privilege(r.who, 'public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)', 'EXECUTE') AND NOT has_function_privilege(r.who, f.fn, 'EXECUTE')) THEN
    RAISE EXCEPTION '0906 V3: a role may ask whether a car may leave and not run what that asks'; END IF;
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status NOT IN ('running', 'paused') AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = n.sim_run_id AND w.vehicle_id = n.vehicle_id WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0906_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  SELECT x.id INTO v_car FROM public.vehicles x JOIN public.ottoq_vehicle_wear w ON w.vehicle_id = x.id AND w.sim_run_id = v_run JOIN public.vehicle_need_profile p ON p.vehicle_id = x.id
   WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.is_active AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = x.id AND n.sim_run_id = v_run) AND NOT public.ottoq_tire_job_owed(x.id, v_clock)
     AND NOT public.ottoq_owner_departure_blocked(x.id, v_run, v_clock) ORDER BY x.id LIMIT 1;
  IF v_car IS NULL THEN INSERT INTO _0906_selftest VALUES ('{"ran": false, "why": "every car of the newest finished run owes a tire job or is kept by its owner"}'); RETURN; END IF;
  SELECT n.visit_id INTO v_visit FROM public.ottoq_visit_needs n WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1;
  FOR i IN 0..1 LOOP
    BEGIN
      v := '{}'::jsonb;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, i, c_by), ('run', v_run, 'repair_needs_its_green_light', 1, c_by)
        ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value, updated_by = EXCLUDED.updated_by;
      -- a full car that owes nothing, whatever the last demo left on it
      UPDATE public.vehicle_need_profile SET brake_wear_pct = 0, exterior_soil_level = 0, cabin_condition = 'clean', last_wash_at = v_clock, last_deep_clean_at = v_clock, last_calibration_at = v_clock, software_version = sw_target_version, item_retrieval_pending = false, rider_flag_pending = false,
             km_at_last_pm = odometer_km, last_tire_rotation_at = v_clock, open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run AND vehicle_id = v_car;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = v_car;
      UPDATE public.ottoq_open_codes SET closed_at = GREATEST(since, v_clock - interval '1 hour') WHERE sim_run_id = v_run AND vehicle_id = v_car AND closed_at IS NULL;
      UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status IN ('pending', 'approved');
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND visit_id <> v_visit AND status IN ('open', 'in_progress');
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service', current_soc = 100, config = (config - 'exception' - 'flagged_issue' - 'flagged_issue_type' - 'bay_need' - 'repair_before_charge') || '{"svc_step": "need_charge"}' WHERE id = v_car;
      -- (1) one repair: asked, and after the signature the car may leave. What is written down: questions asked, and whether the car may leave
      UPDATE public.ottoq_visit_needs SET status = 'in_progress', meta = COALESCE(meta, '{}'::jsonb) - 'card_work', atoms = jsonb_build_array(c_repair) WHERE visit_id = v_visit;
      UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair || jsonb_build_object('status', 'done', 'done_at', v_clock)) WHERE visit_id = v_visit;
      v := v || jsonb_build_object('one', jsonb_build_array((SELECT count(*) FROM public.ottoq_ops_approvals a WHERE a.vehicle_id = v_car AND a.status = 'pending'), public.ottoq_departure_clear(v_car, v_run, v_clock, true)));
      UPDATE public.ottoq_ops_approvals SET status = 'approved', decided_at = v_clock + interval '20 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending';
      v := v || jsonb_build_object('one_signed', public.ottoq_departure_clear(v_car, v_run, v_clock, true));
      -- (2) the car breaks down again, and the repair is done again an hour later
      UPDATE public.vehicles SET config = config || '{"exception": {"fault_class": "0906 self-test", "severity": "major"}}' WHERE id = v_car;
      PERFORM ottoq.ottoq_add_fault_repair(v_run, v_depot, v_car, v_clock + interval '30 minutes');
      UPDATE public.vehicles SET config = config - 'exception' WHERE id = v_car;
      UPDATE public.ottoq_visit_needs n SET atoms = (SELECT jsonb_agg(a || jsonb_build_object('status', 'done', 'done_at', v_clock + interval '1 hour', 'requires_tech_greenlight', true)) FROM jsonb_array_elements(n.atoms) a) WHERE n.visit_id = v_visit;
      v := v || jsonb_build_object('again', jsonb_build_array((SELECT count(*) FROM public.ottoq_ops_approvals a WHERE a.vehicle_id = v_car AND a.status = 'pending'), public.ottoq_departure_clear(v_car, v_run, v_clock, true)));
      -- nobody answers the second question, and it runs out: the first signature does not stand in for it
      UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status = 'pending';
      v := v || jsonb_build_object('again_unanswered', public.ottoq_departure_clear(v_car, v_run, v_clock, true));
      UPDATE public.ottoq_ops_approvals SET status = 'pending' WHERE vehicle_id = v_car AND sim_run_id = v_run AND approval_type = 'tech_greenlight' AND status = 'expired' AND requested_at = v_clock + interval '1 hour';
      UPDATE public.ottoq_ops_approvals SET status = 'approved', decided_at = v_clock + interval '80 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending';
      v := v || jsonb_build_object('again_signed', public.ottoq_departure_clear(v_car, v_run, v_clock, true));
      -- (3) two jobs, the second done ten minutes after the first and before anybody has signed. What is written down after each way to answer: may the car leave, what the list says it waits for, how the first and the second job stand, and how many questions are open
      FOREACH v_way IN ARRAY ARRAY['yes, -', '-, yes', 'yes, yes', 'yes, no', 'no, -', 'no, again, no'] LOOP
        UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status IN ('pending', 'approved');
        UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair, c_second) WHERE visit_id = v_visit;
        UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair || jsonb_build_object('status', 'done', 'done_at', v_clock), c_second) WHERE visit_id = v_visit;
        UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair || jsonb_build_object('status', 'done', 'done_at', v_clock), c_second || jsonb_build_object('status', 'done', 'done_at', v_clock + interval '10 minutes')) WHERE visit_id = v_visit;
        IF v_way LIKE 'yes%' THEN UPDATE public.ottoq_ops_approvals SET status = 'approved', decided_at = v_clock + interval '20 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending' AND requested_at = v_clock; END IF;
        IF v_way LIKE 'no%' THEN UPDATE public.ottoq_ops_approvals SET status = 'declined', decided_at = v_clock + interval '20 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending' AND requested_at = v_clock; END IF;
        IF v_way LIKE '%again%' THEN
          UPDATE public.ottoq_visit_needs n SET atoms = (SELECT jsonb_agg(a || CASE WHEN a->>'status' = 'pending' THEN jsonb_build_object('status', 'done', 'done_at', v_clock + interval '90 minutes') ELSE '{}'::jsonb END ORDER BY o) FROM jsonb_array_elements(n.atoms) WITH ORDINALITY z(a, o)) WHERE n.visit_id = v_visit;
        END IF;
        IF v_way LIKE '%, yes' THEN UPDATE public.ottoq_ops_approvals SET status = 'approved', decided_at = v_clock + interval '30 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending' AND requested_at = v_clock + interval '10 minutes'; END IF;
        IF v_way LIKE '%, no' THEN UPDATE public.ottoq_ops_approvals SET status = 'declined', decided_at = v_clock + interval '100 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending' AND requested_at = v_clock + interval '10 minutes'; END IF;
        v := v || jsonb_build_object(v_way, (SELECT jsonb_build_array(public.ottoq_departure_clear(v_car, v_run, v_clock, true),
                    (SELECT COALESCE(string_agg(concat_ws(' ', o->>'kind', o->>'svc'), ' + ' ORDER BY o->>'kind', o->>'svc'), '') FROM jsonb_array_elements(public.ottoq_departure_open_items(v_car, v_run, v_clock, true)) o),
                    n.atoms#>>'{0,status}', n.atoms#>>'{1,status}', (SELECT count(*) FROM public.ottoq_ops_approvals a WHERE a.vehicle_id = v_car AND a.status = 'pending')) FROM public.ottoq_visit_needs n WHERE n.visit_id = v_visit));
      END LOOP;
      -- (4) two jobs done at the same time share one question, and a no undoes both
      UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status IN ('pending', 'approved');
      UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair, c_second) WHERE visit_id = v_visit;
      UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair || jsonb_build_object('status', 'done', 'done_at', v_clock), c_second || jsonb_build_object('status', 'done', 'done_at', v_clock)) WHERE visit_id = v_visit;
      v := v || jsonb_build_object('same_time', (SELECT count(*) FROM public.ottoq_ops_approvals a WHERE a.vehicle_id = v_car AND a.status = 'pending'));
      UPDATE public.ottoq_ops_approvals SET status = 'declined', decided_at = v_clock + interval '20 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending';
      v := v || jsonb_build_object('same_time_no', (SELECT jsonb_build_array(n.atoms#>>'{0,status}', n.atoms#>>'{1,status}') FROM public.ottoq_visit_needs n WHERE n.visit_id = v_visit));
      -- (5) the twin's writer writes another visit while the question is open. What is written down: is the signature on the list, before the answer and after it, and how the repair stands on the new visit
      FOREACH v_way IN ARRAY ARRAY['approved', 'declined'] LOOP
        UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status IN ('pending', 'approved');
        UPDATE public.ottoq_visit_needs SET status = 'in_progress', atoms = jsonb_build_array(c_repair) WHERE visit_id = v_visit;
        UPDATE public.ottoq_visit_needs SET atoms = jsonb_build_array(c_repair || jsonb_build_object('status', 'done', 'done_at', v_clock)) WHERE visit_id = v_visit;
        UPDATE public.vehicles SET current_state = 'charge_complete_holding' WHERE id = v_car;
        PERFORM twin.ottoq_sim_generate_service_manifest(v_car, v_run, NULL);
        SELECT n.visit_id INTO v_new FROM public.ottoq_visit_needs n WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress') ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1;
        v := v || jsonb_build_object('new_visit_' || v_way, jsonb_build_array(v_new <> v_visit, public.ottoq_departure_open_items(v_car, v_run, v_clock, true) @> '[{"kind": "repair_needs_green_light"}]'));
        UPDATE public.ottoq_ops_approvals SET status = v_way, decided_at = v_clock + interval '20 minutes', decided_by = c_by WHERE vehicle_id = v_car AND status = 'pending';
        v := jsonb_set(v, ARRAY['new_visit_' || v_way], (v->('new_visit_' || v_way)) || jsonb_build_array(public.ottoq_departure_open_items(v_car, v_run, v_clock, true) @> '[{"kind": "repair_needs_green_light"}]',
               (SELECT COALESCE(string_agg(concat_ws(' ', a->>'status', a#>>'{reopened,0,reason}'), ' + '), 'none') FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a WHERE n.visit_id = v_new AND a->>'svc' = 'fault_repair')));
        UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND visit_id <> v_visit AND status IN ('open', 'in_progress');
      END LOOP;
      -- (6) a job that is reported finished 70 minutes before its planned end: when was it done, and when was the question asked, in minutes from now
      UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status IN ('pending', 'approved');
      UPDATE public.ottoq_visit_needs SET status = 'in_progress', atoms = jsonb_build_array(c_repair) WHERE visit_id = v_visit;
      UPDATE public.vehicles SET current_state = 'in_service_bay', config = config || jsonb_build_object('svc_step', 'servicing', 'service_done', true, 'service_ends_at', v_clock + interval '70 minutes') WHERE id = v_car;
      UPDATE public.vehicles SET last_state_change = v_clock - interval '20 minutes' WHERE id = v_car;
      PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);   -- as its callers have it
      UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;   -- who marks the work as done looks for the live run
      PERFORM twin.ottoq_sim_advance_service_flow(v_run, v_clock, 1, v_depot);
      UPDATE public.ottoq_sim_runs SET status = 'completed', ended_at = now() WHERE sim_run_id = v_run;
      PERFORM set_config('search_path', v_path, true);
      v := v || jsonb_build_object('early', (SELECT jsonb_build_array(n.atoms#>>'{0,status}', round(extract(epoch FROM (n.atoms#>>'{0,done_at}')::timestamptz - v_clock) / 60),
                    (SELECT round(extract(epoch FROM a.requested_at - v_clock) / 60) FROM public.ottoq_ops_approvals a WHERE a.vehicle_id = v_car AND a.status = 'pending')) FROM public.ottoq_visit_needs n WHERE n.visit_id = v_visit));
      UPDATE public.ottoq_ops_approvals SET status = 'expired' WHERE vehicle_id = v_car AND status = 'pending';
      -- (7) a fault that came on the drive home, read at the gate and in the yard
      INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES (v_run, v_car, 'AV-P0003', v_clock - interval '30 seconds', true, 2, 'fault_repair');
      FOREACH v_way IN ARRAY ARRAY['arrived_at_gate', 'staged_awaiting_service'] LOOP
        UPDATE public.ottoq_visit_needs SET status = 'open', atoms = c_charge, meta = COALESCE(meta, '{}'::jsonb) - 'card_work' WHERE visit_id = v_visit;
        UPDATE public.vehicles SET current_state = v_way::public.vehicle_state, current_soc = 40, config = config || '{"svc_step": "need_charge"}' WHERE id = v_car;
        PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, v_depot);
        v := v || jsonb_build_object(v_way, (SELECT c->>'when' FROM public.ottoq_events e CROSS JOIN LATERAL jsonb_array_elements(e.payload->'card_work_cars') c
                                              WHERE e.sim_run_id = v_run AND e.event_type = 'twin.departure_recheck' AND e.recorded_at >= now() AND c->>'vehicle_id' = v_car::text ORDER BY e.event_seq DESC LIMIT 1));
      END LOOP;
      RAISE EXCEPTION USING ERRCODE = 'P0906', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0906' THEN v_res := v_res || jsonb_build_object(CASE i WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  v_off := v_res->'off'; v_on := v_res->'on';
  IF v_off IS DISTINCT FROM '{"one": [1, false], "one_signed": true, "again": [0, true], "again_unanswered": true, "again_signed": true,
       "yes, -": [true, "", "done", "done", 0], "-, yes": [false, "repair_needs_green_light fault_repair + repair_needs_green_light sensor_calibration", "done", "done", 1], "yes, yes": [true, "", "done", "done", 0], "yes, no": [true, "", "done", "done", 0],
       "no, -": [false, "service_open fault_repair + service_open sensor_calibration", "pending", "pending", 0], "no, again, no": [false, "repair_needs_green_light fault_repair + repair_needs_green_light sensor_calibration", "done", "done", 1],
       "same_time": 1, "same_time_no": ["pending", "pending"], "new_visit_approved": [true, false, false, "none"], "new_visit_declined": [true, false, false, "none"], "early": ["done", 70, 70], "arrived_at_gate": null, "staged_awaiting_service": null}'::jsonb THEN RAISE EXCEPTION '0906 V3: the switch of 0872 is off and something acts: %', v_off; END IF;
  IF v_on IS DISTINCT FROM '{"one": [1, false], "one_signed": true, "again": [1, false], "again_unanswered": false, "again_signed": true,
       "yes, -": [false, "repair_needs_green_light sensor_calibration", "done", "done", 1], "-, yes": [false, "repair_needs_green_light fault_repair", "done", "done", 1], "yes, yes": [true, "", "done", "done", 0], "yes, no": [false, "service_open sensor_calibration", "done", "pending", 0],
       "no, -": [false, "repair_needs_green_light sensor_calibration + service_open fault_repair", "pending", "done", 1], "no, again, no": [false, "repair_needs_green_light fault_repair + service_open sensor_calibration", "done", "pending", 1],
       "same_time": 1, "same_time_no": ["pending", "pending"], "new_visit_approved": [true, true, false, "none"], "new_visit_declined": [true, true, false, "pending green_light_declined"], "early": ["done", 0, 0], "arrived_at_gate": "at the gate", "staged_awaiting_service": "in the yard"}'::jsonb THEN RAISE EXCEPTION '0906 V3: the switch of 0872 is on and the rule does not hold: %', v_on; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = c_by) OR EXISTS (SELECT 1 FROM public.ottoq_ops_approvals WHERE decided_by = c_by) THEN RAISE EXCEPTION '0906 V3: the self-test left something behind'; END IF;
  INSERT INTO _0906_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0906_every_repair_gets_its_own_signature', false, false,
  '0906: every repair gets a technician''s signature of its own, a no undoes only the repair it is about, and a car stays as long as a question about one of its repairs is open, under the switch of 0872 (no_car_works_with_an_open_fault). Where that is 0 nothing changes and no certification is needed. Where it is 1, who applies this file certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0906_selftest LIMIT 1), 'no result'), now());
COMMIT;

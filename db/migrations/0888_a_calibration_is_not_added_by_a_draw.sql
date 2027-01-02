-- migration-version: 20270102055316
-- migration-name:    0888_a_calibration_is_not_added_by_a_draw
--
-- 0888  **The twin no longer adds a sensor calibration in a service bay because a die said so. Behind a switch, which is
--       off.**
--
-- WHY (CLAUDE.md rule 15: more than two or three cars a day in the service bays is a defect to find). When a sensor clean
--   is unsure, the twin throws a die for the technician's look: needed, not needed, or "escalate". Escalate adds a
--   calibration of 30 minutes in a service bay. Nothing measured that need: a calibration is due by the car's driving
--   hours (sensor_calibration_h 250), and that rule stays. In the lab the die sent 3 to 5 cars into the two bays in a day
--   and a half (lab/research/p4_max_throughput/p4_upkeep.sql, header).
--
-- §1 WHAT THIS DOES. With the switch triage_no_calibration_by_draw at 1 "escalate" adds no calibration. The clean itself
--   is still done, and the look is recorded as before.
--
-- §2 OFF. With the switch at 0 the condition beside the old one is true.
--
-- §3 WHAT THIS DOES NOT DO. This step runs only where the twin feeds the depot. At a real depot a person looks, and a
--   person can still ask for a calibration. A deep clean that a look at the cabin adds, and a repair that a look at the
--   body holds for a technician's word, stay as they are. RULE 9: no need that something measured is dropped.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: the same look at an unsure sensor clean on the
--   newest visit of every car. With the switch at 0 some looks add a calibration, with it at 1 none does, and the looks
--   themselves say the same.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0888_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('triage_no_calibration_by_draw'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key
--   IN ('triage_no_calibration_by_draw'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0888_%'.
--
-- APPLIED 2027-01-02 at 05:53:16 UTC (11:53 PM CT on 2027-01-01), ledger 20270102055316, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 a029da096952e520985ab99bd9c7c1be1fcf434b1926e2bf1a8f5f6fb9d611d0,
--   10159 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0888 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0888 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_visit_atoms(uuid,timestamptz)'))
     IS DISTINCT FROM '807b32f1a87ab6aa92956192f1548537' THEN
    RAISE EXCEPTION '0888 P1: twin.ottoq_sim_advance_visit_atoms(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0888_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('triage_no_calibration_by_draw')) THEN
    RAISE EXCEPTION '0888 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0888_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_advance_visit_atoms(uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('triage_no_calibration_by_draw', '0888 (CLAUDE.md rule 15): at 1 the twin''s draw for a technician''s unsure look at a sensor clean adds no sensor calibration in a service bay; the clean is still done, and calibrations come from the car''s driving hours alone. At 0 the draw can add one, as before. Twin only.', 0, 0, 1, 'ottoq_sim_advance_visit_atoms', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0888_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0888_patch VALUES
(1, 'twin.ottoq_sim_advance_visit_atoms(uuid,timestamptz)',
$o$ELSIF v_a->>'svc' = 'sensor_clean' THEN$o$,
$n$ELSIF v_a->>'svc' = 'sensor_clean'
                  AND COALESCE(ottoq_policy_get(p_sim_run_id, 'triage_no_calibration_by_draw', 0), 0) < 1 THEN$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0888_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0888 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0888 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0888_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0888_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0888_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0888 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0888_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'triage_no_calibration_by_draw'; v_run uuid; v_clock timestamptz; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT n.vehicle_id) FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) >= 12 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0888_selftest VALUES ('{"ran": false, "why": "no finished run with visits of twelve cars"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0888 self-test');
      -- the newest visit of each car is open: on it a look that has just ended, and a sensor clean it was to decide
      UPDATE public.ottoq_visit_needs n
         SET status = 'open', atoms = COALESCE((SELECT jsonb_agg(a) FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' NOT IN ('triage_check', 'sensor_clean', 'sensor_calibration')), '[]'::jsonb)
                     || jsonb_build_array(jsonb_build_object('svc', 'triage_check', 'status', 'in_progress', 'est_min', 3, 'concurrency', 'cabin', 'started_at', v_clock - interval '4 minutes', 'ends_at', v_clock - interval '1 minute'),
                                          jsonb_build_object('svc', 'sensor_clean', 'must_do', true, 'deferrable', true, 'est_min', 5, 'concurrency', 'exterior', 'confidence', 0.05, 'confirm_required', true))
       WHERE n.visit_id IN (SELECT DISTINCT ON (m.vehicle_id) m.visit_id FROM public.ottoq_visit_needs m WHERE m.sim_run_id = v_run ORDER BY m.vehicle_id, m.created_at DESC, m.visit_key DESC);
      PERFORM twin.ottoq_sim_advance_visit_atoms(v_run, v_clock);
      SELECT jsonb_build_object('looks', count(*) FILTER (WHERE a->>'svc' = 'sensor_clean' AND a ? 'triage_verdict'), 'escalated', count(*) FILTER (WHERE a->>'svc' = 'sensor_clean' AND a->>'triage_verdict' = 'escalate'),
                                'calibrations_added', count(*) FILTER (WHERE a->>'svc' = 'sensor_calibration' AND (a->>'from_escalation')::boolean)) INTO v
        FROM public.ottoq_visit_needs n, jsonb_array_elements(n.atoms) a WHERE n.sim_run_id = v_run AND n.status IN ('open', 'in_progress');
      RAISE EXCEPTION USING ERRCODE = 'P0888', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0888' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF (v_res#>>'{off,escalated}')::integer = 0 OR v_res#>'{off,calibrations_added}' IS DISTINCT FROM v_res#>'{off,escalated}' OR (v_res#>>'{on,calibrations_added}')::integer <> 0
     OR v_res#>'{on,escalated}' IS DISTINCT FROM v_res#>'{off,escalated}' OR v_res#>'{on,looks}' IS DISTINCT FROM v_res#>'{off,looks}' THEN
    RAISE EXCEPTION '0888 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0888 V3: the self-test left something behind'; END IF;
  INSERT INTO _0888_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0888_a_calibration_is_not_added_by_a_draw', false, false,
  '0888: the twin''s draw for an unsure look adds no sensor calibration, behind the switch triage_no_calibration_by_draw, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0888_selftest LIMIT 1), 'no result'), now());
COMMIT;

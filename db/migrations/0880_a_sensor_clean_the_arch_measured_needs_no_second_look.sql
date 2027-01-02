-- migration-version: 20270102053803
-- migration-name:    0880_a_sensor_clean_the_arch_measured_needs_no_second_look
--
-- 0880  **A sensor clean that the arrival arch measured is done. A technician's unsure look no longer strikes it off.
--       Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rule 9: a needed service is never skipped). A car's visit may already hold a sensor clean that the
--   observer was unsure of (confidence 0.40 to 0.75). Such an item waits for a technician's look, and in the twin that
--   look is a draw, which can say "not needed". The arrival arch then measures the dirt and finds the clean needed
--   (0858). It marks the item as measured but leaves it waiting for the look. So a measured need can be struck off by a
--   draw. In the lab that happened to 9 of 879 measured cleans, and those cars left with dirty sensors
--   (lab/research/p4_max_throughput/p4_fair.sql, item 3).
--
-- §1 WHAT THIS DOES. With the switch arch_sensor_clean_is_certain at 1, public.ottoq_arch_raise_needs takes the question
--   mark off a sensor clean it has measured. The clean can then start at once, and a car with nothing else to look at
--   gets no three-minute look. RULE 9: a need becomes certain; none is dropped.
--
-- §2 OFF. With the switch at 0 an empty object is added to the item, which leaves it as it is.
--
-- §3 WHAT THIS DOES NOT DO. Cleans that the arch adds itself were certain before (0858). A cosmetic repair that the arch
--   confirms still waits for its look: the owner decides on it (0858 §2). Without an arch nothing changes.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: an unsure sensor clean on a visit, and the arch's
--   reading of the car. It is marked as measured both times. With the switch at 0 it still waits for a look, with it at 1
--   it does not.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0880_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('arch_sensor_clean_is_certain'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('arch_sensor_clean_is_certain'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0880_%'.
--
-- APPLIED 2027-01-02 at 05:38:03 UTC (11:38 PM CT on 2027-01-01), ledger 20270102053803, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 a12b9120163f90de72aaecee8a62d318dcfc31f147b2d4bf1a77e8ddb15e505e,
--   9802 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0880 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0880 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_arch_raise_needs(uuid)'))
     IS DISTINCT FROM 'a6575c21a73d23f7a5c02b699a900251' THEN
    RAISE EXCEPTION '0880 P1: public.ottoq_arch_raise_needs(uuid) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0880_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('arch_sensor_clean_is_certain')) THEN
    RAISE EXCEPTION '0880 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0880_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_arch_raise_needs(uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('arch_sensor_clean_is_certain', '0880 (CLAUDE.md rule 9): at 1 a sensor clean that the arrival arch measured waits for no second look (confirm_required false), so it cannot be struck off. At 0 an unsure one still waits for the look, as before. It acts only where arch_measured_needs is on.', 0, 0, 1, 'ottoq_arch_raise_needs', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0880_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0880_patch VALUES
(1, 'public.ottoq_arch_raise_needs(uuid)',
$o$x.e || jsonb_build_object('must_do', true) || v_mark$o$,
$n$x.e || jsonb_build_object('must_do', true) || v_mark
                              || CASE WHEN f ->> 'svc' = 'sensor_clean'
                                       AND COALESCE(public.ottoq_policy_get(g.sim_run_id, 'arch_sensor_clean_is_certain', 0), 0) >= 1
                                      THEN '{"confirm_required": false}'::jsonb ELSE '{}'::jsonb END$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0880_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0880 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0880 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0880_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0880_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0880_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0880 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0880_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'arch_sensor_clean_is_certain'; v_run uuid; v_pass uuid; v_visit uuid; v_on integer; v jsonb; v_act jsonb; v_res jsonb;
BEGIN
  SELECT g.sim_run_id, g.pass_id, g.visit_id INTO v_run, v_pass, v_visit
    FROM public.ottoq_sim_runs r JOIN public.ottoq_gate_passes g ON g.sim_run_id = r.sim_run_id AND g.direction = 'in' AND g.visit_id IS NOT NULL AND g.readings->>'exterior_soil' IS NOT NULL
   WHERE r.status <> 'running' ORDER BY r.started_at DESC, g.passed_at DESC, g.pass_id LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0880_selftest VALUES ('{"ran": false, "why": "no finished run with an arrival that the arch read"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'arrival_arch', 'arch_measured_needs', 'sensor_soil_threshold');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0880 self-test'),
        ('run', v_run, 'arrival_arch', 1, '0880 self-test'), ('run', v_run, 'arch_measured_needs', 1, '0880 self-test'), ('run', v_run, 'sensor_soil_threshold', 0, '0880 self-test');
      UPDATE public.ottoq_visit_needs SET status = 'open', atoms = '[{"svc": "sensor_clean", "must_do": true, "deferrable": true, "est_min": 5, "concurrency": "exterior", "confidence": 0.5, "confirm_required": true}]' WHERE visit_id = v_visit;
      v_act := public.ottoq_arch_raise_needs(v_pass);
      SELECT jsonb_build_object('acted', v_act->'acted', 'cleans', count(*), 'waits_for_a_look', bool_or((a->>'confirm_required')::boolean), 'measured', bool_and(a ? 'measured_by')) INTO v
        FROM public.ottoq_visit_needs n, jsonb_array_elements(n.atoms) a WHERE n.visit_id = v_visit AND a->>'svc' = 'sensor_clean';
      RAISE EXCEPTION USING ERRCODE = 'P0880', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0880' THEN v_res := COALESCE(v_res, '{}'::jsonb) || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"acted": true, "cleans": 1, "measured": true, "waits_for_a_look": true}'::jsonb OR v_res->'on' IS DISTINCT FROM '{"acted": true, "cleans": 1, "measured": true, "waits_for_a_look": false}'::jsonb THEN
    RAISE EXCEPTION '0880 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0880 V3: the self-test left something behind'; END IF;
  INSERT INTO _0880_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0880_a_sensor_clean_the_arch_measured_needs_no_second_look', false, false,
  '0880: a sensor clean the arrival arch measured waits for no second look, behind the switch arch_sensor_clean_is_certain, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0880_selftest LIMIT 1), 'no result'), now());
COMMIT;

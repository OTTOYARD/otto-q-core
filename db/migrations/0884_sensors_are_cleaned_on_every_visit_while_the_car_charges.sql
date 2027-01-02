-- migration-version: 20270102053905
-- migration-name:    0884_sensors_are_cleaned_on_every_visit_while_the_car_charges
--
-- 0884  **Every arriving car gets its sensors cleaned while it charges, not only a car whose sensors are over the line.
--       Behind a switch, which is off.**
--
-- WHY. A car is called home when the dirt on its sensors reaches sensor_soil_threshold (0.35). The arrival arch asks for
--   a clean from the same line. So a car that comes home at 0.30 to charge leaves with 0.30, and a few hours later it is
--   called back for its sensors alone. A clean takes a technician five minutes at the charging post, while the car
--   charges anyway. The lab's played days clean on every visit (lab/research/p4_max_throughput/p4_fair.sql, item 3).
--
-- §1 WHAT THIS DOES. With the switch sensor_clean_every_visit at 1 the arrival arch finds a sensor clean needed on every
--   arrival that it has a reading for. The clean is done at the post, by the technician who does it today (CLAUDE.md,
--   "THE WASH BAY IS EXTERIOR ONLY"). The line for a trip home stays at 0.35. RULE 9: work is added, none is dropped.
--   RULE 15: no car goes to a service bay for it.
--
-- §2 OFF. With the switch at 0 the same reading is compared with the same line.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. It costs five minutes of a technician for each visit; on a finished lab day (run
--   03222382-8fde-49d0-82c3-ea3451152769, 116 cars, simulation only) all 268 arrivals got one, 52 with the line at 0.35,
--   and 266 of 270 began during the charge. A clean sets the dirt to 0, and the two rules that ask for a wash by dirt
--   read the same number (0.50 in the call ladder, 0.75 at the arch), so from then on washes come from the calendar. It
--   needs the arrival arch: arrival_arch and arch_measured_needs, both 1 at the twin depot. A car that stands in the
--   depot when a run starts did not pass the arch and gets none.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3, rolled back: a reading of 0.10 finds nothing with the switch at 0 and a clean
--   with it at 1; a reading over the line finds one both times; no reading finds nothing both times; a reading of 0.80
--   still asks for a wash.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0884_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('sensor_clean_every_visit'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('sensor_clean_every_visit'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0884_%'.
--
-- APPLIED 2027-01-02 at 05:39:05 UTC (11:39 PM CT on 2027-01-01), ledger 20270102053905, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 09449669a4560eb2c46dabfe4c55397f068aff2b4d4ba704eca315b699029361,
--   9467 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed and was rolled back (it needs no run).
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0884 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0884 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_arch_found_needs(jsonb,uuid)'))
     IS DISTINCT FROM '2b357cd0dda888b19917b66774af7c3a' THEN
    RAISE EXCEPTION '0884 P1: public.ottoq_arch_found_needs(jsonb,uuid) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0884_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('sensor_clean_every_visit')) THEN
    RAISE EXCEPTION '0884 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0884_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_arch_found_needs(jsonb,uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('sensor_clean_every_visit', '0884: at 1 the arrival arch asks for a sensor clean on every arrival it has a reading for; the car is cleaned at the post while it charges. At 0 only from sensor_soil_threshold on, as before. The line that calls a car home stays sensor_soil_threshold. It acts only where arch_measured_needs is on.', 0, 0, 1, 'ottoq_arch_found_needs', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0884_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0884_patch VALUES
(1, 'public.ottoq_arch_found_needs(jsonb,uuid)',
$o$AND r.soil >= public.ottoq_policy_get(p_sim_run_id, 'sensor_soil_threshold', 0.35)$o$,
$n$AND r.soil >= CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'sensor_clean_every_visit', 0), 0) >= 1 THEN 0
                                   ELSE public.ottoq_policy_get(p_sim_run_id, 'sensor_soil_threshold', 0.35) END$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0884_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0884 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0884 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0884_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0884_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0884_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0884 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0884_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'sensor_clean_every_visit'; v_run uuid; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id INTO v_run FROM public.ottoq_sim_runs r WHERE r.status <> 'running' ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0884_selftest VALUES ('{"ran": false, "why": "no finished run"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'sensor_soil_threshold');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0884 self-test'), ('run', v_run, 'sensor_soil_threshold', 0.35, '0884 self-test');
      SELECT jsonb_object_agg(t.w, (SELECT COALESCE(jsonb_agg(e->>'svc'), '[]'::jsonb) FROM jsonb_array_elements(public.ottoq_arch_found_needs(t.r, v_run)) e)) INTO v
        FROM (VALUES ('a_little', '{"exterior_soil": 0.10}'::jsonb), ('over_the_line', '{"exterior_soil": 0.36}'), ('no_reading', '{"tires": {}}'), ('very_dirty', '{"exterior_soil": 0.80}')) t(w, r);
      RAISE EXCEPTION USING ERRCODE = 'P0884', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0884' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"a_little": [], "no_reading": [], "very_dirty": ["sensor_clean", "exterior_wash"], "over_the_line": ["sensor_clean"]}'::jsonb
     OR v_res->'on' IS DISTINCT FROM '{"a_little": ["sensor_clean"], "no_reading": [], "very_dirty": ["sensor_clean", "exterior_wash"], "over_the_line": ["sensor_clean"]}'::jsonb THEN
    RAISE EXCEPTION '0884 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0884 V3: the self-test left something behind'; END IF;
  INSERT INTO _0884_selftest VALUES (v_res || jsonb_build_object('ran', true));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0884_sensors_are_cleaned_on_every_visit_while_the_car_charges', false, false,
  '0884: the arrival arch asks for a sensor clean on every arrival, behind the switch sensor_clean_every_visit, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0884_selftest LIMIT 1), 'no result'), now());
COMMIT;

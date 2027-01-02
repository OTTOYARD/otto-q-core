-- migration-version: 20270102053754
-- migration-name:    0879_a_riders_report_on_a_parked_car_asks_for_work_of_its_own
--
-- 0879  **A report of a dirty cabin on a parked car is not answered by a cleaning that was finished before the report.
--       Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rule 9, "A CAR THAT IS KNOWN TO BE DIRTY COMES HOME"; "NO CAR LEAVES WITH A SERVICE STILL NEEDED,
--   EVER"). When a report comes in while the car is parked, ottoq.ottoq_rider_flag_indepot_sweep puts the cleaning on the
--   visit the car is having. It asks only whether the visit has such a cleaning, in any state. If that cleaning was
--   finished an hour ago, the report is written onto the finished work and counts as served at the visit's next step. The
--   car then leaves with the mess that was reported. On one lab day 5 of 20 reports were ticked off like that (run
--   733cce1e, lab/research/p4_max_throughput/p4_flags.sql).
--
-- §1 WHAT THIS DOES. With the switch rider_flag_own_work at 1 only a cleaning that is still to do counts as the answer.
--   If the visit has none, the sweep adds one, as a must-do. It holds for a rider's report and for the camera's (0875).
--
-- §2 OFF. With the switch at 0 the added condition is true for every cleaning, so the answer is the one from before.
--
-- §3 WHAT THIS DOES NOT DO. A cleaning that is under way when the report comes still counts as the answer. If a visit has
--   both a finished and an open cleaning, both get the mark.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: a parked car with a finished deep clean gets a
--   report. With the switch at 0 the report is ticked off and nothing is to do. With it at 1 the visit has a new deep
--   clean to do, and the report waits for it.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0879_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('rider_flag_own_work'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('rider_flag_own_work'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0879_%'.
--
-- APPLIED 2027-01-02 at 05:37:54 UTC (11:37 PM CT on 2027-01-01), ledger 20270102053754, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 dea03e3467060336c6a3f8eb1b11bde5e3768721141b391685d81990c187e1c2,
--   10998 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0879 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0879 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '77d3b5beebc5be8fd3ee0868d37b3ce3' THEN
    RAISE EXCEPTION '0879 P1: ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0879_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('rider_flag_own_work')) THEN
    RAISE EXCEPTION '0879 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0879_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('rider_flag_own_work', '0879 (CLAUDE.md rule 9): at 1 a report of a dirty car that is parked is answered only by a cleaning that is still to do; a cleaning finished before the report does not count, and the visit gets a new one. At 0 any cleaning on the visit counts, also a finished one, as before.', 0, 0, 1, 'ottoq_rider_flag_indepot_sweep', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0879_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0879_patch VALUES
(1, 'ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz)',
$o$WHERE e->>'svc' = v_svc) INTO v_has;$o$,
$n$WHERE e->>'svc' = v_svc
                        AND (COALESCE(ottoq_policy_get(p_sim_run_id, 'rider_flag_own_work', 0), 0) < 1
                             OR COALESCE(e->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped'))) INTO v_has;$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0879_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0879 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0879 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0879_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0879_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0879_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0879 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0879_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'rider_flag_own_work'; v_run uuid; v_depot uuid; v_clock timestamptz; v_car uuid; v_visit uuid; v_on integer; v jsonb; v_res jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current, x.id, n.visit_id INTO v_run, v_depot, v_clock, v_car, v_visit
    FROM public.ottoq_sim_runs r JOIN public.ottoq_visit_needs n ON n.sim_run_id = r.sim_run_id JOIN public.vehicles x ON x.id = n.vehicle_id
   WHERE r.status <> 'running' AND x.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot')
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = r.sim_run_id AND d.status IN ('active', 'returning'))
   ORDER BY r.started_at DESC, x.id, n.created_at DESC, n.visit_key DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0879_selftest VALUES ('{"ran": false, "why": "no finished run with a visit of a car that is parked now"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0879 self-test');
      UPDATE public.ottoq_visit_needs n SET status = 'superseded' WHERE n.sim_run_id = v_run AND n.vehicle_id = v_car AND n.visit_id <> v_visit;
      UPDATE public.ottoq_visit_needs n SET status = 'open', atoms = COALESCE((SELECT jsonb_agg(a) FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' <> 'interior_deep_clean'), '[]'::jsonb)
             || jsonb_build_array(jsonb_build_object('svc', 'interior_deep_clean', 'must_do', true, 'status', 'done', 'est_min', 20, 'concurrency', 'bay', 'done_at', v_clock - interval '1 hour')) WHERE n.visit_id = v_visit;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = v_car;
      INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, raised_at_sim_clock)
      VALUES (v_run, v_car, v_depot, 'interior', 'pending', '0879 self-test', 'interior_deep_clean', v_clock - interval '1 minute');
      PERFORM ottoq.ottoq_rider_flag_indepot_sweep(v_run, v_depot, v_clock);
      -- the visit's next step, whatever it is
      UPDATE public.ottoq_visit_needs SET atoms = atoms || '[{"svc": "readiness_check", "status": "done"}]'::jsonb WHERE visit_id = v_visit;
      SELECT jsonb_build_object('report_is', f.status, 'to_do', (SELECT count(*) FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' = 'interior_deep_clean' AND COALESCE(a->>'status', 'pending') = 'pending'),
                                'finished_one_marked', (SELECT bool_or(COALESCE((a->>'rider_flagged')::boolean, false)) FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' = 'interior_deep_clean' AND a->>'status' = 'done')) INTO v
        FROM public.ottoq_rider_cleaning_flags f, public.ottoq_visit_needs n WHERE f.sim_run_id = v_run AND f.vehicle_id = v_car AND n.visit_id = v_visit;
      RAISE EXCEPTION USING ERRCODE = 'P0879', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0879' THEN v_res := COALESCE(v_res, '{}'::jsonb) || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"to_do": 0, "report_is": "served", "finished_one_marked": true}'::jsonb OR v_res->'on' IS DISTINCT FROM '{"to_do": 1, "report_is": "recalled", "finished_one_marked": false}'::jsonb THEN
    RAISE EXCEPTION '0879 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags WHERE why = '0879 self-test') THEN RAISE EXCEPTION '0879 V3: the self-test left something behind'; END IF;
  INSERT INTO _0879_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0879_a_riders_report_on_a_parked_car_asks_for_work_of_its_own', false, false,
  '0879: a report on a parked car is answered only by a cleaning still to do, behind the switch rider_flag_own_work, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0879_selftest LIMIT 1), 'no result'), now());
COMMIT;

-- migration-version: 20270102053709
-- migration-name:    0876_no_random_mark_puts_a_car_first_or_last_in_a_line
--
-- 0876  **The twin no longer marks arriving cars at random as first or last in line. Behind a switch, which is off.**
--
-- WHY. For each visit the twin throws a die. By day (4 AM to 10 PM, Central) 3 cars in 10 get the mark "leaves at once"
--   (immediate_dispatch), and that mark goes to the head of the line for a charger. By night 3 in 4 get "held until
--   morning" (overnight_hold): due at 7 AM, and not let out before, however ready the car is (public.ottoq_decide_tick).
--   Nothing about the car decides it. A depot with a real feed has neither mark: ottoq.ottoq_observe_asset returns none.
--
-- So a test in the twin measures an order that no real depot has. On a finished lab day (run
--   03222382-8fde-49d0-82c3-ea3451152769, 116 cars, simulation only) the die would have marked 52 of 188 day visits and
--   66 of 94 night visits. Every day behind the lab's capacity figures was played without the marks.
--
-- §1 WHAT THIS DOES. With the switch twin_no_random_urgency at 1 the twin's observer gives every visit the urgency
--   "standard". RULE 14: an order that a die makes between owners' cars goes away. RULE 9: no need is added or taken
--   away.
--
-- §2 OFF. With the switch at 0 the same draw is compared with the same number. The twin's draws are functions of the
--   run's seed and a text, so none is used up.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. No visit has a due time any more. public.ottoq_kpi_dispatch_readiness then finds no
--   visit with one, so the board shows no on-time figure, as at a real depot today. What should stand there is a question
--   for Chase.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: at noon and at 11 PM, for every car of the depot,
--   some cars are marked with the switch at 0 and none with it at 1, and nothing else in the observer's answer differs.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0876_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('twin_no_random_urgency'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('twin_no_random_urgency'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0876_%'.
--
-- APPLIED 2027-01-02 at 05:37:09 UTC (11:37 PM CT on 2027-01-01), ledger 20270102053709, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 07235d02c2678c11b957eaaee6ddb7863a1af0a9d61af274f7101847b72e26fc,
--   10577 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0876 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0876 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)'))
     IS DISTINCT FROM '207b9c54fbc57a486af35bbcefb2d5a3' THEN
    RAISE EXCEPTION '0876 P1: twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0876_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('twin_no_random_urgency')) THEN
    RAISE EXCEPTION '0876 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0876_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('twin_no_random_urgency', '0876: at 1 the twin marks no arriving car as ''leaves at once'' or ''held until 7 AM'' by a draw; every visit is ''standard'', as at a real depot. At 0 it draws them (immediate_dispatch_p_day 0.30, overnight_hold_p_night 0.75), as before. The board''s on-time figure is empty at 1, because no visit has a due time.', 0, 0, 1, 'ottoq_sim_observe_asset', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0876_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0876_patch VALUES
(1, 'twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)',
$o$COALESCE((v_plan->>'immediate_dispatch_p_day')::numeric, 0.30)$o$,
$n$CASE WHEN COALESCE(ottoq_policy_get(p_run, 'twin_no_random_urgency', 0), 0) >= 1 THEN 0.0
                           ELSE COALESCE((v_plan->>'immediate_dispatch_p_day')::numeric, 0.30) END$n$),
(2, 'twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)',
$o$COALESCE((v_plan->>'overnight_hold_p_night')::numeric, 0.75)$o$,
$n$CASE WHEN COALESCE(ottoq_policy_get(p_run, 'twin_no_random_urgency', 0), 0) >= 1 THEN 0.0
                           ELSE COALESCE((v_plan->>'overnight_hold_p_night')::numeric, 0.75) END$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0876_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0876 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0876 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0876_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0876_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0876_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0876 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0876_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'twin_no_random_urgency'; v_run uuid; v_depot uuid; v_clock timestamptz; v_noon timestamptz; v_night timestamptz; v_off jsonb; v_on jsonb; v_res jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0876_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  v_noon  := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 12 hours') AT TIME ZONE 'America/Chicago';
  v_night := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 23 hours') AT TIME ZONE 'America/Chicago';
  BEGIN
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    SELECT jsonb_object_agg(x.id::text || t.w, twin.ottoq_sim_observe_asset(x.id, v_run, v_run, 577215, t.at, v_depot)) INTO v_off
      FROM public.vehicles x CROSS JOIN (VALUES (' noon', v_noon), (' night', v_night)) t(w, at) WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.is_active;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 1, '0876 self-test');
    SELECT jsonb_object_agg(x.id::text || t.w, twin.ottoq_sim_observe_asset(x.id, v_run, v_run, 577215, t.at, v_depot)) INTO v_on
      FROM public.vehicles x CROSS JOIN (VALUES (' noon', v_noon), (' night', v_night)) t(w, at) WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.is_active;
    SELECT jsonb_build_object('asked', count(*), 'off_at_once', count(*) FILTER (WHERE a.value->>'urgency_intent' = 'immediate_dispatch'), 'off_held', count(*) FILTER (WHERE a.value->>'urgency_intent' = 'overnight_hold'),
                              'on_marked', count(*) FILTER (WHERE b.value->>'urgency_intent' IS DISTINCT FROM 'standard'), 'other_differences', count(*) FILTER (WHERE a.value - 'urgency_intent' IS DISTINCT FROM b.value - 'urgency_intent'))
      INTO v_res FROM jsonb_each(v_off) a JOIN jsonb_each(v_on) b USING (key);
    RAISE EXCEPTION USING ERRCODE = 'P0876', MESSAGE = v_res::text;
  EXCEPTION WHEN SQLSTATE 'P0876' THEN v_res := SQLERRM::jsonb;
  END;
  IF (v_res->>'asked')::integer = 0 OR (v_res->>'on_marked')::integer <> 0 OR (v_res->>'other_differences')::integer <> 0 OR (v_res->>'off_at_once')::integer + (v_res->>'off_held')::integer = 0 THEN
    RAISE EXCEPTION '0876 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0876 V3: the self-test left something behind'; END IF;
  INSERT INTO _0876_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0876_no_random_mark_puts_a_car_first_or_last_in_a_line', false, false,
  '0876: the twin draws no ''leaves at once'' and no ''held until 7 AM'' mark for an arriving car, behind the switch twin_no_random_urgency, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0876_selftest LIMIT 1), 'no result'), now());
COMMIT;

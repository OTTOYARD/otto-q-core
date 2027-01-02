-- migration-version: 20270102055343
-- migration-name:    0890_a_wash_does_not_wait_for_the_technicians_signature
--
-- 0890  **A repaired car that only waits for the technician's signature goes on with its wash or its deep clean. Behind a
--       switch, which is off.**
--
-- WHY. After a repair the engine asks a technician for a signature (public.ottoq_ops_approvals, tech_greenlight, 0752),
--   and the car does not leave without it (CLAUDE.md rule 9). While the request is open, public.ottoq_approach_band puts
--   the car into zone C, the zone for cars that somebody has to look at, and the step that gives out the wash, detail and
--   service bays passes zone C over. So a clean-up that has nothing to do with the repair waits for the signature, with
--   the bays empty.
--
-- It is rare and long. On a simulated Wednesday with 450 cars (run 076de5b0-3380-49f8-84f6-007efd42617a, lab copy) one
--   car of 165 waited 53 minutes for its wash, 33 of them with all three wash bays empty. The decision log shows the step
--   looking at it for the first time in the minute of the signature. The longest wash waits on three other lab days, 34
--   to 45 minutes, are the same case. A car whose wash is booked ahead is not caught: another step sends it.
--
-- The charger is no such case: a repaired car already drives to a charging post before the signature, and does so today.
--
-- §1 WHAT THIS DOES. With the switch work_goes_on_before_the_sign_off at 1 the two steps that give out bays and posts for
--   this work (public.ottoq_decide_tick, public.ottoq_cabin_post_stops) let a car through whose only open question is
--   that signature: it is parked, its charger or stall has no fault, and no request to move it is open
--   (public.ottoq_waits_only_for_the_sign_off).
--
-- RULE 9: the signature stays a condition for leaving. A repair that is declined opens again, and the car goes back to
--   the bay after its wash. RULE 14 and 15: the order in the line does not change, and no car goes to a service bay that
--   would not have gone.
--
-- §2 OFF. With the switch at 0 the new function is false, and the two steps pass zone C over as before.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. Whether a repaired car may drive itself to the wash bay before the technician has
--   signed is a question for Chase, and for a real depot one for its own safety rules. The step that gives out inspection
--   stalls (ottoq.ottoq_enact_inspection_seam) keeps passing such a car over.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the two bodies are those this file was
--   written against, and the helper does not exist. P2 once. V2 each old text stands once, and each function is stored as
--   edited. V1 each function without its edit is the one from before. V3 on a finished run, rolled back: a role that may
--   call the cabin step may ask the helper it calls; a parked car with an open signature is let through with the switch
--   at 1 and not with it at 0; not with a request to move it open too, and not without an open signature. It stages the
--   cars it needs itself, so it also runs after a demo that was ended, which leaves every car offline, every open trip
--   aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0895, 0894, 0893, 0892, 0891 must be undone before this one, in that order (those of
--   them that are applied). They change the same functions or use what this file makes, and a snapshot holds a whole
--   function: put back too early it takes their changes out without a word, and their own rollback then brings this
--   file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0890_pre'; DROP FUNCTION
--   public.ottoq_waits_only_for_the_sign_off(uuid,uuid); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('work_goes_on_before_the_sign_off'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('work_goes_on_before_the_sign_off'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0890_%'.
--
-- APPLIED 2027-01-02 at 05:53:43 UTC (11:53 PM CT on 2027-01-01), ledger 20270102055343, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 b01378670cc832290c2c3769051e7178906a343a7c98b51f363317fc33b4c9ae,
--   15081 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0890 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0890 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM '9ff17dc652d6d65ad289dd217716b2e6' THEN
    RAISE EXCEPTION '0890 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)'))
     IS DISTINCT FROM '67fee5903960ab8732cd6f07dda46d73' THEN
    RAISE EXCEPTION '0890 P1: public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_waits_only_for_the_sign_off(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0890 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0890_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('work_goes_on_before_the_sign_off')) THEN
    RAISE EXCEPTION '0890 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0890_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_decide_tick(uuid)',
                    'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('work_goes_on_before_the_sign_off', '0890: at 1 a repaired car that only waits for the technician''s signature is given a wash bay, a detail place or another free bay for the work it still has. It does not leave before the signature. At 0 it waits for the signature first, as before.', 0, 0, 1, 'ottoq_waits_only_for_the_sign_off, ottoq_decide_tick, ottoq_cabin_post_stops', false);

-- ── is the technician's signature after a repair the only thing this parked car waits for? False while the switch is 0 ──
CREATE FUNCTION public.ottoq_waits_only_for_the_sign_off(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS boolean
LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'work_goes_on_before_the_sign_off', 0), 0) < 1 THEN RETURN false; END IF;
  RETURN EXISTS (SELECT 1 FROM public.ottoq_ops_approvals a
                  WHERE a.vehicle_id = p_vehicle_id AND a.sim_run_id = p_sim_run_id AND a.status = 'pending' AND a.approval_type = 'tech_greenlight')
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals a
                      WHERE a.vehicle_id = p_vehicle_id AND a.sim_run_id = p_sim_run_id AND a.status = 'pending' AND a.approval_type = 'indepot_reassign')
     AND EXISTS (SELECT 1 FROM public.ottoq_approach_band b
                  WHERE b.vehicle_id = p_vehicle_id AND b.sim_run_id = p_sim_run_id AND b.current_state = 'staged_awaiting_service' AND NOT b.zone_c_hardware);
END $fn$;
COMMENT ON FUNCTION public.ottoq_waits_only_for_the_sign_off(uuid, uuid) IS
  '0890: true for a parked car whose only open question is the technician''s signature after its repair. Always false while work_goes_on_before_the_sign_off is 0.';
REVOKE ALL ON FUNCTION public.ottoq_waits_only_for_the_sign_off(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_waits_only_for_the_sign_off(uuid, uuid) TO authenticated, service_role;   -- public.ottoq_cabin_post_stops runs with the rights of its caller, and the app's role may call it

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0890_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0890_patch VALUES
(1, 'public.ottoq_decide_tick(uuid)',
$o$             AND COALESCE(public.ottoq_approach_zone(pk.vehicle_id, p_sim_run_id),'B') <> 'C'
$o$,
$n$             AND (COALESCE(public.ottoq_approach_zone(pk.vehicle_id, p_sim_run_id),'B') <> 'C'
                  OR public.ottoq_waits_only_for_the_sign_off(p_sim_run_id, pk.vehicle_id))   -- 0890
$n$),
(2, 'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)',
$o$         AND COALESCE(public.ottoq_approach_zone(v.id, p_sim_run_id), 'B') <> 'C'
$o$,
$n$         AND (COALESCE(public.ottoq_approach_zone(v.id, p_sim_run_id), 'B') <> 'C'
              OR public.ottoq_waits_only_for_the_sign_off(p_sim_run_id, v.id))   -- 0890
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0890_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0890 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0890 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0890_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0890_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0890_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0890 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0890_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'work_goes_on_before_the_sign_off'; v_run uuid; v_depot uuid; v_car uuid; v_clock timestamptz; v jsonb := '{}'::jsonb; v_res jsonb;
BEGIN
  -- who may call the cabin step may ask the helper that it calls now
  IF EXISTS (SELECT 1 FROM (VALUES ('authenticated'), ('service_role')) r(who) WHERE has_function_privilege(r.who, 'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)', 'EXECUTE')
                AND NOT has_function_privilege(r.who, 'public.ottoq_waits_only_for_the_sign_off(uuid,uuid)', 'EXECUTE')) THEN RAISE EXCEPTION '0890 V3: a role may call the cabin step and not the helper it asks'; END IF;
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  -- a car that is parked and waiting. A demo that was ended has none (every car is offline): there one is made so below
  SELECT x.id INTO v_car FROM public.vehicles x JOIN public.ottoq_approach_band b ON b.vehicle_id = x.id AND b.sim_run_id = v_run AND NOT b.zone_c_hardware
   WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text IN ('staged_awaiting_service', 'offline') ORDER BY (x.current_state::text = 'offline'), x.id LIMIT 1;
  IF v_car IS NULL THEN INSERT INTO _0890_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it, or none of its cars is parked and waiting"}'); RETURN; END IF;
  BEGIN
    UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id = v_car AND current_state::text = 'offline';
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    DELETE FROM public.ottoq_ops_approvals WHERE vehicle_id = v_car AND sim_run_id = v_run AND status = 'pending';
    INSERT INTO public.ottoq_ops_approvals (approval_type, vehicle_id, sim_run_id, depot_id, payload, status, requested_at) VALUES ('tech_greenlight', v_car, v_run, v_depot, '{"by": "0890 self-test"}', 'pending', v_clock);
    v := jsonb_build_object('zone', public.ottoq_approach_zone(v_car, v_run), 'off', public.ottoq_waits_only_for_the_sign_off(v_run, v_car));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 1, '0890 self-test');
    v := v || jsonb_build_object('on', public.ottoq_waits_only_for_the_sign_off(v_run, v_car));
    INSERT INTO public.ottoq_ops_approvals (approval_type, vehicle_id, sim_run_id, depot_id, payload, status, requested_at) VALUES ('indepot_reassign', v_car, v_run, v_depot, '{"by": "0890 self-test"}', 'pending', v_clock);
    v := v || jsonb_build_object('and_a_request_to_move_it', public.ottoq_waits_only_for_the_sign_off(v_run, v_car));
    DELETE FROM public.ottoq_ops_approvals WHERE vehicle_id = v_car AND sim_run_id = v_run AND status = 'pending';
    v := v || jsonb_build_object('nothing_open', public.ottoq_waits_only_for_the_sign_off(v_run, v_car));
    RAISE EXCEPTION USING ERRCODE = 'P0890', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0890' THEN v_res := SQLERRM::jsonb;
  END;
  IF v_res IS DISTINCT FROM '{"zone": "C", "off": false, "on": true, "and_a_request_to_move_it": false, "nothing_open": false}'::jsonb THEN RAISE EXCEPTION '0890 V3: %', v_res; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_ops_approvals WHERE payload->>'by' = '0890 self-test') THEN RAISE EXCEPTION '0890 V3: the self-test left something behind'; END IF;
  INSERT INTO _0890_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0890_a_wash_does_not_wait_for_the_technicians_signature', false, false,
  '0890: a repaired car that only waits for the technician''s signature is given a bay for its other work, behind the switch work_goes_on_before_the_sign_off, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0890_selftest LIMIT 1), 'no result'), now());
COMMIT;

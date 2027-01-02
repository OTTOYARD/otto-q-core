-- migration-version: 20270102053816
-- migration-name:    0881_a_parking_stall_held_for_a_car_that_is_elsewhere_is_given_back
--
-- 0881  **A parking stall that is held for a car which is not there is given back, and a car without a stall is parked in
--       the order of arrival. Behind a switch, which is off.**
--
-- WHY. The depot has 101 parking stalls. A stall is held for a car on its way to it. When that car goes elsewhere, the
--   hold stays until its time runs out, and a hold in use stays to its end after the car has left. So the plan says
--   "full" while the yard has room, and cars stand at the gate with no stall. On a finished lab day (run
--   03222382-8fde-49d0-82c3-ea3451152769, 116 cars, simulation only) 225 holds were still running for a car that had
--   left, and 23 for a car that was somewhere else.
--
-- Two smaller faults stand in the same step, ottoq.ottoq_place_unplaced_vehicles. It parks cars in the order of their
--   ids, not of their arrival. And a car that it parks keeps the state "at the gate", so no step that fills a service bay
--   or a wash bay looks at it.
--
-- §1 WHAT THIS DOES, with the switch parking_matches_the_yard at 1.
--   (a) Before it parks anybody, the step gives back each hold whose time has come if its car is not on the stall and has
--       no live reservation of it, and it ends each hold in use whose car has left. Both write why
--       (held_for_a_car_that_is_elsewhere, the_car_has_left_the_stall).
--   (b) It parks the car that has stood longest first. RULE 14: today a car with a high id waits behind every other
--       owner's cars; the order of arrival is the same for all.
--   (c) A car that it parks is staged. The minutes it stood at the gate are then kept in its waiting time
--       (ottoq_vehicle_charge_wait_bank); today they are lost, and the car goes to the back of the charging line.
--
-- RULE 9: no need changes. RULE 13: no limit; stalls are given back.
--
-- §2 OFF. With the switch at 0 the new block is passed over, the order is by id, and the car keeps its state.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. The first part has its own error block: if it fails, the step still parks cars, and
--   the warning begins with parking_matches_the_yard. The view ottoq_kpi_service_point_turns counts holds that ran out
--   unused, so that figure falls.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: a hold for a car that is elsewhere, a hold in use
--   whose car has left, a hold whose car stands on it, and two cars at the gate. With the switch at 0 all three holds
--   stay. With it at 1 the first two end and the third stays, and the car that came first is staged first. It stages the
--   cars it needs itself, so it also runs after a demo that was ended, which leaves every car offline, every open trip
--   aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0881_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('parking_matches_the_yard'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('parking_matches_the_yard'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0881_%'.
--
-- APPLIED 2027-01-02 at 05:38:16 UTC (11:38 PM CT on 2027-01-01), ledger 20270102053816, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 e3da51cb7a6a96c02a45d0609f4fadf59010c329b372b84f5b774a6316b6b1e4,
--   16221 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0881 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0881 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer)'))
     IS DISTINCT FROM '33b2e1319e67ee9591f75f1d7fd83921' THEN
    RAISE EXCEPTION '0881 P1: ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0881_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('parking_matches_the_yard')) THEN
    RAISE EXCEPTION '0881 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0881_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('parking_matches_the_yard', '0881 (CLAUDE.md rule 14): at 1 the parking step gives back a stall held for a car that is elsewhere, ends a hold whose car has left, parks the car that has stood longest first, and stages the car it parks. At 0 holds last to their end, the lowest id goes first and the car stays ''at the gate'', as before.', 0, 0, 1, 'ottoq_place_unplaced_vehicles', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0881_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0881_patch VALUES
(1, 'ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer)',
$o$  v_placed int := 0; v_failed int := 0; v_workflows int := 0; v_wf jsonb;
BEGIN
$o$,
$n$  v_placed int := 0; v_failed int := 0; v_workflows int := 0; v_wf jsonb;
  v_match_yard boolean := COALESCE(ottoq_policy_get(p_sim_run_id, 'parking_matches_the_yard', 0), 0) >= 1;
BEGIN
  IF v_match_yard THEN
    BEGIN
      -- a hold whose time has come, for a car that is not on its stall and has no live reservation of it, holds nothing
      UPDATE public.ottoq_stall_bookings b
         SET state = 'released', released_at = p_clock, release_reason = 'held_for_a_car_that_is_elsewhere'
        FROM public.stalls s, public.vehicles w
       WHERE b.sim_run_id = p_sim_run_id AND b.state = 'held' AND b.purpose IN ('perimeter_hold', 'temp_hold')
         AND lower(b.during) <= p_clock AND s.id = b.stall_id AND w.id = b.vehicle_id
         AND s.current_vehicle_id IS DISTINCT FROM b.vehicle_id
         AND NOT (s.reserved_by = b.vehicle_id AND COALESCE(s.reservation_expires_at, p_clock) > p_clock);
      -- and a hold in use whose car has left the stall ends now, not at the end of its window
      UPDATE public.ottoq_stall_bookings b
         SET state = 'done', during = tstzrange(lower(b.during), p_clock, '[)'), released_at = p_clock,
             release_reason = 'the_car_has_left_the_stall'
        FROM public.stalls s, public.vehicles w
       WHERE b.sim_run_id = p_sim_run_id AND b.state = 'active' AND b.purpose IN ('perimeter_hold', 'temp_hold')
         AND lower(b.during) < p_clock AND upper(b.during) > p_clock AND s.id = b.stall_id AND w.id = b.vehicle_id
         AND s.current_vehicle_id IS DISTINCT FROM b.vehicle_id AND w.current_stall_id IS DISTINCT FROM b.stall_id;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'parking_matches_the_yard: % %', SQLSTATE, SQLERRM;
    END;
  END IF;
$n$),
(2, 'ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer)',
$o$     ORDER BY v.id
     LIMIT GREATEST(p_max, 1)
  LOOP
    v_disp :=$o$,
$n$     ORDER BY CASE WHEN v_match_yard THEN v.last_state_change END, v.id
     LIMIT GREATEST(p_max, 1)
  LOOP
    v_disp :=$n$),
(3, 'ottoq.ottoq_place_unplaced_vehicles(uuid,uuid,timestamptz,integer)',
$o$          UPDATE public.vehicles
             SET current_stall_id = v_stall, last_state_change = p_clock
           WHERE id = v_rec.id;
$o$,
$n$          IF v_match_yard THEN
            -- it stands in a stall now, so it is staged: no step that fills a service bay looks at a car at the gate
            UPDATE public.vehicles
               SET current_stall_id = v_stall, last_state_change = p_clock,
                   current_state = CASE WHEN current_state = 'arrived_at_gate' THEN 'staged_awaiting_service'::public.vehicle_state
                                        ELSE current_state END
             WHERE id = v_rec.id;
          ELSE
          UPDATE public.vehicles
             SET current_stall_id = v_stall, last_state_change = p_clock
           WHERE id = v_rec.id;
          END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0881_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0881 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0881 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0881_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0881_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0881_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0881 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0881_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'parking_matches_the_yard'; v_run uuid; v_depot uuid; v_clock timestamptz; v_cars uuid[]; v_parked uuid; v_its_stall uuid; v_stalls uuid[]; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0881_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  -- five cars that stand on no stall, and three parking stalls that are free: the fifth car is parked on the third
  SELECT array_agg(x.id ORDER BY x.id) INTO v_cars FROM (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL ORDER BY y.id LIMIT 5) x;
  SELECT array_agg(x.id ORDER BY x.id) INTO v_stalls FROM (SELECT y.id FROM public.stalls y WHERE y.depot_id = v_depot AND y.stall_kind::text = 'staging' AND y.current_vehicle_id IS NULL AND y.status::text = 'available' ORDER BY y.id LIMIT 3) x;
  IF COALESCE(cardinality(v_cars), 0) < 5 OR COALESCE(cardinality(v_stalls), 0) < 3 THEN INSERT INTO _0881_selftest VALUES ('{"ran": false, "why": "the newest finished run has not five cars out and three free parking stalls"}'); RETURN; END IF;
  v_parked := v_cars[5]; v_its_stall := v_stalls[3];
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0881 self-test');
      -- nobody else asks for a stall
      UPDATE public.vehicles SET current_state = 'deployed' WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_stall_id IS NULL;
      UPDATE public.vehicles SET current_state = 'staged_for_departure', current_stall_id = v_its_stall WHERE id = v_parked;
      -- also the stays that have ended: the table lets no two of a stall overlap, and the holds below begin ten minutes back
      UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = GREATEST(v_clock, booked_at_sim)
       WHERE sim_run_id = v_run AND (state IN ('held', 'active') AND vehicle_id = ANY (v_cars || v_parked) OR state IN ('held', 'active', 'done', 'interrupted') AND stall_id = ANY (v_stalls || v_its_stall));
      INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, during, state, purpose, booked_at_sim, why)
      VALUES (v_run, v_stalls[1], v_cars[1], tstzrange(v_clock - interval '10 minutes', v_clock + interval '50 minutes', '[)'), 'held', 'temp_hold', v_clock - interval '20 minutes', '0881 self-test 1'),
             (v_run, v_stalls[2], v_cars[2], tstzrange(v_clock - interval '10 minutes', v_clock + interval '50 minutes', '[)'), 'active', 'temp_hold', v_clock - interval '20 minutes', '0881 self-test 2'),
             (v_run, v_its_stall, v_parked, tstzrange(v_clock - interval '10 minutes', v_clock + interval '50 minutes', '[)'), 'active', 'temp_hold', v_clock - interval '20 minutes', '0881 self-test 3');
      -- two cars at the gate: the one with the higher id came first
      UPDATE public.vehicles SET current_state = 'arrived_at_gate', last_state_change = v_clock - interval '3 minutes' WHERE id = v_cars[3];
      UPDATE public.vehicles SET current_state = 'arrived_at_gate', last_state_change = v_clock - interval '9 minutes' WHERE id = v_cars[4];
      PERFORM ottoq.ottoq_place_unplaced_vehicles(v_run, v_depot, v_clock, 1);
      SELECT jsonb_agg(b.state ORDER BY b.why) INTO v FROM public.ottoq_stall_bookings b WHERE b.sim_run_id = v_run AND b.why LIKE '0881 self-test%';
      SELECT jsonb_build_object('holds', v, 'first_parked', CASE WHEN a.current_stall_id IS NOT NULL THEN 'the lower id' WHEN b.current_stall_id IS NOT NULL THEN 'the one that came first' END,
                                'its_state', CASE WHEN a.current_stall_id IS NOT NULL THEN a.current_state ELSE b.current_state END) INTO v FROM public.vehicles a, public.vehicles b WHERE a.id = v_cars[3] AND b.id = v_cars[4];
      RAISE EXCEPTION USING ERRCODE = 'P0881', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0881' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"holds": ["held", "active", "active"], "its_state": "arrived_at_gate", "first_parked": "the lower id"}'::jsonb
     OR v_res->'on' IS DISTINCT FROM '{"holds": ["released", "done", "active"], "its_state": "staged_awaiting_service", "first_parked": "the one that came first"}'::jsonb THEN
    RAISE EXCEPTION '0881 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_stall_bookings WHERE why LIKE '0881 self-test%') THEN RAISE EXCEPTION '0881 V3: the self-test left something behind'; END IF;
  INSERT INTO _0881_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0881_a_parking_stall_held_for_a_car_that_is_elsewhere_is_given_back', false, false,
  '0881: the parking step gives stale holds back, parks the car that has stood longest first and stages it, behind the switch parking_matches_the_yard, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0881_selftest LIMIT 1), 'no result'), now());
COMMIT;

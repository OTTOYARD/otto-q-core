-- migration-version: 20270102055432
-- migration-name:    0893_the_wheel_racks_hold_the_wheels_of_the_cars_that_are_here
--
-- 0893  **The racks at the service bays hold the new wheels of cars that are at the depot or on their way, and a set
--       follows its car to the bay that is free. Behind a switch, which is off.**
--
-- WHY. Each service bay's racks hold three new sets of wheels, and each set is for a named car (0862). They are loaded in
--   the order of wear, wherever the car is. On a simulated day with 650 cars (run e7c980c3, lab copy) the racks stood
--   full of sets for cars out on the road, one of them for 21 hours, and a car that stood charged and ready at 1:11 AM
--   waited 3 hours and 34 minutes for a place in a rack, with both bays empty for part of it
--   (lab/research/p4_max_throughput/p4_racks.sql). A car whose tires are due does not leave without them, so a set that
--   is loaded when its car comes home is loaded once.
--
-- §1 WHAT THIS DOES, with the switch wheel_racks_hold_present_cars at 1.
--   (a) A set goes into a rack only when its car is at the depot or driving home (public.ottoq_wheel_wall_load). The
--       drive home and the charge leave the technician about 80 minutes. The order among those sets stays the order of
--       wear.
--   (b) In the twin a set whose car is out goes back to the store (public.ottoq_wheel_racks_tick, once a tick, before the
--       cars are moved).
--   (c) In the twin a set follows its car. When the first car in the line could take a bay now, its wheels stand at the
--       bay that is busy for more than ten minutes, and the other bay is empty, a technician rolls the set over. That is
--       one row in public.ottoq_wheel_set_moves, and the car's stay is longer by wheel_set_roll_min (10 minutes, assumed:
--       four wheels on a cart to the bay beside). A car that would take an empty bay before its charge (0891) may count
--       on that.
--
-- RULE 9: no tire job is skipped or shortened. RULE 14: wear and arrival count, no owner's name. RULE 15: no car goes to
--   a service bay that would not have gone.
--
-- §2 OFF. With the switch at 0 the racks are filled as before, the step returns before it reads anything else, and no set
--   is moved, so no stay gets longer.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. At a depot with a real feed only (a) works. Unloading and rolling are a person's
--   work, and nothing there tells that person or hears that it is done.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the five bodies are those the files
--   before left, and the new function and table do not exist. P2 once. V2 each old text stands once, and each function is
--   stored as edited. V1 each function without its edits is the one from before. V3 on a finished run, rolled back, with
--   four sets: with the switch at 0 the set of a car that is out goes into a rack and the one in a rack stays there; with
--   it at 1 the first stays in the store and the second goes back to it. The set of a car that is here goes into a rack
--   at both. A car that waits for its wheels while the bay beside them is busy and the other is empty: at 0 they stay, at
--   1 they are rolled over, once, and its work grows from 15 to 25 minutes. It stages the cars it needs itself, so it
--   also runs after a demo that was ended, which leaves every car offline, every open trip aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0893_pre'; DROP FUNCTION
--   public.ottoq_wheel_racks_tick(uuid,timestamptz); DELETE FROM public.ottoq_run_scope_registry WHERE table_name IN
--   ('ottoq_wheel_set_moves'); DROP TABLE public.ottoq_wheel_set_moves; DELETE FROM public.ottoq_policy_params WHERE
--   param_key IN ('wheel_racks_hold_present_cars', 'wheel_set_roll_min'); DELETE FROM public.ottoq_policy_param_catalog
--   WHERE param_key IN ('wheel_racks_hold_present_cars', 'wheel_set_roll_min'); DELETE FROM public.ottoq_cert_lineage
--   WHERE name LIKE '0893_%'.
--
-- APPLIED 2027-01-02 at 05:54:32 UTC (11:54 PM CT on 2027-01-01), ledger 20270102055432, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 8a40c4fd16d11871fb900dd6a00521c14402a6a5f19fc32dc028acfc371dc9a7,
--   28391 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0893 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0893 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_service_bay_work_min(uuid,uuid,boolean)') IS NULL THEN RAISE EXCEPTION '0893 P1: public.ottoq_service_bay_work_min(uuid,uuid,boolean) does not exist: apply 0878 first'; END IF;
  IF to_regprocedure('public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)') IS NULL THEN RAISE EXCEPTION '0893 P1: public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz) does not exist: apply 0891 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_wheel_wall_load(uuid,timestamptz)'))
     IS DISTINCT FROM '9cfd37ea3a938400af24587cae491387' THEN
    RAISE EXCEPTION '0893 P1: public.ottoq_wheel_wall_load(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_sim_advance_tick_world(uuid)'))
     IS DISTINCT FROM 'e8d330736c771c52fe934851e2ebf7fd' THEN
    RAISE EXCEPTION '0893 P1: public.ottoq_sim_advance_tick_world(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_world_advance()'))
     IS DISTINCT FROM '38005800a004aca0dfa75ac4b7a8a393' THEN
    RAISE EXCEPTION '0893 P1: twin.ottoq_world_advance() is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_service_bay_work_min(uuid,uuid,boolean)'))
     IS DISTINCT FROM 'fc614eba8058233cf36552a59f4ce114' THEN
    RAISE EXCEPTION '0893 P1: public.ottoq_service_bay_work_min(uuid,uuid,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '7634894b3c1b3635f40536a79ca1c46a' THEN
    RAISE EXCEPTION '0893 P1: public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_wheel_set_moves') IS NOT NULL
     OR to_regprocedure('public.ottoq_wheel_racks_tick(uuid,timestamptz)') IS NOT NULL THEN
    RAISE EXCEPTION '0893 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0893_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('wheel_racks_hold_present_cars', 'wheel_set_roll_min')) THEN
    RAISE EXCEPTION '0893 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0893_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_wheel_wall_load(uuid,timestamptz)',
                    'public.ottoq_sim_advance_tick_world(uuid)',
                    'twin.ottoq_world_advance()',
                    'public.ottoq_service_bay_work_min(uuid,uuid,boolean)',
                    'public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('wheel_racks_hold_present_cars', '0893: at 1 a new set of wheels goes into a service bay''s rack only when its car is at the depot or driving home; in the twin a set whose car is out goes back to the store, and a set is rolled to the empty bay when its car could be served there now. At 0 the racks are filled in the order of wear, wherever the car is, as before.', 0, 0, 1, 'ottoq_wheel_wall_load, ottoq_wheel_racks_tick, ottoq_takes_empty_service_bay_first', false),
  ('wheel_set_roll_min', '0893: minutes that a car''s stay in a service bay is longer when its wheels were rolled over from the other bay. Assumed. Read only for a car whose set was moved.', 10, 0, 60, 'ottoq_service_bay_work_min', false);

-- ── a set that was rolled from one bay's rack to the other ──
CREATE TABLE public.ottoq_wheel_set_moves (
  move_id       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sim_run_id    uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  depot_id      uuid NOT NULL,
  set_id        uuid NOT NULL REFERENCES public.ottoq_wheel_sets(set_id) ON DELETE CASCADE,
  vehicle_id    uuid NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  from_stall_id uuid NOT NULL REFERENCES public.stalls(id) ON DELETE CASCADE,
  to_stall_id   uuid NOT NULL REFERENCES public.stalls(id) ON DELETE CASCADE,
  moved_at      timestamptz NOT NULL,
  CHECK (from_stall_id <> to_stall_id)
);
COMMENT ON TABLE public.ottoq_wheel_set_moves IS
  '0893: the sets of new wheels that a technician rolled from the rack of one service bay to the other, because the car could be served there at once. The car''s stay is longer by wheel_set_roll_min.';
CREATE INDEX ottoq_wheel_set_moves_car ON public.ottoq_wheel_set_moves (sim_run_id, vehicle_id);
ALTER TABLE public.ottoq_wheel_set_moves ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_wheel_set_moves_read ON public.ottoq_wheel_set_moves FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_wheel_set_moves FROM anon, authenticated;
GRANT SELECT ON public.ottoq_wheel_set_moves TO authenticated, service_role;
INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note) VALUES
  ('public', 'ottoq_wheel_set_moves', 'sim_run_id', 'engine', '0893: the wheel sets rolled from bay to bay in this run; the purge takes them with the run');

-- ── once a tick: the sets of cars that are out go back to the store, those of cars that are here into a rack, and one set is rolled to the empty bay ──
CREATE FUNCTION public.ottoq_wheel_racks_tick(p_sim_run_id uuid, p_clock timestamptz)
 RETURNS integer
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_depot uuid; v_sim boolean; r record;
BEGIN
  IF p_sim_run_id IS NULL OR p_clock IS NULL
     OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'wheel_racks_hold_present_cars', 0), 0) < 1 THEN
    RETURN 0;
  END IF;
  SELECT q.depot_id, COALESCE(d.feed_mode, 'sim') = 'sim' INTO v_depot, v_sim FROM public.ottoq_sim_runs q LEFT JOIN public.depots d ON d.id = q.depot_id WHERE q.sim_run_id = p_sim_run_id;
  -- unloading and rolling a set are a person's work. At a depot with a real feed nothing marks them done until that person is told and
  -- confirms: there this only loads the sets of the cars that are here
  IF v_sim THEN
    UPDATE public.ottoq_wheel_sets s SET state = 'on_site', wall_stall_id = NULL, loaded_at = NULL
      FROM public.vehicles v WHERE v.id = s.vehicle_id AND s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'in_wall' AND v.current_state::text = 'deployed';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_wheel_sets s JOIN public.vehicles v ON v.id = s.vehicle_id
              WHERE s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'on_site' AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'tow_requested')) THEN
    PERFORM public.ottoq_wheel_wall_load(v_depot, p_clock);
  END IF;
  IF NOT v_sim THEN RETURN 0; END IF;
  -- the first car in the service step's line whose wheels stand by a busy bay
  FOR r IN
    SELECT s.set_id, s.vehicle_id, o.id AS from_bay, b.id AS bay
      FROM public.ottoq_wheel_sets s JOIN public.vehicles v ON v.id = s.vehicle_id JOIN public.vehicle_need_profile p ON p.vehicle_id = v.id
      JOIN public.stalls o ON o.id = s.wall_stall_id JOIN public.vehicles w ON w.id = o.current_vehicle_id AND w.id <> v.id
      CROSS JOIN LATERAL (SELECT st.id FROM public.stalls st JOIN public.ottoq_wheel_walls ww ON ww.stall_id = st.id
                           WHERE st.depot_id = v_depot AND st.stall_type::text = 'service_bay' AND st.status::text NOT IN ('maintenance', 'closed') AND st.current_vehicle_id IS NULL
                             AND (SELECT count(*) FROM public.ottoq_wheel_sets x WHERE x.wall_stall_id = st.id AND x.kind = 'new' AND x.state = 'in_wall') < ww.new_set_cells
                           ORDER BY st.stall_code LIMIT 1) b
     WHERE s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'in_wall' AND public.ottoq_tire_replacement_due(p.tire_tread_mm)
       AND v.current_state IN ('arrived_at_gate', 'staged_awaiting_service', 'charge_complete_holding')
       AND COALESCE((w.config->>'service_ends_at')::timestamptz, p_clock + interval '1 hour') > p_clock + interval '10 minutes'
       AND NOT EXISTS (SELECT 1 FROM public.vehicles z WHERE z.home_depot_id = v_depot AND z.current_state = 'staged_awaiting_service' AND (z.last_state_change, z.id) < (v.last_state_change, v.id)
                          AND COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, z.id, false), 0) > 0 AND NOT public.ottoq_wheel_set_waits(z.id))
     ORDER BY v.last_state_change, v.id LIMIT 1
  LOOP
    UPDATE public.ottoq_wheel_sets SET wall_stall_id = r.bay WHERE set_id = r.set_id;
    INSERT INTO public.ottoq_wheel_set_moves (sim_run_id, depot_id, set_id, vehicle_id, from_stall_id, to_stall_id, moved_at)
    VALUES (p_sim_run_id, v_depot, r.set_id, r.vehicle_id, r.from_bay, r.bay, p_clock);
  END LOOP;
  RETURN 0;
END
$function$;
COMMENT ON FUNCTION public.ottoq_wheel_racks_tick(uuid, timestamptz) IS
  '0893: keeps the wheel racks for the cars that are at the depot or driving home. Does nothing while wheel_racks_hold_present_cars is 0. At a depot with a real feed it only loads.';
REVOKE ALL ON FUNCTION public.ottoq_wheel_racks_tick(uuid, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_racks_tick(uuid, timestamptz) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0893_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0893_patch VALUES
(1, 'public.ottoq_wheel_wall_load(uuid,timestamptz)',
$o$WHERE ws.kind = 'new' AND ws.state = 'on_site' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)$o$,
$n$WHERE ws.kind = 'new' AND ws.state = 'on_site' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)
              -- 0893: with wheel_racks_hold_present_cars on, only the set of a car that is here or on its way here. A set names the
              -- run that drew it; a production set names none, and the running run of the depot gives the dial
              AND CASE WHEN COALESCE(public.ottoq_policy_get(COALESCE(ws.drawn_for_run,
                                       (SELECT r.sim_run_id FROM public.ottoq_sim_runs r WHERE r.depot_id = ws.depot_id AND r.status = 'running'
                                         ORDER BY r.started_at DESC LIMIT 1)), 'wheel_racks_hold_present_cars', 0), 0) >= 1
                       THEN EXISTS (SELECT 1 FROM public.vehicles v WHERE v.id = ws.vehicle_id
                                       AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'tow_requested'))
                       ELSE true END$n$),
(2, 'public.ottoq_sim_advance_tick_world(uuid)',
$o$  IF v_feed_sim THEN
  -- AP-2 R1: snapshot the in-flight dispatch set BEFORE telemetry mutates it
$o$,
$n$  -- 0893: with wheel_racks_hold_present_cars on, the wheel racks hold the sets of the cars that are here. Off, this returns at once.
  BEGIN PERFORM public.ottoq_wheel_racks_tick(p_sim_run_id, v_new_sim_clock);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'advance_tick_world wheel racks: %', SQLERRM; END;
  IF v_feed_sim THEN
  -- AP-2 R1: snapshot the in-flight dispatch set BEFORE telemetry mutates it
$n$),
(3, 'twin.ottoq_world_advance()',
$o$  -- TELEMETRY (carries the AP-3/AP-4 return handshake + booking at need-fire)
$o$,
$n$  -- 0893: with wheel_racks_hold_present_cars on, the wheel racks hold the sets of the cars that are here. Off, this returns at once.
  BEGIN PERFORM public.ottoq_wheel_racks_tick(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance wheel racks: %', SQLERRM; END;
  -- TELEMETRY (carries the AP-3/AP-4 return handshake + booking at need-fire)
$n$),
(4, 'public.ottoq_service_bay_work_min(uuid,uuid,boolean)',
$o$sum(m) FILTER (WHERE svc IN ('tire_replacement', 'tire_rotation')))
         + CASE WHEN bool_or(svc = 'mechanical_pm')$o$,
$n$sum(m) FILTER (WHERE svc IN ('tire_replacement', 'tire_rotation'))
                    -- 0893: its wheels were rolled over from the other bay
                    + CASE WHEN bool_or(svc = 'tire_replacement') AND EXISTS (SELECT 1 FROM public.ottoq_wheel_set_moves k WHERE k.sim_run_id = p_sim_run_id AND k.vehicle_id = p_vehicle_id)
                           THEN public.ottoq_policy_get(p_sim_run_id, 'wheel_set_roll_min', 10) ELSE 0 END)
         + CASE WHEN bool_or(svc = 'mechanical_pm')$n$),
(5, 'public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)',
$o$                    AND public.ottoq_wheel_wall_admits(p_vehicle_id, s.id)
                    AND (w.id IS NULL OR (w.config->>'service_ends_at')::timestamptz <= p_clock + interval '10 minutes')) THEN RETURN false; END IF;
$o$,
$n$                    AND CASE WHEN public.ottoq_wheel_wall_admits(p_vehicle_id, s.id) THEN w.id IS NULL OR (w.config->>'service_ends_at')::timestamptz <= p_clock + interval '10 minutes'
                             -- 0893: or they can be rolled over to it
                             ELSE COALESCE(public.ottoq_policy_get(p_sim_run_id, 'wheel_racks_hold_present_cars', 0), 0) >= 1
                                  AND EXISTS (SELECT 1 FROM public.depots d WHERE d.id = p_depot_id AND COALESCE(d.feed_mode, 'sim') = 'sim')
                                  AND w.id IS NULL AND (SELECT count(*) FROM public.ottoq_wheel_sets x WHERE x.wall_stall_id = s.id AND x.kind = 'new' AND x.state = 'in_wall')
                                                   < (SELECT ww.new_set_cells FROM public.ottoq_wheel_walls ww WHERE ww.stall_id = s.id) END) THEN RETURN false; END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0893_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0893 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0893 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0893_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0893_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0893_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0893 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0893_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'wheel_racks_hold_present_cars'; v_run uuid; v_depot uuid; v_clock timestamptz; v_out uuid[]; v_here uuid[]; v_guest uuid; v_bays uuid[]; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
  c_tires constant jsonb := '[{"svc": "tire_replacement", "est_min": 12, "must_do": true, "status": "pending"}]';
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0893_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  -- two cars out (offline, when the run was ended: they are out again below), three that stand on no stall and are put into the depot, and two empty service bays with racks
  SELECT array_agg(x.id ORDER BY x.id) INTO v_here FROM (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) ORDER BY y.id LIMIT 3) x;
  SELECT array_agg(x.id ORDER BY x.id) INTO v_out FROM (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.current_state::text IN ('deployed', 'offline') AND y.id <> ALL (COALESCE(v_here, '{}')) ORDER BY (y.current_state::text = 'offline'), y.id LIMIT 2) x;
  SELECT array_agg(s.id ORDER BY s.stall_code) INTO v_bays FROM public.stalls s JOIN public.ottoq_wheel_walls w ON w.stall_id = s.id AND w.new_set_cells > 0
   WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL;
  IF COALESCE(cardinality(v_here), 0) < 3 OR COALESCE(cardinality(v_out), 0) < 2 OR COALESCE(cardinality(v_bays), 0) < 2 THEN
    INSERT INTO _0893_selftest VALUES ('{"ran": false, "why": "the newest finished run has not five cars out and two empty service bays with racks"}'); RETURN;
  END IF;
  v_guest := v_here[3];
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'wheel_set_roll_min', 'service_bay_changeover_min');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0893 self-test');
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) FROM public.stalls s WHERE s.id = b.stall_id AND s.stall_type::text = 'service_bay' AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
      -- four cars with worn tires. The engine orders a set for each by itself; the test puts its own four in their places
      UPDATE public.vehicle_need_profile SET tire_tread_mm = CASE WHEN vehicle_id = ANY (v_here[1:2] || v_out) THEN 2.5 ELSE 8.0 END WHERE vehicle_id IN (SELECT x.id FROM public.vehicles x WHERE x.home_depot_id = v_depot);
      UPDATE public.ottoq_wheel_sets SET state = 'fitted', wall_stall_id = NULL WHERE depot_id = v_depot AND kind = 'new' AND state <> 'fitted';
      -- the first bay is taken for an hour; the first car waits for a bay, and its wheels stand beside the taken one; the second is here and its wheels are in the store
      UPDATE public.vehicles SET current_state = 'in_service_bay', current_stall_id = v_bays[1], config = COALESCE(config, '{}'::jsonb) || jsonb_build_object('service_ends_at', v_clock + interval '1 hour') WHERE id = v_guest;
      UPDATE public.stalls SET current_vehicle_id = v_guest, status = 'occupied' WHERE id = v_bays[1];
      UPDATE public.vehicles SET current_state = 'deployed' WHERE id = ANY (v_out) AND current_state::text = 'offline';
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id = ANY (v_here[1:2]);
      UPDATE public.vehicles SET last_state_change = v_clock - interval '2 hours' WHERE id = v_here[1];
      UPDATE public.vehicles SET last_state_change = v_clock - interval '5 minutes' WHERE id = v_here[2];
      UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = c_tires
       WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_here[1] AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, drawn_for_run, kind, state, wall_stall_id, tread_mm_at_order, on_site_at) VALUES
        (v_depot, v_here[1], v_run, 'new', 'in_wall', v_bays[1], 2.5, v_clock), (v_depot, v_here[2], v_run, 'new', 'on_site', NULL, 2.5, v_clock),
        (v_depot, v_out[1], v_run, 'new', 'on_site', NULL, 2.5, v_clock), (v_depot, v_out[2], v_run, 'new', 'in_wall', v_bays[2], 2.5, v_clock);
      v := jsonb_build_object('work_before', public.ottoq_service_bay_work_min(v_run, v_here[1], false));
      PERFORM public.ottoq_wheel_racks_tick(v_run, v_clock);
      PERFORM public.ottoq_wheel_racks_tick(v_run, v_clock + interval '1 minute');
      PERFORM public.ottoq_wheel_wall_load(v_depot, v_clock);
      SELECT v || jsonb_build_object('waits_here', (SELECT CASE s.wall_stall_id WHEN v_bays[1] THEN 'taken bay' WHEN v_bays[2] THEN 'empty bay' ELSE s.state END FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_here[1] AND s.kind = 'new' AND s.drawn_for_run = v_run AND s.state <> 'fitted'),
               'here_in_store', (SELECT s.state FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_here[2] AND s.kind = 'new' AND s.drawn_for_run = v_run AND s.state <> 'fitted'),
               'out_in_store', (SELECT s.state FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_out[1] AND s.kind = 'new' AND s.drawn_for_run = v_run AND s.state <> 'fitted'),
               'out_in_rack', (SELECT s.state FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_out[2] AND s.kind = 'new' AND s.drawn_for_run = v_run AND s.state <> 'fitted'),
               'rolled', (SELECT count(*) FROM public.ottoq_wheel_set_moves m WHERE m.sim_run_id = v_run), 'work_after', public.ottoq_service_bay_work_min(v_run, v_here[1], false)) INTO v;
      RAISE EXCEPTION USING ERRCODE = 'P0893', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0893' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res <> '{"off": {"work_before": 15, "waits_here": "taken bay", "here_in_store": "in_wall", "out_in_store": "in_wall", "out_in_rack": "in_wall", "rolled": 0, "work_after": 15},
                "on": {"work_before": 15, "waits_here": "empty bay", "here_in_store": "in_wall", "out_in_store": "on_site", "out_in_rack": "on_site", "rolled": 1, "work_after": 25}}'::jsonb THEN
    RAISE EXCEPTION '0893 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_wheel_set_moves) THEN RAISE EXCEPTION '0893 V3: the self-test left something behind'; END IF;
  INSERT INTO _0893_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0893_the_wheel_racks_hold_the_wheels_of_the_cars_that_are_here', false, false,
  '0893: the racks at the service bays hold the wheels of the cars that are here or driving home, and a set is rolled to the empty bay when its car could be served there, behind the switch wheel_racks_hold_present_cars, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0893_selftest LIMIT 1), 'no result'), now());
COMMIT;

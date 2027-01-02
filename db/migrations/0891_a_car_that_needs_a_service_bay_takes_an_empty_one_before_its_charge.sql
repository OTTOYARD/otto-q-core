-- migration-version: 20270102055354
-- migration-name:    0891_a_car_that_needs_a_service_bay_takes_an_empty_one_before_its_charge
--
-- 0891  **A car that comes home with work for a service bay takes an empty bay first and charges afterwards. Behind a
--       switch, which is off.**
--
-- WHY. Today every car charges first, also when it came home for a repair and both service bays stand empty. After the
--   charge the bays may be full. On a plain evening of today's engine (run 5d7ae604-358b-4531-804d-4a005b0c324c, 116
--   cars, lab copy) a car came home at 8:22 PM with a 77-minute repair and both bays empty. It charged until 9:39 PM. By
--   then another car had one bay, and its own turn was booked for 12:59 AM.
--
-- The charger does not lose by it: the car charges after the repair, and the post it would have taken goes to the next
--   car in the line. In the lab's bays-only test this rule halves the share of cars that wait more than 30 minutes for a
--   service bay: 4.5 in 100 against 9.5 at 450 cars, 1.6 against 4.1 at 300
--   (lab/research/p4_max_throughput/sweeps/bays_alone.txt, 20,000 simulated days a line).
--
-- §1 WHAT THIS DOES, with the switch service_bay_before_charge at 1. It acts only where service_bay_stay_by_work (0878)
--   is 1 too, because it needs the true end of each stay.
--   (a) public.ottoq_takes_empty_service_bay_first is asked when a car's turn for a charger comes. It is true for a car
--       at the gate, or parked for at most 12 minutes, that has work for a service bay, while a bay stands empty that no
--       car ahead of it will take, with a technician free. Its wheels, when it comes for new ones, must stand by a bay
--       that is empty or will be within ten minutes. The car then gives back the post that was promised to it, and the
--       service step seats it. That step reads the 40 cars that have stood parked longest (0892 makes the number a
--       setting), so a car with 40 or more ahead of it keeps its post and charges first.
--   (b) At the gate it is given a parking stall and not told to go on to a charger.
--   (c) A car with work for a service bay that stands in a parking stall and still reads "at the gate" counts as parked
--       from then on. It keeps the minute it was parked, and with it its place in both lines. The service step fills the
--       bays from the parked cars, so a bay that opens later takes this car too, whether or not a bay was empty when it
--       came.
--   (d) A car that needs a service bay is not sent to a wash or a clean while a bay that it can use stands empty and a
--       technician is free (public.ottoq_service_bay_open_for).
--
-- WHERE (c) COMES FROM. In a demo of the live twin a solver may look first at every car that arrives
--   (public.ottoq_cuopt_defer_hold, run dial cuopt_first_refusal_max_defers 6, set by public.ottoq_agentic_arm). The
--   decision passes over the car meanwhile, and ottoq.ottoq_place_unplaced_vehicles gives it a parking stall without a
--   new state. In the rehearsal of the first live step (lab copy, the seed and clock of the live twin's demo 50ff39ea,
--   116 cars, a normal day, 9 hours) this file without (c) said each minute that such a car takes the empty bay, and
--   nothing moved it: the two cars with a fault for the bay were in it 45 and 107 minutes after the gate (run
--   70fbecba-1db0-4f40-8b24-6abf28be438c). With (c) the two cars that needed it were in it 2 minutes and 1 minute after
--   the gate (run 907d24ab-2f6a-4d75-bee2-d925abe7e396). The lab's own days could not show it: there every parked car
--   reads as parked (parking_matches_the_yard, 0881).
--
-- RULE 9: the car gets all of its work and its full charge, in another order. RULE 14: the car goes before no other car
--   that needs a bay, whoever owns it. After the bay it goes back into the charging line with the minutes that it has
--   stood waiting; its time in the bay does not count as waiting. RULE 15: no car goes to a service bay that would not
--   have gone.
--
-- §2 OFF. With the switch at 0 the function returns false before it reads or writes anything else, and the other two
--   branches are passed over.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. A car whose battery is very low goes to the bay first too; it uses no energy there.
--   When it leaves the bay the posts may be full: in the lab the longest such wait for a charger on four days was 18
--   minutes.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body of public.ottoq_decide_tick is
--   the one 0878 left, and the two helpers do not exist. P2 once. V2 each old text stands once, and the function is
--   stored as edited. V1 the function without its edits is the one from before. V3 on a finished run, rolled back: a
--   parked car with 30% battery, maintenance to do and a post promised to it goes to the post with the switch at 0 and to
--   the bay with it at 1, and gives the post back; the same holds when the car stands in its parking stall and still
--   reads "at the gate"; such a car that finds no post free and both bays closed is parked with the switch at 1, keeps
--   its minute, and takes the bay that opens 20 minutes after it was parked, and with the switch at 0 it still stands
--   there; a charged car that owes maintenance and a wash goes to the wash with it at 0 and to the bay with it at 1.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0895, 0893, 0892 must be undone before this one, in that order (those of them that are
--   applied). They change the same functions or use what this file makes, and a snapshot holds a whole function: put back
--   too early it takes their changes out without a word, and their own rollback then brings this file's half back. Then
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0891_pre'; DROP FUNCTION
--   public.ottoq_service_bay_open_for(uuid,uuid,uuid),
--   public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz); DELETE FROM public.ottoq_policy_params WHERE
--   param_key IN ('service_bay_before_charge'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('service_bay_before_charge'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0891_%'.
--
-- APPLIED 2027-01-02 at 05:53:54 UTC (11:53 PM CT on 2027-01-01), ledger 20270102055354, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 480e1eb04b6c9e3442bd8410ce6d7427f3afedc85f10caaeefcc9332b128f9c1,
--   31149 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0891 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0891 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_service_bay_work_min(uuid,uuid,boolean)') IS NULL THEN RAISE EXCEPTION '0891 P1: public.ottoq_service_bay_work_min(uuid,uuid,boolean) does not exist: apply 0878 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM 'e8872022cc78684b95e676e7f582aee0' THEN
    RAISE EXCEPTION '0891 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_service_bay_open_for(uuid,uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_takes_empty_service_bay_first(uuid,uuid,uuid,timestamptz)') IS NOT NULL THEN
    RAISE EXCEPTION '0891 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0891_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('service_bay_before_charge')) THEN
    RAISE EXCEPTION '0891 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0891_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_decide_tick(uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('service_bay_before_charge', '0891: at 1 a car that comes home with work for a service bay takes an empty bay first and charges afterwards, and is not sent to a wash while a bay it needs stands empty. Acts only where service_bay_stay_by_work is 1. At 0 it charges first, as before.', 0, 0, 1, 'ottoq_takes_empty_service_bay_first, ottoq_decide_tick', false);

-- ── a service bay that this car can use stands empty ──
CREATE FUNCTION public.ottoq_service_bay_open_for(p_sim_run_id uuid, p_depot_id uuid, p_vehicle_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_bays int; v_taken int;
BEGIN
  IF COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, p_vehicle_id, false), 0) <= 0 OR public.ottoq_wheel_set_waits(p_vehicle_id) THEN RETURN false; END IF;
  -- and a technician is free
  SELECT count(*), count(*) FILTER (WHERE s.current_vehicle_id IS NOT NULL) INTO v_bays, v_taken
    FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed');
  IF twin.ottoq_sim_lane_capacity(p_sim_run_id, 'service_staff', v_bays) - v_taken <= 0 THEN RETURN false; END IF;
  RETURN EXISTS (SELECT 1 FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed')
                    AND s.current_vehicle_id IS NULL AND public.ottoq_wheel_wall_admits(p_vehicle_id, s.id));
END
$function$;
COMMENT ON FUNCTION public.ottoq_service_bay_open_for(uuid, uuid, uuid) IS
  '0891: true when the car has work for a service bay, a bay that it can use stands empty and a technician is free.';

-- ── should this car, whose turn for a charger has come, take an empty service bay first? If so it gives its post back ──
CREATE FUNCTION public.ottoq_takes_empty_service_bay_first(p_sim_run_id uuid, p_depot_id uuid, p_vehicle_id uuid, p_clock timestamptz)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_state text; v_since timestamptz; v_bays int; v_empty int; v_ahead int;
BEGIN
  -- it writes (it gives back the car's charger), so it reads its dials itself and does nothing with either one off
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_before_charge', 0), 0) < 1
     OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) < 1 THEN RETURN false; END IF;
  IF COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, p_vehicle_id, false), 0) <= 0 OR public.ottoq_wheel_set_waits(p_vehicle_id) THEN RETURN false; END IF;
  -- parked, but nobody said so: a solver had the first look at the car, and ottoq_place_unplaced_vehicles gave it a stall and left it "at the gate". The service step fills the bays from the parked cars, so from
  -- here on it is one of them, and a bay that opens later takes it too. It keeps the minute it was parked: the microsecond stops trg_vehicle_state_change from stamping the run's clock on it
  UPDATE public.vehicles v SET current_state = 'staged_awaiting_service', last_state_change = v.last_state_change + interval '1 microsecond'
   WHERE v.id = p_vehicle_id AND v.current_state = 'arrived_at_gate' AND EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v.current_stall_id AND s.stall_type::text = 'staging');
  SELECT v.current_state::text, v.last_state_change INTO v_state, v_since FROM public.vehicles v WHERE v.id = p_vehicle_id;
  IF v_state NOT IN ('arrived_at_gate', 'staged_awaiting_service') OR v_since < p_clock - interval '12 minutes' THEN RETURN false; END IF;
  -- the service step, which would seat it, reads the 40 cars that have stood parked longest: a car behind them keeps its post
  IF (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND v.current_state = 'staged_awaiting_service' AND v.id <> p_vehicle_id
         AND (v_state = 'arrived_at_gate' OR (COALESCE(v.last_state_change, '-infinity'), v.id) < (v_since, p_vehicle_id))) >= 40 THEN RETURN false; END IF;
  SELECT count(*), count(*) FILTER (WHERE s.current_vehicle_id IS NULL) INTO v_bays, v_empty
    FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed');
  v_empty := LEAST(v_empty, twin.ottoq_sim_lane_capacity(p_sim_run_id, 'service_staff', v_bays) - (v_bays - v_empty));
  IF v_empty <= 0 THEN RETURN false; END IF;
  SELECT count(*) INTO v_ahead
    FROM public.vehicles v LEFT JOIN public.stalls s ON s.id = v.current_stall_id
   WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND v.id <> p_vehicle_id AND s.stall_type::text IS DISTINCT FROM 'service_bay'
     AND (v.current_state = 'charge_complete_holding'
          OR (v.current_state = 'staged_awaiting_service' AND (v_state = 'arrived_at_gate' OR (v.last_state_change, v.id) < (v_since, p_vehicle_id)))
          OR (v.current_state = 'arrived_at_gate' AND v_state = 'arrived_at_gate' AND (v.last_state_change, v.id) < (v_since, p_vehicle_id)))
     AND COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, v.id, false), 0) > 0 AND NOT public.ottoq_wheel_set_waits(v.id);
  IF v_empty - v_ahead <= 0 THEN RETURN false; END IF;
  -- when it comes for new wheels: they must stand by a bay that is empty now or within ten minutes
  IF NOT EXISTS (SELECT 1 FROM public.stalls s LEFT JOIN public.vehicles w ON w.id = s.current_vehicle_id
                  WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed')
                    AND public.ottoq_wheel_wall_admits(p_vehicle_id, s.id)
                    AND (w.id IS NULL OR (w.config->>'service_ends_at')::timestamptz <= p_clock + interval '10 minutes')) THEN RETURN false; END IF;
  UPDATE public.stalls SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
   WHERE depot_id = p_depot_id AND reserved_by = p_vehicle_id AND current_vehicle_id IS NULL AND stall_kind = 'charging';
  UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = p_clock, release_reason = 'takes_an_empty_service_bay_first'
   WHERE sim_run_id = p_sim_run_id AND vehicle_id = p_vehicle_id AND state = 'held' AND purpose IN ('charge_dcfc', 'charge_l2');
  RETURN true;
END
$function$;
COMMENT ON FUNCTION public.ottoq_takes_empty_service_bay_first(uuid, uuid, uuid, timestamptz) IS
  '0891: true when a car whose turn for a charger has come should take an empty service bay first; the charger promised to it is then given back. A car with bay work that stands in a parking stall and still reads "at the gate" is marked as parked here. False, and without any write, while service_bay_before_charge or service_bay_stay_by_work is 0.';
REVOKE ALL ON FUNCTION public.ottoq_service_bay_open_for(uuid, uuid, uuid), public.ottoq_takes_empty_service_bay_first(uuid, uuid, uuid, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_service_bay_open_for(uuid, uuid, uuid), public.ottoq_takes_empty_service_bay_first(uuid, uuid, uuid, timestamptz) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0891_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0891_patch VALUES
(1, 'public.ottoq_decide_tick(uuid)',
$o$  v_open_shop boolean := false;$o$,
$n$  v_bay_first boolean := false;                                                                     /* 0891 */
  v_open_shop boolean := false;$n$),
(2, 'public.ottoq_decide_tick(uuid)',
$o$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
$o$,
$n$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
  v_bay_first := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_before_charge', 0), 0) >= 1
                 AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) >= 1;    /* 0891: only together */
$n$),
(3, 'public.ottoq_decide_tick(uuid)',
$o$    v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
$o$,
$n$    /* 0891: with service_bay_before_charge on, a car that needs a service bay and finds one empty takes it, and charges after */
    IF v_bay_first AND public.ottoq_takes_empty_service_bay_first(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock) THEN
      v_proposal := jsonb_build_object('abstain', true, 'reason', 'takes_an_empty_service_bay_before_its_charge');
    ELSE
      v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
    END IF;
$n$),
(4, 'public.ottoq_decide_tick(uuid)',
$o$            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
$o$,
$n$            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
            IF v_bay_first AND v_proposal->>'reason' = 'takes_an_empty_service_bay_before_its_charge' AND v_disp->>'action' = 'proceed_to_charge' THEN   /* 0891 */
              v_disp := jsonb_build_object('action', 'temp_stage_await_resource', 'stage_from', v_clock, 'stage_until', v_clock + interval '15 minutes');
            END IF;
$n$),
(5, 'public.ottoq_decide_tick(uuid)',
$o$             AND NOT (p.lane = 'service_bay' AND public.ottoq_wheel_set_waits(k.vehicle_id))$o$,
$n$             AND NOT (p.lane = 'service_bay' AND public.ottoq_wheel_set_waits(k.vehicle_id))
             -- 0891: with service_bay_before_charge on, a car is not sent to a wash while a service bay it needs stands empty
             AND NOT (v_bay_first AND p.lane IN ('wash_bay', 'detail')
                      AND public.ottoq_service_bay_open_for(p_sim_run_id, v_depot, k.vehicle_id))$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0891_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0891 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0891 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0891_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0891_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0891_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0891 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0891_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  v_run uuid; v_depot uuid; v_clock timestamptz; v_car uuid; v_bay uuid; v_post uuid; v_place uuid; v_on integer; v_kind text; v jsonb; v_res jsonb := '{}'::jsonb;
  c_low constant jsonb := '[{"svc": "charge", "est_min": 40, "must_do": true, "status": "pending", "target_soc": 100}, {"svc": "mechanical_pm", "est_min": 40, "must_do": true, "status": "pending"}]';
  c_full constant jsonb := '[{"svc": "exterior_wash", "est_min": 10, "must_do": true, "status": "pending"}, {"svc": "mechanical_pm", "est_min": 40, "must_do": true, "status": "pending"}]';
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0891_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  SELECT y.id INTO v_car FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) AND NOT public.ottoq_wheel_set_waits(y.id) AND NOT public.ottoq_tire_job_owed(y.id, v_clock) ORDER BY y.id LIMIT 1;
  SELECT s.id INTO v_bay FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL ORDER BY s.stall_code LIMIT 1;
  SELECT s.id INTO v_post FROM public.stalls s JOIN public.ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
   WHERE s.depot_id = v_depot AND s.stall_type::text = 'dcfc' AND s.status::text IN ('available', 'reserved') AND s.current_vehicle_id IS NULL AND public.ottoq_port_side_fits_stall(v_run, v_car, s.id) ORDER BY (c.station_state = 'Available') DESC, s.stall_code LIMIT 1;
  SELECT s.id INTO v_place FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'staging' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL AND s.reserved_by IS NULL ORDER BY s.stall_code LIMIT 1;
  IF v_car IS NULL OR v_bay IS NULL OR v_post IS NULL OR v_place IS NULL THEN INSERT INTO _0891_selftest VALUES ('{"ran": false, "why": "the newest finished run has not a car out, and a service bay, a charging post and a parking stall without a car"}'); RETURN; END IF;
  -- low_battery: parked, a post promised to it. parked_from_the_gate: the same car, which stands in its stall and still reads "at the gate". both_bays_full_when_it_came: so does this one, but no post is free and both bays are closed
  -- when its turn comes; 20 minutes after it was parked a bay opens
  FOR v_on IN 0..1 LOOP
    FOREACH v_kind IN ARRAY ARRAY['low_battery', 'charged_owes_a_wash', 'parked_from_the_gate', 'both_bays_full_when_it_came'] LOOP
      BEGIN
        DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN ('service_bay_before_charge', 'service_bay_stay_by_work', 'proposer_seat');
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'service_bay_before_charge', v_on, '0891 self-test'), ('run', v_run, 'service_bay_stay_by_work', 1, '0891 self-test');
        UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;
        UPDATE public.ottoq_ocpp_chargers c SET station_state = 'Available', last_heartbeat_at = v_clock FROM public.stalls s WHERE s.id = v_post AND c.charger_id = s.ocpp_charger_id;
        -- nobody else asks for a bay or a post, and the wash bays are empty
        UPDATE public.vehicles SET current_state = 'staged_for_departure', current_stall_id = NULL WHERE current_stall_id IN (SELECT s.id FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'wash_bay');
        UPDATE public.stalls SET current_vehicle_id = NULL, status = 'available' WHERE depot_id = v_depot AND stall_type::text = 'wash_bay' AND status::text = 'occupied';
        UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) FROM public.stalls s WHERE s.id = b.stall_id AND (s.stall_type::text IN ('service_bay', 'wash_bay') OR s.id = v_post) AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
        UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
        UPDATE public.vehicles SET current_state = 'staged_for_departure' WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text IN ('staged_awaiting_service', 'arrived_at_gate');
        -- the car owes nothing but what this test gives it, whatever the last demo left on its card (a seat cleaning that is due would take it to a post with a cleaning arm, 0817)
        UPDATE public.vehicle_need_profile SET brake_wear_pct = 0, exterior_soil_level = 0, cabin_condition = 'clean', last_wash_at = v_clock, last_deep_clean_at = v_clock, last_calibration_at = v_clock, software_version = sw_target_version, item_retrieval_pending = false, rider_flag_pending = false, km_at_last_pm = odometer_km, last_tire_rotation_at = v_clock, open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
        UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run AND vehicle_id = v_car;
        DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = v_car;
        UPDATE public.ottoq_itinerary_legs SET status = 'skipped' WHERE sim_run_id = v_run AND vehicle_id = v_car AND status IN ('planned', 'active');
        UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = CASE v_kind WHEN 'charged_owes_a_wash' THEN c_full ELSE c_low END
         WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
        UPDATE public.vehicles SET current_state = CASE WHEN v_kind IN ('parked_from_the_gate', 'both_bays_full_when_it_came') THEN 'arrived_at_gate' ELSE 'staged_awaiting_service' END::vehicle_state, current_stall_id = v_place,
               current_soc = CASE v_kind WHEN 'charged_owes_a_wash' THEN 100 ELSE 30 END, last_state_change = v_clock - interval '2 minutes',
               config = config - 'exception' - 'bay_need' - 'service_done' WHERE id = v_car;
        UPDATE public.vehicles SET last_state_change = v_clock - CASE v_kind WHEN 'both_bays_full_when_it_came' THEN interval '20 minutes' ELSE interval '2 minutes' END WHERE id = v_car;   -- a trigger stamps the real time when the state changes
        UPDATE public.stalls SET current_vehicle_id = v_car, status = 'occupied' WHERE id = v_place;
        IF v_kind IN ('low_battery', 'parked_from_the_gate') THEN   -- a post is promised to it
          UPDATE public.stalls SET reserved_by = v_car, reserved_at = v_clock, reservation_expires_at = v_clock + interval '20 minutes' WHERE id = v_post;
          INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, during, state, purpose, booked_at_sim, why)
          VALUES (v_run, v_post, v_car, tstzrange(v_clock + interval '1 second', v_clock + interval '40 minutes', '[)'), 'held', 'charge_dcfc', v_clock, '0891 self-test');
        END IF;
        IF v_kind = 'both_bays_full_when_it_came' THEN
          UPDATE public.ottoq_ocpp_chargers c SET station_state = 'Unavailable' FROM public.stalls s WHERE s.depot_id = v_depot AND c.charger_id = s.ocpp_charger_id;
          UPDATE public.stalls SET status = 'maintenance' WHERE depot_id = v_depot AND stall_type::text = 'service_bay';
          PERFORM public.ottoq_decide_tick(v_run);
          v := (SELECT jsonb_build_object('then_it_reads', y.current_state, 'its_minute_is_kept', abs(EXTRACT(EPOCH FROM (v_clock - interval '20 minutes' - y.last_state_change))) < 1, 'and_it_was_sent', EXISTS (SELECT 1 FROM
                  public.ottoq_vehicle_commands c WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock AND c.payload ? 'stall_id')) FROM public.vehicles y WHERE y.id = v_car);
          UPDATE public.stalls SET status = 'available' WHERE id = v_bay;
        ELSE
          v := '{}'::jsonb;
        END IF;
        PERFORM public.ottoq_decide_tick(v_run);
        SELECT v || jsonb_build_object('goes_to', (SELECT s.stall_type FROM public.ottoq_vehicle_commands c JOIN public.stalls s ON s.id = (c.payload->>'stall_id')::uuid
                                                WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock ORDER BY c.command_id DESC LIMIT 1)) INTO v;
        IF v_kind IN ('low_battery', 'parked_from_the_gate') THEN
          v := v || jsonb_build_object('the_promised_post', (SELECT COALESCE(b.release_reason, b.state) FROM public.ottoq_stall_bookings b WHERE b.sim_run_id = v_run AND b.why = '0891 self-test'));
        END IF;
        RAISE EXCEPTION USING ERRCODE = 'P0891', MESSAGE = v::text;
      EXCEPTION WHEN SQLSTATE 'P0891' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on_' ELSE 'off_' END || v_kind, SQLERRM::jsonb);
      END;
    END LOOP;
  END LOOP;
  IF v_res#>>'{off_low_battery,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>>'{on_low_battery,goes_to}' IS DISTINCT FROM 'service_bay' OR v_res#>>'{on_low_battery,the_promised_post}' IS DISTINCT FROM 'takes_an_empty_service_bay_first'
     OR v_res#>>'{off_charged_owes_a_wash,goes_to}' IS DISTINCT FROM 'wash_bay' OR v_res#>>'{on_charged_owes_a_wash,goes_to}' IS DISTINCT FROM 'service_bay'
     OR v_res#>>'{off_parked_from_the_gate,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>>'{on_parked_from_the_gate,goes_to}' IS DISTINCT FROM 'service_bay'
     OR v_res#>>'{on_parked_from_the_gate,the_promised_post}' IS DISTINCT FROM 'takes_an_empty_service_bay_first'
     OR v_res->'off_both_bays_full_when_it_came' IS DISTINCT FROM '{"then_it_reads": "arrived_at_gate", "its_minute_is_kept": true, "and_it_was_sent": false, "goes_to": null}'::jsonb
     OR v_res->'on_both_bays_full_when_it_came' IS DISTINCT FROM '{"then_it_reads": "staged_awaiting_service", "its_minute_is_kept": true, "and_it_was_sent": false, "goes_to": "service_bay"}'::jsonb THEN
    RAISE EXCEPTION '0891 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0891 self-test') OR EXISTS (SELECT 1 FROM public.ottoq_stall_bookings WHERE why = '0891 self-test') THEN RAISE EXCEPTION '0891 V3: the self-test left something behind'; END IF;
  INSERT INTO _0891_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0891_a_car_that_needs_a_service_bay_takes_an_empty_one_before_its_charge', false, false,
  '0891: a car with work for a service bay takes an empty bay before its charge, behind the switch service_bay_before_charge, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0891_selftest LIMIT 1), 'no result'), now());
COMMIT;

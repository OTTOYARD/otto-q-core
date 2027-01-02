-- migration-version: 20270102053738
-- migration-name:    0878_a_car_stays_in_a_service_bay_as_long_as_its_work_takes
--
-- 0878  **A car stays in a service bay until the work it came in for can be done, and no bay is held for a car that is
--       not ready. Behind a switch, which is off.**
--
-- WHY. A service bay is booked for one planned step, and that step's length is a general figure: 40 minutes. When the
--   time is up, the bay's exit ticks off every job of the visit, whatever they need. On a plain evening of today's engine
--   (run 5d7ae604-358b-4531-804d-4a005b0c324c, 116 cars, 6 to 10 PM, lab copy) two cars came in for a repair that their
--   visits give 76 minutes. Both left after 40, with the repair recorded as done. So the bays look emptier than they are,
--   the next car's wait looks shorter than it is, and a car is called repaired that nobody could have repaired in that
--   time. CLAUDE.md rule 9: never shorten a required service.
--
-- The bays are also held ahead, for cars that are still out or still charging. On the same evening a car that was home
--   with a 77-minute repair since 8:22 PM was given a bay at 12:59 AM.
--
-- §1 WHAT THIS DOES, with the switch service_bay_stay_by_work at 1.
--   (a) public.ottoq_service_bay_work_min(run, car, seated) adds up the open service-bay work of a car. One technician
--       does the jobs one after another, each with its own minutes from the visit. The tire robot works beside the
--       technician. Worn brakes that are renewed on a maintenance visit come last (0870, 90 minutes with the robot's arms
--       parked). service_bay_changeover_min (3, assumed) is added to change cars in the bay.
--   (b) public.ottoq_service_bay_stays_follow_work sets the end of each stay to the start of the stay plus that work,
--       before the twin's service flow looks whose time is up. A job that is found during the stay lengthens it, a second
--       breakdown in the bay too. The booking of the bay and the plan's step get the same end.
--   (c) No service bay is held ahead (ottoq.ottoq_book_workflow_legs). The first car that is ready, in the engine's own
--       order, takes the first free bay. Washes are short and keep their holds. When the switch is turned on in a run
--       under way, the bays that are held ahead by then are given back in the next tick: a stay that gets longer would
--       run into them.
--   (d) A bay in use counts as free from the end of the job in it (ottoq.ottoq_stall_free_between), not 45 minutes from
--       now.
--   (e) A wash or a deep clean that is still open does not keep a car out of a service bay that it needs. Without a hold
--       a car that broke down in the depot with a clean still open would be let in by no door: the service step passes it
--       over for the clean, and the post that does the clean takes no broken car.
--
-- RULE 9: work gets its full time. No target, charge or need changes. RULE 14: the order of the line does not change.
--   RULE 15: no car goes to a service bay that would not have gone; each stays longer.
--
-- §2 OFF. With the switch at 0 the new step returns at once, every new branch is passed over, and the bays are held and
--   timed as before.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. Stays become longer, so two bays do less than the old figures say. The switch
--   service_bay_before_charge (0891) gives part of that back. At a depot with a real feed the technician ends the stay,
--   so nothing is re-timed there: that needs its own rule, and none is written here. The length of a repair (76 minutes
--   in the middle) and of a change of cars are assumptions until a real depot measures them.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the four bodies are those this file was
--   written against, and the two helpers do not exist. P2 once. V2 each old text stands once, and each function is stored
--   as edited. V1 each function without its edits is the one from before. V3 on a finished run, rolled back: a car with
--   maintenance and a calibration to do stays 40 minutes with the switch at 0 and 103 with it at 1; with a tire rotation
--   alone 40 and 15, and the bay is offered to the next car after that; a planned service step gets a bay ahead with the
--   switch at 0 and none with it at 1, and a bay that was held for another car before the stay got longer is given back
--   at 1 and stays held at 0; a car that broke down in the depot with a deep clean and its charge open is seen by the
--   service step only with it at 1.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0895, 0894, 0893, 0892, 0891, 0890, 0889 must be undone before this one, in that order
--   (those of them that are applied). They change the same functions or use what this file makes, and a snapshot holds a
--   whole function: put back too early it takes their changes out without a word, and their own rollback then brings this
--   file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0878_pre'; DROP FUNCTION
--   public.ottoq_service_bay_work_min(uuid,uuid,boolean),
--   public.ottoq_service_bay_stays_follow_work(uuid,uuid,timestamptz,boolean); DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('service_bay_stay_by_work', 'service_bay_changeover_min'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('service_bay_stay_by_work', 'service_bay_changeover_min');
--   DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0878_%'.
--
-- APPLIED 2027-01-02 at 05:37:38 UTC (11:37 PM CT on 2027-01-01), ledger 20270102053738, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 13d8babd9c8cc56d48c8e282c2af599870516c8f98946500685cd6e3a9cc5d61,
--   34008 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0878 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0878 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)'))
     IS DISTINCT FROM 'bf8ef966746df3b99742013600f8a35b' THEN
    RAISE EXCEPTION '0878 P1: twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)'))
     IS DISTINCT FROM '3908aa92a5287b9d717651335ca5e541' THEN
    RAISE EXCEPTION '0878 P1: ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])'))
     IS DISTINCT FROM 'cc13c46e802c4f4b694dec431c5498dc' THEN
    RAISE EXCEPTION '0878 P1: ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[]) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM '5e11d6855a8005da3515ac1211cf1442' THEN
    RAISE EXCEPTION '0878 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_service_bay_work_min(uuid,uuid,boolean)') IS NOT NULL
     OR to_regprocedure('public.ottoq_service_bay_stays_follow_work(uuid,uuid,timestamptz,boolean)') IS NOT NULL THEN
    RAISE EXCEPTION '0878 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0878_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('service_bay_stay_by_work', 'service_bay_changeover_min')) THEN
    RAISE EXCEPTION '0878 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0878_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)',
                    'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)',
                    'ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])',
                    'public.ottoq_decide_tick(uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('service_bay_stay_by_work', '0878 (CLAUDE.md rule 9): at 1 a car stays in a service bay as long as the open work on its visit takes, no service bay is held ahead for a car that is not ready, and an open wash or clean keeps no car out of a service bay it needs. At 0 a stay has the length of one planned step, and bays are held ahead, as before.', 0, 0, 1, 'ottoq_service_bay_stays_follow_work, ottoq_book_workflow_legs, ottoq_stall_free_between, ottoq_decide_tick', false),
  ('service_bay_changeover_min', '0878: minutes to change cars in a service bay: one out, the next one in and lifted. Assumed. Read only where service_bay_stay_by_work is 1.', 3, 0, 60, 'ottoq_service_bay_work_min', false);

-- ── the minutes of service-bay work a car has open. p_seated: it stands in the bay ──
CREATE FUNCTION public.ottoq_service_bay_work_min(p_sim_run_id uuid, p_vehicle_id uuid, p_seated boolean)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH w AS (
    SELECT a->>'svc' AS svc, COALESCE(NULLIF(a->>'est_min', '')::numeric, c.est_min_default) AS m
      FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
      JOIN public.service_cadence_policy c ON c.svc = a->>'svc' AND c.is_active AND c.lane = 'service_bay'
     WHERE n.visit_id = (SELECT n2.visit_id FROM public.ottoq_visit_needs n2
                          WHERE n2.vehicle_id = p_vehicle_id AND n2.sim_run_id = p_sim_run_id AND n2.status IN ('open', 'in_progress')
                          ORDER BY n2.created_at DESC, n2.visit_key DESC LIMIT 1)
       AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
    UNION ALL      -- the job the seat was for, when it is on no visit (a tire job of a car that was here when the run began)
    SELECT c.svc, c.est_min_default FROM public.vehicles v JOIN public.service_cadence_policy c ON c.svc = v.config->'bay_need'->>'svc' AND c.is_active AND c.lane = 'service_bay'
     WHERE p_seated AND v.id = p_vehicle_id
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                        WHERE n.vehicle_id = p_vehicle_id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress') AND a->>'svc' = c.svc
                          AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')))
  SELECT GREATEST(sum(m) FILTER (WHERE svc NOT IN ('tire_replacement', 'tire_rotation')), sum(m) FILTER (WHERE svc IN ('tire_replacement', 'tire_rotation')))
         + CASE WHEN bool_or(svc = 'mechanical_pm') AND public.ottoq_brake_renewal_due((SELECT p.brake_wear_pct FROM public.vehicle_need_profile p WHERE p.vehicle_id = p_vehicle_id))
                THEN public.ottoq_brake_job_minutes() ELSE 0 END
         + CASE WHEN count(*) > 0 THEN public.ottoq_policy_get(p_sim_run_id, 'service_bay_changeover_min', 3) ELSE 0 END      -- one car out, the next one in and lifted (assumed)
    FROM w
$function$;
COMMENT ON FUNCTION public.ottoq_service_bay_work_min(uuid, uuid, boolean) IS
  '0878: the minutes a car needs in a service bay for the work open on its visit, with the time to change cars. NULL when it has none.';

-- ── a stay ends when the work in it can be done ──
CREATE FUNCTION public.ottoq_service_bay_stays_follow_work(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamptz, p_feed_sim boolean)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE r record; v_min numeric; v_first numeric; v_end timestamptz; v_n int := 0;
BEGIN
  IF p_sim_run_id IS NULL OR p_depot_id IS NULL OR p_clock IS NULL
     OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) < 1 THEN
    RETURN 0;
  END IF;
  -- at a depot with a real feed the technician ends the stay: nothing is written there until that rule is built
  IF NOT COALESCE(p_feed_sim, true) THEN RETURN 0; END IF;
  -- a run in which the switch is turned on under way: the bays held ahead by then go back, or a stay that gets longer runs into them
  BEGIN
    WITH back AS (
      UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(p_clock, b.booked_at_sim), release_reason = 'no_service_bay_is_held_ahead'
        FROM public.stalls s
       WHERE s.id = b.stall_id AND s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay'
         AND b.sim_run_id = p_sim_run_id AND b.state = 'held' AND lower(b.during) > p_clock
      RETURNING b.stall_id, b.vehicle_id)
    UPDATE public.stalls s SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
      FROM back WHERE s.id = back.stall_id AND s.reserved_by = back.vehicle_id AND s.current_vehicle_id IS NULL;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'service_bay_stay_by_work (bays held ahead): % %', SQLSTATE, SQLERRM;
  END;
  FOR r IN SELECT v.id, v.last_state_change AS seat, v.current_stall_id AS bay, v.config->>'service_ends_at' AS ends, v.config->'bay_need'->>'ends_at' AS need_ends,
                  v.config->'bay_seat_work' AS had, public.ottoq_vehicle_fault_open(v.config) AND (v.config->'exception'->>'flagged_at')::timestamptz > v.last_state_change AS broke_here
             FROM public.vehicles v
            WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND v.current_state = 'in_service_bay' AND v.last_state_change <= p_clock
              AND NOT COALESCE((v.config->>'service_done')::boolean, false)
            ORDER BY v.id LOOP
    BEGIN
    v_min := public.ottoq_service_bay_work_min(p_sim_run_id, r.id, true);
    CONTINUE WHEN COALESCE(v_min, 0) <= 0;
    v_first := CASE WHEN (r.had->>'seat')::timestamptz = r.seat THEN (r.had->>'min')::numeric ELSE v_min END;      -- what it came in with
    IF r.broke_here THEN v_min := GREATEST(v_min, v_first + (SELECT c.est_min_default FROM public.service_cadence_policy c WHERE c.svc = 'fault_repair' AND c.is_active LIMIT 1)); END IF;
    v_end := r.seat + make_interval(secs => round(v_min * 60));
    CONTINUE WHEN r.ends IS NOT NULL AND r.ends::timestamptz = v_end;
    UPDATE public.vehicles
       SET config = jsonb_set(CASE WHEN jsonb_typeof(config->'bay_need') = 'object' AND r.need_ends IS NOT DISTINCT FROM r.ends
                                   THEN jsonb_set(config, '{bay_need,ends_at}', to_jsonb(v_end::text)) ELSE config END,
                              '{service_ends_at}', to_jsonb(v_end::text)) || jsonb_build_object('bay_work_min', v_min, 'bay_seat_work', jsonb_build_object('seat', r.seat, 'min', v_first))
     WHERE id = r.id;
    UPDATE public.ottoq_stall_bookings SET during = tstzrange(lower(during), GREATEST(v_end, p_clock + interval '1 minute'), '[)')
     WHERE sim_run_id = p_sim_run_id AND stall_id = r.bay AND vehicle_id = r.id AND state = 'active' AND lower(during) <= p_clock;
    UPDATE public.ottoq_itinerary_legs SET planned_end_sim = GREATEST(v_end, p_clock + interval '1 minute')
     WHERE sim_run_id = p_sim_run_id AND vehicle_id = r.id AND leg_type = 'service' AND status = 'active' AND actual_end_sim IS NULL;
    v_n := v_n + 1;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'service_bay_stay_by_work (vehicle %): % %', r.id, SQLSTATE, SQLERRM;
    END;
  END LOOP;
  RETURN v_n;
END
$function$;
COMMENT ON FUNCTION public.ottoq_service_bay_stays_follow_work(uuid, uuid, timestamptz, boolean) IS
  '0878: sets the end of each service-bay stay to its start plus the work open on the car, and says how many it changed. Does nothing while service_bay_stay_by_work is 0.';
REVOKE ALL ON FUNCTION public.ottoq_service_bay_work_min(uuid, uuid, boolean), public.ottoq_service_bay_stays_follow_work(uuid, uuid, timestamptz, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_service_bay_work_min(uuid, uuid, boolean), public.ottoq_service_bay_stays_follow_work(uuid, uuid, timestamptz, boolean) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0878_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0878_patch VALUES
(1, 'twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)',
$o$  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;$o$,
$n$  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;
  -- 0878: with service_bay_stay_by_work on, a seat in a service bay lasts as long as the work open on its car, before
  -- STEP 1 reads its timer. Off, this returns at once and nothing changes.
  PERFORM public.ottoq_service_bay_stays_follow_work(p_sim_run_id, p_depot_id, p_sim_clock_now, v_feed_sim);$n$),
(2, 'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)',
$o$IF v_leg.leg_type = 'service' AND public.ottoq_wheel_set_waits(p_vehicle_id) THEN$o$,
$n$IF v_leg.leg_type = 'service' AND (public.ottoq_wheel_set_waits(p_vehicle_id)
         -- 0878: with service_bay_stay_by_work on, no service bay is held ahead: a car is seated when it is ready
         OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) >= 1) THEN$n$),
(3, 'ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,integer,integer,text[],timestamptz,text)',
$o$'stall_type', v_want_type, 'reason', 'wheel_set_not_in_wall');$o$,
$n$'stall_type', v_want_type, 'reason', CASE WHEN public.ottoq_wheel_set_waits(p_vehicle_id) THEN 'wheel_set_not_in_wall' ELSE 'no_service_bay_is_held_ahead' END);$n$),
(4, 'ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])',
$o$      (public.ottoq_policy_get(p_sim_run_id, 'calendar_occupancy_guard', 0) >= 1) AS guard_on,
$o$,
$n$      (public.ottoq_policy_get(p_sim_run_id, 'calendar_occupancy_guard', 0) >= 1) AS guard_on,
      (public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0) >= 1) AS stay_by_work,   -- 0878
$n$),
(5, 'ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])',
$o$                 COALESCE(
                   (SELECT min(l.planned_end_sim)$o$,
$n$                 COALESCE(
                   -- 0878: with service_bay_stay_by_work on, a service bay in use is free when the booking of the job in it ends
                   CASE WHEN g.stay_by_work AND s.stall_type::text = 'service_bay' THEN
                     (SELECT max(upper(b2.during)) FROM public.ottoq_stall_bookings b2
                       WHERE b2.sim_run_id = p_sim_run_id AND b2.stall_id = s.id
                         AND b2.vehicle_id = s.current_vehicle_id AND b2.state = 'active' AND upper(b2.during) > g.now_sim) END,
                   (SELECT min(l.planned_end_sim)$n$),
(6, 'public.ottoq_decide_tick(uuid)',
$o$  v_open_shop boolean := false;$o$,
$n$  v_stay_by_work boolean := false;                                                                  /* 0878 */
  v_open_shop boolean := false;$n$),
(7, 'public.ottoq_decide_tick(uuid)',
$o$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
$o$,
$n$  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
  v_stay_by_work := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) >= 1;   /* 0878 */
$n$),
(8, 'public.ottoq_decide_tick(uuid)',
$o$                          AND a->>'svc' IN ('exterior_wash','interior_deep_clean')
                          AND COALESCE(a->>'must_do','false') = 'true'$o$,
$n$                          AND a->>'svc' IN ('exterior_wash','interior_deep_clean')
                          -- 0878: with service_bay_stay_by_work on, a wash still open keeps no car out of a service bay it needs
                          AND CASE WHEN v_stay_by_work
                                   THEN COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, v.id, false), 0) = 0 ELSE true END
                          AND COALESCE(a->>'must_do','false') = 'true'$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0878_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0878 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0878 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0878_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0878_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0878_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0878 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0878_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'service_bay_stay_by_work'; v_run uuid; v_depot uuid; v_clock timestamptz; v_cars uuid[]; v_bay uuid; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
  c_long constant jsonb := '[{"svc": "mechanical_pm", "est_min": 40, "must_do": true, "status": "pending"}, {"svc": "sensor_calibration", "est_min": 60, "must_do": true, "status": "pending"}]';
  c_short constant jsonb := '[{"svc": "tire_rotation", "est_min": 12, "must_do": true, "status": "pending"}]';
  c_broken constant jsonb := '[{"svc": "fault_repair", "est_min": 76, "must_do": true, "status": "pending"}, {"svc": "interior_deep_clean", "est_min": 20, "must_do": true, "status": "pending"},
                                {"svc": "charge", "est_min": 25, "must_do": true, "status": "pending", "target_soc": 100}]';
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0878_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  -- three cars that stand on no stall and had a plan and a visit in this run, and a free bay
  SELECT array_agg(x.id ORDER BY x.id) INTO v_cars FROM (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_itineraries i WHERE i.vehicle_id = y.id AND i.sim_run_id = v_run) ORDER BY y.id LIMIT 3) x;
  SELECT s.id INTO v_bay FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL ORDER BY s.stall_code LIMIT 1;
  IF COALESCE(cardinality(v_cars), 0) < 3 OR v_bay IS NULL THEN INSERT INTO _0878_selftest VALUES ('{"ran": false, "why": "the newest finished run has not three cars out and a free service bay"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);   -- the tick's own path
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'calendar_occupancy_guard', 'service_bay_changeover_min');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0878 self-test'), ('run', v_run, 'calendar_occupancy_guard', 1, '0878 self-test');
      -- nobody else is in a service bay or asks for one
      UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) FROM public.stalls s WHERE s.id = b.stall_id AND s.stall_type::text = 'service_bay' AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      -- and none of the three owes anything but what this test gives it, whatever the last demo left on its card
      UPDATE public.vehicle_need_profile SET brake_wear_pct = 0, exterior_soil_level = 0, cabin_condition = 'clean', last_wash_at = v_clock, last_deep_clean_at = v_clock, last_calibration_at = v_clock, software_version = sw_target_version, item_retrieval_pending = false, rider_flag_pending = false, km_at_last_pm = odometer_km, last_tire_rotation_at = v_clock, open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = ANY (v_cars);
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run AND vehicle_id = ANY (v_cars);
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = ANY (v_cars);
      UPDATE public.ottoq_itinerary_legs SET status = 'skipped' WHERE sim_run_id = v_run AND vehicle_id = ANY (v_cars) AND status IN ('planned', 'active');
      -- the first car has just taken the bay, for 40 minutes, with 100 minutes of work
      UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = c_long
       WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_cars[1] AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      UPDATE public.vehicles SET current_state = 'in_service_bay', current_stall_id = v_bay, last_state_change = v_clock,
             config = (config - 'exception' - 'bay_need' - 'service_done' - 'bay_seat_work') || jsonb_build_object('service_ends_at', v_clock + interval '40 minutes') WHERE id = v_cars[1];
      UPDATE public.vehicles SET last_state_change = v_clock WHERE id = v_cars[1];   -- a trigger stamps the real time when the state changes and this value does not
      UPDATE public.stalls SET current_vehicle_id = v_cars[1], status = 'occupied' WHERE id = v_bay;
      INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, during, state, purpose, booked_at_sim, why)
      VALUES (v_run, v_bay, v_cars[1], tstzrange(v_clock, v_clock + interval '40 minutes', '[)'), 'active', 'service', v_clock, '0878 self-test');
      -- and the bay was promised to the second car after those 40 minutes
      INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, during, state, purpose, booked_at_sim, why)
      VALUES (v_run, v_bay, v_cars[2], tstzrange(v_clock + interval '50 minutes', v_clock + interval '90 minutes', '[)'), 'held', 'service', v_clock, '0878 self-test, held ahead');
      PERFORM twin.ottoq_sim_advance_service_flow(v_run, v_clock + interval '1 minute', 1, v_depot);
      SELECT jsonb_build_object('stay_min', round(extract(epoch FROM (x.config->>'service_ends_at')::timestamptz - v_clock) / 60),
               'booked_min', (SELECT round(extract(epoch FROM upper(b.during) - v_clock) / 60) FROM public.ottoq_stall_bookings b WHERE b.sim_run_id = v_run AND b.why = '0878 self-test'),
               'the_hold_ahead', (SELECT b.state FROM public.ottoq_stall_bookings b WHERE b.sim_run_id = v_run AND b.why = '0878 self-test, held ahead')) INTO v FROM public.vehicles x WHERE x.id = v_cars[1];
      UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = v_clock WHERE sim_run_id = v_run AND why = '0878 self-test, held ahead' AND state = 'held';   -- out of the way of the next steps
      -- the same car with one short job: when is the bay offered to the next one
      UPDATE public.ottoq_visit_needs n SET atoms = c_short WHERE n.vehicle_id = v_cars[1] AND n.sim_run_id = v_run AND n.status = 'in_progress';
      PERFORM twin.ottoq_sim_advance_service_flow(v_run, v_clock + interval '2 minutes', 1, v_depot);
      v := v || (SELECT jsonb_build_object('short_stay_min', round(extract(epoch FROM (x.config->>'service_ends_at')::timestamptz - v_clock) / 60)) FROM public.vehicles x WHERE x.id = v_cars[1])
             || jsonb_build_object('free_after_20_min', EXISTS (SELECT 1 FROM ottoq.ottoq_stall_free_between(v_run, v_depot, v_clock + interval '20 minutes', v_clock + interval '30 minutes', 'service_bay', NULL, 10, NULL) f WHERE f.stall_id = v_bay));
      -- the second car has a service step planned in two hours
      INSERT INTO public.ottoq_itinerary_legs (itinerary_id, sim_run_id, vehicle_id, seq, leg_type, planned_start_sim, planned_end_sim, status, duration_basis)
      SELECT i.itinerary_id, v_run, v_cars[2], 9001, 'service', v_clock + interval '2 hours', v_clock + interval '160 minutes', 'planned', '{"by": "0878 self-test"}' FROM public.ottoq_vehicle_itineraries i WHERE i.vehicle_id = v_cars[2] AND i.sim_run_id = v_run ORDER BY i.sim_created_at DESC, i.itinerary_id LIMIT 1;
      v := v || (SELECT jsonb_build_object('held_ahead', b.j->'booked', 'why_not', b.j#>>'{legs,0,reason}') FROM (SELECT ottoq.ottoq_book_workflow_legs(v_run, v_cars[2], v_depot, v_clock) AS j) b);
      -- the third car broke down in the depot, with a deep clean and its charge still open
      UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = c_broken
       WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_cars[3] AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service', current_soc = 40, last_state_change = v_clock - interval '5 minutes',
             config = (config - 'bay_need' - 'service_done') || jsonb_build_object('exception', jsonb_build_object('by', '0878 self-test', 'flagged_at', v_clock - interval '5 minutes')) WHERE id = v_cars[3];
      UPDATE public.vehicles SET last_state_change = v_clock - interval '5 minutes' WHERE id = v_cars[3];
      UPDATE public.ottoq_visit_needs n SET status = 'superseded' WHERE n.vehicle_id = v_cars[1] AND n.sim_run_id = v_run AND n.status = 'in_progress';
      v := v || jsonb_build_object('seen_before', (SELECT count(*) FROM public.ottoq_decisions d WHERE d.sim_run_id = v_run AND d.entity_id = v_cars[3] AND d.proposed_action->>'verb' = 'admit_service'));
      UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;   -- the service step reads the visits of the run that is on; undone with the rest
      PERFORM public.ottoq_decide_tick(v_run);
      v := v || jsonb_build_object('the_service_step_sees_it', (SELECT count(*) FROM public.ottoq_decisions d WHERE d.sim_run_id = v_run AND d.entity_id = v_cars[3] AND d.proposed_action->>'verb' = 'admit_service') - (v->>'seen_before')::integer);
      RAISE EXCEPTION USING ERRCODE = 'P0878', MESSAGE = (v - 'seen_before')::text;
    EXCEPTION WHEN SQLSTATE 'P0878' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"stay_min": 40, "booked_min": 40, "the_hold_ahead": "held", "short_stay_min": 40, "free_after_20_min": false, "held_ahead": 1, "why_not": null, "the_service_step_sees_it": 0}'::jsonb
     OR v_res->'on' IS DISTINCT FROM '{"stay_min": 103, "booked_min": 103, "the_hold_ahead": "released", "short_stay_min": 15, "free_after_20_min": true, "held_ahead": 0, "why_not": "no_service_bay_is_held_ahead", "the_service_step_sees_it": 1}'::jsonb THEN
    RAISE EXCEPTION '0878 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_stall_bookings WHERE why LIKE '0878 self-test%') THEN RAISE EXCEPTION '0878 V3: the self-test left something behind'; END IF;
  INSERT INTO _0878_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0878_a_car_stays_in_a_service_bay_as_long_as_its_work_takes', false, false,
  '0878: a car stays in a service bay as long as its work takes, and no service bay is held ahead, behind the switch service_bay_stay_by_work, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0878_selftest LIMIT 1), 'no result'), now());
COMMIT;

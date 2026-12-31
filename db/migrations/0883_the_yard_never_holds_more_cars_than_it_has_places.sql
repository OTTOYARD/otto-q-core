-- migration-version: PENDING
-- migration-name:    0883_the_yard_never_holds_more_cars_than_it_has_places
--
-- 0883  **When the yard is full, a car that is finished and free to go leaves, also when no rider asks for one. Behind a
--       switch, which is off.**
--
-- WHY. The twin lets any number of cars stand in the depot. With 116 cars that never shows. With 300 it does: on a first
--   lab night 270 cars stood in a depot with 101 parking stalls, 30 charging posts and 5 bays. A test with several
--   hundred cars says nothing if most of them stand nowhere. And in a real yard a car on a post cannot move off it when
--   no stall is free, so the next car cannot charge.
--
-- §1 WHAT THIS DOES.
--   (a) public.ottoq_depot_places(depot) counts the places where a car can stand between two jobs: the parking stalls and
--       the charging posts that are not closed. At the twin depot 131.
--   (b) public.ottoq_yard_excess(run) says how many cars are too many. Two things must hold: cars that rest or wait fill
--       all but yard_swap_stalls (6) of the parking stalls, so that a car can always leave a post, and those cars, the
--       cars on posts and the cars driving home together fit the places. A car in a bay stands in the bay. The 12
--       inspection places are kept for arriving cars, as today.
--   (c) With the switch yard_holds_only_its_places at 1 twin.ottoq_sim_auto_dispatch_tick sends out at least that many
--       cars.
--
-- RULE 9: only a car that is finished, checked and free to go is ever sent (0543). If too few are, the yard stays too
--   full until some are. RULE 13: no limit on how many cars a person can put into a run; the depot shows what it can
--   hold. RULE 14: the order in which ready cars leave does not change.
--
-- §2 OFF. With the switch at 0 the excess is 0, and the number to send is at least 0 already.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. A car that is sent out without a rider has to stand somewhere. In the lab it parks
--   near where riders will be and uses no power for driving; at night with 450 cars that is up to 304 of them. Where they
--   park is a real cost and a question for Chase. The twin itself does not know such a place yet: a car that it sends out
--   drives as if it had riders. That is the world's part and not in this file. With 116 cars the switch changes nothing:
--   the whole fleet fits the 131 places, and the 95 for resting are passed only if more than 95 cars rest at once.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back, at 2 AM with ready cars in the depot and no rider
--   asking: with the switch at 0 none leaves. With it at 1 and a yard made three stalls too small for the cars that rest,
--   three leave.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0883_pre'; DROP FUNCTION
--   public.ottoq_depot_places(uuid), public.ottoq_yard_excess(uuid); DELETE FROM public.ottoq_policy_params WHERE
--   param_key IN ('yard_holds_only_its_places', 'yard_swap_stalls'); DELETE FROM public.ottoq_policy_param_catalog WHERE
--   param_key IN ('yard_holds_only_its_places', 'yard_swap_stalls'); DELETE FROM public.ottoq_cert_lineage WHERE name
--   LIKE '0883_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0883 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0883 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'f453ea975dd2cbba560cccf56f7ec7cb' THEN
    RAISE EXCEPTION '0883 P1: twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_depot_places(uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_yard_excess(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0883 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0883_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('yard_holds_only_its_places', 'yard_swap_stalls')) THEN
    RAISE EXCEPTION '0883 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0883_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('yard_holds_only_its_places', '0883: at 1 the dispatcher sends finished cars out when the yard holds more cars than it has places (public.ottoq_yard_excess), also when no rider asks for one. At 0 any number of cars may stand in the depot, as before.', 0, 0, 1, 'ottoq_yard_excess, ottoq_sim_auto_dispatch_tick', false),
  ('yard_swap_stalls', '0883: parking stalls that stay free of resting cars, so that a car can leave a charging post before the next one takes it. Read only where yard_holds_only_its_places is 1.', 6, 0, 1000, 'ottoq_yard_excess', false);

-- ── where a car can stand between two jobs: parking stalls and charging posts; a post under repair still holds a car ──
CREATE FUNCTION public.ottoq_depot_places(p_depot_id uuid) RETURNS integer
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT count(*)::integer FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_kind::text IN ('staging', 'charging') AND s.status::text <> 'closed'
$fn$;
COMMENT ON FUNCTION public.ottoq_depot_places(uuid) IS
  '0883: the places of a depot where a car can stand between two jobs (parking stalls and charging posts that are not closed). Not the bays, the inspection places or the retired stalls.';

-- ── how many cars the yard has too many; 0 while yard_holds_only_its_places is 0 ──
CREATE FUNCTION public.ottoq_yard_excess(p_sim_run_id uuid) RETURNS integer
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'yard_holds_only_its_places', 0), 0) < 1 THEN 0 ELSE (
    SELECT GREATEST(0,
             c.resting - (p.parking - public.ottoq_policy_get(p_sim_run_id, 'yard_swap_stalls', 6)),
             c.driving_home + c.on_posts + c.resting - p.places)::integer
      FROM (SELECT count(*) FILTER (WHERE v.current_state::text = 'en_route_to_depot') AS driving_home,
                   count(*) FILTER (WHERE v.current_state::text <> 'en_route_to_depot' AND s.stall_type::text = 'dcfc') AS on_posts,
                   count(*) FILTER (WHERE v.current_state::text <> 'en_route_to_depot' AND COALESCE(s.stall_type::text, '') NOT IN ('dcfc', 'wash_bay', 'service_bay')) AS resting
              FROM public.ottoq_sim_runs r JOIN public.vehicles v ON v.home_depot_id = r.depot_id AND v.category = 'autonomous'
              LEFT JOIN public.stalls s ON s.id = v.current_stall_id
             WHERE r.sim_run_id = p_sim_run_id AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment')
               AND NOT (v.current_state::text = 'offline' AND v.current_stall_id IS NULL)) c,
           (SELECT public.ottoq_depot_places(r.depot_id) AS places,
                   (SELECT count(*) FROM public.stalls s WHERE s.depot_id = r.depot_id AND s.stall_kind::text = 'staging' AND s.status::text <> 'closed') AS parking
              FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id) p) END
$fn$;
COMMENT ON FUNCTION public.ottoq_yard_excess(uuid) IS
  '0883: how many cars the depot of a run holds more than its yard can hold. 0 while yard_holds_only_its_places is 0.';
REVOKE ALL ON FUNCTION public.ottoq_depot_places(uuid), public.ottoq_yard_excess(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_depot_places(uuid), public.ottoq_yard_excess(uuid) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0883_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0883_patch VALUES
(1, 'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)',
$o$  v_to_dispatch := GREATEST(0, v_desired_deployed - v_currently_deployed);
$o$,
$n$  v_to_dispatch := GREATEST(0, v_desired_deployed - v_currently_deployed, public.ottoq_yard_excess(p_sim_run_id));   -- 0883: a yard that is too full
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0883_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0883 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0883 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0883_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0883_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0883_pre' AND s.object_name = f.fn) THEN
      RAISE EXCEPTION '0883 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0883_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'yard_holds_only_its_places'; v_run uuid; v_depot uuid; v_clock timestamptz; v_night timestamptz; v_cars uuid[]; v_on integer; v_rest integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0883_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  v_night := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 2 hours') AT TIME ZONE 'America/Chicago';
  SELECT array_agg(x.id) INTO v_cars FROM public.vehicles x JOIN public.stalls s ON s.id = x.current_stall_id AND s.stall_kind::text = 'staging'
   WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status IN ('active', 'returning'));
  IF COALESCE(cardinality(v_cars), 0) < 5 THEN INSERT INTO _0883_selftest VALUES ('{"ran": false, "why": "the newest finished run has fewer than five parked cars"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'yard_swap_stalls', 'overnight_recall_enabled', 'deploy_release_per_tick_cap', 'deploy_peak_fraction');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0883 self-test'), ('run', v_run, 'overnight_recall_enabled', 0, '0883 self-test'),
        ('run', v_run, 'deploy_release_per_tick_cap', 20, '0883 self-test'), ('run', v_run, 'deploy_peak_fraction', 0, '0883 self-test');
      -- no rider asks for a car (deploy_peak_fraction 0); the cars that are parked in the depot are full, clean, sound and ready to leave
      UPDATE public.vehicles x SET current_state = 'staged_for_departure', current_soc = 100 WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.id = ANY (v_cars);
      UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_night, last_deep_clean_at = v_night WHERE p.vehicle_id = ANY (v_cars);
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      SELECT count(*) INTO v_rest FROM public.vehicles x LEFT JOIN public.stalls s ON s.id = x.current_stall_id
       WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot') AND COALESCE(s.stall_type::text, '') NOT IN ('dcfc', 'wash_bay', 'service_bay')
         AND NOT (x.current_state::text = 'offline' AND x.current_stall_id IS NULL);
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
      SELECT 'run', v_run, 'yard_swap_stalls', count(*) - (v_rest - 3), '0883 self-test' FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'staging' AND s.status::text <> 'closed';
      v := jsonb_build_object('resting', v_rest, 'too_many', public.ottoq_yard_excess(v_run));
      v := v || jsonb_build_object('sent', twin.ottoq_sim_auto_dispatch_tick(v_run, v_night, 1), 'places', public.ottoq_depot_places(v_depot));
      RAISE EXCEPTION USING ERRCODE = 'P0883', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0883' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{off,too_many}' IS DISTINCT FROM '0' OR v_res#>>'{off,sent}' IS DISTINCT FROM '0' OR v_res#>>'{on,too_many}' IS DISTINCT FROM '3' OR v_res#>>'{on,sent}' IS DISTINCT FROM '3' THEN
    RAISE EXCEPTION '0883 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key IN (k, 'yard_swap_stalls')) THEN RAISE EXCEPTION '0883 V3: the self-test left something behind'; END IF;
  INSERT INTO _0883_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0883_the_yard_never_holds_more_cars_than_it_has_places', false, false,
  '0883: finished cars leave when the yard holds more cars than it has places, behind the switch yard_holds_only_its_places, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0883_selftest LIMIT 1), 'no result'), now());
COMMIT;

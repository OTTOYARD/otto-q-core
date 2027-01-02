-- migration-version: PENDING
-- migration-name:    0907_a_run_opens_on_a_depot_that_has_been_at_work
--
-- 0907  **A run opens on a depot that has been at work: no more cars in it than it has places, and no more of them with
--       something to do than it has fast chargers. Behind a switch, which is off.**
--
-- WHY. The step that opens a run (twin.ottoq_sim_seed_fleet) deals every car that riders do not ask for into the depot,
--   most of them with a low battery: 55 in 100 at the gate with 12 to 47%, 25 in 100 waiting for a service, 20 in 100
--   charged. With 116 cars at 8 AM that is a depot at work: 25 cars, about 14 of them low, for 30 fast chargers. With
--   hundreds of cars, or at an hour when few riders ask (0899), it is a crowd that no working depot has. On a copy of the
--   live database a Saturday with 250 cars opened at 8 AM with 118 cars in the depot, 67 of them at the gate with a low
--   battery, and with 400 cars 188 cars stood in a yard that has 131 places. The line from that first minute would be the
--   demo's and not the depot's. In the lab's measured weeks a fleet of 250 has 7 to 17 cars on the chargers at 8 AM, none
--   waiting, 70 to 96 ready in the yard, and the rest outside; 400 cars have 14 to 26 on the chargers and about 96 ready
--   (lab/research/p4_max_throughput/fast_model.py, 16 plays of each day of the week, in mild air and at 4 C; only 400
--   cars on a day near freezing have a line, and those are more than that day's depot can look after).
--
-- §1 WHAT THIS DOES. With the switch boot_working_depot at 1 a run opens like this. (a) No more cars stand in the depot
--   than it has places for: the parking stalls and charging posts that are open, less the stalls that stay free so that a
--   car can leave a post (public.ottoq_depot_places and yard_swap_stalls, both 0883). At the twin depot that is 125. The
--   others are out, also when riders ask for fewer: on the road of 0900 a car that nobody asks for stands in the city.
--   (b) Of the cars in the depot as many as there are open fast chargers are dealt as before, so the arms have work from
--   the first minute. Every other one is done: charged to its owner's level, with nothing to do, ready to leave. Two
--   functions say the numbers, public.ottoq_opening_share and public.ottoq_opening_jobs, and two places ask them:
--   twin.ottoq_sim_seed_fleet and public.ottoq_sim_run_scenario, which sends the cars out.
--
-- §2 OFF. With the switch at 0 the first function gives back the share that it was given, and the second gives NULL, so
--   that every car of the depot is dealt as before. At 1 a run with no more cars in the depot than it has places and fast
--   chargers opens as at 0, to the last row: the 116 cars at 8 AM do, by the hand-set curve.
--
-- §3 WHAT THIS DOES NOT DO. It sets how a simulated day begins, and nothing after it: OTTO-Q decides from the first
--   minute as before. Which needs a car has on its card, its wash days and its codes stay as they are drawn. It does
--   nothing at a real depot: no run of one is opened by these two functions, and in such a run (run_by production_live)
--   both new functions answer as with the switch at 0. The older form of the seed without an hour
--   (twin.ottoq_sim_seed_fleet(uuid, bigint)) is left as it is; no run is opened with it. RULE 9: no need is dropped, no
--   charge is cut short, and no car leaves with a need open.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back: the seed of a run that opens at 3 AM,
--   when nearly the whole fleet is in the depot. At 0 most of its cars have something to do. At 1 at most as many as the
--   depot has fast chargers, each of the others is ready and charged to its owner's level, and none of the dealt ones is
--   another car than at 0. Then with most of the parking closed: at 1 so many cars are made ready to leave that the
--   others fit, at 0 as many as riders ask for. At 8 AM with as many open fast chargers as cars in the depot, 1 gives
--   every car what 0 gives it. At last it opens a Normal Day at 3 AM with the parking closed, by the function that a
--   demo's start calls: at 1 the cars that are not out fit the places, at 0 they do not. In a run of the real depot the
--   two new functions answer as at 0.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0907_pre'; DROP FUNCTION
--   public.ottoq_opening_share(uuid,uuid,numeric), public.ottoq_opening_jobs(uuid,uuid); DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('boot_working_depot'); DELETE FROM public.ottoq_policy_param_catalog
--   WHERE param_key IN ('boot_working_depot'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0907_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0907 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0907 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_depot_places(uuid)') IS NULL THEN RAISE EXCEPTION '0907 P1: public.ottoq_depot_places(uuid) does not exist: apply 0883 first'; END IF;
  IF to_regprocedure('public.ottoq_riders_share(uuid,timestamptz,numeric)') IS NULL THEN RAISE EXCEPTION '0907 P1: public.ottoq_riders_share(uuid,timestamptz,numeric) does not exist: apply 0899 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)'))
     IS DISTINCT FROM '4997e43cb4b5a36d298e1548927903cc' THEN
    RAISE EXCEPTION '0907 P1: twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)'))
     IS DISTINCT FROM 'f6b44caadb911a1217186d24c1094df5' THEN
    RAISE EXCEPTION '0907 P1: public.ottoq_sim_run_scenario(text,bigint,text,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_opening_share(uuid,uuid,numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_opening_jobs(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0907 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0907_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('boot_working_depot')) THEN
    RAISE EXCEPTION '0907 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0907_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
                    'public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('boot_working_depot', '0907: at 1 a run of the twin opens on a depot that has been at work: no more cars stand in it than it has places (ottoq_depot_places less yard_swap_stalls), no more of them have something to do than it has open fast chargers, the others are charged and ready, and the rest of the fleet is out. At 0 every car that riders do not ask for is dealt into the depot, most of them with a low battery, as before. Twin only.', 0, 0, 1, 'ottoq_opening_share, ottoq_opening_jobs, and through them twin.ottoq_sim_seed_fleet and ottoq_sim_run_scenario', false);

-- ── the share of the fleet that is out when a run opens: what riders ask for, and at boot_working_depot 1 at least so many that the others fit the depot ──
CREATE FUNCTION public.ottoq_opening_share(p_sim_run_id uuid, p_depot_id uuid, p_share numeric) RETURNS numeric
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'boot_working_depot', 0), 0) < 1 OR f.cars = 0 THEN p_share
              WHEN EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND r.run_by = 'production_live') THEN p_share      -- the twin only: a real depot's cars are where they are
              ELSE GREATEST(p_share, ceil(1000000.0 * GREATEST(0, f.cars - f.places) / f.cars) / 1000000) END      -- rounded up, so that floor(cars x share) is the whole number that was meant
    FROM (SELECT (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = p_depot_id AND v.category::text = 'autonomous') AS cars,
                 GREATEST(0, public.ottoq_depot_places(p_depot_id) - COALESCE(public.ottoq_policy_get(p_sim_run_id, 'yard_swap_stalls', 6), 6)) AS places) f
$fn$;
COMMENT ON FUNCTION public.ottoq_opening_share(uuid, uuid, numeric) IS
  '0907: the share of a depot''s fleet that is out when a run opens. The share given, and while boot_working_depot is 1 at least so much that the other cars fit the places of the depot (ottoq_depot_places less yard_swap_stalls).';

-- ── how many cars of the depot open the run with something to do; NULL, no limit, while boot_working_depot is 0 ──
CREATE FUNCTION public.ottoq_opening_jobs(p_sim_run_id uuid, p_depot_id uuid) RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'boot_working_depot', 0), 0) < 1 THEN NULL
              WHEN EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND r.run_by = 'production_live') THEN NULL      -- the twin only
              ELSE (SELECT count(*)::integer FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'dcfc' AND s.stall_kind::text = 'charging' AND s.status::text <> 'closed') END
$fn$;
COMMENT ON FUNCTION public.ottoq_opening_jobs(uuid, uuid) IS
  '0907: how many of the cars in the depot open a run with something to do: as many as it has open fast chargers. The others are charged and ready. NULL, no limit, while boot_working_depot is 0.';
REVOKE ALL ON FUNCTION public.ottoq_opening_share(uuid, uuid, numeric), public.ottoq_opening_jobs(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_opening_share(uuid, uuid, numeric), public.ottoq_opening_jobs(uuid, uuid) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0907_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0907_patch VALUES
(1, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$                                    ottoq_deploy_target_fraction(v_hour, 0.90));
BEGIN
$o$,
$n$                                    ottoq_deploy_target_fraction(v_hour, 0.90));
  v_run UUID := (SELECT r.sim_run_id FROM public.ottoq_sim_runs r WHERE r.depot_id = p_depot_id AND r.status = 'running' ORDER BY r.started_at DESC LIMIT 1);   -- 0907: the run that opens
  v_jobs INT := public.ottoq_opening_jobs(v_run, p_depot_id);   -- 0907: so many cars of the depot have something to do when it opens. NULL: no limit
BEGIN
  v_deploy_frac := public.ottoq_opening_share(v_run, p_depot_id, v_deploy_frac);   -- 0907: and the depot holds no more cars than it has places
$n$),
(2, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$           WHEN r.svcroll < 0.55 THEN 'arrived_at_gate'::vehicle_state
$o$,
$n$           WHEN r.rn > FLOOR(r.total * v_deploy_frac) + v_jobs THEN 'charge_complete_holding'::vehicle_state   -- 0907: more than the chargers can take at once, so these are done
           WHEN r.svcroll < 0.55 THEN 'arrived_at_gate'::vehicle_state
$n$),
(3, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$           WHEN r.svcroll < 0.55 THEN ROUND(12 + r.socroll * 35)::int   -- gate: LOW, charge-first
$o$,
$n$           WHEN r.rn > FLOOR(r.total * v_deploy_frac) + v_jobs THEN public.ottoq_effective_target_soc_at(v.id, v_as_of)::int   -- 0907: charged to its owner's level
           WHEN r.svcroll < 0.55 THEN ROUND(12 + r.socroll * 35)::int   -- gate: LOW, charge-first
$n$),
(4, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$           WHEN r.rn > FLOOR(r.total * v_deploy_frac) AND r.svcroll >= 0.65
$o$,
$n$           WHEN r.rn > FLOOR(r.total * v_deploy_frac) AND r.svcroll >= 0.65 AND COALESCE(r.rn <= FLOOR(r.total * v_deploy_frac) + v_jobs, true)   -- 0907: nothing to do for the others
$n$),
(5, 'public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)',
$o$        v_primed := ottoq_sim_prime_deployment(v_sim_run_id, v_start, v_prime_frac);
$o$,
$n$        v_prime_frac := public.ottoq_opening_share(v_sim_run_id, v_scenario.default_depot_id, v_prime_frac);   -- 0907: the depot opens with no more cars than it has places
        v_primed := ottoq_sim_prime_deployment(v_sim_run_id, v_start, v_prime_frac);
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0907_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0907 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0907 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0907_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0907_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0907_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0907 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0907_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'boot_working_depot'; v_run uuid; v_depot uuid; v_clock timestamptz; v_night timestamptz; v_day timestamptz; v_cars integer; v_posts integer; v_few integer; v_places integer; v_on integer; v_new uuid; v_asked integer; v_out integer; v jsonb; v_res jsonb := '{}'::jsonb;
  deal constant text := $q$SELECT jsonb_object_agg(x.id, jsonb_build_array(x.current_state, x.current_soc, x.config ? 'svc_step')) FROM public.vehicles x WHERE x.home_depot_id = $1 AND x.category::text = 'autonomous'$q$;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id) >= 40
     AND (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = r.depot_id AND v.category::text = 'autonomous') >= 40 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0907_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of forty cars in it"}'); RETURN; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.depot_id = v_depot AND r.status = 'running') THEN INSERT INTO _0907_selftest VALUES ('{"ran": false, "why": "a run is live at the depot"}'); RETURN; END IF;   -- P0 refuses then
  SELECT count(*) INTO v_cars FROM public.vehicles v WHERE v.home_depot_id = v_depot AND v.category::text = 'autonomous';
  SELECT count(*) INTO v_posts FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'dcfc' AND s.stall_kind::text = 'charging' AND s.status <> 'closed';
  v_few := LEAST(20, v_posts); v_places := public.ottoq_depot_places(v_depot);
  v_night := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '2 days 3 hours') AT TIME ZONE 'America/Chicago';   -- 3 AM, when riders ask for the fewest
  v_day   := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '2 days 8 hours') AT TIME ZONE 'America/Chicago';
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE (scope_type = 'run' AND scope_id = v_run OR scope_type = 'depot' AND scope_id = v_depot) AND param_key IN (k, 'riders_by_weekday', 'yard_swap_stalls');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('depot', v_depot, k, v_on, '0907 self-test'), ('depot', v_depot, 'riders_by_weekday', 0, '0907 self-test'), ('depot', v_depot, 'yard_swap_stalls', 0, '0907 self-test');
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE home_depot_id = v_depot AND robotic_tether_until IS NOT NULL;
      UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;
      -- at 8 AM with every charger open
      PERFORM twin.ottoq_sim_seed_fleet(v_depot, 1, 8, v_day);
      EXECUTE deal INTO v USING v_depot; v_res := v_res || jsonb_build_object('day_' || v_on, v);
      -- at 3 AM with few open chargers
      UPDATE public.stalls s SET status = 'closed' FROM (SELECT x.id, row_number() OVER (ORDER BY x.stall_code) AS n FROM public.stalls x WHERE x.depot_id = v_depot AND x.stall_type::text = 'dcfc' AND x.stall_kind::text = 'charging') q WHERE q.id = s.id AND q.n > v_few;
      PERFORM twin.ottoq_sim_seed_fleet(v_depot, 1, 3, v_night);
      EXECUTE deal INTO v USING v_depot; v_res := v_res || jsonb_build_object('night_' || v_on, v);
      -- and with a yard for thirty cars
      UPDATE public.ottoq_policy_params SET param_value = v_places - 30 WHERE scope_type = 'depot' AND scope_id = v_depot AND param_key = 'yard_swap_stalls';
      PERFORM twin.ottoq_sim_seed_fleet(v_depot, 1, 3, v_night);
      v_res := v_res || jsonb_build_object('leaving_' || v_on, (SELECT count(*) FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous' AND x.current_state = 'staged_for_departure'));
      -- a run that does open then, as a demo does
      UPDATE public.ottoq_sim_runs SET status = 'completed' WHERE sim_run_id = v_run;
      v_new := public.ottoq_sim_run_scenario('normal_day', 907, 'system_scheduler', v_night);
      v_res := v_res || jsonb_build_object('inside_' || v_on, (SELECT count(*) FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous'
                                                                AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_new AND d.status IN ('active', 'returning'))));
      UPDATE public.ottoq_sim_runs SET run_by = 'production_live' WHERE sim_run_id = v_new;
      v_res := v_res || jsonb_build_object('real_' || v_on, jsonb_build_array(public.ottoq_opening_share(v_new, v_depot, 0.01), public.ottoq_opening_jobs(v_new, v_depot)));
      RAISE EXCEPTION USING ERRCODE = 'P0907';
    EXCEPTION WHEN SQLSTATE 'P0907' THEN NULL;   -- what was played goes back, what was written down stays
    END;
  END LOOP;
  -- the deal at 3 AM car by car, in the order of the seed: so many leave that the others fit the places that are open, the next v_few are dealt as at 0, every further one is done
  v_asked := floor(v_cars * public.ottoq_deploy_target_fraction(3, 0.90));
  v_out := GREATEST(v_asked, v_cars - (v_places - v_posts + v_few));
  SELECT jsonb_build_object('cars', v_cars, 'inside', v_cars - v_out, 'limit', v_few,
           'something_to_do_0', count(*) FILTER (WHERE q.was->>0 IN ('arrived_at_gate', 'staged_awaiting_service')), 'something_to_do_1', count(*) FILTER (WHERE q.is_->>0 IN ('arrived_at_gate', 'staged_awaiting_service') OR (q.is_->>2)::boolean),
           'low_0', count(*) FILTER (WHERE (q.was->>1)::integer < 50), 'low_1', count(*) FILTER (WHERE (q.is_->>1)::integer < 50),
           'leave', count(*) FILTER (WHERE q.rn <= v_out AND q.is_->>0 = 'staged_for_departure'), 'to_leave', v_out,
           'dealt_as_before', count(*) FILTER (WHERE q.rn > v_out AND q.rn <= v_out + v_few AND q.is_ = q.was), 'to_deal', LEAST(v_few, v_cars - v_out),
           'done', count(*) FILTER (WHERE q.rn > v_out + v_few AND q.is_ = jsonb_build_array('charge_complete_holding', public.ottoq_effective_target_soc_at(q.id, v_night)::integer, false)), 'the_others', GREATEST(0, v_cars - v_out - v_few),
           'asked_to_leave', v_asked, 'day_inside', (SELECT count(*) FROM jsonb_each(v_res->'day_0') e WHERE e.value->>0 <> 'staged_for_departure'), 'day_the_same', v_res->'day_0' = v_res->'day_1',
           'leaving_0', v_res->'leaving_0', 'leaving_1', v_res->'leaving_1', 'inside_0', v_res->'inside_0', 'inside_1', v_res->'inside_1', 'real_depot', v_res->'real_1')
    INTO v
    FROM (SELECT x.id, row_number() OVER (ORDER BY twin.ottoq_sim_seeded_random(1, 'lane:' || x.id::text)) AS rn, v_res->'night_0'->(x.id::text) AS was, v_res->'night_1'->(x.id::text) AS is_
            FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous') q;
  IF (v->>'something_to_do_0')::integer <= v_few OR (v->>'something_to_do_1')::integer > v_few OR (v->>'something_to_do_1')::integer < 1 OR (v->>'low_1')::integer < 1
     OR v->'leave' IS DISTINCT FROM v->'to_leave' OR v->'dealt_as_before' IS DISTINCT FROM v->'to_deal' OR v->'done' IS DISTINCT FROM v->'the_others' OR (v->>'the_others')::integer < 1
     OR ((v->>'day_inside')::integer <= v_posts AND NOT (v->>'day_the_same')::boolean)
     OR (v->>'leaving_0')::numeric IS DISTINCT FROM (v->>'asked_to_leave')::numeric OR (v->>'leaving_1')::integer IS DISTINCT FROM v_cars - 30
     OR (v->>'inside_0')::integer <= 30 OR (v->>'inside_1')::integer IS DISTINCT FROM 30
     OR v->'real_depot' IS DISTINCT FROM '[0.01, null]'::jsonb THEN
    RAISE EXCEPTION '0907 V3: %', v;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0907 V3: the self-test left something behind'; END IF;
  INSERT INTO _0907_selftest VALUES (v || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0907_a_run_opens_on_a_depot_that_has_been_at_work', false, false,
  '0907: a run of the twin opens on a depot that has been at work (no more cars in it than it has places, no more of them with something to do than it has fast chargers), behind the switch boot_working_depot, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0907_selftest LIMIT 1), 'no result'), now());
COMMIT;

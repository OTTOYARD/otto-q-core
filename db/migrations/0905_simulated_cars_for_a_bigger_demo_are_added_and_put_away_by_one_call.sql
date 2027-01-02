-- migration-version: PENDING
-- migration-name:    0905_simulated_cars_for_a_bigger_demo_are_added_and_put_away_by_one_call
--
-- 0905  **A demo with hundreds of cars: one call adds simulated cars to the twin depot and puts them away again. Nobody
--       calls it, so nothing changes.**
--
-- WHY. Chase, 2026-12-29: once the tests are good, hundreds of cars in the actual OTTO-Twin. The engine reads a depot's
--   fleet as the autonomous cars homed there (0572), and the twin depot has 116. 0572 borrows the Benchmark depot's cars,
--   at most 84 of them, inside one transaction, for a test day that nobody watches. A demo is watched: its cars have to
--   be there before the start button is pressed and stay until somebody puts them away.
--
-- §1 WHAT THIS DOES. public.ottoq_demo_fleet_set(depot, cars, by) brings the twin depot to that many robotaxis and says
--   what it did. (a) More cars than now: first the simulated cars that were put away come back, in the order they were
--   made, then new ones are made. A new one is a copy of one of the depot's own robotaxis, kind after kind, so the mix of
--   kinds and owners is exactly the depot's own at whole multiples of 116. In between it leans to the kinds that come
--   first: at 250 cars each owner's share is within 3 points of the depot's own, at 150 cars within 8. It has the owner,
--   the battery, the plug and the settings of the car it copies, a name that says so (Waymo-AV-001-2), its own id, a VIN
--   that begins with DEMO, and no number of a car maker's system. The ids are those of the lab's own big days
--   (lab/research/p2_capacity/grow_fleet.sql), so the same start number deals the same day there and here. (b) Fewer cars
--   than now: the newest simulated cars are put away. They get another home, the demo garage, a depot row with the status
--   decommissioned and not one stall, and they are no longer active cars (is_active). Their sets of wheels leave the
--   depot's racks, or the depot's own cars would find no room for theirs. No car is ever deleted: runs already recorded
--   point at them. (c) At every call the simulated cars that are here take over their originals' present settings (owner,
--   reserve, charge target, battery with its chemistry and its nightly target, plug), so a change of the depot's own cars
--   holds for all. public.ottoq_demo_cars keeps the list: which car is a copy of which, who made it and when, and who put
--   it away.
--
-- §2 OFF. Nobody calls it, and only the service role may. The file itself adds one table, one function and the garage's
--   row. Who wants the depot of today back calls it with the number of the depot's own cars, 116.
--
-- §3 WHAT THIS DOES NOT DO. It starts no run, sets no switch and makes no stall. It refuses while a run is live or
--   paused, while a start, a certification or another such call holds the world lock (it tries for five seconds), at any
--   depot but the twin's, for fewer cars than the depot's own and for more than 600, and when a car that it would put
--   away still has an open visit, booking, trip or charge. On a real feed it adds no cars and still puts them away. It
--   never touches the depot's own cars. **Press Start only when the call has answered**: a start cancels whoever holds
--   the world lock, this call too, and then begins with the cars that are there. While the simulated cars stand at the
--   depot, every run there counts them, also a certification, a test day and a run of the real depot: put them away
--   first. The simulated cars stand under the same owners as the cars they copy: whether partners' names may stand on
--   simulated cars in a live demo is Chase's to say. Three lists of an owner's cars do not ask whether a car is active or
--   where it is homed, and count the simulated ones, at the depot and in the garage: the fleet summary of the API
--   (edge-functions/otto-q-api), edge-functions/ottoq-fleet-vehicles and the owners' app. They need one line each before
--   the first call on the live database. What a night job learns from a run with such cars is not about this depot's
--   fleet: who plays one keeps it out of the learning jobs (lab/research/p4_max_throughput/TO_PRODUCTION.md, part 3).
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 neither the table nor the
--   function is there yet. P2 once. The file changes no function that is there. V3 the function is called in the
--   self-test and everything it did is rolled back: 30 cars more, the same again, 20 put away, back to 30, all away, a
--   depot on a real feed, and what it has to refuse.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: there is no switch, and the depot has the cars it
--   had until somebody calls the function. A run with more cars is another depot: compare it with none of the 116.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   first put all simulated cars away: SELECT public.ottoq_demo_fleet_set('11111111-1111-1111-1111-111111111111', the
--   depot's own number of cars, your name). When no simulated car was ever made: everything below, and DELETE the
--   garage's row in public.depots (id d3000000-0000-4000-8000-0000000000d3). When there are simulated cars, runs have
--   recorded them and they stay: then drop the function alone and keep the table and the garage's row, because the table
--   says which cars they are. To have the function back later, run its CREATE FUNCTION paragraph and the three statements
--   after it, and not the whole file; DROP FUNCTION public.ottoq_demo_fleet_set(uuid,integer,text); DELETE FROM
--   public.ottoq_run_scope_registry WHERE table_name IN ('ottoq_demo_cars'); DROP TABLE public.ottoq_demo_cars; DELETE
--   FROM public.ottoq_cert_lineage WHERE name LIKE '0905_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0905 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0905 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF to_regclass('public.ottoq_demo_cars') IS NOT NULL
     OR to_regprocedure('public.ottoq_demo_fleet_set(uuid,integer,text)') IS NOT NULL THEN
    RAISE EXCEPTION '0905 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0905_%') THEN
    RAISE EXCEPTION '0905 P2: already applied';
  END IF;
END $pre$;

-- ── which cars are simulated cars for a bigger demo, and where they are ──
CREATE TABLE public.ottoq_demo_cars (
  vehicle_id  uuid PRIMARY KEY REFERENCES public.vehicles(id),
  copy_of     uuid NOT NULL REFERENCES public.vehicles(id),
  depot_id    uuid NOT NULL REFERENCES public.depots(id),
  number      integer NOT NULL CHECK (number >= 1),
  made_at     timestamptz NOT NULL DEFAULT now(),
  made_by     text NOT NULL CHECK (btrim(made_by) <> ''),
  put_away_at timestamptz,
  put_away_by text,
  CHECK (copy_of <> vehicle_id),
  CHECK ((put_away_at IS NULL) = (put_away_by IS NULL)),
  UNIQUE (depot_id, number)
);
COMMENT ON TABLE public.ottoq_demo_cars IS
  '0905: the simulated cars that stand beside the twin depot''s own in a demo with a bigger fleet. copy_of is the depot''s own car it copies. put_away_at is NULL while the car is at the depot; a car that is put away has the demo garage as its home. Written by ottoq_demo_fleet_set alone.';
ALTER TABLE public.ottoq_demo_cars ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.ottoq_demo_cars FROM anon, authenticated;
GRANT SELECT ON public.ottoq_demo_cars TO service_role;
-- ── the garage: a depot row that no run is ever played at ──
INSERT INTO public.depots (id, name, slug, timezone, status, feed_mode, config)
VALUES ('d3000000-0000-4000-8000-0000000000d3', 'OTTOYARD Demo Garage (simulated cars that are put away)', 'demo-garage', 'America/Chicago', 'decommissioned', 'sim', '{"demo_garage": true}');

CREATE FUNCTION public.ottoq_demo_fleet_set(p_depot uuid, p_cars integer, p_by text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path TO 'public', 'pg_catalog'
AS $function$
DECLARE
  c_twin   constant uuid := '11111111-1111-1111-1111-111111111111';
  c_garage constant uuid := 'd3000000-0000-4000-8000-0000000000d3';
  c_most   constant integer := 600;
  c_pack   constant text[] := ARRAY['battery_chemistry', 'nightly_soc_target', 'balance_interval_days'];   -- what ottoq_onboard_vehicle_battery writes into a car's record beside the size
  v_src uuid[]; v_own integer; v_here integer; v_last integer; v_ids uuid[]; v_back integer := 0; v_made integer := 0; v_away integer := 0; v_busy integer;
  k integer; s public.vehicles%ROWTYPE; v_id uuid;
  v_actor_type text := current_setting('ottoq.actor_type', true); v_actor_id text := current_setting('ottoq.actor_id', true);
BEGIN
  IF p_by IS NULL OR btrim(p_by) = '' THEN RAISE EXCEPTION 'ottoq_demo_fleet_set: say whose decision it is (p_by)'; END IF;
  IF p_depot IS DISTINCT FROM c_twin THEN RAISE EXCEPTION 'ottoq_demo_fleet_set: simulated cars go to the twin depot only, not to %', p_depot; END IF;
  -- the world lock: no certification and no second such call begins while the fleet changes. A start does not wait for it: it cancels whoever holds it (ottoq_operator_start_run), and this call is then undone as a whole.
  -- Job 746 holds it for a moment at the top of every minute, so one try is not enough
  IF NOT public.ottoq_try_world_lock(10, 0.5) THEN
    RAISE EXCEPTION 'ottoq_demo_fleet_set: a run is starting, a certification is under way or another such call is at work. The fleet changes only between two runs' USING ERRCODE = '55006';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.status IN ('running', 'paused')) THEN
    RAISE EXCEPTION 'ottoq_demo_fleet_set: a run is live. The fleet changes only between two runs' USING ERRCODE = '55006';
  END IF;
  SELECT array_agg(v.id ORDER BY v.vehicle_class_code, v.id), count(*) INTO v_src, v_own
    FROM public.vehicles v WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND NOT EXISTS (SELECT 1 FROM public.ottoq_demo_cars c WHERE c.vehicle_id = v.id);
  IF v_own = 0 OR p_cars IS NULL OR p_cars < v_own OR p_cars > c_most THEN
    RAISE EXCEPTION 'ottoq_demo_fleet_set: the depot has % robotaxis of its own. Ask for that many, or for more up to %, and not for %', v_own, c_most, p_cars;
  END IF;
  SELECT count(*) FILTER (WHERE c.put_away_at IS NULL), COALESCE(max(c.number), 0) INTO v_here, v_last FROM public.ottoq_demo_cars c WHERE c.depot_id = p_depot;
  IF p_cars > v_own + v_here AND NOT EXISTS (SELECT 1 FROM public.depots d WHERE d.id = p_depot AND d.feed_mode = 'sim') THEN
    RAISE EXCEPTION 'ottoq_demo_fleet_set: the twin depot is on a real feed. Simulated cars can be put away now, and none can be added';
  END IF;
  PERFORM set_config('ottoq.actor_type', 'ottoq_engine', true), set_config('ottoq.actor_id', 'demo_fleet:' || btrim(p_by), true);

  IF p_cars < v_own + v_here THEN
    -- fewer: the newest simulated cars go to the garage
    SELECT array_agg(q.vehicle_id) INTO v_ids FROM (SELECT c.vehicle_id FROM public.ottoq_demo_cars c WHERE c.depot_id = p_depot AND c.put_away_at IS NULL ORDER BY c.number DESC LIMIT v_own + v_here - p_cars) q;
    SELECT count(*) INTO v_busy FROM public.vehicles v
     WHERE v.id = ANY (v_ids)
       AND (v.current_stall_id IS NOT NULL
         OR EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = v.id AND n.status IN ('open', 'in_progress', 'carried_over'))
         OR EXISTS (SELECT 1 FROM public.ottoq_stall_bookings b WHERE b.vehicle_id = v.id AND b.state::text IN ('held', 'active', 'interrupted'))
         OR EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = v.id AND d.status IN ('active', 'returning'))
         OR EXISTS (SELECT 1 FROM public.ocpp_sessions o WHERE o.vehicle_id = v.id AND o.ended_at IS NULL));
    IF v_busy > 0 THEN
      RAISE EXCEPTION 'ottoq_demo_fleet_set: % of the cars to put away still stand in a stall or have an open visit, booking, trip or charge. Empty the depot first: SELECT public.ottoq_sim_stop_and_reset(''%'', ''the demo is over'')', v_busy,
        (SELECT r.sim_run_id FROM public.ottoq_sim_runs r WHERE r.depot_id = p_depot ORDER BY r.sim_run_seq DESC LIMIT 1);
    END IF;
    UPDATE public.vehicles SET home_depot_id = c_garage, current_depot_id = c_garage, current_state = 'offline', is_active = false WHERE id = ANY (v_ids);
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id = ANY (v_ids);      -- a start deals each car's wheels anew (0862), and nobody else would ever empty the racks of a car that is gone
    UPDATE public.ottoq_demo_cars SET put_away_at = now(), put_away_by = btrim(p_by) WHERE vehicle_id = ANY (v_ids);
    v_away := cardinality(v_ids);
  ELSE
    -- more: first the cars that were put away
    SELECT array_agg(q.vehicle_id) INTO v_ids FROM (SELECT c.vehicle_id FROM public.ottoq_demo_cars c WHERE c.depot_id = p_depot AND c.put_away_at IS NOT NULL ORDER BY c.number LIMIT p_cars - v_own - v_here) q;
    IF v_ids IS NOT NULL THEN
      UPDATE public.vehicles SET home_depot_id = p_depot, current_depot_id = p_depot, current_state = 'offline', current_stall_id = NULL WHERE id = ANY (v_ids);
      UPDATE public.ottoq_demo_cars SET put_away_at = NULL, put_away_by = NULL WHERE vehicle_id = ANY (v_ids);
      v_back := cardinality(v_ids);
    END IF;
    -- then new ones, each a copy of one of the depot's own
    FOR k IN v_last .. v_last + (p_cars - v_own - v_here - v_back) - 1 LOOP
      SELECT * INTO s FROM public.vehicles WHERE id = v_src[(k % v_own) + 1];
      v_id := ('1abf' || substr(md5('lab-fleet:' || s.id::text || ':' || k), 5, 28))::uuid;   -- the lab's ids
      INSERT INTO public.vehicles (id, fleet_operator_id, home_depot_id, category, vin, make, model, year, color, display_name, battery_capacity_kwh, max_charge_rate_kw, connector_type, target_soc, current_soc, min_soc_threshold,
                                   platform, av_dispatch_capable, current_state, current_depot_id, last_state_change, default_service_sequence, config, is_active, inlet_type, inlet_max_kw, current_soc_updated_at, current_soc_source, vehicle_class_code)
      VALUES (v_id, s.fleet_operator_id, p_depot, s.category, 'DEMO' || upper(substr(md5('demo-vin:' || v_id::text), 1, 13)), s.make, s.model, s.year, s.color, COALESCE(s.display_name, 'car') || '-' || (k / v_own + 2), s.battery_capacity_kwh, s.max_charge_rate_kw,
              s.connector_type, s.target_soc, s.current_soc, s.min_soc_threshold, s.platform, s.av_dispatch_capable, 'offline', p_depot, s.last_state_change, s.default_service_sequence, s.config, s.is_active, s.inlet_type, s.inlet_max_kw,
              s.current_soc_updated_at, s.current_soc_source, s.vehicle_class_code);
      INSERT INTO public.vehicle_need_profile
      SELECT (jsonb_populate_record(NULL::public.vehicle_need_profile, to_jsonb(p) || jsonb_build_object('vehicle_id', v_id))).* FROM public.vehicle_need_profile p WHERE p.vehicle_id = s.id;   -- dealt anew at each start (ottoq_run_boot_draw)
      INSERT INTO public.ottoq_demo_cars (vehicle_id, copy_of, depot_id, number, made_by) VALUES (v_id, s.id, p_depot, k + 1, btrim(p_by));
      v_made := v_made + 1;
    END LOOP;
  END IF;
  -- a copy is what its original is now
  UPDATE public.vehicles v
     SET fleet_operator_id = o.fleet_operator_id, battery_capacity_kwh = o.battery_capacity_kwh, max_charge_rate_kw = o.max_charge_rate_kw, connector_type = o.connector_type, target_soc = o.target_soc, min_soc_threshold = o.min_soc_threshold,
         av_dispatch_capable = o.av_dispatch_capable, default_service_sequence = o.default_service_sequence, is_active = o.is_active, inlet_type = o.inlet_type, inlet_max_kw = o.inlet_max_kw, vehicle_class_code = o.vehicle_class_code,
         config = (v.config - c_pack) || (SELECT COALESCE(jsonb_object_agg(e.key, e.value), '{}') FROM jsonb_each(o.config) e WHERE e.key = ANY (c_pack))
    FROM public.ottoq_demo_cars c JOIN public.vehicles o ON o.id = c.copy_of
   WHERE c.vehicle_id = v.id AND c.depot_id = p_depot AND c.put_away_at IS NULL
     AND (v.fleet_operator_id, v.battery_capacity_kwh, v.max_charge_rate_kw, v.connector_type, v.target_soc, v.min_soc_threshold, v.av_dispatch_capable, v.default_service_sequence, v.is_active, v.inlet_type, v.inlet_max_kw, v.vehicle_class_code,
          v.config->c_pack[1], v.config->c_pack[2], v.config->c_pack[3])
         IS DISTINCT FROM
         (o.fleet_operator_id, o.battery_capacity_kwh, o.max_charge_rate_kw, o.connector_type, o.target_soc, o.min_soc_threshold, o.av_dispatch_capable, o.default_service_sequence, o.is_active, o.inlet_type, o.inlet_max_kw, o.vehicle_class_code,
          o.config->c_pack[1], o.config->c_pack[2], o.config->c_pack[3]);
  PERFORM set_config('ottoq.actor_type', COALESCE(v_actor_type, ''), true), set_config('ottoq.actor_id', COALESCE(v_actor_id, ''), true);
  RETURN jsonb_build_object('ok', true, 'depot', p_depot, 'own', v_own, 'simulated', p_cars - v_own, 'cars', (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = p_depot AND v.category = 'autonomous'),
    'made', v_made, 'brought_back', v_back, 'put_away', v_away, 'in_the_garage', (SELECT count(*) FROM public.ottoq_demo_cars c WHERE c.depot_id = p_depot AND c.put_away_at IS NOT NULL),
    'by_owner', (SELECT jsonb_object_agg(x.name, x.n) FROM (SELECT COALESCE(f.name, 'no owner') AS name, count(*) AS n FROM public.vehicles v LEFT JOIN public.fleet_operators f ON f.id = v.fleet_operator_id WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' GROUP BY 1) x));
END $function$;
COMMENT ON FUNCTION public.ottoq_demo_fleet_set(uuid, integer, text) IS
  '0905: brings the twin depot to p_cars robotaxis for a demo, in the name of p_by: simulated cars come back from the garage or are made as copies of the depot''s own, or the newest are put away. Refuses while a run is live. The depot''s own number (116) is the depot of every day.';
REVOKE ALL ON FUNCTION public.ottoq_demo_fleet_set(uuid, integer, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_demo_fleet_set(uuid, integer, text) TO service_role;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0905_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE d constant uuid := '11111111-1111-1111-1111-111111111111'; g constant uuid := 'd3000000-0000-4000-8000-0000000000d3'; v_own integer; v_all text; v_res jsonb := '{}'::jsonb; v jsonb; v_said text; c record; v_car uuid;
BEGIN
  SELECT count(*), md5(string_agg(md5(v.*::text), '' ORDER BY v.id)) INTO v_own, v_all FROM public.vehicles v WHERE v.home_depot_id = d AND v.category::text = 'autonomous';
  IF v_own = 0 OR NOT EXISTS (SELECT 1 FROM public.depots WHERE id = d AND feed_mode = 'sim') THEN INSERT INTO _0905_selftest VALUES (jsonb_build_object('ran', false, 'why', 'no robotaxis at the twin depot')); RETURN; END IF;
  BEGIN
    v := public.ottoq_demo_fleet_set(d, v_own + 30, '0905 self-test');
    v_res := jsonb_build_object('more', v - 'by_owner' - 'depot',
      'like_its_original', (SELECT count(*) FROM public.ottoq_demo_cars x JOIN public.vehicles a ON a.id = x.vehicle_id JOIN public.vehicles o ON o.id = x.copy_of
         WHERE (a.fleet_operator_id, a.battery_capacity_kwh, a.max_charge_rate_kw, a.target_soc, a.current_soc, a.min_soc_threshold, a.inlet_type, a.vehicle_class_code, a.category, a.make, a.model) IS NOT DISTINCT FROM (o.fleet_operator_id, o.battery_capacity_kwh, o.max_charge_rate_kw, o.target_soc, o.current_soc, o.min_soc_threshold, o.inlet_type, o.vehicle_class_code, o.category, o.make, o.model)
           AND a.current_state::text = 'offline' AND a.current_stall_id IS NULL AND a.home_depot_id = d AND a.av_api_vehicle_id IS NULL AND a.display_name LIKE o.display_name || '-%' AND EXISTS (SELECT 1 FROM public.vehicle_need_profile p WHERE p.vehicle_id = a.id) = EXISTS (SELECT 1 FROM public.vehicle_need_profile p WHERE p.vehicle_id = o.id)),
      'originals', (SELECT count(DISTINCT copy_of) FROM public.ottoq_demo_cars), 'the_labs_ids', (SELECT count(*) FROM public.ottoq_demo_cars x WHERE x.vehicle_id = ('1abf' || substr(md5('lab-fleet:' || x.copy_of::text || ':' || (x.number - 1)), 5, 28))::uuid));
    v_res := v_res || jsonb_build_object('again', public.ottoq_demo_fleet_set(d, v_own + 30, '0905 self-test') - 'by_owner' - 'depot');
    -- a change of the depot's own cars holds for the copies too, from the next call on
    UPDATE public.vehicles SET min_soc_threshold = 7 WHERE id IN (SELECT copy_of FROM public.ottoq_demo_cars WHERE number % 2 = 0);
    UPDATE public.vehicles SET config = config || '{"battery_chemistry": "lfp", "nightly_soc_target": 99}' WHERE id IN (SELECT copy_of FROM public.ottoq_demo_cars WHERE number % 2 = 1);
    -- the car that is put away first has worn tires, so a set of wheels is at the depot for it
    UPDATE public.vehicle_need_profile SET tire_tread_mm = NULL WHERE vehicle_id = (SELECT vehicle_id FROM public.ottoq_demo_cars WHERE number = 30);
    UPDATE public.vehicle_need_profile SET tire_tread_mm = 2.1 WHERE vehicle_id = (SELECT vehicle_id FROM public.ottoq_demo_cars WHERE number = 30);
    v_res := v_res || jsonb_build_object('wheels_before', (SELECT count(*) FROM public.ottoq_wheel_sets w JOIN public.ottoq_demo_cars x ON x.vehicle_id = w.vehicle_id WHERE x.number = 30));
    v_res := v_res || jsonb_build_object('fewer', public.ottoq_demo_fleet_set(d, v_own + 10, '0905 self-test') - 'by_owner' - 'depot');
    v_res := v_res || jsonb_build_object('reserve_taken_over', (SELECT count(*) FROM public.ottoq_demo_cars x JOIN public.vehicles a ON a.id = x.vehicle_id WHERE x.put_away_at IS NULL AND a.min_soc_threshold = 7),
      'battery_taken_over', (SELECT count(*) FROM public.ottoq_demo_cars x JOIN public.vehicles a ON a.id = x.vehicle_id WHERE x.put_away_at IS NULL AND a.config->>'battery_chemistry' = 'lfp' AND a.config->>'nightly_soc_target' = '99'),
      'newest_first', (SELECT bool_and((x.put_away_at IS NOT NULL) = (x.number > 10)) FROM public.ottoq_demo_cars x), 'garage', (SELECT count(*) FROM public.vehicles v2 WHERE v2.home_depot_id = g AND v2.current_depot_id = g AND NOT v2.is_active),
      'garage_wheels', (SELECT count(*) FROM public.ottoq_wheel_sets w JOIN public.vehicles v2 ON v2.id = w.vehicle_id WHERE v2.home_depot_id = g));
    v_res := v_res || jsonb_build_object('back', public.ottoq_demo_fleet_set(d, v_own + 31, '0905 self-test') - 'by_owner' - 'depot');
    v_res := v_res || jsonb_build_object('twice', (SELECT count(*) - count(DISTINCT vehicle_id) FROM public.ottoq_demo_cars),
      'back_like_its_original', (SELECT count(*) FROM public.ottoq_demo_cars x JOIN public.vehicles a ON a.id = x.vehicle_id JOIN public.vehicles o ON o.id = x.copy_of WHERE (a.is_active, a.min_soc_threshold, a.config->'battery_chemistry', a.config->'nightly_soc_target', a.config->'balance_interval_days') IS NOT DISTINCT FROM (o.is_active, o.min_soc_threshold, o.config->'battery_chemistry', o.config->'nightly_soc_target', o.config->'balance_interval_days')));
    -- what it has to refuse: each asks in its own block and has to come back with an error
    FOR c IN SELECT * FROM (VALUES ('nobody', d, v_own + 5, ' '), ('too_few', d, v_own - 1, 'x'), ('too_many', d, 601, 'x'), ('another_depot', g, 200, 'x'), ('a_live_run', d, v_own, 'x'), ('a_busy_car', d, v_own, 'x'), ('more_on_a_real_feed', d, v_own + 40, 'x')) AS t(name, depot, n, who) LOOP
      v_said := NULL;
      BEGIN
        IF c.name = 'a_live_run' THEN UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = (SELECT sim_run_id FROM public.ottoq_sim_runs ORDER BY sim_run_seq DESC LIMIT 1); IF NOT FOUND THEN v_said := 'no run to try it on'; END IF; END IF;
        IF c.name = 'a_busy_car' THEN
          SELECT vehicle_id INTO v_car FROM public.ottoq_demo_cars WHERE put_away_at IS NULL ORDER BY number DESC LIMIT 1;
          UPDATE public.vehicles SET current_stall_id = (SELECT id FROM public.stalls WHERE depot_id = d AND current_vehicle_id IS NULL AND stall_type::text = 'staging' ORDER BY id LIMIT 1) WHERE id = v_car;
        END IF;
        IF c.name = 'more_on_a_real_feed' THEN UPDATE public.depots SET feed_mode = 'external' WHERE id = d; END IF;
        IF v_said IS NULL THEN PERFORM public.ottoq_demo_fleet_set(c.depot, c.n, c.who); END IF;
        RAISE EXCEPTION USING ERRCODE = 'P0905', MESSAGE = COALESCE(v_said, 'NOT REFUSED');
      EXCEPTION WHEN SQLSTATE 'P0905' THEN v_said := SQLERRM; WHEN OTHERS THEN v_said := 'refused: ' || left(SQLERRM, 90);
      END;
      v_res := v_res || jsonb_build_object('refuse_' || c.name, v_said);
    END LOOP;
    -- and on a real feed the simulated cars can still be put away
    BEGIN
      UPDATE public.depots SET feed_mode = 'external' WHERE id = d;
      RAISE EXCEPTION USING ERRCODE = 'P0905', MESSAGE = public.ottoq_demo_fleet_set(d, v_own, '0905 self-test')->>'put_away';
    EXCEPTION WHEN SQLSTATE 'P0905' THEN v_said := SQLERRM; WHEN OTHERS THEN v_said := 'refused: ' || left(SQLERRM, 90);
    END;
    v_res := v_res || jsonb_build_object('away_on_a_real_feed', v_said);
    v_res := v_res || jsonb_build_object('all_away', public.ottoq_demo_fleet_set(d, v_own, '0905 self-test') - 'by_owner' - 'depot', 'may', (SELECT string_agg(r, ',') FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r WHERE has_function_privilege(r, 'public.ottoq_demo_fleet_set(uuid,integer,text)', 'EXECUTE')));
    RAISE EXCEPTION USING ERRCODE = 'P0905', MESSAGE = v_res::text;
  EXCEPTION WHEN SQLSTATE 'P0905' THEN v_res := SQLERRM::jsonb;
  END;
  IF v_res#>>'{more,made}' <> '30' OR (v_res#>>'{more,cars}')::integer <> v_own + 30 OR v_res->>'like_its_original' <> '30' OR v_res->>'the_labs_ids' <> '30' OR (v_res->>'originals')::integer <> LEAST(30, v_own)
     OR v_res#>>'{again,made}' <> '0' OR v_res#>>'{again,brought_back}' <> '0' OR v_res#>>'{again,put_away}' <> '0' OR (v_res#>>'{again,cars}')::integer <> v_own + 30
     OR v_res#>>'{fewer,put_away}' <> '20' OR (v_res#>>'{fewer,cars}')::integer <> v_own + 10 OR v_res->>'reserve_taken_over' <> '5' OR v_res->>'battery_taken_over' <> '5' OR v_res->>'newest_first' <> 'true' OR v_res->>'garage' <> '20' OR v_res->>'garage_wheels' <> '0'
     OR (v_res->>'wheels_before' = '0' AND EXISTS (SELECT 1 FROM public.ottoq_wheel_walls w WHERE w.depot_id = d)) OR v_res->>'back_like_its_original' <> '31' OR v_res->>'away_on_a_real_feed' <> '31' OR v_res#>>'{fewer,in_the_garage}' <> '20'
     OR v_res#>>'{back,brought_back}' <> '20' OR v_res#>>'{back,made}' <> '1' OR (v_res#>>'{back,cars}')::integer <> v_own + 31 OR v_res->>'twice' <> '0'
     OR v_res->>'refuse_nobody' NOT LIKE 'refused: %whose decision%' OR v_res->>'refuse_too_few' NOT LIKE 'refused: %of its own%' OR v_res->>'refuse_too_many' NOT LIKE 'refused: %of its own%' OR v_res->>'refuse_another_depot' NOT LIKE 'refused: %twin depot only%'
     OR (v_res->>'refuse_a_live_run' NOT LIKE 'refused: %a run is live%' AND v_res->>'refuse_a_live_run' <> 'no run to try it on') OR v_res->>'refuse_a_busy_car' NOT LIKE 'refused: %cars to put away still%'
     OR v_res->>'refuse_more_on_a_real_feed' NOT LIKE 'refused: %on a real feed%'
     OR v_res#>>'{all_away,put_away}' <> '31' OR (v_res#>>'{all_away,cars}')::integer <> v_own OR v_res->>'may' IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION '0905 V3: %', v_res; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_demo_cars) OR EXISTS (SELECT 1 FROM public.vehicles WHERE home_depot_id = g)
     OR v_all IS DISTINCT FROM (SELECT md5(string_agg(md5(v3.*::text), '' ORDER BY v3.id)) FROM public.vehicles v3 WHERE v3.home_depot_id = d AND v3.category::text = 'autonomous') THEN RAISE EXCEPTION '0905 V3: the self-test left something behind'; END IF;
  INSERT INTO _0905_selftest VALUES (jsonb_build_object('ran', true) || v_res);
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0905_simulated_cars_for_a_bigger_demo_are_added_and_put_away_by_one_call', false, false,
  '0905: one call (ottoq_demo_fleet_set) adds simulated cars to the twin depot for a demo with a bigger fleet and puts them away again. Nobody calls it, so nothing changes and no certification is needed.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0905_selftest LIMIT 1), 'no result'), now());
COMMIT;

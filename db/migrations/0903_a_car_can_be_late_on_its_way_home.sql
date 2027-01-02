-- migration-version: PENDING
-- migration-name:    0903_a_car_can_be_late_on_its_way_home
--
-- 0903  **A car that OTTO-Q has called can meet a jam on its drive home and be late, as the twin's trips already can
--       while they are out at work. Behind a switch, which is off.**
--
-- WHY. In the twin no car is ever late at the gate. The twin deals each trip a delay card
--   (public.ottoq_twin_deal_eta_card): 18 trips in 100 meet a delay, more in rain and cold, 65% of them a jam of 5 to 20
--   minutes, 25% heavy traffic of 20 to 45, 10% an accident of 45 to 90. The card strikes while the car is out at work,
--   where it moves nothing but the trip's planned return. When OTTO-Q calls the car its drive home is timed anew, and
--   nothing delays that drive. So each car reaches the gate at the very minute its charger is planned for, and a plan
--   that looks good in the twin has never met a late car.
--
-- §1 WHAT THIS DOES, with the switch late_on_the_way_home at 1. The trip's own card strikes on the drive home too, at the
--   point of the drive it names (30 to 90% of the way). The car stands in the traffic for the card's minutes, its
--   computer and its cabin on. When the delay strikes, the car reports its new time, as the card does out at work (the
--   trip's return_eta_minutes and scheduled_return_at, its source and an event fleet.arrival_delayed that says
--   on_the_way_home), and OTTO-Q plans with the new time from its next decision on. Until then the charger it counted on
--   may stand open or go to another car.
--
-- What the card has done on the way home stands on the card itself (ottoq_variability_cards.meta: home_strikes_at,
--   home_told), so there is no new table.
--
-- §2 OFF. With the switch at 0 the road step does not ask, no card gets these two notes, and every drive home takes the
--   time it was given, as before. In a run of the real depot (run_by production_live) it does not ask either, whatever
--   the switch says: a row at the depot is read by such a run too, and there a car reports its own time.
--
-- §3 WHAT THIS DOES NOT DO. The chance and the minutes are the twin's own assumption (0058). Nobody has measured them for
--   a drive home of about 20 minutes, where 18 in 100 is a lot. The card at work is left as it is, so one card can strike
--   twice, once at work, where it costs nothing, and once on the way home. Where a car is on the map does not show the
--   jam itself. With the road of 0900 switched on a car that drives home comes nearer by the share of its drive that has
--   passed, so it steps back a little when the jam makes the drive longer, and comes on slowly while it stands. Without
--   0900 its place follows the time since it left, as before.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back: two cars drive home from the same minute,
--   20 minutes each. The card of one says ten minutes at half of the way, the card of the other says none. At 0 both
--   reach the gate after 20 minutes. At 1 the first reaches it after 30, has driven no mile while it stood but used
--   power, and has reported once, and the other reaches it after 20. A card that strikes in the last minute of the drive
--   still holds its car for its ten minutes: the step in which it strikes knows the new time. In a run of the real depot,
--   with the switch at 1, both reach the gate after 20 minutes and nobody is told.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0903_pre'; DROP FUNCTION
--   twin.ottoq_late_on_the_way_home(uuid,uuid,uuid,uuid,timestamptz,numeric,timestamptz); DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('late_on_the_way_home'); DELETE FROM public.ottoq_policy_param_catalog
--   WHERE param_key IN ('late_on_the_way_home'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0903_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0903 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0903 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF to_regprocedure('twin.ottoq_road_work_share(uuid,timestamptz)') IS NULL THEN RAISE EXCEPTION '0903 P1: twin.ottoq_road_work_share(uuid,timestamptz) does not exist: apply 0900 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '62ca24cda42f8a1b30eb27d838f88a1d' THEN
    RAISE EXCEPTION '0903 P1: twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF to_regprocedure('twin.ottoq_late_on_the_way_home(uuid,uuid,uuid,uuid,timestamptz,numeric,timestamptz)') IS NOT NULL THEN
    RAISE EXCEPTION '0903 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0903_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('late_on_the_way_home')) THEN
    RAISE EXCEPTION '0903 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0903_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('late_on_the_way_home', '0903: at 1 a trip''s delay card also strikes on the drive home: the car stands in traffic for the card''s minutes and reports its new time. At 0 every drive home takes the time it was given, as before. Twin only.', 0, 0, 1, 'twin.ottoq_late_on_the_way_home, twin.ottoq_sim_advance_deployed_telemetry', false);

-- ── the trip's delay card on the drive home. add_min: minutes the drive has just grown by. stands: the car is in it now ──
CREATE FUNCTION twin.ottoq_late_on_the_way_home(p_sim_run_id uuid, p_dispatch_id uuid, p_vehicle_id uuid, p_fleet_operator_id uuid, p_from timestamptz, p_eta_min numeric, p_clock timestamptz, OUT add_min integer, OUT stands boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE v_card jsonb; v_strikes timestamptz; v_min integer;
BEGIN
  add_min := 0; stands := false;
  IF p_from IS NULL OR p_eta_min IS NULL THEN RETURN; END IF;
  v_card := ottoq_twin_deal_eta_card(p_sim_run_id, p_dispatch_id, (p_clock::date - DATE '2020-01-01')::int);
  IF NOT COALESCE((v_card->>'will_delay')::boolean, false) THEN RETURN; END IF;
  v_min := (v_card->>'delay_min')::integer;
  IF v_min IS NULL OR v_min <= 0 THEN RETURN; END IF;
  v_strikes := (v_card->>'home_strikes_at')::timestamptz;
  IF v_strikes IS NULL THEN   -- the first minute of the drive home: the point that the card names, on the drive as it was timed at the call
    v_strikes := p_from + make_interval(secs => round(p_eta_min * 60 * COALESCE((v_card->>'trigger_progress')::numeric, 0.6))::float8);
    UPDATE public.ottoq_variability_cards SET meta = meta || jsonb_build_object('home_strikes_at', v_strikes)
     WHERE sim_run_id = p_sim_run_id AND var_key = 'eta_delay' AND scope_instance = p_dispatch_id::text AND bucket_key = 'trip:' || p_dispatch_id::text;
  END IF;
  IF p_clock < v_strikes THEN RETURN; END IF;
  IF NOT COALESCE((v_card->>'home_told')::boolean, false) THEN   -- it strikes: the car reports its new time, once
    add_min := v_min;
    UPDATE public.ottoq_variability_cards SET meta = meta || '{"home_told": true}'::jsonb
     WHERE sim_run_id = p_sim_run_id AND var_key = 'eta_delay' AND scope_instance = p_dispatch_id::text AND bucket_key = 'trip:' || p_dispatch_id::text;
    UPDATE public.ottoq_vehicle_dispatches
       SET return_eta_minutes = COALESCE(return_eta_minutes, 30) + v_min, scheduled_return_at = scheduled_return_at + make_interval(mins => v_min),
           eta_refreshed_at = p_clock, eta_source = 'twin_eta_delay_card:' || COALESCE(v_card->>'cause', 'unknown')
     WHERE dispatch_id = p_dispatch_id;
    BEGIN
      PERFORM ottoq_record_event(p_actor_type := 'av_vehicle', p_actor_id := p_vehicle_id::text, p_event_type := 'fleet.arrival_delayed', p_entity_type := 'vehicle', p_entity_id := p_vehicle_id,
        p_fleet_operator_id := p_fleet_operator_id, p_payload := jsonb_build_object('cause', v_card->>'cause', 'delay_min', v_min, 'on_the_way_home', true), p_severity := 'warning',
        p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    EXCEPTION WHEN OTHERS THEN NULL;   -- as the card's event at work: a log line never stops the road
    END;
  END IF;
  stands := p_clock < v_strikes + make_interval(mins => v_min);
END $fn$;
COMMENT ON FUNCTION twin.ottoq_late_on_the_way_home(uuid, uuid, uuid, uuid, timestamptz, numeric, timestamptz) IS
  '0903: the trip''s delay card on the drive home. Asked at each step of a called car''s drive while late_on_the_way_home is 1. add_min: the minutes the drive has just grown by. stands: the car stands in the traffic now.';
REVOKE ALL ON FUNCTION twin.ottoq_late_on_the_way_home(uuid, uuid, uuid, uuid, timestamptz, numeric, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION twin.ottoq_late_on_the_way_home(uuid, uuid, uuid, uuid, timestamptz, numeric, timestamptz) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0903_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0903_patch VALUES
(1, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$  v_road_share NUMERIC; v_computer_kw NUMERIC := twin.ottoq_road_computer_kw(p_sim_run_id); v_standby_kw NUMERIC; v_working BOOLEAN := true; v_ride_min NUMERIC;
$o$,
$n$  v_road_share NUMERIC; v_computer_kw NUMERIC := twin.ottoq_road_computer_kw(p_sim_run_id); v_standby_kw NUMERIC; v_working BOOLEAN := true; v_ride_min NUMERIC;
  v_late_home BOOLEAN := COALESCE(ottoq_policy_get(p_sim_run_id, 'late_on_the_way_home', 0), 0) >= 1 AND EXISTS (SELECT 1 FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND COALESCE(r.run_by, '') <> 'production_live'); v_late RECORD;   -- 0903: the twin's own runs only
$n$),
(2, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$      IF NOT v_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    END IF;
$o$,
$n$      IF NOT v_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    END IF;
    IF v_late_home AND v_dispatch.status = 'returning' THEN   -- 0903: the trip's delay card strikes on the drive home too
      SELECT h.add_min, h.stands INTO v_late
        FROM twin.ottoq_late_on_the_way_home(p_sim_run_id, v_dispatch.dispatch_id, v_dispatch.vehicle_id, v_dispatch.v_fleet_op, v_dispatch.returning_started_at, v_dispatch.return_eta_minutes, p_sim_clock_now) h;
      v_dispatch.return_eta_minutes := v_dispatch.return_eta_minutes + v_late.add_min;
      IF v_late.stands THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0903_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0903 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0903 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0903_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0903_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0903_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0903 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0903_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'late_on_the_way_home'; v_run uuid; v_depot uuid; v_clock timestamptz; v_late uuid; v_other uuid; v_trip uuid; v_trip2 uuid; v_on integer; i integer; v jsonb; v_res jsonb := '{}'::jsonb;
  v_miles numeric; v_kwh numeric; v_was_m numeric; v_was_k numeric; v_still integer; v_power numeric; v_gate integer; v_gate2 integer;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id) >= 2 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0903_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of two cars in it"}'); RETURN; END IF;
  SELECT (array_agg(q.vehicle_id ORDER BY q.vehicle_id))[1], (array_agg(q.vehicle_id ORDER BY q.vehicle_id))[2], (array_agg(q.dispatch_id ORDER BY q.vehicle_id))[1], (array_agg(q.dispatch_id ORDER BY q.vehicle_id))[2] INTO v_late, v_other, v_trip, v_trip2
    FROM (SELECT DISTINCT ON (d.vehicle_id) d.vehicle_id, d.dispatch_id FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run ORDER BY d.vehicle_id, d.dispatched_at DESC) q;
  FOR v_on IN 0..3 LOOP   -- off, on, on with a card that strikes in the last minute of the drive, on in a run of the real depot
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'twin_operator_publish', 'recall_implementation_id');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, LEAST(v_on, 1), '0903 self-test'), ('run', v_run, 'twin_operator_publish', 0, '0903 self-test'),
        ('run', v_run, 'recall_implementation_id', 1, '0903 self-test');   -- the ladder: a run of the real depot refuses the parked planner, which the depot may have by then
      IF v_on = 3 THEN UPDATE public.ottoq_sim_runs SET run_by = 'production_live' WHERE sim_run_id = v_run; END IF;
      UPDATE public.ottoq_variability_profiles SET knobs = '{}' WHERE sim_run_id = v_run;   -- a day without the scenario's own exaggerations: a Busy Day drains a car by 30 points an hour
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status IN ('active', 'returning');
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE id IN (v_late, v_other) AND robotic_tether_until IS NOT NULL;
      UPDATE public.vehicles SET current_state = 'en_route_to_depot', current_stall_id = NULL, current_soc = 30 WHERE id IN (v_late, v_other);
      UPDATE public.ottoq_vehicle_dispatches SET status = 'returning', dispatched_at = v_clock - interval '2 hours', planned_duration_min = 360, actual_return_at = NULL, return_trigger = 'low_soc_reserve', returning_started_at = v_clock, return_eta_minutes = 20,
             scheduled_return_at = v_clock + interval '20 minutes', eta_refreshed_at = v_clock, eta_source = '0903 self-test', soc_at_dispatch_pct = 30, energy_consumed_kwh = 0, miles_driven = 0 WHERE dispatch_id IN (v_trip, v_trip2);
      DELETE FROM public.ottoq_variability_cards WHERE sim_run_id = v_run AND var_key = 'eta_delay' AND scope_instance IN (v_trip::text, v_trip2::text);
      INSERT INTO public.ottoq_variability_cards (sim_run_id, var_key, scope_instance, lifespan, bucket_key, value, meta, drawn_at_tick) VALUES
        (v_run, 'eta_delay', v_trip::text, 'trip', 'trip:' || v_trip::text, 10, '{"will_delay": true, "delay_min": 10, "cause": "congestion", "applied": false}'::jsonb || jsonb_build_object('trigger_progress', CASE WHEN v_on = 2 THEN 1.0 ELSE 0.5 END), 0),
        (v_run, 'eta_delay', v_trip2::text, 'trip', 'trip:' || v_trip2::text, 0, '{"will_delay": false, "delay_min": 44, "cause": "accident", "trigger_progress": 0.5, "applied": false}', 0);
      v_still := 0; v_power := 0; v_was_m := 0; v_was_k := 0; v_gate := NULL; v_gate2 := NULL;
      FOR i IN 1..34 LOOP
        PERFORM 1 FROM twin.ottoq_sim_advance_deployed_telemetry(v_run, v_clock + make_interval(mins => i), 1);
        SELECT d.miles_driven, d.energy_consumed_kwh, CASE WHEN d.status = 'completed' THEN COALESCE(v_gate, i) END INTO v_miles, v_kwh, v_gate FROM public.ottoq_vehicle_dispatches d WHERE d.dispatch_id = v_trip;
        SELECT CASE WHEN d.status = 'completed' THEN COALESCE(v_gate2, i) END INTO v_gate2 FROM public.ottoq_vehicle_dispatches d WHERE d.dispatch_id = v_trip2;
        IF v_gate IS NULL AND v_miles = v_was_m THEN v_still := v_still + 1; v_power := v_power + v_kwh - v_was_k; END IF;
        v_was_m := v_miles; v_was_k := v_kwh;
      END LOOP;
      SELECT jsonb_build_object('gate_after', v_gate, 'the_other', v_gate2, 'stood_min', v_still, 'kwh_while_it_stood', round(v_power, 2), 'eta', d.return_eta_minutes, 'source', d.eta_source, 'card', (SELECT c.meta - 'weather_mult' - 'precip_mm' FROM public.ottoq_variability_cards c WHERE c.sim_run_id = v_run AND c.var_key = 'eta_delay' AND c.scope_instance = v_trip::text) ? 'home_told',
               'told', (SELECT count(*) FROM public.ottoq_events e WHERE e.sim_run_id = v_run AND e.event_type = 'fleet.arrival_delayed' AND e.entity_id IN (v_late, v_other) AND e.payload->>'on_the_way_home' = 'true'))
        INTO v FROM public.ottoq_vehicle_dispatches d WHERE d.dispatch_id = v_trip;
      RAISE EXCEPTION USING ERRCODE = 'P0903', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0903' THEN v_res := v_res || jsonb_build_object((ARRAY['off', 'on', 'last_minute', 'real'])[v_on + 1], SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{off,gate_after}' IS DISTINCT FROM '20' OR v_res#>>'{off,the_other}' IS DISTINCT FROM '20' OR v_res#>>'{off,stood_min}' IS DISTINCT FROM '0' OR v_res#>>'{off,told}' IS DISTINCT FROM '0' OR (v_res#>>'{off,card}')::boolean
     OR v_res#>>'{on,gate_after}' IS DISTINCT FROM '30' OR v_res#>>'{on,the_other}' IS DISTINCT FROM '20' OR v_res#>>'{on,stood_min}' IS DISTINCT FROM '10' OR (v_res#>>'{on,kwh_while_it_stood}')::numeric NOT BETWEEN 0.1 AND 2
     OR (v_res#>>'{on,eta}')::numeric <> 30 OR v_res#>>'{on,source}' IS DISTINCT FROM 'twin_eta_delay_card:congestion' OR v_res#>>'{on,told}' IS DISTINCT FROM '1'
     OR v_res#>>'{last_minute,gate_after}' IS DISTINCT FROM '30' OR v_res#>>'{last_minute,the_other}' IS DISTINCT FROM '20' OR v_res#>>'{last_minute,stood_min}' IS DISTINCT FROM '10' OR v_res#>>'{last_minute,told}' IS DISTINCT FROM '1'
     OR v_res->'real' IS DISTINCT FROM v_res->'off' THEN
    RAISE EXCEPTION '0903 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0903 V3: the self-test left something behind'; END IF;
  INSERT INTO _0903_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0903_a_car_can_be_late_on_its_way_home', false, false,
  '0903: a car that OTTO-Q has called can be late on its way home, behind the switch late_on_the_way_home, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0903_selftest LIMIT 1), 'no result'), now());
COMMIT;

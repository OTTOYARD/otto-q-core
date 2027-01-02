-- migration-version: PENDING
-- migration-name:    0902_power_flows_when_the_car_is_connected
--
-- 0902  **A charge begins to give power when the car has driven in and is connected, and not in the minute it is sent to
--       the post. Behind a number, which is 0.**
--
-- WHY. In the twin a car on its way to a charging post draws power from the minute it is sent there. The drive from its
--   place in the yard to the post, the robot's arm and the handshake between car and post take no time. Hardware takes
--   some: Hyundai and Kia showed a robot that parks a car and plugs it in by itself
--   (https://www.hyundaimotorgroup.com/en/story/CONT0000000000163431, read 2026-12-29), and the OTTOYARD lab reckons with
--   two minutes for the drive in and the arm (lab/research/p4_max_throughput/p4_plug_in.sql). 30 posts that change 540
--   cars a day, 18 each, give up 18 hours of charging with it, 2.5% of their day. So a depot that looks full in the twin
--   today is a little fuller in the world.
--
-- §1 WHAT THIS DOES. charge_starts_after_min is the minutes from the moment a car is seated at a charging post to the
--   first power. One function reads it, twin.ottoq_connect_min.
--   (a) The charge. The twin's charge step counts a charge from its last meter reading and skips a step that lies before
--       it. So twin.ottoq_sim_start_charge_session, the one function that opens a charge in the twin, dates the first
--       reading at the minute the power begins, and no energy is counted before it. A charge that the visit's plan did
--       not hold yet is written into it with an end that is these minutes later. One that was planned ahead keeps its
--       planned minutes, as today.
--   (b) The site's limit. The first reading keeps the power that the charge will open with. The shield's checks of the
--       site's limit (EN.001, EN.004, through twin.ottoq_sim_compute_charger_load_kw) count the car from the minute it
--       takes the post, as today: two cars that are seated in the same minute see each other, and the site never takes in
--       more cars than it can feed. The lab does the same (p4_plug_in.sql).
--   (c) The site's books count what flows. twin.ottoq_sim_advance_site_energy, which writes the site's reading of every
--       tick, and public.ottoq_power_capture with public.ottoq_power_one_line, which follow the power through
--       transformers and posts, leave a car's power out until it is connected. Otherwise the energy that the site's
--       readings add up to would be larger than what the cars received, by two minutes of full power for each charge, 4.4
--       kWh of 64.
--   (d) How long a charge still takes. Five places reckon a charge's own pace, the minutes it has taken for the battery
--       it has gained: the depot card (public.ottoq_depot_cards), the bay that waits for a charging car
--       (ottoq.ottoq_bay_hold_car_eta), and the charging line's state, its board and the depot's tightest point
--       (public.ottoq_charge_line_state, public.ottoq_agent_charge_queue_board, public.ottoq_depot_constraint). They now
--       count from the first power (public.ottoq_power_since). From the seating, the two minutes without power would make
--       a charge look slow: five minutes after the seating by two thirds.
--
-- §2 OFF. At 0 the first reading stands at the minute of the seating, with its power, and each of the other places reads
--   what it read. It is 0 as well in a run of the real depot (run_by production_live), whatever the number: a row at the
--   depot is read by such a run too, and there the post's own messages say when power flows.
--
-- §3 WHAT THIS DOES NOT DO. The car is on its post from the same minute as before, and its wait ends there, as before.
--   Where it drives in the yard's picture, and how long the arm in the picture moves, is not touched, and the post's own
--   messages (OCPP) still say at the minute of the seating that the cable is in. No charge ends before its target: it
--   ends later by these minutes. THE PLANNER HAS A NUMBER OF ITS OWN FOR THESE MINUTES: public.ottoq_plan_calls (0886)
--   puts call_plan_change_before_min, 2, before each charge that is not on a post yet. The two numbers belong together:
--   who sets one sets the other. A car that took its post less than these minutes ago is the one it does not see: the
--   planner, and the card, reckon that its post is free up to two minutes before it is.
--   public.ottoq_count_enacted_breaches, which looks for breaches of the site's limit afterwards, counts a car from its
--   seating, as the shield does.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back: a car is seated at a post by the function
--   itself. At 0 it has energy for the whole first minute. At 2 it has none after one minute and none after two, and the
--   first after that. The power on its first reading and its highest power are the same at 0 and at 2, so the shield
--   counts the car from the same minute, and the plan's end of its charge is 2 minutes later to the second. After the
--   first minute the site's reading and the post's energy in the power network leave it out at 2, and after the third
--   they have it. With the same minutes of power behind it (three at 0, five after the seating at 2) the card, the bay
--   that waits, the charging line, its board and the depot's tightest point say the same minutes left. In a run of the
--   real depot the number 2 does nothing. And no function of the engine reckons a charge's pace from the seating any
--   more.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0902_pre'; DROP FUNCTION
--   twin.ottoq_connect_min(uuid), public.ottoq_power_since(uuid,timestamptz,timestamptz); DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('charge_starts_after_min'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('charge_starts_after_min'); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0902_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0902 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0902 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)'))
     IS DISTINCT FROM 'c600550e642f4d5a9fd2f1aa5d8c3dd9' THEN
    RAISE EXCEPTION '0902 P1: twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_site_energy(uuid,uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '916d730a5e8ef759c3475589543b2b06' THEN
    RAISE EXCEPTION '0902 P1: twin.ottoq_sim_advance_site_energy(uuid,uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric)'))
     IS DISTINCT FROM '1ed53750b3f5ca68edf9677c7ce0ccf4' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_power_one_line(uuid,uuid)'))
     IS DISTINCT FROM '73a5a145e0c65caa5e431cd9582047c7' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_power_one_line(uuid,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_depot_cards(uuid,uuid)'))
     IS DISTINCT FROM 'efd8133e9433bf52d65153c4009c0016' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_depot_cards(uuid,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_bay_hold_car_eta(uuid,uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'f0d4f149f9c804615c8889e5885f4540' THEN
    RAISE EXCEPTION '0902 P1: ottoq.ottoq_bay_hold_car_eta(uuid,uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_charge_line_state(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'bd7ea3412303cf46c994a5c7e9b7cd05' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_charge_line_state(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_depot_constraint(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'b53c0da045b3e9162703e057b52b3df2' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_depot_constraint(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '4b67caf8acdbffb6e4b8eabcce2b4b2c' THEN
    RAISE EXCEPTION '0902 P1: public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regprocedure('twin.ottoq_connect_min(uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_power_since(uuid,timestamptz,timestamptz)') IS NOT NULL THEN
    RAISE EXCEPTION '0902 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0902_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('charge_starts_after_min')) THEN
    RAISE EXCEPTION '0902 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0902_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
                    'twin.ottoq_sim_advance_site_energy(uuid,uuid,timestamptz,numeric)',
                    'public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric)',
                    'public.ottoq_power_one_line(uuid,uuid)',
                    'public.ottoq_depot_cards(uuid,uuid)',
                    'ottoq.ottoq_bay_hold_car_eta(uuid,uuid,timestamptz,numeric)',
                    'public.ottoq_charge_line_state(uuid,uuid,timestamptz)',
                    'public.ottoq_depot_constraint(uuid,uuid,timestamptz)',
                    'public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('charge_starts_after_min', '0902: minutes from the moment a car is seated at a charging post to the first power: the drive in, the arm and the handshake. The lab''s value is 2. At 0 the power flows at once, as before. Twin only. The planner''s own number for the same minutes is call_plan_change_before_min: set both together.', 0, 0, 15, 'twin.ottoq_connect_min, and through it twin.ottoq_sim_start_charge_session, twin.ottoq_sim_advance_site_energy, ottoq_power_capture, ottoq_power_one_line, ottoq_power_since', false);

-- ── minutes from the seating at a post to the first power in this run: 0 while the switch is off, and 0 in a run of the real depot, where the post's own messages say when power flows ──
CREATE FUNCTION twin.ottoq_connect_min(p_sim_run_id uuid) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT CASE WHEN k.minutes > 0 AND EXISTS (SELECT 1 FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND COALESCE(r.run_by, '') <> 'production_live') THEN k.minutes ELSE 0 END
    FROM (SELECT COALESCE(ottoq_policy_get(p_sim_run_id, 'charge_starts_after_min', 0), 0) AS minutes) k
$fn$;
COMMENT ON FUNCTION twin.ottoq_connect_min(uuid) IS '0902: minutes from the moment a car is seated at a charging post to the first power in this run, charge_starts_after_min. 0 when it is switched off, without a run and in a run of the real depot (run_by production_live). Every place that asks for these minutes asks here.';

-- ── the minute from which a charge has had power, as seen at a given clock. Whoever divides a charge's minutes by what it gained counts from here ──
CREATE FUNCTION public.ottoq_power_since(p_sim_run_id uuid, p_seated_at timestamptz, p_at timestamptz) RETURNS timestamptz
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT CASE WHEN p_seated_at IS NULL OR k.minutes = 0 THEN p_seated_at ELSE LEAST(GREATEST(p_at, p_seated_at), p_seated_at + make_interval(secs => 60.0 * k.minutes::float8)) END
    FROM (SELECT twin.ottoq_connect_min(p_sim_run_id) AS minutes) k
$fn$;
COMMENT ON FUNCTION public.ottoq_power_since(uuid, timestamptz, timestamptz) IS '0902: when the power of a charge began, for a car seated at p_seated_at, and p_at itself while it has not. The seating when charge_starts_after_min is 0.';
REVOKE ALL ON FUNCTION twin.ottoq_connect_min(uuid), public.ottoq_power_since(uuid, timestamptz, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION twin.ottoq_connect_min(uuid), public.ottoq_power_since(uuid, timestamptz, timestamptz) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0902_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0902_patch VALUES
(1, 'twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
$o$  v_init_rate       NUMERIC;
BEGIN
$o$,
$n$  v_init_rate       NUMERIC;
  v_connect         INTERVAL := make_interval(secs => 60.0 * twin.ottoq_connect_min(p_sim_run_id)::float8);   -- 0902: the drive in, the arm and the handshake
BEGIN
$n$),
(2, 'twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
$o$    jsonb_build_object('at', v_clock, 'power_kw', ROUND(v_init_rate::numeric, 2),
$o$,
$n$    jsonb_build_object('at', v_clock + v_connect, 'power_kw', ROUND(v_init_rate::numeric, 2),   -- 0902: no energy before the car is connected. Its power is set aside from now, so the site's limit never lets in more cars than it can feed
$n$),
(3, 'twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
$o$    v_clock + (ottoq_estimate_charge_minutes(
$o$,
$n$    v_clock + v_connect + (ottoq_estimate_charge_minutes(   -- 0902
$n$),
(4, 'twin.ottoq_sim_advance_site_energy(uuid,uuid,timestamptz,numeric)',
$o$  v_grid_kw := v_chargers_kw + v_building_kw - v_solar_ac_kw + v_bess_kw;
$o$,
$n$  IF twin.ottoq_connect_min(p_sim_run_id) > 0 THEN   -- 0902: the books count what flows. A car that is still being connected has its power set aside (the shield counts it), and draws none yet
    SELECT v_chargers_kw - COALESCE(sum(q.kw), 0), v_dcfc_load_kw - COALESCE(sum(q.kw) FILTER (WHERE q.fast), 0) INTO v_chargers_kw, v_dcfc_load_kw
      FROM (SELECT (cs.last_meter_value->>'power_kw')::numeric AS kw, s.stall_type::text = 'dcfc' AS fast FROM ocpp_sessions cs JOIN stalls s ON s.id = cs.stall_id
             WHERE cs.depot_id = p_depot_id AND cs.sim_run_id = p_sim_run_id AND cs.status = 'active'::ocpp_session_status
               AND cs.started_at <= p_sim_clock_now AND (cs.last_meter_value->>'at')::timestamptz > p_sim_clock_now) q;
  END IF;

  v_grid_kw := v_chargers_kw + v_building_kw - v_solar_ac_kw + v_bess_kw;
$n$),
(5, 'public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric)',
$o$  v_leaves   jsonb;
  v_leaf     record;
BEGIN
$o$,
$n$  v_leaves   jsonb;
  v_leaf     record;
  v_connect  numeric;   -- 0902
BEGIN
$n$),
(6, 'public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric)',
$o$  v_key := COALESCE(v_run, '00000000-0000-0000-0000-000000000000'::uuid);
$o$,
$n$  v_key := COALESCE(v_run, '00000000-0000-0000-0000-000000000000'::uuid);
  v_connect := twin.ottoq_connect_min(v_run);   -- 0902: above 0 a car's power counts from the minute it is connected, as in the site's reading
$n$),
(7, 'public.ottoq_power_capture(uuid,uuid,timestamptz,numeric,numeric,numeric)',
$o$         AND cs.started_at <= p_clock AND (cs.ended_at IS NULL OR cs.ended_at >= p_clock)
$o$,
$n$         AND cs.started_at <= p_clock AND (cs.ended_at IS NULL OR cs.ended_at >= p_clock)
         AND (v_connect = 0 OR cs.status <> 'active'::public.ocpp_session_status OR (cs.last_meter_value->>'at')::timestamptz <= p_clock)   -- 0902
$n$),
(8, 'public.ottoq_power_one_line(uuid,uuid)',
$o$         AND cs.started_at <= v_clock AND (cs.ended_at IS NULL OR cs.ended_at >= v_clock)) pp ON true
$o$,
$n$         AND cs.started_at <= v_clock AND (cs.ended_at IS NULL OR cs.ended_at >= v_clock)
         AND (twin.ottoq_connect_min(v_run) = 0 OR cs.status <> 'active'::public.ocpp_session_status OR (cs.last_meter_value->>'at')::timestamptz <= v_clock)) pp ON true   -- 0902: as in the capture
$n$),
(9, 'public.ottoq_depot_cards(uuid,uuid)',
$o$EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - os.started_at)) / 60 AS elapsed_min,
$o$,
$n$EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - public.ottoq_power_since(l.sim_run_id, os.started_at, (SELECT sim_clock_current FROM run)))) / 60 AS elapsed_min,   -- 0902: since the power began
$n$),
(10, 'ottoq.ottoq_bay_hold_car_eta(uuid,uuid,timestamptz,numeric)',
$o$EXTRACT(EPOCH FROM (p_clock - v_sess.started_at)) / 60.0 /$o$,
$n$EXTRACT(EPOCH FROM (p_clock - public.ottoq_power_since(p_sim_run_id, v_sess.started_at, p_clock))) / 60.0 /$n$),
(11, 'public.ottoq_charge_line_state(uuid,uuid,timestamptz)',
$o$extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
$o$,
$n$extract(epoch FROM (p_clock - public.ottoq_power_since(p_sim_run_id, ses.started_at, p_clock))) / 60.0,   -- 0902: since the power began (the charging line)
$n$),
(12, 'public.ottoq_depot_constraint(uuid,uuid,timestamptz)',
$o$extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
$o$,
$n$extract(epoch FROM (p_clock - public.ottoq_power_since(p_sim_run_id, ses.started_at, p_clock))) / 60.0,   -- 0902: since the power began (the tightest point)
$n$),
(13, 'public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)',
$o$extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
$o$,
$n$extract(epoch FROM (p_clock - public.ottoq_power_since(p_sim_run_id, ses.started_at, p_clock))) / 60.0,   -- 0902: since the power began (the board)
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0902_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0902 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0902 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0902_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0902_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0902_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0902 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0902_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'charge_starts_after_min'; v_run uuid; v_depot uuid; v_clock timestamptz; v_at timestamptz; v_car uuid; v_post uuid; v_node text; v_session uuid; v_reading uuid; a record; i integer; v jsonb; v_res jsonb := '{}'::jsonb; v_kwh numeric; v_site numeric; v_others numeric[]; v_net numeric; v_left numeric; v_bay numeric;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ocpp_sessions s WHERE s.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0902_selftest VALUES ('{"ran": false, "why": "no finished run with a charge in it"}'); RETURN; END IF;
  SELECT s.id, (SELECT n.node_code FROM public.ottoq_power_nodes n WHERE n.depot_id = v_depot AND n.kind = 'post' AND n.charger_id = s.ocpp_charger_id) INTO v_post, v_node
    FROM public.stalls s JOIN public.ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id WHERE s.depot_id = v_depot AND s.stall_type::text = 'dcfc' ORDER BY s.stall_code LIMIT 1;
  SELECT x.id INTO v_car FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous' AND x.battery_capacity_kwh > 60 ORDER BY x.id LIMIT 1;
  IF v_post IS NULL OR v_car IS NULL THEN INSERT INTO _0902_selftest VALUES ('{"ran": false, "why": "no fast charger or no car"}'); RETURN; END IF;
  FOR a IN SELECT * FROM (VALUES ('at_0', 0, 'operator_demo'), ('at_2', 2, 'operator_demo'), ('real', 2, 'production_live')) AS t(name, minutes, run_by) LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, a.minutes, '0902 self-test'), ('run', v_run, 'shield_enforce_charge_session_start', 0, '0902 self-test')
        ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;   -- the shield is not what is tested: a post of a finished run has not reported for days
      UPDATE public.ottoq_variability_profiles SET knobs = '{}' WHERE sim_run_id = v_run;   -- a day without the scenario's own exaggerations: a Busy Day drains a car by 30 points an hour
      UPDATE public.ocpp_sessions SET status = 'completed', ended_at = COALESCE(ended_at, v_clock) WHERE sim_run_id = v_run AND status = 'active';
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE (current_stall_id = v_post OR id = v_car) AND robotic_tether_until IS NOT NULL;
      UPDATE public.vehicles SET current_stall_id = NULL WHERE current_stall_id = v_post OR id = v_car;   -- the post and the car are free
      UPDATE public.stalls SET status = 'available', current_vehicle_id = NULL WHERE id = v_post;
      UPDATE public.vehicles SET current_soc = 20, target_soc = 100, current_state = 'staged_awaiting_service', current_depot_id = v_depot, config = config - 'exception' - 'repair_before_charge' WHERE id = v_car;
      UPDATE public.ottoq_vehicle_itineraries SET status = 'completed' WHERE sim_run_id = v_run AND vehicle_id = v_car AND status = 'active';   -- a charge that no plan holds yet
      UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL, run_by = a.run_by WHERE sim_run_id = v_run;   -- the site's power is added up for the run that is on; undone with the rest
      SELECT array_agg(twin.ottoq_sim_compute_charger_load_kw(v_depot, v_clock + make_interval(mins => m)) ORDER BY m) INTO v_others FROM generate_series(0, 5) m;   -- what the others draw, by the minute
      PERFORM twin.ottoq_sim_start_charge_session(v_car, v_post, v_run, NULL::numeric, v_clock);
      UPDATE public.ottoq_itinerary_legs SET status = 'done', actual_end_sim = v_clock WHERE sim_run_id = v_run AND vehicle_id = v_car AND status = 'active' AND leg_type NOT IN ('charge_dcfc', 'charge_l2');   -- the drive to the post is over
      SELECT s.id, jsonb_build_object('first_reading_after_min', round((EXTRACT(EPOCH FROM (s.last_meter_value->>'at')::timestamptz - s.started_at) / 60.0)::numeric, 2), 'first_reading_kw', s.last_meter_value->'power_kw', 'highest_kw', s.peak_power_kw,
             'planned_min', (SELECT round((EXTRACT(EPOCH FROM l.planned_end_sim - s.started_at) / 60.0)::numeric, 2) FROM public.ottoq_itinerary_legs l WHERE l.sim_run_id = v_run AND l.vehicle_id = v_car AND l.leg_type = 'charge_dcfc' AND l.status = 'active' AND l.actual_start_sim = v_clock ORDER BY l.created_at DESC LIMIT 1),
             'site_counts_kw', twin.ottoq_sim_compute_charger_load_kw(v_depot, v_clock) - v_others[1])
        INTO v_session, v FROM public.ocpp_sessions s WHERE s.sim_run_id = v_run AND s.vehicle_id = v_car AND s.status = 'active' ORDER BY s.created_at DESC LIMIT 1;
      FOR i IN 1..5 LOOP
        v_at := v_clock + make_interval(mins => i);
        PERFORM 1 FROM twin.ottoq_sim_advance_charge_sessions(v_run, v_at);
        UPDATE public.ottoq_sim_runs SET sim_clock_current = v_at WHERE sim_run_id = v_run;
        SELECT COALESCE(s.energy_delivered_kwh, 0), (s.last_meter_value->>'power_kw')::numeric INTO v_kwh, v_site FROM public.ocpp_sessions s WHERE s.id = v_session;
        v := v || jsonb_build_object('kwh_after_' || i, round(v_kwh, 3));
        IF i IN (1, 3) THEN   -- the site's reading of this minute, and what the power network's book adds for this post with it
          SELECT COALESCE(max(st.energy_kwh_dc), 0) INTO v_net FROM public.ottoq_power_node_study st WHERE st.sim_run_id = v_run AND st.node_code = v_node;
          v_reading := twin.ottoq_sim_advance_site_energy(v_depot, v_run, v_at, 1);
          v := v || jsonb_build_object('reading_off_' || i, (SELECT round(e.total_ev_charging_kw - v_others[i + 1] - v_site, 1) FROM public.site_energy_snapshots e WHERE e.id = v_reading),
                                       'car_kw_' || i, v_site, 'shield_off_' || i, round(twin.ottoq_sim_compute_charger_load_kw(v_depot, v_at) - v_others[i + 1] - v_site, 1),
                                       'network_adds_' || i, (SELECT round(max(st.energy_kwh_dc) - v_net, 3) FROM public.ottoq_power_node_study st WHERE st.sim_run_id = v_run AND st.node_code = v_node),
                                       'drawing_kw_' || i, (SELECT n.x#>'{now,kw_dc}' FROM jsonb_array_elements(public.ottoq_power_one_line(v_depot, v_run)->'nodes') n(x) WHERE n.x->>'code' = v_node));
        END IF;
        IF i = (CASE WHEN a.name = 'at_2' THEN 5 ELSE 3 END) THEN   -- three minutes of power behind it: what the card says is left, and then, with the plan outrun, what the bay that waits for it says
          SELECT round((EXTRACT(EPOCH FROM (c.x#>>'{card,current_step,expected_end}')::timestamptz - v_at) / 60.0)::numeric, 1) INTO v_left
            FROM jsonb_array_elements(public.ottoq_depot_cards(v_depot)->'vehicles') c(x) WHERE c.x->>'vehicle_id' = v_car::text AND c.x#>>'{card,current_step,eta_source}' = 'charge_physics';
          UPDATE public.ottoq_itinerary_legs SET planned_end_sim = v_at - interval '1 second', planned_start_sim = LEAST(planned_start_sim, v_at - interval '2 seconds') WHERE sim_run_id = v_run AND vehicle_id = v_car AND leg_type IN ('charge_dcfc', 'charge_l2') AND status IN ('planned', 'active', 'in_progress');
          v_bay := round((EXTRACT(EPOCH FROM ottoq.ottoq_bay_hold_car_eta(v_run, v_car, v_at, 0) - v_at) / 60.0)::numeric, 1);
          v := v || jsonb_build_object('card_says_left', v_left, 'bay_says_left', v_bay);
          -- the charging line, its board and the depot's tightest point correct a charge by its own pace once a good part of it is done: the same car at 60%, alone on the posts
          UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE home_depot_id = v_depot AND id <> v_car AND current_state::text IN ('charging_dcfc', 'charging_l2');
          UPDATE public.vehicles SET current_soc = 60 WHERE id = v_car;
          v := v || jsonb_build_object('line_says_left', (SELECT (c.x->>'free')::numeric FROM jsonb_array_elements(public.ottoq_charge_line_state(v_run, v_depot, v_at)->'chargers') c(x) WHERE c.x->>'id' = v_post::text),
                                       'point_says_left', (SELECT (c.x->>'in_progress_min')::numeric FROM jsonb_array_elements(public.ottoq_depot_constraint(v_run, v_depot, v_at)->'resources') c(x) WHERE c.x->>'resource' = 'posts'),
                                       'board_says_left', public.ottoq_agent_charge_queue_board(v_run, v_depot, v_at)#>'{chargers,freeing_soonest,0,in_min}');
        END IF;
      END LOOP;
      v := v || jsonb_build_object('kw_at_the_end', (SELECT s.last_meter_value->'power_kw' FROM public.ocpp_sessions s WHERE s.id = v_session));
      RAISE EXCEPTION USING ERRCODE = 'P0902', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0902' THEN v_res := v_res || jsonb_build_object(a.name, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{at_0,first_reading_after_min}' IS DISTINCT FROM '0.00' OR COALESCE((v_res#>>'{at_0,first_reading_kw}')::numeric, 0) <= 0 OR COALESCE((v_res#>>'{at_0,kwh_after_1}')::numeric, 0) <= 0
     OR v_res#>>'{at_2,first_reading_after_min}' IS DISTINCT FROM '2.00' OR v_res#>'{at_2,first_reading_kw}' IS DISTINCT FROM v_res#>'{at_0,first_reading_kw}' OR v_res#>'{at_2,highest_kw}' IS DISTINCT FROM v_res#>'{at_0,highest_kw}'
     OR (v_res#>>'{at_0,site_counts_kw}')::numeric IS DISTINCT FROM (v_res#>>'{at_0,first_reading_kw}')::numeric OR (v_res#>>'{at_2,site_counts_kw}')::numeric IS DISTINCT FROM (v_res#>>'{at_2,first_reading_kw}')::numeric
     OR (v_res#>>'{at_2,planned_min}')::numeric - (v_res#>>'{at_0,planned_min}')::numeric IS DISTINCT FROM 2.00 OR (v_res#>>'{at_2,kwh_after_1}')::numeric IS DISTINCT FROM 0 OR (v_res#>>'{at_2,kwh_after_2}')::numeric IS DISTINCT FROM 0
     OR COALESCE((v_res#>>'{at_2,kwh_after_3}')::numeric, 0) <= 0 OR (v_res#>>'{at_2,kwh_after_3}')::numeric > 0.5 * (v_res#>>'{at_0,kwh_after_3}')::numeric OR COALESCE((v_res#>>'{at_2,kw_at_the_end}')::numeric, 0) <= 0
     -- the site's books: at 0 the car's power in every reading. At 2 none of it after one minute, all of it after three. The shield counts it in both
     -- (the reading keeps one place after the point, so the sum of the two can be 0.1 off)
     OR COALESCE(abs((v_res#>>'{at_0,reading_off_1}')::numeric), 99) > 0.1 OR COALESCE(abs((v_res#>>'{at_0,reading_off_3}')::numeric), 99) > 0.1 OR COALESCE(abs((v_res#>>'{at_2,reading_off_3}')::numeric), 99) > 0.1
     OR COALESCE(abs((v_res#>>'{at_2,reading_off_1}')::numeric + (v_res#>>'{at_2,car_kw_1}')::numeric), 99) > 0.1 OR COALESCE((v_res#>>'{at_2,car_kw_1}')::numeric, 0) <= 0
     OR (v_res#>>'{at_0,shield_off_1}')::numeric IS DISTINCT FROM 0 OR (v_res#>>'{at_2,shield_off_1}')::numeric IS DISTINCT FROM 0 OR (v_res#>>'{at_2,shield_off_3}')::numeric IS DISTINCT FROM 0
     OR (v_node IS NOT NULL AND (COALESCE((v_res#>>'{at_0,network_adds_1}')::numeric, 0) <= 0 OR (v_res#>>'{at_2,network_adds_1}')::numeric IS DISTINCT FROM 0 OR COALESCE((v_res#>>'{at_2,network_adds_3}')::numeric, 0) <= 0
        OR (v_res#>>'{at_0,drawing_kw_1}')::numeric IS DISTINCT FROM (v_res#>>'{at_0,car_kw_1}')::numeric OR (v_res#>>'{at_2,drawing_kw_1}')::numeric IS DISTINCT FROM 0 OR (v_res#>>'{at_2,drawing_kw_3}')::numeric IS DISTINCT FROM (v_res#>>'{at_2,car_kw_3}')::numeric))
     -- what is left, with the same minutes of power behind it
     OR COALESCE(abs((v_res#>>'{at_2,card_says_left}')::numeric / NULLIF((v_res#>>'{at_0,card_says_left}')::numeric, 0) - 1), 99) > 0.15 OR COALESCE(abs((v_res#>>'{at_2,bay_says_left}')::numeric / NULLIF((v_res#>>'{at_0,bay_says_left}')::numeric, 0) - 1), 99) > 0.15
     OR v_res#>'{at_2,line_says_left}' IS DISTINCT FROM v_res#>'{at_0,line_says_left}' OR v_res#>'{at_2,point_says_left}' IS DISTINCT FROM v_res#>'{at_0,point_says_left}' OR v_res#>'{at_2,board_says_left}' IS DISTINCT FROM v_res#>'{at_0,board_says_left}'
     OR COALESCE((v_res#>>'{at_0,line_says_left}')::numeric, 0) <= 0 OR COALESCE((v_res#>>'{at_0,point_says_left}')::numeric, 0) <= 0 OR COALESCE((v_res#>>'{at_0,board_says_left}')::numeric, 0) <= 0
     -- a run of the real depot: as at 0
     OR v_res#>>'{real,first_reading_after_min}' IS DISTINCT FROM '0.00' OR v_res#>'{real,planned_min}' IS DISTINCT FROM v_res#>'{at_0,planned_min}' OR v_res#>'{real,kwh_after_1}' IS DISTINCT FROM v_res#>'{at_0,kwh_after_1}' OR COALESCE(abs((v_res#>>'{real,reading_off_1}')::numeric), 99) > 0.1
     OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin') AND p.proname <> 'ottoq_connect_min' AND p.prosrc LIKE '%''charge_starts_after_min''%')   -- one place reads the number
     OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin') AND (p.prosrc LIKE '%p_clock - ses.started_at%' OR p.prosrc LIKE '%p_clock - v_sess.started_at%' OR p.prosrc LIKE '%- os.started_at)) / 60 AS elapsed_min%')) THEN
    RAISE EXCEPTION '0902 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0902 V3: the self-test left something behind'; END IF;
  INSERT INTO _0902_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0902_power_flows_when_the_car_is_connected', false, false,
  '0902: a charge gives power when the car has driven in and is connected, behind the number charge_starts_after_min, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0902_selftest LIMIT 1), 'no result'), now());
COMMIT;

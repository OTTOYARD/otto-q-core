-- What 0899-0907 need beyond step1_live_engine.sql, in tests/test_step1_drafts_sql.py. Written by a program from the engine's catalog, 2027-01-02.
--   1. stand-ins of 4 more tables that the new functions read: the real columns, no triggers, no rules, enums and map types as text
--   2. the live texts of the functions that the nine files change and the 28 before them do not
-- The texts are proved by the files themselves: each checks the md5 of every body before it changes it.
SET check_function_bodies = off;

CREATE TABLE public.ocpp_sessions (
  id uuid,
  depot_id uuid,
  stall_id uuid,
  vehicle_id uuid,
  schedule_task_id uuid,
  charge_point_id text,
  transaction_id text,
  evse_id integer,
  connector_id integer,
  status text,
  started_at timestamp with time zone,
  ended_at timestamp with time zone,
  soc_start integer,
  soc_end integer,
  energy_delivered_kwh numeric(10,3) DEFAULT 0,
  peak_power_kw numeric(8,2) DEFAULT 0,
  avg_power_kw numeric(8,2) DEFAULT 0,
  connector_temp_c_max numeric(5,1),
  connector_temp_c_final numeric(5,1),
  ambient_temp_c numeric(5,1),
  stopped_reason text,
  id_token text,
  meter_values_count integer DEFAULT 0,
  last_meter_value jsonb,
  charging_profile_applied boolean DEFAULT false,
  max_rate_limit_kw numeric(8,2),
  fault_count integer DEFAULT 0,
  last_fault_message text,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  sim_run_id uuid,
  PRIMARY KEY (id)
);
CREATE TABLE public.fleet_operators (
  id uuid,
  name text,
  company text,
  slug text,
  contact_name text,
  contact_email text,
  contact_phone text,
  contract_tier text DEFAULT 'standard'::text,
  priority text,
  monthly_rate_per_vehicle numeric(10,2),
  default_target_soc integer DEFAULT 90,
  default_service_sequence jsonb DEFAULT '["charging", "cleaning", "staging"]'::jsonb,
  webhook_url text,
  api_key_hash text,
  fleet_api_config jsonb DEFAULT '{}'::jsonb,
  notification_preferences jsonb DEFAULT '{"daily_report": ["email"], "service_start": ["in_app", "webhook"], "vehicle_ready": ["in_app", "webhook"], "weekly_report": ["email"], "monthly_report": ["email"], "exception_raised": ["in_app", "webhook", "sms"], "service_complete": ["in_app", "webhook"]}'::jsonb,
  is_active boolean DEFAULT true,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  auth_user_id uuid,
  progression_acceptance_mode text DEFAULT 'oem_webhook_final_only'::text,
  oem_acceptance_timeout_seconds integer DEFAULT 180,
  oem_acceptance_on_timeout text DEFAULT 'auto_accept'::text,
  oem_flag_inbound_secret text,
  PRIMARY KEY (id)
);
CREATE TABLE public.ottoq_sim_scenarios (
  scenario_id uuid DEFAULT gen_random_uuid(),
  scenario_code text,
  title text,
  description text,
  default_duration_hours numeric DEFAULT 24,
  default_time_scale numeric DEFAULT 60,
  default_tick_seconds integer DEFAULT 60,
  default_random_seed bigint DEFAULT 42,
  default_depot_id uuid,
  weather_overrides jsonb DEFAULT '{}'::jsonb,
  fleet_overrides jsonb DEFAULT '{}'::jsonb,
  charger_overrides jsonb DEFAULT '{}'::jsonb,
  grid_overrides jsonb DEFAULT '{}'::jsonb,
  fault_injection jsonb DEFAULT '{}'::jsonb,
  status text DEFAULT 'available'::text,
  introduced_in text,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (scenario_id)
);
CREATE TABLE public.ottoq_vehicle_itineraries (
  itinerary_id uuid DEFAULT gen_random_uuid(),
  sim_run_id uuid,
  depot_id uuid,
  vehicle_id uuid,
  created_by text DEFAULT 'decide_tick'::text,
  status text DEFAULT 'active'::text,
  sim_created_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now(),
  visit_id uuid,
  PRIMARY KEY (itinerary_id)
);

CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_fraction(p_hour integer, p_peak numeric DEFAULT 0.90)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak,0.90),
    COALESCE(p_peak,0.90) * (CASE (((p_hour % 24)+24)%24)
      WHEN 0 THEN 0.03 WHEN 1 THEN 0.015 WHEN 2 THEN 0.008 WHEN 3 THEN 0.005 WHEN 4 THEN 0.06
      WHEN 5 THEN 0.28 WHEN 6 THEN 0.48 WHEN 7 THEN 0.72 WHEN 8 THEN 0.88 WHEN 9 THEN 0.95
      WHEN 10 THEN 0.96 WHEN 11 THEN 0.95 WHEN 12 THEN 0.93 WHEN 13 THEN 0.93 WHEN 14 THEN 0.94
      WHEN 15 THEN 0.96 WHEN 16 THEN 1.00 WHEN 17 THEN 1.00 WHEN 18 THEN 1.00 WHEN 19 THEN 0.94
      WHEN 20 THEN 0.82 WHEN 21 THEN 0.66 WHEN 22 THEN 0.30 WHEN 23 THEN 0.12 ELSE 0.6 END)));
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_seeded_random(p_seed bigint, p_salt text)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_hash BIGINT;
BEGIN
  -- Combine seed + salt into a deterministic hash, normalize to [0,1)
  v_hash := abs(hashtextextended(p_seed::text || ':' || p_salt, p_seed));
  RETURN (v_hash % 1000000)::NUMERIC / 1000000.0;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_sim_compute_charge_rate(p_soc_pct numeric, p_battery_temp_c numeric, p_ambient_temp_c numeric, p_charger_max_kw numeric, p_vehicle_max_kw numeric, p_battery_capacity_kwh numeric, p_battery_soh_pct numeric DEFAULT 100, p_noise_seed bigint DEFAULT 0, p_noise_salt text DEFAULT NULL::text)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_base_rate      NUMERIC;
  v_is_dcfc        BOOLEAN;
  v_curve_factor   NUMERIC := 1.0;
  v_thermal_factor NUMERIC := 1.0;
  v_soh_factor     NUMERIC;
  v_noise_factor   NUMERIC;
  v_accept         NUMERIC[];
  v_soc            NUMERIC;
  v_i              INT;
BEGIN
  v_base_rate := LEAST(p_charger_max_kw, p_vehicle_max_kw);
  IF v_base_rate <= 0 THEN RETURN 0; END IF;
  v_is_dcfc := p_charger_max_kw > 22;

  IF v_is_dcfc AND p_battery_capacity_kwh > 0 THEN
    -- 0573: what the battery accepts, in kW per usable kWh, at 0, 5, ..., 100% charge, capped by the car's and the
    -- charger's maxima. Sources and fits: docs/research/direct/2026-09-30-lane-a-service-time-calibration.md.
    v_accept := CASE
      -- Tesla Model Y Long Range (250 kW, 75 kWh usable): its own measured curve (Fastned, figshare
      -- doi:10.6084/m9.figshare.30570653.v1) to 90%, then the median tail of the 20 curves measured to 98%+
      WHEN p_vehicle_max_kw = 250 AND p_battery_capacity_kwh = 75 THEN
        ARRAY[3.062, 3.062, 2.934, 2.607, 2.428, 2.315, 2.191, 1.953, 1.758, 1.570, 1.404,
              1.244, 1.112, 1.042, 0.971, 0.878, 0.647, 0.593, 0.461, 0.375, 0.219]::numeric[]
      -- Jaguar I-PACE (104 kW, 84.7 kWh usable): its maximum to 50%, then fitted so 10-80% takes EV Database's
      -- published 45 minutes, then the median tail
      WHEN p_vehicle_max_kw = 104 AND p_battery_capacity_kwh = 84.7 THEN
        ARRAY[3.000, 3.000, 3.000, 3.000, 3.000, 3.000, 3.000, 3.000, 3.000, 3.000, 3.000,
              1.079, 0.929, 0.780, 0.631, 0.481, 0.332, 0.309, 0.278, 0.219, 0.103]::numeric[]
      -- every other battery: the median over the dataset's 99 measured curves
      ELSE
        ARRAY[1.906, 1.949, 1.992, 1.991, 1.945, 1.948, 1.855, 1.679, 1.653, 1.581, 1.543,
              1.367, 1.229, 1.121, 1.013, 0.950, 0.790, 0.702, 0.608, 0.484, 0.312]::numeric[]
    END;
    v_soc := LEAST(100, GREATEST(0, COALESCE(p_soc_pct, 100)));
    v_i := LEAST(19, floor(v_soc / 5)::int);
    v_curve_factor := LEAST(1.0, p_battery_capacity_kwh
                                 * (v_accept[v_i + 1] + (v_accept[v_i + 2] - v_accept[v_i + 1]) * (v_soc - 5 * v_i) / 5)
                                 / v_base_rate);
  ELSIF v_is_dcfc THEN
    -- no battery size given: the shape used before 0573
    IF p_soc_pct < 20 THEN
      v_curve_factor := 0.85 + (p_soc_pct / 20.0) * 0.15;
    ELSIF p_soc_pct <= 80 THEN
      v_curve_factor := 1.0 - ((p_soc_pct - 20.0) / 60.0) * 0.78;
    ELSE
      v_curve_factor := GREATEST(0.08, 0.22 - ((p_soc_pct - 80.0) / 20.0) * 0.14);
    END IF;
  ELSE
    -- L2/AC: onboard-charger limited, flat with ~88% AC->DC efficiency;
    -- taper only near full.
    v_curve_factor := CASE WHEN p_soc_pct > 95 THEN 0.88 * 0.5 ELSE 0.88 END;
  END IF;

  -- thermal derate: INL-calibrated cold behavior; heat derate unchanged
  IF p_battery_temp_c > 35 THEN
    v_thermal_factor := GREATEST(0.30, 1.0 - (p_battery_temp_c - 35) * 0.020);
  ELSIF p_battery_temp_c < 0 THEN
    v_thermal_factor := GREATEST(0.20, 0.35 + p_battery_temp_c * 0.010);  -- <=0C: 0.35 and falling
  ELSIF p_battery_temp_c < 10 THEN
    v_thermal_factor := 0.65;                                             -- 0-10C: x0.65 (INL)
  ELSIF p_battery_temp_c < 15 THEN
    v_thermal_factor := 0.65 + (p_battery_temp_c - 10) * 0.07;            -- blend 10->15C
  END IF;

  v_soh_factor := 0.70 + (p_battery_soh_pct / 100.0) * 0.30;
  v_noise_factor := 0.97 + ottoq_sim_seeded_random(
    p_noise_seed, COALESCE(p_noise_salt, '') || ':' || p_soc_pct::text) * 0.06;

  RETURN ROUND((v_base_rate * v_curve_factor * v_thermal_factor * v_soh_factor * v_noise_factor)::NUMERIC, 3);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_try_world_lock(p_attempts integer DEFAULT 20, p_sleep_s numeric DEFAULT 0.5)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
/* 0440: the recertification lock (the one that keeps a dial pair and a determinism pair out of each other's world),
   tried up to p_attempts times, p_sleep_s apart. Job 746 holds it for about 0.12 s at the top of every minute even
   when there is nothing to certify (0.235 s at most, measured 2026-09-23), and pg_cron starts every job due in a
   minute together, so a single try from another cron job loses on every shared minute. A pair in progress holds it
   for minutes; this still returns false then. Transaction-scoped, exactly like the try it replaces. */
DECLARE v_i int := 0;
BEGIN
  LOOP
    IF pg_try_advisory_xact_lock(hashtext('ottoq_recert_runner')::bigint) THEN RETURN true; END IF;
    v_i := v_i + 1;
    EXIT WHEN v_i >= GREATEST(1, p_attempts);
    PERFORM pg_sleep(GREATEST(0, p_sleep_s));
  END LOOP;
  RETURN false;
END
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_now(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'ottoq', 'twin', 'extensions'
AS $function$
  -- 0434. The dispatcher's deploy target, verbatim: FLOOR(autonomous fleet at the depot x the hour-of-day
  -- fraction at the resolved peak x the scenario's dispatch_rate_multiplier).
  SELECT FLOOR(
           (SELECT count(*) FROM public.vehicles v WHERE v.category = 'autonomous' AND v.home_depot_id = p_depot_id)
         * public.ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int,
                                               public.ottoq_deploy_peak_fraction(p_sim_run_id))
         * COALESCE((SELECT (s.fleet_overrides->>'dispatch_rate_multiplier')::numeric
                       FROM public.ottoq_sim_scenarios s
                      WHERE s.scenario_code = COALESCE((SELECT r.scenario_code FROM public.ottoq_sim_runs r
                                                         WHERE r.sim_run_id = p_sim_run_id), 'normal_day')
                      LIMIT 1), 1.0))::integer;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_sim_run_scenario(p_scenario_code text, p_seed bigint DEFAULT NULL::bigint, p_run_by text DEFAULT 'system_scheduler'::text, p_start_clock timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_scenario   ottoq_sim_scenarios%ROWTYPE;
  v_sim_run_id UUID := gen_random_uuid();
  v_seed       BIGINT;
  v_start      TIMESTAMPTZ;
  v_end        TIMESTAMPTZ;
  v_start_hour INT;
  v_prime_frac NUMERIC;
BEGIN
  SELECT * INTO v_scenario FROM ottoq_sim_scenarios
   WHERE scenario_code = p_scenario_code AND status = 'available';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'scenario % not found or not available', p_scenario_code;
  END IF;

  --: 0297 / G107. THE CALLER MAY NOW NAME THE CLOCK, AND IF IT DOES, EVERYTHING
  --: BELOW IS BUILT AGAINST THAT ONE CLOCK. Before this parameter existed,
  --: ottoq_start_demo_run let this function pick 08:00 Central, primed 45 of 87
  --: dispatch rows against it, and THEN rewrote sim_clock_start to a seed-derived
  --: minute of the UTC day -- 7h25m away for seed 100020 -- leaving the world
  --: anchored to a clock the tick path never visits. Measured consequence: 32 rows
  --: stored actual_duration_min between -388 and -440 minutes, and KPI 1 credited
  --: them zero. p_start_clock is how the demo wrapper owns its own randomised start
  --: BEFORE the world exists instead of after. Every other caller passes NULL and
  --: gets byte-for-byte the previous behaviour.
  v_start := COALESCE(p_start_clock,
    CASE WHEN p_run_by = 'operator_demo'
      THEN ((date_trunc('day', now() AT TIME ZONE 'America/Chicago') + interval '8 hours') AT TIME ZONE 'America/Chicago')
      ELSE NOW() END);
  v_start_hour := EXTRACT(HOUR FROM (v_start AT TIME ZONE 'America/Chicago'))::int;

  v_seed := COALESCE(p_seed, abs(hashtextextended(gen_random_uuid()::text, 42)));
  v_end  := v_start + (v_scenario.default_duration_hours || ' hours')::interval;

  INSERT INTO ottoq_scenarios (
    scenario_id, scenario_code, category, title, description,
    depot_id, sim_duration_minutes, default_time_scale, tick_interval_seconds,
    initial_conditions, arrival_profile, timeline, random_seed, status,
    introduced_in, created_at, updated_at
  ) VALUES (
    v_scenario.scenario_id, v_scenario.scenario_code,
    CASE
      WHEN p_scenario_code = 'normal_day' THEN 'normal_operations'
      WHEN p_scenario_code IN ('heat_wave','winter_storm','solar_underperformance_partly_cloudy',
                               'aggressive_fleet_turnover') THEN 'stress_test'
      WHEN p_scenario_code IN ('dr_event_cascade','charger_outage_morning_rush',
                               'grid_brownout_at_peak') THEN 'edge_case'
      ELSE 'demo' END,
    v_scenario.title, COALESCE(v_scenario.description, v_scenario.title),
    v_scenario.default_depot_id,
    (v_scenario.default_duration_hours * 60)::int,
    v_scenario.default_time_scale,
    v_scenario.default_tick_seconds,
    jsonb_build_object('weather_overrides', v_scenario.weather_overrides,
                       'fleet_overrides',   v_scenario.fleet_overrides),
    jsonb_build_object('shape', 'nyc_tlc_hourly_arrival_rate'),
    jsonb_build_object('grid_overrides',    v_scenario.grid_overrides,
                       'charger_overrides', v_scenario.charger_overrides,
                       'fault_injection',   v_scenario.fault_injection),
    v_seed, 'active', '20260619_twin_a6', NOW(), NOW()
  )
  ON CONFLICT (scenario_id) DO NOTHING;

  -- 0524 (G249): A START IS A STOP AND A START, NEVER A RELABEL. This was a bare UPDATE to 'completed': no
  -- release, no archive, and the old run's charges, tethers, pointers and dispatches left for the seed to trip over
  -- (db/checks/0392 §3). A live run at the depot -- running or paused, since the seed rewrites the world under both --
  -- now goes through the operator's stop door, as the cockpit's Stop and the governor take it. That door pins the run
  -- it tears down (ottoq.sim_run_id) and an 8-second lock timeout for the rest of the transaction; the new run is
  -- neither, so both are put back once the old runs are down.
  DECLARE
    v_live      uuid;
    v_stopped   int  := 0;
    v_lock_prev text := current_setting('lock_timeout');
  BEGIN
    FOR v_live IN
      SELECT r.sim_run_id FROM ottoq_sim_runs r
       WHERE r.depot_id = v_scenario.default_depot_id AND r.status IN ('running','paused')
       ORDER BY r.started_at, r.sim_run_id
    LOOP
      PERFORM public.ottoq_sim_stop_and_reset(v_live, 'superseded by ' || p_scenario_code);
      UPDATE ottoq_sim_runs SET notes = COALESCE(notes,'') || ' | superseded by ' || p_scenario_code
       WHERE sim_run_id = v_live;
      v_stopped := v_stopped + 1;
    END LOOP;
    IF v_stopped > 0 THEN
      PERFORM set_config('ottoq.sim_run_id', '', true);
      PERFORM set_config('lock_timeout', v_lock_prev, true);
    END IF;
  END;

  -- 0023: OWNERLESS needs only. A run's own open needs are closed by the run's
  -- OWN terminal transition (trigger ottoq_sim_runs_close_needs), including the
  -- run this call is superseding one statement above and the run the start button
  -- aborted before calling here. What no run transition can ever reach is a need
  -- with no sim_run_id at all -- that, and only that, is cleared here. A finished
  -- run's ledger is read-only.
  UPDATE ottoq_visit_needs vn SET status = 'superseded'
    FROM vehicles v
   WHERE vn.vehicle_id = v.id AND v.home_depot_id = v_scenario.default_depot_id
     AND vn.sim_run_id IS NULL
     AND vn.status IN ('open','in_progress');

  INSERT INTO ottoq_sim_runs (
    sim_run_id, scenario_id, scenario_code, status,
    sim_clock_start, sim_clock_current, sim_clock_end,
    started_at, last_tick_at, next_tick_due_at,
    depot_id, random_seed, time_scale, tick_interval_seconds,
    run_by, notes
  ) VALUES (
    v_sim_run_id, v_scenario.scenario_id, v_scenario.scenario_code, 'running',
    v_start, v_start, v_end, NOW(), NOW(), NOW(),
    v_scenario.default_depot_id, v_seed,
    v_scenario.default_time_scale, v_scenario.default_tick_seconds,
    p_run_by, 'Started via ottoq_sim_run_scenario(' || p_scenario_code || ')'
  );

  BEGIN
    -- 0531 (G256): dealt on the run's own start clock. It was now(): every reader of last_state_change takes a dwell
    -- as the SIM clock minus it, and a car dealt at the wall clock began its state in the sim's future.
    PERFORM twin.ottoq_sim_seed_fleet(v_scenario.default_depot_id, v_seed, v_start_hour, v_start);
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload,'{}'::jsonb)
                   || jsonb_build_object('seed_fleet', jsonb_build_object('ok', true))
     WHERE sim_run_id = v_sim_run_id;
  EXCEPTION WHEN OTHERS THEN
    -- 0524 (G249): a run the seed could not deal is not the scenario's day; it is whatever the depot held last. This
    -- wrote {"ok": false} into the payload and started the run anyway, and 929e323c ran five sim-hours on the
    -- previous run's cars (db/checks/0392). The start now fails and rolls back whole, the supersede above included,
    -- and says why. Unlike the agentic arm below, a run that could not be seeded is not a valid run.
    RAISE EXCEPTION 'fleet seed failed at depot %, so no run was started: %', v_scenario.default_depot_id, SQLERRM
      USING HINT = 'db/checks/0392 (G249)';
  END;

  -- CARD-2: the DRAW PHASE — every world + per-vehicle variable dealt before tick 1
  BEGIN
    PERFORM ottoq_run_boot_draw(v_sim_run_id);
  EXCEPTION WHEN OTHERS THEN
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload,'{}'::jsonb)
                   || jsonb_build_object('boot_draw', jsonb_build_object('ok', false, 'error', SQLERRM))
     WHERE sim_run_id = v_sim_run_id;
    BEGIN
      PERFORM ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'run_boot_draw',
        p_event_type := 'twin.boot_draw_failed', p_entity_type := 'system',
        p_payload := jsonb_build_object('sim_run_id', v_sim_run_id, 'error', SQLERRM),
        p_severity := 'warning', p_ingest_source := 'twin', p_data_source := 'twin',
        p_sim_run_id := v_sim_run_id);
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END;

  BEGIN
    PERFORM ottoq_variability_instantiate(v_sim_run_id, p_scenario_code);
  EXCEPTION WHEN undefined_function THEN NULL;
  END;

  -- (A) SCENARIO FLEET OVERRIDES -- on the LOAD path, not in a wrapper. Runs AFTER
  --     ottoq_run_boot_draw (which unconditionally rewrites pm_interval_km /
  --     calib_interval_h) and BEFORE prime, so the wear phase offsets see the final
  --     intervals. Receipt, never silence: a failure here is recorded on the run.
  BEGIN
    PERFORM ottoq_scenario_apply_fleet_overrides(v_sim_run_id);
  EXCEPTION WHEN OTHERS THEN
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload,'{}'::jsonb)
                   || jsonb_build_object('scenario_overrides', jsonb_build_object('ok', false, 'error', SQLERRM))
     WHERE sim_run_id = v_sim_run_id;
    RAISE WARNING 'scenario fleet overrides: %', SQLERRM;
  END;

  BEGIN
    IF NOT EXISTS (SELECT 1 FROM depots d
                    WHERE d.id = v_scenario.default_depot_id AND d.slug LIKE 'benchmark%') THEN
      DECLARE v_primed INTEGER; v_pool INTEGER; v_states JSONB;
      BEGIN
        SELECT COUNT(*) INTO v_pool FROM vehicles v
         WHERE v.home_depot_id = v_scenario.default_depot_id AND v.category = 'autonomous'
           AND v.current_soc >= 80
           AND v.current_state IN ('staged_for_departure','en_route_to_deployment','offline');
        SELECT jsonb_object_agg(s, n) INTO v_states
          FROM (SELECT current_state::text AS s, COUNT(*) AS n FROM vehicles
                 WHERE home_depot_id = v_scenario.default_depot_id AND category = 'autonomous'
                 GROUP BY 1) t;
        -- (B) prime at the SCENARIO's hour-shaped deployed target
        v_prime_frac := ottoq_deploy_target_fraction(
                          v_start_hour,
                          COALESCE((v_scenario.fleet_overrides->>'target_deployed_fraction')::numeric, 0.92));
        v_primed := ottoq_sim_prime_deployment(v_sim_run_id, v_start, v_prime_frac);
        UPDATE ottoq_sim_runs
           SET payload = COALESCE(payload,'{}'::jsonb)
                       || jsonb_build_object('boot_prime', jsonb_build_object(
                            'ok', true, 'primed', v_primed, 'candidate_pool', v_pool,
                            'prime_fraction', v_prime_frac, 'start_hour_cst', v_start_hour,
                            'state_histogram', v_states))
         WHERE sim_run_id = v_sim_run_id;
      END;
    ELSE
      UPDATE ottoq_sim_runs
         SET payload = COALESCE(payload,'{}'::jsonb)
                     || jsonb_build_object('boot_prime', jsonb_build_object('ok', true, 'skipped', 'benchmark_depot'))
       WHERE sim_run_id = v_sim_run_id;
    END IF;
  EXCEPTION WHEN OTHERS THEN
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload,'{}'::jsonb)
                   || jsonb_build_object('boot_prime', jsonb_build_object('ok', false, 'error', SQLERRM))
     WHERE sim_run_id = v_sim_run_id;
  END;

  IF v_scenario.grid_overrides ? 'force_bess_starting_soc_pct' THEN
    UPDATE ottoq_bess_units
       SET current_soc_pct = (v_scenario.grid_overrides->>'force_bess_starting_soc_pct')::numeric,
           current_soc_kwh = capacity_kwh
                          * ((v_scenario.grid_overrides->>'force_bess_starting_soc_pct')::numeric) / 100.0
     WHERE depot_id = v_scenario.default_depot_id;
  END IF;

  -- ═══ 0849: AN OPERATOR'S RUN OPENS ON A YARD ALREADY AT WORK, AND OTTO-Q DECIDES BEFORE THE FIRST FRAME ═══
  -- Chase, 2026-11-19: "Just make sure Otto-q begins solving and orchestrating immediately as soon as the world
  -- variables are selected and the twin rendering loads."
  -- (1) Live playback from the first instant. Both demo doors set it right after this returns; a tick taken before
  --     they do would otherwise be a fixed-mode tick (tick_interval_seconds x time_scale, 30 sim-minutes on busy_day),
  --     and with metronome_idle_poll on one can come within a second.
  -- (2) Behind boot_mid_shift: OTTO-Q's first decision at the start clock, then the twin carries it out at once with
  --     the work already under way (public.ottoq_boot_mid_shift). Before the arm below, so the first decision holds no
  --     car for a proposer. A failure leaves the run as it started before 0849, with the reason on the row.
  IF COALESCE(p_run_by, '') = 'operator_demo' THEN
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload, '{}'::jsonb)
                   || jsonb_build_object('playback_mode', COALESCE(payload->>'playback_mode', 'live'),
                                         'speed_x', COALESCE((payload->>'speed_x')::numeric, 1.0))
     WHERE sim_run_id = v_sim_run_id;
    IF COALESCE(ottoq_policy_get(v_sim_run_id, 'boot_mid_shift', 0), 0) >= 1 THEN
      BEGIN
        PERFORM public.ottoq_boot_mid_shift(v_sim_run_id);
      EXCEPTION WHEN OTHERS THEN
        UPDATE ottoq_sim_runs
           SET payload = COALESCE(payload, '{}'::jsonb)
                       || jsonb_build_object('boot_mid_shift', jsonb_build_object('ok', false, 'error', SQLERRM))
         WHERE sim_run_id = v_sim_run_id;
      END;
    END IF;
  END IF;

  -- 0323: ARM THE AGENTIC LAYER ON THE WAY IN. Across 1,147 runs nothing
  -- that started a run had ever done this, so every run booted with the
  -- proposer door shut and the UI could never show the agentic half
  -- working. Arming is part of STARTING now, at every door, so a run is
  -- armed because it was started and not because somebody remembered.
  --
  -- THE cert_harness TEST IS NOT OPTIONAL. Arming sets
  -- proposer_frame_facts=1, which changes what the decision frame carries
  -- (0265) -- the frame every canon was measured against. The arming
  -- routine refuses such a run by RAISING, so an unguarded call would
  -- abort the creation of every certification arm.
  IF COALESCE(p_run_by, '') <> 'cert_harness' THEN
    BEGIN
      PERFORM public.ottoq_agentic_arm(v_sim_run_id, 'auto:' || COALESCE(p_run_by, 'unknown'));
      UPDATE public.ottoq_sim_runs SET payload = COALESCE(payload, '{}'::jsonb)
             || jsonb_build_object('agentic_arm', jsonb_build_object('ok', true))
       WHERE sim_run_id = v_sim_run_id;
    EXCEPTION WHEN OTHERS THEN
      -- Receipt, never silence, and never a failed start: a run that could
      -- not be armed is still a valid run, and the reason is on the row.
      UPDATE public.ottoq_sim_runs SET payload = COALESCE(payload, '{}'::jsonb)
             || jsonb_build_object('agentic_arm',
                  jsonb_build_object('ok', false, 'error', SQLERRM))
       WHERE sim_run_id = v_sim_run_id;
    END;
  END IF;

  PERFORM ottoq_record_event(
    p_actor_type := 'system_scheduler', p_actor_id := 'twin_scenario_runner',
    p_event_type := 'twin.scenario_started', p_entity_type := 'system',
    p_payload := jsonb_build_object('sim_run_id', v_sim_run_id, 'scenario_code', p_scenario_code,
      'seed', v_seed, 'start_hour_cst', v_start_hour, 'duration_h', v_scenario.default_duration_hours),
    p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := v_sim_run_id);

  RETURN v_sim_run_id;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_compute_discharge_rate(p_speed_kmh numeric, p_ambient_temp_c numeric, p_battery_capacity_kwh numeric, p_active_fraction numeric, p_vehicle_class text DEFAULT NULL::text, p_noise_seed bigint DEFAULT 0, p_noise_salt text DEFAULT NULL::text)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_base_drive_kw    NUMERIC;
  v_hvac_kw          NUMERIC;
  v_accessory_kw     NUMERIC := 0.3;  -- AV compute + sensors always-on
  v_thermal_factor   NUMERIC := 1.0;
  v_noise_factor     NUMERIC;
BEGIN
  -- Base drive consumption — rough EPA-ish curve, scales with speed
  -- ~3 mi/kWh at city, ~3.5 at highway → 0.28-0.35 kWh/mi.
  -- Power = energy per distance × speed.
  --   At 30 km/h:  0.33 kWh/mi × 18.6 mi/h = 6.1 kW
  --   At 80 km/h:  0.29 kWh/mi × 49.7 mi/h = 14.4 kW
  --   At 110 km/h: 0.35 kWh/mi × 68.4 mi/h = 23.9 kW
  v_base_drive_kw := 0.28 * (p_speed_kmh / 1.609) + 0.0002 * power(p_speed_kmh, 2);

  -- HVAC load — peaks at temperature extremes
  v_hvac_kw := GREATEST(0,
    0.5 + 0.15 * GREATEST(0, abs(COALESCE(p_ambient_temp_c, 22) - 22) - 5)
  );
  -- Cap HVAC at ~5 kW
  v_hvac_kw := LEAST(v_hvac_kw, 5);

  -- Battery efficiency drops at temperature extremes (cold ohmic losses)
  IF p_ambient_temp_c < 5 THEN
    v_thermal_factor := 1.0 + (5 - p_ambient_temp_c) * 0.02;  -- up to +50% in deep cold
  ELSIF p_ambient_temp_c > 35 THEN
    v_thermal_factor := 1.0 + (p_ambient_temp_c - 35) * 0.015;
  END IF;

  -- Random noise per reading
  v_noise_factor := 0.92 + ottoq_sim_seeded_random(p_noise_seed,
    COALESCE(p_noise_salt, 'discharge:' || p_speed_kmh::text)) * 0.16;

  -- Weighted by active fraction
  RETURN ROUND(
    ((v_base_drive_kw * p_active_fraction + v_hvac_kw + v_accessory_kw)
       * v_thermal_factor * v_noise_factor)::NUMERIC,
    3
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_trip_geometry(p_vehicle_id uuid, p_sim_run_id uuid, p_sim_clock timestamp with time zone)
 RETURNS TABLE(bearing_deg numeric, radius_km numeric, progress numeric, distance_km numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_disp record; v_seed bigint; v_elapsed numeric; v_miles numeric; v_raw numeric;
  c_trips_per_day CONSTANT numeric := 4.00;
  c_km_per_mile   CONSTANT numeric := 1.609;
  c_open_floor_km CONSTANT numeric := 1.0;
BEGIN
  -- 0319: the dispatch PRIMARY KEY is deliberately not selected. Its column
  -- default is gen_random_uuid(), so it differs between two arms of one seed --
  -- unusable in a salt AND unusable as an ORDER BY tiebreak. A2 asserts the
  -- column name appears nowhere in this body, which is why it is not named here.
  SELECT d.dispatched_at, d.planned_duration_min INTO v_disp
    FROM public.ottoq_vehicle_dispatches d
   WHERE d.vehicle_id = p_vehicle_id
     AND d.sim_run_id = p_sim_run_id
     AND d.status IN ('active','returning')
     AND d.dispatched_at IS NOT NULL
   ORDER BY d.dispatched_at DESC, d.planned_duration_min DESC   -- both deterministic
   LIMIT 1;
  IF v_disp.dispatched_at IS NULL OR COALESCE(v_disp.planned_duration_min,0) <= 0 THEN RETURN; END IF;

  SELECT r.random_seed INTO v_seed FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
  IF v_seed IS NULL THEN RETURN; END IF;

  -- 0319: salted on (vehicle, dispatched_at) -- a shared world object plus a
  -- deterministic sim timestamp. Both are identical across arms.
  bearing_deg := round((twin.ottoq_sim_seeded_random(
                          v_seed, 'trip_bearing:'||p_vehicle_id::text||':'||v_disp.dispatched_at::text) * 360.0)::numeric, 3);

  v_miles := public.ottoq_sample_calibrated(
               'daily_miles_driven', 'global', v_seed,
               'trip_radius:'||p_vehicle_id::text||':'||v_disp.dispatched_at::text);
  radius_km := round((COALESCE(v_miles, 122.07) * c_km_per_mile / (2.0 * c_trips_per_day))::numeric, 3);

  v_elapsed := EXTRACT(EPOCH FROM (p_sim_clock - v_disp.dispatched_at))/60.0;
  progress  := round(LEAST(1.0, GREATEST(0.0, v_elapsed / v_disp.planned_duration_min))::numeric, 6);

  v_raw := radius_km * (1.0 - abs(2.0*progress - 1.0));
  distance_km := round(GREATEST(v_raw, c_open_floor_km)::numeric, 3);
  RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_computed_eta_minutes(p_vehicle_id uuid, p_depot_id uuid, p_sim_run_id uuid, p_sim_clock timestamp with time zone)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE v_g record; v_speed numeric; v_eta numeric;
BEGIN
  SELECT * INTO v_g FROM public.ottoq_trip_geometry(p_vehicle_id, p_sim_run_id, p_sim_clock);
  IF v_g.distance_km IS NULL THEN RETURN NULL; END IF;

  -- Since 0315 the radius no longer derives from this quantity, so it does not
  -- cancel: a slow vehicle at a given distance now reports a longer ETA.
  SELECT COALESCE(avg(tp.speed_kmh), 35.2) INTO v_speed
    FROM public.ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id AND tp.sim_run_id = p_sim_run_id
     AND tp.sim_clock_at <= p_sim_clock AND tp.speed_kmh > 0;
  v_speed := GREATEST(COALESCE(v_speed, 35.2), 5.0) * public.ottoq_congestion_factor(p_sim_clock);

  v_eta := v_g.distance_km / v_speed * 60.0;
  RETURN round(LEAST(240.0, GREATEST(1.0, v_eta))::numeric, 1);
END;
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_plan_dispatch_tick(p_phase text, p_sim_run_id uuid, p_depot_id uuid, p_sim_clock_now timestamp with time zone, p_hour integer DEFAULT NULL::integer, p_seed bigint DEFAULT 0, p_to_dispatch integer DEFAULT 0, p_to_recall integer DEFAULT 0, p_holdout_pct integer DEFAULT 1, p_win_start integer DEFAULT 22, p_win_end integer DEFAULT 3, p_tick_minutes_actual numeric DEFAULT 30, p_vehicles jsonb DEFAULT '[]'::jsonb, p_forced boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_release_cap int; v_forced boolean;
  v_release jsonb := '[]'::jsonb; v_hold jsonb := '[]'::jsonb; v_secured jsonb := '[]'::jsonb;
  v_released int := 0; v_valved int := 0;
  v_vehicle RECORD; v_rc RECORD;
  v_free_intake int; v_cap int; v_book jsonb; v_eta numeric;
BEGIN
  IF p_phase = 'deploy_plan' THEN
    -- ═════ 2026-08-11: THE RELEASE CAP IS A RATE, SO IT SCALES WITH THE TICK ═════
    -- The recall cap below is already tick-length aware; this one was a flat count,
    -- so a tick covering more depot time got the same 6 releases. It now uses the
    -- same 30-minute anchor and the same CEIL as the recall cap.
    --
    -- WHY GREATEST(cap, scaled) AND NOT THE RECALL CAP'S GREATEST(1, scaled):
    -- measured on this build, a live-playback tick is 0.1241 sim-min at 1x and
    -- 0.4016 sim-min at 8x (ottoq_tick_clock_log.sim_advance_s = 7.445 s and
    -- 24.097 s over 160- and 49-tick matched windows, seed 424242). At those tick
    -- lengths CEIL(6 * tick / 30) = 1, so the literal recall idiom would have cut
    -- this cap from 6 to 1 at EVERY live speed -- a 6x tightening, the opposite of
    -- the intent. Flooring at the knob's own value keeps live playback byte-for-byte
    -- identical to the pre-image and lets the budget grow only when a tick really
    -- does cover more than 30 sim-minutes. Total function: COALESCE'd, never NULL.
    v_release_cap := GREATEST(
                       ottoq_policy_get(p_sim_run_id,'deploy_release_per_tick_cap', 6)::int,
                       CEIL(ottoq_policy_get(p_sim_run_id,'deploy_release_per_tick_cap', 6)
                            * COALESCE(p_tick_minutes_actual, 30) / 30.0)::int);
    v_forced      := ottoq_policy_get(p_sim_run_id,'rush_valve_forced', 0) > 0;
    IF v_forced THEN v_release_cap := GREATEST(1, v_release_cap / 2); END IF;

    IF COALESCE(p_to_dispatch, 0) > 0 THEN
      FOR v_vehicle IN
        SELECT v.id FROM vehicles v
         WHERE v.category = 'autonomous' AND v.home_depot_id = p_depot_id AND v.current_soc >= 80
           AND ( v.current_state = 'en_route_to_deployment'
              OR v.current_state = 'staged_for_departure'
              OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step','ready') IN ('ready'))
              OR (v.current_state = 'offline'))
           AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_dispatches d
              WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning'))
           AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn
              WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id AND vn.status IN ('open','in_progress')
                AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                             WHERE COALESCE((a->>'must_do')::boolean, false) = true AND a->>'svc' <> 'readiness_check'
                               AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled')))
           -- 0431: THE READINESS CHECK IS NOT OPTIONAL ON THE WAY OUT. The clause above
           -- exempts readiness_check because the check happens IN staged_for_departure -- but the step
           -- that performs it (twin.ottoq_sim_advance_visit_atoms) runs FIRST in the tick and this plan
           -- runs LAST, so a vehicle staged during this tick could leave before the check ever saw it:
           -- 24.5% and 25.8% of post-visit departures on two busy_day runs (db/checks/0351). Hold a
           -- staged vehicle until its check is done; it completes at the start of the next tick. The
           -- predicate mirrors that step's own selection (pending, open/in_progress visit, this depot,
           -- 0124 run idiom), so the hold can never strand a vehicle.
           -- Off-switch: dispatch_holds_for_readiness_check (default 1).
           AND NOT ((v.current_state = 'staged_for_departure'
                 -- 0437: the second door, by the candidate clause's own predicate (G170)
                 OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step','ready') IN ('ready')))
                AND (SELECT public.ottoq_policy_get(p_sim_run_id, 'dispatch_holds_for_readiness_check', 1)) >= 1
                AND EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                             WHERE vn.vehicle_id = v.id AND vn.depot_id = p_depot_id
                               AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                 = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                               AND vn.status IN ('open','in_progress')
                               AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                            WHERE a->>'svc' = 'readiness_check'
                                              AND COALESCE(a->>'status','pending') = 'pending')))
           -- ═══════════ 0019: ALWAYS HOLD, EXTENDED TO THE RIDER FLAG ═══════════
           -- The clause above holds a vehicle that owes a must_do atom on an OPEN
           -- visit. A rider flag that has come due is known work too, but it is not
           -- an atom yet -- the atom is only written when a visit is generated. So
           -- this is the SAME rule applied one step earlier, not a second gate.
           -- public.ottoq_rider_flag_due is STABLE, NULL-safe and never raises, so
           -- it can only ever remove a candidate, never abort the plan.
           AND NOT public.ottoq_rider_flag_due(v.id, p_sim_run_id, p_sim_clock_now)
           -- ═══════════ 0011-TETHER: THE REDEPLOYMENT DOOR ═══════════
           -- A DCFC stall is robot-served, and StopTransaction is not the unplug. For the
           -- ~11.5 s the arm needs to demate, the car is physically attached to the
           -- charger and cannot be dispatched anywhere. Same shape and same failure
           -- direction as the rider-flag clause above: ottoq_vehicle_is_tethered is
           -- STABLE, NULL-safe and never raises, so it can only ever remove a candidate,
           -- never abort the plan. It fails OPEN (returns "not tethered" on internal
           -- error) on purpose -- a tether is a ~12 second window, but a fail-closed bug
           -- here would find no dispatch candidates and silently freeze the depot.
           AND NOT public.ottoq_vehicle_is_tethered(v.id, p_sim_clock_now)
           -- 0543 (CLAUDE.md rule 9): a car leaves only with nothing it needs left, its charge at target included
           AND public.ottoq_departure_clear(v.id, p_sim_run_id, p_sim_clock_now, true)
         ORDER BY ottoq_brain_deploy_rank(p_sim_run_id, v.id) ASC NULLS LAST,
                  v.current_soc DESC, ottoq_sim_seeded_random(p_seed, 'pick:' || v.id::text)
         LIMIT p_to_dispatch
      LOOP
        IF v_released < v_release_cap THEN
          v_release  := v_release || to_jsonb(v_vehicle.id); v_released := v_released + 1;
        ELSIF v_valved < v_release_cap THEN
          v_hold := v_hold || to_jsonb(v_vehicle.id); v_valved := v_valved + 1;
        ELSE
          EXIT;
        END IF;
      END LOOP;
    END IF;

    RETURN jsonb_build_object('phase','deploy_plan','release',v_release,'hold',v_hold,
                              'cap',v_release_cap,'forced',v_forced);

  ELSIF p_phase = 'deploy_hold' THEN
    FOR v_vehicle IN
      SELECT t.value::uuid AS id
        FROM jsonb_array_elements_text(COALESCE(p_vehicles,'[]'::jsonb)) WITH ORDINALITY AS t(value, ord)
       ORDER BY t.ord
    LOOP
      BEGIN
        PERFORM ottoq_emit_vehicle_command(p_sim_run_id, p_depot_id, v_vehicle.id, 'stage',
          jsonb_build_object('reason','rush_valve_hold','held_at',p_sim_clock_now,
                             'release_expected','next_dispatch_window','forced_by_technician',p_forced),
          p_sim_clock_now);
        PERFORM ottoq_comms_send_command(p_sim_run_id, v_vehicle.id, 'stage',
          jsonb_build_object('reason','rush_valve_hold','release_expected','next_dispatch_window'),
          p_sim_clock_now, false);
      EXCEPTION WHEN OTHERS THEN NULL;
      END;
      v_valved := v_valved + 1;
    END LOOP;

    RETURN jsonb_build_object('phase','deploy_hold','held',v_valved);

  ELSIF p_phase = 'recall' THEN
    SELECT count(*) INTO v_free_intake FROM stalls s
      WHERE s.depot_id = p_depot_id AND s.current_vehicle_id IS NULL
        AND (s.reserved_by IS NULL OR COALESCE(s.reservation_expires_at, p_sim_clock_now) <= p_sim_clock_now)
        AND s.stall_type IN ('dcfc','l2','staging');

    v_cap := LEAST(p_to_recall, GREATEST(0, v_free_intake),
                   GREATEST(1, CEIL(
                     ottoq_policy_get(p_sim_run_id,'overnight_recall_max_per_tick',24)
                     * COALESCE(p_tick_minutes_actual, 30) / 30.0))::int);

    FOR v_rc IN
      SELECT v.id AS vehicle_id, v.current_soc, d.dispatch_id
        FROM vehicles v
        JOIN ottoq_vehicle_dispatches d
          ON d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status = 'active'
       WHERE v.home_depot_id = p_depot_id AND v.category='autonomous'
         AND v.current_state = 'deployed'
         AND ((p_hour >= p_win_end AND p_hour < p_win_start)
              OR NOT ottoq_is_overnight_holdout(v.id, p_sim_run_id, p_sim_clock_now, p_holdout_pct))
         AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                          WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id
                            AND vn.status IN ('open','in_progress'))
       ORDER BY v.current_soc ASC, v.id
       LIMIT GREATEST(0, v_cap)
    LOOP
      v_eta := ottoq_return_eta_minutes(v_rc.vehicle_id, p_depot_id, p_sim_run_id);
      BEGIN
        v_book := ottoq_book_appointment(v_rc.vehicle_id, p_sim_run_id, p_sim_clock_now,
                  'surplus_to_demand', 'overnight_hold', true, v_eta, v_rc.current_soc, p_depot_id);
      EXCEPTION WHEN OTHERS THEN v_book := jsonb_build_object('secured', false, 'reason', 'booking_error');
      END;
      -- LIVE-FAITHFUL GATE: an unsecured booking is skipped entirely, so the twin
      -- never flips a vehicle to en_route_to_depot without a reserved stall.
      IF COALESCE((v_book->>'secured')::boolean, false) THEN
        v_secured := v_secured || jsonb_build_array(jsonb_build_object(
                       'vehicle_id', v_rc.vehicle_id, 'dispatch_id', v_rc.dispatch_id,
                       'soc_at_decision', v_rc.current_soc, 'eta_minutes', v_eta,
                       'appointment', v_book));
      END IF;
    END LOOP;

    RETURN jsonb_build_object('phase','recall','secured',v_secured,
                              'cap',COALESCE(v_cap,0),'free_intake',COALESCE(v_free_intake,0));
  END IF;

  RETURN jsonb_build_object('phase', p_phase, 'error', 'unknown_phase');
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_vehicle_position(p_vehicle_id uuid, p_depot_id uuid, p_sim_run_id uuid, p_sim_clock timestamp with time zone)
 RETURNS TABLE(lat double precision, lng double precision, distance_km numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE v_g record; v_lat double precision; v_lng double precision; v_pt geography;
BEGIN
  SELECT d.origin_lat, d.origin_lng INTO v_lat, v_lng
    FROM public.depots d WHERE d.id = p_depot_id;
  IF v_lat IS NULL OR v_lng IS NULL THEN RETURN; END IF;

  SELECT * INTO v_g FROM public.ottoq_trip_geometry(p_vehicle_id, p_sim_run_id, p_sim_clock);
  IF v_g.distance_km IS NULL THEN RETURN; END IF;

  v_pt := ST_Project(ST_MakePoint(v_lng, v_lat)::geography,
                     (v_g.distance_km * 1000.0)::double precision,
                     radians(v_g.bearing_deg::double precision));
  lat := ST_Y(v_pt::geometry);
  lng := ST_X(v_pt::geometry);
  distance_km := v_g.distance_km;
  RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_charge_sessions(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone)
 RETURNS TABLE(out_session_id uuid, out_action text, out_new_soc numeric, out_charge_rate_kw numeric)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_session       RECORD;
  v_vehicle       RECORD;
  v_charger       RECORD;
  v_elapsed_min   NUMERIC;
  v_rate_kw       NUMERIC;
  v_kwh_delta     NUMERIC;
  v_new_soc       NUMERIC;
  v_target_soc    NUMERIC;
  v_battery_temp  NUMERIC;
  v_ambient_temp  NUMERIC;
  v_fault_mode    TEXT;
  v_fault_card    JSONB;
  v_last_update   TIMESTAMPTZ;
  v_seed          BIGINT;
  v_share_on      BOOLEAN := false;            -- 0726
  v_share         JSONB := '{}'::jsonb;        -- 0726
BEGIN
  v_seed := abs(hashtextextended(COALESCE((SELECT random_seed::text FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id), '42'), 42));

  -- VEHICLE-FIRST DOCTRINE: charging is NEVER held back. Every active session charges
  -- at its full physical rate; peak shaving is the BESS's job (see ottoq_energy_orchestrate).

  -- ═══════ REAP THE ORPHANS FIRST ═══════
  -- Scoping the loop below to this run is correct, and on its own it would
  -- strand every active session whose run has ended: nothing else closes them,
  -- and they would hold their chargers Occupied forever. The unfiltered loop was
  -- accidentally the only reaper.
  --
  -- TERMINAL STATES ARE ENUMERATED. The vocabulary is initializing / running /
  -- paused / completed / failed / aborted; reaping anything merely "not running"
  -- would cancel the live sessions of a PAUSED run, so an operator pausing the
  -- cockpit would return to an empty depot. An unrecognised future status is
  -- left alone rather than destroyed.
  --
  -- Closed by direct UPDATE rather than through ottoq_sim_stop_charge_session,
  -- which is PHYSICS — it writes a robotic tether, opens a demate arm cycle and
  -- emits StopTransaction. A session whose world has ended is not demating, it
  -- is being reaped; dressing that up as a physical event is how one run's arm
  -- records came to describe another run's vehicles.
  WITH orphan AS (
    SELECT s.id, s.stall_id
      FROM ocpp_sessions s
      LEFT JOIN ottoq_sim_runs r ON r.sim_run_id = s.sim_run_id
     WHERE s.status = 'active'
       AND s.id_token LIKE 'TWIN-%'
       AND s.sim_run_id IS DISTINCT FROM p_sim_run_id
       AND (r.sim_run_id IS NULL
            OR r.status IN ('completed', 'failed', 'aborted'))
  ), closed AS (
    UPDATE ocpp_sessions s
       SET status = 'cancelled'::ocpp_session_status,
           ended_at = COALESCE(s.ended_at, p_sim_clock_now),
           stopped_reason = 'orphaned_run',
           updated_at = NOW()
      FROM orphan o WHERE s.id = o.id
    RETURNING s.stall_id
  )
  UPDATE ottoq_ocpp_chargers c
     SET station_state = 'Available', station_state_changed_at = p_sim_clock_now
   WHERE c.charger_id IN (SELECT ocpp_charger_id FROM stalls WHERE id IN (SELECT stall_id FROM closed))
     AND c.station_state = 'Occupied';

  -- 0726: A SHARED DC POWER POOL, WHEN THE TEST DAY BUILDS ONE (dial dc_power_sharing, default 0). The cabinets of a
  -- shared-cabinet site divide their power between the cars on them; the doctrine above is unchanged by it, because a
  -- share is the hardware's limit, never a decision about a car, and a shared charge still runs to its target. Off, this
  -- reads one dial and nothing else changes.
  v_share_on := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'dc_power_sharing', 0), 0) >= 1;
  IF v_share_on THEN
    BEGIN
      v_share := twin.ottoq_sim_dc_pool_plan(p_sim_run_id, p_sim_clock_now, v_seed);
      IF COALESCE((v_share->>'binds')::boolean, false) THEN
        PERFORM ottoq_record_event(
          p_actor_type:='ottoq_engine', p_actor_id:='twin_dc_pool',
          p_event_type:='twin.dc_pool_shared', p_entity_type:='depot',
          p_entity_id:=(SELECT r.depot_id FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id),
          p_payload:=v_share - 'shares',
          p_severity:='info', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
      END IF;
      v_share := COALESCE(v_share->'shares', '{}'::jsonb);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0726 dc pool plan: % %', SQLSTATE, SQLERRM;
      v_share := '{}'::jsonb;
    END;
  END IF;

  FOR v_session IN
    SELECT s.*, st.ocpp_charger_id, st.stall_type
      FROM ocpp_sessions s
      JOIN stalls st ON st.id = s.stall_id
     WHERE s.status = 'active'
       AND s.id_token LIKE 'TWIN-%'
       -- THIS RUN'S SESSIONS ONLY. Everything below uses p_sim_run_id for the
       -- seed, the variability profile, the fault deck and every recorded event;
       -- selecting other runs' sessions here made all of that describe vehicles
       -- this run never touched, and advanced them against a clock that could be
       -- days away from their own.
       AND s.sim_run_id IS NOT DISTINCT FROM p_sim_run_id
     ORDER BY s.vehicle_id   -- 0050: run-stable cursor order (fleet/stall identity, never heap order)
  LOOP
    SELECT v.current_soc, v.battery_capacity_kwh, v.inlet_max_kw, v.fleet_operator_id,
           v.target_soc, (v.config->>'battery_soh_pct')::NUMERIC AS soh, v.display_name,
           (v.config->>'charge_curve_scalar')::NUMERIC AS curve_scalar
      INTO v_vehicle FROM vehicles v WHERE id = v_session.vehicle_id;

    SELECT max_kw, ocpp_identifier INTO v_charger
      FROM ottoq_ocpp_chargers WHERE charger_id = v_session.ocpp_charger_id;

    v_last_update := COALESCE((v_session.last_meter_value->>'at')::timestamptz, v_session.started_at);
    v_elapsed_min := EXTRACT(EPOCH FROM (p_sim_clock_now - v_last_update)) / 60.0;
    IF v_elapsed_min <= 0 THEN CONTINUE; END IF;
    v_elapsed_min := LEAST(v_elapsed_min, 90);

    v_target_soc := LEAST(COALESCE(v_vehicle.target_soc, public.ottoq_default_target_soc()), public.ottoq_target_soc_cap(v_session.stall_type::TEXT, v_session.started_at, p_sim_run_id));
    v_ambient_temp := COALESCE(v_session.ambient_temp_c, 22);
    v_battery_temp := v_ambient_temp + 5
      + ottoq_sim_seeded_random(v_seed, 'btemp:' || v_session.vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, v_session.started_at)) * 8
      + LEAST(15, EXTRACT(EPOCH FROM (p_sim_clock_now - v_session.started_at)) / 600.0 * 5);

    v_rate_kw := ottoq_sim_compute_charge_rate(
      p_soc_pct := v_vehicle.current_soc, p_battery_temp_c := v_battery_temp,
      p_ambient_temp_c := v_ambient_temp, p_charger_max_kw := v_charger.max_kw,
      p_vehicle_max_kw := v_vehicle.inlet_max_kw, p_battery_capacity_kwh := v_vehicle.battery_capacity_kwh,
      p_battery_soh_pct := COALESCE(v_vehicle.soh, 95), p_noise_seed := v_seed,
      p_noise_salt := v_session.vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, v_session.started_at) || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now));

    -- charge_time variability only (calibrated platform curve); NO energy throttle.
    v_rate_kw := v_rate_kw / GREATEST(0.2, ottoq_profile_rate_mult(p_sim_run_id, 'charge_time'));
    -- per-vehicle charge-curve scalar (condition card drawn at run boot)
    v_rate_kw := v_rate_kw * COALESCE(v_vehicle.curve_scalar, 1.0);
    -- 0726: under a shared DC pool a fast charge draws no more than its share this tick; its target is unchanged
    IF v_share_on AND v_session.stall_type::text = 'dcfc' AND v_share ? v_session.id::text THEN
      v_rate_kw := LEAST(v_rate_kw, (v_share->>v_session.id::text)::numeric);
    END IF;

    v_kwh_delta := v_rate_kw * (v_elapsed_min / 60.0);

    -- ═══════ THE PACK CANNOT TAKE MORE THAN IT HAS ROOM FOR ═══════
    -- Without this, the full window is metered at the full rate and the SoC
    -- derivation below silently discards everything past target: 1407.8 kWh of
    -- 3346.8 kWh metered across the first 68 sessions, 42%, worst case a 90 kWh
    -- pack billed 136.8 kWh in one 30-minute tick.
    --
    -- Bounded on CUMULATIVE energy since soc_start, which is the exact quantity
    -- the SoC expression below integrates, so the two agree by construction and
    -- its LEAST(v_target_soc, ...) becomes a guard that can no longer bind.
    -- A car already at or above target gets a bound of 0 and meters nothing,
    -- which is the "already full" case closing itself.
    IF COALESCE(v_vehicle.battery_capacity_kwh, 0) > 0 THEN
      v_kwh_delta := LEAST(
        v_kwh_delta,
        GREATEST(0,
          ((v_target_soc - COALESCE(v_session.soc_start, v_vehicle.current_soc, 0)) / 100.0)
            * v_vehicle.battery_capacity_kwh
          - COALESCE(v_session.energy_delivered_kwh, 0)));
    END IF;

    -- ═══════════ SoC IS DERIVED FROM CUMULATIVE ENERGY, NOT INCREMENTED ═══════════
    -- THE DEFECT. This read `v_vehicle.current_soc + (v_kwh_delta / capacity) * 100`,
    -- i.e. it incremented the value STORED on the vehicle. public.vehicles.current_soc
    -- is an INTEGER column, so ROUND(38.17, 1) was written back as 38, and the next tick
    -- read 38 and added the same fraction again. Any session whose per-tick gain was
    -- under half a point could never move at all.
    -- MEASURED on run 128c12f6, three live DCFC sessions at an ~8 s tick:
    --   DCFC-03  106 kW / 135 kWh -> 0.175 pts/tick -> frozen at 46% (15.4 kWh absorbed)
    --   DCFC-09   68 kW /  90 kWh -> 0.167 pts/tick -> frozen at 38% (11.7 kWh absorbed)
    --   DCFC-08  170 kW /  90 kWh -> 0.42  pts/tick -> moving, and losing ~40% of every
    --                                                  tick's energy to the same rounding
    -- Because the charge curve TAPERS, every session eventually falls under the
    -- threshold and sticks. No vehicle could ever reach target, so no charge could ever
    -- complete, so the depot could never turn a vehicle around.
    --
    -- THE FIX. Derive SoC from the session's cumulative delivered energy against
    -- soc_start. The cumulative total is monotonic, so it crosses each whole point no
    -- matter how small the per-tick slice is, and no energy is lost to rounding. Storing
    -- a whole number is fine; ACCUMULATING in one was not.
    -- Falls back to the incremental form if capacity is missing, so a bad row cannot
    -- turn this into a division error mid-tick.
    IF COALESCE(v_vehicle.battery_capacity_kwh, 0) > 0 THEN
      -- Floored at the battery's existing charge: a charge session may raise SoC
      -- or leave it alone, never lower it. LEAST still prevents overshoot.
      v_new_soc := GREATEST(
        COALESCE(v_vehicle.current_soc, 0),
        LEAST(v_target_soc,
          COALESCE(v_session.soc_start, v_vehicle.current_soc)
            + ((COALESCE(v_session.energy_delivered_kwh, 0) + v_kwh_delta)
               / v_vehicle.battery_capacity_kwh) * 100.0));
    ELSE
      -- No battery capacity on the row, so no gain can be derived. Leave the
      -- pack exactly as it is rather than clamping it down to the target.
      v_new_soc := v_vehicle.current_soc;
    END IF;

    v_fault_card := ottoq_twin_deal_fault_card(p_sim_run_id, v_session.id, v_session.soc_start, v_target_soc, p_sim_clock_now);

    IF (v_fault_card->>'will_fault')::boolean
       AND v_new_soc >= (v_fault_card->>'trigger_soc')::numeric
       AND v_new_soc < v_target_soc - 0.5 THEN
      v_fault_mode := v_fault_card->>'fault_mode';

      -- 0694 (G412): the reading before the fault, as an OCPP 2.0.1 station sends it; the warning rides in customData
      PERFORM ottoq_sim_emit_ocpp(v_session.id, v_session.ocpp_charger_id, v_session.vehicle_id,
        p_sim_run_id, p_sim_clock_now, 'cs_to_csms', 'TransactionEvent', twin.ottoq_ocpp201_tx_event(
          'Updated', 'MeterValuePeriodic', twin.ottoq_ocpp201_next_seq(v_session.id), v_session.transaction_id,
          p_sim_clock_now, 'Charging',
          twin.ottoq_ocpp201_samples(ARRAY[
            twin.ottoq_ocpp201_sample('Power.Active.Import', v_rate_kw, 'kW'),
            twin.ottoq_ocpp201_sample('SoC', v_new_soc, 'Percent')]),
          jsonb_build_object('battery_temp_c', v_battery_temp, 'fault_imminent', true)));

      UPDATE vehicles SET current_soc = ROUND(v_new_soc::numeric, 1),
                          current_soc_updated_at = p_sim_clock_now, current_soc_source = 'oem_telemetry'
       WHERE id = v_session.vehicle_id;

      UPDATE ocpp_sessions SET energy_delivered_kwh = energy_delivered_kwh + v_kwh_delta,
             fault_count = fault_count + 1, last_fault_message = v_fault_mode, updated_at = p_sim_clock_now
       WHERE id = v_session.id;

      PERFORM ottoq_sim_stop_charge_session(p_session_id := v_session.id, p_reason := v_fault_mode,
        p_sim_clock_now := p_sim_clock_now,
        p_fault_message := 'Calibrated fault injection per ChargerHelp mix: ' || v_fault_mode,
        p_sim_run_id := p_sim_run_id);

      out_session_id := v_session.id; out_action := 'faulted:' || v_fault_mode;
      out_new_soc := v_new_soc; out_charge_rate_kw := v_rate_kw; RETURN NEXT; CONTINUE;
    END IF;

    -- 0694 (G412): each tick's reading as an OCPP 2.0.1 station sends it, TransactionEvent Updated with the power, the
    -- car's charge, the tick's energy and the register; the battery's temperature (2.0.1 has no such measurand) rides
    -- in customData
    PERFORM ottoq_sim_emit_ocpp(v_session.id, v_session.ocpp_charger_id, v_session.vehicle_id,
      p_sim_run_id, p_sim_clock_now, 'cs_to_csms', 'TransactionEvent', twin.ottoq_ocpp201_tx_event(
        'Updated', 'MeterValuePeriodic', twin.ottoq_ocpp201_next_seq(v_session.id), v_session.transaction_id,
        p_sim_clock_now, 'Charging',
        twin.ottoq_ocpp201_samples(ARRAY[
          twin.ottoq_ocpp201_sample('Power.Active.Import', v_rate_kw, 'kW'),
          twin.ottoq_ocpp201_sample('SoC', v_new_soc, 'Percent'),
          twin.ottoq_ocpp201_sample('Energy.Active.Import.Interval', v_kwh_delta, 'kWh'),
          twin.ottoq_ocpp201_sample('Energy.Active.Import.Register',
                                    COALESCE(v_session.energy_delivered_kwh, 0) + v_kwh_delta, 'kWh')]),
        jsonb_build_object('battery_temp_c', v_battery_temp)));

    UPDATE vehicles SET current_soc = ROUND(v_new_soc::numeric, 1),
           current_soc_updated_at = p_sim_clock_now, current_soc_source = 'oem_telemetry'
     WHERE id = v_session.vehicle_id;

    UPDATE ocpp_sessions
       SET energy_delivered_kwh = COALESCE(energy_delivered_kwh, 0) + v_kwh_delta,
           peak_power_kw = GREATEST(COALESCE(peak_power_kw, 0), v_rate_kw),
           connector_temp_c_max = GREATEST(COALESCE(connector_temp_c_max, v_battery_temp), v_battery_temp),
           meter_values_count = COALESCE(meter_values_count, 0) + 1,
           last_meter_value = jsonb_build_object('at', p_sim_clock_now, 'power_kw', ROUND(v_rate_kw::numeric, 2),
             'soc_pct', ROUND(v_new_soc::numeric, 1), 'battery_temp_c', ROUND(v_battery_temp::numeric, 1)),
           updated_at = p_sim_clock_now
     WHERE id = v_session.id;

    IF v_new_soc >= v_target_soc - 0.5 THEN
      PERFORM ottoq_sim_stop_charge_session(p_session_id := v_session.id, p_reason := 'completed',
        p_sim_clock_now := p_sim_clock_now, p_sim_run_id := p_sim_run_id);
      -- CHEMISTRY: a session that actually finished at/above 99% IS the periodic balance
      -- charge — stamp it so NMC packs resume their protective 90% nightly target.
      IF v_new_soc >= 99 THEN
        BEGIN PERFORM ottoq_record_balance_charge(v_session.vehicle_id, p_sim_clock_now);
        EXCEPTION WHEN OTHERS THEN RAISE WARNING 'balance stamp: %', SQLERRM; END;
      END IF;
      out_session_id := v_session.id; out_action := 'completed';
      out_new_soc := v_new_soc; out_charge_rate_kw := v_rate_kw; RETURN NEXT; CONTINUE;
    END IF;

    out_session_id := v_session.id; out_action := 'advanced';
    out_new_soc := v_new_soc; out_charge_rate_kw := v_rate_kw; RETURN NEXT;
  END LOOP;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_start_charge_session(p_vehicle_id uuid, p_stall_id uuid, p_sim_run_id uuid, p_target_soc numeric DEFAULT NULL::numeric, p_sim_clock_now timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_session_id      UUID := gen_random_uuid();
  v_vehicle         RECORD;
  v_stall           RECORD;
  v_charger         ottoq_ocpp_chargers%ROWTYPE;
  v_clock           TIMESTAMPTZ;
  v_target_soc      NUMERIC;
  v_charge_kind     TEXT;
  v_state           vehicle_state;
  v_ambient_temp    NUMERIC;
  v_battery_temp    NUMERIC;
  v_init_rate       NUMERIC;
BEGIN
  v_clock := COALESCE(p_sim_clock_now, NOW());

  SELECT id, fleet_operator_id, current_soc, target_soc, battery_capacity_kwh, current_stall_id,
         inlet_max_kw, max_charge_rate_kw, current_depot_id,
         (config->>'battery_soh_pct')::NUMERIC AS soh, display_name
    INTO v_vehicle FROM vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'vehicle % not found', p_vehicle_id; END IF;

  SELECT s.id, s.depot_id, s.ocpp_charger_id, s.connector_max_kw, s.stall_type
    INTO v_stall FROM stalls s WHERE s.id = p_stall_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'stall % not found', p_stall_id; END IF;
  IF v_stall.ocpp_charger_id IS NULL THEN RAISE EXCEPTION 'stall % has no associated charger', p_stall_id; END IF;

  SELECT * INTO v_charger FROM ottoq_ocpp_chargers WHERE charger_id = v_stall.ocpp_charger_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'charger for stall % not found', p_stall_id; END IF;

  -- 0510 (G241): the air a car charges in is the depot's, as its weather reads it, not a per-car draw from the whole
  -- year. The battery's own offset below still varies by car.
  v_ambient_temp := twin.ottoq_sim_site_ambient_c(p_sim_run_id, v_clock);
  v_ambient_temp := COALESCE(v_ambient_temp, 20);
  v_battery_temp := v_ambient_temp + 5 + ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10;

  v_target_soc := LEAST(COALESCE(p_target_soc, v_vehicle.target_soc, public.ottoq_default_target_soc()), public.ottoq_target_soc_cap(v_stall.stall_type::TEXT, COALESCE(p_sim_clock_now, NOW()), p_sim_run_id));
  v_charge_kind := CASE WHEN v_charger.max_kw > 50 THEN 'dcfc' ELSE 'l2' END;
  v_state := (CASE WHEN v_charger.max_kw > 50 THEN 'charging_dcfc' ELSE 'charging_l2' END)::vehicle_state;

  v_init_rate := ottoq_sim_compute_charge_rate(
    p_soc_pct := v_vehicle.current_soc, p_battery_temp_c := v_battery_temp,
    p_ambient_temp_c := v_ambient_temp, p_charger_max_kw := v_charger.max_kw,
    p_vehicle_max_kw := v_vehicle.inlet_max_kw, p_battery_capacity_kwh := v_vehicle.battery_capacity_kwh,
    p_battery_soh_pct := COALESCE(v_vehicle.soh, 95),
    p_noise_seed := abs(hashtextextended(COALESCE((SELECT random_seed::text FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id), '42'), 42)),
    p_noise_salt := p_vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, v_clock));

  -- ═══════════ 0356: THE SHIELD SEES POWER BEGIN ═══════════
  -- Five block-enforcement rules declare charge_session_start -- EN.001 grid
  -- capacity, EN.002 stall power ceiling, EN.004 demand response, EN.005 grid
  -- event hardstop, HW.002 charger state -- and until this probe existed not one
  -- of them had ever been evaluated, because nothing probed here. This is the
  -- moment power actually begins, which makes it the gate rather than a forecast.
  --
  -- MEASURED, NOT ENFORCED: the probe records and does NOT refuse the session,
  -- even on would_block. CLAUDE.md 2.9a -- measured first, enforced after a
  -- flagship round. Promotion reads ottoq_shield_probe.would_block.
  --
  -- IT SITS BEFORE THE INSERT ON PURPOSE. EN.001 reads
  -- ottoq_depot_current_demand_kw(depot, now_ts); after the insert that sum
  -- already contains this session and the check double-counts its own load.
  --
  -- entity_id IS p_stall_id, NOT v_session_id: the session id is gen_random_uuid()
  -- and differs between determinism-pair arms, and ottoq_hash_rule_evaluations
  -- digests entity_id (0139's class, fifth instance). A stall is arm-stable.
  -- now_ts IS v_clock, the SIM clock: wall clock makes every charger read stale
  -- against HW.002's 90-second threshold and refuses the whole depot.
  -- Never allowed to abort the session.
  DECLARE
    v_shield_blocks INT := 0;
    v_shield_codes  TEXT[];
  BEGIN
    BEGIN
      PERFORM set_config('ottoq.sim_run_id', p_sim_run_id::text, true);
      SELECT count(*) FILTER (WHERE sp.would_block),
             array_agg(sp.rule_code) FILTER (WHERE sp.would_block)
        INTO v_shield_blocks, v_shield_codes
        FROM public.ottoq_shield_probe(
          p_action_context    := 'charge_session_start',
          p_entity_type       := 'stall',
          p_entity_id         := p_stall_id,
          p_context           := jsonb_build_object(
                                   'depot_id',     v_stall.depot_id::text,
                                   'stall_id',      p_stall_id::text,
                                   'charger_id',    v_charger.charger_id::text,
                                   'requested_kw',  LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw),
                                   'now_ts',        v_clock::text)
                                 || twin.ottoq_sim_dc_managed_context(p_sim_run_id, v_clock, v_stall.stall_type::text),  -- 0729
          p_fleet_operator_id := v_vehicle.fleet_operator_id,
          p_depot_id          := v_stall.depot_id) sp;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'charge_session_start shield probe: %', SQLERRM;
      v_shield_blocks := 0;
    END;
    IF COALESCE(v_shield_blocks, 0) > 0 THEN
      PERFORM ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'twin_charge_orchestrator',
        p_event_type := 'ottoq.charge_start_refused',
        p_entity_type := 'stall', p_entity_id := p_stall_id,
        p_fleet_operator_id := v_vehicle.fleet_operator_id, p_depot_id := v_stall.depot_id,
        p_payload := jsonb_build_object(
          'vehicle_id', p_vehicle_id, 'charger_id', v_charger.charger_id,
          'blocking_rules', to_jsonb(v_shield_codes), 'block_count', v_shield_blocks,
          'requested_kw', LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw),
          'enforced', (public.ottoq_policy_get(p_sim_run_id,
                          'shield_enforce_charge_session_start', 1) >= 1)),
        p_severity := 'critical', p_ingest_source := 'twin', p_data_source := 'twin',
        p_sim_run_id := p_sim_run_id);
      IF public.ottoq_policy_get(p_sim_run_id,
           'shield_enforce_charge_session_start', 1) >= 1 THEN
        RETURN NULL;
      END IF;
    END IF;
  END;
  -- 0733 (G448): under a shared DC pool a new fast charge's first reading is what the pool has spare for it, at most its
  -- own rate (dial dc_power_first_reading); off, the helper returns v_init_rate unchanged. Energy is not touched: the
  -- charge step meters each interval at the rate it computes then.
  v_init_rate := twin.ottoq_sim_dc_first_reading_kw(p_sim_run_id, v_clock, v_stall.stall_type::text, v_init_rate);
  INSERT INTO ocpp_sessions (
    id, depot_id, stall_id, vehicle_id, sim_run_id,
    charge_point_id, transaction_id, evse_id, connector_id,
    status, started_at, soc_start,
    max_rate_limit_kw, ambient_temp_c, id_token,
    last_meter_value, peak_power_kw, meter_values_count
  ) VALUES (
    v_session_id, v_stall.depot_id, p_stall_id, p_vehicle_id, p_sim_run_id,
    v_charger.ocpp_identifier,
    'TXN-' || to_char(v_clock AT TIME ZONE 'UTC', 'YYYYMMDDHH24MISS') || '-' || substr(v_session_id::text, 1, 8),
    1, 1,
    'active', v_clock, v_vehicle.current_soc,
    LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw), v_ambient_temp,
    'TWIN-' || substr(v_vehicle.id::text, 1, 8),
    jsonb_build_object('at', v_clock, 'power_kw', ROUND(v_init_rate::numeric, 2),
      'soc_pct', ROUND(v_vehicle.current_soc::numeric, 1), 'battery_temp_c', ROUND(v_battery_temp::numeric, 1)),
    ROUND(v_init_rate::numeric, 2), 1
  );

  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'StatusNotification', jsonb_build_object('connectorId', 1, 'connectorStatus', 'Occupied', 'evseId', 1, 'timestamp', v_clock));
  -- 0694 (G412): what an OCPP 2.0.1 station sends. Authorize carries the token and nothing else; the transaction opens
  -- as TransactionEvent Started (seqNo 0) with the register at zero and the car's charge; the car's target and the air
  -- ride in customData
  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'Authorize', jsonb_build_object('idToken', jsonb_build_object('idToken', 'TWIN-' || substr(p_vehicle_id::text, 1, 8), 'type', 'ISO14443')));
  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'TransactionEvent', twin.ottoq_ocpp201_tx_event(
      'Started', 'CablePluggedIn', 0, (SELECT s.transaction_id FROM ocpp_sessions s WHERE s.id = v_session_id),
      v_clock, 'Charging',
      twin.ottoq_ocpp201_samples(ARRAY[
        twin.ottoq_ocpp201_sample('Energy.Active.Import.Register', 0, 'kWh'),
        twin.ottoq_ocpp201_sample('SoC', v_vehicle.current_soc, 'Percent')]),
      jsonb_build_object('target_soc_pct', v_target_soc, 'ambient_temp_c', v_ambient_temp),
      'TWIN-' || substr(p_vehicle_id::text, 1, 8)));

  UPDATE ottoq_ocpp_chargers SET station_state = 'Occupied', station_state_changed_at = v_clock WHERE charger_id = v_charger.charger_id;
  UPDATE stalls SET current_vehicle_id = p_vehicle_id WHERE id = p_stall_id;
  UPDATE vehicles SET current_state = v_state, current_stall_id = p_stall_id, current_depot_id = v_stall.depot_id, last_state_change = v_clock WHERE id = p_vehicle_id;

  -- ═══════════ THE ARM REACHES IN ═══════════
  -- StartTransaction is not the plug going in any more than StopTransaction was
  -- it coming out. On a robot-served DCFC stall the arm now has to unstow,
  -- approach, align, insert and latch before this car is connected, and OTTO-Q
  -- must refuse to move it for that whole window. Opening the cycle also writes
  -- the tether, so there is no instant where the robot is moving and the car
  -- reads movable. Never allowed to abort the session.
  -- ...BUT NOT FOR A CAR THAT NEEDS NOTHING. A session opened for a vehicle
  -- already at its target completes on the next tick with 0.00 kWh delivered,
  -- and the demate behind it abandons this mate mid-approach. The live run of
  -- 2026-08-13 produced 25 demates against 20 latches that way -- five
  -- disconnects from a connector that was never inserted. The arm only reaches
  -- when there is charge to move.
  IF v_stall.stall_type = 'dcfc'::stall_type
     AND COALESCE(v_vehicle.current_soc, 0) < v_target_soc THEN
    BEGIN
      PERFORM twin.ottoq_arm_begin_cycle(p_sim_run_id, p_vehicle_id, p_stall_id,
                                         v_session_id, 'mate', v_clock);
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'arm mate begin: %', SQLERRM;
    END;
  END IF;

  PERFORM ottoq_record_event(
    p_actor_type := 'ottoq_engine', p_actor_id := 'twin_charge_orchestrator',
    p_event_type := 'charge.session_started', p_entity_type := 'ocpp_session', p_entity_id := v_session_id,
    p_fleet_operator_id := v_vehicle.fleet_operator_id, p_depot_id := v_stall.depot_id,
    p_payload := jsonb_build_object('vehicle_display_name', v_vehicle.display_name, 'charger', v_charger.ocpp_identifier,
      'charge_kind', v_charge_kind, 'soc_start', v_vehicle.current_soc, 'soc_target', v_target_soc,
      'max_rate_kw', LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw), 'initial_rate_kw', ROUND(v_init_rate::numeric,1),
      'ambient_temp_c', v_ambient_temp, 'battery_temp_c', v_battery_temp, 'battery_soh_pct', v_vehicle.soh),
    p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);

  -- T3 RENDER CONTRACT: the taxi TO this charger. Emitted with the origin the
  -- vehicle still holds, so the renderer can interpolate the drive instead of
  -- teleporting the car into the stall. Never allowed to abort the session.
  BEGIN
    PERFORM ottoq_itin_travel_leg(p_sim_run_id, v_stall.depot_id, p_vehicle_id,
                                  v_vehicle.current_stall_id, p_stall_id, v_clock,
                                  'taxi_to_charger', 'twin_charge_orchestrator');
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'travel leg (charge): %', SQLERRM;
  END;

  PERFORM ottoq_itin_leg_open(p_sim_run_id, v_stall.depot_id, p_vehicle_id, v_clock,
    CASE WHEN v_charger.max_kw > 50 THEN 'charge_dcfc' ELSE 'charge_l2' END,
    p_stall_id,
    v_clock + (ottoq_estimate_charge_minutes(
      v_vehicle.current_soc, v_target_soc, v_charger.max_kw, v_vehicle.inlet_max_kw,
      v_vehicle.battery_capacity_kwh, v_battery_temp, COALESCE(v_vehicle.soh, 95),
      GREATEST(0.2, ottoq_profile_rate_mult(p_sim_run_id, 'charge_time'))) || ' minutes')::interval,
    jsonb_build_object('kind', 'charge_curve', 'start_soc', v_vehicle.current_soc, 'target_soc', v_target_soc,
      'charger_kw', v_charger.max_kw, 'vehicle_kw', v_vehicle.inlet_max_kw,
      'pack_kwh', v_vehicle.battery_capacity_kwh, 'battery_temp_c', ROUND(v_battery_temp::numeric, 1),
      'soh_pct', COALESCE(v_vehicle.soh, 95)),
    'twin_charge_orchestrator');

  RETURN v_session_id;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_dc_pool_plan(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_seed bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0726: each active charge's demand computed exactly as twin.ottoq_sim_advance_charge_sessions computes its rate, then
-- bounded by the room left in the pack over this tick (what the step meters), split into fast (shared) and L2 (on the
-- service, not on the DC cabinets); the DC pool; and the fast charges' shares of it. Reads only. Sessions are this run's
-- own active twin sessions, as the step's loop selects them.
DECLARE
  s record; v_depot uuid; v_rate numeric; v_bt numeric; v_amb numeric; v_last timestamptz; v_el numeric;
  v_target numeric; v_room numeric; v_dem numeric;
  v_dc jsonb := '{}'::jsonb; v_dc_sum numeric := 0; v_l2_sum numeric := 0; v_n_dc int := 0;
  v_dc_cap numeric; v_grid_cap numeric; v_bld numeric; v_sol numeric; v_bess numeric; v_room_grid numeric; v_pool numeric;
BEGIN
  SELECT r.depot_id INTO v_depot FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
  IF v_depot IS NULL THEN
    RETURN jsonb_build_object('shares', '{}'::jsonb, 'why', 'no run');
  END IF;

  FOR s IN
    SELECT cs.id, cs.vehicle_id, cs.started_at, cs.ambient_temp_c, cs.soc_start, cs.energy_delivered_kwh,
           cs.last_meter_value, st.stall_type::text AS stall_type, st.ocpp_charger_id,
           v.current_soc, v.battery_capacity_kwh, v.inlet_max_kw, v.target_soc,
           (v.config->>'battery_soh_pct')::numeric AS soh, (v.config->>'charge_curve_scalar')::numeric AS curve_scalar,
           c.max_kw AS charger_kw
      FROM public.ocpp_sessions cs
      JOIN public.stalls st ON st.id = cs.stall_id
      JOIN public.vehicles v ON v.id = cs.vehicle_id
      LEFT JOIN public.ottoq_ocpp_chargers c ON c.charger_id = st.ocpp_charger_id
     WHERE cs.status = 'active' AND cs.id_token LIKE 'TWIN-%'
       AND cs.sim_run_id IS NOT DISTINCT FROM p_sim_run_id
     ORDER BY cs.vehicle_id
  LOOP
    v_last := COALESCE((s.last_meter_value->>'at')::timestamptz, s.started_at);
    v_el := LEAST(EXTRACT(EPOCH FROM (p_sim_clock_now - v_last)) / 60.0, 90);
    IF v_el <= 0 THEN
      CONTINUE;                                   -- the step skips it this tick, so it draws nothing
    END IF;
    v_amb := COALESCE(s.ambient_temp_c, 22);
    v_bt := v_amb + 5
      + twin.ottoq_sim_seeded_random(p_seed, 'btemp:' || s.vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, s.started_at)) * 8
      + LEAST(15, EXTRACT(EPOCH FROM (p_sim_clock_now - s.started_at)) / 600.0 * 5);
    v_rate := public.ottoq_sim_compute_charge_rate(
      p_soc_pct := s.current_soc, p_battery_temp_c := v_bt,
      p_ambient_temp_c := v_amb, p_charger_max_kw := s.charger_kw,
      p_vehicle_max_kw := s.inlet_max_kw, p_battery_capacity_kwh := s.battery_capacity_kwh,
      p_battery_soh_pct := COALESCE(s.soh, 95), p_noise_seed := p_seed,
      p_noise_salt := s.vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, s.started_at) || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now));
    v_rate := v_rate / GREATEST(0.2, public.ottoq_profile_rate_mult(p_sim_run_id, 'charge_time'));
    v_rate := v_rate * COALESCE(s.curve_scalar, 1.0);
    v_dem := GREATEST(0, COALESCE(v_rate, 0));
    IF COALESCE(s.battery_capacity_kwh, 0) > 0 THEN
      v_target := LEAST(COALESCE(s.target_soc, public.ottoq_default_target_soc()),
                        public.ottoq_target_soc_cap(s.stall_type, s.started_at, p_sim_run_id));
      v_room := GREATEST(0, ((v_target - COALESCE(s.soc_start, s.current_soc, 0)) / 100.0) * s.battery_capacity_kwh
                            - COALESCE(s.energy_delivered_kwh, 0));
      v_dem := LEAST(v_dem, v_room / (v_el / 60.0));
    END IF;
    IF s.stall_type = 'dcfc' THEN
      v_dc := v_dc || jsonb_build_object(s.id::text, round(v_dem, 4));
      v_dc_sum := v_dc_sum + v_dem;
      v_n_dc := v_n_dc + 1;
    ELSE
      v_l2_sum := v_l2_sum + v_dem;
    END IF;
  END LOOP;

  SELECT d.dcfc_max_concurrent_kw INTO v_dc_cap FROM public.depots d WHERE d.id = v_depot;
  -- 0729: under dc_power_managed a site controller holds every charge at the engineering cap EN.001 judges against
  -- (the cabinets' rating less the depot's safety margin), so the fast chargers' share of it is that cap less this
  -- tick's L2, which the rule counts against the same cap
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'dc_power_managed', 0), 0) >= 1 AND v_dc_cap IS NOT NULL THEN
    SELECT GREATEST(0, v_dc_cap * (1 - COALESCE(d.dcfc_safety_margin_pct, 10.0) / 100.0) - v_l2_sum) INTO v_dc_cap
      FROM public.depots d WHERE d.id = v_depot;
  END IF;
  v_grid_cap := public.ottoq_effective_charge_cap_kw(p_sim_run_id, v_depot, p_sim_clock_now);
  SELECT e.building_load_kw, e.solar_generation_kw INTO v_bld, v_sol
    FROM public.site_energy_snapshots e
   WHERE e.depot_id = v_depot AND e.timestamp <= p_sim_clock_now AND e.sim_run_id = p_sim_run_id
   ORDER BY e.timestamp DESC, e.id LIMIT 1;
  SELECT COALESCE(sum(b.current_power_kw), 0) INTO v_bess FROM public.ottoq_bess_units b WHERE b.depot_id = v_depot;
  v_room_grid := CASE WHEN v_grid_cap IS NULL THEN NULL
                      ELSE v_grid_cap - COALESCE(v_bld, 0) + COALESCE(v_sol, 0) - v_bess - v_l2_sum END;
  v_pool := GREATEST(0, LEAST(COALESCE(v_dc_cap, v_room_grid), COALESCE(v_room_grid, v_dc_cap)));

  RETURN jsonb_build_object(
    'pool_kw', round(COALESCE(v_pool, v_dc_sum), 1), 'dc_demand_kw', round(v_dc_sum, 1), 'l2_demand_kw', round(v_l2_sum, 1),
    'dc_cap_kw', v_dc_cap, 'grid_room_kw', round(v_room_grid, 1), 'dc_charges', v_n_dc,
    'binds', v_pool IS NOT NULL AND v_dc_sum > v_pool,
    'shares', CASE WHEN v_pool IS NULL OR v_dc_sum <= v_pool THEN '{}'::jsonb
                   ELSE CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'dc_power_by_need', 0), 0) >= 1   -- 0737
                             THEN twin.ottoq_sim_dc_pool_shares_by_need(p_sim_run_id, v_dc, v_pool)
                             ELSE twin.ottoq_sim_dc_pool_shares(v_dc, v_pool) END END);
END
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_forecast_ev_known_kw(p_sim_run_id uuid, p_depot_id uuid, p_sim_clock timestamp with time zone, p_horizon_ticks integer DEFAULT 16, p_tick_min numeric DEFAULT 30, p_arrival_soc numeric DEFAULT 30)
 RETURNS numeric[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0435: the two charging loops of ottoq_forecast_net_load, lifted out VERBATIM so the day plan can read the
   known EV load on its own (the parent folds it into a net load floored at base, which hides EV under solar).
   The parent now calls this; 0435 V1 proves the parent's output unchanged. p_depot_id is unused, exactly as it
   was in the parent: both loops are run-scoped. */
DECLARE
  v_load numeric[]; h int; r RECORD;
  v_rate numeric; v_kwh numeric; v_dur_min numeric; v_step_min numeric;
BEGIN
  v_load := array_fill(0::numeric, ARRAY[p_horizon_ticks]);

  -- (1) currently-active charging sessions: hold their rate until they finish
  FOR r IN
    SELECT ottoq_sim_compute_charge_rate(
             p_soc_pct := v.current_soc, p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,
             p_ambient_temp_c := COALESCE(s.ambient_temp_c,22), p_charger_max_kw := ch.max_kw,
             p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
             p_battery_soh_pct := 95, p_noise_seed := 1, p_noise_salt := s.vehicle_id::text) AS rate,
           GREATEST(0,(COALESCE(v.target_soc, public.ottoq_default_target_soc())-v.current_soc)/100.0*COALESCE(v.battery_capacity_kwh,75)) AS kwh
    FROM ocpp_sessions s JOIN stalls st ON st.id=s.stall_id
    JOIN ottoq_ocpp_chargers ch ON ch.charger_id=st.ocpp_charger_id
    JOIN vehicles v ON v.id=s.vehicle_id
    WHERE s.status='active' AND s.sim_run_id=p_sim_run_id
    ORDER BY st.id   /* 0054: stall identity, never per-run session UUIDs */
  LOOP
    v_rate := GREATEST(r.rate, 1); v_dur_min := r.kwh / v_rate * 60.0;
    FOR h IN 1..p_horizon_ticks LOOP
      IF (h-1)*p_tick_min < v_dur_min THEN v_load[h] := v_load[h] + v_rate; END IF;
    END LOOP;
  END LOOP;

  -- (2) scheduled future arrivals: charge from their ETA through their charge window
  --     0312: the arrival SoC is the vehicle's OWN measured SoC, which the twin
  --     updates continuously while deployed. p_arrival_soc survives only as the
  --     fallback for a vehicle whose SoC is genuinely unknown. Before 0312 this
  --     loop used p_arrival_soc unconditionally, i.e. the literal 30 for every
  --     vehicle, which was wrong for 99.54% of measured arrivals (db/checks/0238).
  FOR r IN
    SELECT d.scheduled_return_at AS eta, v.target_soc, v.battery_capacity_kwh, v.inlet_max_kw,
           v.current_soc
    FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id=d.vehicle_id
    WHERE d.sim_run_id=p_sim_run_id AND d.status IN ('active','returning')
      AND d.scheduled_return_at IS NOT NULL
      AND d.scheduled_return_at <= p_sim_clock + (p_horizon_ticks*p_tick_min)*interval '1 min'
      AND d.scheduled_return_at >  p_sim_clock - interval '30 min'
      ORDER BY v.id   /* 0054: run-stable cursor order */
  LOOP
    v_rate := LEAST(COALESCE(r.inlet_max_kw,150), 250) * 0.60;  -- avg DCFC session power
    v_kwh  := GREATEST(0,(COALESCE(r.target_soc, public.ottoq_default_target_soc())
                          - COALESCE(r.current_soc, p_arrival_soc))/100.0*COALESCE(r.battery_capacity_kwh,75));
    v_dur_min := v_kwh / GREATEST(v_rate,1) * 60.0;
    FOR h IN 1..p_horizon_ticks LOOP
      v_step_min := EXTRACT(EPOCH FROM (p_sim_clock + ((h-1)*p_tick_min)*interval '1 min' - r.eta))/60.0;
      IF v_step_min >= -p_tick_min AND v_step_min < v_dur_min THEN v_load[h] := v_load[h] + v_rate; END IF;
    END LOOP;
  END LOOP;

  RETURN v_load;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_forecast_ev_on_charger_kw(p_sim_run_id uuid, p_depot_id uuid, p_sim_clock timestamp with time zone, p_horizon_ticks integer DEFAULT 16, p_tick_min numeric DEFAULT 30)
 RETURNS numeric[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0803: the first of ottoq_forecast_ev_known_kw's two loops, verbatim (the currently-active charging sessions, each held
   at its rate until done), without the second (the cars coming home, each charged from its arrival whether or not a post
   is free). The learned forecast reads the two apart: graded on the research lab's days the second loop is what puts the
   day plan's next half hour 1,000 kW and more high (G524). p_depot_id is unused, as it is in the parent. */
DECLARE
  v_load numeric[]; h int; r RECORD;
  v_rate numeric; v_dur_min numeric;
BEGIN
  v_load := array_fill(0::numeric, ARRAY[p_horizon_ticks]);
  FOR r IN
    SELECT ottoq_sim_compute_charge_rate(
             p_soc_pct := v.current_soc, p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,
             p_ambient_temp_c := COALESCE(s.ambient_temp_c,22), p_charger_max_kw := ch.max_kw,
             p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
             p_battery_soh_pct := 95, p_noise_seed := 1, p_noise_salt := s.vehicle_id::text) AS rate,
           GREATEST(0,(COALESCE(v.target_soc, public.ottoq_default_target_soc())-v.current_soc)/100.0*COALESCE(v.battery_capacity_kwh,75)) AS kwh
    FROM ocpp_sessions s JOIN stalls st ON st.id=s.stall_id
    JOIN ottoq_ocpp_chargers ch ON ch.charger_id=st.ocpp_charger_id
    JOIN vehicles v ON v.id=s.vehicle_id
    WHERE s.status='active' AND s.sim_run_id=p_sim_run_id
    ORDER BY st.id   /* 0054: stall identity, never per-run session UUIDs */
  LOOP
    v_rate := GREATEST(r.rate, 1); v_dur_min := r.kwh / v_rate * 60.0;
    FOR h IN 1..p_horizon_ticks LOOP
      IF (h-1)*p_tick_min < v_dur_min THEN v_load[h] := v_load[h] + v_rate; END IF;
    END LOOP;
  END LOOP;
  RETURN v_load;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_forecast_ev_queue_kw(p_sim_run_id uuid, p_depot_id uuid, p_sim_clock timestamp with time zone, p_horizon_steps integer, p_step_min numeric, OUT load_kw numeric[], OUT pending_n integer, OUT pending_kwh numeric, OUT returning_n integer, OUT chargers_n integer, OUT unplaced_n integer)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0444 (G177): the EV load the depot will draw, as a queue. Running sessions hold their charger until their
   forecast end (ottoq_forecast_ev_known_kw loop (1)'s arithmetic, verbatim); vehicles waiting on site and returning
   dispatches (loop (2)'s predicate) are scheduled onto the chargers as they free, by ottoq_ev_queue_schedule.
   Every input is this run's rows or the depot's static data, so the two arms of a pair see the same forecast. */
DECLARE
  r record; v_q record; h int;
  v_ckw numeric[] := '{}'; v_cfree numeric[] := '{}'; v_active numeric[];
  v_jkwh numeric[] := '{}'; v_jrel numeric[] := '{}'; v_jin numeric[] := '{}'; v_ql numeric[];
  v_rate numeric; v_dur numeric; v_hi numeric;
BEGIN
  v_active := array_fill(0::numeric, ARRAY[p_horizon_steps]);
  pending_n := 0; pending_kwh := 0; returning_n := 0;

  -- the chargers, and the running session on each (a faulted charger counts only while a session still runs on it)
  FOR r IN
    SELECT COALESCE(ch.max_kw, st.connector_max_kw, 0)::numeric AS kw, a.rate, a.kwh
      FROM stalls st
      JOIN ottoq_ocpp_chargers ch ON ch.charger_id = st.ocpp_charger_id
      LEFT JOIN LATERAL (
        SELECT ottoq_sim_compute_charge_rate(
                 p_soc_pct := v.current_soc, p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,
                 p_ambient_temp_c := COALESCE(s.ambient_temp_c,22), p_charger_max_kw := ch.max_kw,
                 p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
                 p_battery_soh_pct := 95, p_noise_seed := 1, p_noise_salt := s.vehicle_id::text) AS rate,
               GREATEST(0,(COALESCE(v.target_soc, public.ottoq_default_target_soc())-v.current_soc)/100.0
                          *COALESCE(v.battery_capacity_kwh,75)) AS kwh
          FROM ocpp_sessions s JOIN vehicles v ON v.id = s.vehicle_id
         WHERE s.stall_id = st.id AND s.status = 'active' AND s.sim_run_id = p_sim_run_id
         ORDER BY s.started_at DESC, s.vehicle_id
         LIMIT 1) a ON true
     WHERE st.depot_id = p_depot_id AND ch.decommissioned_at IS NULL
       AND (a.rate IS NOT NULL OR ch.station_state IS DISTINCT FROM 'Faulted')
     ORDER BY st.id
  LOOP
    v_ckw := v_ckw || r.kw;
    IF r.rate IS NULL THEN
      v_cfree := v_cfree || 0::numeric;
    ELSE
      v_rate := GREATEST(r.rate, 1);
      v_dur  := r.kwh / v_rate * 60.0;
      v_cfree := v_cfree || v_dur;
      FOR h IN 1 .. LEAST(p_horizon_steps, ceil(v_dur / p_step_min)::int) LOOP
        v_hi := LEAST(v_dur, h * p_step_min);
        IF v_hi > (h - 1) * p_step_min THEN
          v_active[h] := v_active[h] + v_rate * (v_hi - (h - 1) * p_step_min) / p_step_min;
        END IF;
      END LOOP;
    END IF;
  END LOOP;

  -- the queue: the fleet waiting on site now, then the returns at their ETAs
  FOR r IN
    -- 0601 (G311): a job charges at the rate its battery accepts from its state of charge, never above 0444's
    SELECT q.kwh, q.rel, LEAST(q.inlet, public.ottoq_queue_job_inlet_kw(q.vid, q.soc)) AS inlet, q.kind FROM (
      SELECT GREATEST(0,(COALESCE(v.target_soc, public.ottoq_default_target_soc())-v.current_soc)/100.0
                        *COALESCE(v.battery_capacity_kwh,75)) AS kwh,
             0::numeric AS rel, COALESCE(v.inlet_max_kw,150)::numeric AS inlet, 'on_site'::text AS kind,
             v.current_soc AS soc, v.id AS vid
        FROM vehicles v
       WHERE v.home_depot_id = p_depot_id
         AND v.current_state IN ('arrived_at_gate','staged_awaiting_service')
         AND v.current_soc IS NOT NULL
         AND v.current_soc < COALESCE(v.target_soc, public.ottoq_default_target_soc())
         AND NOT EXISTS (SELECT 1 FROM ocpp_sessions s
                          WHERE s.vehicle_id = v.id AND s.status = 'active' AND s.sim_run_id = p_sim_run_id)
      UNION ALL
      SELECT GREATEST(0,(COALESCE(v.target_soc, public.ottoq_default_target_soc())-COALESCE(v.current_soc, 30))/100.0
                        *COALESCE(v.battery_capacity_kwh,75)),
             GREATEST(0, EXTRACT(EPOCH FROM (d.scheduled_return_at - p_sim_clock)) / 60.0),
             COALESCE(v.inlet_max_kw,150)::numeric, 'returning', COALESCE(v.current_soc, 30), v.id
        FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id
       WHERE d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning')
         AND d.scheduled_return_at IS NOT NULL
         AND d.scheduled_return_at <= p_sim_clock + (p_horizon_steps * p_step_min) * interval '1 min'
         AND d.scheduled_return_at >  p_sim_clock - interval '30 min'
         AND v.current_state NOT IN ('arrived_at_gate','staged_awaiting_service','charging_dcfc','charging_l2')
    ) q
    WHERE q.kwh > 0
    ORDER BY q.rel, q.soc, q.vid
  LOOP
    v_jkwh := v_jkwh || r.kwh; v_jrel := v_jrel || r.rel; v_jin := v_jin || r.inlet;
    IF r.kind = 'on_site' THEN
      pending_n := pending_n + 1; pending_kwh := pending_kwh + r.kwh;
    ELSE
      returning_n := returning_n + 1;
    END IF;
  END LOOP;

  SELECT * INTO v_q FROM public.ottoq_ev_queue_schedule(v_ckw, v_cfree, v_jkwh, v_jrel, v_jin, p_step_min, p_horizon_steps);
  v_ql := v_q.load_kw;
  load_kw := v_active;
  FOR h IN 1 .. p_horizon_steps LOOP
    load_kw[h] := load_kw[h] + COALESCE(v_ql[h], 0);
  END LOOP;
  chargers_n := COALESCE(array_length(v_ckw, 1), 0);
  unplaced_n := v_q.unplaced;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_energy_orchestrate(p_sim_run_id uuid, p_depot_id uuid, p_sim_clock timestamp with time zone, p_tick_seq bigint)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_service_max numeric; v_se RECORD; v_lmp numeric; v_bess RECORD;
  v_base_load numeric; v_solar numeric; v_ev numeric; v_net_load numeric;
  v_demand_target numeric; v_bess_dispatch numeric := 0; v_charge_cap numeric;
  v_expensive boolean; v_forecast_kw numeric; v_wave_incoming boolean;
  v_dr_cap numeric; v_dr_active boolean; v_solar_surplus numeric; v_tempok boolean;
  v_mode text := 'idle';
  v_soc numeric; v_floor numeric; v_ceil numeric; v_maxdis numeric; v_maxchg numeric;
  v_uncertainty numeric := 0; v_reserve_floor numeric;
  v_seed bigint; v_desired_ev numeric; v_recharge_ceiling numeric;
  v_mpc_follow boolean := false; v_plan RECORD; v_step int; v_mpc_setpoint numeric := NULL;
  v_reserve_shave boolean := false;
  v_day_plan jsonb := NULL;   /* 0435 */
BEGIN
  SELECT service_max_kw INTO v_service_max FROM depots WHERE id = p_depot_id;
  IF v_service_max IS NULL THEN RETURN NULL; END IF;
  v_seed := abs(hashtextextended(COALESCE((SELECT random_seed::text FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id), '42'), 42));

  SELECT building_load_kw, lighting_load_kw, solar_generation_kw, total_ev_charging_kw
    INTO v_se FROM site_energy_snapshots
   WHERE depot_id = p_depot_id AND sim_run_id = p_sim_run_id ORDER BY timestamp DESC LIMIT 1;
  v_base_load := COALESCE(v_se.building_load_kw,0) + COALESCE(v_se.lighting_load_kw,0);
  v_solar     := COALESCE(v_se.solar_generation_kw,0);

  SELECT COALESCE(SUM(
    ottoq_sim_compute_charge_rate(
      p_soc_pct := v.current_soc,
      p_battery_temp_c := COALESCE(s.ambient_temp_c,22) + 5 + ottoq_sim_seeded_random(v_seed,'btemp:'||s.vehicle_id::text)*8 + LEAST(15, EXTRACT(EPOCH FROM (p_sim_clock - s.started_at))/600.0*5),
      p_ambient_temp_c := COALESCE(s.ambient_temp_c,22), p_charger_max_kw := ch.max_kw,
      p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
      p_battery_soh_pct := COALESCE((v.config->>'battery_soh_pct')::numeric,95),
      p_noise_seed := v_seed, p_noise_salt := s.vehicle_id::text||':'||p_sim_clock::text)
    / GREATEST(0.2, ottoq_profile_rate_mult(p_sim_run_id,'charge_time'))
  ),0) INTO v_desired_ev
  FROM ocpp_sessions s JOIN stalls st ON st.id = s.stall_id
  JOIN ottoq_ocpp_chargers ch ON ch.charger_id = st.ocpp_charger_id
  JOIN vehicles v ON v.id = s.vehicle_id
  WHERE s.status='active' AND s.id_token LIKE 'TWIN-%'
    AND COALESCE(s.sim_run_id,'00000000-0000-0000-0000-000000000000'::uuid)
      = COALESCE(p_sim_run_id,'00000000-0000-0000-0000-000000000000'::uuid)
    AND st.depot_id = p_depot_id;

  v_ev        := GREATEST(COALESCE(v_se.total_ev_charging_kw,0), COALESCE(v_desired_ev,0));
  v_net_load  := v_base_load + v_ev - v_solar;
  v_solar_surplus := GREATEST(0, v_solar - (v_base_load + v_ev));

  SELECT lmp_usd_per_mwh INTO v_lmp FROM ottoq_grid_snapshots
   WHERE sim_run_id = p_sim_run_id ORDER BY sim_clock_at DESC LIMIT 1;
  v_lmp := COALESCE(v_lmp, 40);  v_expensive := v_lmp > 60;

  SELECT current_soc_pct, soc_min_floor_pct, soc_max_ceiling_pct, max_discharge_kw, max_charge_kw,
         current_temperature_c, temperature_max_c
    INTO v_bess FROM ottoq_bess_units WHERE depot_id = p_depot_id LIMIT 1;
  v_tempok := COALESCE(v_bess.current_temperature_c, 25) < COALESCE(v_bess.temperature_max_c, 50) - 2;
  v_soc := v_bess.current_soc_pct; v_floor := COALESCE(v_bess.soc_min_floor_pct,10);
  v_ceil := COALESCE(v_bess.soc_max_ceiling_pct,90);
  v_maxdis := COALESCE(v_bess.max_discharge_kw,500); v_maxchg := COALESCE(v_bess.max_charge_kw,500);
  v_uncertainty := COALESCE(ottoq_forecast_uncertainty(p_sim_run_id, p_depot_id, p_sim_clock), 0);
  -- 0797 (G517): the uncertainty's weight is a dial (20 = as before), one rule with the day plan and the target
  v_reserve_floor := v_floor + v_uncertainty
                     * GREATEST(0, COALESCE(ottoq_policy_get(p_sim_run_id, 'bess_reserve_uncertainty_weight', 20), 20));

  v_demand_target := v_service_max * (CASE WHEN v_expensive THEN ottoq_policy_get(p_sim_run_id,'energy_demand_factor_expensive',0.35) ELSE ottoq_policy_get(p_sim_run_id,'energy_demand_factor_peak',0.50) END);

  -- FR-1b: causal reserve-aware water-fill target (robust, in-twin, self-correcting each tick)
  IF ottoq_policy_get(p_sim_run_id, 'energy_reserve_shave', 0) >= 0.5 THEN
    /* 0435: the day plan replaces the 8-hour water-fill as this switch's implementation; a failed plan is
       logged and falls back to the water-fill, which bess_day_plan_enabled = 0 selects outright. */
    IF ottoq_policy_get(p_sim_run_id, 'bess_day_plan_enabled', 1) >= 0.5 THEN
      BEGIN
        v_day_plan := public.ottoq_bess_day_plan(p_sim_run_id, p_depot_id, p_sim_clock, v_net_load);
      EXCEPTION WHEN OTHERS THEN
        v_day_plan := jsonb_build_object('ok', false, 'error', SQLERRM);
      END;
    END IF;
    IF COALESCE((v_day_plan->>'ok')::boolean, false) THEN
      v_demand_target := (v_day_plan->>'level_kw')::numeric;
    ELSE
      v_demand_target := COALESCE(ottoq_bess_reserve_target(p_sim_run_id, p_depot_id, p_sim_clock, 16, 30), v_demand_target);
    END IF;
    v_reserve_shave := true;
  END IF;

  v_recharge_ceiling := 0.40 * v_demand_target;   -- recharge only in deep valleys, never near a billable peak

  SELECT required_load_cap_kw INTO v_dr_cap FROM ottoq_dr_calls
   WHERE COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)  /* 0136 */
     AND depot_id = p_depot_id AND call_status IN ('active','issued') AND expires_at > p_sim_clock
   ORDER BY required_load_cap_kw ASC, dr_call_id LIMIT 1;
  v_dr_active := v_dr_cap IS NOT NULL;
  IF v_dr_active THEN v_demand_target := LEAST(v_demand_target, v_dr_cap); END IF;

  SELECT predicted_charge_kw INTO v_forecast_kw FROM ottoq_predict_arrivals(p_depot_id, p_sim_clock, p_sim_run_id, 60);
  v_forecast_kw := COALESCE(v_forecast_kw, 0);
  v_wave_incoming := v_forecast_kw > v_demand_target * 0.4;

  -- FR-1: frontier MPC plan-follow (gated; falls through to heuristic if no fresh plan/step)
  IF ottoq_policy_get(p_sim_run_id, 'energy_mpc_follow', 0) >= 0.5
     -- 0799 (G519): a live demand-response call is the day plan's to answer (discharge_dr); an outside plan made before
     -- the call does not know it, so plan-follow waits for the call to end
     AND NOT v_dr_active THEN
    SELECT bess_setpoint_kw, plan_start_clock, tick_minutes, horizon_steps
      INTO v_plan FROM ottoq_energy_plan
     WHERE sim_run_id = p_sim_run_id AND depot_id = p_depot_id AND plan_state = 'ready'
       AND array_length(bess_setpoint_kw,1) > 0
     ORDER BY created_at DESC LIMIT 1;
    IF FOUND THEN
      v_step := floor(EXTRACT(EPOCH FROM (p_sim_clock - v_plan.plan_start_clock)) / (v_plan.tick_minutes*60.0))::int;
      IF v_step >= 0 AND v_step < v_plan.horizon_steps AND v_step+1 <= array_length(v_plan.bess_setpoint_kw,1)
         -- 0799 (G519): a plan is followed only while fresh; a staler one, or none, falls back to the day plan
         AND v_step < GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id, 'energy_mpc_max_plan_age_steps', 3), 3)) THEN
        v_mpc_setpoint := v_plan.bess_setpoint_kw[v_step+1];
        v_mpc_follow := true;
      END IF;
    END IF;
  END IF;

  IF NOT v_tempok OR v_soc IS NULL THEN
    v_bess_dispatch := 0; v_mode := 'thermal_hold';
  ELSIF v_mpc_follow THEN
    v_bess_dispatch := GREATEST(-v_maxchg, LEAST(v_maxdis, v_mpc_setpoint));
    IF v_bess_dispatch > 0 AND v_soc <= v_reserve_floor + 3 THEN v_bess_dispatch := 0; END IF;
    IF v_bess_dispatch < 0 AND v_soc >= v_ceil - 1 THEN v_bess_dispatch := 0; END IF;
    v_mode := 'mpc_follow';
  ELSIF COALESCE((v_day_plan->>'ok')::boolean, false) THEN
    /* 0435: the level (DR-clamped above) is defended against the ACTUAL net load; arbitrage and recharge
       are the plan's, and a live DR call overrides both, reserve included. */
    IF v_net_load > v_demand_target AND v_soc > v_reserve_floor + 3 THEN
      v_bess_dispatch := LEAST(v_maxdis, v_net_load - v_demand_target
                         + CASE WHEN v_dr_active THEN 0 ELSE COALESCE((v_day_plan->>'arb_now_kw')::numeric, 0) END);
      v_mode := CASE WHEN v_dr_active THEN 'discharge_dr' ELSE 'plan_defend_level' END;
    ELSIF NOT v_dr_active AND COALESCE((v_day_plan->>'arb_now_kw')::numeric, 0) > 0 AND v_soc > v_reserve_floor + 3 THEN
      v_bess_dispatch := LEAST(v_maxdis, (v_day_plan->>'arb_now_kw')::numeric, GREATEST(0, v_net_load));
      v_mode := 'plan_arbitrage';
    ELSIF NOT v_dr_active AND COALESCE((v_day_plan->>'charge_now_kw')::numeric, 0) > 0 AND v_soc < v_ceil - 3 THEN
      v_bess_dispatch := -LEAST(v_maxchg, (v_day_plan->>'charge_now_kw')::numeric, GREATEST(0, v_demand_target - v_net_load));
      v_mode := 'plan_charge';
    ELSE
      v_bess_dispatch := 0; v_mode := CASE WHEN v_dr_active THEN 'plan_hold_dr' ELSE 'plan_hold' END;
    END IF;
  ELSIF v_net_load > v_demand_target AND v_soc > v_reserve_floor + 3 THEN
    v_bess_dispatch := LEAST(v_maxdis, v_net_load - v_demand_target);
    v_mode := CASE WHEN v_dr_active THEN 'discharge_dr' WHEN v_reserve_shave THEN 'discharge_reserve_shave' ELSE 'discharge_shave' END;
  ELSIF v_soc < v_ceil - 3 THEN
    IF v_solar_surplus > 5 THEN
      v_bess_dispatch := -LEAST(v_maxchg, v_solar_surplus);
      v_mode := 'charge_solar_capture';
    ELSIF NOT v_expensive AND NOT v_wave_incoming AND v_net_load < v_recharge_ceiling THEN
      v_bess_dispatch := -LEAST(v_maxchg, GREATEST(0, v_recharge_ceiling - v_net_load));
      v_mode := 'charge_offpeak_reserve';
    ELSE
      v_bess_dispatch := 0; v_mode := 'hold_reserve';
    END IF;
  ELSE
    v_bess_dispatch := 0; v_mode := 'idle';
  END IF;

  v_charge_cap := GREATEST(50, v_demand_target - v_base_load + v_solar + v_bess_dispatch);
  /* 0435: in plan mode EV headroom up to the level is the fleet's; battery charging yields, not the fleet */
  IF COALESCE((v_day_plan->>'ok')::boolean, false) THEN
    v_charge_cap := GREATEST(50, v_demand_target - v_base_load + v_solar + GREATEST(v_bess_dispatch, 0));
  END IF;

  INSERT INTO ottoq_energy_commands (sim_run_id, depot_id, tick_seq, issued_at, source, command_type, setpoint_kw, horizon_min, reason)
  VALUES
   (p_sim_run_id, p_depot_id, p_tick_seq, p_sim_clock, 'otto_q', 'charge_cap_kw', round(v_charge_cap,1), 15,
     jsonb_build_object('advisory', true, 'demand_target', round(v_demand_target,0), 'base_load', round(v_base_load,0),
                        'solar', round(v_solar,0), 'desired_ev_kw', round(v_desired_ev,0), 'lmp_usd_mwh', v_lmp, 'expensive', v_expensive,
                        'dr_active', v_dr_active, 'dr_cap_kw', v_dr_cap, 'forecast_charge_kw', round(v_forecast_kw,0))),
   (p_sim_run_id, p_depot_id, p_tick_seq, p_sim_clock, CASE WHEN v_mpc_follow THEN 'otto_q_mpc' ELSE 'otto_q' END, 'bess_setpoint_kw', round(v_bess_dispatch,1), 35,
     jsonb_build_object('mode', v_mode, 'soc_pct', v_soc, 'temp_c', v_bess.current_temperature_c,
                        'lmp_usd_mwh', v_lmp, 'solar_surplus_kw', round(v_solar_surplus,0),
                        'net_load_kw', round(v_net_load,0), 'demand_target_kw', round(v_demand_target,0), 'recharge_ceiling_kw', round(v_recharge_ceiling,0),
                        'desired_ev_kw', round(v_desired_ev,0), 'forecast_charge_kw', round(v_forecast_kw,0),
                        'reserve_shave', v_reserve_shave,
                        'mpc_setpoint_kw', CASE WHEN v_mpc_follow THEN round(v_mpc_setpoint,1) END, 'mpc_step', v_step)
     || CASE WHEN v_day_plan IS NOT NULL THEN jsonb_build_object('day_plan', v_day_plan - 'forecast' - 'discharge_plan_kw'
                                                      -- 0477 (G211): a wall-clock solve time is not a decision, and the energy atom hashes this reason
                                                      - 'solve_ms')
             ELSE '{}'::jsonb END);   /* 0435 */
  /* 0442 (G9, G168): the plan the battery just acted on is the site's forward schedule. Publish it as the
     site_power ServiceProfile, superseding the last one. Plan mode only, so no certification arm publishes;
     a failed publication is a warning, never a stopped tick. */
  IF COALESCE((v_day_plan->>'ok')::boolean, false) AND NOT v_mpc_follow THEN
    BEGIN
      PERFORM public.ottoq_publish_day_plan(p_sim_run_id, p_depot_id, p_sim_clock, p_tick_seq, v_day_plan,
                                            round(v_bess_dispatch, 1), round(v_charge_cap, 1));
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0442: day plan publication failed at tick %: %', p_tick_seq, SQLERRM;
    END;
  END IF;
  /* 0803 (B1): the battery forecast's evidence, one row a tick while bess_forecast_learning is on: the plan the battery
     just acted on, its forecast inputs and the site snapshot it read (ottoq_bess_forecast_log). An estimate's data (rule
     10): it changes no decision, and a failure is a warning, never a stopped tick. */
  IF ottoq_policy_get(p_sim_run_id, 'bess_forecast_learning', 0) >= 0.5 THEN
    BEGIN
      PERFORM public.ottoq_bess_forecast_log_tick(p_sim_run_id, p_depot_id, p_sim_clock, p_tick_seq, v_day_plan);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0803: the battery forecast log failed at tick %: %', p_tick_seq, SQLERRM;
    END;
  END IF;
  /* 0804 (B1): ask the battery planner for the next plan, on the learned forecast and the plan just solved, every
     bess_planner_every_ticks ticks; the battery follows a landed plan only where energy_mpc_follow is on (0799). It moves
     only the battery, and a failure is a warning, never a stopped tick. */
  IF ottoq_policy_get(p_sim_run_id, 'bess_planner_enabled', 0) >= 0.5
     AND COALESCE(p_tick_seq, 0) % GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id, 'bess_planner_every_ticks', 1), 1))::int = 0 THEN
    BEGIN
      PERFORM public.ottoq_bess_planner_fire(p_sim_run_id, p_depot_id, p_sim_clock, p_tick_seq, v_day_plan,
                                             v_net_load, GREATEST(0, v_net_load - v_bess_dispatch), v_bess_dispatch);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0804: the battery planner was not asked at tick %: %', p_tick_seq, SQLERRM;
    END;
  END IF;
  RETURN round(v_charge_cap,1);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_decision_options(p_sim_run_id uuid, p_vehicle_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  /* 0590. What each of one car's charger decisions had to choose from: rebuilt from the frame that tick decided on
     (ottoq_decision_snapshots), through the assigner's own gates and its own ranking, and checked against what the engine
     actually did. Read-only. See the migration header. */
  WITH car AS (
    -- the inputs twin.ottoq_sim_start_charge_session plans a charge with
    SELECT v.id, v.inlet_max_kw, v.battery_capacity_kwh, v.target_soc,
           COALESCE(CASE WHEN v.config->>'battery_soh_pct' ~ '^[0-9]+(\.[0-9]+)?$'
                         THEN (v.config->>'battery_soh_pct')::numeric END, 95) AS soh
      FROM public.vehicles v
     WHERE v.id = p_vehicle_id),
  dec AS (
    SELECT d.decision_seq, d.tick_seq, d.sim_clock, d.snapshot_id, d.outcome_status, d.l2_engine,
           d.enacted_action, d.context_frame,
           COALESCE(NULLIF(d.context_frame->>'now_ts', '')::timestamptz, d.sim_clock) AS clk,
           lag(d.outcome_status) OVER (ORDER BY d.decision_seq) AS prev_outcome
      FROM public.ottoq_decisions d
     WHERE d.sim_run_id = p_sim_run_id AND d.entity_id = p_vehicle_id
       AND d.action_context = 'stall_assignment'),
  pick AS (
    -- every pick, and the first tick of every wait
    SELECT dec.decision_seq, dec.tick_seq, dec.sim_clock, dec.clk, dec.outcome_status, dec.l2_engine,
           dec.enacted_action->>'stall_id' AS chosen,
           dec.enacted_action->'rationale' AS r,
           COALESCE(CASE WHEN dec.enacted_action->'rationale'->>'soc' ~ '^-?[0-9]+(\.[0-9]+)?$'
                         THEN (dec.enacted_action->'rationale'->>'soc')::numeric END,
                    CASE WHEN dec.context_frame->>'current_soc' ~ '^-?[0-9]+(\.[0-9]+)?$'
                         THEN (dec.context_frame->>'current_soc')::numeric END) AS soc,
           COALESCE(dec.enacted_action->'rationale'->>'inlet', dec.context_frame->>'inlet_type') AS inlet,
           sn.frame,
           COALESCE(sn.frame->'selector' ? 'facts_version', false) AS has_facts
      FROM dec
      LEFT JOIN public.ottoq_decision_snapshots sn ON sn.snapshot_id = dec.snapshot_id
     WHERE (dec.outcome_status = 'enacted' AND dec.enacted_action->>'verb' = 'assign_stall')
        OR (dec.outcome_status = 'noop_no_candidate' AND dec.prev_outcome IS DISTINCT FROM 'noop_no_candidate')),
  opt AS (
    -- the assigner's candidate set (ottoq_l2_propose_stall_assignment, seat 0), gate for gate, read from the frame
    SELECT p.decision_seq, st->>'id' AS stall_id, s.id AS sid, s.stall_code, st->>'type' AS kind,
           COALESCE((st->>'connector_max_kw')::numeric, 50) AS kw, c.max_kw AS charger_kw,
           COALESCE(st->>'reserved_by' = p_vehicle_id::text, false) AS booked,
           s.relative_y,
           LEAST(COALESCE((st->>'connector_max_kw')::numeric, 50), COALESCE(car.inlet_max_kw, 250))
             * CASE WHEN COALESCE((st->>'connector_max_kw')::numeric, 50) <= 50 THEN 1.0
                    WHEN p.soc < 55 THEN 0.85 WHEN p.soc < 75 THEN 0.55 ELSE 0.30 END AS eff_kw
      FROM pick p
      CROSS JOIN car
      CROSS JOIN LATERAL jsonb_array_elements(COALESCE(p.frame->'stalls', '[]'::jsonb)) st
      LEFT JOIN public.stalls s ON s.id::text = st->>'id'
      LEFT JOIN public.ottoq_ocpp_chargers c ON c.charger_id::text = st->>'ocpp_charger_id'
     WHERE p.has_facts
       AND st->>'type' IN ('dcfc', 'l2')
       AND st->>'vehicle_id' IS NULL
       AND st->>'ocpp_charger_id' IS NOT NULL
       AND st->>'charger_state' = 'Available'
       AND COALESCE((st->>'charger_fresh')::boolean, false)
       AND (st->>'reserved_by' IS NULL OR st->>'reserved_by' = p_vehicle_id::text
            OR NULLIF(st->>'reservation_expires_at', '')::timestamptz <= p.clk)
       AND (st->>'calendar_held_by' IS NULL OR st->>'calendar_held_by' = p_vehicle_id::text)
       AND p.soc < LEAST(COALESCE(car.target_soc, public.ottoq_default_target_soc()),
                         public.ottoq_target_soc_cap(st->>'type', p.clk)) - 0.5
       AND (p.inlet IS NULL OR st->>'connector_type' = p.inlet
            OR (st->>'connector_type' = 'Multi' AND COALESCE(st->'supported_inlet_types', '[]'::jsonb) ? p.inlet)
            OR (st->>'connector_type' = 'NACS' AND p.inlet IN ('NACS', 'Tesla_Proprietary')))
       -- a charger taken earlier in the same tick is not an option for a car decided later in it
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_decisions e
                        WHERE e.sim_run_id = p_sim_run_id AND e.tick_seq = p.tick_seq
                          AND e.decision_seq < p.decision_seq AND e.outcome_status = 'enacted'
                          AND e.enacted_action->>'stall_id' = st->>'id')),
  ranked AS (
    -- the assigner's own ORDER BY: fits the power limit (when it prefers a fit), booked for this car, the kind it
    -- wants, first in its row
    SELECT o.*,
           (COALESCE(p.r->>'held_for_wanted', '-') = '-'
            AND (NOT COALESCE(p.r->>'headroom_kw' ~ '^-?[0-9]+(\.[0-9]+)?$', false)
                 OR o.eff_kw <= (p.r->>'headroom_kw')::numeric)) AS k_fit,
           COALESCE(o.kind = p.r->>'wanted_type', false) AS k_kind,
           row_number() OVER (PARTITION BY o.decision_seq ORDER BY
             (COALESCE(p.r->>'held_for_wanted', '-') = '-'
              AND (NOT COALESCE(p.r->>'headroom_kw' ~ '^-?[0-9]+(\.[0-9]+)?$', false)
                   OR o.eff_kw <= (p.r->>'headroom_kw')::numeric)) DESC,
             o.booked DESC,
             COALESCE(o.kind = p.r->>'wanted_type', false) DESC,
             o.relative_y ASC NULLS LAST, o.sid) AS rk,
           count(*) OVER (PARTITION BY o.decision_seq) AS n
      FROM opt o JOIN pick p USING (decision_seq)),
  choice AS (
    SELECT p.*, t.stall_id AS top_id, t.k_fit AS t_fit, t.booked AS t_booked, t.k_kind AS t_kind,
           u.stall_id AS second_id, u.k_fit AS u_fit, u.booked AS u_booked, u.k_kind AS u_kind,
           COALESCE(t.n, 0) AS n_opts, kc.n_fast, kc.n_standard,
           CASE WHEN NOT p.has_facts THEN NULL
                WHEN p.outcome_status = 'enacted' THEN COALESCE(t.stall_id = p.chosen, false)
                ELSE t.stall_id IS NULL END AS agrees
      FROM pick p
      LEFT JOIN ranked t ON t.decision_seq = p.decision_seq AND t.rk = 1
      LEFT JOIN ranked u ON u.decision_seq = p.decision_seq AND u.rk = 2
      LEFT JOIN LATERAL (SELECT count(*) FILTER (WHERE k.kind = 'dcfc') AS n_fast,
                                count(*) FILTER (WHERE k.kind = 'l2') AS n_standard
                           FROM ranked k WHERE k.decision_seq = p.decision_seq) kc ON true)
  SELECT jsonb_build_object(
    'contract', 'ottoq_decision_options/0590',
    'sim_run_id', p_sim_run_id,
    'vehicle_id', p_vehicle_id,
    'choices', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'decision_seq', ch.decision_seq,
        'tick_seq', ch.tick_seq,
        'at', ch.sim_clock,
        'outcome', ch.outcome_status,
        'engine', ch.l2_engine,
        'chosen', CASE WHEN ch.outcome_status = 'enacted' THEN
                    (SELECT jsonb_build_object('stall_id', s.id, 'stall_code', s.stall_code, 'kind', s.stall_type)
                       FROM public.stalls s WHERE s.id::text = ch.chosen) END,
        -- the frame's own vehicle-blind verdicts, at the start of the tick
        'depot', CASE WHEN ch.has_facts THEN jsonb_build_object(
                    'free_fast', (SELECT count(*) FROM jsonb_array_elements(ch.frame->'stalls') st
                                   WHERE st->>'type' = 'dcfc' AND COALESCE((st->>'offerable')::boolean, false)),
                    'free_standard', (SELECT count(*) FROM jsonb_array_elements(ch.frame->'stalls') st
                                       WHERE st->>'type' = 'l2' AND COALESCE((st->>'offerable')::boolean, false)),
                    'cars_waiting', (SELECT count(*) FROM jsonb_array_elements(ch.frame->'vehicles') vv
                                      WHERE vv->>'state' IN ('arrived_at_gate', 'staged_awaiting_service')),
                    'waiting_for_charge', (SELECT count(*) FROM jsonb_array_elements(ch.frame->'vehicles') vv
                                            WHERE vv->>'state' IN ('arrived_at_gate', 'staged_awaiting_service')
                                              AND vv->>'svc_step' = 'need_charge')) END,
        'car', jsonb_build_object(
                 'soc', ch.soc,
                 'wanted_kind', ch.r->>'wanted_type',
                 -- the assigner's own rule: a fast charger when the battery is under 45% or the car is due out now
                 'why_wanted', CASE WHEN ch.r->>'wanted_type' = 'dcfc' AND ch.soc < 45 THEN 'low_battery'
                                    WHEN ch.r->>'wanted_type' = 'dcfc' AND ch.r->>'urgency' = 'immediate_dispatch' THEN 'due_now'
                                    WHEN ch.r->>'wanted_type' = 'l2' THEN 'enough_battery' END),
        -- the rebuild's own check: its first pick is the engine's pick (or, for a wait, it finds nothing either)
        'agrees', ch.agrees,
        -- counted only where the rebuild reproduces the engine; otherwise unknown, never a guess
        'options_found', CASE WHEN ch.agrees THEN ch.n_opts END,
        -- of those, how many of each kind: says whether a car that got the other kind had its wanted kind to take
        'options_by_kind', CASE WHEN ch.agrees THEN jsonb_build_object('dcfc', ch.n_fast, 'l2', ch.n_standard) END,
        'why', CASE WHEN ch.agrees AND ch.outcome_status = 'enacted' THEN
                 CASE WHEN ch.l2_engine = 'reservation_honoured' THEN 'booked'
                      WHEN ch.l2_engine = 'deterministic_v1' AND NOT COALESCE(ch.r ? 'seat', false) THEN
                        CASE WHEN ch.second_id IS NULL THEN 'only_option'
                             WHEN ch.t_fit IS DISTINCT FROM ch.u_fit THEN 'power_limit'
                             WHEN ch.t_booked IS DISTINCT FROM ch.u_booked THEN 'booked'
                             WHEN ch.t_kind IS DISTINCT FROM ch.u_kind THEN 'wanted_kind'
                             ELSE 'row_order' END END END,
        'downgrade', COALESCE((ch.r->>'power_downgrade')::boolean, false),
        -- the first three options, each with the minutes its charge would take from that moment: the same call, with
        -- the same inputs, twin.ottoq_sim_start_charge_session makes when it opens a charge leg
        'options', CASE WHEN ch.agrees AND ch.outcome_status = 'enacted' THEN (
            SELECT jsonb_agg(jsonb_build_object(
                     'rank', k.rk, 'stall_code', k.stall_code, 'kind', k.kind, 'kw', k.kw,
                     'chosen', k.stall_id = ch.chosen,
                     'charge_min', public.ottoq_estimate_charge_minutes(
                         ch.soc,
                         LEAST(COALESCE(car.target_soc, public.ottoq_default_target_soc()),
                               public.ottoq_target_soc_cap(k.kind, ch.clk, p_sim_run_id)),
                         COALESCE(k.charger_kw, k.kw), car.inlet_max_kw, car.battery_capacity_kwh,
                         COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, ch.clk), 20) + 5
                           + twin.ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10,
                         car.soh,
                         GREATEST(0.2, public.ottoq_profile_rate_mult(p_sim_run_id, 'charge_time'))))
                   ORDER BY k.rk)
              FROM ranked k CROSS JOIN car
             WHERE k.decision_seq = ch.decision_seq AND k.rk <= 3) END)
        ORDER BY ch.decision_seq)
        FROM choice ch), '[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_depot_cards(p_depot_id uuid, p_fleet_operator_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
WITH run AS (
  SELECT sim_run_id, sim_clock_current, status AS run_status
  FROM ottoq_sim_runs
  WHERE depot_id = p_depot_id
    AND status IN ('running','paused')
  ORDER BY started_at DESC
  LIMIT 1
),
veh AS (
  SELECT v.id, v.display_name, v.make, v.model,
         v.fleet_operator_id, f.name AS operator_name,
         v.current_state::text AS state, v.current_soc, v.target_soc,
         v.current_stall_id
  FROM vehicles v
  LEFT JOIN fleet_operators f ON f.id = v.fleet_operator_id
  WHERE v.current_depot_id = p_depot_id
    AND (p_fleet_operator_id IS NULL OR v.fleet_operator_id = p_fleet_operator_id)
),
card AS (
  SELECT vh.id AS vehicle_id,
         (SELECT to_jsonb(n) - 'meta'
            FROM ottoq_visit_needs n
           WHERE n.vehicle_id = vh.id AND n.sim_run_id = r.sim_run_id
           ORDER BY n.created_at DESC LIMIT 1)               AS need,
         (SELECT i.itinerary_id
            FROM ottoq_vehicle_itineraries i
           WHERE i.vehicle_id = vh.id AND i.sim_run_id = r.sim_run_id
             AND i.status = 'active'
           ORDER BY i.sim_created_at DESC LIMIT 1)           AS itinerary_id
  FROM veh vh CROSS JOIN run r
),
seq AS (
  SELECT c.vehicle_id,
         jsonb_agg(s.step ORDER BY s.ord) AS steps
  FROM card c
  CROSS JOIN LATERAL (
    (SELECT l.seq AS ord, jsonb_build_object(
        'seq', l.seq, 'leg_type', l.leg_type, 'atom', l.duration_basis->>'atom', 'status', 'done',
        /* 1.5 (0592): the station this step is at */
        'to_stall_code', (SELECT st.stall_code FROM stalls st WHERE st.id = l.to_stall_id),
        'to_stall_kind', (SELECT st.stall_kind::text FROM stalls st WHERE st.id = l.to_stall_id),
        'planned_start', l.planned_start_sim, 'planned_end', l.planned_end_sim,
        'actual_start', l.actual_start_sim,  'actual_end', l.actual_end_sim) AS step
       FROM ottoq_itinerary_legs l
      WHERE l.itinerary_id = c.itinerary_id AND l.status = 'done'
      ORDER BY l.seq DESC LIMIT 12)
    UNION ALL
    (SELECT l.seq, jsonb_build_object(
        'seq', l.seq, 'leg_type', l.leg_type, 'atom', l.duration_basis->>'atom', 'status', 'current',
        'to_stall_code', (SELECT st.stall_code FROM stalls st WHERE st.id = l.to_stall_id),
        'to_stall_kind', (SELECT st.stall_kind::text FROM stalls st WHERE st.id = l.to_stall_id),
        'planned_start', l.planned_start_sim, 'planned_end', l.planned_end_sim,
        'actual_start', l.actual_start_sim,
        /* 0507 (G232), 0509 (G238): when the step will end. A running charge ends when the charge physics says it
           will from the car's SoC now; any other step when it started plus its planned duration. */
        'expected_end', CASE WHEN eta.min_left IS NOT NULL
                             THEN (SELECT sim_clock_current FROM run) + make_interval(secs => eta.min_left * 60)
                             WHEN l.actual_start_sim IS NOT NULL AND l.planned_duration_s IS NOT NULL
                             THEN l.actual_start_sim + make_interval(secs => l.planned_duration_s)
                             ELSE l.planned_end_sim END,
        'eta_source', CASE WHEN eta.min_left IS NOT NULL THEN 'charge_physics' ELSE 'plan' END,
        'over_plan_min', CASE WHEN l.actual_start_sim IS NOT NULL AND l.planned_duration_s IS NOT NULL
                               AND (SELECT sim_clock_current FROM run) > l.actual_start_sim + make_interval(secs => l.planned_duration_s)
                              THEN floor(EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run)
                                     - (l.actual_start_sim + make_interval(secs => l.planned_duration_s)))) / 60)::int END,
        'progress_pct', CASE WHEN eta.min_left IS NOT NULL THEN
             LEAST(100, GREATEST(0, round(
               100.0 * EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - l.actual_start_sim))
                     / NULLIF(EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - l.actual_start_sim))
                              + eta.min_left * 60, 0))))
           ELSE LEAST(100, GREATEST(0, round(
           100.0 * EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - l.actual_start_sim))
                 / NULLIF(l.planned_duration_s,0)))) END)
       FROM ottoq_itinerary_legs l
       /* 0509 (G238): the minutes left on the car's running charge. The planner's charge model from the SoC now to the
          target, scaled by how this session has actually run against the same model: the minutes it has taken over
          the minutes the model gives for the SoC it has gained (1 until it has gained 2 points; held in [0.5, 5]). */
       LEFT JOIN LATERAL (
         SELECT public.ottoq_estimate_charge_minutes(
                  x.soc_now, x.target, x.charger_kw, x.inlet_kw, x.pack_kwh, x.temp_c, x.soh, x.ratio) AS min_left
           FROM (
             SELECT y.*,
                    CASE WHEN y.soc_now - y.soc_start >= 2 AND y.model_min_done > 0
                         THEN LEAST(5, GREATEST(0.5, y.elapsed_min / y.model_min_done)) ELSE 1 END AS ratio
               FROM (
                 SELECT v.current_soc AS soc_now, os.soc_start,
                        LEAST(COALESCE(v.target_soc, public.ottoq_default_target_soc()),
                              public.ottoq_target_soc_cap(st.stall_type::text, os.started_at)) AS target,
                        ch.max_kw AS charger_kw, v.inlet_max_kw AS inlet_kw, v.battery_capacity_kwh AS pack_kwh,
                        COALESCE(os.ambient_temp_c, 22) + 5 AS temp_c,
                        COALESCE((v.config->>'battery_soh_pct')::numeric, 95) AS soh,
                        EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - os.started_at)) / 60 AS elapsed_min,
                        public.ottoq_estimate_charge_minutes(os.soc_start, v.current_soc, ch.max_kw, v.inlet_max_kw,
                          v.battery_capacity_kwh, COALESCE(os.ambient_temp_c, 22) + 5,
                          COALESCE((v.config->>'battery_soh_pct')::numeric, 95), 1.0) AS model_min_done
                   FROM ocpp_sessions os
                   JOIN stalls st ON st.id = os.stall_id
                   JOIN ottoq_ocpp_chargers ch ON ch.charger_id = st.ocpp_charger_id
                   JOIN vehicles v ON v.id = os.vehicle_id
                  WHERE l.leg_type IN ('charge_dcfc','charge_l2')
                    AND os.vehicle_id = l.vehicle_id AND os.sim_run_id = l.sim_run_id AND os.status = 'active'
                  ORDER BY os.started_at DESC LIMIT 1) y) x) eta ON true
      WHERE l.itinerary_id = c.itinerary_id AND l.status = 'active'
      ORDER BY l.seq LIMIT 1)
    UNION ALL
    (SELECT l.seq, jsonb_build_object(
        'seq', l.seq, 'leg_type', l.leg_type, 'atom', l.duration_basis->>'atom', 'status', 'upcoming',
        'to_stall_code', (SELECT st.stall_code FROM stalls st WHERE st.id = l.to_stall_id),
        'to_stall_kind', (SELECT st.stall_kind::text FROM stalls st WHERE st.id = l.to_stall_id),
        'planned_start', l.planned_start_sim, 'planned_end', l.planned_end_sim,
        /* 0506 (G232): a planned start already behind the run's clock is overdue, not ahead */
        'overdue_min', CASE WHEN l.planned_start_sim < (SELECT sim_clock_current FROM run)
                            THEN floor(EXTRACT(EPOCH FROM ((SELECT sim_clock_current FROM run) - l.planned_start_sim)) / 60)::int
                       END)
       FROM ottoq_itinerary_legs l
      WHERE l.itinerary_id = c.itinerary_id AND l.status = 'planned'
      ORDER BY l.seq LIMIT 5)
  ) s(ord, step)
  WHERE c.itinerary_id IS NOT NULL
  GROUP BY c.vehicle_id
),
--: 0460 — reservations of THIS run, for the vehicles in scope.
bk AS (
  SELECT b.booking_id, b.vehicle_id, b.purpose, b.state,
         lower(b.during) AS starts_at, upper(b.during) AS ends_at,
         b.why, b.need_atom, b.booked_by,
         st.stall_code, st.stall_kind::text AS stall_kind
    FROM ottoq_stall_bookings b
    JOIN run r ON r.sim_run_id = b.sim_run_id
    JOIN veh vh ON vh.id = b.vehicle_id
    LEFT JOIN stalls st ON st.id = b.stall_id
   WHERE b.state IN ('held','active')
),
bk_json AS (
  SELECT bk.vehicle_id,
         jsonb_agg(jsonb_build_object(
           'booking_id', bk.booking_id, 'purpose', bk.purpose, 'state', bk.state,
           'stall_code', bk.stall_code, 'stall_kind', bk.stall_kind,
           'starts_at', bk.starts_at, 'ends_at', bk.ends_at,
           'why', bk.why, 'need_atom', bk.need_atom, 'booked_by', bk.booked_by)
           ORDER BY bk.starts_at NULLS LAST) AS items
    FROM bk GROUP BY bk.vehicle_id
),
--: 1.5 (0592) — this visit's bookings OTTO-Q replaced, or let go before use (not by the run stopping).
chg AS (
  SELECT x.vehicle_id,
         jsonb_agg(jsonb_build_object(
           'purpose', x.purpose, 'need_atom', x.need_atom, 'stall_code', x.stall_code, 'stall_kind', x.stall_kind,
           'starts_at', x.starts_at, 'ends_at', x.ends_at, 'state', x.state, 'release_reason', x.release_reason,
           'booked_at', x.booked_at_sim) ORDER BY x.booked_at_sim, x.booking_id) AS items
    FROM (
      SELECT b.vehicle_id, b.booking_id, b.purpose, b.need_atom, b.state, b.release_reason, b.booked_at_sim,
             lower(b.during) AS starts_at, upper(b.during) AS ends_at,
             st.stall_code, st.stall_kind::text AS stall_kind,
             row_number() OVER (PARTITION BY b.vehicle_id ORDER BY b.booked_at_sim DESC, b.booking_id DESC) AS rn
        FROM card c
        JOIN run r ON true
        JOIN ottoq_stall_bookings b ON b.sim_run_id = r.sim_run_id AND b.vehicle_id = c.vehicle_id
                                   AND b.visit_id = (c.need->>'visit_id')::uuid
        LEFT JOIN stalls st ON st.id = b.stall_id
       WHERE b.state = 'superseded'
          OR (b.state = 'released' AND COALESCE(b.release_reason, '') NOT LIKE '%run_stopped%')
    ) x
   WHERE x.rn <= 12
   GROUP BY x.vehicle_id
),
--: 0460 — the newest decision of THIS run per vehicle in scope.
dec AS (
  SELECT DISTINCT ON (d.entity_id)
         d.entity_id AS vehicle_id,
         jsonb_build_object(
           'at',        d.sim_clock,
           'action',    COALESCE(d.resolved_action_context, d.action_context),
           'verb',      COALESCE(d.enacted_action->>'verb', d.proposed_action->>'verb'),
           'outcome',   d.outcome_status,
           'engine',    d.l2_engine,
           'rationale', COALESCE(d.enacted_action->'rationale', d.proposed_action->'rationale')) AS last_decision
    FROM ottoq_decisions d
    JOIN run r ON r.sim_run_id = d.sim_run_id
   WHERE d.entity_type = 'vehicle'
     AND d.entity_id IN (SELECT id FROM veh)
   ORDER BY d.entity_id, d.decision_seq DESC
)
SELECT jsonb_build_object(
  'endpoint', 'ottoq.depot_cards',
  'contract_version', '1.5',
  'depot_id', p_depot_id,
  'fleet_operator_id', p_fleet_operator_id,
  'sim_run_id', (SELECT sim_run_id FROM run),
  'run_status', (SELECT run_status FROM run),
  'sim_clock',  (SELECT sim_clock_current FROM run),
  'vehicles', COALESCE((
     SELECT jsonb_agg(jsonb_build_object(
       'vehicle_id', vh.id,
       'display_name', vh.display_name,
       'oem', vh.make, 'model', vh.model,
       'operator', jsonb_build_object('id', vh.fleet_operator_id, 'name', vh.operator_name),
       'state', vh.state, 'soc', vh.current_soc, 'target_soc', vh.target_soc,
       'stall', CASE WHEN vh.current_stall_id IS NULL THEN NULL ELSE (
          SELECT jsonb_build_object('id', st.id, 'code', st.stall_code, 'kind', st.stall_kind::text)
            FROM stalls st WHERE st.id = vh.current_stall_id) END,
       'reservations', CASE WHEN (SELECT sim_run_id FROM run) IS NULL THEN '[]'::jsonb
                            ELSE COALESCE(bj.items, '[]'::jsonb) END,
       'last_decision', dc.last_decision,
       'plan_changes', CASE WHEN (SELECT sim_run_id FROM run) IS NULL THEN '[]'::jsonb
                            ELSE COALESCE(ch.items, '[]'::jsonb) END,
       'card', CASE WHEN (SELECT sim_run_id FROM run) IS NULL THEN NULL ELSE jsonb_build_object(
          'urgency',         c.need->>'urgency',
          'dispatch_due_at', c.need->>'dispatch_due_at',
          'needs',           COALESCE((
                               SELECT jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                 'svc', a->>'svc', 'status', a->>'status',
                                 'done_at', a->>'done_at', 'must_do', (a->>'must_do')::boolean,
                                 /* 1.4 (0512, G236): who did it, whether it waits on the triage's verdict, the verdict */
                                 'performed_by', a->>'performed_by',
                                 'awaiting_triage', CASE WHEN COALESCE((a->>'confirm_required')::boolean, false)
                                                          AND COALESCE(a->>'status','pending') = 'pending' THEN true END,
                                 'triage_verdict', a->>'triage_verdict',
                                 /* 0758: when the work started and ends, the sim clock, as the engine wrote them */
                                 'started_at', a->>'started_at', 'ends_at', a->>'ends_at')))
                               FROM jsonb_array_elements(c.need->'atoms') a), '[]'::jsonb),
          'steps',           COALESCE(s.steps,'[]'::jsonb),
          'current_step',    (SELECT st FROM jsonb_array_elements(COALESCE(s.steps,'[]'::jsonb)) st
                               WHERE st->>'status'='current' LIMIT 1),
          'next_step',       (SELECT st FROM jsonb_array_elements(COALESCE(s.steps,'[]'::jsonb)) st
                               WHERE st->>'status'='upcoming' LIMIT 1)
       ) END
     ) ORDER BY vh.display_name)
     FROM veh vh
     LEFT JOIN card c     ON c.vehicle_id  = vh.id
     LEFT JOIN seq  s     ON s.vehicle_id  = vh.id
     LEFT JOIN bk_json bj ON bj.vehicle_id = vh.id
     LEFT JOIN dec  dc    ON dc.vehicle_id = vh.id
     LEFT JOIN chg  ch    ON ch.vehicle_id = vh.id
  ), '[]'::jsonb),
  'reservation_ledger', COALESCE((
     SELECT jsonb_object_agg(x.state, x.n) FROM (
       SELECT b.state, count(*) AS n
         FROM ottoq_stall_bookings b
         JOIN run r ON r.sim_run_id = b.sim_run_id
         JOIN veh vh ON vh.id = b.vehicle_id
        GROUP BY b.state) x
  ), '{}'::jsonb)
);
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_start_concurrent_atoms(p_vehicle uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_visit uuid; v_atoms jsonb; v_depot uuid;
  v_new jsonb := '[]'::jsonb; v_a jsonb; v_free int; v_started int := 0;
  v_needs_triage boolean; v_has_triage boolean;
  v_state text; v_charging_visit boolean; v_sensors boolean; v_cabin_triage boolean;   -- 0511
  v_stall uuid;   -- 0519 (G245): the stall whose sensors start the work
  v_on_charger boolean;   -- 0521 (G246): whether that stall is a charger at all
  v_uplink boolean;   -- 0695: whether that stall has a wired data uplink (a charger or a service bay)
  -- 0758: the cleaning arm of the car's fast-charger stall (stall_cabin_robot), and its cycle
  v_run uuid; v_robot_dial boolean := false; v_robot boolean := false; v_robot_cycle numeric; v_robot_left numeric;
  -- 0764: the arm cleans every car that charges on its post (stall_cabin_robot 2), once a visit, with its own leg
  v_robot_every boolean := false; v_meta jsonb; v_itin uuid; v_leg uuid; v_routine jsonb;
  v_robot_short boolean := false; v_urgency text;   -- 0765: a charge shorter than the arm's cycle; the visit's urgency
  -- 0815: the arm's longer program for an interior deep clean (cabin_robot_deep_clean)
  v_deep boolean := false; v_deep_started boolean := false; v_deep_cycle numeric; v_deep_ends timestamptz; v_deep_leg uuid;
  v_cabin_stop boolean := false;   -- 0817: the car stands on a fast-charger post for the arm's program, not plugged in
  v_arm_waits boolean := false;    -- 0830: the car is cleaned after its charge and still charges; its tidy waits for the arm
  v_after_rule boolean := false;   -- 0831: 0827's rule applies to this car on this post
  -- 0867 (G553): one cabin, one worker. The arm's deep program under way on this car (its end, post and cycle), whether
  -- any arm program is under way, whether a technician is at work in the cabin, and whether the arm is in it this pass
  v_deep_live_ends timestamptz; v_deep_live_stall text; v_deep_live_cycle numeric;
  v_arm_busy boolean := false; v_tech_in_cabin boolean := false; v_arm_now boolean := false;
BEGIN
  SELECT home_depot_id INTO v_depot FROM vehicles WHERE id = p_vehicle;
  SELECT visit_id, atoms INTO v_visit, v_atoms FROM ottoq_visit_needs
   WHERE vehicle_id = p_vehicle AND status IN ('open','in_progress') AND COALESCE(ottoq_visit_needs.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE((SELECT r0.sim_run_id FROM public.ottoq_sim_runs r0 WHERE r0.status = 'running' AND r0.depot_id = v_depot ORDER BY r0.started_at DESC LIMIT 1), '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
   ORDER BY created_at DESC LIMIT 1;
  IF v_visit IS NULL THEN RETURN 0; END IF;

  SELECT
    EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) a
             WHERE COALESCE((a->>'confirm_required')::boolean,false)
               AND COALESCE(a->>'status','pending') = 'pending'),
    EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) a WHERE a->>'svc' = 'triage_check')
  INTO v_needs_triage, v_has_triage;
  IF v_needs_triage AND NOT v_has_triage THEN
    v_atoms := v_atoms || jsonb_build_array(jsonb_build_object(
      'svc','triage_check','must_do',true,'deferrable',false,'est_min',3,'concurrency','cabin'));
  END IF;

  -- general_tech_pool (founder spec: ~10 techs in the charging zones). Each tech
  -- handles ONE vehicle at a time: plug in -> 3-5 min interior clean -> inspect.
  -- Cars in a wash bay are deliberately NOT subtracted here — the automatic wash is
  -- supervised by the wash_supervisor pool, it does not consume a charging-zone tech.
  SELECT GREATEST(0, ottoq_depot_staffing_count(v_depot, 'general_tech')
      - (SELECT count(*) FROM ottoq_visit_needs vn2, jsonb_array_elements(vn2.atoms) a2
           WHERE vn2.depot_id = v_depot AND vn2.status = 'in_progress' AND COALESCE(vn2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE((SELECT r0.sim_run_id FROM public.ottoq_sim_runs r0 WHERE r0.status = 'running' AND r0.depot_id = v_depot ORDER BY r0.started_at DESC LIMIT 1), '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
             AND a2->>'status' = 'in_progress' AND a2->>'concurrency' IN ('cabin','exterior')
             -- 0511 (G236): work the charger's sensors perform (an inspection, a cabin triage) takes no technician
             AND COALESCE(a2->>'performed_by', '') <> 'charger_sensors'
             -- 0758: nor does the cleaning arm of a fast-charger stall
             AND COALESCE(a2->>'performed_by', '') <> 'stall_cabin_robot'))
    INTO v_free;
  -- 0511 (G236, decided 2026-09-27): a visit that still has its charge to do does its cabin work at the charger,
  -- during the charge, not before the car is plugged in. The twin starter's two catch-ups stay (still on the charger
  -- after the charge; staged for departure) so nothing waits forever. An interior inspection done while the car is on
  -- the charger is the charger's sensors' job (robotic charging), and so is a triage check that judges only the cabin:
  -- each takes no technician and says so.
  SELECT v.current_state::text, v.current_stall_id INTO v_state, v_stall FROM vehicles v WHERE v.id = p_vehicle;
  -- 0521 (G246): the sensors are a charger's, so the car must be on one. The state alone does not say so:
  -- `charge_complete_holding` is also a car the gate intake holds on staging with no charge to do, and a car that has
  -- left its charger for a bay, and on c4afb873 six sensor starts were on such cars.
  v_on_charger := EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v_stall AND s.stall_type::text IN ('dcfc','l2'));
  v_uplink := EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v_stall AND s.stall_type::text IN ('dcfc','l2','service_bay'));
  v_charging_visit := EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) c
                               WHERE c->>'svc' = 'charge' AND COALESCE(c->>'status','pending') NOT IN ('done','cancelled'));
  -- the triage check confirms, clears or escalates the visit's uncertain needs; when every one of them is in the
  -- cabin (an uncertain interior tidy), the charger's sensors can see all it judges
  v_cabin_triage := NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) c
                                 WHERE COALESCE((c->>'confirm_required')::boolean, false)
                                   AND COALESCE(c->>'status','pending') = 'pending'
                                   AND c->>'concurrency' IS DISTINCT FROM 'cabin');
  -- 0758: with stall_cabin_robot on, the interior tidy of a car charging on a fast charger is done by that stall's
  -- cleaning arm, during the charge: no technician, timed by the arm's cycle (two sides and its motion), and only when
  -- the charge still has at least the cycle to run by the planner's own estimate, so the arm is home before the charge
  -- ends. Off, nothing past the dial is read.
  SELECT r0.sim_run_id INTO v_run FROM public.ottoq_sim_runs r0
   WHERE r0.status = 'running' AND r0.depot_id = v_depot ORDER BY r0.started_at DESC LIMIT 1;
  v_robot_dial := COALESCE(public.ottoq_policy_get(v_run, 'stall_cabin_robot', 0), 0) >= 1;
  v_robot_every := COALESCE(public.ottoq_policy_get(v_run, 'stall_cabin_robot', 0), 0) >= 2;   -- 0764
  IF v_robot_dial AND COALESCE(v_state, '') = 'charging_dcfc'
     AND EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v_stall AND s.stall_type::text = 'dcfc') THEN
    v_robot_cycle := 2 * GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_side_min', 2.5), 2.5))
                     + GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_motion_min', 0.8), 0.8));
    -- the minutes left on the car's active session at this stall: the planner's charge model from the SoC now to the
    -- car's own target (ottoq_effective_target_soc_at, rule 9's one answer), as the depot cards read a fresh charge
    SELECT public.ottoq_estimate_charge_minutes(
             v.current_soc, public.ottoq_effective_target_soc_at(v.id, p_clock), ch.max_kw, v.inlet_max_kw,
             v.battery_capacity_kwh, COALESCE(os.ambient_temp_c, 22) + 5,
             COALESCE((v.config->>'battery_soh_pct')::numeric, 95), 1.0)
      INTO v_robot_left
      FROM public.ocpp_sessions os
      JOIN public.stalls st ON st.id = os.stall_id
      JOIN public.ottoq_ocpp_chargers ch ON ch.charger_id = st.ocpp_charger_id
      JOIN public.vehicles v ON v.id = os.vehicle_id
     WHERE os.vehicle_id = p_vehicle AND os.stall_id = v_stall AND os.status = 'active'
       AND os.sim_run_id IS NOT DISTINCT FROM v_run
     ORDER BY os.started_at DESC LIMIT 1;
    v_robot := v_robot_cycle > 0 AND COALESCE(v_robot_left, 0) >= v_robot_cycle;
    -- 0765: with stall_cabin_robot at 2 the arm cleans the cabin however little of the charge is left (Chase,
    -- 2026-10-23: "cars should be cleaned via overhead arm while they charge always regardless"). The hold keeps the car
    -- on its post until the arm is home, at most one cycle past the end of the charge, so a needed tidy is done sooner
    -- than a technician could do it after the charge, and the routine still happens (an owner's immediate turnaround
    -- excepted, below). With no active session there is no charge to clean during, and nothing changes.
    IF v_robot_every AND NOT v_robot AND v_robot_cycle > 0 AND v_robot_left IS NOT NULL THEN
      v_robot := true;
      v_robot_short := true;
    END IF;
  END IF;
  /* 0827: a car whose open door meets its latched connector (its port profile's clean_after_charge) is cleaned by the
     arm AFTER its charge, on the same post (Chase, 2026-11-12 and 2026-11-13). While it charges with more than the
     lead left, nothing of the arm's starts and nothing is decided. In the last minutes of the charge, and while the
     car still stands on its post under its demate tether, the arm starts as 0765's short-charge case does, and 0760's
     hold keeps the car on the post until the arm is home. */
  IF v_robot_dial
     AND COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_after_charge', 0), 0) >= 1
     AND COALESCE((public.ottoq_vehicle_port_profile(p_vehicle)).clean_after_charge, false)
     AND EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v_stall AND s.stall_type::text = 'dcfc') THEN
    v_after_rule := true;   -- 0831
    IF COALESCE(v_state, '') = 'charging_dcfc' THEN
      IF v_robot_cycle IS NOT NULL AND v_robot_left IS NOT NULL
         AND v_robot_left <= GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_after_charge_lead_min', 2), 2)) THEN
        v_robot := v_robot_cycle > 0;
        v_robot_short := true;
      ELSE
        v_robot := false;
        v_robot_short := false;
        v_robot_cycle := NULL;
        v_robot_left := NULL;
        v_arm_waits := true;   -- 0830
      END IF;
    ELSIF COALESCE(v_state, '') = 'charge_complete_holding'
          AND EXISTS (SELECT 1 FROM public.vehicles tv
                       WHERE tv.id = p_vehicle AND tv.robotic_tether_until IS NOT NULL
                         AND tv.robotic_tether_stall_id = v_stall
                         AND COALESCE(tv.robotic_tether_direction, 'demate') = 'demate') THEN
      v_robot_cycle := 2 * GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_side_min', 2.5), 2.5))
                       + GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_motion_min', 0.8), 0.8));
      v_robot_left := 0;
      v_robot := v_robot_cycle > 0;
      v_robot_short := true;
    END IF;
  END IF;
  -- 0867 (G553): what is at work in this car's cabin now. A technician's atom carries no performed_by; the charger's
  -- sensors and the arm each say who they are.
  SELECT (d->>'ends_at')::timestamptz, d->>'robot_stall_id', (d->>'robot_cycle_min')::numeric
    INTO v_deep_live_ends, v_deep_live_stall, v_deep_live_cycle
    FROM jsonb_array_elements(v_atoms) d
   WHERE d->>'svc' = 'interior_deep_clean' AND d->>'status' = 'in_progress' AND d->>'performed_by' = 'stall_cabin_robot'
   LIMIT 1;
  v_arm_busy := EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) b
                         WHERE b->>'status' = 'in_progress' AND b->>'performed_by' = 'stall_cabin_robot');
  v_tech_in_cabin := EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) b
                              WHERE b->>'status' = 'in_progress' AND b->>'concurrency' = 'cabin' AND NOT (b ? 'performed_by'));
  -- 0815: with cabin_robot_deep_clean on, the post's arm does the visit's interior deep clean as a longer program.
  -- v_robot_cycle and v_robot_left are set only for a car charging on a fast-charger stall with an active session and
  -- stall_cabin_robot on (above). The deep clean is a need (rule 9): it starts however little of the charge is left,
  -- and 0758's hold keeps the car on the post until the arm is home. One program at a time: an arm at work is waited for.
  -- 0817: a cabin stop. The car was sent to this post for its deep clean (the atom carries the post), and stands on
  -- it with no charge under way. The arm's program is the same one.
  v_cabin_stop := v_robot_dial AND COALESCE(v_state, '') = 'charge_complete_holding'
                  AND EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v_stall AND s.stall_type::text = 'dcfc')
                  AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) cs
                               WHERE cs->>'svc' = 'interior_deep_clean' AND COALESCE(cs->>'status','pending') = 'pending'
                                 AND cs->>'cabin_stop_stall_id' = v_stall::text);
  IF ((v_robot_cycle IS NOT NULL AND v_robot_left IS NOT NULL) OR v_cabin_stop)
     AND COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_deep_clean', 0), 0) >= 1
     AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) d
                  WHERE d->>'svc' = 'interior_deep_clean' AND COALESCE(d->>'status','pending') = 'pending'
                    AND NOT COALESCE((d->>'confirm_required')::boolean, false))
     AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) b
                      WHERE b->>'status' = 'in_progress' AND b->>'performed_by' = 'stall_cabin_robot')
     -- 0867 (G553): nor while a technician is at work in the cabin; the deep clean waits for the cabin to be free
     AND NOT v_tech_in_cabin THEN
    v_deep_cycle := 2 * GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_deep_side_min', 5.0), 5.0))
                    + GREATEST(0, COALESCE(public.ottoq_policy_get(v_run, 'cabin_robot_motion_min', 0.8), 0.8));
    v_deep := v_deep_cycle > 0;
    v_deep_ends := p_clock + make_interval(secs => (round(v_deep_cycle * 60))::double precision);
  END IF;
  -- 0867 (G553): the arm is in the cabin this pass if a program is under way, the deep clean starts, or a must-do tidy
  -- goes to the arm by 0758's branch below; a technician's cabin work then waits for it
  v_arm_now := v_arm_busy OR v_deep
               OR (v_robot AND NOT v_arm_waits AND NOT v_tech_in_cabin
                   AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_atoms) t
                                WHERE t->>'svc' = 'interior_tidy' AND COALESCE(t->>'status', 'pending') = 'pending'
                                  AND COALESCE((t->>'must_do')::boolean, false)
                                  AND NOT COALESCE((t->>'confirm_required')::boolean, false)));
  FOR v_a IN SELECT * FROM jsonb_array_elements(v_atoms) LOOP
    IF v_deep AND NOT v_deep_started AND v_a->>'svc' = 'interior_deep_clean'
       AND COALESCE(v_a->>'status','pending') = 'pending'
       AND NOT COALESCE((v_a->>'confirm_required')::boolean, false) THEN
      -- the planned `detail` leg is claimed through the engine's own leg door, then written to the post: one leg, one
      -- service record, at the place the work was done
      v_deep_leg := public.ottoq_itin_leg_open(v_run, v_depot, p_vehicle, p_clock, 'detail', NULL, v_deep_ends,
                      jsonb_build_object('atom', 'interior_deep_clean', 'kind', 'stall_cabin_robot',
                                         'deep_program', true, 'concurrent_with', 'charge'),
                      'stall_cabin_robot');
      UPDATE ottoq_itinerary_legs SET to_stall_id = v_stall WHERE leg_id = v_deep_leg;
      v_a := v_a || jsonb_build_object('status', 'in_progress', 'started_at', to_jsonb(p_clock),
               'ends_at', to_jsonb(v_deep_ends), 'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_stall,
               'robot_cycle_min', v_deep_cycle, 'deep_program', true, 'robot_leg_id', v_deep_leg);
      v_started := v_started + 1;
      v_deep_started := true;
    ELSIF COALESCE(v_a->>'status','pending') = 'pending'
       AND v_a->>'concurrency' IN ('cabin','exterior','digital')
       AND v_a->>'svc' <> 'readiness_check'
       AND (NOT COALESCE((v_a->>'confirm_required')::boolean,false))
       AND NOT (v_a->>'concurrency' = 'cabin' AND v_charging_visit
                -- 0521 (G246): a charging state excuses the hold only on a charger; staged for departure always does
                AND NOT (COALESCE(v_state, '') = 'staged_for_departure'
                         OR (COALESCE(v_state, '') IN ('charging_dcfc','charging_l2','charge_complete_holding') AND v_on_charger))) THEN
      v_sensors := (v_a->>'svc' = 'interior_inspection' OR (v_a->>'svc' = 'triage_check' AND v_cabin_triage))
                   AND COALESCE(v_state, '') IN ('charging_dcfc','charging_l2','charge_complete_holding')
                   AND v_on_charger;   -- 0521 (G246)
      -- 0695: a data transfer runs over a stall's wired uplink, so it starts only on a charger or a service bay
      IF COALESCE((v_a->>'needs_uplink')::boolean, false) AND NOT COALESCE(v_uplink, false) THEN
        NULL;
      -- 0867 (G553): a tidy that becomes ready while the arm runs its deep program on this car (a triage confirmed it,
      -- or it was raised during the program) rides with that program and ends with it, as 0815's branch below writes
      -- it: the arm runs one program at a time, and no technician enters the cabin while it runs
      ELSIF v_deep_live_ends IS NOT NULL AND v_a->>'svc' = 'interior_tidy' THEN
        v_a := v_a || jsonb_build_object('status', 'in_progress', 'started_at', to_jsonb(p_clock),
                 'ends_at', to_jsonb(GREATEST(v_deep_live_ends, p_clock)), 'performed_by', 'stall_cabin_robot',
                 'robot_stall_id', v_deep_live_stall, 'robot_cycle_min', v_deep_live_cycle, 'with_deep_clean', true);
        v_started := v_started + 1;
      -- 0830: a car cleaned after its charge (0827) that still charges: its interior tidy waits for the post's arm,
      -- which starts it in the last minutes of the charge or where the charge is stopped. No technician takes it:
      -- the door the arm cannot open against the latched connector is the same door.
      ELSIF v_arm_waits AND v_a->>'svc' = 'interior_tidy' THEN
        NULL;
      -- 0758: the fast-charger stall's cleaning arm does the must-do interior tidy, and needs no technician
      -- 0815: the deep program cleans the whole cabin, so the visit's interior tidy runs with it and ends with it (as
      -- the detail seat credited both). It is the arm's, and takes no technician.
      ELSIF v_deep AND v_a->>'svc' = 'interior_tidy' THEN
        v_a := v_a || jsonb_build_object('status', 'in_progress', 'started_at', to_jsonb(p_clock),
                 'ends_at', to_jsonb(v_deep_ends), 'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_stall,
                 'robot_cycle_min', v_deep_cycle, 'with_deep_clean', true);
        v_started := v_started + 1;
      -- 0867 (G553): the post's arm takes the tidy when the cabin is free: not while a technician is in it, and not as
      -- a second program beside one under way
      ELSIF v_robot AND v_a->>'svc' = 'interior_tidy' AND COALESCE((v_a->>'must_do')::boolean, false)
            AND (v_tech_in_cabin OR v_arm_busy) THEN
        NULL;
      ELSIF v_robot AND v_a->>'svc' = 'interior_tidy' AND COALESCE((v_a->>'must_do')::boolean, false) THEN
        v_a := v_a || jsonb_build_object('status', 'in_progress',
                'started_at', to_jsonb(p_clock),
                'ends_at', to_jsonb(p_clock + make_interval(secs => (round(v_robot_cycle * 60))::double precision)),
                'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_stall, 'robot_cycle_min', v_robot_cycle);
        v_started := v_started + 1;
      -- 0867 (G553): a technician does not work in the cabin while the arm is in it, under way or starting this pass;
      -- the charger's sensors are not a person and still look
      ELSIF v_a->>'concurrency' = 'cabin' AND NOT v_sensors AND v_arm_now THEN
        NULL;
      ELSIF v_a->>'concurrency' = 'digital' OR v_sensors OR v_free > 0 THEN
        IF v_a->>'concurrency' <> 'digital' AND NOT v_sensors THEN v_free := v_free - 1; END IF;
        v_a := v_a || jsonb_build_object('status','in_progress',
                'started_at', to_jsonb(p_clock),
                'ends_at', to_jsonb(p_clock + ((COALESCE((v_a->>'est_min')::numeric,5))::text || ' minutes')::interval))
                   -- 0519 (G245): and on which stall, since the sensors are that stall's and see only a car on it
                   || CASE WHEN v_sensors THEN jsonb_build_object('performed_by', 'charger_sensors',
                                                                  'sensor_stall_id', v_stall) ELSE '{}'::jsonb END
                   -- 0695: and a transfer on which uplink stall, since it runs only while its car stands there
                   || CASE WHEN COALESCE((v_a->>'needs_uplink')::boolean, false)
                           THEN jsonb_build_object('performed_by', 'stall_uplink', 'uplink_stall_id', v_stall)
                           ELSE '{}'::jsonb END;
        v_started := v_started + 1;
      END IF;
    END IF;
    v_new := v_new || jsonb_build_array(v_a);
  END LOOP;
  -- 0764: with stall_cabin_robot at 2, the post's arm cleans the cabin of every car that charges on it, needed or not
  -- (Chase, 2026-10-23). v_robot_cycle is set only for a car charging on a fast-charger stall with the dial on (above).
  -- When the visit has no interior tidy to do, under way or done (none derived, or the triage cleared it; one waiting
  -- on the triage is waited for, and one this pass started is the arm's by 0758's branch), the arm cleans it as a
  -- routine when the charge has at least the cycle left by the same estimate, so it is home before the charge ends,
  -- with its own leg so the clean ends in a service record. A shorter charge skips it, so no car waits for it. The
  -- decision is recorded once on the visit; with no active session yet (no estimate) nothing is decided.
  IF v_robot_every AND v_robot_cycle IS NOT NULL THEN
    SELECT meta, urgency INTO v_meta, v_urgency FROM ottoq_visit_needs WHERE visit_id = v_visit;   -- 0765: urgency
    IF (NOT (COALESCE(v_meta, '{}'::jsonb) ? 'arm_routine')
        -- 0767 (G486): a routine the arm began whose car left the post before the cycle ran out (a charger fault, an
        -- emergency; 0764's completion step cancels it and skips its leg) was never done, and every charging car is
        -- cleaned (Chase, G484): the car's next post decides it again. Any other recorded outcome stands.
        OR (v_meta -> 'arm_routine' ->> 'outcome' = 'cleaned'
            AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) t
                         WHERE t->>'svc' = 'interior_tidy' AND COALESCE((t->>'arm_routine')::boolean, false)
                           AND t->>'status' = 'cancelled' AND t ? 'interrupted')))
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) t
                        WHERE t->>'svc' = 'interior_tidy'
                          AND COALESCE(t->>'status', 'pending') IN ('pending', 'in_progress', 'done'))
       -- 0815: nor when the arm does, or did, this visit's deep clean: that program cleans the whole cabin
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) d
                        WHERE d->>'svc' = 'interior_deep_clean' AND d->>'performed_by' = 'stall_cabin_robot'
                          AND d->>'status' IN ('in_progress', 'done'))
       -- 0867 (G553): nor while a technician is at work in the cabin; it is decided when the cabin is free
       AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) w
                        WHERE w->>'status' = 'in_progress' AND w->>'concurrency' = 'cabin' AND NOT (w ? 'performed_by')) THEN
      -- 0765: an owner's immediate turnaround is not held past its charge for a routine clean it did not need
      -- (rule 9); a needed tidy on that visit is still the arm's (0758's branch, above)
      -- 0831: for a car cleaned AFTER its charge (0827) charge and clean are one stop, back to back (Chase,
      -- 2026-11-13), so 0765's exception does not apply to it: the arm cleans it and 0760's hold keeps it on its post
      IF v_robot AND NOT (v_robot_short AND COALESCE(v_urgency, '') = 'immediate_dispatch' AND NOT v_after_rule) THEN
        -- 0765: the leg opens through the engine's own leg door, which finds the car's active itinerary in the run or
        -- starts one (a topped-off car has only the charge orchestrator's), so every routine clean ends in a service
        -- record. No stall is passed, so the door binds no booking to the clean (the charge's stays the charge's); the
        -- leg is then written to the post.
        v_leg := public.ottoq_itin_leg_open(v_run, v_depot, p_vehicle, p_clock, 'interior_tidy', NULL,
                   p_clock + make_interval(secs => (round(v_robot_cycle * 60))::double precision),
                   jsonb_build_object('atom', 'interior_tidy', 'kind', 'stall_cabin_robot', 'arm_routine', true,
                                      'concurrent_with', 'charge'),
                   'stall_cabin_robot');
        UPDATE ottoq_itinerary_legs SET to_stall_id = v_stall WHERE leg_id = v_leg;
        v_new := v_new || jsonb_build_array(jsonb_build_object(
                   'svc', 'interior_tidy', 'must_do', true, 'deferrable', false, 'est_min', v_robot_cycle,
                   'concurrency', 'cabin', 'status', 'in_progress', 'started_at', to_jsonb(p_clock),
                   'ends_at', to_jsonb(p_clock + make_interval(secs => (round(v_robot_cycle * 60))::double precision)),
                   'performed_by', 'stall_cabin_robot', 'robot_stall_id', v_stall, 'robot_cycle_min', v_robot_cycle,
                   'arm_routine', true, 'robot_leg_id', v_leg));
        v_started := v_started + 1;
        v_routine := jsonb_build_object('at', p_clock, 'outcome', 'cleaned', 'stall_id', v_stall)
                     -- 0765: a clean that outlasts the charge says so: the minutes the charge had left, and the cycle
                     || CASE WHEN v_robot_short THEN jsonb_build_object('charge_left_min', round(v_robot_left, 1),
                                                                         'cycle_min', v_robot_cycle)
                             ELSE '{}'::jsonb END;
      ELSIF v_robot THEN
        -- 0765: the immediate turnaround on a charge shorter than the cycle, recorded once
        v_routine := jsonb_build_object('at', p_clock, 'outcome', 'immediate_turnaround', 'stall_id', v_stall,
                                        'charge_left_min', round(v_robot_left, 1), 'cycle_min', v_robot_cycle);
      ELSIF v_robot_left IS NOT NULL THEN
        v_routine := jsonb_build_object('at', p_clock, 'outcome', 'charge_shorter_than_the_cycle', 'stall_id', v_stall,
                                        'charge_left_min', round(v_robot_left, 1), 'cycle_min', v_robot_cycle);
      END IF;
      IF v_routine IS NOT NULL THEN
        -- 0767 (G486): a decision taken again keeps the one it follows
        IF COALESCE(v_meta, '{}'::jsonb) ? 'arm_routine' THEN
          v_routine := v_routine || jsonb_build_object('after', v_meta -> 'arm_routine');
        END IF;
        UPDATE ottoq_visit_needs SET meta = COALESCE(meta, '{}'::jsonb) || jsonb_build_object('arm_routine', v_routine)
         WHERE visit_id = v_visit;
      END IF;
    END IF;
  END IF;
  IF v_started > 0 OR (v_needs_triage AND NOT v_has_triage) THEN
    UPDATE ottoq_visit_needs SET atoms = v_new, status = 'in_progress' WHERE visit_id = v_visit;
  END IF;
  RETURN v_started;
END; $function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_site_energy(p_depot_id uuid, p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_tick_minutes numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_seed             BIGINT;
  v_salt             TEXT;
  v_solar_ac_kw      NUMERIC := 0;
  v_bess_kw          NUMERIC := 0;
  v_chargers_kw      NUMERIC;
  v_building_kw      NUMERIC;
  v_grid_kw          NUMERIC;
  v_ambient          NUMERIC := 22;
  v_dcfc_cap_kw      NUMERIC;
  v_service_cap_kw   NUMERIC;
  v_dcfc_load_kw     NUMERIC := 0;
  v_dr_cap_kw        NUMERIC;
  v_dr_call_id       UUID;
  v_tariff_label     TEXT;
  v_tariff_rate      NUMERIC;
  v_snap_id          UUID := gen_random_uuid();
  v_peak_15min       NUMERIC;
BEGIN
  v_seed := abs(hashtextextended(p_depot_id::text || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now) || 'site', 11));
  v_salt := to_char(p_sim_clock_now, 'YYYYMMDD-HH24MISS');
  SELECT d.dcfc_max_concurrent_kw, d.service_max_kw INTO v_dcfc_cap_kw, v_service_cap_kw
    FROM public.depots d WHERE d.id = p_depot_id;

  /* 0133: neither run-scoped nor tiebroken; several runs share one sim_clock_at.
     Ordered on the value actually selected, so the result is total either way. */
  SELECT ambient_temp_c INTO v_ambient
    FROM ottoq_weather_snapshots
   WHERE depot_id = p_depot_id AND sim_clock_at <= p_sim_clock_now
     AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY sim_clock_at DESC, ambient_temp_c DESC LIMIT 1;
  v_ambient := COALESCE(v_ambient, 22);

  /* 0133: 860 solar rows from 215 DISTINCT runs shared sim 2026-09-01 08:00 on the
     flagship depot, and this SUM added all of them -- inflating solar, deflating grid
     import. Zero-uuid idiom (0020/0124) so production (sim_run_id NULL) is unchanged. */
  WITH latest AS (
    SELECT MAX(sim_clock_at) AS t FROM ottoq_solar_output
     WHERE depot_id = p_depot_id AND sim_clock_at <= p_sim_clock_now
       AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
  )
  SELECT COALESCE(SUM(ac_power_kw), 0) INTO v_solar_ac_kw
    FROM ottoq_solar_output, latest
   WHERE depot_id = p_depot_id AND sim_clock_at = latest.t
     AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid);

  SELECT COALESCE(SUM(current_power_kw), 0) INTO v_bess_kw
    FROM ottoq_bess_units WHERE depot_id = p_depot_id;

  v_chargers_kw := ottoq_sim_compute_charger_load_kw(p_depot_id, p_sim_clock_now);
  v_building_kw := ottoq_sim_compute_building_load_kw(p_depot_id, p_sim_clock_now, v_ambient, v_seed, v_salt);

  SELECT COALESCE(SUM(((cs.last_meter_value->>'power_kw'))::numeric), 0) INTO v_dcfc_load_kw
    FROM ocpp_sessions cs
    JOIN stalls s ON s.id = cs.stall_id
   WHERE cs.depot_id = p_depot_id
     AND s.stall_type::text = 'dcfc'
     AND cs.status IN ('active'::ocpp_session_status, 'completed'::ocpp_session_status)
     AND cs.started_at <= p_sim_clock_now
     AND (cs.ended_at IS NULL OR cs.ended_at >= p_sim_clock_now)
     AND COALESCE(cs.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid);

  v_grid_kw := v_chargers_kw + v_building_kw - v_solar_ac_kw + v_bess_kw;

  SELECT dr_call_id, required_load_cap_kw INTO v_dr_call_id, v_dr_cap_kw
    FROM ottoq_dr_calls
   WHERE depot_id = p_depot_id AND call_status = 'active'
     AND expires_at > p_sim_clock_now
     AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY required_load_cap_kw ASC, dr_call_id LIMIT 1;

  SELECT out_label, out_rate_usd_kwh INTO v_tariff_label, v_tariff_rate
    FROM ottoq_sim_current_tariff(p_depot_id, p_sim_clock_now);

  -- 15-min peak from THIS run's trailing snapshots (sim_run scoped → no cross-run bleed)
  SELECT COALESCE(MAX(grid_import_kw - grid_export_kw), 0) INTO v_peak_15min
    FROM site_energy_snapshots
   WHERE depot_id = p_depot_id
     AND timestamp >= p_sim_clock_now - INTERVAL '15 minutes'
     AND timestamp <= p_sim_clock_now
     AND (CASE WHEN p_sim_run_id IS NULL THEN TRUE ELSE sim_run_id = p_sim_run_id END);
  v_peak_15min := GREATEST(v_peak_15min, v_grid_kw);

  INSERT INTO site_energy_snapshots (
    id, depot_id, timestamp,
    grid_import_kw, grid_export_kw,
    solar_generation_kw, bess_output_kw,
    total_ev_charging_kw, building_load_kw,
    lighting_load_kw,
    peak_demand_kw_15min, billing_period_peak_kw,
    current_tariff_label, current_rate_per_kwh
  ) VALUES (
    v_snap_id, p_depot_id, p_sim_clock_now,
    ROUND(GREATEST(0, v_grid_kw)::numeric, 1),
    ROUND(GREATEST(0, -v_grid_kw)::numeric, 1),
    ROUND(v_solar_ac_kw::numeric, 1),
    ROUND(-v_bess_kw::numeric, 1),
    ROUND(v_chargers_kw::numeric, 1),
    ROUND(v_building_kw::numeric, 1),
    ROUND(0::numeric, 1),
    ROUND(v_peak_15min::numeric, 1),
    ROUND(GREATEST(v_peak_15min,
       (SELECT COALESCE(MAX(billing_period_peak_kw), 0)
          FROM site_energy_snapshots
         WHERE depot_id = p_depot_id
           AND timestamp >= date_trunc('month', p_sim_clock_now)
           AND (CASE WHEN p_sim_run_id IS NULL THEN TRUE ELSE sim_run_id = p_sim_run_id END)))::numeric, 1),
    (CASE
       WHEN v_tariff_label IN ('peak','super_peak')                THEN 'on_peak'
       WHEN v_tariff_label IN ('off_peak','mid_peak','on_peak',
                               'super_off_peak')                   THEN v_tariff_label
       ELSE 'mid_peak'
     END)::tariff_label,
    v_tariff_rate);

  IF v_dcfc_load_kw > v_dcfc_cap_kw THEN
    PERFORM ottoq_record_event(
      p_actor_type:='ottoq_engine', p_actor_id:='site_energy_balance',
      p_event_type:='twin.dcfc_cap_exceeded', p_entity_type:='depot', p_entity_id:=p_depot_id,
      p_payload:=jsonb_build_object('dcfc_kw', v_dcfc_load_kw, 'cap_kw', v_dcfc_cap_kw),
      p_severity:='critical', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
  ELSIF v_dcfc_load_kw > v_dcfc_cap_kw * 0.90 THEN
    PERFORM ottoq_record_event(
      p_actor_type:='ottoq_engine', p_actor_id:='site_energy_balance',
      p_event_type:='twin.dcfc_cap_approached', p_entity_type:='depot', p_entity_id:=p_depot_id,
      p_payload:=jsonb_build_object('dcfc_kw', v_dcfc_load_kw, 'cap_kw', v_dcfc_cap_kw,
                                    'utilization_pct', ROUND(v_dcfc_load_kw/v_dcfc_cap_kw*100, 1)),
      p_severity:='warning', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
  END IF;

  IF v_grid_kw > v_service_cap_kw THEN
    PERFORM ottoq_record_event(
      p_actor_type:='ottoq_engine', p_actor_id:='site_energy_balance',
      p_event_type:='twin.service_cap_exceeded', p_entity_type:='depot', p_entity_id:=p_depot_id,
      p_payload:=jsonb_build_object('grid_kw', v_grid_kw, 'cap_kw', v_service_cap_kw),
      p_severity:='critical', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
  ELSIF v_grid_kw > v_service_cap_kw * 0.90 THEN
    PERFORM ottoq_record_event(
      p_actor_type:='ottoq_engine', p_actor_id:='site_energy_balance',
      p_event_type:='twin.service_cap_approached', p_entity_type:='depot', p_entity_id:=p_depot_id,
      p_payload:=jsonb_build_object('grid_kw', v_grid_kw, 'cap_kw', v_service_cap_kw),
      p_severity:='warning', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
  END IF;

  IF v_dr_call_id IS NOT NULL THEN
    PERFORM ottoq_record_event(
      p_actor_type:='ottoq_engine', p_actor_id:='site_energy_balance',
      p_event_type:='twin.dr_compliance', p_entity_type:='depot', p_entity_id:=p_depot_id,
      p_payload:=jsonb_build_object('dr_call_id', v_dr_call_id, 'required_cap_kw', v_dr_cap_kw,
        'actual_grid_kw', v_grid_kw, 'compliant', v_grid_kw <= v_dr_cap_kw,
        'overage_kw', GREATEST(0, v_grid_kw - v_dr_cap_kw)),
      p_severity:=CASE WHEN v_grid_kw > v_dr_cap_kw THEN 'warning' ELSE 'info' END,
      p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
  END IF;

  RETURN v_snap_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_power_capture(p_depot_id uuid, p_sim_run_id uuid, p_clock timestamp with time zone, p_building_kw numeric, p_bess_output_kw numeric, p_solar_kw numeric)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_run      uuid := p_sim_run_id;
  v_key      uuid;
  v_ambient  numeric;
  v_meta     record;
  v_tx       record;
  v_prev     record;
  v_dt_s     numeric;
  v_k        numeric;
  v_step     record;
  v_loss     numeric;
  v_top      numeric; v_hot numeric; v_faa numeric;
  v_bin      integer;
  v_svc_ac   numeric := 0; v_svc_dc numeric := 0; v_svc_loss numeric := 0;
  v_p30      numeric; v_rows integer := 0;
  v_first    timestamptz;
  v_leaves   jsonb;
  v_leaf     record;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.ottoq_power_nodes WHERE depot_id = p_depot_id) THEN RETURN 0; END IF;
  IF v_run IS NULL THEN v_run := public.ottoq_depot_running_run(p_depot_id); END IF;
  v_key := COALESCE(v_run, '00000000-0000-0000-0000-000000000000'::uuid);
  -- a second snapshot at one instant (a re-run tick) is measured once
  IF EXISTS (SELECT 1 FROM public.ottoq_power_node_study
              WHERE sim_run_id = v_key AND node_code = 'SERVICE' AND last_clock_at >= p_clock) THEN RETURN 0; END IF;

  SELECT ambient_temp_c INTO v_ambient FROM public.ottoq_weather_snapshots
   WHERE depot_id = p_depot_id AND sim_clock_at <= p_clock
     AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = v_key
   ORDER BY sim_clock_at DESC, ambient_temp_c DESC LIMIT 1;
  v_ambient := COALESCE(v_ambient, 22);
  SELECT scenario_code, random_seed INTO v_meta FROM public.ottoq_sim_runs WHERE sim_run_id = v_run;

  -- every leaf's load at this instant. A post's DC power is its sessions' last meter reading, by the predicate the
  -- site meter itself uses (ottoq_sim_compute_charger_load_kw), so the posts sum to total_ev_charging_kw.
  SELECT COALESCE(jsonb_agg(jsonb_build_object('node_code', n.node_code, 'parent_code', n.parent_code, 'kind', n.kind,
           'rated_kw', n.rated_kw, 'pf', n.power_factor,
           'kw_dc', CASE n.kind WHEN 'post' THEN COALESCE(p.kw, 0) END,
           'kw_ac', CASE n.kind
                      WHEN 'post'     THEN COALESCE(p.kw, 0) / n.efficiency
                      WHEN 'building' THEN COALESCE(p_building_kw, 0)
                      WHEN 'bess'     THEN -COALESCE(p_bess_output_kw, 0)   -- charging is load, discharging is supply
                      WHEN 'solar'    THEN -COALESCE(p_solar_kw, 0)
                      WHEN 'canopy_board' THEN COALESCE(b.kw_ac, 0)    -- 0840: its clean arms, at work and idle
                      ELSE 0
                    END) ORDER BY n.node_code), '[]'::jsonb)
    INTO v_leaves
    FROM public.ottoq_power_nodes n
    LEFT JOIN LATERAL (
      SELECT sum((cs.last_meter_value->>'power_kw')::numeric) AS kw
        FROM public.ocpp_sessions cs JOIN public.stalls s ON s.id = cs.stall_id
       WHERE n.kind = 'post' AND s.ocpp_charger_id = n.charger_id AND cs.depot_id = p_depot_id
         AND cs.status IN ('active'::public.ocpp_session_status, 'completed'::public.ocpp_session_status)
         AND cs.started_at <= p_clock AND (cs.ended_at IS NULL OR cs.ended_at >= p_clock)
         AND COALESCE(cs.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = v_key) p ON true
    LEFT JOIN public.ottoq_power_canopy_board_load(p_depot_id, v_run, p_clock) b ON b.node_code = n.node_code   -- 0840
   WHERE n.depot_id = p_depot_id AND n.kind IN ('post', 'building', 'bess', 'solar', 'canopy_board');

  SELECT first_clock_at, last_clock_at INTO v_prev FROM public.ottoq_power_node_study
   WHERE sim_run_id = v_key AND node_code = 'SERVICE';
  v_first := COALESCE(v_prev.first_clock_at, p_clock);
  v_dt_s  := CASE WHEN v_prev.last_clock_at IS NULL THEN 0
                  ELSE LEAST(extract(epoch FROM p_clock - v_prev.last_clock_at), 21600) END;

  -- leaves: a study row each; a tick row for all but the posts (30 rows a tick would be most of the working table)
  FOR v_leaf IN
    SELECT * FROM jsonb_to_recordset(v_leaves)
      AS l(node_code text, parent_code text, kind text, rated_kw numeric, pf numeric, kw_dc numeric, kw_ac numeric)
  LOOP
    INSERT INTO public.ottoq_power_node_study AS st
      (sim_run_id, depot_id, node_code, kind, rated_kw, first_clock_at, last_clock_at, ticks, peak_kw_ac, peak_kva, peak_at,
       peak_load_pu, scenario_code, random_seed)
    VALUES (v_key, p_depot_id, v_leaf.node_code, v_leaf.kind, v_leaf.rated_kw, p_clock, p_clock, 1, abs(v_leaf.kw_ac),
            abs(v_leaf.kw_ac) / v_leaf.pf, p_clock,
            round(COALESCE(v_leaf.kw_dc, abs(v_leaf.kw_ac)) / v_leaf.rated_kw, 4), v_meta.scenario_code, v_meta.random_seed)
    ON CONFLICT (sim_run_id, node_code) DO UPDATE SET
      last_clock_at     = p_clock,
      ticks             = st.ticks + 1,
      seconds_observed  = st.seconds_observed + v_dt_s,
      energy_kwh_dc     = st.energy_kwh_dc + COALESCE(v_leaf.kw_dc, 0) * v_dt_s / 3600.0,
      energy_kwh_ac     = st.energy_kwh_ac + v_leaf.kw_ac * v_dt_s / 3600.0,   -- signed: supply counts against load
      seconds_energized = st.seconds_energized + CASE WHEN abs(v_leaf.kw_ac) > 0.5 THEN v_dt_s ELSE 0 END,
      peak_at           = CASE WHEN EXCLUDED.peak_kw_ac > st.peak_kw_ac THEN p_clock ELSE st.peak_at END,
      peak_load_pu      = GREATEST(st.peak_load_pu, EXCLUDED.peak_load_pu),
      peak_kva          = GREATEST(st.peak_kva, EXCLUDED.peak_kva),
      peak_kw_ac        = GREATEST(st.peak_kw_ac, EXCLUDED.peak_kw_ac);
    IF v_leaf.kind <> 'post' THEN
      INSERT INTO public.ottoq_power_node_ticks (sim_run_id, depot_id, node_code, sim_clock_at, dt_s, kw_ac, kva, load_pu, ambient_c)
      VALUES (v_run, p_depot_id, v_leaf.node_code, p_clock, v_dt_s, round(v_leaf.kw_ac, 2), round(abs(v_leaf.kw_ac) / v_leaf.pf, 2),
              round(abs(v_leaf.kw_ac) / v_leaf.rated_kw, 4), v_ambient);
    END IF;
  END LOOP;

  -- transformers: what flows through each is the net of its leaves; its heat follows the size of that flow
  FOR v_tx IN
    SELECT n.*, COALESCE(a.kw_ac, 0) AS net_ac, COALESCE(a.kw_dc, 0) AS sum_dc
      FROM public.ottoq_power_nodes n
      LEFT JOIN (SELECT l.parent_code, sum(l.kw_ac) AS kw_ac, sum(l.kw_dc) AS kw_dc
                   FROM jsonb_to_recordset(v_leaves) AS l(parent_code text, kw_dc numeric, kw_ac numeric) GROUP BY 1) a
        ON a.parent_code = n.node_code
     WHERE n.depot_id = p_depot_id AND n.kind = 'transformer' ORDER BY n.node_code
  LOOP
    v_k := abs(v_tx.net_ac) / v_tx.power_factor / v_tx.rated_kva;
    SELECT last_top_oil_rise, last_hot_spot_rise INTO v_prev FROM public.ottoq_power_node_study
     WHERE sim_run_id = v_key AND node_code = v_tx.node_code;
    SELECT * INTO v_step FROM public.ottoq_power_thermal_step(v_k, v_dt_s / 60.0, v_prev.last_top_oil_rise, v_prev.last_hot_spot_rise,
      v_tx.top_oil_rise_rated_c, v_tx.hot_spot_rise_rated_c, v_tx.loss_ratio, v_tx.oil_tau_min, v_tx.winding_tau_min, v_tx.exp_n, v_tx.exp_m);
    v_top := round(v_ambient + v_step.top_oil_rise, 2);
    v_hot := round(v_ambient + v_step.top_oil_rise + v_step.hot_spot_rise, 2);
    v_faa := public.ottoq_power_aging_factor(v_hot);
    -- losses at this load: the no-load part always, the load part with the square of the load
    v_loss := v_tx.rated_kva * v_tx.rated_loss_pct / 100.0 * (1 + v_tx.loss_ratio * v_k * v_k) / (1 + v_tx.loss_ratio);
    v_bin  := LEAST(floor(v_k * 10)::int, 10) + 1;
    v_svc_ac := v_svc_ac + v_tx.net_ac + v_loss; v_svc_dc := v_svc_dc + v_tx.sum_dc; v_svc_loss := v_svc_loss + v_loss;

    INSERT INTO public.ottoq_power_node_ticks (sim_run_id, depot_id, node_code, sim_clock_at, dt_s, kw_dc, kw_ac, kva, load_pu, loss_kw, ambient_c, top_oil_c, hot_spot_c, aging_factor)
    VALUES (v_run, p_depot_id, v_tx.node_code, p_clock, v_dt_s, v_tx.sum_dc, round(v_tx.net_ac, 2),
            round(abs(v_tx.net_ac) / v_tx.power_factor, 2), round(v_k, 4), round(v_loss, 3), v_ambient, v_top, v_hot, v_faa);
    v_rows := v_rows + 1;

    -- the full half hour with the highest mean load, once the run is half an hour old (G469: never a short window)
    v_p30 := NULL;
    IF p_clock - v_first >= interval '30 minutes' THEN
      SELECT sum(t.kva * t.dt_s) / NULLIF(sum(t.dt_s), 0) INTO v_p30 FROM public.ottoq_power_node_ticks t
       WHERE t.sim_run_id IS NOT DISTINCT FROM v_run AND t.node_code = v_tx.node_code
         AND t.sim_clock_at > p_clock - interval '30 minutes' AND t.sim_clock_at <= p_clock;
    END IF;

    INSERT INTO public.ottoq_power_node_study AS st
      (sim_run_id, depot_id, node_code, kind, rated_kva, first_clock_at, last_clock_at, ticks, peak_kw_ac, peak_kva, peak_at,
       peak_load_pu, last_top_oil_rise, last_hot_spot_rise, max_top_oil_c, max_hot_spot_c, max_hot_spot_at,
       scenario_code, random_seed)
    VALUES (v_key, p_depot_id, v_tx.node_code, 'transformer', v_tx.rated_kva, p_clock, p_clock, 1, abs(v_tx.net_ac),
            abs(v_tx.net_ac) / v_tx.power_factor, p_clock, round(v_k, 4), v_step.top_oil_rise, v_step.hot_spot_rise,
            v_top, v_hot, p_clock, v_meta.scenario_code, v_meta.random_seed)
    ON CONFLICT (sim_run_id, node_code) DO UPDATE SET
      last_clock_at      = p_clock,
      ticks              = st.ticks + 1,
      seconds_observed   = st.seconds_observed + v_dt_s,
      energy_kwh_dc      = st.energy_kwh_dc + v_tx.sum_dc * v_dt_s / 3600.0,
      energy_kwh_ac      = st.energy_kwh_ac + abs(v_tx.net_ac) * v_dt_s / 3600.0,
      loss_kwh           = st.loss_kwh + v_loss * v_dt_s / 3600.0,
      seconds_energized  = st.seconds_energized + CASE WHEN abs(v_tx.net_ac) > 0.5 THEN v_dt_s ELSE 0 END,
      load_seconds       = st.load_seconds[1:v_bin - 1] || (st.load_seconds[v_bin] + v_dt_s) || st.load_seconds[v_bin + 1:11],
      peak_at            = CASE WHEN EXCLUDED.peak_kva > st.peak_kva THEN p_clock ELSE st.peak_at END,
      peak_kw_ac         = GREATEST(st.peak_kw_ac, EXCLUDED.peak_kw_ac),
      peak_kva           = GREATEST(st.peak_kva, EXCLUDED.peak_kva),
      peak_load_pu       = GREATEST(st.peak_load_pu, EXCLUDED.peak_load_pu),
      peak_30min_at      = CASE WHEN v_p30 > COALESCE(st.peak_30min_kva, -1) THEN p_clock ELSE st.peak_30min_at END,
      peak_30min_kva     = GREATEST(st.peak_30min_kva, round(v_p30, 2)),
      last_top_oil_rise  = v_step.top_oil_rise,
      last_hot_spot_rise = v_step.hot_spot_rise,
      max_top_oil_c      = GREATEST(st.max_top_oil_c, v_top),
      max_hot_spot_at    = CASE WHEN v_hot > st.max_hot_spot_c THEN p_clock ELSE st.max_hot_spot_at END,
      max_hot_spot_c     = GREATEST(st.max_hot_spot_c, v_hot),
      aging_hours        = st.aging_hours + v_faa * v_dt_s / 3600.0;
  END LOOP;

  -- the service: what a primary meter would read (every transformer's flow and loss), beside the DC the cars took
  INSERT INTO public.ottoq_power_node_ticks (sim_run_id, depot_id, node_code, sim_clock_at, dt_s, kw_dc, kw_ac, kva, load_pu, loss_kw, ambient_c)
  SELECT v_run, p_depot_id, 'SERVICE', p_clock, v_dt_s, v_svc_dc, round(v_svc_ac, 2), round(abs(v_svc_ac) / n.power_factor, 2),
         round(abs(v_svc_ac) / n.power_factor / n.rated_kva, 4), round(v_svc_loss, 3), v_ambient
    FROM public.ottoq_power_nodes n WHERE n.depot_id = p_depot_id AND n.node_code = 'SERVICE';
  v_p30 := NULL;
  IF p_clock - v_first >= interval '30 minutes' THEN
    SELECT sum(t.kva * t.dt_s) / NULLIF(sum(t.dt_s), 0) INTO v_p30 FROM public.ottoq_power_node_ticks t
     WHERE t.sim_run_id IS NOT DISTINCT FROM v_run AND t.node_code = 'SERVICE'
       AND t.sim_clock_at > p_clock - interval '30 minutes' AND t.sim_clock_at <= p_clock;
  END IF;
  INSERT INTO public.ottoq_power_node_study AS st
    (sim_run_id, depot_id, node_code, kind, rated_kva, first_clock_at, last_clock_at, ticks, peak_kw_ac, peak_kva, peak_at,
     peak_load_pu, scenario_code, random_seed)
  SELECT v_key, p_depot_id, 'SERVICE', 'utility_service', n.rated_kva, p_clock, p_clock, 1, abs(v_svc_ac),
         abs(v_svc_ac) / n.power_factor, p_clock, round(abs(v_svc_ac) / n.power_factor / n.rated_kva, 4),
         v_meta.scenario_code, v_meta.random_seed
    FROM public.ottoq_power_nodes n WHERE n.depot_id = p_depot_id AND n.node_code = 'SERVICE'
  ON CONFLICT (sim_run_id, node_code) DO UPDATE SET
    last_clock_at     = p_clock,
    ticks             = st.ticks + 1,
    seconds_observed  = st.seconds_observed + v_dt_s,
    energy_kwh_dc     = st.energy_kwh_dc + v_svc_dc * v_dt_s / 3600.0,
    energy_kwh_ac     = st.energy_kwh_ac + GREATEST(v_svc_ac, 0) * v_dt_s / 3600.0,
    loss_kwh          = st.loss_kwh + v_svc_loss * v_dt_s / 3600.0,
    seconds_energized = st.seconds_energized + v_dt_s,
    peak_at           = CASE WHEN EXCLUDED.peak_kva > st.peak_kva THEN p_clock ELSE st.peak_at END,
    peak_kw_ac        = GREATEST(st.peak_kw_ac, EXCLUDED.peak_kw_ac),
    peak_kva          = GREATEST(st.peak_kva, EXCLUDED.peak_kva),
    peak_load_pu      = GREATEST(st.peak_load_pu, EXCLUDED.peak_load_pu),
    peak_30min_at     = CASE WHEN v_p30 > COALESCE(st.peak_30min_kva, -1) THEN p_clock ELSE st.peak_30min_at END,
    peak_30min_kva    = GREATEST(st.peak_30min_kva, round(v_p30, 2));
  RETURN v_rows + 1;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_power_one_line(p_depot_id uuid, p_sim_run_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_run uuid := p_sim_run_id; v_clock timestamptz; v_status text; v_meter numeric; v_nodes jsonb; v_trips jsonb;
BEGIN
  IF v_run IS NULL THEN
    v_run := public.ottoq_depot_running_run(p_depot_id);
    IF v_run IS NULL THEN   -- no live run: the newest run with a study
      SELECT st.sim_run_id INTO v_run FROM public.ottoq_power_node_study st
       WHERE st.depot_id = p_depot_id AND st.node_code = 'SERVICE' ORDER BY st.last_clock_at DESC, st.sim_run_id LIMIT 1;
    END IF;
  END IF;
  SELECT status INTO v_status FROM public.ottoq_sim_runs WHERE sim_run_id = v_run;
  SELECT last_clock_at INTO v_clock FROM public.ottoq_power_node_study WHERE sim_run_id = v_run AND node_code = 'SERVICE';
  SELECT s.grid_import_kw - s.grid_export_kw INTO v_meter FROM public.site_energy_snapshots s
   WHERE s.depot_id = p_depot_id AND s.sim_run_id = v_run AND s."timestamp" = v_clock ORDER BY s.id LIMIT 1;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'code', n.node_code, 'parent', n.parent_code, 'kind', n.kind, 'title', n.title, 'voltage_v', n.voltage_v,
      'rated_kva', n.rated_kva, 'rated_kw', n.rated_kw, 'canopy', n.canopy_code,
      'charger_state', c.station_state,
      'power_node_fault', CASE WHEN c.station_state = 'Faulted' THEN c.last_fault_payload->>'power_node' END,
      'now', CASE WHEN t.tick_id IS NOT NULL THEN jsonb_build_object('kw_dc', t.kw_dc, 'kw_ac', t.kw_ac, 'kva', t.kva,
               'load_pu', t.load_pu, 'loss_kw', t.loss_kw, 'ambient_c', t.ambient_c, 'top_oil_c', t.top_oil_c,
               'hot_spot_c', t.hot_spot_c, 'aging_factor', t.aging_factor)
                  WHEN n.kind = 'post' AND v_clock IS NOT NULL THEN jsonb_build_object('kw_dc', COALESCE(pp.kw, 0),
               'kw_ac', round(COALESCE(pp.kw, 0) / n.efficiency, 2), 'load_pu', round(COALESCE(pp.kw, 0) / n.rated_kw, 4)) END,
      'study', CASE WHEN st.sim_run_id IS NOT NULL THEN jsonb_build_object(
               'hours', round(st.seconds_observed / 3600.0, 2), 'energy_kwh_dc', round(st.energy_kwh_dc, 1),
               'energy_kwh_ac', round(st.energy_kwh_ac, 1), 'loss_kwh', round(st.loss_kwh, 1),
               'peak_kw_ac', round(st.peak_kw_ac, 1), 'peak_kva', round(st.peak_kva, 1), 'peak_at', st.peak_at,
               'peak_30min_kva', st.peak_30min_kva, 'peak_load_pu', st.peak_load_pu,
               'hours_energized', round(st.seconds_energized / 3600.0, 2), 'load_seconds', to_jsonb(st.load_seconds),
               'max_top_oil_c', st.max_top_oil_c, 'max_hot_spot_c', st.max_hot_spot_c, 'max_hot_spot_at', st.max_hot_spot_at,
               'aging_hours', round(st.aging_hours, 3), 'rightsize', st.rightsize, 'resilience', st.resilience) END)
      ORDER BY n.kind, n.node_code), '[]'::jsonb)
    INTO v_nodes
    FROM public.ottoq_power_nodes n
    LEFT JOIN public.ottoq_ocpp_chargers c ON c.charger_id = n.charger_id
    LEFT JOIN public.ottoq_power_node_study st ON st.sim_run_id = v_run AND st.node_code = n.node_code
    LEFT JOIN LATERAL (SELECT * FROM public.ottoq_power_node_ticks t
                        WHERE t.sim_run_id = v_run AND t.node_code = n.node_code AND t.sim_clock_at = v_clock
                        ORDER BY t.tick_id DESC LIMIT 1) t ON true
    LEFT JOIN LATERAL (   -- a post's power at the one-line's clock, by the capture's own predicate
      SELECT sum((cs.last_meter_value->>'power_kw')::numeric) AS kw
        FROM public.ocpp_sessions cs JOIN public.stalls s ON s.id = cs.stall_id
       WHERE n.kind = 'post' AND s.ocpp_charger_id = n.charger_id AND cs.depot_id = p_depot_id AND cs.sim_run_id = v_run
         AND cs.status IN ('active'::public.ocpp_session_status, 'completed'::public.ocpp_session_status)
         AND cs.started_at <= v_clock AND (cs.ended_at IS NULL OR cs.ended_at >= v_clock)) pp ON true
   WHERE n.depot_id = p_depot_id;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('trip_id', tr.trip_id, 'node', tr.node_code, 'tripped_at_sim', tr.tripped_at_sim,
           'recovers_at_sim', tr.recovers_at_sim, 'posts_faulted', tr.posts_faulted, 'sessions_stopped', tr.sessions_stopped,
           'cars_on_posts', tr.cars_on_posts, 'actor', tr.actor) ORDER BY tr.tripped_at_sim), '[]'::jsonb)
    INTO v_trips FROM public.ottoq_power_node_trips tr WHERE tr.sim_run_id = v_run;

  RETURN jsonb_build_object('depot_id', p_depot_id, 'design', 'one_line_v1', 'sim_run_id', v_run, 'run_status', v_status,
    'as_of_sim', v_clock, 'site_meter_kw', v_meter, 'nodes', v_nodes, 'trips', v_trips,
    'says', 'Ratings are what is installed, at or above everything connected (rule 13). Nothing here limits a car.');
END $function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_bay_hold_car_eta(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamp with time zone, p_taxi_min numeric)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0553 (G283): the earliest a car holding a bay booking could be at the bay. NULL: it could come now, or it is not known;
-- a NULL never yields a hold. 'infinity': not before something it has not started (a charge it owes) or it has left.
DECLARE
  v RECORD; v_threshold numeric; v_end timestamptz; v_sess RECORD; v_min_per_pt numeric;
  v_taxi interval := make_interval(secs => GREATEST(COALESCE(p_taxi_min, 0), 0) * 60);
BEGIN
  IF p_sim_run_id IS NULL OR p_vehicle_id IS NULL OR p_clock IS NULL THEN RETURN NULL; END IF;
  SELECT current_state::text AS state, current_soc, config INTO v FROM public.vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF v.state IN ('offline', 'deployed', 'en_route_to_deployment', 'out_of_service', 'tow_requested') THEN
    RETURN 'infinity'::timestamptz;
  END IF;
  IF v.state IN ('in_wash_bay', 'in_detail_bay', 'in_service_bay') THEN
    RETURN GREATEST(COALESCE(NULLIF(v.config->>'service_ends_at', 'null')::timestamptz, p_clock), p_clock) + v_taxi;
  END IF;
  IF v.state IN ('charging_dcfc', 'charging_l2') THEN
    SELECT max(l.planned_end_sim) INTO v_end
      FROM public.ottoq_itinerary_legs l
     WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = p_vehicle_id
       AND l.leg_type IN ('charge_l2', 'charge_dcfc') AND l.status IN ('planned', 'active', 'in_progress')
       AND l.actual_end_sim IS NULL AND l.planned_end_sim > p_clock;
    -- 0785 (G505): with bay_hold_eta_reads_charge on, the end of the charge the car is on: a leg of its charger's kind
    -- that has begun. Never a charge leg it is not on: at a depot whose itinerary plans a charge the depot cannot give
    -- (G459), that leg ends hours after the car is full, and a car minutes from full would read as hours away.
    IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'bay_hold_eta_reads_charge', 0), 0) >= 1 THEN
      SELECT max(l.planned_end_sim) INTO v_end
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = p_vehicle_id
         AND l.leg_type = CASE v.state WHEN 'charging_dcfc' THEN 'charge_dcfc' ELSE 'charge_l2' END
         AND l.status IN ('planned', 'active', 'in_progress')
         AND l.actual_end_sim IS NULL AND l.planned_end_sim > p_clock
         AND (l.actual_start_sim IS NOT NULL OR l.planned_start_sim <= p_clock);
    END IF;
    IF v_end IS NULL THEN
      -- The charge has outrun its plan (G240). What is left, at this session's own pace so far; no pace, no ETA.
      SELECT o.started_at, o.soc_start INTO v_sess FROM public.ocpp_sessions o
       WHERE o.vehicle_id = p_vehicle_id AND o.sim_run_id = p_sim_run_id AND o.status = 'active'
       ORDER BY o.started_at DESC LIMIT 1;
      IF v_sess.started_at IS NULL OR COALESCE(v.current_soc, 0) - COALESCE(v_sess.soc_start, 0) < 2 THEN RETURN NULL; END IF;
      v_min_per_pt := EXTRACT(EPOCH FROM (p_clock - v_sess.started_at)) / 60.0 / (v.current_soc - v_sess.soc_start);
      v_end := p_clock + make_interval(secs => GREATEST(public.ottoq_effective_target_soc_at(p_vehicle_id, p_clock) - 1
                                                        - v.current_soc, 0) * v_min_per_pt * 60);
    END IF;
    RETURN v_end + v_taxi;
  END IF;
  v_threshold := COALESCE((SELECT vn.target_soc FROM public.ottoq_visit_needs vn
                            WHERE vn.vehicle_id = p_vehicle_id AND vn.status IN ('open', 'in_progress')
                              AND vn.sim_run_id = p_sim_run_id
                            ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1),
                          public.ottoq_default_target_soc()) - 1;
  IF COALESCE(v.current_soc, 0) < v_threshold THEN
    RETURN 'infinity'::timestamptz;   -- owes a charge it has not started: the needs card seats it in a bay only after
  END IF;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RETURN NULL;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_depot_constraint(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0783 (G503): where the depot's wall is, read as the engine can read it now, for the agent's board. Per resource
   (the service bays; the wash bays with the detail work they share; the charging posts), its units up, busy and idle
   now, the cars queued for it and the minutes of work they owe there, the minutes left of the work under way on it,
   and hours_to_clear: that work over its units, in hours. For the bays the line is public.ottoq_bay_line (0781), a
   car ready for a bay is one that owes no charge (ottoq.ottoq_vehicle_owes_charge_now, 0780), and the work under way
   is each active booking's planned end. For the posts the line is the kernel's own (ottoq_charge_queue_kernel_order),
   each car's minutes are the kernel's (ottoq_charge_order_minutes), and the work under way is what is left of each
   charge on the depot's charge clock (ottoq_charge_clock_remaining).
   exit_decided_by counts the cars waiting at the depot by the resource their exit waits on longest: for a bay, its
   turn and its work there (eta_min + open_min); for the posts, the work ahead of it in the kernel's line and on the
   posts now, over the posts up, and its own minutes. posts.queued_min_bays_decide is the minutes the line owes to cars
   whose exit a bay decides. wall is the resource with the most hours to clear. Read-only; an estimate, stated as one:
   the bays' own order (decide section (4b)) also ranks by urgency, and the cars still to come home are in no line.
   0836 (G541): a bay is busy when a held or active booking covers the clock, as well as by the cars' states; held_for_car_due counts the bays not busy that a booked car reaches within 10 minutes; and
   idle_with_car_ready counts neither, nor a ready car that is that car, is in another bay or is out of service. */
DECLARE
  v_ct jsonb := public.ottoq_charge_clock_model(p_depot_id);
  v_ev jsonb;
  v_bays jsonb; v_exit jsonb; v_res jsonb; v_wall jsonb;
  v_up int; v_down int; v_busy int; v_free int; v_q int; v_qmin numeric; v_prog numeric; v_qbay numeric;
BEGIN
  v_ev := public.ottoq_charge_clock_run_evidence(v_ct, p_sim_run_id, p_clock);

  -- the posts: up and down, free now, and the work under way on them
  SELECT count(*) FILTER (WHERE COALESCE(c.station_state, '') <> 'Faulted'),
         count(*) FILTER (WHERE c.station_state = 'Faulted')
    INTO v_up, v_down
    FROM stalls s LEFT JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
   WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc', 'l2');
  SELECT count(*) INTO v_free
    FROM stalls s JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
   WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc', 'l2') AND s.current_vehicle_id IS NULL
     AND c.station_state = 'Available'
     AND NOT (s.reserved_by IS NOT NULL AND COALESCE(s.reservation_expires_at, 'infinity'::timestamptz) > p_clock)
     AND NOT EXISTS (SELECT 1 FROM ottoq_stall_bookings b
                      WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id
                        AND b.state IN ('held', 'active', 'done', 'interrupted') AND b.during @> p_clock);
  SELECT count(*), COALESCE(sum(GREATEST(COALESCE((rm.c ->> 'm')::numeric, 0), 0)), 0)
    INTO v_busy, v_prog
    FROM vehicles cv
    JOIN stalls s ON s.id = cv.current_stall_id
    LEFT JOIN LATERAL (SELECT os.soc_start, os.started_at FROM ocpp_sessions os
                        WHERE os.stall_id = s.id AND os.status = 'active' AND os.vehicle_id = cv.id
                        ORDER BY os.started_at DESC LIMIT 1) ses ON true
    LEFT JOIN LATERAL (SELECT public.ottoq_charge_clock_remaining(
                                v_ct, s.stall_type::text,
                                public.ottoq_charge_clock_who(cv.id, cv.vehicle_class_code, cv.make, cv.model),
                                cv.battery_capacity_kwh, ses.soc_start, cv.current_soc,
                                public.ottoq_effective_target_soc_at(cv.id, p_clock), s.connector_max_kw, cv.inlet_max_kw,
                                extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
                                v_ev -> s.stall_type::text) AS c) rm ON ses.started_at IS NOT NULL
   WHERE cv.home_depot_id = p_depot_id AND cv.current_state::text IN ('charging_dcfc', 'charging_l2');

  -- each waiting car's finish on each resource it owes, the resource its exit waits on longest, and the lines' sums
  WITH fin AS (
    SELECT l.vehicle_id, l.lane AS res, l.eta_min + l.open_min AS finish, l.open_min AS owe_min
      FROM public.ottoq_bay_line(p_sim_run_id, p_depot_id, p_clock) l
    UNION ALL
    SELECT k.vehicle_id, 'posts',
           (v_prog + COALESCE(sum(COALESCE(m.minutes, 0)) OVER (ORDER BY k.kernel_pos
                                                                ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0))
             / GREATEST(v_up, 1) + COALESCE(m.minutes, 0),
           COALESCE(m.minutes, 0)
      FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, p_depot_id, p_clock) k
      LEFT JOIN public.ottoq_charge_order_minutes(p_sim_run_id, p_depot_id, p_clock) m ON m.vehicle_id = k.vehicle_id
  ), by_ AS (
    SELECT DISTINCT ON (f.vehicle_id) f.vehicle_id, f.res
      FROM fin f
     ORDER BY f.vehicle_id, f.finish DESC, CASE f.res WHEN 'service_bay' THEN 1 WHEN 'wash_bay' THEN 2 ELSE 3 END
  ), bs AS (
    --: 0836 (G541): each bay up, whether it is taken now (a held or active booking covers the clock), and the car
    --: a held or active booking brings to it within 10 minutes. The stall's pointer is not read: G547 found a set
    --: pointer with no car in the bay's state is a car that finished and leaves within the tick.
    SELECT s.id, s.stall_type::text AS lane,
           EXISTS (SELECT 1 FROM ottoq_stall_bookings b
                    WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id
                      AND b.state IN ('held', 'active') AND b.during @> p_clock) AS taken,
           (SELECT b.vehicle_id FROM ottoq_stall_bookings b
             WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id AND b.state IN ('held', 'active')
               AND lower(b.during) > p_clock AND lower(b.during) <= p_clock + interval '10 minutes'
             ORDER BY lower(b.during), b.vehicle_id LIMIT 1) AS due_car
      FROM stalls s
     WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('service_bay', 'wash_bay')
       AND COALESCE(s.status::text, '') NOT IN ('maintenance', 'closed')
  ), lanes AS (
    SELECT l.lane,
           (SELECT count(*) FROM bs WHERE bs.lane = l.lane AND bs.taken)::int AS taken,              --: 0836
           (SELECT count(*) FROM bs WHERE bs.lane = l.lane AND NOT bs.taken AND bs.due_car IS NOT NULL)::int AS held,
           (SELECT count(*) FROM stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = l.lane
                                            AND COALESCE(s.status::text, '') NOT IN ('maintenance', 'closed'))::int AS up,
           (SELECT count(*) FROM vehicles v WHERE v.home_depot_id = p_depot_id
               AND v.current_state::text = ANY (CASE l.lane WHEN 'service_bay' THEN ARRAY['in_service_bay']
                                                            ELSE ARRAY['in_wash_bay', 'in_detail_bay'] END))::int AS in_bay,
           (SELECT COALESCE(sum(GREATEST(extract(epoch FROM (upper(b.during) - p_clock)) / 60.0, 0)), 0)
              FROM ottoq_stall_bookings b JOIN stalls s ON s.id = b.stall_id
             WHERE b.sim_run_id = p_sim_run_id AND s.depot_id = p_depot_id AND s.stall_type::text = l.lane
               AND b.state = 'active' AND b.during @> p_clock)::numeric AS prog
      FROM (VALUES ('service_bay'), ('wash_bay')) AS l(lane)
  ), bay AS (
    --: 0836: busy is the larger of the cars in the bay by state and the bays taken, never more than the bays up; a
    --: bay held for a car due is not more than what is left; a ready car owes no charge, is not the car a bay is
    --: held for, and is not in another bay, in an emergency state or out of service.
    SELECT l.lane, l.up, LEAST(l.up, GREATEST(l.in_bay, l.taken))::int AS busy,
           LEAST(l.held, GREATEST(l.up - GREATEST(l.in_bay, l.taken), 0))::int AS held,
           l.prog, count(f.vehicle_id)::int AS q, COALESCE(sum(f.owe_min), 0) AS qmin,
           (count(f.vehicle_id) FILTER (
              WHERE NOT ottoq.ottoq_vehicle_owes_charge_now(f.vehicle_id, p_clock)
                AND NOT EXISTS (SELECT 1 FROM bs WHERE bs.lane = l.lane AND bs.due_car = f.vehicle_id)
                AND NOT EXISTS (SELECT 1 FROM vehicles rv
                                 WHERE rv.id = f.vehicle_id
                                   AND rv.current_state::text IN ('in_service_bay', 'in_wash_bay', 'in_detail_bay',
                                                                  'emergency_staged', 'tow_requested',
                                                                  'out_of_service'))))::int AS ready
      FROM lanes l LEFT JOIN fin f ON f.res = l.lane
     GROUP BY l.lane, l.up, l.in_bay, l.taken, l.held, l.prog
  ), post AS (
    SELECT count(*)::int AS q, COALESCE(sum(f.owe_min), 0) AS qmin,
           COALESCE(sum(f.owe_min) FILTER (WHERE b.res IN ('service_bay', 'wash_bay')), 0) AS qbay
      FROM fin f JOIN by_ b ON b.vehicle_id = f.vehicle_id
     WHERE f.res = 'posts'
  )
  SELECT (SELECT COALESCE(jsonb_agg(jsonb_build_object(
                   'resource', x.lane, 'units_up', x.up, 'busy_now', x.busy, 'idle_now', GREATEST(x.up - x.busy, 0),
                   'held_for_car_due', x.held,                                                          --: 0836
                   'idle_with_car_ready', LEAST(GREATEST(x.up - x.busy - x.held, 0), x.ready),
                   'queued_cars', x.q, 'queued_min', round(x.qmin, 0), 'in_progress_min', round(x.prog, 0),
                   'hours_to_clear', round((x.qmin + x.prog) / GREATEST(x.up, 1) / 60.0, 2))
                   ORDER BY x.lane DESC), '[]'::jsonb) FROM bay x),
         (SELECT COALESCE(jsonb_object_agg(z.res, z.n), '{}'::jsonb)
            FROM (SELECT b.res, count(*) AS n FROM by_ b GROUP BY b.res) z),
         p.q, p.qmin, p.qbay
    INTO v_bays, v_exit, v_q, v_qmin, v_qbay
    FROM post p;

  v_res := v_bays || jsonb_build_array(jsonb_build_object(
    'resource', 'posts', 'units_up', v_up, 'units_down', v_down, 'busy_now', v_busy, 'idle_now', v_free,
    'idle_with_car_ready', LEAST(v_free, v_q),
    'queued_cars', v_q, 'queued_min', round(v_qmin, 0), 'in_progress_min', round(v_prog, 0),
    'hours_to_clear', round((v_qmin + v_prog) / GREATEST(v_up, 1) / 60.0, 2),
    'queued_min_bays_decide', round(v_qbay, 0)));
  SELECT r INTO v_wall FROM jsonb_array_elements(v_res) r
   ORDER BY (r ->> 'hours_to_clear')::numeric DESC, r ->> 'resource' LIMIT 1;
  RETURN jsonb_build_object(
    'resources', v_res,
    'wall', v_wall ->> 'resource',
    'exit_decided_by', v_exit,
    'lesson', format('The %s are the wall: %s hours of work queued for %s of them, %s cars waiting.%s',
                     CASE v_wall ->> 'resource' WHEN 'service_bay' THEN 'service bays' WHEN 'wash_bay' THEN 'wash bays'
                                                ELSE 'charging posts' END,
                     v_wall ->> 'hours_to_clear', v_wall ->> 'units_up', v_wall ->> 'queued_cars',
                     CASE WHEN v_wall ->> 'resource' <> 'posts' AND v_qbay > 0
                          THEN format(' %s of the %s minutes of charge the line owes are for cars whose exit a bay decides.',
                                      round(v_qbay, 0), round(v_qmin, 0))
                          ELSE '' END));
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_operator_start_run(p_scenario_code text, p_seed bigint DEFAULT NULL::bigint, p_run_by text DEFAULT 'operator_demo'::text, p_start_clock timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_catalog'
AS $function$
DECLARE
  c_world  constant bigint := hashtext('ottoq_recert_runner')::bigint;   -- the key ottoq_try_world_lock takes
  v_int    jsonb := '[]'::jsonb;
  v_ok     boolean;
  v_run    uuid;
  v_t0     timestamptz := clock_timestamp();
  v_waited numeric;
  r        record;
BEGIN
  IF p_scenario_code IS NULL OR btrim(p_scenario_code) = '' THEN
    RAISE EXCEPTION 'ottoq_operator_start_run: scenario_code required';
  END IF;

  -- A hand-run pair holds no lock this door can wait on, only the rows it has written; give its rollback longer than
  -- the API role's 8 s. Transaction-local, and ottoq_sim_run_scenario restores whatever it finds here.
  PERFORM set_config('lock_timeout', '15s', true);

  -- 1. Cancel every running check.
  FOR r IN
    SELECT a.pid, a.application_name, a.query_start,
           CASE WHEN a.query ~* 'ottoq_recert_runner'                 THEN 'recertification pair'
                WHEN a.query ~* 'ottoq_dial_(experiment_runner|pair)' THEN 'dial experiment pair'
                WHEN a.query ~* 'ottoq_ab_pair'                       THEN 'A/B pair'
                ELSE 'determinism pair' END AS kind
      FROM pg_stat_activity a
     WHERE a.pid <> pg_backend_pid()
       AND a.datname = current_database()
       AND COALESCE(a.query, '') !~* 'migration-version:'
       AND (   a.pid IN (SELECT l.pid FROM pg_locks l
                          WHERE l.locktype = 'advisory' AND l.granted AND l.objsubid = 1
                            AND ((l.classid::bigint << 32) | l.objid::bigint) = c_world)
            OR (a.state = 'active' AND a.query ~* 'ottoq_(determinism|dial|ab)_pair\s*\('))
     ORDER BY a.query_start, a.pid
  LOOP
    BEGIN
      v_ok := pg_cancel_backend(r.pid);
    EXCEPTION WHEN OTHERS THEN
      v_ok := false;   -- e.g. a superuser's backend: reported, and the start below still tries
    END;
    v_int := v_int || jsonb_build_object(
      'pid', r.pid, 'kind', r.kind, 'application', r.application_name,
      'running_s', round(extract(epoch FROM (v_t0 - r.query_start))::numeric, 1),
      'cancelled', COALESCE(v_ok, false));
  END LOOP;

  -- 2. Take the world lock: waits for a cancelled holder's rollback, and no check can begin until this run is live.
  PERFORM pg_advisory_xact_lock(c_world);
  v_waited := round((extract(epoch FROM (clock_timestamp() - v_t0)) * 1000)::numeric);

  -- 3. Start the run through the one start there is.
  v_run := public.ottoq_sim_run_scenario(p_scenario_code => p_scenario_code, p_seed => p_seed,
                                         p_run_by => COALESCE(p_run_by, 'operator_demo'),
                                         p_start_clock => p_start_clock);
  IF v_run IS NULL THEN
    RAISE EXCEPTION 'ottoq_operator_start_run: the scenario start returned no run for %', p_scenario_code;
  END IF;

  -- 4. Say what the start interrupted, where the run is read.
  IF jsonb_array_length(v_int) > 0 THEN
    UPDATE public.ottoq_sim_runs
       SET notes = COALESCE(notes, '') || ' | operator start interrupted '
                   || COALESCE((SELECT string_agg(COALESCE(e->>'kind', 'check') || ' (pid ' || (e->>'pid') || ', '
                                                  || COALESCE(e->>'running_s', '?') || ' s'
                                                  || CASE WHEN (e->>'cancelled')::boolean THEN '' ELSE ', NOT cancelled' END
                                                  || ')', '; ' ORDER BY (e->>'pid')::int)
                                  FROM jsonb_array_elements(v_int) e), 'a check')
                   || '; it re-runs after this run ends'
     WHERE sim_run_id = v_run;
  END IF;

  RETURN jsonb_build_object('ok', true, 'sim_run_id', v_run, 'interrupted', v_int, 'waited_ms', v_waited);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_ask_repair_green_light()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0753 (G467): a repair that needs a technician's green-light asks for one when it is done. Before 0753 nothing asked
-- after a bay repair, so the decide's redeploy door, which waits for one, could never let the car go, and the deploy
-- planner's door, which does not wait, always did. AFTER UPDATE OF atoms on ottoq_visit_needs, on a visit carrying a done
-- green-light atom. SECURITY DEFINER, so whoever marks the repair done, the question can be written; and a question that
-- cannot be written is a warning, never the repair's: the departure test then holds the car with nothing asked, which
-- the warning names.
DECLARE
  v_a jsonb; v_svc text; v_done timestamptz; v_twin boolean; v_seed bigint;
BEGIN
  IF NEW.sim_run_id IS NULL
     OR COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'repair_needs_its_green_light', 0), 0) < 1 THEN
    RETURN NULL;
  END IF;
  FOR v_a IN SELECT e.value FROM jsonb_array_elements(NEW.atoms) AS e LOOP
    CONTINUE WHEN NOT COALESCE((v_a ->> 'requires_tech_greenlight')::boolean, false)
               OR COALESCE(v_a ->> 'status', 'pending') <> 'done';
    v_svc := v_a ->> 'svc';
    -- done by this update: the same service was not done with this done_at before it
    CONTINUE WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(OLD.atoms) AS o
                           WHERE o.value ->> 'svc' = v_svc AND COALESCE(o.value ->> 'status', 'pending') = 'done'
                             AND o.value ->> 'done_at' IS NOT DISTINCT FROM v_a ->> 'done_at');
    -- one question at a time for the car, and none once one made since this visit opened was approved
    CONTINUE WHEN EXISTS (SELECT 1 FROM public.ottoq_ops_approvals ap
                           WHERE ap.vehicle_id = NEW.vehicle_id AND ap.approval_type = 'tech_greenlight'
                             AND (ap.status = 'pending' OR (ap.status = 'approved' AND ap.created_at >= NEW.created_at)));
    SELECT COALESCE(NULLIF(v_a ->> 'done_at', '')::timestamptz, r.sim_clock_current), COALESCE(r.random_seed, 42)
      INTO v_done, v_seed
      FROM public.ottoq_sim_runs r WHERE r.sim_run_id = NEW.sim_run_id;
    SELECT COALESCE(d.feed_mode, 'sim') = 'sim' INTO v_twin FROM public.depots d WHERE d.id = NEW.depot_id;
    v_twin := COALESCE(v_twin, true);
    BEGIN
      INSERT INTO public.ottoq_ops_approvals (approval_type, vehicle_id, visit_id, sim_run_id, depot_id, payload,
                                             requested_at, decide_after, expires_at, priority)
      VALUES ('tech_greenlight', NEW.vehicle_id, NEW.visit_id, NEW.sim_run_id, NEW.depot_id,
              jsonb_build_object('svc', v_svc, 'est_min', v_a ->> 'est_min', 'repaired_at', v_done, 'asked_by', '0753'),
              v_done,
              -- the twin's own technician delay, drawn as twin.ottoq_sim_advance_visit_atoms draws it; a person now
              CASE WHEN v_twin
                   THEN v_done + ((15 + floor(twin.ottoq_sim_seeded_random(v_seed, NEW.vehicle_id::text || ':glDelay') * 45))::text
                                  || ' minutes')::interval
                   ELSE v_done END,
              CASE WHEN v_twin THEN v_done + interval '120 minutes' ELSE 'infinity'::timestamptz END,
              'high');
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0753 green-light question (vehicle % visit % svc %): % %', NEW.vehicle_id, NEW.visit_id, v_svc,
                    SQLSTATE, SQLERRM;
    END;
  END LOOP;
  RETURN NULL;
END
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_reopen_declined_repair()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0753 (G467): a technician who declines a repair's green-light has not accepted the repair, so it is done again: each
-- done green-light atom on the question's visit goes back to pending, the decline recorded on it. The departure test
-- then holds the car on open work, and the recheck sends it back to the service bay. AFTER UPDATE OF status on
-- ottoq_ops_approvals, for a pending tech_greenlight turned declined. SECURITY DEFINER, as the question's trigger; a
-- re-open that cannot be written is a warning, and the car is still held, by its unapproved green-light.
DECLARE v_atoms jsonb; v_new jsonb := '[]'::jsonb; v_a jsonb; v_n int := 0;
BEGIN
  IF NEW.sim_run_id IS NULL OR NEW.visit_id IS NULL
     OR COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'repair_needs_its_green_light', 0), 0) < 1 THEN
    RETURN NULL;
  END IF;
  SELECT vn.atoms INTO v_atoms FROM public.ottoq_visit_needs vn
   WHERE vn.visit_id = NEW.visit_id AND vn.status IN ('open', 'in_progress');
  IF v_atoms IS NULL THEN
    RETURN NULL;
  END IF;
  FOR v_a IN SELECT e.value FROM jsonb_array_elements(v_atoms) AS e LOOP
    IF COALESCE((v_a ->> 'requires_tech_greenlight')::boolean, false) AND COALESCE(v_a ->> 'status', 'pending') = 'done' THEN
      v_a := (v_a - 'done_at' - 'started_at' - 'ends_at' - 'performed_by')
             || jsonb_build_object('status', 'pending',
                  'reopened', COALESCE(v_a -> 'reopened', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                      'at', NEW.decided_at, 'reason', 'green_light_declined', 'approval_id', NEW.approval_id,
                      'decided_by', NEW.decided_by, 'done_at', v_a -> 'done_at')));
      v_n := v_n + 1;
    END IF;
    v_new := v_new || jsonb_build_array(v_a);
  END LOOP;
  IF v_n > 0 THEN
    BEGIN
      UPDATE public.ottoq_visit_needs SET atoms = v_new WHERE visit_id = NEW.visit_id;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0753 re-open after a declined green-light (visit %): % %', NEW.visit_id, SQLSTATE, SQLERRM;
    END;
  END IF;
  RETURN NULL;
END
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_departure_clear(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamp with time zone, p_need_readiness boolean DEFAULT true)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  -- 0543 (CLAUDE.md rule 9, Chase 2026-09-27): a car leaves only when nothing it needs is left. Its charge is at its
  -- effective target - 1 (G244's one rule), and no service on its open visit is open or in progress. With
  -- p_need_readiness the readiness check must be done too (the dispatchers). Without it (the recheck) the readiness
  -- check is left to the staging it is done in. A car with no SoC on record is not clear.
  -- 0555 (G290): and it carries no vehicle fault that has not been repaired. The fault lives in config.exception, which
  -- neither the charge nor the card shows, so Waymo-AV-011 left with a steering/brake fault on 0410's run.
  -- 0605 (Chase 2026-10-02): and its owner has not asked OTTO-Q to keep it until later on this run (a hold is "not
  -- before" and can only delay a departure), and no owner service order placed this tick is still waiting to be put on
  -- its visit. A finished car that is held fails here and nowhere else, so 0543's recheck leaves it parked in staging.
  SELECT COALESCE(v.current_soc >= public.ottoq_effective_target_soc_at(v.id, p_clock) - 1, false)
     AND NOT public.ottoq_vehicle_fault_open(v.config)
     AND NOT EXISTS (
           SELECT 1
             FROM public.ottoq_visit_needs vn
             CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
            WHERE vn.vehicle_id = v.id
              AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
              AND vn.status IN ('open', 'in_progress')
              AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')
              AND (p_need_readiness OR a->>'svc' <> 'readiness_check'))
     AND NOT public.ottoq_owner_departure_blocked(v.id, p_sim_run_id, p_clock)
     -- 0845 (rule 9): and it owes the service bay's tire robot no job, a worn set or a rotation that is due, as the
     -- needs card grades them must-do. A car on the depot when its run began has no visit, so its tire job is on its
     -- card alone, and this test read only the visit: a charged car with a worn set was clear to leave.
     AND NOT public.ottoq_tire_job_owed(v.id, p_clock)
     -- 0866 (rule 9, G554): and the needs card grades no other service must-do that no open visit carries. A car on
     -- the depot when its run began has no visit, and a visit need not carry every must-do the card raises (a software
     -- update the observer's daily wave never drew), so a car could leave with one open. The departure recheck puts the
     -- work on the visit, which then holds the car until it is done.
     AND cardinality(public.ottoq_card_work_owed(v.id, p_sim_run_id, p_clock)) = 0
     -- 0753 (G467): with repair_needs_its_green_light on, a repair done on its open visit that needs a technician's
     -- green-light has one approved since the visit opened, as the decide's own redeploy door has always asked
     AND (COALESCE(public.ottoq_policy_get(p_sim_run_id, 'repair_needs_its_green_light', 0), 0) < 1
          OR NOT EXISTS (
               SELECT 1
                 FROM public.ottoq_visit_needs vg
                 CROSS JOIN LATERAL jsonb_array_elements(vg.atoms) g
                WHERE vg.vehicle_id = v.id
                  AND COALESCE(vg.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                    = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                  AND vg.status IN ('open', 'in_progress')
                  AND COALESCE((g->>'requires_tech_greenlight')::boolean, false)
                  AND COALESCE(g->>'status', 'pending') = 'done'
                  AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals ap
                                   WHERE ap.vehicle_id = v.id AND ap.approval_type = 'tech_greenlight'
                                     AND ap.status = 'approved' AND ap.created_at >= vg.created_at)))
    FROM public.vehicles v
   WHERE v.id = p_vehicle_id;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_departure_open_items(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamp with time zone, p_need_readiness boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0855: public.ottoq_departure_clear's no, item by item. The test stays the one decider; this explains it, clause for
  -- clause in its order, and 0855 V3 asserts the two agree on every car at the twin depot. Empty = clear.
  WITH v AS (SELECT * FROM public.vehicles WHERE id = p_vehicle_id),
  items AS (
    SELECT 1 AS ord, jsonb_build_object('kind', 'charge_short', 'soc_pct', v.current_soc,
                                        'target_pct', public.ottoq_effective_target_soc_at(v.id, p_clock)) AS item
      FROM v WHERE NOT COALESCE(v.current_soc >= public.ottoq_effective_target_soc_at(v.id, p_clock) - 1, false)
    UNION ALL
    SELECT 2, jsonb_build_object('kind', 'fault_open') FROM v WHERE public.ottoq_vehicle_fault_open(v.config)
    UNION ALL
    SELECT 3, jsonb_build_object('kind', 'service_open', 'svc', a->>'svc', 'status', COALESCE(a->>'status', 'pending'),
                                 'visit_id', vn.visit_id)
      FROM public.ottoq_visit_needs vn
      CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
     WHERE vn.vehicle_id = p_vehicle_id
       AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       AND vn.status IN ('open', 'in_progress')
       AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')
       AND (p_need_readiness OR a->>'svc' <> 'readiness_check')
    UNION ALL
    SELECT 4, jsonb_build_object('kind', 'owner_hold') FROM v WHERE public.ottoq_owner_departure_blocked(v.id, p_sim_run_id, p_clock)
    UNION ALL
    SELECT 5, jsonb_build_object('kind', 'tire_job_owed') FROM v WHERE public.ottoq_tire_job_owed(v.id, p_clock)
    UNION ALL
    -- 0866 (G554): a service the needs card grades must-do that no open visit carries, one item a service
    SELECT 6, jsonb_build_object('kind', 'card_work_owed', 'svc', s.svc)
      FROM unnest(public.ottoq_card_work_owed(p_vehicle_id, p_sim_run_id, p_clock)) AS s(svc)
    UNION ALL
    SELECT 7, jsonb_build_object('kind', 'repair_needs_green_light', 'visit_id', vg.visit_id, 'svc', g->>'svc')
      FROM public.ottoq_visit_needs vg
      CROSS JOIN LATERAL jsonb_array_elements(vg.atoms) g
     WHERE COALESCE(public.ottoq_policy_get(p_sim_run_id, 'repair_needs_its_green_light', 0), 0) >= 1
       AND vg.vehicle_id = p_vehicle_id
       AND COALESCE(vg.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       AND vg.status IN ('open', 'in_progress')
       AND COALESCE((g->>'requires_tech_greenlight')::boolean, false)
       AND COALESCE(g->>'status', 'pending') = 'done'
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals ap
                        WHERE ap.vehicle_id = p_vehicle_id AND ap.approval_type = 'tech_greenlight'
                          AND ap.status = 'approved' AND ap.created_at >= vg.created_at)
  )
  SELECT COALESCE(jsonb_agg(item ORDER BY ord, item->>'svc'), '[]'::jsonb) FROM items
$function$;


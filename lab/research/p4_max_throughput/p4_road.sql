-- P4, the road as a ride-hail car lives it. LAB ONLY; run after p4_traps.sql and ridehail_v1.sql, in place of
-- ridehail_real_mileage.sql and ridehail_trip_home.sql.
--
-- What was wrong: every car out of the depot drove all the time, whether or not a rider asked for it. At 300 cars 7% of the
-- hours out were driven for nobody, at 600 to 1,000 cars 14 to 16%, and the self-driving computer drew 0.3 kW where
-- Waymo's draws about 1 (an analyst's estimate, https://insideevs.com/features/794319/autonomous-car-power-consumption/,
-- read 2026-12-30; the same page has 1.5 to 3 kW as typical for the industry and 1.1 kW as Rivian's aim).
--
-- What this does:
--   working   a car works in blocks of 45 minutes; the share of the cars out that work is riders asked for / cars out, at
--             most all of them. A working car covers 143 miles over the 13.7 hours riders ask for it each day, so 10.4 miles
--             an hour with its stops and its driving between riders in it. 143 is this lab's division of two "more than"
--             figures: over 7 million miles a week, over 7,000 Waymo cars, December 2026
--             (https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/, read 2026-12-29). It may be low: the
--             same page's 925,000 rides a week, at California's 8.2 to 8.6 miles driven for each trip, is 154 to 162 miles a car.
--             California alone is nearer 208 (13.12 million miles in September 2026,
--             https://evxl.co/2026/12/15/waymo-california-empty-miles-49-percent-september-trips/, over about 2,100 cars, this
--             lab's estimate from https://techcrunch.com/2026/09/24/waymo-is-scaling-fast-heres-what-the-fleet-data-shows/). The
--             size of a fleet moves nearly one for one with this figure: sweeps/miles.json.
--   parked    a car out with no rider stands still at 0.5 kW until its next call. AN ASSUMPTION: no public figure was found
--             for a parked robotaxi. A car that keeps its computer and its cabin on would draw about 1.5 kW (sweeps/inputs.json).
--   energy    the engine's own formula (0.28 kWh a mile and up, cabin air by the weather), with the computer at 1.0 kW:
--             about 0.45 kWh a mile out of the battery, all in, the same for every model. That is not the measure EPA uses for an
--             I-Pace (0.44, at the wall, without the self-driving hardware). Reported with the hardware on: 0.49 to 0.53
--             (https://rideai.substack.com/p/avs-vs-subways, read 2026-12-29), and 0.48 at the wall for the 2026 Hyundai Ioniq 5
--             "Robo taxi", against 0.30 for the same car without it (https://xoompark.co/guides/fleet-charging-schedule, which cites
--             fueleconomy.gov; not opened there): about 0.40 to 0.45 out of the battery.
--   the way home  the car is at a point drawn evenly in a disc of 5 km around the depot, driven at the same speed; a
--             working car has a rider aboard 52% of the time (California, third quarter of 2026: 47.9% of the miles were
--             empty, the same page as above) and drops them off first, up to 17 minutes. The 5 km, the 17 minutes and the
--             45-minute blocks are assumptions.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES
  ('trip_home_radius_km', 'LAB: radius of the disc a ride-hail car is found in when it is called home.', 5, 1, 60, 'public.ottoq_trip_geometry (lab patch)'),
  ('lab_work_kmh', 'LAB: a working car''s speed, stops and empty driving included.', 16.8, 5, 80, 'twin.ottoq_sim_advance_deployed_telemetry (lab patch)'),
  ('lab_standby_kw', 'LAB: what a parked car draws.', 0.5, 0, 5, 'twin.ottoq_sim_advance_deployed_telemetry (lab patch)'),
  ('lab_rider_aboard_share', 'LAB: share of working time with a rider aboard.', 0.52, 0, 1, 'lab.finish_ride_min'),
  ('lab_finish_ride_max_min', 'LAB: longest ride left to finish when a car is called.', 17, 0, 60, 'lab.finish_ride_min'),
  ('lab_air_mean_c', 'LAB: the average outside air of every day of the run, degrees C (p4_air.sql).', 20, -40, 50, 'public.ottoq_variability_cards')
ON CONFLICT (param_key) DO NOTHING;

-- cars riders ask for, exactly as twin.ottoq_sim_auto_dispatch_tick reads it
CREATE OR REPLACE FUNCTION lab.riders_ask(p_run uuid, p_clock timestamptz) RETURNS int LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT floor((SELECT count(*) FROM vehicles WHERE category = 'autonomous' AND home_depot_id = r.depot_id)
               * ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int,
                   ottoq_policy_get(p_run, 'deploy_peak_fraction', COALESCE((s.fleet_overrides->>'target_deployed_fraction')::numeric, 0.90)))
               * COALESCE((s.fleet_overrides->>'dispatch_rate_multiplier')::numeric, 1.0))::int
    FROM ottoq_sim_runs r LEFT JOIN ottoq_sim_scenarios s ON s.scenario_code = COALESCE(r.scenario_code, 'normal_day')
   WHERE r.sim_run_id = p_run LIMIT 1
$f$;
-- the 45-minute block a car is in, its edges the car's own
CREATE OR REPLACE FUNCTION lab.block(p_run uuid, p_vehicle uuid, p_clock timestamptz, p_minutes numeric) RETURNS text LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT p_vehicle::text || ':' || floor((EXTRACT(EPOCH FROM (p_clock - r.sim_clock_start)) / 60.0) / p_minutes
           + ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'phase:' || p_vehicle::text))::text
    FROM ottoq_sim_runs r WHERE r.sim_run_id = p_run
$f$;
CREATE OR REPLACE FUNCTION lab.working(p_run uuid, p_vehicle uuid, p_clock timestamptz, p_share numeric) RETURNS boolean LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT p_share >= 1 OR ottoq_sim_seeded_random((SELECT COALESCE(random_seed, 42) FROM ottoq_sim_runs WHERE sim_run_id = p_run),
                                                 'work:' || lab.block(p_run, p_vehicle, p_clock, 45)) < p_share
$f$;
CREATE OR REPLACE FUNCTION lab.work_share(p_run uuid, p_clock timestamptz) RETURNS numeric LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT LEAST(1.0, lab.riders_ask(p_run, p_clock)::numeric
                    / GREATEST(1, (SELECT count(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id = p_run AND status = 'active')))
$f$;
-- minutes a called car needs to drop its rider off first (0 when it has none)
CREATE OR REPLACE FUNCTION lab.finish_ride_min(p_run uuid, p_vehicle uuid, p_clock timestamptz, p_working boolean) RETURNS numeric LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT CASE WHEN p_working AND ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'aboard:' || k.b) < ottoq_policy_get(p_run, 'lab_rider_aboard_share', 0.52)
              THEN round((ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'left:' || k.b) * ottoq_policy_get(p_run, 'lab_finish_ride_max_min', 17))::numeric, 1)
              ELSE 0 END
    FROM ottoq_sim_runs r, LATERAL (SELECT lab.block(p_run, p_vehicle, p_clock, 10) AS b) k WHERE r.sim_run_id = p_run
$f$;

-- the step that moves the cars that are out
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '  v_publish BOOLEAN;  -- 0692: the run''s twin_operator_publish flag',
  '  v_publish BOOLEAN;  -- 0692: the run''s twin_operator_publish flag
  v_lab_share numeric := lab.work_share(p_sim_run_id, p_sim_clock_now);
  v_lab_kmh numeric := ottoq_policy_get(p_sim_run_id, ''lab_work_kmh'', 16.8);
  v_lab_working boolean;');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  'v_avg_speed   := 20 + ottoq_sim_seeded_random(v_seed, ''speed:'' || v_salt) * 70;',
  'v_lab_working := v_dispatch.status = ''returning'' OR lab.working(p_sim_run_id, v_dispatch.vehicle_id, p_sim_clock_now, v_lab_share);
    -- speed times moving share averages lab_work_kmh (the moving share averages 0.625)
    v_avg_speed   := v_lab_kmh / 0.625 * (0.45 + 1.10 * ottoq_sim_seeded_random(v_seed, ''speed:'' || v_salt));
    IF NOT v_lab_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  'v_discharge_kw := v_discharge_kw * COALESCE(v_dispatch.v_cons_scalar, 1.0);',
  'v_discharge_kw := v_discharge_kw * COALESCE(v_dispatch.v_cons_scalar, 1.0);
    IF NOT v_lab_working THEN v_discharge_kw := ottoq_policy_get(p_sim_run_id, ''lab_standby_kw'', 0.5); END IF;');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  'GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,''return_eta_minutes'',30), 30)));
      BEGIN',
  'GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,''return_eta_minutes'',30), 30)))
                   + lab.finish_ride_min(p_sim_run_id, v_dispatch.vehicle_id, p_sim_clock_now, v_lab_working);
      BEGIN');
--    a car that stands still drives no miles, and the step then read an incident it had never looked up
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '    v_incident := NULL;
',
  '    SELECT NULL::text AS out_kind, NULL::text AS out_sev, false AS out_requires_tow INTO v_incident;
');
-- the computer and sensors
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_compute_discharge_rate'),
  'v_accessory_kw     NUMERIC := 0.3;', 'v_accessory_kw     NUMERIC := 1.0;');
-- where the car is when it is called, and how fast it drives home: the speed a working car keeps, not the mean of every
-- packet it ever sent (the same number, and a read that grew with the day)
SELECT lab.swap(lab.fn('public', 'ottoq_trip_geometry'),
  'v_raw := radius_km * (1.0 - abs(2.0*progress - 1.0));',
  'v_raw := public.ottoq_policy_get(p_sim_run_id, ''trip_home_radius_km'', 5) * sqrt(twin.ottoq_sim_seeded_random(v_seed, ''trip_home:''||p_vehicle_id::text||'':''||v_disp.dispatched_at::text));');
SELECT lab.swap(lab.fn('public', 'ottoq_computed_eta_minutes'),
  '  SELECT COALESCE(avg(tp.speed_kmh), 35.2) INTO v_speed
    FROM public.ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id AND tp.sim_run_id = p_sim_run_id
     AND tp.sim_clock_at <= p_sim_clock AND tp.speed_kmh > 0;',
  '  v_speed := public.ottoq_policy_get(p_sim_run_id, ''lab_work_kmh'', 16.8);');

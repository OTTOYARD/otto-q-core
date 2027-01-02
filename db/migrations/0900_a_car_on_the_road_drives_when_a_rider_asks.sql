-- migration-version: PENDING
-- migration-name:    0900_a_car_on_the_road_drives_when_a_rider_asks
--
-- 0900  **A car of the twin that is out drives when riders ask for it, at the pace and with the power of a real robotaxi,
--       and stands still when they do not. Behind a switch, which is off.**
--
-- WHY. In the twin every car that is out of the depot drives all the time, whether a rider asks for it or not: 20 to 90
--   km/h for 40 to 85% of each minute, 21 miles and 9.4 kWh in an hour (measured on a live-style day of 250 cars on a
--   copy, run 905cc55e-6fe9-4ffd-b63b-10beba73b545, in air of about 0 degrees). A real robotaxi covers about 143 miles a
--   day: over 7 million miles a week with over 7,000 Waymo cars, December 2026
--   (https://evxl.co/2026/12/23/waymo-2026-15-cities-7000-vehicles-925000-weekly-rides/, read 2026-12-29; the division is
--   the lab's). On the lab's days, where a car works only when riders ask, a car that is out covers about 10 miles in an
--   hour and uses about 4.2 kWh. So 250 cars in the live twin ask for twice the power that 250 real ones would: on that
--   day all 30 chargers were busy from morning to evening and only 87 of 202 charges began within 30 minutes. The depot
--   was not too small. The cars drove twice as far as cars do.
--
-- §1 WHAT THIS DOES. One number switches it on, road_work_kmh, the pace of a working car with its stops and its empty
--   driving in it. At 0 nothing changes. The lab's value is 16.8, which is 143 miles over the 13.7 hours a day that
--   riders ask for a car.
--   (a) Work. The cars that are out take turns. In each block of 45 minutes, whose edges are each car's own, the share of
--       them that works is the cars that riders ask for over the cars that are out, and at most all. A car that drives
--       home works. A working car drives; one that does not stands still and draws road_standby_kw.
--   (b) Power. The engine's own formula is kept (power by speed, cabin by the weather, more in the cold), but the
--       self-driving computer and its sensors draw road_computer_kw in place of 0.3: 1.0, an analyst's estimate for
--       Waymo's (https://insideevs.com/features/794319/autonomous-car-power-consumption/, read 2026-12-30). The formula
--       now stands once, in twin.ottoq_sim_discharge_kw, with the computer's share as an argument, and
--       twin.ottoq_sim_compute_discharge_rate asks it with 0.3. The planner of 0886 foresees the hours with the same
--       computer, the same pace and the same standby power (public.ottoq_gate_keep, public.ottoq_hours_ahead). Its own
--       numbers for them, call_plan_speed_kmh and call_plan_standby_kw, count while the road is switched off, so the two
--       can never come apart.
--   (c) The way home. A car that is called is somewhere in a circle of road_home_radius_km around the depot, drawn evenly
--       for each trip, and not at a point of one long way out and back that grows with the day's miles
--       (public.ottoq_trip_geometry). It drives home at the pace of a working car (public.ottoq_computed_eta_minutes).
--       And a working car has a rider aboard for road_rider_aboard_share of its time: that rider gets out first, which
--       takes up to road_finish_ride_max_min minutes. Who has a rider, and for how long, is the word of
--       public.ottoq_car_on_the_road (0886), which said 'busy, and free at once' for every car until now: so the planner
--       of 0886 and the surplus call of the night (ottoq.ottoq_plan_dispatch_tick) reckon with the same minutes as the
--       drive itself, and the line of 0894 knows which cars stood without a rider. On the map
--       (public.ottoq_vehicle_position, and with it the place in each message) a car that drives home comes nearer, by
--       the share of its drive that has passed.
--   (d) The start. A run that opens on a fleet that has been at work (0898) gives each car on the road a trip that
--       explains its battery. With the road switched on that trip is reckoned at the road's pace: 13.7 hours of work in a
--       day of 24 and the rest parked. So the trips are longer and the miles fewer.
--
-- §2 OFF. Every place asks one function for the pace, twin.ottoq_road_kmh. With road_work_kmh at 0 it says 0, and each
--   place does what it did, by the same words: the speed, the power with 0.3 for the computer, the way home, the start.
--   It says 0 as well in a run of the real depot (run_by production_live), whatever the number: a row at the depot is
--   read by such a run too, and there a car's own reports say where it is and how it drives. The draws for the twin's
--   chance are salted as before, and the new ones have names of their own, so no other draw moves.
--
-- §3 WHAT THIS DOES NOT DO. It decides nothing about a car: OTTO-Q calls, charges and cleans by its own rules, on other
--   facts. It does not raise the number of cars that riders ask for, and no car is sent home for standing still. It
--   leaves the dirt and the upkeep by the kilometer as they are, so a car gathers about half of them in a day. THE DIRT
--   NEEDS ITS SECOND NUMBER WITH IT: the twin adds dirt by the kilometer (soil_rate_per_km, 0.0016 at the twin depot) and
--   takes some off for every minute a car is out (soil_decay_per_tick, 0.010 there), driving or not. At the road's pace
--   that second number takes off nearly all that the first one adds, and no car's sensors would ever be due. The lab's
--   days run with soil_decay_per_tick at 0.005. So who sets road_work_kmh sets soil_decay_per_tick to 0.005 with it, and
--   back with it. FAULTS AND ACCIDENTS BECOME RARER WITH IT: a car that stands sends no fault code and has no accident,
--   and accidents go by the mile. For each hour that a car is out about 57% of the fault codes are left (13.7 hours of
--   24), and about half of the accidents. Who tests the rules for faults with the road switched on plants faults, or
--   raises their rate. THE LADDERS' GUARD COUNTS THE DRIVE ALONE: the rung that calls a car when its battery would just
--   last for the way home (critical_reserve) reckons with the drive, and not with the minutes until the rider is out. So
--   it can be up to 3.4 points short, 17 minutes at 0.20% a minute. The return percentage calls first, at 15% at the
--   latest. With the rider's minutes in it the guard could lie above 15% and would be the rule in its place, and that is
--   a decision of its own. Each call's record carries both: the drive as the ladder saw it (eta_min), and the rider's
--   minutes (ride_min). While a car works its place on the map stays at one point of its circle: it does not wander with
--   its riders. ASSUMPTIONS, each a dial: 143 miles a day may be low (California's cars cover nearer 208, and the same
--   page's 925,000 rides a week would be 154 to 162); nobody has published what a parked robotaxi draws, 0.5 kW is a
--   guess, and one that keeps its computer and cabin on would draw about 1.5; the 5 km and the 17 minutes are guesses
--   too, and the 52% come from California's third quarter of 2026, where 47.9% of the miles were empty
--   (https://evxl.co/2026/12/15/waymo-california-empty-miles-49-percent-september-trips/, read 2026-12-29). The size of a
--   fleet moves nearly one for one with the miles (lab/research/p4_max_throughput/sweeps/miles.json). EVERY LIVE FIGURE
--   CHANGES WITH IT, so no figure from before and after may stand side by side.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back, with twenty cars out and riders asking
--   for all of them, for none, and for about half. Off: every car drives, and the formula gives for a grid of speeds,
--   airs and shares what it gave. On: with no rider asking every car stands still and draws the standby power, with all
--   asked for every car drives, on average at the pace set, and with half asked for about half of them do. The power of a
--   working car is the formula's with the computer's share. A called car is within the circle, and its drive home takes
--   the time that this distance takes, and up to 17 minutes more with a rider aboard. The planner's own look at a car
--   (public.ottoq_car_on_the_road) says for each called car whether it had a rider and how long that ride still was, to
--   the minute what the drive home then takes and what the call's record says, and the night's surplus call gives its
--   cars the same minutes. With riders asking for half of the cars, those that stood without one drive home at once. The
--   planner foresees the road's pace and standby power, for the battery and for the dirt, and its own two numbers while
--   the road is off. On the map a car stands at its full distance when it is called, at half of it halfway and at the
--   gate at the end. In a run of the real depot the pace is 0 with the number at 16.8. And the start of 0898: each car's
--   trip explains its battery at the road's pace.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0903, 0902, 0901 must be undone before this one, in that order (those of them that are
--   applied). They change the same functions or use what this file makes, and a snapshot holds a whole function: put back
--   too early it takes their changes out without a word, and their own rollback then brings this file's half back. Then
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0900_pre'; DROP FUNCTION
--   twin.ottoq_sim_discharge_kw(numeric,numeric,numeric,numeric,bigint,text), twin.ottoq_road_kmh(uuid),
--   twin.ottoq_road_computer_kw(uuid), twin.ottoq_road_block(uuid,uuid,timestamptz,numeric),
--   twin.ottoq_road_at_work(uuid,uuid,timestamptz,numeric), twin.ottoq_road_work_share(uuid,timestamptz),
--   twin.ottoq_road_finish_ride_min(uuid,uuid,timestamptz,boolean); DELETE FROM public.ottoq_policy_params WHERE
--   param_key IN ('road_work_kmh', 'road_computer_kw', 'road_standby_kw', 'road_home_radius_km',
--   'road_rider_aboard_share', 'road_finish_ride_max_min'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key
--   IN ('road_work_kmh', 'road_computer_kw', 'road_standby_kw', 'road_home_radius_km', 'road_rider_aboard_share',
--   'road_finish_ride_max_min'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0900_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0900 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0900 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_gate_keep(uuid,timestamptz)') IS NULL THEN RAISE EXCEPTION '0900 P1: public.ottoq_gate_keep(uuid,timestamptz) does not exist: apply 0886 first'; END IF;
  IF to_regprocedure('public.ottoq_riders_share(uuid,timestamptz,numeric)') IS NULL THEN RAISE EXCEPTION '0900 P1: public.ottoq_riders_share(uuid,timestamptz,numeric) does not exist: apply 0899 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_compute_discharge_rate(numeric,numeric,numeric,numeric,text,bigint,text)'))
     IS DISTINCT FROM 'fbebfb1bc351c624cc686e5feed21ee9' THEN
    RAISE EXCEPTION '0900 P1: twin.ottoq_sim_compute_discharge_rate(numeric,numeric,numeric,numeric,text,bigint,text) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '93828380919c877431c7c6b55fa13296' THEN
    RAISE EXCEPTION '0900 P1: twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_trip_geometry(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '5651018c33bb8850f934f6f85b7ec165' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_trip_geometry(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_computed_eta_minutes(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '1d2824f2fa4c48e16b75a1247a27da85' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_computed_eta_minutes(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_car_on_the_road(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '6d423d35dda172da29e1cb5511d23c2b' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_car_on_the_road(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_plan_dispatch_tick(text,uuid,uuid,timestamptz,integer,bigint,integer,integer,integer,integer,integer,numeric,jsonb,boolean)'))
     IS DISTINCT FROM 'e2c63a511cde49fcfb056cd6328d03d2' THEN
    RAISE EXCEPTION '0900 P1: ottoq.ottoq_plan_dispatch_tick(text,uuid,uuid,timestamptz,integer,bigint,integer,integer,integer,integer,integer,numeric,jsonb,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_vehicle_position(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '3c74e84ad0a03c9b2d57c2dc395691af' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_vehicle_position(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_gate_keep(uuid,timestamptz)'))
     IS DISTINCT FROM 'e04ea9c7cb05d64c909ea0ec3661234d' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_gate_keep(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)'))
     IS DISTINCT FROM '0fde2c4e57e25bbb0c50bb3c7c7443ea' THEN
    RAISE EXCEPTION '0900 P1: public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '423a271af337b2dc13377cfddb063411' THEN
    RAISE EXCEPTION '0900 P1: twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF to_regprocedure('twin.ottoq_sim_discharge_kw(numeric,numeric,numeric,numeric,bigint,text)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_kmh(uuid)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_computer_kw(uuid)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_block(uuid,uuid,timestamptz,numeric)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_at_work(uuid,uuid,timestamptz,numeric)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_work_share(uuid,timestamptz)') IS NOT NULL
     OR to_regprocedure('twin.ottoq_road_finish_ride_min(uuid,uuid,timestamptz,boolean)') IS NOT NULL THEN
    RAISE EXCEPTION '0900 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0900_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('road_work_kmh', 'road_computer_kw', 'road_standby_kw', 'road_home_radius_km', 'road_rider_aboard_share', 'road_finish_ride_max_min')) THEN
    RAISE EXCEPTION '0900 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0900_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_compute_discharge_rate(numeric,numeric,numeric,numeric,text,bigint,text)',
                    'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
                    'public.ottoq_trip_geometry(uuid,uuid,timestamptz)',
                    'public.ottoq_computed_eta_minutes(uuid,uuid,uuid,timestamptz)',
                    'public.ottoq_car_on_the_road(uuid,uuid,timestamptz)',
                    'ottoq.ottoq_plan_dispatch_tick(text,uuid,uuid,timestamptz,integer,bigint,integer,integer,integer,integer,integer,numeric,jsonb,boolean)',
                    'public.ottoq_vehicle_position(uuid,uuid,uuid,timestamptz)',
                    'public.ottoq_gate_keep(uuid,timestamptz)',
                    'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
                    'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('road_work_kmh', '0900: above 0 a car that is out drives only when a rider asks for it, and this is its pace then, stops and empty driving included, in km/h. The lab''s value is 16.8 (143 miles over the 13.7 hours a day that riders ask for a car). At 0 every car that is out drives all the time at 20 to 90 km/h, as before. Twin only. Set soil_decay_per_tick to 0.005 with it. The planner foresees this pace too, in place of call_plan_speed_kmh.', 0, 0, 80, 'twin.ottoq_road_kmh, and through it twin.ottoq_sim_advance_deployed_telemetry, ottoq_trip_geometry, ottoq_vehicle_position, ottoq_computed_eta_minutes, ottoq_car_on_the_road, ottoq_hours_ahead, twin.ottoq_sim_prime_deployment', false),
  ('road_computer_kw', '0900: what the self-driving computer and its sensors draw while the car works, in kW. Read only while road_work_kmh is above 0; else 0.3, as before. An analyst''s estimate.', 1.0, 0, 5, 'twin.ottoq_road_computer_kw', false),
  ('road_standby_kw', '0900: what a car that is out and parked draws, in kW. Read only while road_work_kmh is above 0, by the planner too, in place of call_plan_standby_kw. An assumption.', 0.5, 0, 5, 'twin.ottoq_sim_advance_deployed_telemetry, ottoq_hours_ahead, twin.ottoq_sim_prime_deployment', false),
  ('road_home_radius_km', '0900: a car that is called home is somewhere in a circle of this many km around the depot. Read only while road_work_kmh is above 0. An assumption.', 5, 0.5, 60, 'ottoq_trip_geometry', false),
  ('road_rider_aboard_share', '0900: share of its working time that a car has a rider aboard. Read only while road_work_kmh is above 0. California, third quarter of 2026: 47.9% of the miles were empty.', 0.52, 0, 1, 'twin.ottoq_road_finish_ride_min', false),
  ('road_finish_ride_max_min', '0900: the longest ride, in minutes, that a called car still has to finish. Read only while road_work_kmh is above 0. An assumption.', 17, 0, 60, 'twin.ottoq_road_finish_ride_min', false);

-- ── what a car draws: the formula of twin.ottoq_sim_compute_discharge_rate, moved here as it was, with the computer's share as an argument ──
CREATE FUNCTION twin.ottoq_sim_discharge_kw(p_speed_kmh numeric, p_ambient_temp_c numeric, p_active_fraction numeric, p_computer_kw numeric, p_noise_seed bigint, p_noise_salt text) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE
  v_base_drive_kw    NUMERIC;
  v_hvac_kw          NUMERIC;
  v_thermal_factor   NUMERIC := 1.0;
  v_noise_factor     NUMERIC;
BEGIN
  -- Base drive consumption, a rough EPA-like curve that grows with speed: power is energy per distance x speed.
  --   At 30 km/h 6.1 kW, at 80 km/h 14.4 kW, at 110 km/h 23.9 kW
  v_base_drive_kw := 0.28 * (p_speed_kmh / 1.609) + 0.0002 * power(p_speed_kmh, 2);

  -- The cabin: peaks at temperature extremes, at most about 5 kW
  v_hvac_kw := GREATEST(0,
    0.5 + 0.15 * GREATEST(0, abs(COALESCE(p_ambient_temp_c, 22) - 22) - 5)
  );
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
    ((v_base_drive_kw * p_active_fraction + v_hvac_kw + p_computer_kw)
       * v_thermal_factor * v_noise_factor)::NUMERIC,
    3
  );
END $fn$;
COMMENT ON FUNCTION twin.ottoq_sim_discharge_kw(numeric, numeric, numeric, numeric, bigint, text) IS
  '0900: what a car that is out draws, in kW: driving by its speed and the share of time it moves, the cabin by the air, the self-driving computer as given, more in the cold. twin.ottoq_sim_compute_discharge_rate asks it with 0.3 kW for the computer.';

-- ── the road's pace in this run: 0 while the switch is off, and 0 in a run of the real depot, where a car's own reports say where it is and how it drives ──
CREATE FUNCTION twin.ottoq_road_kmh(p_sim_run_id uuid) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT CASE WHEN k.kmh > 0 AND EXISTS (SELECT 1 FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND COALESCE(r.run_by, '') <> 'production_live') THEN k.kmh ELSE 0 END
    FROM (SELECT COALESCE(ottoq_policy_get(p_sim_run_id, 'road_work_kmh', 0), 0) AS kmh) k
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_kmh(uuid) IS '0900: the pace of a working car in this run, road_work_kmh. 0 when it is switched off, without a run and in a run of the real depot (run_by production_live). Every place that asks for the road asks here.';

-- ── the computer's share in this run: 0.3 kW as ever, or the dial while the road is switched on ──
CREATE FUNCTION twin.ottoq_road_computer_kw(p_sim_run_id uuid) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT CASE WHEN twin.ottoq_road_kmh(p_sim_run_id) > 0 THEN COALESCE(ottoq_policy_get(p_sim_run_id, 'road_computer_kw', 1.0), 1.0) ELSE 0.3 END
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_computer_kw(uuid) IS '0900: what the self-driving computer draws in this run, in kW: 0.3 while road_work_kmh is 0, else road_computer_kw.';

-- ── the block of time a car is in, its edges the car's own. The name of the block is the salt for what is drawn in it ──
CREATE FUNCTION twin.ottoq_road_block(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, p_minutes numeric) RETURNS text
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT p_vehicle_id::text || ':' || floor((EXTRACT(EPOCH FROM (p_clock - r.sim_clock_start)) / 60.0) / p_minutes
           + ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'phase:' || p_vehicle_id::text))::text
    FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_block(uuid, uuid, timestamptz, numeric) IS '0900: the block of so many minutes that a car is in at this clock, as a name to draw with.';

-- ── does this car work in this block, when this share of the cars that are out does ──
CREATE FUNCTION twin.ottoq_road_at_work(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, p_share numeric) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT p_share >= 1 OR ottoq_sim_seeded_random((SELECT COALESCE(r.random_seed, 42) FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id),
                                                 'work:' || twin.ottoq_road_block(p_sim_run_id, p_vehicle_id, p_clock, 45)) < p_share
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_at_work(uuid, uuid, timestamptz, numeric) IS '0900: true when this car has riders in its 45 minutes, given the share of the cars out that has.';

-- ── the share of the cars out that works: the cars riders ask for over the cars that are out, at most all ──
CREATE FUNCTION twin.ottoq_road_work_share(p_sim_run_id uuid, p_clock timestamptz) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT LEAST(1.0, ottoq_deploy_target_now(p_sim_run_id, (SELECT r.depot_id FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id), p_clock)::numeric
                    / GREATEST(1, (SELECT count(*) FROM ottoq_vehicle_dispatches d WHERE d.sim_run_id = p_sim_run_id AND d.status = 'active')))
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_work_share(uuid, timestamptz) IS '0900: cars that riders ask for (ottoq_deploy_target_now) over cars that are out, at most 1.';

-- ── minutes that a called car needs to let its rider out first. 0 when it has none ──
CREATE FUNCTION twin.ottoq_road_finish_ride_min(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, p_working boolean) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT CASE WHEN p_working AND ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'aboard:' || k.b) < ottoq_policy_get(p_sim_run_id, 'road_rider_aboard_share', 0.52)
              THEN round((ottoq_sim_seeded_random(COALESCE(r.random_seed, 42), 'left:' || k.b) * ottoq_policy_get(p_sim_run_id, 'road_finish_ride_max_min', 17))::numeric, 1)
              ELSE 0 END
    FROM ottoq_sim_runs r, LATERAL (SELECT twin.ottoq_road_block(p_sim_run_id, p_vehicle_id, p_clock, 10) AS b) k WHERE r.sim_run_id = p_sim_run_id
$fn$;
COMMENT ON FUNCTION twin.ottoq_road_finish_ride_min(uuid, uuid, timestamptz, boolean) IS '0900: minutes until the rider of a called car is out, 0 when no rider is aboard.';
REVOKE ALL ON FUNCTION twin.ottoq_sim_discharge_kw(numeric, numeric, numeric, numeric, bigint, text), twin.ottoq_road_kmh(uuid), twin.ottoq_road_computer_kw(uuid), twin.ottoq_road_block(uuid, uuid, timestamptz, numeric),
  twin.ottoq_road_at_work(uuid, uuid, timestamptz, numeric), twin.ottoq_road_work_share(uuid, timestamptz), twin.ottoq_road_finish_ride_min(uuid, uuid, timestamptz, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION twin.ottoq_sim_discharge_kw(numeric, numeric, numeric, numeric, bigint, text), twin.ottoq_road_kmh(uuid), twin.ottoq_road_computer_kw(uuid), twin.ottoq_road_block(uuid, uuid, timestamptz, numeric),
  twin.ottoq_road_at_work(uuid, uuid, timestamptz, numeric), twin.ottoq_road_work_share(uuid, timestamptz), twin.ottoq_road_finish_ride_min(uuid, uuid, timestamptz, boolean) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0900_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0900_patch VALUES
(1, 'twin.ottoq_sim_compute_discharge_rate(numeric,numeric,numeric,numeric,text,bigint,text)',
$o$DECLARE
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
$o$,
$n$BEGIN
  -- 0900: the formula stands in twin.ottoq_sim_discharge_kw, word for word. 0.3 kW: AV compute + sensors always-on
  RETURN twin.ottoq_sim_discharge_kw(p_speed_kmh, p_ambient_temp_c, p_active_fraction, 0.3, p_noise_seed, p_noise_salt);
END;
$n$),
(2, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$  v_publish BOOLEAN;  -- 0692: the run's twin_operator_publish flag
$o$,
$n$  v_publish BOOLEAN;  -- 0692: the run's twin_operator_publish flag
  v_road_kmh NUMERIC := twin.ottoq_road_kmh(p_sim_run_id);   -- 0900: above 0 a car drives only when a rider asks for it
  v_road_share NUMERIC; v_computer_kw NUMERIC := twin.ottoq_road_computer_kw(p_sim_run_id); v_standby_kw NUMERIC; v_working BOOLEAN := true; v_ride_min NUMERIC;
$n$),
(3, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$  -- 0692: at twin_operator_publish 1 each car's operator sends its telemetry through the v2 door
$o$,
$n$  IF v_road_kmh > 0 THEN   -- 0900: the share of the cars out that has riders in this step
    v_road_share := twin.ottoq_road_work_share(p_sim_run_id, p_sim_clock_now);
    v_standby_kw := ottoq_policy_get(p_sim_run_id, 'road_standby_kw', 0.5);
  END IF;

  -- 0692: at twin_operator_publish 1 each car's operator sends its telemetry through the v2 door
$n$),
(4, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$    v_avg_speed   := 20 + ottoq_sim_seeded_random(v_seed, 'speed:' || v_salt) * 70;
$o$,
$n$    v_avg_speed   := 20 + ottoq_sim_seeded_random(v_seed, 'speed:' || v_salt) * 70;
    IF v_road_kmh > 0 THEN   -- 0900: a car that drives home works. Times the moving share, 0.625 in the middle, the speed averages road_work_kmh
      v_working   := v_dispatch.status = 'returning' OR twin.ottoq_road_at_work(p_sim_run_id, v_dispatch.vehicle_id, p_sim_clock_now, v_road_share);
      v_avg_speed := v_road_kmh / 0.625 * (0.45 + 1.10 * ottoq_sim_seeded_random(v_seed, 'speed:' || v_salt));
      IF NOT v_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    END IF;
$n$),
(5, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$    v_discharge_kw := ottoq_sim_compute_discharge_rate(
      v_avg_speed, v_ambient, v_dispatch.battery_capacity_kwh,
      v_active_frac, NULL, v_seed, 'disch:'||v_salt);
$o$,
$n$    v_discharge_kw := twin.ottoq_sim_discharge_kw(   -- 0900: with this run's computer
      v_avg_speed, v_ambient,
      v_active_frac, v_computer_kw, v_seed, 'disch:'||v_salt);
$n$),
(6, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$    v_discharge_kw := v_discharge_kw * COALESCE(v_dispatch.v_cons_scalar, 1.0);
$o$,
$n$    v_discharge_kw := v_discharge_kw * COALESCE(v_dispatch.v_cons_scalar, 1.0);
    IF NOT v_working THEN v_discharge_kw := v_standby_kw; END IF;   -- 0900: it stands and waits for a rider
$n$),
(7, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$                                       ottoq_profile_rate_mult(p_sim_run_id, 'breakdown_rate'));
    END IF;
$o$,
$n$                                       ottoq_profile_rate_mult(p_sim_run_id, 'breakdown_rate'));
    ELSE
      SELECT NULL::text AS out_kind, NULL::text AS out_sev, false AS out_requires_tow INTO v_incident;   -- 0900: a car that stands still has no accident
    END IF;
$n$),
(8, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$                            GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,'return_eta_minutes',30), 30)));
      BEGIN
$o$,
$n$                            GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,'return_eta_minutes',30), 30)));
      IF v_road_kmh > 0 THEN   -- 0900: a rider who is aboard gets out first
        v_ride_min := twin.ottoq_road_finish_ride_min(p_sim_run_id, v_dispatch.vehicle_id, p_sim_clock_now, v_working);
        v_eta_min  := v_eta_min + v_ride_min;
      END IF;
      BEGIN
$n$),
(9, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$                 'appointment', v_book)
         WHERE dispatch_id = v_dispatch.dispatch_id;
$o$,
$n$                 'appointment', v_book)
                 || CASE WHEN v_road_kmh > 0 THEN jsonb_build_object('ride_min', v_ride_min) ELSE '{}'::jsonb END   -- 0900: the drive (eta_min, the ladder's) and these minutes make the time home
         WHERE dispatch_id = v_dispatch.dispatch_id;
$n$),
(10, 'public.ottoq_trip_geometry(uuid,uuid,timestamptz)',
$o$  v_raw := radius_km * (1.0 - abs(2.0*progress - 1.0));
$o$,
$n$  v_raw := radius_km * (1.0 - abs(2.0*progress - 1.0));
  IF twin.ottoq_road_kmh(p_sim_run_id) > 0 THEN   -- 0900: a robotaxi is somewhere around its depot, evenly over the circle
    v_raw := public.ottoq_policy_get(p_sim_run_id, 'road_home_radius_km', 5) * sqrt(twin.ottoq_sim_seeded_random(v_seed, 'trip_home:'||p_vehicle_id::text||':'||v_disp.dispatched_at::text));
  END IF;
$n$),
(11, 'public.ottoq_computed_eta_minutes(uuid,uuid,uuid,timestamptz)',
$o$  SELECT COALESCE(avg(tp.speed_kmh), 35.2) INTO v_speed
    FROM public.ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id AND tp.sim_run_id = p_sim_run_id
     AND tp.sim_clock_at <= p_sim_clock AND tp.speed_kmh > 0;
$o$,
$n$  v_speed := NULLIF(twin.ottoq_road_kmh(p_sim_run_id), 0);   -- 0900: the pace that a working car keeps
  IF v_speed IS NULL THEN
  SELECT COALESCE(avg(tp.speed_kmh), 35.2) INTO v_speed
    FROM public.ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id AND tp.sim_run_id = p_sim_run_id
     AND tp.sim_clock_at <= p_sim_clock AND tp.speed_kmh > 0;
  END IF;
$n$),
(12, 'public.ottoq_car_on_the_road(uuid,uuid,timestamptz)',
$o$  SELECT true, 0::numeric
$o$,
$n$  -- 0900: with the road switched on the twin knows which of its cars have riders, and when the rider of a working car is out. Else: busy, and free at once, as 0886 left it
  SELECT COALESCE(w.works, true), CASE WHEN w.works IS NULL THEN 0::numeric ELSE twin.ottoq_road_finish_ride_min(p_sim_run_id, p_vehicle_id, p_clock, w.works) END
    FROM (SELECT CASE WHEN twin.ottoq_road_kmh(p_sim_run_id) > 0 THEN twin.ottoq_road_at_work(p_sim_run_id, p_vehicle_id, p_clock, twin.ottoq_road_work_share(p_sim_run_id, p_clock)) END AS works) w
$n$),
(13, 'ottoq.ottoq_plan_dispatch_tick(text,uuid,uuid,timestamptz,integer,bigint,integer,integer,integer,integer,integer,numeric,jsonb,boolean)',
$o$      v_eta := ottoq_return_eta_minutes(v_rc.vehicle_id, p_depot_id, p_sim_run_id);
$o$,
$n$      v_eta := ottoq_return_eta_minutes(v_rc.vehicle_id, p_depot_id, p_sim_run_id)
               + (SELECT k.free_in_min FROM public.ottoq_car_on_the_road(p_sim_run_id, v_rc.vehicle_id, p_sim_clock_now) k);   -- 0900: a rider who is aboard gets out first
$n$),
(14, 'public.ottoq_vehicle_position(uuid,uuid,uuid,timestamptz)',
$o$  IF v_g.distance_km IS NULL THEN RETURN; END IF;
$o$,
$n$  IF v_g.distance_km IS NULL THEN RETURN; END IF;
  IF twin.ottoq_road_kmh(p_sim_run_id) > 0 THEN   -- 0900: a car that drives home comes nearer, by the share of its drive that has passed
    v_g.distance_km := round(v_g.distance_km * COALESCE((
      SELECT LEAST(1, GREATEST(0, 1 - EXTRACT(EPOCH FROM (p_sim_clock - d.returning_started_at)) / 60.0 / GREATEST(1, COALESCE(d.return_eta_minutes, 30))))
        FROM public.ottoq_vehicle_dispatches d
       WHERE d.vehicle_id = p_vehicle_id AND d.sim_run_id = p_sim_run_id AND d.status = 'returning' AND d.returning_started_at IS NOT NULL
       ORDER BY d.dispatched_at DESC LIMIT 1), 1), 3);
  END IF;
$n$),
(15, 'public.ottoq_gate_keep(uuid,timestamptz)',
$o$ottoq_sim_compute_discharge_rate(0, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock), 90, 0, NULL, 0, 'plan')::float8
$o$,
$n$twin.ottoq_sim_discharge_kw(0, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock), 0, twin.ottoq_road_computer_kw(p_sim_run_id), 0, 'plan')::float8   -- 0900: with this run's computer
$n$),
(16, 'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
$o$v_kmh float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_speed_kmh', 16.8); v_parked float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_standby_kw', 0.5);
$o$,
$n$v_kmh float8 := COALESCE(NULLIF(twin.ottoq_road_kmh(p_sim_run_id), 0), ottoq_policy_get(p_sim_run_id, 'call_plan_speed_kmh', 16.8));   -- 0900: the road's pace while it is switched on, for the battery and for the dirt
  v_parked float8 := CASE WHEN twin.ottoq_road_kmh(p_sim_run_id) > 0 THEN ottoq_policy_get(p_sim_run_id, 'road_standby_kw', 0.5) ELSE ottoq_policy_get(p_sim_run_id, 'call_plan_standby_kw', 0.5) END;   -- 0900
$n$),
(17, 'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
$o$  v_soil float8 := ottoq_policy_get(p_sim_run_id, 'soil_rate_per_km', 0.0016) * v_kmh / 6; v_dirt float8 := 0;
$o$,
$n$  v_soil float8 := ottoq_policy_get(p_sim_run_id, 'soil_rate_per_km', 0.0016) * v_kmh / 6; v_dirt float8 := 0;
  v_computer numeric := twin.ottoq_road_computer_kw(p_sim_run_id);   -- 0900
$n$),
(18, 'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
$o$ottoq_sim_compute_discharge_rate((v_kmh / 0.625)::numeric, v_t::numeric, 90, 0.625, NULL, 0, 'plan')$o$,
$n$twin.ottoq_sim_discharge_kw((v_kmh / 0.625)::numeric, v_t::numeric, 0.625, v_computer, 0, 'plan')$n$),
(19, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$  v_work BOOLEAN; v_low NUMERIC; v_now NUMERIC; v_cap NUMERIC; v_used NUMERIC; v_kw NUMERIC; v_busy NUMERIC; v_drain NUMERIC;   -- 0898: a fleet that has been at work
$o$,
$n$  v_work BOOLEAN; v_low NUMERIC; v_now NUMERIC; v_cap NUMERIC; v_used NUMERIC; v_kw NUMERIC; v_busy NUMERIC; v_drain NUMERIC;   -- 0898: a fleet that has been at work
  v_road_kmh NUMERIC := twin.ottoq_road_kmh(p_sim_run_id); v_speed NUMERIC := 55; v_day NUMERIC := 1;   -- 0900: the road's pace, and the share of a day that riders ask for a car
$n$),
(20, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$    v_busy  := LEAST(1.0, 0.625 * COALESCE(ottoq_profile_rate_mult(p_sim_run_id, 'idle_fraction'), 1));     -- the middle of the twin's draw for a car on the road (ottoq_sim_advance_deployed_telemetry)
$o$,
$n$    v_busy  := LEAST(1.0, 0.625 * COALESCE(ottoq_profile_rate_mult(p_sim_run_id, 'idle_fraction'), 1));     -- the middle of the twin's draw for a car on the road (ottoq_sim_advance_deployed_telemetry)
    IF v_road_kmh > 0 THEN v_speed := v_road_kmh / 0.625; v_day := 13.7 / 24; END IF;   -- 0900
$n$),
(21, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$             GREATEST(1, ottoq_sim_compute_discharge_rate(55, COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22), v.battery_capacity_kwh, v_busy, NULL, v_seed, 'pw:' || v.id::text)
                         * COALESCE((v.config->>'consumption_scalar')::numeric, 1.0) + v_drain / 100.0 * COALESCE(v.battery_capacity_kwh, 0))
$o$,
$n$             GREATEST(1, twin.ottoq_sim_discharge_kw(v_speed, COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22), v_busy, twin.ottoq_road_computer_kw(p_sim_run_id), v_seed, 'pw:' || v.id::text)   -- 0900: at the road's pace
                         * COALESCE((v.config->>'consumption_scalar')::numeric, 1.0) * v_day + (1 - v_day) * ottoq_policy_get(p_sim_run_id, 'road_standby_kw', 0.5) + v_drain / 100.0 * COALESCE(v.battery_capacity_kwh, 0))
$n$),
(22, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$miles_driven = round(55 * v_busy * v_elapsed / 60.0 * 0.621371, 3) WHERE dispatch_id = v_did;
$o$,
$n$miles_driven = round(v_speed * v_busy * v_day * v_elapsed / 60.0 * 0.621371, 3) WHERE dispatch_id = v_did;
$n$),
(23, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22) + 6 + v_busy * 6, 55, v_kw, 'deployed', NULL, 'full');
$o$,
$n$COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22) + 6 + v_busy * 6, v_speed, v_kw, 'deployed', NULL, 'full');
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0900_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0900 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0900 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0900_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0900_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0900_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0900 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0900_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'road_work_kmh'; v_run uuid; v_depot uuid; v_start timestamptz; v_clock timestamptz; v_cars integer; v_air numeric; c record; i integer; v jsonb; v_res jsonb := '{}'::jsonb; v_grid integer; v_bad integer; v_with integer; v_free numeric; v_plan jsonb; pace record;
BEGIN
  -- the formula, moved: what the old name gives is what the new one gives with 0.3 kW for the computer, and 0.7 kW more of computer adds 0.7 kW times the cold and the chance of the reading
  SELECT count(*), count(*) FILTER (WHERE twin.ottoq_sim_compute_discharge_rate(s, t, 75, a, NULL, 7, 'x' || s) IS DISTINCT FROM twin.ottoq_sim_discharge_kw(s, t, a, 0.3, 7, 'x' || s)
                                       OR abs(twin.ottoq_sim_discharge_kw(s, t, a, 1.0, 7, 'x' || s) - twin.ottoq_sim_discharge_kw(s, t, a, 0.3, 7, 'x' || s)
                                              - 0.7 * (CASE WHEN t < 5 THEN 1 + (5 - t) * 0.02 WHEN t > 35 THEN 1 + (t - 35) * 0.015 ELSE 1 END) * (0.92 + twin.ottoq_sim_seeded_random(7, 'x' || s) * 0.16)) > 0.0011)
    INTO v_grid, v_bad FROM unnest(ARRAY[0, 12, 27, 55, 90]::numeric[]) s, unnest(ARRAY[-12, 0, 5, 22, 36]::numeric[]) t, unnest(ARRAY[0, 0.4, 0.625, 1]::numeric[]) a;
  IF v_grid <> 100 OR v_bad <> 0 THEN RAISE EXCEPTION '0900 V3: the formula moved and changed in % of % cases', v_bad, v_grid; END IF;
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_start, r.sim_clock_current INTO v_run, v_depot, v_start, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id) >= 40
     AND (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = r.depot_id AND v.category::text = 'autonomous') >= 40 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0900_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of forty cars in it"}'); RETURN; END IF;
  SELECT count(*) INTO v_cars FROM public.vehicles v WHERE v.home_depot_id = v_depot AND v.category::text = 'autonomous';
  -- ask: the share of the whole fleet that riders ask for. Twenty cars are out. home: each of them is called for its battery in the last minute. drive: each of them drives home while no rider asks for a car
  FOR c IN SELECT * FROM (VALUES ('off', 0, 0.9, false, false), ('no_rider', 16.8, 0.0, false, false), ('all', 16.8, 0.9, false, false), ('half', 16.8, NULL, false, false), ('home', 16.8, 0.9, true, false), ('home_off', 0, 0.9, true, false), ('home_half', 16.8, NULL, true, false),
      ('drive', 16.8, 0.0, false, true)) AS t(name, kmh, ask, home, drive) LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'deploy_peak_fraction', 'riders_by_weekday', 'road_rider_aboard_share', 'road_home_radius_km', 'twin_operator_publish', 'recall_implementation_id', 'return_latest_pct', 'return_earliest_pct', 'scheduled_wash_waits_for_a_visit', 'overnight_recall_enabled', 'road_computer_kw', 'road_standby_kw', 'road_finish_ride_max_min', 'call_plan_speed_kmh', 'call_plan_standby_kw');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, c.kmh, '0900 self-test'), ('run', v_run, 'twin_operator_publish', 0, '0900 self-test'),
        ('run', v_run, 'recall_implementation_id', 1, '0900 self-test'), ('run', v_run, 'return_latest_pct', 0, '0900 self-test'), ('run', v_run, 'return_earliest_pct', 0, '0900 self-test'),
        ('run', v_run, 'scheduled_wash_waits_for_a_visit', 1, '0900 self-test'), ('run', v_run, 'overnight_recall_enabled', 0, '0900 self-test');   -- so that no car is called for its wash day or for the night
      UPDATE public.ottoq_variability_profiles SET knobs = '{}' WHERE sim_run_id = v_run;   -- a day without the scenario's own exaggerations: a Busy Day drains a car by 30 points an hour
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status IN ('active', 'returning');
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE home_depot_id = v_depot AND robotic_tether_until IS NOT NULL;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      CREATE TEMP TABLE _0900_out ON COMMIT DROP AS
        SELECT DISTINCT ON (d.vehicle_id) d.dispatch_id, d.vehicle_id FROM public.ottoq_vehicle_dispatches d JOIN public.vehicles x ON x.id = d.vehicle_id AND x.home_depot_id = v_depot WHERE d.sim_run_id = v_run ORDER BY d.vehicle_id, d.dispatched_at DESC LIMIT 20;
      UPDATE public.ottoq_vehicle_dispatches d SET status = 'active', dispatched_at = v_clock - interval '2 hours', actual_return_at = NULL, return_trigger = NULL, returning_started_at = NULL, scheduled_return_at = v_clock + interval '4 hours', planned_duration_min = 360,
             soc_at_dispatch_pct = CASE WHEN c.home THEN 21 ELSE 80 END, energy_consumed_kwh = 0, miles_driven = 0 FROM _0900_out o WHERE d.dispatch_id = o.dispatch_id;
      UPDATE public.vehicles x SET current_state = 'deployed', current_stall_id = NULL, current_soc = CASE WHEN c.home THEN 21 ELSE 80 END, config = x.config - 'exception' FROM _0900_out o WHERE x.id = o.vehicle_id;
      UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_clock, last_deep_clean_at = v_clock, rider_flag_pending = false FROM _0900_out o WHERE p.vehicle_id = o.vehicle_id;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'deploy_peak_fraction', COALESCE(c.ask, 10.01 / (v_cars * public.ottoq_deploy_target_fraction(EXTRACT(HOUR FROM v_clock AT TIME ZONE 'America/Chicago')::integer, 1.0))), '0900 self-test');
      IF c.ask = 0.0 THEN   -- nobody asks for a car, however large the fleet is
        UPDATE public.ottoq_sim_scenarios s SET fleet_overrides = COALESCE(s.fleet_overrides, '{}'::jsonb) || '{"dispatch_rate_multiplier": 0}'::jsonb FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_run AND s.scenario_code = COALESCE(r.scenario_code, 'normal_day');
      END IF;
      IF c.drive THEN
        UPDATE public.ottoq_vehicle_dispatches d SET status = 'returning', return_trigger = 'low_soc_reserve', returning_started_at = v_clock, return_eta_minutes = 45, eta_refreshed_at = v_clock, eta_source = '0900 self-test' FROM _0900_out o WHERE d.dispatch_id = o.dispatch_id;
        UPDATE public.vehicles x SET current_state = 'en_route_to_depot' FROM _0900_out o WHERE x.id = o.vehicle_id;
      END IF;
      v_air := twin.ottoq_sim_site_ambient_c(v_run, v_clock);
      SELECT count(*) FILTER (WHERE q.has_riders), max(q.free_in_min) INTO v_with, v_free FROM _0900_out o CROSS JOIN LATERAL public.ottoq_car_on_the_road(v_run, o.vehicle_id, v_clock) q;
      IF c.home THEN
        BEGIN
          UPDATE public.ottoq_sim_runs SET sim_clock_current = v_clock WHERE sim_run_id = v_run;
          SELECT jsonb_build_object('night_calls', count(*), 'night_off', count(*) FILTER (WHERE abs((s.e->>'eta_minutes')::numeric - public.ottoq_return_eta_minutes((s.e->>'vehicle_id')::uuid, v_depot, v_run) - q.free_in_min) > 0.001), 'night_rides', count(*) FILTER (WHERE q.free_in_min > 0)) INTO v_plan
            FROM jsonb_array_elements(ottoq.ottoq_plan_dispatch_tick('recall', v_run, v_depot, v_clock, p_hour := 12, p_to_recall := 20, p_win_start := 22, p_win_end := 3)->'secured') s(e) CROSS JOIN LATERAL public.ottoq_car_on_the_road(v_run, (s.e->>'vehicle_id')::uuid, v_clock) q;
          RAISE EXCEPTION USING ERRCODE = 'P0898';
        EXCEPTION WHEN SQLSTATE 'P0898' THEN NULL;   -- asked, and nothing of it stays
        END;
      END IF;
      -- the planner's look at the minute of the step, taken before it: once the cars are on their way nobody is out any more, and the share that works is no longer theirs
      CREATE TEMP TABLE _0900_look ON COMMIT DROP AS SELECT o.vehicle_id, q.has_riders, q.free_in_min FROM _0900_out o CROSS JOIN LATERAL public.ottoq_car_on_the_road(v_run, o.vehicle_id, v_clock + interval '1 minute') q;
      -- sixty steps of a minute each, one when the cars are called, five when they drive home
      FOR i IN 1 .. CASE WHEN c.home THEN 1 WHEN c.drive THEN 5 ELSE 60 END LOOP PERFORM 1 FROM twin.ottoq_sim_advance_deployed_telemetry(v_run, v_clock + make_interval(mins => i), 1); END LOOP;
      -- the cars that were out through all of it. The others were called on the way, for a lost message or a dirty sensor
      SELECT jsonb_build_object('cars', count(*), 'drove', count(*) FILTER (WHERE d.miles_driven > 0), 'miles_an_hour', round(sum(d.miles_driven) / count(*), 2), 'kw', round(sum(d.energy_consumed_kwh) / count(*), 2),
               'kw_least', round(min(d.energy_consumed_kwh), 3), 'kw_most', round(max(d.energy_consumed_kwh), 3), 'called', (SELECT count(*) FROM public.ottoq_vehicle_dispatches x JOIN _0900_out USING (dispatch_id) WHERE x.status <> 'active'),
               'why', (SELECT jsonb_object_agg(y.return_trigger, y.n) FROM (SELECT x.return_trigger, count(*) AS n FROM public.ottoq_vehicle_dispatches x JOIN _0900_out USING (dispatch_id) WHERE x.status <> 'active' GROUP BY 1) y), 'air', round(v_air, 1), 'computer', twin.ottoq_road_computer_kw(v_run),
               'riders', public.ottoq_deploy_target_now(v_run, v_depot, v_clock + interval '1 minute'), 'with_riders', v_with, 'free_in_min_at_most', v_free)
        INTO v FROM public.ottoq_vehicle_dispatches d JOIN _0900_out o USING (dispatch_id) WHERE c.home OR c.drive OR d.status = 'active';
      IF c.name IN ('off', 'all', 'no_rider') THEN   -- whose pace and standby power the planner foresees for the next six hours, for the battery and for the dirt: the road's while it is on, else its own two numbers
        FOR pace IN SELECT * FROM (VALUES ('as_set', 16.8, 0.5, c.kmh, 0.5), ('own_moved', 30, 2, c.kmh, 0.5), ('road_moved', 16.8, 0.5, CASE WHEN c.kmh > 0 THEN 24 ELSE 0 END, 0.75), ('road_off', 16.8, 2, 0, 0.75)) AS t(name, own_kmh, own_kw, kmh, kw) LOOP
          INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'call_plan_speed_kmh', pace.own_kmh, '0900 self-test'), ('run', v_run, 'call_plan_standby_kw', pace.own_kw, '0900 self-test'),
            ('run', v_run, k, pace.kmh, '0900 self-test'), ('run', v_run, 'road_standby_kw', pace.kw, '0900 self-test') ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;
          v := v || jsonb_build_object('plan_' || pace.name, (SELECT jsonb_build_object('kwh', round(h.used[36]::numeric, 2), 'dirt', round(h.dirt[36]::numeric, 5)) FROM public.ottoq_hours_ahead(v_run, v_depot, v_clock, 36) h));
        END LOOP;
        UPDATE public.ottoq_policy_params SET param_value = CASE WHEN param_key = k THEN c.kmh ELSE 0.5 END WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'road_standby_kw');
      END IF;
      IF c.name = 'all' THEN   -- the planner reckons with this run's computer: what it expects a car to use, and what a car keeps for a jam, grow with it
        v := v || jsonb_build_object('plan_kwh', (SELECT round(h.used[36]::numeric, 2) FROM public.ottoq_hours_ahead(v_run, v_depot, v_clock, 36) h), 'keep', (SELECT md5(g::text) FROM public.ottoq_gate_keep(v_run, v_clock) g));
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'road_computer_kw', 3, '0900 self-test') ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;
        v := v || jsonb_build_object('plan_kwh_at_3', (SELECT round(h.used[36]::numeric, 2) FROM public.ottoq_hours_ahead(v_run, v_depot, v_clock, 36) h), 'keep_at_3', (SELECT md5(g::text) FROM public.ottoq_gate_keep(v_run, v_clock) g));
        UPDATE public.ottoq_sim_runs SET run_by = 'production_live' WHERE sim_run_id = v_run;
        -- and without a run: a real car's drive home, asked with no run, while a number for every depot stands (nobody should set one)
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('global', '00000000-0000-0000-0000-000000000000', k, 16.8, '0900 self-test') ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;
        v := v || jsonb_build_object('real_kmh', twin.ottoq_road_kmh(v_run), 'real_computer', twin.ottoq_road_computer_kw(v_run), 'real_as_before', (SELECT bool_and(q.has_riders AND q.free_in_min = 0) FROM _0900_out o CROSS JOIN LATERAL public.ottoq_car_on_the_road(v_run, o.vehicle_id, v_clock) q),
                                     'no_run_kmh', twin.ottoq_road_kmh(NULL), 'no_run_reads', public.ottoq_policy_get(NULL, k, 0));
      END IF;
      IF c.home THEN
        v := v || v_plan;
        SELECT v || jsonb_build_object('farthest_km', max(g.distance_km), 'eta_off', count(*) FILTER (WHERE c.kmh > 0 AND abs(x.eta - round(LEAST(240.0, GREATEST(1.0, g.distance_km / (c.kmh * public.ottoq_congestion_factor(v_clock + interval '1 minute')) * 60.0)), 1)) > 0.001),
                 'more_than_the_way', count(*) FILTER (WHERE d.return_eta_minutes > x.eta), 'longest_ride_left', max(d.return_eta_minutes - x.eta), 'less_than_the_way', count(*) FILTER (WHERE d.return_eta_minutes < x.eta),
                 'other_than_the_planner_thinks', count(*) FILTER (WHERE abs(d.return_eta_minutes - x.eta - q.free_in_min) > 0.001), 'stood_without_a_rider', count(*) FILTER (WHERE NOT q.has_riders), 'stood_and_drove_at_once', count(*) FILTER (WHERE NOT q.has_riders AND d.return_eta_minutes = x.eta),
                 'record_off', count(*) FILTER (WHERE (d.return_evidence->>'ride_min')::numeric IS DISTINCT FROM CASE WHEN c.kmh > 0 THEN q.free_in_min END),
                 'map_off_at_the_call', count(*) FILTER (WHERE COALESCE(abs(m0.distance_km - g.distance_km), 99) > 0.002), 'map_off_halfway', count(*) FILTER (WHERE COALESCE(abs(m1.distance_km - g1.distance_km * CASE WHEN c.kmh > 0 THEN 0.5 ELSE 1 END), 99) > 0.01),
                 'map_off_at_the_gate', count(*) FILTER (WHERE COALESCE(abs(m2.distance_km - g2.distance_km * CASE WHEN c.kmh > 0 THEN 0 ELSE 1 END), 99) > 0.01))
          INTO v FROM public.ottoq_vehicle_dispatches d JOIN _0900_out o USING (dispatch_id) CROSS JOIN LATERAL public.ottoq_trip_geometry(d.vehicle_id, v_run, v_clock + interval '1 minute') g
               CROSS JOIN LATERAL (SELECT public.ottoq_computed_eta_minutes(d.vehicle_id, v_depot, v_run, v_clock + interval '1 minute') AS eta) x
               JOIN _0900_look q ON q.vehicle_id = d.vehicle_id
               LEFT JOIN LATERAL public.ottoq_vehicle_position(d.vehicle_id, v_depot, v_run, d.returning_started_at) m0 ON true
               CROSS JOIN LATERAL (SELECT d.returning_started_at + make_interval(secs => (d.return_eta_minutes * 30)::float8) AS half, d.returning_started_at + make_interval(secs => (d.return_eta_minutes * 60)::float8) AS gate) w   -- off, the map shows the trip's own place at every minute, as today
               LEFT JOIN LATERAL public.ottoq_trip_geometry(d.vehicle_id, v_run, w.half) g1 ON true LEFT JOIN LATERAL public.ottoq_vehicle_position(d.vehicle_id, v_depot, v_run, w.half) m1 ON true
               LEFT JOIN LATERAL public.ottoq_trip_geometry(d.vehicle_id, v_run, w.gate) g2 ON true LEFT JOIN LATERAL public.ottoq_vehicle_position(d.vehicle_id, v_depot, v_run, w.gate) m2 ON true WHERE d.status = 'returning';
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'P0900', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0900' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  -- the start of a day on a fleet that has been at work (0898), at the old pace and at the road's: each trip explains its car's battery, and its miles are those of the pace
  FOR c IN SELECT * FROM (VALUES ('start_off', 0, 21.36), ('start', 16.8, 5.96)) AS t(name, kmh, mph) LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'boot_working_fleet', 'return_latest_pct', 'return_earliest_pct', 'riders_by_weekday');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, c.kmh, '0900 self-test'), ('run', v_run, 'boot_working_fleet', 1, '0900 self-test'),
        ('run', v_run, 'return_latest_pct', 15, '0900 self-test'), ('run', v_run, 'return_earliest_pct', 20, '0900 self-test');
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE home_depot_id = v_depot AND robotic_tether_until IS NOT NULL;
      UPDATE public.ottoq_variability_profiles SET knobs = '{}' WHERE sim_run_id = v_run;   -- a day without the scenario's own exaggerations: a Busy Day drains a car by 30 points an hour
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status IN ('active', 'returning');
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.vehicles x SET current_state = 'staged_for_departure', current_soc = 100, current_stall_id = NULL, config = x.config - 'exception' WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous';
      PERFORM twin.ottoq_sim_prime_deployment(v_run, v_start, 1.0);
      SELECT jsonb_build_object('cars', count(*), 'battery_disagrees', count(*) FILTER (WHERE abs(d.soc_at_dispatch_pct - d.energy_consumed_kwh / x.battery_capacity_kwh * 100.0 - x.current_soc) > 0.51),
               'miles_disagree', count(*) FILTER (WHERE q.hours > 0.2 AND abs(d.miles_driven / q.hours - c.mph) > 0.05), 'longest_hours', round(max(q.hours), 1))
        INTO v FROM public.ottoq_vehicle_dispatches d JOIN public.vehicles x ON x.id = d.vehicle_id CROSS JOIN LATERAL (SELECT (EXTRACT(EPOCH FROM (v_start - d.dispatched_at)) / 3600.0)::numeric AS hours) q
       WHERE d.sim_run_id = v_run AND d.status = 'active';
      RAISE EXCEPTION USING ERRCODE = 'P0900', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0900' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  IF LEAST((v_res#>>'{off,cars}')::integer, (v_res#>>'{no_rider,cars}')::integer, (v_res#>>'{all,cars}')::integer, (v_res#>>'{half,cars}')::integer) < 15
     OR v_res#>>'{off,drove}' IS DISTINCT FROM v_res#>>'{off,cars}' OR (v_res#>>'{off,miles_an_hour}')::numeric NOT BETWEEN 17 AND 26
     OR v_res#>>'{drive,drove}' IS DISTINCT FROM v_res#>>'{drive,cars}' OR (v_res#>>'{drive,cars}')::integer < 18
     OR (v_res#>>'{all,plan_kwh_at_3}')::numeric - (v_res#>>'{all,plan_kwh}')::numeric < 1 OR v_res#>>'{all,keep_at_3}' = v_res#>>'{all,keep}'
     OR (v_res#>>'{off,computer}')::numeric <> 0.3 OR (v_res#>>'{all,computer}')::numeric <> 1.0
     OR v_res#>>'{no_rider,drove}' IS DISTINCT FROM '0' OR (v_res#>>'{no_rider,kw_least}')::numeric <> 0.5 OR (v_res#>>'{no_rider,kw_most}')::numeric <> 0.5
     OR v_res#>>'{all,drove}' IS DISTINCT FROM v_res#>>'{all,cars}' OR (v_res#>>'{all,miles_an_hour}')::numeric NOT BETWEEN 9.4 AND 11.5
     OR (v_res#>>'{half,miles_an_hour}')::numeric NOT BETWEEN 0.25 * (v_res#>>'{all,miles_an_hour}')::numeric AND 0.75 * (v_res#>>'{all,miles_an_hour}')::numeric
     OR (v_res#>>'{home,called}')::integer < 18 OR (v_res#>>'{home,farthest_km}')::numeric > 5 OR v_res#>>'{home,eta_off}' IS DISTINCT FROM '0' OR v_res#>>'{home,less_than_the_way}' IS DISTINCT FROM '0'
     OR (v_res#>>'{home,more_than_the_way}')::integer NOT BETWEEN 3 AND 17 OR (v_res#>>'{home,longest_ride_left}')::numeric > 17
     OR v_res#>>'{home,other_than_the_planner_thinks}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,other_than_the_planner_thinks}' IS DISTINCT FROM '0' OR v_res#>>'{home,night_off}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,night_off}' IS DISTINCT FROM '0'
     -- called while riders ask for half of the cars: the planner, the drive home and the call's record agree, and a car that stood without a rider drives home at once
     OR (v_res#>>'{home_half,called}')::integer < 18 OR v_res#>>'{home_half,other_than_the_planner_thinks}' IS DISTINCT FROM '0' OR v_res#>>'{home_half,night_off}' IS DISTINCT FROM '0' OR v_res#>>'{home_half,eta_off}' IS DISTINCT FROM '0'
     OR (v_res#>>'{home_half,stood_without_a_rider}')::integer NOT BETWEEN 3 AND (v_res#>>'{home_half,called}')::integer - 3 OR v_res#>>'{home_half,stood_and_drove_at_once}' IS DISTINCT FROM v_res#>>'{home_half,stood_without_a_rider}'
     OR v_res#>>'{home,record_off}' IS DISTINCT FROM '0' OR v_res#>>'{home_half,record_off}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,record_off}' IS DISTINCT FROM '0'
     -- whose pace and standby power the planner foresees. The dirt goes with the pace: 30 and 24 against 16.8
     OR v_res#>'{all,plan_own_moved}' IS DISTINCT FROM v_res#>'{all,plan_as_set}' OR (v_res#>>'{all,plan_road_moved,kwh}')::numeric <= (v_res#>>'{all,plan_as_set,kwh}')::numeric OR abs((v_res#>>'{all,plan_road_moved,dirt}')::numeric / (v_res#>>'{all,plan_as_set,dirt}')::numeric - 24 / 16.8) > 0.01
     OR (v_res#>>'{off,plan_own_moved,kwh}')::numeric <= (v_res#>>'{off,plan_as_set,kwh}')::numeric OR abs((v_res#>>'{off,plan_own_moved,dirt}')::numeric / (v_res#>>'{off,plan_as_set,dirt}')::numeric - 30 / 16.8) > 0.01 OR v_res#>'{off,plan_road_moved}' IS DISTINCT FROM v_res#>'{off,plan_as_set}'
     OR (v_res#>>'{no_rider,plan_as_set,kwh}')::numeric <> 3 OR (v_res#>>'{no_rider,plan_own_moved,kwh}')::numeric <> 3 OR (v_res#>>'{no_rider,plan_road_moved,kwh}')::numeric <> 4.5 OR (v_res#>>'{no_rider,plan_road_off,kwh}')::numeric <> 12
     OR v_res#>>'{home,map_off_at_the_call}' IS DISTINCT FROM '0' OR v_res#>>'{home,map_off_halfway}' IS DISTINCT FROM '0' OR v_res#>>'{home,map_off_at_the_gate}' IS DISTINCT FROM '0'
     OR v_res#>>'{home_off,map_off_at_the_call}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,map_off_halfway}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,map_off_at_the_gate}' IS DISTINCT FROM '0'
     OR v_res#>>'{off,with_riders}' IS DISTINCT FROM '20' OR (v_res#>>'{off,free_in_min_at_most}')::numeric <> 0 OR v_res#>>'{no_rider,with_riders}' IS DISTINCT FROM '0' OR (v_res#>>'{no_rider,free_in_min_at_most}')::numeric <> 0
     OR v_res#>>'{all,with_riders}' IS DISTINCT FROM '20' OR (v_res#>>'{all,free_in_min_at_most}')::numeric NOT BETWEEN 1 AND 17 OR (v_res#>>'{half,with_riders}')::integer NOT BETWEEN 4 AND 16
     OR (v_res#>>'{all,real_kmh}')::numeric <> 0 OR (v_res#>>'{all,real_computer}')::numeric <> 0.3 OR NOT (v_res#>>'{all,real_as_before}')::boolean OR (v_res#>>'{all,no_run_kmh}')::numeric <> 0 OR (v_res#>>'{all,no_run_reads}')::numeric <> 16.8
     OR EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin') AND p.proname <> 'ottoq_road_kmh' AND p.prosrc LIKE '%''road_work_kmh''%')   -- one place reads the number
     OR (v_res#>>'{home_off,called}')::integer < 18 OR v_res#>>'{home_off,more_than_the_way}' IS DISTINCT FROM '0' OR v_res#>>'{home_off,less_than_the_way}' IS DISTINCT FROM '0'
     OR LEAST((v_res#>>'{start,cars}')::integer, (v_res#>>'{start_off,cars}')::integer) < 30 OR (v_res#>>'{start,battery_disagrees}')::integer + (v_res#>>'{start,miles_disagree}')::integer
        + (v_res#>>'{start_off,battery_disagrees}')::integer + (v_res#>>'{start_off,miles_disagree}')::integer <> 0 OR (v_res#>>'{start,longest_hours}')::numeric <= (v_res#>>'{start_off,longest_hours}')::numeric THEN
    RAISE EXCEPTION '0900 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key LIKE 'road\_%') THEN RAISE EXCEPTION '0900 V3: the self-test left something behind'; END IF;
  INSERT INTO _0900_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0900_a_car_on_the_road_drives_when_a_rider_asks', false, false,
  '0900: a car that is out drives when riders ask for it, at the pace and with the power of a real robotaxi, and stands still when they do not, behind the number road_work_kmh, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0900_selftest LIMIT 1), 'no result'), now());
COMMIT;

-- Realistic drive back to the depot. LAB ONLY (p2_capacity/capacity_day.py --lab-sql).
--
-- The twin places a car on an out-and-back line: it drives away from the depot for half its planned shift and back for
-- the other half, and once the planned shift is over it sits at the 1 km floor. Under the ride-hail rules a car stays
-- out until its battery or a service need calls it (about 19 hours, against a planned 1.1 to 2.7), so nearly every car is at
-- that floor when it is called and its drive home is 5 to 10 minutes (measured: mean 7.4, median 5, run 1000_rh6).
-- A ride-hail car is wherever its last rider left it. This patch puts each car at a point drawn evenly over a disc
-- around the depot (radius dial trip_home_radius_km), fixed for the dispatch so the estimate does not jump. The radius
-- is set by the drive TIME it gives, not by a map: the model's speed is a door-to-door average with stops (8 to 36
-- km/h), and at 9 km a 116-car smoke run measured a mean drive of 31 minutes (5 to 85, 39 trips). 5 km scales that to
-- a mean near 17 minutes with most trips between 5 and 35, the 10 to 25 minute band this lab assumes for a city depot
-- (an assumption: no operator publishes it). Nothing else is touched; it fails loudly if the lines are gone.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('trip_home_radius_km', 'LAB: radius of the disc a ride-hail car is found in when it is called home.', 5, 1, 60, 'public.ottoq_trip_geometry (lab patch)')
ON CONFLICT (param_key) DO NOTHING;
DO $do$
DECLARE v_def text;
  v_old text := 'v_raw := radius_km * (1.0 - abs(2.0*progress - 1.0));';
  v_new text := 'v_raw := public.ottoq_policy_get(p_sim_run_id, ''trip_home_radius_km'', 5) * sqrt(twin.ottoq_sim_seeded_random(v_seed, ''trip_home:''||p_vehicle_id::text||'':''||v_disp.dispatched_at::text));';
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'ottoq_trip_geometry';
  IF v_def IS NULL OR position(v_old IN v_def) = 0 THEN
    RAISE EXCEPTION 'ridehail_trip_home: the trip geometry routine or its distance line was not found';
  END IF;
  EXECUTE replace(v_def, v_old, v_new);
END
$do$;

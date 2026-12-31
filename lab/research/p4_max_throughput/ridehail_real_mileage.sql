-- Real ride-hail mileage. LAB ONLY (p2_capacity/capacity_day.py --lab-sql).
--
-- The twin's on-road model draws each car's speed from 20 to 90 km/h and has it moving 40 to 85% of the time, which
-- works out near 443 km (275 miles) a car a day, measured on the lab's standard day. A driverless ride-hail car in a
-- city does about half that: 7,000 Waymo cars and more than 7 million miles a week (December 2026) are about 143 miles a
-- car a day (the division is this lab's). California in September 2026 was nearer 208 (13.1 million miles, about 2,100
-- cars); an earlier note here divided by 3,000 to 3,300 cars, which was too many (corrected 2026-12-30).
-- This patch narrows the speed draw to 8 to 36 km/h, mean 22, which with the same moving share and the hours the twin's
-- cars are out (about 17 a day) gives about 148 miles a car a day. Energy follows speed in the model's own formula, so
-- the charging need falls with it, and so do the kilometres the wear counters and the soil read. No other line of the
-- routine is edited; it fails loudly if the line is gone.
-- Run without the soil_rate_per_km=0.0008 dial that ridehail_v1 used to offset the doubled mileage.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
DO $do$
DECLARE v_def text; v_old text := 'v_avg_speed   := 20 + ottoq_sim_seeded_random(v_seed, ''speed:'' || v_salt) * 70;';
        v_new text := 'v_avg_speed   := 8 + ottoq_sim_seeded_random(v_seed, ''speed:'' || v_salt) * 28;';
BEGIN
  SELECT pg_get_functiondef(p.oid) INTO v_def FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'twin' AND p.proname = 'ottoq_sim_advance_deployed_telemetry';
  IF v_def IS NULL OR position(v_old IN v_def) = 0 THEN
    RAISE EXCEPTION 'ridehail_real_mileage: the on-road routine or its speed line was not found';
  END IF;
  EXECUTE replace(v_def, v_old, v_new);
END
$do$;

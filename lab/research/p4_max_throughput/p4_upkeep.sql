-- P4, scheduled upkeep about once a quarter. LAB ONLY; run after p4_traps.sql. Never applied to production.
--
-- What was missing: no lab day had one maintenance job. The normal_day scenario starts every car with an empty wear record, so
-- its kilometres since maintenance began at zero and nothing could come due in 36 hours; and a car whose wear record did not
-- exist yet was graded for calibration by the wall clock, which sent a few to the bays for nothing.
--
-- The schedule is CLAUDE.md rule 15: a car goes to a service bay about once a quarter for scheduled work, and otherwise only for
-- a real fault. So maintenance falls due every 20,000 km and calibration every 1,100 hours of driving, 89 and 88 days at what the
-- 600-car lab day drove (224 km and 12.5 hours a car a day), and the tire rotation keeps its own quarter. (The engine's own
-- intervals, 6,520 to 9,492 km and 180 to 320 hours, bring a car in every 15 to 40 days; they are Chase's to set.) Every car
-- starts at its own drawn point in the quarter, the same point for all three jobs.
--
-- And one visit does the three: when one is due, another within a tenth of due is done with it. Work due within about three days
-- is done on a visit the car makes anyway between 10 PM and 6 AM, when a service bay is free, so a car is seldom called for it alone.
WITH u AS (
  SELECT v.id, r.sim_run_id, r.sim_clock_start,
         LEAST(twin.ottoq_sim_seeded_random(r.random_seed, 'pmphase:' || v.id::text), COALESCE(NULLIF(v.config->>'lifetime_miles', '')::numeric * 1.60934 / 20000, 1)) AS at
    FROM public.vehicles v JOIN public.ottoq_sim_runs r ON r.depot_id = v.home_depot_id
   WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'),
c AS (UPDATE public.vehicles v SET config = COALESCE(v.config, '{}'::jsonb) || '{"pm_interval_km": 20000, "calib_interval_h": 1100}'::jsonb FROM u WHERE v.id = u.id RETURNING 1),
p AS (UPDATE public.vehicle_need_profile n
         SET last_tire_rotation_at = u.sim_clock_start - make_interval(hours => (u.at * public.ottoq_tire_rotation_interval_h())::int),
             pm_interval_km = 20000, calib_interval_h = 1100, last_calibration_at = u.sim_clock_start - make_interval(hours => (u.at * 1100)::int)
        FROM u WHERE n.vehicle_id = u.id RETURNING 1)
INSERT INTO public.ottoq_vehicle_wear (vehicle_id, sim_run_id, drive_km_total, drive_hours_total, km_at_last_pm, hours_at_last_calibration, soil_index, worst_open_dtc_rank, last_advanced_tick, last_advanced_sim_clock)
SELECT u.id, u.sim_run_id, 0, 0, -round(u.at * 20000, 3), -round(u.at * 1100, 4), 0, 99, -1, u.sim_clock_start FROM u
ON CONFLICT (vehicle_id, sim_run_id) DO UPDATE SET km_at_last_pm = EXCLUDED.km_at_last_pm, hours_at_last_calibration = EXCLUDED.hours_at_last_calibration;

CREATE OR REPLACE FUNCTION lab.upkeep_due(p_run uuid, p_clock timestamptz, p_km numeric, p_pm_km numeric, p_hours numeric, p_calib_h numeric, OUT pm boolean, OUT calib boolean) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE
  v_pm numeric := COALESCE(p_km, 0) / NULLIF(p_pm_km, 0); v_calib numeric := COALESCE(p_hours, 0) / NULLIF(p_calib_h, 0); v_line numeric := 1;
  v_hour int := EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int;
BEGIN
  IF (v_hour >= 22 OR v_hour < 6) AND GREATEST(v_pm, v_calib) >= 0.97
     AND (SELECT count(DISTINCT n.vehicle_id) FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
           WHERE n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND a->>'requires_bay' = 'service_bay'
             AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')) < 2 THEN
    v_line := 0.97;
  END IF;
  pm := v_pm >= v_line OR (v_calib >= v_line AND v_pm >= 0.9);
  calib := v_calib >= v_line OR (v_pm >= v_line AND v_calib >= 0.9);
END $f$;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
',
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
  SELECT x.pm, x.calib INTO v_pm_due, v_calib_due FROM lab.upkeep_due(COALESCE(p_sim_run_id, v_run), v_clock, v_wear.km_since_pm,
    COALESCE(v_pm_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''pm_interval_km'', 8000)), v_wear.h_since_calib,
    COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250))) x;
');

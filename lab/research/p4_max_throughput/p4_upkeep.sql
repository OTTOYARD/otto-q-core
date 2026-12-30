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
-- And one visit does the three: when one is due, another within a tenth of due is done with it.
--
-- The hour of upkeep can move by days and a repair cannot. So upkeep that falls due within the next 5% of its interval (about 4 days) is
-- done on a visit the car makes anyway, when no other car needs a service bay: asked when the car is called home, and again each minute
-- while it stands finished at the depot between 10 PM and 5 AM. The second bay is then free for the repair nobody foresaw.
-- Until 2026-12-30 it was done at night whenever fewer than two cars had bay work. On the four one-minute days that began at 00:36 UTC that
-- day (runs e7c980c3, ee18d13c, fb02b9d0, e05d6a85), upkeep stood in front of four of the first six cars that waited over 30 minutes for a
-- bay. Work that is due is done on the car's next visit whatever the bays are doing (rule 9), and a car is called home for nothing else but
-- that work only at night: 14 of the 21 such calls on those days came between 6 AM and 10 PM, when riders wanted the car.
-- A car close to due has mostly had its upkeep already when a day begins, and the start says so: of the cars in those last 5%, the share
-- still to come falls from all of them to one in six.
--
-- One random draw is off. When a walk-around was not sure that a sensor needed a clean, the twin drew "send it to a service bay for a
-- calibration" 3 times in 10 of what was left: 3 to 5 cars a day and a half that nothing had measured, and two of the six long waits. A
-- calibration comes on its schedule or with a fault (rule 15). The sensor clean itself is still done.
WITH q AS (
  SELECT v.id, r.sim_run_id, r.sim_clock_start, r.random_seed AS seed, COALESCE(NULLIF(v.config->>'lifetime_miles', '')::numeric * 1.60934 / 20000, 1) AS most,
         twin.ottoq_sim_seeded_random(r.random_seed, 'pmphase:' || v.id::text) AS x
    FROM public.vehicles v JOIN public.ottoq_sim_runs r ON r.depot_id = v.home_depot_id
   WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'),
u AS (
  SELECT id, sim_run_id, sim_clock_start,
         LEAST(CASE WHEN x > 0.95 AND twin.ottoq_sim_seeded_random(seed, 'pmdone:' || id::text) < 1 - exp(-36 * (x - 0.95)) THEN (x - 0.95) / 2 ELSE x END, most) AS at
    FROM q),
c AS (UPDATE public.vehicles v SET config = COALESCE(v.config, '{}'::jsonb) || '{"pm_interval_km": 20000, "calib_interval_h": 1100}'::jsonb FROM u WHERE v.id = u.id RETURNING 1),
p AS (UPDATE public.vehicle_need_profile n
         SET last_tire_rotation_at = u.sim_clock_start - make_interval(hours => (u.at * public.ottoq_tire_rotation_interval_h())::int),
             pm_interval_km = 20000, calib_interval_h = 1100, last_calibration_at = u.sim_clock_start - make_interval(hours => (u.at * 1100)::int)
        FROM u WHERE n.vehicle_id = u.id RETURNING 1)
INSERT INTO public.ottoq_vehicle_wear (vehicle_id, sim_run_id, drive_km_total, drive_hours_total, km_at_last_pm, hours_at_last_calibration, soil_index, worst_open_dtc_rank, last_advanced_tick, last_advanced_sim_clock)
SELECT u.id, u.sim_run_id, 0, 0, -round(u.at * 20000, 3), -round(u.at * 1100, 4), 0, 99, -1, u.sim_clock_start FROM u
ON CONFLICT (vehicle_id, sim_run_id) DO UPDATE SET km_at_last_pm = EXCLUDED.km_at_last_pm, hours_at_last_calibration = EXCLUDED.hours_at_last_calibration;

CREATE OR REPLACE FUNCTION lab.upkeep_due(p_run uuid, p_car uuid, p_clock timestamptz, p_km numeric, p_pm_km numeric, p_hours numeric, p_calib_h numeric, OUT pm boolean, OUT calib boolean) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE
  v_pm numeric := COALESCE(p_km, 0) / NULLIF(p_pm_km, 0); v_calib numeric := COALESCE(p_hours, 0) / NULLIF(p_calib_h, 0); v_line numeric := 1;
  v_tires boolean := COALESCE((SELECT ottoq_tire_rotation_ratio(n.last_tire_rotation_at, p_clock) FROM vehicle_need_profile n WHERE n.vehicle_id = p_car), 0) >= 1;
BEGIN
  IF GREATEST(v_pm, v_calib) >= 0.95
     AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                      WHERE n.sim_run_id = p_run AND n.vehicle_id <> p_car AND n.status IN ('open', 'in_progress') AND a->>'requires_bay' = 'service_bay'
                        AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')) THEN
    v_line := 0.95;
  END IF;
  pm := v_pm >= v_line OR ((v_calib >= v_line OR v_tires) AND v_pm >= 0.9);
  calib := v_calib >= v_line OR ((v_pm >= v_line OR v_tires) AND v_calib >= 0.9);
END $f$;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
',
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
  SELECT x.pm, x.calib INTO v_pm_due, v_calib_due FROM lab.upkeep_due(COALESCE(p_sim_run_id, v_run), p_vehicle_id, v_clock, v_wear.km_since_pm,
    COALESCE(v_pm_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''pm_interval_km'', 8000)), v_wear.h_since_calib,
    COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250))) x;
');

-- asked again while the car stands at the depot at night: the engine's own check of a parked car then finds the work and puts it on the visit
CREATE OR REPLACE FUNCTION lab.upkeep_here(p_run uuid, p_car uuid, p_clock timestamptz, p_pm numeric, p_calib numeric, OUT pm boolean, OUT calib boolean) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_hour int := EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int;
BEGIN
  pm := false; calib := false;
  IF GREATEST(COALESCE(p_pm, 0), COALESCE(p_calib, 0)) >= 0.95 AND (v_hour >= 22 OR v_hour < 5) THEN
    SELECT x.pm, x.calib INTO pm, calib FROM lab.upkeep_due(p_run, p_car, p_clock, p_pm, 1, p_calib, 1) x;
  END IF;
END $f$;
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  '  ), c AS (
    SELECT x.svc
      FROM r CROSS JOIN LATERAL (VALUES',
  '  ), c AS (
    SELECT x.svc
      FROM r CROSS JOIN LATERAL lab.upkeep_here(p_sim_run_id, p_vehicle_id, p_clock, r.pm_ratio, r.calib_ratio) h CROSS JOIN LATERAL (VALUES
        (''tire_rotation'', CASE WHEN h.pm THEN ''due'' ELSE ''ok'' END,
         EXISTS (SELECT 1 FROM public.vehicle_need_profile q WHERE q.vehicle_id = p_vehicle_id AND public.ottoq_tire_rotation_ratio(q.last_tire_rotation_at, p_clock) >= 0.85)),');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'public.ottoq_service_urgency(''sensor_calibration'', r.calib_ratio)',
  'CASE WHEN h.calib THEN ''due'' ELSE public.ottoq_service_urgency(''sensor_calibration'', r.calib_ratio) END');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'public.ottoq_service_urgency(''mechanical_pm'', r.pm_ratio)',
  'CASE WHEN h.pm THEN ''due'' ELSE public.ottoq_service_urgency(''mechanical_pm'', r.pm_ratio) END');

-- a car out is called home for scheduled work alone only at night
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  '    IF COALESCE(v_w.drive_km_total,0) - COALESCE(v_w.km_at_last_pm,0) >= v_pm_km
       OR COALESCE(v_w.drive_hours_total,0) - COALESCE(v_w.hours_at_last_calibration,0) >= v_calib_h THEN',
  '    IF (v_hour >= 22 OR v_hour < 6)
       AND (COALESCE(v_w.drive_km_total,0) - COALESCE(v_w.km_at_last_pm,0) >= v_pm_km
            OR COALESCE(v_w.drive_hours_total,0) - COALESCE(v_w.hours_at_last_calibration,0) >= v_calib_h) THEN');

-- no calibration by a random draw
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_visit_atoms'), 'ELSIF v_a->>''svc'' = ''sensor_clean'' THEN', 'ELSIF v_a->>''svc'' = ''sensor_clean'' AND false THEN');

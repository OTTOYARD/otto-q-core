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
-- The hour of upkeep can move by days and a repair cannot. So upkeep is also done ahead, in the last tenth of its interval (about 9 days),
-- when no other car needs a service bay: p4_bays.sql has the rule. Work that is due is done on the car's next visit whatever the bays are
-- doing (rule 9), and a car is called home for nothing else but that work only at night: 14 of the 24 such calls on the four one-minute days
-- that began at 00:36 UTC on 2026-12-30 (runs e7c980c3, ee18d13c, fb02b9d0, e05d6a85) came between 6 AM and 10 PM, when riders wanted the car.
--
-- The start is a depot that has worked this way for months, not a first day:
--   A car close to due has mostly had its upkeep already. How many have not depends on the fleet, because the bays do it only when they are
--   free: of the jobs in the first hundredth of that last tenth 63% are still to come at 450 cars, 85% at 650 and 97% at 750, and past
--   the middle of it 0, 5 and 57% (the calculation of the two bays alone in p4_bays.sql; the table below).
--   No car starts with an open fault. The twin's start gives 1 car in 200 one, 3 or 4 cars on every day tested, on top of the 2 to 6 that
--   break down during the 24 hours counted. In a depot that has been at work a broken car is repaired the same day, so the 12 hours before
--   the count begins make their own.
--   And 3 in 5 of the cars that start with worn tires keep them. The twin starts about 1 car in 100 worn and wears no tire during a run, so
--   the 24 hours counted had up to 5 new sets at 650 cars, against 3.3 for sets that last 28,000 miles at 143 miles a day.
--
-- One random draw is off. When a walk-around was not sure that a sensor needed a clean, the twin drew "send it to a service bay for a
-- calibration" 3 times in 10 of what was left: 3 to 5 cars a day and a half that nothing had measured, and two of the six long waits. A
-- calibration comes on its schedule or with a fault (rule 15). The sensor clean itself is still done.
WITH q AS (
  SELECT v.id, r.sim_run_id, r.sim_clock_start, r.random_seed AS seed, COALESCE(NULLIF(v.config->>'lifetime_miles', '')::numeric * 1.60934 / 20000, 1) AS most,
         twin.ottoq_sim_seeded_random(r.random_seed, 'pmphase:' || v.id::text) AS x
    FROM public.vehicles v JOIN public.ottoq_sim_runs r ON r.depot_id = v.home_depot_id
   WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'),
left_to_do(fleet, share) AS (VALUES      -- the share of jobs still to come at each hundredth of the last tenth of the interval
  (450, ARRAY[.63,.20,.04,.01,0,0,0,0,0,0]), (550, ARRAY[.70,.28,.09,.03,.01,.01,0,0,0,0]), (650, ARRAY[.85,.53,.28,.15,.09,.05,.02,.01,0,0]),
  (750, ARRAY[.97,.94,.89,.79,.68,.57,.43,.28,.15,.05]), (850, ARRAY[.98,.99,.99,.99,.99,.99,.99,.96,.88,.67])),
n AS (SELECT LEAST(850, GREATEST(450, count(*)))::numeric AS cars FROM q),
s AS (SELECT g AS point, (SELECT l.share[g] + (h.share[g] - l.share[g]) * CASE WHEN h.fleet = l.fleet THEN 0 ELSE (n.cars - l.fleet) / (h.fleet - l.fleet) END
                            FROM left_to_do l, left_to_do h WHERE l.fleet = (SELECT max(fleet) FROM left_to_do WHERE fleet <= n.cars) AND h.fleet = (SELECT min(fleet) FROM left_to_do WHERE fleet >= n.cars)) AS share
        FROM n, generate_series(1, 10) g),
u AS (
  SELECT q.id, q.sim_run_id, q.sim_clock_start,
         LEAST(CASE WHEN x >= 0.9 AND twin.ottoq_sim_seeded_random(seed, 'pmdone:' || id::text) >= COALESCE(s.share, 0) THEN (x - 0.9) / 2 ELSE x END, most) AS at
    FROM q LEFT JOIN s ON s.point = LEAST(10, 1 + floor((q.x - 0.9) * 100)::int)),
c AS (UPDATE public.vehicles v SET config = COALESCE(v.config, '{}'::jsonb) || '{"pm_interval_km": 20000, "calib_interval_h": 1100}'::jsonb FROM u WHERE v.id = u.id RETURNING 1),
p AS (UPDATE public.vehicle_need_profile n
         SET last_tire_rotation_at = u.sim_clock_start - make_interval(hours => (u.at * public.ottoq_tire_rotation_interval_h())::int),
             pm_interval_km = 20000, calib_interval_h = 1100, last_calibration_at = u.sim_clock_start - make_interval(hours => (u.at * 1100)::int)
        FROM u WHERE n.vehicle_id = u.id RETURNING 1)
INSERT INTO public.ottoq_vehicle_wear (vehicle_id, sim_run_id, drive_km_total, drive_hours_total, km_at_last_pm, hours_at_last_calibration, soil_index, worst_open_dtc_rank, last_advanced_tick, last_advanced_sim_clock)
SELECT u.id, u.sim_run_id, 0, 0, -round(u.at * 20000, 3), -round(u.at * 1100, 4), 0, 99, -1, u.sim_clock_start FROM u
ON CONFLICT (vehicle_id, sim_run_id) DO UPDATE SET km_at_last_pm = EXCLUDED.km_at_last_pm, hours_at_last_calibration = EXCLUDED.hours_at_last_calibration;

-- the start's faults and tires (above)
UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99
  FROM public.vehicles v, public.ottoq_sim_runs r WHERE v.id = p.vehicle_id AND r.depot_id = v.home_depot_id AND r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous' AND p.worst_fault_severity <> 99;
UPDATE public.vehicle_need_profile p SET tire_tread_mm = 8.0
  FROM public.vehicles v, public.ottoq_sim_runs r WHERE v.id = p.vehicle_id AND r.depot_id = v.home_depot_id AND r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'
   AND public.ottoq_tire_replacement_due(p.tire_tread_mm) AND twin.ottoq_sim_seeded_random(r.random_seed, 'tiredone:' || v.id::text) < 0.4;

-- due: what is due, and with it what is within a tenth of due
CREATE OR REPLACE FUNCTION lab.upkeep_due(p_run uuid, p_car uuid, p_clock timestamptz, p_km numeric, p_pm_km numeric, p_hours numeric, p_calib_h numeric, OUT pm boolean, OUT calib boolean) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE
  v_pm numeric := COALESCE(COALESCE(p_km, 0) / NULLIF(p_pm_km, 0), 0); v_calib numeric := COALESCE(COALESCE(p_hours, 0) / NULLIF(p_calib_h, 0), 0);
  v_due boolean := GREATEST(v_pm, v_calib) >= 1 OR COALESCE((SELECT ottoq_tire_rotation_ratio(n.last_tire_rotation_at, p_clock) FROM vehicle_need_profile n WHERE n.vehicle_id = p_car), 0) >= 1;
BEGIN
  pm := v_due AND v_pm >= 0.9;
  calib := v_due AND v_calib >= 0.9;
END $f$;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
',
  '                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250));
  SELECT x.pm, x.calib INTO v_pm_due, v_calib_due FROM lab.upkeep_due(COALESCE(p_sim_run_id, v_run), p_vehicle_id, v_clock, v_wear.km_since_pm,
    COALESCE(v_pm_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''pm_interval_km'', 8000)), v_wear.h_since_calib,
    COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), ''calib_interval_h'', 250))) x;
');

-- ahead: the one job of the one car whose turn it is (p4_bays.sql). The engine's own check of a car that stands finished finds it and puts it on the visit
CREATE UNLOGGED TABLE IF NOT EXISTS lab.upkeep_turn (sim_run_id uuid PRIMARY KEY, vehicle_id uuid NOT NULL, pm boolean NOT NULL, calib boolean NOT NULL, at timestamptz NOT NULL);
CREATE OR REPLACE FUNCTION lab.upkeep_here(p_run uuid, p_car uuid, p_clock timestamptz, p_pm numeric, p_calib numeric, OUT pm boolean, OUT calib boolean) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
BEGIN
  pm := false; calib := false;
  IF GREATEST(COALESCE(p_pm, 0), COALESCE(p_calib, 0)) >= 0.9 THEN
    SELECT t.pm AND p_pm >= 0.9, t.calib AND p_calib >= 0.9 INTO pm, calib FROM lab.upkeep_turn t WHERE t.sim_run_id = p_run AND t.vehicle_id = p_car;
    pm := COALESCE(pm, false); calib := COALESCE(calib, false);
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

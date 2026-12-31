-- P4, scheduled upkeep about once a quarter. LAB ONLY; run after p4_traps.sql. Never applied to production.
--
-- What was missing: no lab day had one maintenance job. The normal_day scenario starts every car with an empty wear record, so
-- its kilometres since maintenance began at zero and nothing could come due in 36 hours; and a car whose wear record did not
-- exist yet was graded for calibration by the wall clock, which sent a few to the bays for nothing.
--
-- The schedule is CLAUDE.md rule 15: a car goes to a service bay about once a quarter for scheduled work, and otherwise only for
-- a real fault. So maintenance falls due every 21,750 km and calibration every 1,280 hours of driving, 90 days at what a car drives over a week
-- of lab days (143 miles and 13.5 hours on a midweek day, 5% more on the average day of the week), and the tire rotation keeps its own quarter. (The engine's own
-- intervals, 6,520 to 9,492 km and 180 to 320 hours, bring a car in every 15 to 40 days; they are Chase's to set.) Every car
-- starts at its own drawn point in the quarter, the same point for all three jobs.
--
-- And one visit does the three: when one is due, another within a tenth of due is done with it.
--
-- The hour of upkeep can move by days and a repair cannot. So upkeep is also done ahead, in the last tenth of its interval (about 9 days), in an
-- empty service bay, when no car that needs a bay would wait for it: p4_bays.sql has the timetable. Work that has fallen due is done on
-- the car's next visit whatever the bays are doing, and a car out on the road is called home for it at any hour (rule 9).
--
-- The start is a depot that has worked this way for months, not a first day:
--   A car close to due has mostly had its upkeep already. Of the jobs in the first hundredth of that last tenth 68% are still to come at 450 cars,
--   77% at 650 and 85% at 750, of those in the third hundredth 4, 10 and 19%, and nearly none past the fifth (bays_alone.c; the table below).
--   (Counted before a bay needed 3 minutes to change cars and before each weekday had its own hours. Counted again with both: 69, 20 and 5% in the first three
--   hundredths at 425 cars and 71, 23 and 6% at 475, where the table gives 67, 18 and 4 and 69, 20 and 4. So the table stays.)
--   Cars carry small trouble codes. The engine calls a car in for a repair at its third (dtc_debt_threshold), and only a repair or the maintenance
--   clears them. Every lab car used to start with none, so no day ever showed such a repair. A car now starts with the codes it would have
--   gathered since its last maintenance or repair at the engine's own rate, 0.0444 a car a day (141 counted in 3,225 car-days: 0.0437), less
--   every third: 52% of the cars have none, 30% one and 18% two.
--   No car starts with an open fault. The twin's start gives 1 car in 200 one, 3 or 4 cars on every day tested, on top of the 3 to 6 that
--   break down during the 24 hours counted. In a depot that has been at work a broken car is repaired the same day, so the 12 hours before
--   the count begins make their own.
--   And 3 in 5 of the cars that start with worn tires keep them. The twin starts about 1 car in 100 worn and wears no tire during a run, so
--   the 24 hours counted had up to 5 new sets at 650 cars, against 3.3 for sets that last 28,000 miles at 143 miles a day. The 28,000 is AN
--   ASSUMPTION between two fleets' figures for electric cars, read 2026-12-30: 32,780 miles between replacements (Wheels, a U.S. fleet manager, 148,614
--   replacements 2015-2025, the electric ones the smaller part, https://www.wheels.com/public/?p=25980806) and 14,352 miles to the first one (Epyx, UK company
--   cars, as InsideEVs reports it, https://insideevs.com/features/815409/do-evs-wear-tires-quicker/). Neither page says whether that is one tire or four.
--
-- One random draw is off. When a walk-around was not sure that a sensor needed a clean, the twin drew "send it to a service bay for a
-- calibration" 3 times in 10 of what was left: 3 to 5 cars a day and a half that nothing had measured, and two of the six long waits. A
-- calibration comes on its schedule or with a fault (rule 15). The sensor clean itself is still done.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
WITH q AS (
  SELECT v.id, r.sim_run_id, r.sim_clock_start, r.random_seed AS seed,
         twin.ottoq_sim_seeded_random(r.random_seed, 'pmphase:' || v.id::text) AS x
    FROM public.vehicles v JOIN public.ottoq_sim_runs r ON r.depot_id = v.home_depot_id
   WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'),
left_to_do(fleet, share) AS (VALUES      -- the share of jobs still to come at each hundredth of the last tenth of the interval (bays_alone.c with long=1, the rules here)
  (350, ARRAY[.65,.16,.03,.01,0,0,0,0,0,0]), (450, ARRAY[.68,.19,.04,.01,0,0,0,0,0,0]), (550, ARRAY[.72,.23,.06,.02,0,0,0,0,0,0]), (600, ARRAY[.74,.26,.08,.02,.01,0,0,0,0,0]),
  (650, ARRAY[.77,.30,.10,.03,.01,0,0,0,0,0]), (700, ARRAY[.81,.36,.13,.05,.01,0,0,0,0,0]), (750, ARRAY[.85,.44,.19,.08,.03,.01,0,0,0,0]), (850, ARRAY[.98,.71,.46,.28,.15,.07,.03,.01,.01,0])),
n AS (SELECT LEAST(850, GREATEST(350, count(*)))::numeric AS cars FROM q),
s AS (SELECT g AS point, (SELECT l.share[g] + (h.share[g] - l.share[g]) * CASE WHEN h.fleet = l.fleet THEN 0 ELSE (n.cars - l.fleet) / (h.fleet - l.fleet) END
                            FROM left_to_do l, left_to_do h WHERE l.fleet = (SELECT max(fleet) FROM left_to_do WHERE fleet <= n.cars) AND h.fleet = (SELECT min(fleet) FROM left_to_do WHERE fleet >= n.cars)) AS share
        FROM n, generate_series(1, 10) g),
u AS (
  SELECT q.id, q.sim_run_id, q.sim_clock_start, q.seed,
         CASE WHEN x >= 0.9 AND twin.ottoq_sim_seeded_random(seed, 'pmdone:' || id::text) >= COALESCE(s.share, 0) THEN (x - 0.9) / 2 ELSE x END AS at
    FROM q LEFT JOIN s ON s.point = LEAST(10, 1 + floor((q.x - 0.9) * 100)::int)),
c AS (UPDATE public.vehicles v SET config = COALESCE(v.config, '{}'::jsonb) || '{"pm_interval_km": 21750, "calib_interval_h": 1280}'::jsonb FROM u WHERE v.id = u.id RETURNING 1),
p AS (UPDATE public.vehicle_need_profile n
         SET last_tire_rotation_at = u.sim_clock_start - make_interval(hours => (u.at * public.ottoq_tire_rotation_interval_h())::int),
             pm_interval_km = 21750, calib_interval_h = 1280, last_calibration_at = u.sim_clock_start - make_interval(hours => (u.at * 1280)::int)
        FROM u WHERE n.vehicle_id = u.id RETURNING 1),
codes AS (      -- as many as a Poisson draw gives for the days since the maintenance, or since a repair (0.0096 a car a day) if that was later, less every third
  SELECT u.id, (SELECT count(*) FROM (SELECT sum(exp(-l.l) * l.l ^ k / factorial(k)) OVER (ORDER BY k) AS upto FROM generate_series(0, 20) k) z
                 WHERE z.upto <= twin.ottoq_sim_seeded_random(u.seed, 'codes:' || u.id::text)) % 3 AS n, twin.ottoq_sim_seeded_random(u.seed, 'codegrade:' || u.id::text) AS g
    FROM u CROSS JOIN LATERAL (SELECT 0.0444 * LEAST(90 * u.at, -ln(GREATEST(0.000001, twin.ottoq_sim_seeded_random(u.seed, 'repaired:' || u.id::text))) / 0.0096)::numeric AS l) l)
INSERT INTO public.ottoq_vehicle_wear (vehicle_id, sim_run_id, drive_km_total, drive_hours_total, km_at_last_pm, hours_at_last_calibration, soil_index, open_dtc_count, worst_open_dtc_rank, last_advanced_tick, last_advanced_sim_clock)
SELECT u.id, u.sim_run_id, 0, 0, -round(u.at * 21750, 3), -round(u.at * 1280, 4), 0, c.n,
       CASE WHEN c.n = 0 THEN 99 WHEN c.g < 1 - 0.52 ^ c.n THEN 2 WHEN c.g < 1 - 0.22 ^ c.n THEN 3 ELSE 4 END,       -- of the small codes counted 48% were rank 2, 30% rank 3 and 22% rank 4
       -1, u.sim_clock_start FROM u JOIN codes c ON c.id = u.id
ON CONFLICT (vehicle_id, sim_run_id) DO UPDATE SET km_at_last_pm = EXCLUDED.km_at_last_pm, hours_at_last_calibration = EXCLUDED.hours_at_last_calibration,
  open_dtc_count = EXCLUDED.open_dtc_count, worst_open_dtc_rank = EXCLUDED.worst_open_dtc_rank;

-- the start's faults and tires (above)
UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99
  FROM public.vehicles v, public.ottoq_sim_runs r WHERE v.id = p.vehicle_id AND r.depot_id = v.home_depot_id AND r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous' AND p.worst_fault_severity <> 99;
UPDATE public.vehicle_need_profile p SET tire_tread_mm = 8.0
  FROM public.vehicles v, public.ottoq_sim_runs r WHERE v.id = p.vehicle_id AND r.depot_id = v.home_depot_id AND r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'
   AND public.ottoq_tire_replacement_due(p.tire_tread_mm) AND twin.ottoq_sim_seeded_random(r.random_seed, 'tiredone:' || v.id::text) < 0.4;
-- the twin takes that for new tires fitted this minute, and puts the old set in a rack
DELETE FROM public.ottoq_wheel_sets s USING public.vehicle_need_profile p, public.vehicles v, public.ottoq_sim_runs r
 WHERE v.id = s.vehicle_id AND p.vehicle_id = v.id AND r.depot_id = v.home_depot_id AND r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'
   AND p.tire_tread_mm = 8.0 AND twin.ottoq_sim_seeded_random(r.random_seed, 'tiredone:' || v.id::text) < 0.4;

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

-- ahead: the job of each car whose turn it is (p4_bays.sql). The engine's own check of a car that stands finished finds it and puts it on the visit
CREATE TABLE IF NOT EXISTS lab.upkeep_turn (sim_run_id uuid NOT NULL, vehicle_id uuid NOT NULL, pm boolean NOT NULL, calib boolean NOT NULL, at timestamptz NOT NULL, PRIMARY KEY (sim_run_id, vehicle_id));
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

-- no calibration by a random draw
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_visit_atoms'), 'ELSIF v_a->>''svc'' = ''sensor_clean'' THEN', 'ELSIF v_a->>''svc'' = ''sensor_clean'' AND false THEN');

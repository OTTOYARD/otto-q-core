-- P4, the two service bays. LAB ONLY; run after p4_upkeep.sql. Never applied to production.
--
-- What was wrong, found by an outside check of the four one-minute days that began at 00:36 UTC on 2026-12-30 (runs e7c980c3, ee18d13c,
-- fb02b9d0, e05d6a85):
--   A car left a service bay before the work in it could be done. The planner makes one step for each job, the bay was booked for the
--   first of them, and the bay's door then ticks off every job of the visit. On the 650-car day 33 stays had 2,087 minutes of work in
--   1,393 minutes, and 18 of them were too short for their jobs. So the bays looked emptier than they are and the next car's wait shorter.
--   And a bay stood empty for a car that was not ready yet, while a car that was ready waited beside it, 8 to 20 minutes at a time.
--
-- The rules here:
--   1. A stay is as long as the work in it. One technician does a car's jobs one after another, each with its own minutes from the visit;
--      the tire robot works beside the technician (or alone, when tires are all there is); worn brakes, renewed on a maintenance visit, come
--      last, 90 minutes with the robot's arms parked. The clock starts when the car takes the bay, whichever door seated it, as the twin
--      already times its washes (0746). A job found during the stay lengthens it. A technician's flag with no job on the visit keeps the
--      twin's own time.
--   2. No service bay is held for a car that is not ready. The first ready car in the twin's own order takes the first free bay. (Washes are
--      short and keep their holds.)
--   3. Upkeep that is not due yet is done ahead, in the last tenth of its interval (about 9 days), one job and one car at a time, the car
--      closest to due first: only on a car that stands finished at the depot, only when no car has service-bay work open, and only when riders
--      have all the cars they ask for. So a broken car finds at most one bay taken, for one job. Work that has fallen due is done on
--      the car's next visit whatever the bays are doing (rule 9), all of it in one stay.
--
-- What rule 3 is worth, in a calculation of the two bays alone over 60 days (about 4.8 repairs, 3.3 worn sets of tires, 0.5 body jobs and 14
-- upkeep jobs a day at 650 cars): with upkeep done only when due 16% of the service-bay jobs wait over 30 minutes, with rule 3 1%. At 750 cars
-- 1%, at 850 cars 8%: the two bays give out at about 800 cars.
CREATE OR REPLACE FUNCTION lab.bay_work(p_run uuid, p_car uuid) RETURNS numeric LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  WITH w AS (
    SELECT a->>'svc' AS svc, COALESCE(NULLIF(a->>'est_min', '')::numeric, c.est_min_default) AS m
      FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
      JOIN service_cadence_policy c ON c.svc = a->>'svc' AND c.is_active AND c.lane = 'service_bay'
     WHERE n.visit_id = (SELECT n2.visit_id FROM ottoq_visit_needs n2
                          WHERE n2.vehicle_id = p_car AND n2.sim_run_id = p_run AND n2.status IN ('open', 'in_progress')
                          ORDER BY n2.created_at DESC, n2.visit_key DESC LIMIT 1)
       AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
    UNION ALL      -- the job the seat was for, when it is on no visit (a tire job of a car that was here when the run began)
    SELECT c.svc, c.est_min_default FROM vehicles v JOIN service_cadence_policy c ON c.svc = v.config->'bay_need'->>'svc' AND c.is_active AND c.lane = 'service_bay'
     WHERE v.id = p_car
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                        WHERE n.vehicle_id = p_car AND n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND a->>'svc' = c.svc
                          AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')))
  SELECT GREATEST(sum(m) FILTER (WHERE svc NOT IN ('tire_replacement', 'tire_rotation')), sum(m) FILTER (WHERE svc IN ('tire_replacement', 'tire_rotation')))
         + CASE WHEN bool_or(svc = 'mechanical_pm') AND ottoq_brake_renewal_due((SELECT p.brake_wear_pct FROM vehicle_need_profile p WHERE p.vehicle_id = p_car))
                THEN ottoq_brake_job_minutes() ELSE 0 END
    FROM w
$f$;

-- 1. the stay
CREATE OR REPLACE FUNCTION lab.time_service_bays(p_run uuid, p_depot uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE r record; v_min numeric; v_end timestamptz; v_n int := 0;
BEGIN
  FOR r IN SELECT v.id, v.last_state_change AS seat, v.current_stall_id AS bay, v.config->>'service_ends_at' AS ends, v.config->'bay_need'->>'ends_at' AS need_ends
             FROM vehicles v
            WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND v.current_state = 'in_service_bay' AND v.last_state_change <= p_clock
              AND NOT COALESCE((v.config->>'service_done')::boolean, false)
            ORDER BY v.id LOOP
    v_min := lab.bay_work(p_run, r.id);
    CONTINUE WHEN COALESCE(v_min, 0) <= 0;
    v_end := r.seat + make_interval(secs => round(v_min * 60));
    CONTINUE WHEN r.ends IS NOT NULL AND r.ends::timestamptz = v_end;
    UPDATE vehicles
       SET config = jsonb_set(CASE WHEN jsonb_typeof(config->'bay_need') = 'object' AND r.need_ends IS NOT DISTINCT FROM r.ends
                                   THEN jsonb_set(config, '{bay_need,ends_at}', to_jsonb(v_end::text)) ELSE config END,
                              '{service_ends_at}', to_jsonb(v_end::text)) || jsonb_build_object('bay_work_min', v_min)
     WHERE id = r.id;
    UPDATE ottoq_stall_bookings SET during = tstzrange(lower(during), GREATEST(v_end, p_clock + interval '1 minute'), '[)')
     WHERE sim_run_id = p_run AND stall_id = r.bay AND vehicle_id = r.id AND state = 'active' AND lower(during) <= p_clock;
    UPDATE ottoq_itinerary_legs SET planned_end_sim = GREATEST(v_end, p_clock + interval '1 minute')
     WHERE sim_run_id = p_run AND vehicle_id = r.id AND leg_type = 'service' AND status = 'active' AND actual_end_sim IS NULL;
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END $f$;

-- 3. whose turn it is for upkeep that is not due yet: at most one car, for one job. lab.upkeep_here (p4_upkeep.sql) reads it, and the twin's own
-- check of a car that stands finished then puts the job on its visit
CREATE OR REPLACE FUNCTION lab.upkeep_next(p_run uuid, p_depot uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE t record; v_car uuid; v_pm numeric; v_calib numeric; v_state text;
BEGIN
  SELECT * INTO t FROM lab.upkeep_turn WHERE sim_run_id = p_run;
  IF FOUND THEN
    SELECT v.current_state::text, CASE WHEN t.pm THEN (w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0) ELSE (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0) END
      INTO v_state, v_pm
      FROM vehicles v JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_run JOIN vehicle_need_profile n ON n.vehicle_id = v.id WHERE v.id = t.vehicle_id;
    IF COALESCE(v_pm, 0) >= 0.9 AND v_state NOT IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot', 'offline', 'tow_requested', 'out_of_service') THEN RETURN 0; END IF;
    DELETE FROM lab.upkeep_turn WHERE sim_run_id = p_run;      -- the job is done, or the car has gone
  END IF;
  IF EXISTS (SELECT 1 FROM vehicles v WHERE v.home_depot_id = p_depot AND v.current_state = 'in_service_bay')
     OR EXISTS (SELECT 1 FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                 WHERE n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND a->>'requires_bay' = 'service_bay' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped'))
     OR (SELECT count(*) FROM vehicles v WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND v.current_state IN ('deployed', 'en_route_to_deployment')) < ottoq_deploy_target_now(p_run, p_depot, p_clock) THEN
    RETURN 0;
  END IF;
  SELECT v.id, (w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0), (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0)
    INTO v_car, v_pm, v_calib
    FROM vehicles v JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_run JOIN vehicle_need_profile n ON n.vehicle_id = v.id
   WHERE v.home_depot_id = p_depot AND v.category = 'autonomous'
     AND (v.current_state = 'staged_for_departure' OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step', 'ready') = 'ready'))
     AND GREATEST((w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0), (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0)) >= 0.9
   ORDER BY GREATEST((w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0), (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0)) DESC, v.id
   LIMIT 1;
  IF v_car IS NULL THEN RETURN 0; END IF;
  INSERT INTO lab.upkeep_turn (sim_run_id, vehicle_id, pm, calib, at) VALUES (p_run, v_car, COALESCE(v_pm, 0) > COALESCE(v_calib, 0), COALESCE(v_calib, 0) >= COALESCE(v_pm, 0), p_clock);
  INSERT INTO lab.upkeep_done_ahead (sim_run_id, vehicle_id, job, at, point) VALUES (p_run, v_car, CASE WHEN COALESCE(v_pm, 0) > COALESCE(v_calib, 0) THEN 'mechanical_pm' ELSE 'sensor_calibration' END, p_clock, round(GREATEST(v_pm, v_calib), 4));
  RETURN 1;
END $f$;
CREATE UNLOGGED TABLE IF NOT EXISTS lab.upkeep_done_ahead (sim_run_id uuid, vehicle_id uuid, job text, at timestamptz, point numeric);

SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_service_flow'),
  '  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;',
  '  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;
  PERFORM lab.time_service_bays(p_sim_run_id, p_depot_id, p_sim_clock_now);
  PERFORM lab.upkeep_next(p_sim_run_id, p_depot_id, p_sim_clock_now);');

-- 2. no service bay is held ahead: a car is seated when it is ready, by the twin's needs card or its service step
SELECT lab.swap(lab.fn('ottoq', 'ottoq_book_workflow_legs'),
  'IF v_leg.leg_type = ''service'' AND public.ottoq_wheel_set_waits(p_vehicle_id) THEN',
  'IF v_leg.leg_type = ''service'' THEN');

-- P4, the two service bays. LAB ONLY; run after p4_upkeep.sql. Never applied to production.
--
-- What was wrong, found by outside checks of the four one-minute days that began at 00:36 UTC on 2026-12-30 (runs e7c980c3, ee18d13c,
-- fb02b9d0, e05d6a85):
--   A car left a service bay before the work in it could be done. The planner makes one step for each job, the bay was booked for the
--   first of them, and the bay's door then ticks off every job of the visit. On the 650-car day 34 stays had 2,075 minutes of work in
--   1,495 minutes, and 15 of them were too short for their jobs. So the bays looked emptier than they are and the next car's wait shorter.
--   A bay stood empty for a car that was not ready yet, while a car that was ready waited beside it, 8 to 20 minutes at a time.
--   And of the 34 cars that needed a service bay that day 29 went to a charger first, also with a bay empty. Some of them then waited, an hour
--   and a half later, for a bay that had filled up.
--
-- The rules here:
--   1. A stay is as long as the work in it. One technician does a car's jobs one after another, each with its own minutes from the visit;
--      the tire robot works beside the technician (or alone, when tires are all there is); worn brakes, renewed on a maintenance visit, come
--      last, 90 minutes with the robot's arms parked. The clock starts when the car takes the bay, whichever door seated it, as the twin
--      already times its washes (0746). A job found during the stay lengthens it, a second breakdown in the bay too, though the visit holds one
--      repair only. A technician's flag with no job on the visit keeps the twin's own time.
--   2. No service bay is held for a car that is not ready. The first ready car in the twin's own order takes the first free bay. (Washes are
--      short and keep their holds.)
--   3. A car that needs a service bay and finds one empty when it arrives takes it, and charges afterwards. If none is empty it charges first.
--   4. Upkeep that is not due yet is done ahead, in the last tenth of its interval (about 9 days), by a timetable. A job goes into an empty bay,
--      on a car that stands finished, the car closest to due first, when no car already known to need a bay would start more than a minute
--      later because of it, and when riders have all the cars they ask for without it. The cars known are those driving home, at the gate, on
--      a post, in a wash or waiting, each with the minute it will be ready and the length of its work. One job at a time for one car. Work
--      that has fallen due is done on the car's next visit whatever the bays are doing (rule 9), all of it in one stay. Ahead of time the two jobs of a car
--      may take two visits.
--      Until 2026-12-30 upkeep went ahead only while no car anywhere had service-bay work open. A checker showed that this shuts too long:
--      at 650 cars most upkeep then fell due after all.
--   5. A car in need of a service bay is not sent to a wash first while a bay it can use stands empty, and a car that broke down inside the
--      depot is never passed over because a deep clean is still open on its visit. (Four of five broken cars had been washed before their
--      repair, and one kind of car could never have been let in at all: see the notes at the swaps below.)
--
--   6. A third small trouble code sends a car to a service bay (dtc_debt_threshold), and it calls the car at once, as in the twin: a need is a need once it is due
--      (CLAUDE.md, rule 9). Rules 6 to 9 let such a car work on until a bay would be open for it, for 240 minutes at most (lab_code_wait_min; 0 from rules 10).
--   7. A bay needs 3 minutes to change cars: one out, the next one in and lifted. The twin gave it none (69 of 73 changes on three days took 0 or 1 minute). Assumed.
--
-- What they are worth: bays_alone.c plays the two bays alone over 2,000 days, with the engine's own rates of repairs and small trouble codes, repairs of 30 to 119
-- minutes of which 8 in 100 are done twice, the worn tires of p4_upkeep.sql, a collision for one car in 700 a day, 3 minutes to change cars in a bay, and the riders
-- of each day of the week (sweeps/bays_alone.txt has every run). Of the jobs that come by themselves, this many in 100 wait over 30 minutes:
--     cars                                                        350   400   450   500   550   600   650
--     upkeep only when it is due, charge first                   13.4  18.3  23.5  28.7  34.1  41.9  49.5
--     the timetable, charge first                                 5.0   6.8   8.3  11.0  12.7  16.1  19.4
--     the timetable and an empty bay first (here)                 2.2   2.9   4.0   5.6   7.4   9.0  11.9
--     the same, and the third small code by appointment           1.4   2.1   2.3   3.5   4.1   5.0   6.5
-- So by the pass mark (95 in 100 within 30 minutes) two bays hold to about 480 cars, and the chargers to 450. The margin is thin, and what makes it is assumed: the
-- length of a repair, and technicians day and night. At 450 cars 4.0 in 100 wait. It is 7.8 if a repair takes 90 minutes on average and not 75, 6.2 if every job
-- takes a tenth longer, 13.9 if one repair in ten takes 6 hours more, and 9.1 if repairs come twice as often. With technicians from 6 AM to 10 PM only 20.8 in 100
-- wait at 150 cars already. A third bay leaves much more room: 0.8 in 100 at 600 cars.
-- The largest single load that the owner can choose about is the small trouble codes. A third one sends a car to a bay, by the engine's rule; if it did not, 1.1 in
-- 100 would wait at 450 cars. And a car works on with one or two of them, also by the engine's rule. If no car may leave with one open, two bays hold to about 220
-- cars, and to about 350 if only the moderate ones count. That is the owner's to say (TO_PRODUCTION.md, row 12).

-- the cars whose set of wheels a technician rolled over to the other bay (p4_racks.sql)
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE TABLE IF NOT EXISTS lab.set_carried (sim_run_id uuid, vehicle_id uuid, at timestamptz, PRIMARY KEY (sim_run_id, vehicle_id));

-- the minutes of service-bay work a car has open. p_seated: it stands in the bay
CREATE OR REPLACE FUNCTION lab.bay_work(p_run uuid, p_car uuid, p_seated boolean) RETURNS numeric LANGUAGE sql STABLE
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
     WHERE p_seated AND v.id = p_car
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                        WHERE n.vehicle_id = p_car AND n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND a->>'svc' = c.svc
                          AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')))
  SELECT GREATEST(sum(m) FILTER (WHERE svc NOT IN ('tire_replacement', 'tire_rotation')), sum(m) FILTER (WHERE svc IN ('tire_replacement', 'tire_rotation'))
                    + CASE WHEN bool_or(svc = 'tire_replacement') AND EXISTS (SELECT 1 FROM lab.set_carried k WHERE k.sim_run_id = p_run AND k.vehicle_id = p_car) THEN 10 ELSE 0 END)
         + CASE WHEN bool_or(svc = 'mechanical_pm') AND ottoq_brake_renewal_due((SELECT p.brake_wear_pct FROM vehicle_need_profile p WHERE p.vehicle_id = p_car))
                THEN ottoq_brake_job_minutes() ELSE 0 END
         + CASE WHEN count(*) > 0 THEN 3 ELSE 0 END      -- one car out, the next one in and lifted: the twin gave that no time at all. Assumed
    FROM w
$f$;

-- 1. the stay
CREATE OR REPLACE FUNCTION lab.time_service_bays(p_run uuid, p_depot uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE r record; v_min numeric; v_first numeric; v_end timestamptz; v_n int := 0;
BEGIN
  FOR r IN SELECT v.id, v.last_state_change AS seat, v.current_stall_id AS bay, v.config->>'service_ends_at' AS ends, v.config->'bay_need'->>'ends_at' AS need_ends,
                  v.config->'lab_bay' AS had, ottoq_vehicle_fault_open(v.config) AND (v.config->'exception'->>'flagged_at')::timestamptz > v.last_state_change AS broke_here
             FROM vehicles v
            WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND v.current_state = 'in_service_bay' AND v.last_state_change <= p_clock
              AND NOT COALESCE((v.config->>'service_done')::boolean, false)
            ORDER BY v.id LOOP
    v_min := lab.bay_work(p_run, r.id, true);
    CONTINUE WHEN COALESCE(v_min, 0) <= 0;
    v_first := CASE WHEN (r.had->>'seat')::timestamptz = r.seat THEN (r.had->>'min')::numeric ELSE v_min END;      -- what it came in with
    IF r.broke_here THEN v_min := GREATEST(v_min, v_first + (SELECT c.est_min_default FROM service_cadence_policy c WHERE c.svc = 'fault_repair' AND c.is_active LIMIT 1)); END IF;
    v_end := r.seat + make_interval(secs => round(v_min * 60));
    CONTINUE WHEN r.ends IS NOT NULL AND r.ends::timestamptz = v_end;
    UPDATE vehicles
       SET config = jsonb_set(CASE WHEN jsonb_typeof(config->'bay_need') = 'object' AND r.need_ends IS NOT DISTINCT FROM r.ends
                                   THEN jsonb_set(config, '{bay_need,ends_at}', to_jsonb(v_end::text)) ELSE config END,
                              '{service_ends_at}', to_jsonb(v_end::text)) || jsonb_build_object('bay_work_min', v_min, 'lab_bay', jsonb_build_object('seat', r.seat, 'min', v_first))
     WHERE id = r.id;
    UPDATE ottoq_stall_bookings SET during = tstzrange(lower(during), GREATEST(v_end, p_clock + interval '1 minute'), '[)')
     WHERE sim_run_id = p_run AND stall_id = r.bay AND vehicle_id = r.id AND state = 'active' AND lower(during) <= p_clock;
    UPDATE ottoq_itinerary_legs SET planned_end_sim = GREATEST(v_end, p_clock + interval '1 minute')
     WHERE sim_run_id = p_run AND vehicle_id = r.id AND leg_type = 'service' AND status = 'active' AND actual_end_sim IS NULL;
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END $f$;

-- an empty service bay that a car with work for it can take now
CREATE OR REPLACE FUNCTION lab.bay_open_for(p_run uuid, p_depot uuid, p_car uuid) RETURNS boolean LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
BEGIN
  RETURN COALESCE(lab.bay_work(p_run, p_car, false), 0) > 0 AND NOT ottoq_wheel_set_waits(p_car)
     AND EXISTS (SELECT 1 FROM stalls s WHERE s.depot_id = p_depot AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed')
                    AND s.current_vehicle_id IS NULL AND ottoq_wheel_wall_admits(p_car, s.id));
END $f$;

-- 3. an empty bay before the charge. True for a car at the gate, or staged in the last ten minutes, that has work for a service bay while one
-- stands empty that no car ahead of it will take. The step that gives out posts then passes it over and the service step seats it, a minute
-- later. The post it was promised goes back to the line; when it leaves the bay it stands in the line for a post by its arrival, behind the cars that
-- were promised one meanwhile (the longest such wait on four days was 18 minutes)
CREATE OR REPLACE FUNCTION lab.bay_first(p_run uuid, p_depot uuid, p_car uuid, p_clock timestamptz) RETURNS boolean LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_state text; v_since timestamptz; v_bays int; v_empty int; v_ahead int;
BEGIN
  IF COALESCE(lab.bay_work(p_run, p_car, false), 0) <= 0 OR ottoq_wheel_set_waits(p_car) THEN RETURN false; END IF;
  SELECT v.current_state::text, v.last_state_change INTO v_state, v_since FROM vehicles v WHERE v.id = p_car;
  IF v_state NOT IN ('arrived_at_gate', 'staged_awaiting_service') OR v_since < p_clock - interval '12 minutes' THEN RETURN false; END IF;
  SELECT count(*), count(*) FILTER (WHERE s.current_vehicle_id IS NULL) INTO v_bays, v_empty
    FROM stalls s WHERE s.depot_id = p_depot AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed');
  v_empty := LEAST(v_empty, ottoq_sim_lane_capacity(p_run, 'service_staff', v_bays) - (v_bays - v_empty));
  IF v_empty <= 0 THEN RETURN false; END IF;
  SELECT count(*) INTO v_ahead
    FROM vehicles v LEFT JOIN stalls s ON s.id = v.current_stall_id
   WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND v.id <> p_car AND s.stall_type::text IS DISTINCT FROM 'service_bay'
     AND (v.current_state = 'charge_complete_holding'
          OR (v.current_state = 'staged_awaiting_service' AND (v_state = 'arrived_at_gate' OR (v.last_state_change, v.id) < (v_since, p_car)))
          OR (v.current_state = 'arrived_at_gate' AND v_state = 'arrived_at_gate' AND (v.last_state_change, v.id) < (v_since, p_car)))
     AND COALESCE(lab.bay_work(p_run, v.id, false), 0) > 0 AND NOT ottoq_wheel_set_waits(v.id);
  IF v_empty - v_ahead <= 0 THEN RETURN false; END IF;
  -- its wheels stand by the other bay: worth staying for when they can be rolled over (p4_racks.sql) or that bay is free within ten minutes
  IF NOT EXISTS (SELECT 1 FROM stalls s LEFT JOIN vehicles w ON w.id = s.current_vehicle_id
                  WHERE s.depot_id = p_depot AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed')
                    AND CASE WHEN ottoq_wheel_wall_admits(p_car, s.id) THEN w.id IS NULL OR (w.config->>'service_ends_at')::timestamptz <= p_clock + interval '10 minutes'
                             ELSE w.id IS NULL AND (SELECT count(*) FROM ottoq_wheel_sets x WHERE x.wall_stall_id = s.id AND x.kind = 'new' AND x.state = 'in_wall')
                                                   < (SELECT ww.new_set_cells FROM ottoq_wheel_walls ww WHERE ww.stall_id = s.id) END) THEN RETURN false; END IF;
  UPDATE stalls SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
   WHERE depot_id = p_depot AND reserved_by = p_car AND current_vehicle_id IS NULL AND stall_kind = 'charging';
  UPDATE ottoq_stall_bookings SET state = 'released', released_at = p_clock, release_reason = 'lab: the car takes an empty service bay first'
   WHERE sim_run_id = p_run AND vehicle_id = p_car AND state = 'held' AND purpose IN ('charge_dcfc', 'charge_l2');
  RETURN true;
END $f$;
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'),
  '    v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
',
  '    IF lab.bay_first(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock) THEN
      v_proposal := jsonb_build_object(''abstain'', true, ''reason'', ''takes_an_empty_service_bay_before_its_charge'');
    ELSE
      v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
    END IF;
');
--    with a post free the twin gives a car at the gate no staging place, because it means to send it to that post
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'),
  '            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
',
  '            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
            IF v_proposal->>''reason'' = ''takes_an_empty_service_bay_before_its_charge'' AND v_disp->>''action'' = ''proceed_to_charge'' THEN
              v_disp := jsonb_build_object(''action'', ''temp_stage_await_resource'', ''stage_from'', v_clock, ''stage_until'', v_clock + interval ''15 minutes'');
            END IF;
');
--    and a wash it also owes does not go first, nor keep it out of the service bay. A car that broke down inside the depot with a deep clean still
--    open was let in by no door at all once no bay was held ahead: the service step passed it over for the clean, and the post that does the clean
--    takes no broken car
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'),
  '             AND NOT (p.lane = ''service_bay'' AND public.ottoq_wheel_set_waits(k.vehicle_id))',
  '             AND NOT (p.lane = ''service_bay'' AND public.ottoq_wheel_set_waits(k.vehicle_id))
             AND NOT (p.lane IN (''wash_bay'', ''detail'') AND lab.bay_open_for(p_sim_run_id, v_depot, k.vehicle_id))');
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'),
  '                          AND a->>''svc'' IN (''exterior_wash'',''interior_deep_clean'')
                          AND COALESCE(a->>''must_do'',''false'') = ''true''',
  '                          AND a->>''svc'' IN (''exterior_wash'',''interior_deep_clean'')
                          AND COALESCE(lab.bay_work(p_sim_run_id, v.id, false), 0) = 0
                          AND COALESCE(a->>''must_do'',''false'') = ''true''');

--    the service step reads the 40 cars that have stood longest, and a car that waits for a post is among them. With 60 to 120 cars home at once a broken
--    car behind them would not be seen while a bay stands empty: read the whole yard (at most 136 cars). It never passed 40 on a measured normal day
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'),
  '                                   AND a2->>''svc'' IN (''tire_replacement'',''tire_rotation'')
                                   AND COALESCE(a2->>''status'',''pending'') NOT IN (''done'',''cancelled'',''skipped'')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 40',
  '                                   AND a2->>''svc'' IN (''tire_replacement'',''tire_rotation'')
                                   AND COALESCE(a2->>''status'',''pending'') NOT IN (''done'',''cancelled'',''skipped'')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 140');

-- 4. the timetable. Would a job of p_work minutes that is ready in p_at minutes start at once, and make no car already known to need a bay start more
-- than a minute later? The cars known are those driving home, at the gate, on a post, in a wash or waiting, each with the minute it will be ready
-- and the length of its work. They take the bays in the order they will be ready, with this job and without it
CREATE OR REPLACE FUNCTION lab.bay_timetable(p_run uuid, p_depot uuid, p_clock timestamptz, p_at float8, p_work float8) RETURNS boolean LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE r record; v_with float8[] := '{}'; v_without float8[]; v_n int; k1 int; k2 int; v_slow float8; v_a float8; v_b float8;
BEGIN
  FOR r IN SELECT v.id AS car, (v.config->>'service_ends_at')::timestamptz AS ends
             FROM stalls s LEFT JOIN vehicles v ON v.id = s.current_vehicle_id
            WHERE s.depot_id = p_depot AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed') ORDER BY s.id LOOP
    v_with := v_with || CASE WHEN r.car IS NULL THEN 0 ELSE GREATEST(1, COALESCE(EXTRACT(EPOCH FROM (r.ends - p_clock)) / 60.0, lab.bay_work(p_run, r.car, true), 60)) END::float8;
  END LOOP;
  v_n := COALESCE(array_length(v_with, 1), 0);
  IF v_n = 0 THEN RETURN false; END IF;
  v_without := v_with; v_slow := lab.charge_slow(ottoq_sim_site_ambient_c(p_run, p_clock));
  FOR r IN
    SELECT q.car, GREATEST(0, q.ready)::float8 AS ready, q.work::float8 AS work FROM (
      SELECT v.id AS car, COALESCE(lab.bay_work(p_run, v.id, false), k.turn_min) AS work,
             CASE WHEN v.current_state = 'en_route_to_depot'
                    THEN (SELECT EXTRACT(EPOCH FROM (d.returning_started_at - p_clock)) / 60.0 + COALESCE(d.return_eta_minutes, 30) FROM ottoq_vehicle_dispatches d
                           WHERE d.vehicle_id = v.id AND d.sim_run_id = p_run AND d.status = 'returning' ORDER BY d.returning_started_at DESC LIMIT 1)
                  WHEN v.current_state IN ('charging_dcfc', 'charging_l2')
                    THEN lab.charge_min(c.post_min, v.current_soc::float8, ottoq_effective_target_soc_at(v.id, p_clock)::float8) * v_slow + 1      -- from the end of a charge to ready: 0 minutes in the median of four days
                  WHEN v.current_state IN ('in_wash_bay', 'in_detail_bay') THEN EXTRACT(EPOCH FROM ((v.config->>'service_ends_at')::timestamptz - p_clock)) / 60.0
                  WHEN v.current_state IN ('tow_requested', 'emergency_staged') THEN EXTRACT(EPOCH FROM (v.last_state_change - p_clock)) / 60.0 + 25
                  WHEN ottoq_wheel_set_waits(v.id) THEN 15 ELSE 0 END AS ready
        FROM (SELECT z.car, max(z.turn_min) AS turn_min FROM (
                SELECT n.vehicle_id AS car, NULL::numeric AS turn_min
                  FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a JOIN service_cadence_policy p ON p.svc = a->>'svc' AND p.is_active AND p.lane = 'service_bay'
                 WHERE n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
                UNION ALL SELECT t.vehicle_id, CASE WHEN t.pm THEN 40 ELSE 60 END FROM lab.upkeep_turn t WHERE t.sim_run_id = p_run) z GROUP BY z.car) k
        JOIN vehicles v ON v.id = k.car LEFT JOIN stalls s ON s.id = v.current_stall_id LEFT JOIN lab.car c ON c.vehicle_id = v.id
       WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND s.stall_type::text IS DISTINCT FROM 'service_bay'
         AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'in_service_bay', 'out_of_service')
      UNION ALL SELECT NULL::uuid, p_work, p_at) q
     WHERE q.work > 0 ORDER BY 2, q.car NULLS FIRST
  LOOP
    k1 := 1; k2 := 1;
    FOR i IN 2..v_n LOOP IF v_with[i] < v_with[k1] THEN k1 := i; END IF; IF v_without[i] < v_without[k2] THEN k2 := i; END IF; END LOOP;
    v_a := GREATEST(v_with[k1], r.ready);
    IF r.car IS NULL THEN                                                      -- the job itself
      IF v_a > r.ready + 1 THEN RETURN false; END IF;
      v_with[k1] := v_a + r.work; CONTINUE;
    END IF;
    v_b := GREATEST(v_without[k2], r.ready);
    IF v_a > v_b + 1 THEN RETURN false; END IF;
    v_with[k1] := v_a + r.work; v_without[k2] := v_b + r.work;
  END LOOP;
  RETURN true;
END $f$;

-- upkeep ahead. At most one car a tick is given a turn, for one job. lab.upkeep_here (p4_upkeep.sql) reads it, and the twin's own check of a
-- car that stands finished then puts the job on its visit
CREATE TABLE IF NOT EXISTS lab.upkeep_done_ahead (sim_run_id uuid, vehicle_id uuid, job text, at timestamptz, point numeric);
CREATE OR REPLACE FUNCTION lab.upkeep_next(p_run uuid, p_depot uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_car uuid; v_pm numeric; v_calib numeric; v_job float8; v_n int; v_empty int;
BEGIN
  DELETE FROM lab.upkeep_turn t USING vehicles v, ottoq_vehicle_wear w, vehicle_need_profile n                   -- the job is done, or the car has gone
   WHERE t.sim_run_id = p_run AND v.id = t.vehicle_id AND w.vehicle_id = v.id AND w.sim_run_id = p_run AND n.vehicle_id = v.id
     AND (v.current_state::text IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot', 'offline', 'tow_requested', 'out_of_service')
          OR COALESCE(CASE WHEN t.pm THEN (w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0)
                           ELSE (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0) END, 0) < 0.9);
  SELECT count(*), count(*) FILTER (WHERE s.current_vehicle_id IS NULL) INTO v_n, v_empty
    FROM stalls s WHERE s.depot_id = p_depot AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed');
  IF v_empty = 0 OR v_n - v_empty >= ottoq_sim_lane_capacity(p_run, 'service_staff', v_n) THEN RETURN 0; END IF;
  -- the finished car closest to due
  SELECT v.id, x.pm, x.calib INTO v_car, v_pm, v_calib
    FROM vehicles v JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_run JOIN vehicle_need_profile n ON n.vehicle_id = v.id
    CROSS JOIN LATERAL (SELECT COALESCE((w.drive_km_total - w.km_at_last_pm) / NULLIF(n.pm_interval_km, 0), 0) AS pm,
                               COALESCE((w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(n.calib_interval_h, 0), 0) AS calib) x
   WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND GREATEST(x.pm, x.calib) >= 0.9
     AND (v.current_state = 'staged_for_departure' OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step', 'ready') = 'ready'))
     AND NOT EXISTS (SELECT 1 FROM lab.upkeep_turn t WHERE t.sim_run_id = p_run AND t.vehicle_id = v.id)
     AND COALESCE(lab.bay_work(p_run, v.id, false), 0) = 0
   ORDER BY GREATEST(x.pm, x.calib) DESC, v.id LIMIT 1;
  IF v_car IS NULL
     OR (SELECT count(*) FROM vehicles v WHERE v.home_depot_id = p_depot AND v.category = 'autonomous' AND v.id <> v_car
            AND v.current_state IN ('deployed', 'en_route_to_deployment', 'staged_for_departure')) < ottoq_deploy_target_now(p_run, p_depot, p_clock) THEN RETURN 0; END IF;
  SELECT c.est_min_default + CASE WHEN v_pm > v_calib AND ottoq_brake_renewal_due((SELECT p.brake_wear_pct FROM vehicle_need_profile p WHERE p.vehicle_id = v_car))
                                  THEN ottoq_brake_job_minutes() ELSE 0 END
    INTO v_job FROM service_cadence_policy c WHERE c.svc = CASE WHEN v_pm > v_calib THEN 'mechanical_pm' ELSE 'sensor_calibration' END AND c.is_active;
  IF NOT lab.bay_timetable(p_run, p_depot, p_clock, 0, v_job) THEN RETURN 0; END IF;
  INSERT INTO lab.upkeep_turn (sim_run_id, vehicle_id, pm, calib, at) VALUES (p_run, v_car, v_pm > v_calib, v_calib >= v_pm, p_clock);
  INSERT INTO lab.upkeep_done_ahead (sim_run_id, vehicle_id, job, at, point) VALUES (p_run, v_car, CASE WHEN v_pm > v_calib THEN 'mechanical_pm' ELSE 'sensor_calibration' END, p_clock, round(GREATEST(v_pm, v_calib), 4));
  RETURN 1;
END $f$;

-- 6. a third small trouble code. The engine calls the car home at once, whatever the bays are doing, and so do these files (lab_code_wait_min 0). Above 0 the
-- car goes on working until a bay will stand empty when it gets there and no car known to need one would wait for it, by the same timetable; after
-- lab_code_wait_min minutes it is called in any case. The car with the code that is oldest goes first, one call a tick. Serious codes (rank 0 and 1) call at
-- once either way. A car that comes home for another reason in the meantime has its repair on that visit (p4_traps.sql)
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES
  ('lab_code_wait_min', 'LAB: the longest a car with a third small trouble code works on until a service bay is open for it; 0 = called at once, as in the twin.', 0, 0, 2880, 'lab.codes_next, lab.code_called')
ON CONFLICT (param_key) DO NOTHING;
CREATE TABLE IF NOT EXISTS lab.code_call (sim_run_id uuid NOT NULL, vehicle_id uuid NOT NULL, since timestamptz NOT NULL, called_at timestamptz, waited_out boolean, PRIMARY KEY (sim_run_id, vehicle_id));
CREATE OR REPLACE FUNCTION lab.codes_next(p_run uuid, p_depot uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_debt int := ottoq_policy_get(p_run, 'dtc_debt_threshold', 3)::int; v_most float8 := ottoq_policy_get(p_run, 'lab_code_wait_min', 0); r record; v_out boolean; v_drive float8;
BEGIN
  IF v_most <= 0 THEN RETURN 0; END IF;
  DELETE FROM lab.code_call c USING ottoq_vehicle_wear w WHERE c.sim_run_id = p_run AND w.sim_run_id = p_run AND w.vehicle_id = c.vehicle_id AND COALESCE(w.open_dtc_count, 0) < v_debt;      -- repaired
  INSERT INTO lab.code_call (sim_run_id, vehicle_id, since)
  SELECT p_run, w.vehicle_id, p_clock FROM ottoq_vehicle_wear w JOIN vehicles v ON v.id = w.vehicle_id
   WHERE w.sim_run_id = p_run AND w.open_dtc_count >= v_debt AND COALESCE(w.worst_open_dtc_rank, 99) > 1 AND v.current_state = 'deployed'
  ON CONFLICT DO NOTHING;
  SELECT c.vehicle_id, c.since INTO r FROM lab.code_call c JOIN vehicles v ON v.id = c.vehicle_id
   WHERE c.sim_run_id = p_run AND c.called_at IS NULL AND v.current_state = 'deployed' ORDER BY c.since, c.vehicle_id LIMIT 1;
  IF NOT FOUND THEN RETURN 0; END IF;
  v_out := r.since <= p_clock - make_interval(secs => v_most * 60);
  v_drive := COALESCE(ottoq_computed_eta_minutes(r.vehicle_id, p_depot, p_run, p_clock), 20)
             + lab.finish_ride_min(p_run, r.vehicle_id, p_clock, lab.working(p_run, r.vehicle_id, p_clock, lab.work_share(p_run, p_clock)));
  IF NOT v_out AND NOT lab.bay_timetable(p_run, p_depot, p_clock, v_drive, 75) THEN RETURN 0; END IF;                  -- a called repair takes 74.5 minutes on average
  UPDATE lab.code_call SET called_at = p_clock, waited_out = v_out WHERE sim_run_id = p_run AND vehicle_id = r.vehicle_id;
  RETURN 1;
END $f$;
CREATE OR REPLACE FUNCTION lab.code_called(p_run uuid, p_car uuid) RETURNS boolean LANGUAGE sql STABLE AS $f$
  SELECT public.ottoq_policy_get(p_run, 'lab_code_wait_min', 0) <= 0 OR EXISTS (SELECT 1 FROM lab.code_call c WHERE c.sim_run_id = p_run AND c.vehicle_id = p_car AND c.called_at IS NOT NULL)
$f$;
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  'IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt THEN',
  'IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR (COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt AND lab.code_called(p_sim_run_id, p_vehicle_id)) THEN');

SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_service_flow'),
  '  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;',
  '  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;
  PERFORM lab.time_service_bays(p_sim_run_id, p_depot_id, p_sim_clock_now);
  PERFORM lab.upkeep_next(p_sim_run_id, p_depot_id, p_sim_clock_now);
  PERFORM lab.codes_next(p_sim_run_id, p_depot_id, p_sim_clock_now);');

-- 2. no service bay is held ahead: a car is seated when it is ready, by the twin's needs card or its service step
SELECT lab.swap(lab.fn('ottoq', 'ottoq_book_workflow_legs'),
  'IF v_leg.leg_type = ''service'' AND public.ottoq_wheel_set_waits(p_vehicle_id) THEN',
  'IF v_leg.leg_type = ''service'' THEN');
SELECT lab.swap(lab.fn('ottoq', 'ottoq_book_workflow_legs'),
  '''stall_type'', v_want_type, ''reason'', ''wheel_set_not_in_wall'');',
  '''stall_type'', v_want_type, ''reason'', CASE WHEN public.ottoq_wheel_set_waits(p_vehicle_id) THEN ''wheel_set_not_in_wall'' ELSE ''no_service_bay_is_held_ahead'' END);');

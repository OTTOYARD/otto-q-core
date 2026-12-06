-- 0508  **A car leaves only when every need its needs card has found is met (0869), seen on a demo run: of 50 cars that
--        left, none left with a need open. 23 had their software update first, 14 a wash, 14 a deep clean and 8 a
--        lost-item pickup. The wash bays were full, and a car can wait most of a run for one (G568).**
--        Production database, 2026-12-06 17:24 UTC to 17:40 UTC (11:24 AM to 11:40 AM CT). Rule 8: the twin depot.
--        Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One seed:
--        readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0869 (ledger 20261206172304, 11:23 AM CT), on Chase's words of 2026-12-06: a service the needs card grades due is
--   must-do, not only once it is overdue or critical (washes, deep cleans, maintenance on its km, calibration on its
--   hours), and a software update is must-do whenever the car is behind its target version. Sensor health (G559) and
--   brake wear under critical (G556) stay out, because no service in the twin clears them. The twin's arrival observer
--   raises an update from the car's own version, not from a fleet-wide daily wave. 0866's machinery does the rest.
--
-- ══ (2) THE RUN: 428bff0d-f878-4aea-9fd0-cfadb281c9df ══════════════════════════════
--
--   Started as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL) at
--   17:24:20 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 5462700184570242616. Stopped through
--   public.ottoq_sim_stop_and_reset at 17:35:24 UTC, after 134 ticks, at sim 15:27 (start 14:00). Compared with
--   b7f4f22f, the run before 0869 (same scenario, about the same length, another seed), over each run's first 84
--   sim-minutes:
--
--                                                            b7f4f22f (before)   428bff0d (after)
--     cars that left                                                55                  50
--     gate.departed_with_open_work                                   0                   0
--     washes (bookings on the 3 wash bays)                          27                  31
--     wash bays booked, minutes of 84 (each bay)               71 to 74            80 to 83
--     seated washes, wait in staging: median / p90 / max    9.3 / 27.5 / 42.7   9.5 / 34.5 / 73.4 min
--     cars still waiting for a wash at minute 84                     3                   6
--       their waits so far (minutes)                          76, 10, 7      84, 20, 19, 7, 5, 3
--     cars in a service bay                                          2                   1  (a worn tire; rule 15)
--
--   - EVERY NEED MET BEFORE LEAVING, counted by car across every visit of the run:
--       software_update      45 cars needed one: 37 done; 23 left, every one after its update.
--       exterior_wash        51 cars: 30 washed; 14 left, every one after its wash.
--       interior_deep_clean  39 cars: 25 done; 14 left, every one after.
--       item_retrieval       17 cars: 16 done; 8 left, every one after.
--     None of the 50 cars that left is on a version older than its target at the stop. 29 visits were opened by the
--     needs card. No maintenance, calibration or fault repair was owed on this run, so the service-bay path of (1)
--     was seen only in 0869's probe (D and E held, each given its service on its visit).
--   - AT SIM 15:24, the 18 cars staged to leave were all departure-clear: none was waiting on a need.
--   - TICK COST. p50 1,410 ms and p95 2,059 ms over the first 115 ticks, against 1,211 and 1,703 on b7f4f22f (16%
--     more at the median). 818f096f read 1,249 and 1,710. Different seeds, and the wash line was fuller; not attributed.
--
-- ══ (3) G568: THE BAY LINE HAS NO WAIT FLOOR, SO A CAR CAN WAIT A WHOLE RUN FOR A WASH ═══
--
--   Car 0cb0532c began the run staged to leave at 99%. In the run's first second the departure recheck sent it back
--   for its due wash (staged_awaiting_service, need_deploy), and it was still waiting 87 minutes later, at the stop,
--   while 31 other cars were washed. The decide tick's bay section (5) orders the line by the uptime-first key, which
--   is NULL with bay_order_uptime_first off (it is off at the twin depot), then by overall urgency, work already
--   started, minutes to deploy and open must-do minutes. Nothing in that order grows with the wait, so a car whose
--   card reads only due is seated behind every car rated overdue or critical, for as long as such cars keep arriving.
--   The run before 0869 had the same thing at a smaller scale (one car at 76 minutes). 0869 put the due washes into
--   the line, so the line is longer: 6 cars waiting at the stop against 3.
--   Rule 9 holds: the car was not released with its wash open. The cost is that car's uptime, for a 9-minute wash.
--   0747 (G461) built the order Chase set on 2026-10-17: a safety emergency first, then any car past a 90-minute wait
--   floor (longest first), then work already started, then the car that rejoins service soonest. It was held off on
--   2026-10-20 (0459 §4) on the busy day's numbers (11 fewer cars served, a maintenance median of 165 -> 403 minutes),
--   read on a busy day whose service-bay line was the simulator's own (rule 15, G550: 112 maintenance visits on 2
--   bays). That reason is out of date; switching the order on, or a floor of its own for the wash line, is Chase's
--   decision (rule 12). Nothing changed here.
--
-- ══ (4) THE READS ══════════════════════════════════════════════════════════════════
--
-- every need met before the car left: by service, cars, done, left, and left before done (the run's id in place of :run)
WITH r AS (SELECT sim_run_id, sim_clock_start FROM ottoq_sim_runs WHERE sim_run_id = :run),
at AS (SELECT v.vehicle_id, x->>'svc' AS svc, x->>'status' AS st, (x->>'done_at')::timestamptz AS done_at,
              COALESCE((x->>'must_do')::boolean, false) AS must
         FROM r, ottoq_visit_needs v CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x
        WHERE v.sim_run_id = r.sim_run_id
          AND x->>'svc' IN ('exterior_wash','interior_deep_clean','software_update','mechanical_pm','sensor_calibration',
                            'fault_repair','item_retrieval')),
per AS (SELECT at.svc, at.vehicle_id, bool_or(at.must) AS any_must, min(at.done_at) FILTER (WHERE at.st = 'done') AS done_at,
               (SELECT min(d.dispatched_at) FROM ottoq_vehicle_dispatches d, r
                 WHERE d.vehicle_id = at.vehicle_id AND d.sim_run_id = r.sim_run_id
                   AND d.dispatched_at > r.sim_clock_start + interval '1 minute') AS first_left
          FROM at GROUP BY 1, 2)
SELECT svc, count(*) AS cars, count(done_at) AS done, count(first_left) AS left_,
       count(*) FILTER (WHERE first_left IS NOT NULL AND (done_at IS NULL OR done_at > first_left)) AS left_before_done
  FROM per GROUP BY 1 ORDER BY 1;

-- seated washes: the wait in the state the car entered the wash bay from
WITH r AS (SELECT sim_run_id, sim_clock_start FROM ottoq_sim_runs WHERE sim_run_id = :run),
sc AS (SELECT e.entity_id AS car, e.sim_clock_at AS t, e.payload #>> '{diff,current_state,from}' AS st_from,
              e.payload #>> '{diff,current_state,to}' AS st_to
         FROM r JOIN ottoq_events e ON e.sim_run_id = r.sim_run_id
        WHERE e.event_type = 'vehicle.state_changed' AND e.payload #> '{diff,current_state}' IS NOT NULL
          AND e.sim_clock_at <= r.sim_clock_start + interval '84 minutes'),
w AS (SELECT s.car, s.t AS entered, s.st_from,
             (SELECT max(p.t) FROM sc p WHERE p.car = s.car AND p.t < s.t AND p.st_to = s.st_from) AS since
        FROM sc s WHERE s.st_to = 'in_wash_bay')
SELECT st_from, count(*),
       percentile_cont(ARRAY[0.5, 0.9]) WITHIN GROUP (ORDER BY extract(epoch FROM entered - since) / 60) AS p50_p90_min,
       max(extract(epoch FROM entered - since) / 60) AS max_min
  FROM w GROUP BY 1;

-- the wash bays' booked minutes in the window
WITH r AS (SELECT sim_run_id, sim_clock_start, sim_clock_start + interval '84 minutes' AS t_end FROM ottoq_sim_runs WHERE sim_run_id = :run)
SELECT s.stall_code, count(*), sum(extract(epoch FROM least(upper(sb.during), r.t_end) - greatest(lower(sb.during), r.sim_clock_start))) / 60
  FROM r JOIN ottoq_stall_bookings sb ON sb.sim_run_id = r.sim_run_id
  JOIN stalls s ON s.id = sb.stall_id AND s.stall_type = 'wash_bay' AND s.depot_id = '11111111-1111-1111-1111-111111111111'
 WHERE sb.state IN ('active','done','interrupted','held') AND sb.during && tstzrange(r.sim_clock_start, r.t_end)
 GROUP BY 1 ORDER BY 1;

-- tick cost
SELECT count(*), percentile_cont(0.5) WITHIN GROUP (ORDER BY tick_compute_ms) AS p50,
       percentile_cont(0.95) WITHIN GROUP (ORDER BY tick_compute_ms) AS p95
  FROM ottoq_tick_clock_log WHERE sim_run_id = :run AND tick_seq <= 115;

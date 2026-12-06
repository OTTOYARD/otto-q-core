-- 0511  **A technician's brake job (0870) on one demo run: no car reached it, because no car had its maintenance due
--        with brakes at 65% or more, and nothing else moved. 56 cars left, none with work open; one car in a service
--        bay, for a fault repair. The job is seen only in 0870's probe. One seed: readings, not ranges.**
--        Production database, 2026-12-06 19:16 UTC to 19:30 UTC (1:16 PM to 1:30 PM CT). Rule 8: the twin depot.
--        Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0870 (ledger 20261206191317, 1:13 PM CT), on Chase's words of 2026-12-06: "Brakes will take place by a technician
--   with the robotic arms out of the way for now." A completed maintenance visit sets brake wear to 0 when the brakes
--   were at 65% or more; the seat is 90 minutes longer for that car (an assumption); brakes at 80% make maintenance a
--   must-do, so the car does not leave; the snapshot's bay seat carries `brakes`. ottoyarddepot-sim 9d5c7bd (PR 194)
--   puts it on the car card. The yard's tire machine already stays home on a seat with no tire job.
--
-- ══ (2) THE RUN: 0acb6759-50c0-4124-9d3d-2c5f554f6acc ══════════════════════════════
--
--   Started as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL) at
--   19:16:08 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 2783002632848543819 (ottoq_sim_runs.random_seed;
--   the stop function's answer rounds it to 2783002632848544000). Stopped through public.ottoq_sim_stop_and_reset at
--   19:28:53 UTC, at sim 15:34 (start 14:00); the first call met a tick in a deadlock and rolled back, and the second
--   stopped the run. Compared with 6d12fa35 (0510), the run before 0870, over each run's first 84 sim-minutes:
--
--                                                            6d12fa35 (before)   0acb6759 (after)
--     cars that left                                                55                  56
--     gate.departed_with_open_work                                   0                   0
--     cars in a wash bay                                            30                  33
--     cars in a service bay                                          4                   1
--     tick cost, first 115 ticks: p50 / p95                  1,365 / 1,853       1,296 / 1,845 ms
--
--   Different seeds; none of these is attributed to 0870, and 0870 could not have moved them (section 3).
--
-- ══ (3) THE BRAKE PATH ON THIS SEED ════════════════════════════════════════════════
--
--   - AT THE START: 116 cars; brake wear 65 to 80% on 20, 80% or more on none; maintenance due on none (0847 draws brakes
--     under 80% unless maintenance is due). So no car began owing the job, and no car began held for its brakes.
--   - DURING THE RUN: nothing raises brake wear (G556's open half). Maintenance comes due only on km driven. One car,
--     99ddf4ff, crossed its maintenance line while out at work (0.998 -> 1.003 of its interval), with brakes at 17.3%:
--     maintenance became a must-do with no brake job, and it had not come home by the stop. The one car near its line
--     with worn brakes, dd1579b1 (66.6%), stayed at 0.983: it did not drive.
--   - SERVICE-BAY SEATS AND HOLDS: b2222222, a fault repair raised by the needs card at 14:00 (40 minutes, done);
--     8eeaaef3 a tire replacement and 34eff65e a tire rotation (12 minutes each, held ahead); 8f680446 a fault repair
--     derived at the gate at 14:56 (E_tech_hold_fault, 105 minutes, held ahead). No seat held maintenance, so none was
--     timed for the brake job. 3db69802 (brakes 69.1%) came in at 15:23 with a sensor calibration on its visit, not
--     maintenance. Brakes renewed: 0.
--   - THE SNAPSHOT carried `brakes` on every bay seat read at sim 14:21 (3 wash bay, 1 service bay), false on all four,
--     which is right: none held maintenance.
--   So the twin reaches the job only for a car drawn with its maintenance due and its brakes at 65% or more, and this
--   seed drew none. What the job does is shown only by 0870's probe (an 81% car and an 83% car held; seats of 130
--   minutes against 40; 70% -> 0 at the exit; the card and the departure test's helper agree on every car).
--
-- ══ (4) WHAT IS STILL OPEN ═════════════════════════════════════════════════════════
--
--   - G556's open half: how fast brakes wear in the twin. With a rate, the job would come due on its own, as a car's
--     maintenance does on its km. It is an assumption, and rule 15 makes the rates Chase's.
--   - G569 (one seed, filed on 6d12fa35): this run began with 1 car owing a fault repair (b2222222) and derived 1 more at
--     the gate (8f680446), against 3 at the start of 6d12fa35. Two seeds now; still not a finding.
--   - At the stop, 15 cars were at the gate, 10 of them for over 20 minutes (the longest 44), with 25 on chargers. That
--     is the charge line (G549), not the bays. Not attributed.
--
-- ══ (5) THE READS ══════════════════════════════════════════════════════════════════
--
-- the comparison over each run's first 84 sim-minutes
WITH runs(lbl, id) AS (VALUES ('6d12fa35', '6d12fa35-0a3a-4b74-a841-f76d88edb4be'::uuid), ('0acb6759', '0acb6759-50c0-4124-9d3d-2c5f554f6acc'::uuid)),
r AS (SELECT runs.lbl, s.sim_run_id, s.sim_clock_start, s.sim_clock_start + interval '84 minutes' AS t_end
        FROM runs JOIN ottoq_sim_runs s ON s.sim_run_id = runs.id),
sc AS (SELECT r.lbl, e.entity_id AS car, e.sim_clock_at AS t, e.payload #>> '{diff,current_state,to}' AS st_to
         FROM r JOIN ottoq_events e ON e.sim_run_id = r.sim_run_id
        WHERE e.event_type = 'vehicle.state_changed' AND e.payload #> '{diff,current_state}' IS NOT NULL AND e.sim_clock_at <= r.t_end)
SELECT r.lbl,
       (SELECT count(DISTINCT d.vehicle_id) FROM ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id
           AND d.dispatched_at > r.sim_clock_start + interval '1 minute' AND d.dispatched_at <= r.t_end) AS cars_left,
       (SELECT count(*) FROM ottoq_events e WHERE e.sim_run_id = r.sim_run_id AND e.event_type = 'gate.departed_with_open_work'
           AND e.sim_clock_at <= r.t_end) AS departed_open,
       (SELECT count(DISTINCT s.car) FROM sc s WHERE s.lbl = r.lbl AND s.st_to = 'in_wash_bay') AS wash_cars,
       (SELECT count(DISTINCT s.car) FROM sc s WHERE s.lbl = r.lbl AND s.st_to = 'in_service_bay') AS service_bay_cars,
       (SELECT round(percentile_cont(0.5) WITHIN GROUP (ORDER BY tick_compute_ms)) FROM ottoq_tick_clock_log
         WHERE sim_run_id = r.sim_run_id AND tick_seq <= 115) AS tick_p50,
       (SELECT round(percentile_cont(0.95) WITHIN GROUP (ORDER BY tick_compute_ms)) FROM ottoq_tick_clock_log
         WHERE sim_run_id = r.sim_run_id AND tick_seq <= 115) AS tick_p95
  FROM r ORDER BY 1;

-- the run's service-bay work, by visit (what reached a service bay, or was held ahead for one)
SELECT left(n.vehicle_id::text, 8) AS car, to_char(n.arrived_at, 'HH24:MI') AS arrived, n.archetype, a->>'svc' AS svc,
       a->>'est_min' AS est_min, a->>'status' AS status
  FROM ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
 WHERE n.sim_run_id = '0acb6759-50c0-4124-9d3d-2c5f554f6acc'
   AND a->>'svc' IN ('fault_repair', 'mechanical_pm', 'sensor_calibration', 'tire_rotation', 'tire_replacement')
 ORDER BY n.arrived_at;

-- the service-bay calendar: every booking on the twin depot's service bays in the run, with its length
SELECT left(sb.vehicle_id::text, 8) AS car, s.stall_code, sb.purpose, sb.need_atom, sb.state,
       to_char(lower(sb.during), 'HH24:MI') AS from_sim, round(extract(epoch FROM upper(sb.during) - lower(sb.during)) / 60, 1) AS minutes
  FROM ottoq_stall_bookings sb
  JOIN stalls s ON s.id = sb.stall_id AND s.stall_type = 'service_bay' AND s.depot_id = '11111111-1111-1111-1111-111111111111'
 WHERE sb.sim_run_id = '0acb6759-50c0-4124-9d3d-2c5f554f6acc'
 ORDER BY lower(sb.during);

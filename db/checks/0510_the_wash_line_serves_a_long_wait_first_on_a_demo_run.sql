-- 0510  **The bay line's uptime-first order (0747), switched on at the twin depot on Chase's word, seen on one demo run:
--        the longest wait for a wash fell from 73 to 31 minutes and no car waited near the 90-minute floor. The same
--        3 wash bays did the same work. One seed against another: readings, not ranges.**
--        Production database, 2026-12-06 18:46 UTC to 19:00 UTC (12:46 PM to 1:00 PM CT). Rule 8: the twin depot.
--        Rule 12: a finished change switched on at depot scope under the name of the person who decided it, and one
--        demo run checked; no pair, no sweep.
--
-- ══ (1) THE SWITCH ═════════════════════════════════════════════════════════════════
--
--   Chase, 2026-12-06 (received before 18:46 UTC): "yes, switch on the wash-line order". It answers G568 (0508 §3).
--   public.ottoq_policy_set('depot', '11111111-1111-1111-1111-111111111111', 'bay_order_uptime_first', 1,
--                           'Chase (2026-12-06, in session: G568)') at 18:46:47 UTC.
--   0747 (G461) built the order on Chase's words of 2026-10-17, and it is unchanged: a safety emergency first, then any
--   car past a 90-minute wait (longest first), then work already started, then a repair, then the car that rejoins
--   service soonest. It orders the decide tick's bay section (5), so it orders the wash bays and the service bays. It
--   moves no car of one owner behind another's for a site total: the key reads no owner (rule 14). No car leaves with
--   its wash open (rule 9); the order chooses only who is served next. No migration.
--
-- ══ (2) THE RUN: 6d12fa35-0a3a-4b74-a841-f76d88edb4be ══════════════════════════════
--
--   Started as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL) at
--   18:46:52 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 1564750965356061505 (ottoq_sim_runs.random_seed;
--   corrected 2026-12-06 at 19:29 UTC from 1564750965356061400, which was the stop function's answer, rounded as a JSON
--   number). Stopped through public.ottoq_sim_stop_and_reset at 18:57:57 UTC, at sim 15:26 (start 14:00). Compared with 428bff0d (0508), the
--   first run after 0869 with the order off (same scenario, another seed), over each run's first 84 sim-minutes:
--
--                                                            428bff0d (off)      6d12fa35 (on)
--     cars that left                                                50                  55
--     gate.departed_with_open_work                                   0                   0
--     washes (bookings on the 3 wash bays)                          31                  31
--     wash bays booked, minutes of 84 (each bay)               80 to 83            81 to 83
--     seated washes, wait in staging: median / p90 / max    9.5 / 34.5 / 73.4   9.1 / 20.7 / 31.4 min
--     longest wait of a car still waiting for a wash          84 (at the stop)    32.2 (at sim 15:22)
--     cars in a service bay                                          2                   4
--     tick cost, first 115 ticks: p50 / p95                  1,410 / 2,059       1,365 / 1,853 ms
--
--   - THE ORDER WAS READ. The decide tick wrote the key on 42 distinct bay seats (wash and service bay), each carried in
--     the shield's context (ottoq_rule_evaluations.context ->> 'uptime_key'). On all 42 the second element is 1: no car
--     was past the 90-minute floor when a seat was given, so the floor never had to act. What changed the line is the
--     rest of the key: work already started, then soonest back to work, where the old order put overall urgency first.
--   - AT SIM 15:22, 10 cars were charged and staged for their wash (staged_awaiting_service, need_deploy), waiting 10 to
--     32 minutes. 428bff0d had 6 waiting at minute 84, the longest 84 minutes (car 0cb0532c, G568). The line is as long
--     or longer; the longest wait in it is shorter. A car's wait no longer depends on whether dirtier cars keep coming.
--   - SERVICE BAYS (rule 15): 3 fault repairs and 1 tire rotation. All three fault repairs were on cars at the run's
--     start (two raised by the needs card at 14:00, one derived as E_tech_hold_fault at the gate). 0847 set a run's
--     starting faults to about 0.5% of cars, so 3 of 116 is above the 0.6 expected (about a 2% tail at that rate, if
--     the draws are independent). One seed: filed as G569, not a finding yet. 0508 counted 1 service-bay car on 428bff0d;
--     the count here is 2 because the second car entered at minute 83.8.
--   - NOT ATTRIBUTED: the 5 more cars that left, and the tick cost. Different seeds.
--
-- ══ (3) WHAT IS STILL OPEN ═════════════════════════════════════════════════════════
--
--   The wash bays were full on both runs (80 to 83 minutes of 84). The order shares the wait out; it adds no washes.
--   0459 §4 held 0747 off on a busy day's service-bay line that was the simulator's own (G550); that line is gone
--   (0837, 0838), and on this run the service bays held 4 cars. If the service-bay medians 0459 named come back on a
--   longer run, the order is the first thing to read.
--
-- ══ (4) THE READS ══════════════════════════════════════════════════════════════════
--
-- the dial as it stands
SELECT scope_type, scope_id, param_key, param_value, updated_by, updated_at
  FROM public.ottoq_policy_params WHERE param_key = 'bay_order_uptime_first' ORDER BY scope_type;

-- the comparison over each run's first 84 sim-minutes (the two run ids as written)
WITH runs(lbl, id) AS (VALUES ('off', '428bff0d-f878-4aea-9fd0-cfadb281c9df'::uuid), ('on', '6d12fa35-0a3a-4b74-a841-f76d88edb4be'::uuid)),
r AS (SELECT runs.lbl, s.sim_run_id, s.sim_clock_start, s.sim_clock_start + interval '84 minutes' AS t_end
        FROM runs JOIN ottoq_sim_runs s ON s.sim_run_id = runs.id),
sc AS (SELECT r.lbl, e.entity_id AS car, e.sim_clock_at AS t, e.payload #>> '{diff,current_state,from}' AS st_from,
              e.payload #>> '{diff,current_state,to}' AS st_to
         FROM r JOIN ottoq_events e ON e.sim_run_id = r.sim_run_id
        WHERE e.event_type = 'vehicle.state_changed' AND e.payload #> '{diff,current_state}' IS NOT NULL AND e.sim_clock_at <= r.t_end),
w AS (SELECT s.lbl, extract(epoch FROM s.t - (SELECT max(p.t) FROM sc p WHERE p.lbl = s.lbl AND p.car = s.car AND p.t < s.t
                                                                             AND p.st_to = s.st_from)) / 60 AS wait
        FROM sc s WHERE s.st_to = 'in_wash_bay')
SELECT r.lbl,
       (SELECT count(DISTINCT d.vehicle_id) FROM ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id
           AND d.dispatched_at > r.sim_clock_start + interval '1 minute' AND d.dispatched_at <= r.t_end) AS cars_left,
       (SELECT count(*) FROM ottoq_events e WHERE e.sim_run_id = r.sim_run_id AND e.event_type = 'gate.departed_with_open_work'
           AND e.sim_clock_at <= r.t_end) AS departed_open,
       (SELECT count(*) FROM w WHERE w.lbl = r.lbl) AS seated_washes,
       (SELECT round(percentile_cont(0.5) WITHIN GROUP (ORDER BY w.wait)::numeric, 1) FROM w WHERE w.lbl = r.lbl) AS p50,
       (SELECT round(percentile_cont(0.9) WITHIN GROUP (ORDER BY w.wait)::numeric, 1) FROM w WHERE w.lbl = r.lbl) AS p90,
       (SELECT round(max(w.wait)::numeric, 1) FROM w WHERE w.lbl = r.lbl) AS max_wait,
       (SELECT count(DISTINCT s.car) FROM sc s WHERE s.lbl = r.lbl AND s.st_to = 'in_service_bay') AS service_bay_cars
  FROM r ORDER BY 1;

-- the key the decide tick wrote on each bay seat (element 2 is 0 for a car past the 90-minute floor)
WITH e AS (SELECT DISTINCT ON (context ->> 'vehicle_id', context ->> 'stall_type', evaluated_at) context
             FROM ottoq_rule_evaluations
            WHERE sim_run_id = '6d12fa35-0a3a-4b74-a841-f76d88edb4be' AND context ? 'uptime_key')
SELECT count(*) AS seats, count(*) FILTER (WHERE (context -> 'uptime_key' ->> 1)::int = 0) AS past_floor,
       jsonb_agg(DISTINCT context ->> 'stall_type') AS bay_types
  FROM e;

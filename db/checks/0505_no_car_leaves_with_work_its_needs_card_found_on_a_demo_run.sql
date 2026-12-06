-- 0505  **No car left the depot with work its needs card graded must-do (0866): on a demo run every car the card found
--        owing a wash, a lost-item pickup or an overdue software update had it done before it left.**
--        Production database, 2026-12-06 05:15 UTC to 05:30 UTC (11:15 PM to 11:30 PM CT on 2026-12-05). Rule 8: the
--        twin depot. Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One
--        seed: readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0866 (ledger 20261206051547, 11:15 PM CT): public.ottoq_card_work_owed (the needs card's own must-do rule for its
--   seven non-charge, non-tire services, less what an open visit already carries) is read by the departure test, and
--   public.ottoq_card_work_mark puts that work on the car's visit, so the visit machinery does it. The recheck writes it
--   for a car staged to leave that is not clear, and once a visit for a car that is charging, so in-place work runs
--   during the charge. The gate boards say why a car is held (card_work_owed).
--
-- ══ (2) THE RUN: 818f096f-aeaf-4493-8286-bddf702e9279 ══════════════════════════════
--
--   Started by me as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL)
--   at 05:18:52 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 5559912945218937530. Stopped through
--   public.ottoq_sim_stop_and_reset at 05:28:28 UTC, after 121 ticks, at sim 15:15:12 (start 14:00:00).
--   - WRITTEN. 20 visits opened by the card (source needs_card_work), 25 car-writes by the recheck for cars staged to
--     leave and 18 for cars charging, over 40 recheck events.
--   - DONE BEFORE LEAVING, counted by car across every visit of the run (a card visit later superseded by the twin's
--     own visit counts where the work was done):
--       exterior_wash    23 cars: 21 washed; 11 left, every one after its wash; 2 on site unwashed at the stop.
--       item_retrieval   12 cars: 12 done; 7 left, every one after.
--       software_update  11 cars: 10 done and on the target version; 7 left, every one after; 1 under way at the stop.
--     No car left before its card work was done. No gate.departed_with_open_work event. At sim 14:54, all 25 cars
--     staged for departure were departure-clear: none was waiting on card work, so departures waited only on demand.
--   - TWELVE CARS LEFT ON AN OLDER VERSION (2026.28.9 against 2026.31.4) with no update owed: the card grades an
--     update must-do only when it is overdue (service_cadence_policy.must_do_at = 'overdue'), and theirs were not.
--     ottoq_card_work_owed at each car's dispatch returned nothing. That is the card's rule, and 0866 follows it.
--   - NO CAR STUCK. No card atom on an open visit stayed pending past 30 sim-minutes. One car went to a service bay.
--   - TICK COST. Over the first 115 ticks, p50 1,249 ms and p95 1,710 ms, against 1,055 to 1,122 ms and 1,390 to
--     1,613 ms on three earlier runs of the same scenario (d18e75f2, f58c61f8, 2af0bcd9). About 15% more at the median.
--     ottoq_card_work_owed costs 1.4 ms a car and ottoq_departure_clear 1.3 ms a car on average (348 calls each, timed
--     on this run's clock). How many calls a tick makes is not measured (track_functions is off), so the rise is not
--     attributed to 0866 alone: the runs have different seeds.
--
-- ══ (3) NOT VERIFIED, AND OPEN ═════════════════════════════════════════════════════
--
--   - A card wash written on a visit that the twin's own visit generator then supersedes stays pending on the
--     superseded row (26 such wash atoms, 12 retrieval, 15 update). The work was done on the newer visit where the
--     newer visit carried it, and the helper reads only open visits, so nothing is held for a stale row. A reader that
--     counts card atoms must count by car and read every visit, as (2) does.
--   - No card fault_repair, mechanical_pm or sensor_calibration was owed on this run; their path (need_service) was
--     seen only in 0866's probe.
--   - G556 (no service resets brake wear) is unchanged: 0866 does not hold a car for brake wear alone.
--
-- ══ (4) THE READS ══════════════════════════════════════════════════════════════════

-- card work by service and car, and whether each car left before it was done (the run's id in place of :run)
WITH cw AS (SELECT DISTINCT v.vehicle_id, x->>'svc' AS svc FROM ottoq_visit_needs v CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x
             WHERE v.sim_run_id = :run AND x->>'raised_by' = 'needs_card'),
 per AS (SELECT cw.vehicle_id, cw.svc,
                min((x->>'done_at')::timestamptz) FILTER (WHERE x->>'svc' = cw.svc AND x->>'status' = 'done') AS done_at,
                (SELECT min(d.dispatched_at) FROM ottoq_vehicle_dispatches d
                  WHERE d.vehicle_id = cw.vehicle_id AND d.sim_run_id = :run
                    AND d.dispatched_at > (SELECT sim_clock_start FROM ottoq_sim_runs WHERE sim_run_id = :run) + interval '1 minute') AS first_left
           FROM cw JOIN ottoq_visit_needs v ON v.vehicle_id = cw.vehicle_id AND v.sim_run_id = :run
           CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x GROUP BY 1, 2)
SELECT svc, count(*) AS cars, count(done_at) AS done, count(first_left) AS left_after,
       count(*) FILTER (WHERE first_left IS NOT NULL AND (done_at IS NULL OR done_at > first_left)) AS left_before_done
  FROM per GROUP BY 1;

-- the cars staged to leave that are not clear, and why (a running run's id and clock in place of :run and :clk)
SELECT v.id, public.ottoq_departure_open_items(v.id, :run, :clk, false)
  FROM vehicles v
 WHERE v.home_depot_id = '11111111-1111-1111-1111-111111111111' AND v.category = 'autonomous'
   AND v.current_state = 'staged_for_departure' AND NOT public.ottoq_departure_clear(v.id, :run, :clk, false);

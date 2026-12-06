-- 0506  **One cabin, one worker (0867), seen on a demo run: on one visit no technician worked in a cabin while the arm
--        was in it, and the arm never ran two programs at once. What overlapped was across a replaced visit, and that
--        is a larger defect (G566): at the end of a charge the twin writes the car a new visit that drops the arm's clean
--        under way, the car leaves its post mid-clean, and the clean starts again.**
--        Production database, 2026-12-06 05:36 UTC to 05:52 UTC (11:36 PM to 11:52 PM CT on 2026-12-05). Rule 8: the
--        twin depot. Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One
--        seed: readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0867 (ledger 20261206054033, 11:40 PM CT): in public.ottoq_start_concurrent_atoms a tidy that becomes ready while
--   the arm runs its deep program rides with it (with_deep_clean, as 0815), the arm starts no second program and no
--   program while a technician is in the cabin, and a technician's cabin work waits while the arm is in it.
--
-- ══ (2) THE RUN: 83430562-c1a4-46d0-a911-2054072157dc ══════════════════════════════
--
--   Started by me as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL)
--   at 05:41:30 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 1664724903718971742. Stopped through
--   public.ottoq_sim_stop_and_reset at 05:51:24 UTC, after 122 ticks, at sim 15:17:44 (start 14:00:00). Compared with
--   818f096f, the run before 0867 (same scenario, same length, another seed). Overlaps are counted per car between atoms
--   in progress or done, a technician's atom being a cabin atom with no performed_by:
--
--                                                           818f096f (before)   83430562 (after)
--     a technician in the cabin with the arm, same visit           9                  0
--     the arm running two programs at once, same visit             1                  0
--     a tidy ready mid-clean that rode with the deep clean         0                  2
--     a technician in the cabin with the arm, across visits       19                 10
--
--   - 92 arm programs; 7 tidies ran with a deep clean (2 of them became ready after it started: 0867's new branch).
--   - NOTHING WAITS FOR NOTHING. At sim 15:14, 54 must-do cabin and bay atoms were pending on open visits; none of them
--     was on a visit with an arm program under way or a technician in the cabin. They waited for the ordinary things
--     (the charge line, a post, a technician).
--   - 55 departures; no gate.departed_with_open_work event.
--   - TICK COST. p50 1,286 ms and p95 1,756 ms over the first 115 ticks, against 1,249 and 1,710 on 818f096f.
--
-- ══ (3) THE TEN ACROSS VISITS ARE G566 ═════════════════════════════════════════════
--
--   All 10 (5 interior inspections, 3 triage checks, 2 tidies) began after the car's visit had been replaced while the
--   arm was cleaning it. The arm's program stayed in progress on the old visit, so the starter, reading the open visit,
--   saw an empty cabin. Traced on car ebd4669f, sim clock:
--     14:03:44  the arm begins the deep clean during the charge, planned end 14:15:48 (visit 33c94fb3, cabin_post_stop).
--     14:06:03  the charge ends. twin.ottoq_sim_wash_triage takes every car in charge_complete_holding, and a car with no
--               service_manifest on its record (a car placed at the run's start never came through the gate) gets one
--               from twin.ottoq_sim_generate_service_manifest, which calls ottoq.ottoq_derive_visit_needs. The deriver
--               supersedes every open visit of the car and writes visit e63e31fd, with an interior_deep_clean of its
--               own, pending. 0698's carry (0841 gave it the wash triage's run) does not bring the deep clean under way
--               across, because the new visit "already has that service".
--     14:06:50  0760 holds a car on its post only while an arm program is in progress on an OPEN visit. The program is
--               now on a superseded one, so the demate tether is released: the car leaves the post with 9 minutes of
--               the clean to go, a technician starts the inspection and triage on the new visit, and the deep clean is
--               owed again from the start.
--   Measured over the twin depot's 10 runs before this one (started 2026-12-02 05:00 to 2026-12-06 05:41 UTC): 123 arm
--   programs cut by a replacement visit, on 9 of the 10 runs, 8.0 minutes left on average: 111 deep cleans on
--   cabin_post_stop visits, 3 on needs_card_work visits, 9 tidies. On those runs the deep clean under way was carried
--   across 54 times (the new visit had no deep clean of its own) and started again from the start 59 times (57 done
--   again, 2 pending at the stop). On this run, 22: 7 deep cleans on cabin_post_stop visits (9.2 minutes left on
--   average), 1 on a needs_card_work visit, and 14 tidies on needs_card_work visits (3.7 minutes left). 0866's card
--   visits (tonight) put a tidy on a charging car, the post's arm does it, and the visit is replaced at the charge's end.
--   Rule 9 holds (G552, 0841): no car left without its clean. What is lost is the clean's first minutes, a second trip
--   to a post, and the arm's one-at-a-time rule across the two visits.
--
-- ══ (4) AND WORK ALREADY DONE IS DONE AGAIN (G567, OPEN) ═══════════════════════════
--
--   The same replacement visit is the twin's ARRIVAL derivation, with its own draws, written at the end of a charge. On
--   the same 10 runs, a service done on the visit it replaced was derived again and done again: interior inspection 115
--   times (118 derived again), interior tidy 56 (47 more pending), deep clean 4, triage check 5, sensor clean 3. Not
--   built: whether a car partway through its stay should get an arrival derivation at all is the wash triage's design,
--   and carrying "done" across risks skipping a needed service if a stale visit was ever left open.
--
-- ══ (5) THE READS ══════════════════════════════════════════════════════════════════

-- overlaps on one visit and across visits (the run's id in place of :run)
WITH a AS (
  SELECT v.visit_id, v.vehicle_id, x->>'svc' AS svc, x->>'performed_by' AS by,
         COALESCE((x->>'with_deep_clean')::boolean, false) AS wd, x->>'concurrency' AS conc,
         (x->>'started_at')::timestamptz AS s, (x->>'ends_at')::timestamptz AS e
    FROM ottoq_visit_needs v CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x
   WHERE v.sim_run_id = :run AND x ? 'started_at' AND x ? 'ends_at' AND x->>'status' IN ('in_progress', 'done')),
arm AS (SELECT * FROM a WHERE by = 'stall_cabin_robot'),
tech AS (SELECT * FROM a WHERE conc = 'cabin' AND by IS NULL),
tb AS (SELECT DISTINCT t.vehicle_id, t.svc, t.s, (t.visit_id = p.visit_id) AS same_visit
         FROM tech t JOIN arm p ON p.vehicle_id = t.vehicle_id AND t.s < p.e AND p.s < t.e),
aa AS (SELECT DISTINCT p.vehicle_id, p.svc, q.svc AS svc2, p.s, (p.visit_id = q.visit_id) AS same_visit
         FROM arm p JOIN arm q ON p.vehicle_id = q.vehicle_id AND p.svc < q.svc AND p.s < q.e AND q.s < p.e
        WHERE NOT (p.wd OR q.wd))
SELECT (SELECT count(*) FROM tb WHERE same_visit) AS tech_same, (SELECT count(*) FROM tb WHERE NOT same_visit) AS tech_across,
       (SELECT count(*) FROM aa WHERE same_visit) AS arm2_same, (SELECT count(*) FROM aa WHERE NOT same_visit) AS arm2_across;

-- arm programs a replacement visit cut short (runs at the twin depot since :since)
WITH v AS (
  SELECT n.*, lead(n.arrived_at) OVER w AS next_arrived, lead(n.source) OVER w AS next_source
    FROM ottoq_visit_needs n JOIN ottoq_sim_runs r ON r.sim_run_id = n.sim_run_id
   WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.started_at > :since
  WINDOW w AS (PARTITION BY n.sim_run_id, n.vehicle_id ORDER BY n.created_at))
SELECT x->>'svc' AS svc, v.source, v.next_source, count(*) AS cut,
       round(avg(EXTRACT(EPOCH FROM ((x->>'ends_at')::timestamptz - v.next_arrived)) / 60.0), 1) AS avg_min_left
  FROM v CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x
 WHERE v.status = 'superseded' AND x->>'status' = 'in_progress' AND x->>'performed_by' = 'stall_cabin_robot'
   AND v.next_arrived IS NOT NULL AND (x->>'ends_at')::timestamptz > v.next_arrived
 GROUP BY 1, 2, 3;

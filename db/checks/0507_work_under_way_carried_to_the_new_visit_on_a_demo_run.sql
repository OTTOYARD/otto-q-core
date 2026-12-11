-- 0507  **Work under way carried to the new visit (0868), seen on a demo run: of 20 arm programs whose visit the twin
--        replaced mid-program, 20 continued on the new visit with the same start and finished at their planned end,
--        and every car stayed on its post until its clean ended. No technician worked beside the arm, on one visit or
--        across two.**
--        Production database, 2026-12-06 06:00 UTC to 06:16 UTC (12:00 AM to 12:16 AM CT). Rule 8: the twin depot.
--        Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One seed:
--        readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0868 (ledger 20261206060109, 12:01 AM CT): in ottoq.ottoq_derive_visit_needs, 0698's carry also reads an atom in
--   progress with a planned end, required or not, and it takes the place of the new visit's own atom of that service,
--   keeping its performer, post and end.
--
-- ══ (2) THE RUN: 9d5464dc-64b9-432d-97cf-d53c7996b871 ══════════════════════════════
--
--   Started as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL) at
--   06:02:03 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 788421036191869400. Stopped through
--   public.ottoq_sim_stop_and_reset at 06:12:59 UTC, after 134 ticks, at sim 15:23 (start 14:00). Compared with
--   83430562, the run before 0868 (same scenario, about the same length, another seed). "Replaced mid-program" is an
--   arm atom in progress on a superseded visit whose planned end is after the next visit's arrival; "continued" is the
--   next visit holding an atom of the same service with the same start; "left mid-clean" is the car's first
--   vehicle.state_changed off that post before the planned end:
--
--                                                            83430562 (before)   9d5464dc (after)
--     arm programs replaced mid-program                             22                  20
--       continued on the new visit                                  14                  20 (all done by the stop)
--       cut: the new visit's own copy, begun again                   8                   0
--     cars that left the post mid-clean                              6                   0
--     a technician in the cabin with the arm, same visit             0                   0
--     a technician in the cabin with the arm, across visits         10                   0
--     the arm running two programs at once                           0                   0
--
--   - The 20: 8 deep cleans on cabin_post_stop visits (7.6 minutes left on average at the replacement), 4 on
--     needs_card_work visits (9.3), 8 tidies on needs_card_work visits (4.5). Each car left its post 3 to 24 seconds
--     after the clean's planned end (24 on average). 85 arm programs on the run; 7 tidies ran with a deep clean.
--   - NOTHING STUCK. At sim 15:23, no atom on an open visit was in progress more than 2 minutes past its planned end.
--     73 must-do cabin and bay atoms were pending; 3 waited on the same visit behind cabin work in progress, with 0.5
--     to 4.5 minutes of it left (a deep clean behind two technicians' inspection and tidy, a wash behind the arm's
--     tidy). The rest waited for the ordinary things (the charge line, a post, a technician).
--   - TICK COST. p50 1,237 ms and p95 1,766 ms over the first 115 ticks, against 1,286 and 1,756 on 83430562.
--
-- ══ (3) A CORRECTION TO 0506 AND TO 0868'S HEADER ══════════════════════════════════
--
--   0506 §3 and 0868's WHY call 123 arm programs on the 10 earlier runs, and 22 on 83430562, "cut". They are the
--   programs REPLACED mid-program. Counted as above, over the same 10 runs (started 2026-12-02 05:00 to 2026-12-06
--   05:41 UTC): 123 replaced, 60 continued (the new visit had no atom of that service, so 0698 carried it), and 63 cut
--   (61 deep cleans) on 9 of the 10 runs. 62 cars left the post mid-clean: 58 where the clean was cut, and 4 where it
--   had continued and the new visit was itself replaced in a later tick, which dropped the clean at the second step
--   (two cars at one instant on each of runs 755d4db2 and a0002d98). 0506's own split (54 carried, 59 begun again,
--   deep cleans only) was right in kind. The ledger holds 0868 as applied and its text is not changed; this is the
--   figure to quote. On 83430562: 22 replaced, 14 continued, 8 cut, 6 left mid-clean.
--
-- ══ (4) WHAT IS STILL OPEN ═════════════════════════════════════════════════════════
--
--   - G567, RE-READ AND MOSTLY RETRACTED (06:25 UTC). 0506 §4 counted a service done on a replaced visit and done
--     again on the next one, and read every such replacement as the end-of-charge one. Split by whether the car was
--     dispatched between the two visits' arrivals (12 runs since 2026-12-02 05:00 UTC), 190 of those followed a NEW
--     stay: the car left, came back, and its arrival derivation asked for a fresh inspection (119), tidy (60), triage
--     check (5), sensor clean (3), deep clean (2) and remote diagnostics (1). That is correct. Inside one stay: 5 deep
--     cleans derived again and 3 done again. Not built: visits stay open across a departure (288 of 488 replaced
--     visits did), so a "done" carry needs a stay boundary, and 3 cases on 12 runs do not earn one. Before naming work
--     "done again", split by the stay.
--   - The superseded visit keeps its stale copy of the atom, in progress, after the new visit carries it. Nothing that
--     starts, holds or releases work reads a superseded visit, so it holds nothing. A reader that counts arm programs
--     must count distinct (car, service, start) across visits, as (5) does.
--   - Two technicians worked in one cabin at once (car 5cee8fb3, an inspection and a tidy). 0867 keeps a technician
--     out while the arm is in; it does not limit technicians to one a cabin. Seen once; not counted.
--
-- ══ (5) THE READS ══════════════════════════════════════════════════════════════════

-- replaced mid-program, continued, and whether the car left its post before the planned end (the run's id in place of :run)
WITH v AS (
  SELECT n.*, lead(n.visit_id) OVER w AS next_visit, lead(n.arrived_at) OVER w AS next_arrived
    FROM ottoq_visit_needs n WHERE n.sim_run_id = :run
  WINDOW w AS (PARTITION BY n.vehicle_id ORDER BY n.created_at)),
c AS (
  SELECT v.vehicle_id, v.next_visit, v.source, x->>'svc' AS svc, x->>'started_at' AS s, x->>'robot_stall_id' AS post,
         (x->>'ends_at')::timestamptz AS e
    FROM v CROSS JOIN LATERAL jsonb_array_elements(v.atoms) x
   WHERE v.status = 'superseded' AND x->>'status' = 'in_progress' AND x->>'performed_by' = 'stall_cabin_robot'
     AND v.next_arrived IS NOT NULL AND (x->>'ends_at')::timestamptz > v.next_arrived),
cc AS (
  SELECT c.*, EXISTS (SELECT 1 FROM ottoq_visit_needs nn CROSS JOIN LATERAL jsonb_array_elements(nn.atoms) y
                       WHERE nn.visit_id = c.next_visit AND y->>'svc' = c.svc AND y->>'started_at' = c.s) AS continued,
         (SELECT min(ev.sim_clock_at) FROM ottoq_events ev
           WHERE ev.sim_run_id = :run AND ev.entity_id = c.vehicle_id AND ev.event_type = 'vehicle.state_changed'
             AND ev.sim_clock_at > c.s::timestamptz AND ev.payload #>> '{diff,current_stall_id,from}' = c.post) AS left_post
    FROM c)
SELECT count(*) AS replaced, count(*) FILTER (WHERE continued) AS continued, count(*) FILTER (WHERE NOT continued) AS cut,
       count(*) FILTER (WHERE left_post < e) AS left_post_mid_clean
  FROM cc;

-- the overlaps: 0506 §5's first read, unchanged

-- tick cost
SELECT count(*), percentile_cont(0.5) WITHIN GROUP (ORDER BY tick_compute_ms) AS p50,
       percentile_cont(0.95) WITHIN GROUP (ORDER BY tick_compute_ms) AS p95
  FROM ottoq_tick_clock_log WHERE sim_run_id = :run AND tick_seq <= 115;

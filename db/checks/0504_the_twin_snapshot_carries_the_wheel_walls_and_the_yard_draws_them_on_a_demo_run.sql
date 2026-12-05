-- 0504  **The twin's snapshot carries each wheel wall's sets and the cell each stands in (0864), and on a demo run the
--        yard read the same sets in the same cells as the engine, before and after a tire replacement.**
--        Production database, 2026-12-05 01:46 UTC to 02:16 UTC (7:46 PM to 8:16 PM CT on 2026-12-04). Rule 8: the twin
--        depot. Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One seed:
--        readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0864 (ledger 20261205014648, 7:46 PM CT): public.ottoq_wheel_sets.wall_cell (a set that enters a wall takes the
--   lowest free cell of its kind and keeps it while it stays), and public.ottoq_twin_snapshot carries `wheel_walls`
--   (public.ottoq_wheel_walls_state): each wall's new and worn sets of the run's world, each with its car and cell.
--   No decision reads either. The yard's side is ottoyarddepot-sim PR 190 (src/lib/ottoTire/wheelWall.ts).
--
-- ══ (2) THE RUN: 9948d286-7ad6-448a-952e-f4feca8f29fb ══════════════════════════════
--
--   Started by me as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL)
--   at 01:52:18 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 8646613597313326796. Stopped through
--   public.ottoq_sim_stop_and_reset at 02:15:52 UTC, after 303 ticks, at sim 17:05:10 (start 14:00:00).
--   - THE DRAW. 13 sets: 12 ordered, and 1 on site for the 1 car that was due (4b179b26, 2.9 mm), loaded into
--     NASH-SVC-01's wall, where it read cell 0.
--   - THREE SETS RECEIVED BY HAND, to put more than one set in a wall. At sim 14:01:54 I received the 3 ordered sets
--     with the lowest tread (public.ottoq_wheel_set_received, actor 'Claude Code: demo run 9948d286, to fill the
--     walls'). The load put them in NASH-SVC-02, NASH-SVC-01 and NASH-SVC-02. After it: NASH-SVC-01 held 4b179b26 in
--     cell 0 and 9e209f49 in cell 1; NASH-SVC-02 held bc55d859 in cell 0 and ef0b46c0 in cell 1. Those 3 cars' tread
--     was 3.0 and 3.1 mm, not under the 3.0 mm line, so none was sent for a replacement.
--   - THE YARD'S FIRST READING (sim about 14:10 to 14:20). The page of ottoyarddepot-sim, open on this run, read from
--     the snapshot exactly those 4 sets in those cells, by bay, and drew 4 wheels a side in each bay.
--   - THE REPLACEMENT. The due car waited in parking from sim 14:34 for a charger, charged from 15:22 to 15:58
--     (64% to 100%), and was seated in NASH-SVC-01 at sim 16:03:49 for tire_replacement (the planner's hold ahead,
--     made for 19:50, was on NASH-SVC-01 too). At sim 16:15:49 its set read fitted with no cell, its tread 8.0 mm,
--     and a worn set for it was in NASH-SVC-01's floor tier in cell 0. 9e209f49's set stayed in cell 1.
--   - THE YARD'S SECOND READING (sim about 16:49). The page read NASH-SVC-01 as 9e209f49 in cell 1 and a worn set of
--     4b179b26 in cell 0, and NASH-SVC-02 as before, and drew them so: the worn wheels in the floor tier, the other
--     set where it was.
--
-- ══ (3) NOT VERIFIED, AND OPEN ═════════════════════════════════════════════════════
--
--   - THE REPLACEMENT WAS NOT FILMED IN THE YARD. The script that waited for the job took no picture while it played.
--     That the yard's program takes the car's own set's cells and puts the old wheels where the engine then records
--     the worn set is held by the yard's tests, not seen on this run.
--   - A SET IN CELL 2, and a wall with 3 sets, were not seen on a run (the apply's probe put 3 sets in one wall).
--   - TWO WRITERS AT ONE MOMENT could give two sets of one kind one cell in a wall; there is no unique index (0864
--     section 1 says why). Not seen. The first read below finds it.
--   - THE FLOOR TIER FULL: the engine records the oldest worn set as collected; the yard does not know which one that
--     is. Not seen.
--   - An older run's snapshot shows its walls empty: the sets are one row a car across runs (G163).
--   - scripts/check-drift.sql was regenerated and not run to CLEAN: the ledger holds 0853 to 0861, applied by another
--     branch, and this branch has no files for them.
--
-- ══ (4) THE READS ══════════════════════════════════════════════════════════════════

-- two sets of one kind in one cell of one wall, or a set in a wall with no cell (expect no row)
SELECT wall_stall_id, kind, wall_cell, count(*) FROM public.ottoq_wheel_sets
 WHERE state = 'in_wall' GROUP BY 1, 2, 3 HAVING count(*) > 1 OR wall_cell IS NULL;

-- what the snapshot carries for a run (the run's own id in place of :run)
SELECT public.ottoq_wheel_walls_state(:run);

-- the walls, with each set's cell
SELECT stall_code, new_sets, worn_sets, sets FROM public.ottoq_wheel_wall_board
 WHERE depot_id = '11111111-1111-1111-1111-111111111111' ORDER BY stall_code;

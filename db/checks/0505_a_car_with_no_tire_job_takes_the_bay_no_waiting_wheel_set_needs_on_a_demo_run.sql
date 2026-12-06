-- 0505  **With a due car's wheel set in NASH-SVC-02's wall and both service bays free, a car with no tire job was seated
--        in NASH-SVC-01 (0865), and the due car was seated in its wall's bay one tick after it was ready.**
--        Production database, 2026-12-06 16:51 UTC to 17:04 UTC (10:51 AM to 11:04 AM CT). Rule 8: the twin depot.
--        Rule 12: one demo run started to see the change working, read, and stopped; no pair, no sweep. One seed:
--        readings, not ranges.
--
-- ══ (1) THE CHANGE ═════════════════════════════════════════════════════════════════
--
--   0865 (ledger 20261206165143, 10:51 AM CT): ottoq.ottoq_stall_free_between orders free service bays by
--   public.ottoq_wheel_wall_sets_due_at first, then by distance from the entrance as before. An order, not a gate.
--   It closes G564 (db/checks/0503 §3).
--
-- ══ (2) THE RUN: b7f4f22f-741c-4709-b350-2ac1afe8d660 ══════════════════════════════
--
--   Started by me as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL)
--   at 16:51:58 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 6553825313162763930. Stopped through
--   public.ottoq_sim_stop_and_reset at 17:03:36 UTC, at sim 15:29:11 (start 14:00:00).
--   - THE DRAW. 15 sets: 14 ordered, and 1 in NASH-SVC-01's wall for the 1 car that was due (03d72f9c, 2.9 mm).
--     NASH-SVC-02 is the nearer bay (272 against 284), so the old order already left NASH-SVC-01 alone: as drawn, the
--     run could not show the change.
--   - THE SET MOVED BY HAND, to put the run in G564's case. At sim 14:01:56, with the run slowed to 1x:
--     public.ottoq_twin_wheel_set_not_delivered(03d72f9c) (the research wing's injector), then
--     public.ottoq_wheel_set_received for b2222222's set (3.0 mm, not due; it went to NASH-SVC-01 cell 0) and for
--     03d72f9c's set (it went to NASH-SVC-02 cell 0). After it public.ottoq_wheel_wall_sets_due_at read
--     NASH-SVC-01 0 and NASH-SVC-02 1.
--   - A HOLD AHEAD. At sim 14:47:24 the planner held NASH-SVC-01 (19:03 to 19:15) for b73b5763's tire_rotation.
--     The old order would have held NASH-SVC-02. A second hold ahead, 0ea2ccfe at 15:07:47, was on NASH-SVC-01 too.
--   - THE SEAT THAT G564 IS ABOUT. At sim 14:50:05 car 87098f16, with no tire job (source service_sequencing, 45
--     minutes), was seated with both service bays free. It was given NASH-SVC-01. The old order gave NASH-SVC-02.
--   - AN ORDER, NOT A GATE. At sim 14:51:23 b73b5763 was seated for its rotation in NASH-SVC-02, the only free bay,
--     until 15:03:23. No bay was kept empty for the due car, which was still charging.
--   - THE DUE CAR. 03d72f9c charged until sim 15:00:02, was in a wash bay from 15:07:20 to 15:14:16, and was booked
--     NASH-SVC-02 for tire_replacement at 15:14:44, the next tick (28 sim-seconds). At 15:26:44 its set read fitted,
--     its tread 8.0 mm, and its worn set stood in NASH-SVC-02's floor cell 0. It was staged to leave at 15:27:45.
--     Under the old order 87098f16 would have held NASH-SVC-02 from 14:50:05 to 15:35:05, and the due car could not
--     have been seated before 15:35:05, about 21 sim-minutes later than it was. That is a reading of the bookings'
--     windows, not a second run.
--
-- ══ (3) WHAT THIS DOES NOT SHOW ════════════════════════════════════════════════════
--
--   - One run, one seat of the kind, and the set was put in the nearer bay's wall by hand.
--   - The case of run d18e75f2 (2026-12-05): the due car's bay taken by a car with no tire job while the other bay
--     was in use and the due car was still charging. 0865 does not change that seat. The due car there waited 24.5
--     sim-minutes (16:46:36 to 17:11:16). To change it a free bay would be kept empty while a ready car waits
--     (rule 14); not built, Chase's to decide.
--   - A hold made ahead for a car with no tire job is not moved when a set is later loaded into that bay's wall.
--     Not seen on this run.

SELECT st.stall_code, left(b.vehicle_id::text, 8) AS car, b.state, b.need_atom, b.source, b.booked_at_sim, b.during
  FROM public.ottoq_stall_bookings b JOIN public.stalls st ON st.id = b.stall_id
 WHERE b.sim_run_id = 'b7f4f22f-741c-4709-b350-2ac1afe8d660'
   AND st.depot_id = '11111111-1111-1111-1111-111111111111' AND st.stall_type::text = 'service_bay'
 ORDER BY b.booked_at_sim, lower(b.during);

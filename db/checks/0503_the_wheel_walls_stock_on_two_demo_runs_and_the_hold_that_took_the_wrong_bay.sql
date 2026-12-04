-- 0503  **OTTO-Q reads the wheel walls' stock before it seats a tire replacement. On the first demo run a car whose set
--        was held back waited in parking with a service bay free, and was seated in the bay whose wall held its set one
--        tick after the set arrived. The run also found the planner holding the other bay ahead; 0863 fixed that, and on
--        the second run the bay held ahead at the start was the bay whose wall held the set.**
--        Production database, 2026-12-04 22:13 UTC to 22:39 UTC (4:13 PM to 4:39 PM CT). Rule 8: the twin depot.
--        Rule 12: two demo runs started to see the two changes working, read, and stopped; no pair, no sweep. One seed
--        each: readings, not ranges. (The number 0503 and the finding G563 leave a gap on purpose: another branch has
--        applied 0853 to 0861 today and its check files are not all pushed.)
--
-- ══ (1) THE CHANGES ════════════════════════════════════════════════════════════════
--
--   0862 (ledger 20261204221916, 4:19 PM CT): public.ottoq_wheel_walls (the twin depot's 2 service bays, 3 new sets and
--   3 worn sets each) and public.ottoq_wheel_sets (a set of 4 wheels for a named car: ordered, on site, in a wall,
--   fitted; the wheels that come off are a worn set in the same bay). A trigger on vehicle_need_profile keeps the sets
--   with the tread. A car whose replacement is due and whose set is not in a wall is not sent to a service bay
--   (public.ottoq_wheel_set_waits, read by both doors of the decide tick), and a service bay is chosen for a due car only
--   if its wall holds the car's set (public.ottoq_wheel_wall_admits, read by ottoq.ottoq_enact_space_assignment).
--   0863 (ledger 20261204222700, 4:27 PM CT): the planner's forward hold reads the same two rules, and a hold the set's
--   place makes wrong is released.
--
-- ══ (2) THE FIRST RUN: a0002d98-1511-4ebf-a169-bc0bbf297554 (checks 0862) ══
--
--   Started by me as the cockpit starts one: public.ottoq_operator_start_run('busy_day', NULL, 'operator_demo', NULL)
--   at 22:20:11 UTC, then public.ottoq_set_playback(run, 'live', 8). Seed 4627760302012613170. Stopped through
--   public.ottoq_sim_stop_and_reset at 22:25:42 UTC, after 71 ticks, at sim 14:41:32 (start 14:00:00).
--   - THE DRAW. The run's start drew 15 sets for the twin depot: 14 ordered (tread under 3.5 mm) and 1 on site for the 1
--     car that was due (03d72f9c, 2.9 mm), loaded into NASH-SVC-01's wall at the start clock. The sets of the world
--     before it were gone.
--   - THE SET HELD BACK. At sim 14:01 I put that car's set back to 'ordered' with the twin's injector
--     (public.ottoq_twin_wheel_set_not_delivered). The car reached the depot and was parked at sim 14:08:42
--     (booked into NASH-STG-E011 then; staged_awaiting_service, need_service). From then to sim 14:26 it was not sent to a bay, with
--     NASH-SVC-01 free at the read at sim 14:25; public.ottoq_wheel_sets_waiting named it ("This car's wheel set is
--     ordered and has not arrived.") and public.ottoq_departure_clear answered false.
--   - THE SET RECEIVED. At sim 14:26:14 I received the set (public.ottoq_wheel_set_received); it went into
--     NASH-SVC-01's wall. At the next tick, sim 14:26:39, OTTO-Q sent the car: enter_service, need tire_replacement,
--     NASH-SVC-01, 12 minutes. At sim 14:38:39 the bay exit set the tread to 8.0 mm; the set's row read fitted, from
--     NASH-SVC-01's wall, in NASH-SVC-01, and a worn set was in NASH-SVC-01's floor tier. The car went on to charge.
--   - WHAT IT FOUND (G563). At the run's start (sim 14:00:07) the planner had held NASH-SVC-02 from 15:29 to 15:41 for
--     this car's tire_replacement, while its set was in NASH-SVC-01's wall. 0862 gated the doors that send a car and
--     not ottoq.ottoq_book_workflow_legs, which holds a bay ahead through ottoq.ottoq_find_and_book_stall. When the car
--     was sent, 0862's gate in ottoq.ottoq_enact_space_assignment refused that hold and chose NASH-SVC-01 (the hold read
--     'superseded'), so the car was not seated wrong; a bay had been held 26 sim-minutes for a car that would not use it.
--
-- ══ (3) THE SECOND RUN: 1723c09e-fe8d-4621-832f-4ff8a425f8da (checks 0863) ══
--
--   Started the same way at 22:27:04 UTC. Seed 5918587147850092119. Stopped through
--   public.ottoq_sim_stop_and_reset at 22:39:04 UTC, after 157 ticks, at sim 15:33:56 (start 14:00:00).
--   - THE DRAW. 11 sets: 9 ordered, and 2 on site for the 2 cars that were due (54aeb4ca and a24e3f67, both 2.9 mm),
--     loaded one into each wall: 54aeb4ca's in NASH-SVC-01, a24e3f67's in NASH-SVC-02.
--   - THE HOLD AHEAD. At sim 14:00:07 the planner held NASH-SVC-01 from 14:43 to 14:55 for 54aeb4ca's tire_replacement:
--     the bay whose wall holds its set. (On the first run, before 0863, the same step took NASH-SVC-02 for a car whose
--     set was in NASH-SVC-01.)
--   - THE FIRST CAR. 54aeb4ca finished its charge at its post and was seated in NASH-SVC-01 at sim 14:10:51 (the hold,
--     moved up). At sim 14:22:51 its tread read 8.0 mm; the set read fitted, from NASH-SVC-01's wall, in NASH-SVC-01;
--     a worn set was in NASH-SVC-01's floor tier; the car was staged to leave (need_deploy).
--   - THE SECOND CAR, AND WHAT IT COST (G564, open). a24e3f67 finished its charge by sim 14:35 (read then at 100%,
--     need_service). NASH-SVC-02, the bay whose wall held its set, was in use by another car's 45-minute service
--     (44444820, service_due, sim 14:33:19 to 15:18:19). The car waited in parking, and NASH-SVC-01 had no car from
--     sim 14:22:51 to the run's stop. At sim 15:19:01, 42 seconds after NASH-SVC-02 was free, OTTO-Q sent it:
--     enter_service, tire_replacement, NASH-SVC-02. At sim 15:31:01 its tread read 8.0 mm, the set read fitted from
--     NASH-SVC-02's wall in NASH-SVC-02, a worn set was in that floor tier, and the car was staged to leave (ready).
--     So the car waited about 44 sim-minutes for its wall's bay with the other bay free. That is the rule working: an
--     arm cannot reach the other bay's wall. The wait came from where the other car was seated: it owed no tire job
--     and could have used either bay. Not built: a car with no tire job takes the bay that no car in the line needs
--     for its set. One car, one run.
--
-- ══ (4) NOT VERIFIED, AND OPEN ═════════════════════════════════════════════════════
--
--   - A WALL WITH NO FREE CELL. Neither run had more than 1 new set in a wall. A set that stays 'on_site' because a
--     wall's 3 cells are full, and the car that then waits, were not seen on a run. The load's order is in the function
--     and was not exercised past 2 sets.
--   - THE FLOOR TIER FULL. The fourth worn set in one bay, which records the oldest as collected, was not seen.
--   - A SET ORDERED INSIDE A RUN. Tread does not wear inside a run, so no reading crossed the order line on a run. The
--     apply's probe did it by hand (a reading of 2.6 mm ordered a set).
--   - A CAR SEATED AWAY FROM ITS WALL. The decide tick's doors and the forward hold are gated; a seat that began before
--     a set moved is left alone and would be recorded with fitted_in_stall_id different from the wall. Not seen.
--   - THE ASSUMPTIONS. The 3.5 mm order line; a due car's set is on site at a run's start; 3 sets of each kind a bay.
--     No supplier lead time, no wear rate, no collection of worn sets is modeled.
--   - THE YARD. The twin's snapshot does not carry the walls; the 3D bay still draws a stand-in stock.
--   - vehicle_need_profile is one row a car across runs (G163), and so are the sets that follow it: a start at the twin
--     depot replaces them.
--   - scripts/check-drift.sql was regenerated and not run to CLEAN: the ledger holds 0853 to 0861, applied by another
--     branch today, and this branch has no files for them.
--
-- ══ (5) THE READS ══════════════════════════════════════════════════════════════════

-- the walls and what they hold
SELECT stall_code, new_set_cells, new_sets, worn_set_cells, worn_sets, sets FROM public.ottoq_wheel_wall_board
 WHERE depot_id = '11111111-1111-1111-1111-111111111111' ORDER BY stall_code;

-- each car that waits for its set, and why
SELECT vehicle_id, fleet_operator_id, tire_tread_mm, set_state, why FROM public.ottoq_wheel_sets_waiting
 WHERE depot_id = '11111111-1111-1111-1111-111111111111';

-- every set of this world, by kind and state
SELECT kind, state, count(*) FROM public.ottoq_wheel_sets
 WHERE depot_id = '11111111-1111-1111-1111-111111111111' GROUP BY 1, 2 ORDER BY 1, 2;

-- a due car, its set, and the service bay it is booked into (the run's own id in place of :run)
SELECT v.id, p.tire_tread_mm, ws.state AS set_state, w.stall_code AS wall, f.stall_code AS fitted_in, ws.fitted_at,
       (SELECT jsonb_agg(jsonb_build_object('stall', s.stall_code, 'state', b.state, 'during', b.during) ORDER BY b.booked_at)
          FROM public.ottoq_stall_bookings b JOIN public.stalls s ON s.id = b.stall_id
         WHERE b.vehicle_id = v.id AND s.stall_type::text = 'service_bay') AS bay_bookings
  FROM public.ottoq_wheel_sets ws
  JOIN public.vehicles v ON v.id = ws.vehicle_id
  JOIN public.vehicle_need_profile p ON p.vehicle_id = v.id
  LEFT JOIN public.stalls w ON w.id = ws.wall_stall_id
  LEFT JOIN public.stalls f ON f.id = ws.fitted_in_stall_id
 WHERE ws.depot_id = '11111111-1111-1111-1111-111111111111' AND ws.kind = 'new' AND ws.state IN ('in_wall', 'fitted');

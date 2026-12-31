-- P4, fixes to faults of the rig itself. LAB ONLY (p2_capacity/capacity_day.py --lab-sql); never applied to production.
--
-- Each one was found by reading finished lab days of 2026-12-29 (README.md, "what was missing"). None of them makes the
-- depot faster than it is: each removes something the lab did to a car that no depot would do.
--   1. Lost contact. The recall rule takes a car's last message, from before it left, as its age: a car whose first packet
--      out is lost is called straight back (about 3% of departures). The age now starts at the departure, or at the
--      start of the run for a car already out by then.
--   2. A car called home for a fault gets the fault looked at. The visit's fault flag was a 2% draw that never read why
--      the car was called, so 17 of 17 fault calls got no repair and 13 of those cars went out again (rule 9).
--   3. Parking stalls held for a car that is not on them are given back. Overnight holds were never released when their
--      car was placed elsewhere or had gone out again, and up to 88 of 101 parking stalls stood empty and booked.
--   4. The Cybercab's battery is 47.6 kWh, not 75 (EPA certification, June 2026).
--   5. A service bay in use is free from the end of the job in it. The booking step read the end of the car's old plan
--      step, up to an hour and a half later: on 2 September (run e7c980c3) a broken car waited 48 minutes beside two
--      empty bays, and two more waited 67 and 50 behind it.
--   6. A trouble code that comes after the car was called is repaired before the car leaves. A visit's work is written at the call, and the checks
--      inside the depot read the car's need profile, where a code from the road is never written: 1 of 2,423 departures (550 cars, a Saturday,
--      run cc74a87e) left with a safety-critical code open, beside an empty bay (rule 9). From rules 11 on any open fault counts, not only a serious one or
--      a third small one: p4_codes.sql has the last word on that line, and on 7.
--   7. A car that had a collision and can still drive is looked at in a service bay. The twin wrote each collision down and did nothing else: the car
--      worked on. (A car that has to be towed is put in the yard with no visit and stays there: the engine's own path, left as it is.)
--   8. What each car leaves with is written down, so that a day can be checked for 6 without asking the engine's own checks.
-- About one car at a time still has no stall of its own at night, for up to 12 minutes, while parking stalls are held for
-- cars on a post. It costs nobody a wait.
-- Every edit fails loudly if the text it replaces is not there exactly once.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE SCHEMA IF NOT EXISTS lab;
CREATE OR REPLACE FUNCTION lab.swap(p_fn regprocedure, p_old text, p_new text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE d text := pg_get_functiondef(p_fn); n int := (length(d) - length(replace(d, p_old, ''))) / length(p_old);
BEGIN
  IF n <> 1 THEN RAISE EXCEPTION 'lab.swap: % holds the text % times, not once: %', p_fn, n, left(p_old, 120); END IF;
  EXECUTE replace(d, p_old, p_new);
END $f$;
CREATE OR REPLACE FUNCTION lab.fn(p_schema text, p_name text) RETURNS regprocedure LANGUAGE sql STABLE AS $f$
  SELECT p.oid::regprocedure FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = p_schema AND p.proname = p_name
$f$;

-- 1. lost contact
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  'ELSE EXTRACT(EPOCH FROM (p_sim_clock_now - v_pkt.sim_clock_at))/60.0 END;',
  'ELSE EXTRACT(EPOCH FROM (p_sim_clock_now - GREATEST(v_pkt.sim_clock_at, v_v.dispatched_at,
                               (SELECT lr.sim_clock_start FROM public.ottoq_sim_runs lr WHERE lr.sim_run_id = p_sim_run_id))))/60.0 END;');
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  'AND EXTRACT(EPOCH FROM (p_sim_clock_now - v_v.dispatched_at))/60.0 >= v_comms_stale * p_horizon_min)',
  'AND EXTRACT(EPOCH FROM (p_sim_clock_now - GREATEST(v_v.dispatched_at,
             (SELECT lr.sim_clock_start FROM public.ottoq_sim_runs lr WHERE lr.sim_run_id = p_sim_run_id))))/60.0 >= v_comms_stale * p_horizon_min)');

-- 2. a fault call is a fault visit
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_observe_asset'),
  '''fault'', ottoq_sim_seeded_random(p_seed, v_salt || '':fault'') < COALESCE((v_plan->>''fault_repair_p'')::numeric, 0.02),',
  '''fault'', ottoq_sim_seeded_random(p_seed, v_salt || '':fault'') < COALESCE((v_plan->>''fault_repair_p'')::numeric, 0.02)
             OR EXISTS (SELECT 1 FROM public.ottoq_vehicle_wear wf WHERE wf.vehicle_id = p_vehicle_id AND wf.sim_run_id = p_sim_run_id
                          AND (wf.worst_open_dtc_rank <= 1 OR wf.open_dtc_count >= 3)),');

-- 3. a hold whose stall is empty, and whose time has come, is not holding anything
SELECT lab.swap(lab.fn('ottoq', 'ottoq_place_unplaced_vehicles'),
  'BEGIN
  FOR v_rec IN
    SELECT v.id, v.current_state::text AS st',
  'BEGIN
  UPDATE public.ottoq_stall_bookings b
     SET state = ''released'', released_at = p_clock, release_reason = ''lab: held for a car that is elsewhere''
    FROM public.stalls s, public.vehicles w
   WHERE b.sim_run_id = p_sim_run_id AND b.state = ''held'' AND b.purpose IN (''perimeter_hold'', ''temp_hold'')
     AND lower(b.during) <= p_clock AND s.id = b.stall_id AND w.id = b.vehicle_id
     AND s.current_vehicle_id IS DISTINCT FROM b.vehicle_id
     AND NOT (s.reserved_by = b.vehicle_id AND COALESCE(s.reservation_expires_at, p_clock) > p_clock);
  UPDATE public.ottoq_stall_bookings b
     SET state = ''done'', during = tstzrange(lower(b.during), p_clock, ''[)''), released_at = p_clock, release_reason = ''lab: the car has left the stall''
    FROM public.stalls s, public.vehicles w
   WHERE b.sim_run_id = p_sim_run_id AND b.state = ''active'' AND b.purpose IN (''perimeter_hold'', ''temp_hold'')
     AND lower(b.during) < p_clock AND upper(b.during) > p_clock AND s.id = b.stall_id AND w.id = b.vehicle_id
     AND s.current_vehicle_id IS DISTINCT FROM b.vehicle_id AND w.current_stall_id IS DISTINCT FROM b.stall_id;
  FOR v_rec IN
    SELECT v.id, v.current_state::text AS st');
--    and a car without a stall is not passed over for good because sixty others sort before it
SELECT lab.swap(lab.fn('ottoq', 'ottoq_place_unplaced_vehicles'),
  '     ORDER BY v.id
     LIMIT GREATEST(p_max, 1)
  LOOP
    v_disp :=',
  '     ORDER BY v.last_state_change, v.id
     LIMIT GREATEST(p_max, 1)
  LOOP
    v_disp :=');
--    and a car that is parked while it still counts as "at the gate" was seen by no step that fills a service bay (14 of 674 arrivals on a 650-car day;
--    one stood 81 minutes beside an empty bay). It stands in a stall, so it is staged
SELECT lab.swap(lab.fn('ottoq', 'ottoq_place_unplaced_vehicles'),
  '             SET current_stall_id = v_stall, last_state_change = p_clock
           WHERE id = v_rec.id;',
  '             SET current_stall_id = v_stall, last_state_change = p_clock,
                 current_state = CASE WHEN current_state = ''arrived_at_gate'' THEN ''staged_awaiting_service''::public.vehicle_state ELSE current_state END
           WHERE id = v_rec.id;');

-- 4. the Cybercab
UPDATE public.vehicles SET battery_capacity_kwh = 47.6
 WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND model ILIKE '%cybercab%';

-- 5. a service bay's free time is read from the booking of the job in it
SELECT lab.swap(lab.fn('ottoq', 'ottoq_stall_free_between'),
  '                 COALESCE(
                   (SELECT min(l.planned_end_sim)',
  '                 COALESCE(
                   (SELECT max(upper(b2.during)) FROM public.ottoq_stall_bookings b2
                     WHERE b2.sim_run_id = p_sim_run_id AND b2.stall_id = s.id AND s.stall_type::text = ''service_bay''
                       AND b2.vehicle_id = s.current_vehicle_id AND b2.state = ''active'' AND upper(b2.during) > g.now_sim),
                   (SELECT min(l.planned_end_sim)');

-- 6. a code that comes on the way home, or a third small one, is work the car owes: what the car still owes is read from the run's own ledger of open codes as well
--    (the check at the charger puts it on the visit, and the check at the door holds the car until it is done)
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'p.worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,',
  'LEAST(p.worst_fault_severity, CASE WHEN w.worst_open_dtc_rank <= 1 THEN 1 WHEN w.open_dtc_count >= 3 THEN 3 END)::smallint AS worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,');

-- 7. a collision (10.3 in a million miles, 53 in 100 of them towed: the twin's own draw, from what Waymo filed) counts as a serious fault of that car: it is called home at once
--    and gets a repair of the engine's own length, 30 to 119 minutes. How long a real one takes nobody has measured for us. A towed car gets no visit from the engine, so it gets
--    no repair either: it stands in the yard and works no more on that run, as if it had gone to a body shop
CREATE OR REPLACE FUNCTION lab.after_collision() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  UPDATE public.ottoq_vehicle_wear SET worst_open_dtc_rank = LEAST(worst_open_dtc_rank, 1), open_dtc_count = open_dtc_count + 1 WHERE vehicle_id = NEW.vehicle_id AND sim_run_id = NEW.sim_run_id;
  RETURN NULL;
END $f$;
CREATE TRIGGER lab_after_collision AFTER INSERT ON public.ottoq_vehicle_incidents FOR EACH ROW EXECUTE FUNCTION lab.after_collision();

-- 8. the open codes of each car as it leaves
CREATE TABLE lab.left_with (sim_run_id uuid, vehicle_id uuid, at timestamptz, codes integer, worst integer);
CREATE OR REPLACE FUNCTION lab.note_leaving() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  INSERT INTO lab.left_with SELECT NEW.sim_run_id, NEW.vehicle_id, NEW.dispatched_at, w.open_dtc_count, w.worst_open_dtc_rank FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = NEW.vehicle_id AND w.sim_run_id = NEW.sim_run_id;
  RETURN NULL;
END $f$;
CREATE TRIGGER lab_note_leaving AFTER INSERT ON public.ottoq_vehicle_dispatches FOR EACH ROW EXECUTE FUNCTION lab.note_leaving();

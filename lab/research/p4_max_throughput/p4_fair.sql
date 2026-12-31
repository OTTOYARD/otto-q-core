-- P4, small faults the audit's checkers found in how cars are ordered, sent out and cleaned. LAB ONLY; run after
-- p4_traps.sql. Never applied to production.
--   1. The charging line. The twin marked 3 in 10 day arrivals "immediate dispatch" by a random draw, and those cars went to the
--      front of the line for a post: on the 500-car Saturday they waited 1.2 minutes on average and the others 6.9. A random
--      draw can put one owner's car behind another's (CLAUDE.md rule 14). No car is marked now.
--      And the line is first come, first served. The engine's own order (0642) weighs a car's wait against the minutes its charge
--      takes, so a car with a short charge goes ahead of one with a long charge. No owner is named in it, but the cars with the long
--      charges are one owner's: on three finished days of rules 6 the Waymo cars waited 5.0, 7.4 and 5.1 minutes on average and the
--      Teslas 3.2, 5.0 and 3.7, and a later car went ahead of a waiting Waymo 80, 97 and 64 times. A car's wait counts from the
--      minute it stood parked at its calling line with no rider, in the city or here (lab.at_line, kept by p4_appointments.sql), so
--      a car that waited in the street does not wait again at the gate. A car that owes the bays work still changes places with its
--      own owner's cars only (0781). In the fast model, 24 days each: a normal weekday, a Thursday, a Saturday, July and January
--      hold the same fleets in either order, and the longest wait is shorter in this one (625 cars: 68 minutes against 115).
--   2. Cars sent out to riders. A car driving home was still counted as serving riders until it reached the gate, so its
--      replacement left up to half an hour late. Only cars that are out count now for the dispatcher; the service flow's rush test still counts cars driving home.
--   3. Sensors. A car came home for dirty sensors at 0.35 on the twin's soil scale, and the arrival check cleaned them only from
--      0.35 up, so a car at 0.30 left as it was and came back for it hours later. A car that is here now has them cleaned on every
--      visit (5 minutes, while it charges; rules 4 to 9: from 0.20 up). The trip home for them keeps its own line, and most of those
--      trips remain: a car that left clean reaches 0.35 after 220 to 390 km, which a large battery can drive on one charge.
--      And a clean the arrival check measured is done: a second random draw struck 9 of 879 off, and those cars left dirty.
--      Rules 10: and a car whose sensors are due is called in that minute, like one with a rider's report (lab_sensor_call 1). The
--      engine refuses that call while its own forecast of the charging line is over 30 minutes. On the finished days of rules 9 (475
--      cars) 43 to 58 in 100 of these cars drove on with sensors that were due, for more than half an hour and for up to 11 hours,
--      and no figure showed it. "A need is a need once it is due" (CLAUDE.md, rule 9). score_day.py now counts those minutes as a wait.
--   4. Leaving. The twin marked 3 in 4 night arrivals "hold" by a random draw, and those cars left last. No car is marked now.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('lab_clean_here_from', 'LAB: soil at or above which a car already at the depot has its sensors cleaned (0: on every visit); the trip home for it keeps sensor_soil_threshold.', 0, 0, 1, 'public.ottoq_arch_found_needs'),
       ('lab_sensor_call', 'LAB: 1 = a car whose sensors are due (sensor_soil_threshold) is called home in that minute; 0 = only while the engine''s own forecast of the charging line is 30 minutes or less, as today.', 1, 0, 1, 'public.ottoq_recall_naive_threshold_v1')
ON CONFLICT (param_key) DO NOTHING;
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  '  IF (v_pkt_age_min IS NULL',
  '  -- LAB (p4_fair.sql, 3): sensors that are due call the car at once, whatever the chargers are doing
  IF COALESCE(v_w.soil_index, 0) >= v_sensor_soil AND ottoq_policy_get(p_sim_run_id, ''lab_sensor_call'', 1) >= 1 THEN
    RETURN QUERY SELECT true,''sensor_soil'',''urgent'',5::smallint,false,0::smallint,v_eta_min,v_ev; RETURN;
  END IF;
  IF (v_pkt_age_min IS NULL');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_observe_asset'), 'COALESCE((v_plan->>''immediate_dispatch_p_day'')::numeric, 0.30)', '0.0');
CREATE TABLE IF NOT EXISTS lab.at_line (dispatch_id uuid PRIMARY KEY, car uuid NOT NULL, since timestamptz NOT NULL, at_min float8 NOT NULL, parked_min float8 NOT NULL);
CREATE OR REPLACE FUNCTION lab.street_min(p_run uuid, p_vehicle uuid) RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT COALESCE((SELECT l.parked_min FROM lab.at_line l WHERE l.dispatch_id = (SELECT d.dispatch_id FROM public.ottoq_vehicle_dispatches d
                     WHERE d.vehicle_id = p_vehicle AND d.sim_run_id = p_run ORDER BY d.dispatched_at DESC LIMIT 1)), 0)::numeric
$f$;
SELECT lab.swap(lab.fn('public', 'ottoq_charge_order_keys'), 'CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END,', 'CASE WHEN v_mon AND m.minutes IS NOT NULL THEN w.wait_min + lab.street_min(p_sim_run_id, v.id) END,');
SELECT lab.swap(lab.fn('public', 'ottoq_charge_order_keys'), 'CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END AS minutes_key,', 'CASE WHEN v_mon AND m.minutes IS NOT NULL THEN w.wait_min + lab.street_min(p_sim_run_id, v.id) END AS minutes_key,');
SELECT lab.swap(lab.fn('public', 'ottoq_cabin_post_stops'), '(q.wait_min + v_cycle) / v_cycle >= v_head_key', 'q.wait_min >= v_head_key');      -- a car that waits for a post for its cabin clean only: its turn by the same clock
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_observe_asset'), 'COALESCE((v_plan->>''overnight_hold_p_night'')::numeric, 0.75)', '0.0');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_auto_dispatch_tick'), 'WHERE sim_run_id = p_sim_run_id AND status IN (''active'', ''returning'');', 'WHERE sim_run_id = p_sim_run_id AND status = ''active'';');
SELECT lab.swap(lab.fn('public', 'ottoq_arch_found_needs'),
  'AND r.soil >= public.ottoq_policy_get(p_sim_run_id, ''sensor_soil_threshold'', 0.35)',
  'AND r.soil >= LEAST(public.ottoq_policy_get(p_sim_run_id, ''sensor_soil_threshold'', 0.35), public.ottoq_policy_get(p_sim_run_id, ''lab_clean_here_from'', 0))');
SELECT lab.swap(lab.fn('public', 'ottoq_arch_raise_needs'),
  'x.e || jsonb_build_object(''must_do'', true) || v_mark',
  'x.e || jsonb_build_object(''must_do'', true) || v_mark || CASE WHEN f ->> ''svc'' = ''sensor_clean'' THEN ''{"confirm_required": false}''::jsonb ELSE ''{}''::jsonb END');

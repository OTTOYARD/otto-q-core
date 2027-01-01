-- first_step_check.sql : did Chase's rules of 2026-12-30 and 2026-12-31 hold in the newest run of the twin depot? One row a question, with what the answer should be.
-- For the demo run after "The first step that is ready" (TO_PRODUCTION.md), once the draft files 0871 to 0898 are in and their switches are on. It only reads. Another run: put its id into the first line of WITH.
-- psql -d DB -f first_step_check.sql, or the Supabase SQL editor.
-- The first row also says how many of the 12 switches stand as that step sets them, now and not when the run was played. With no_car_works_with_an_open_fault off nobody writes the list of open codes, so the questions on faults then find none, and that says nothing.
WITH run AS (SELECT sim_run_id AS id, sim_clock_start AS t0, sim_clock_current AS t1 FROM public.ottoq_sim_runs ORDER BY started_at DESC LIMIT 1),
trips AS (SELECT d.vehicle_id, d.dispatched_at AS left_at, d.returning_started_at AS called_at, d.actual_return_at AS gate_at, d.return_trigger AS why, d.return_evidence->'open_codes' AS named, (d.return_evidence->>'soc_at_decision')::numeric AS pct
            FROM public.ottoq_vehicle_dispatches d, run WHERE d.sim_run_id = run.id),
codes AS (SELECT o.vehicle_id, o.code, o.since, o.closed_at, o.service, COALESCE(r.no_charge_before_repair, false) AS repair_first
            FROM public.ottoq_open_codes o JOIN run ON o.sim_run_id = run.id LEFT JOIN public.ottoq_dtc_response r ON r.dtc_code = o.code WHERE o.is_fault
          UNION ALL          -- a fault that the car had before the run stands in no list, only in the call for it. Nobody has sorted those codes, so each counts as a battery or power fault. Open until the visit's repair is done
         (SELECT DISTINCT ON (t.vehicle_id) t.vehicle_id, t.named::text || ' from before the run', run.t0,
                 (SELECT min((a->>'done_at')::timestamptz) FROM public.ottoq_visit_needs v, jsonb_array_elements(v.atoms) a WHERE v.sim_run_id = run.id AND v.vehicle_id = t.vehicle_id AND a->>'svc' = 'fault_repair' AND (a->>'done_at')::timestamptz > t.called_at),
                 'fault_repair', true
            FROM trips t, run WHERE t.why LIKE 'fault%' AND jsonb_array_length(COALESCE(t.named, '[]')) > 0
             AND NOT EXISTS (SELECT 1 FROM public.ottoq_open_codes o WHERE o.sim_run_id = run.id AND o.vehicle_id = t.vehicle_id AND t.named ? o.code) ORDER BY t.vehicle_id, t.called_at)),
-- a fault that came up while the car was out and had not been called: how long until its call
road AS (SELECT c.*, t.called_at, t.gate_at, t.why, extract(epoch FROM COALESCE(t.called_at, run.t1) - c.since) / 60 AS min_to_call
           FROM codes c CROSS JOIN run JOIN trips t ON t.vehicle_id = c.vehicle_id AND t.left_at <= c.since AND (t.called_at IS NULL OR t.called_at >= c.since)),
-- a fault for a service bay on a car that reached the gate: how long until the bay
bay AS (SELECT c.vehicle_id, c.code, g.gate_at, extract(epoch FROM COALESCE(b.at, run.t1) - g.gate_at) / 60 AS min_to_bay, b.at IS NULL AS not_yet
          FROM codes c CROSS JOIN run
          CROSS JOIN LATERAL (SELECT t.gate_at FROM trips t WHERE t.vehicle_id = c.vehicle_id AND t.gate_at >= c.since ORDER BY t.gate_at LIMIT 1) g
          LEFT JOIN LATERAL (SELECT min(lower(k.during)) AS at FROM public.ottoq_stall_bookings k JOIN public.stalls s ON s.id = k.stall_id
                              WHERE k.sim_run_id = run.id AND k.vehicle_id = c.vehicle_id AND s.stall_type::text = 'service_bay' AND upper(k.during) > g.gate_at
                                -- a car that is in the bay when the run stops: its booking ends as released, run_stopped
                                AND (k.state IN ('active', 'done') OR (k.state = 'released' AND k.release_reason = 'run_stopped' AND lower(k.during) <= run.t1))) b ON true
         WHERE c.service = 'fault_repair'),
-- the time when every service bay was taken, and of each such car's minutes at the depot those with a bay standing empty
taken AS (SELECT range_intersect_agg(x.held) AS at FROM (SELECT s.id, COALESCE(range_agg(tstzrange(lower(k.during), GREATEST(lower(k.during), COALESCE(k.released_at, upper(k.during))))) FILTER (WHERE k.stall_id IS NOT NULL), '{}') AS held
                                                           FROM public.stalls s JOIN public.depots d ON d.id = s.depot_id AND d.id = '11111111-1111-1111-1111-111111111111' CROSS JOIN run
                                                           LEFT JOIN public.ottoq_stall_bookings k ON k.stall_id = s.id AND k.sim_run_id = run.id AND (k.state IN ('active', 'done') OR (k.state = 'released' AND k.release_reason = 'run_stopped' AND lower(k.during) <= run.t1))
                                                          WHERE s.stall_type::text = 'service_bay' GROUP BY s.id) x),
kept AS (SELECT EXISTS (SELECT 1 FROM public.ottoq_stall_bookings k WHERE k.sim_run_id = run.id) AS yes FROM run),
waited AS (SELECT b.*, (SELECT COALESCE(sum(extract(epoch FROM upper(w) - lower(w))) / 60, 0) FROM unnest(tstzmultirange(tstzrange(b.gate_at, b.gate_at + b.min_to_bay * interval '1 minute')) - taken.at) w) AS min_idle FROM bay b, taken),
said AS (SELECT e.rule_code, count(*) AS asked, count(*) FILTER (WHERE NOT e.passed) AS refused FROM public.ottoq_rule_evaluations e, run
          WHERE e.sim_run_id = run.id AND e.rule_code IN ('HW.007.repair_before_charge', 'HW.008.no_open_fault_on_the_road') GROUP BY 1),
switches(key, wanted) AS (VALUES ('no_car_works_with_an_open_fault', 1), ('scheduled_wash_waits_for_a_visit', 1), ('camera_flag_daily_pct', 3), ('sensor_clean_every_visit', 1), ('recall_sensor_due_at_once', 1), ('return_latest_pct', 15),
                                 ('return_earliest_pct', 20), ('overnight_recall_enabled', 0), ('service_bay_stay_by_work', 1), ('service_bay_before_charge', 1), ('repair_before_charge', 1), ('boot_working_fleet', 1)),
stand AS (SELECT count(*) FILTER (WHERE s.at_it) || ' of ' || count(*) || ' switches as the step sets them' || COALESCE(', not ' || string_agg(s.key, ', ' ORDER BY s.key) FILTER (WHERE NOT s.at_it), '') AS words
            FROM (SELECT w.key, public.ottoq_policy_get(run.id, w.key, -1) = w.wanted AS at_it FROM switches w, run) s),
answers(n, question, answer, should_be) AS (
  SELECT 0, 'the run', id::text || ', ' || to_char(t0 AT TIME ZONE 'America/Chicago', 'YYYY-MM-DD HH24:MI') || ' to ' || to_char(t1 AT TIME ZONE 'America/Chicago', 'YYYY-MM-DD HH24:MI') || ' CT, ' || words || CASE WHEN yes THEN '' ELSE '. The nightly clean-up has been over this run: ask a newer one' END, 'the demo run, all 12 switches' FROM run, stand, kept
  UNION ALL SELECT 1, 'faults on the road', count(*)::text, 'about 5 a day with 116 cars' FROM road
  UNION ALL SELECT 2, 'the longest time from such a fault to the call home, minutes', COALESCE(round(max(min_to_call))::text, 'no fault'), '1 or 2' FROM road
  UNION ALL SELECT 3, 'departures with a fault open', count(*)::text, '0' FROM trips t JOIN codes c ON c.vehicle_id = t.vehicle_id AND c.since < t.left_at AND (c.closed_at IS NULL OR c.closed_at > t.left_at)
  UNION ALL SELECT 4, 'faults for a service bay: minutes from the gate to the bay, average and longest', CASE WHEN count(*) > 0 AND NOT (SELECT yes FROM kept) THEN 'cannot say: the nightly clean-up has taken this run''s bookings away' ELSE COALESCE(round(avg(min_to_bay)) || ', ' || round(max(min_to_bay)) || CASE WHEN bool_or(not_yet) THEN ' (' || count(*) FILTER (WHERE not_yet) || ' not in a bay yet)' ELSE '' END
              || ', and a bay stood empty for at most ' || round(max(min_idle)) || ' of a car''s minutes', 'no such fault') END,
            'a few minutes, unless both bays are taken: then a bay is empty for 1 or 2 of them' FROM waited
  UNION ALL SELECT 5, 'charges begun with a battery or power fault open', count(*)::text, '0 with repair_before_charge on' FROM public.ocpp_sessions s JOIN run ON s.sim_run_id = run.id
            JOIN codes c ON c.vehicle_id = s.vehicle_id AND c.repair_first AND c.since < s.started_at AND (c.closed_at IS NULL OR c.closed_at > s.started_at)
  UNION ALL SELECT 6, 'calls home for a wash day alone (wash_cadence)', count(*)::text, '0' FROM trips WHERE why = 'wash_cadence'
  UNION ALL SELECT 7, 'calls home within 5 minutes of the car''s leaving, and their reasons', count(*) || COALESCE(' (' || string_agg(DISTINCT why, ', ') || ')', ''), 'few: 0882 cures those for one lost message' FROM trips WHERE called_at <= left_at + interval '5 minutes' AND why <> 'prime_inbound'
  UNION ALL SELECT 8, 'the register: ' || c.code || ', asked and refused', COALESCE(s.asked, 0) || ', ' || COALESCE(s.refused, 0), 'asked, and refused only if a step before it slipped'
            FROM (VALUES ('HW.007.repair_before_charge'), ('HW.008.no_open_fault_on_the_road')) c(code) LEFT JOIN said s ON s.rule_code = c.code
  UNION ALL SELECT 9, 'calls home for a charge alone: how many, and the battery at the call, lowest, average and highest',
            count(*) FILTER (WHERE own) || COALESCE(', ' || round(min(pct) FILTER (WHERE own), 1) || ', ' || round(avg(pct) FILTER (WHERE own), 1) || ', ' || round(max(pct) FILTER (WHERE own), 1) || '%', '')
              || ' (in a night wave ' || count(*) FILTER (WHERE night) || ', for a long or cold way home ' || count(*) FILTER (WHERE NOT own AND NOT night) || ')',
            'between 15 and 20% (return_latest_pct and return_earliest_pct), or between an owner''s own percentages. No night wave, and few for the way home'
            FROM (SELECT t.*, why IN ('low_soc_reserve', 'ahead_of_rush') AS own, why IN ('surplus_to_demand', 'overnight_prestage') AS night FROM trips t WHERE why IN ('low_soc_reserve', 'ahead_of_rush', 'surplus_to_demand', 'overnight_prestage', 'critical_reserve')) c)
SELECT question, answer, should_be FROM answers ORDER BY n, question;

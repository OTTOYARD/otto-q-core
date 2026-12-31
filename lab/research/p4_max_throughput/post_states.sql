-- lab/research/p4_max_throughput/post_states.sql -- run in a finished lab replica (psql -At -f). Every 5-minute tick of
-- the day, what the fast-charge posts were doing, so a day's wait can be laid at the right door:
--   charging           a session open on the post
--   held_not_charging  a car on the post with no session open (the robot plugging or unplugging it, a car charged and not
--                      yet moved off, a car waiting for power)
--   reserved_empty     no car on it, reserved for one (a car on its way from the gate or the lot)
--   free_after_fault   empty, unreserved, and its last session ended in a fault (in repair, or until the next car plugs in)
--   free               empty, unreserved, nothing wrong
-- beside the cars waiting for their first charge (as p2_capacity/post_idle_while_waiting.sql counts them, whose post
-- grid this is). One JSON row per tick. Post state is rebuilt from stall.state_changed events. LAB ONLY, reads only.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
WITH run AS (SELECT sim_run_id, sim_clock_start AS t0, sim_clock_current AS t1 FROM ottoq_sim_runs WHERE run_by = 'ab_harness' ORDER BY started_at DESC LIMIT 1),
ticks AS (SELECT t FROM run, generate_series(run.t0, run.t1, interval '5 min') t),
posts AS (SELECT s.id AS stall_id FROM stalls s WHERE s.depot_id = '11111111-1111-1111-1111-111111111111' AND s.stall_type::text = 'dcfc'),
ev AS (SELECT e.entity_id AS stall_id, e.sim_clock_at AS at, e.event_seq, e.payload->'diff' AS d
         FROM ottoq_events e JOIN posts p ON p.stall_id = e.entity_id WHERE e.event_type = 'stall.state_changed'),
grid AS (
  SELECT tk.t, p.stall_id,
         COALESCE((SELECT NULLIF(o.d->'current_vehicle_id'->>'to','') FROM ev o WHERE o.stall_id = p.stall_id AND o.d ? 'current_vehicle_id' AND o.at <= tk.t ORDER BY o.at DESC, o.event_seq DESC LIMIT 1),
                  (SELECT NULLIF(o.d->'current_vehicle_id'->>'from','') FROM ev o WHERE o.stall_id = p.stall_id AND o.d ? 'current_vehicle_id' AND o.at > tk.t ORDER BY o.at, o.event_seq LIMIT 1)) AS occupant,
         COALESCE((SELECT NULLIF(o.d->'reserved_by'->>'to','') FROM ev o WHERE o.stall_id = p.stall_id AND o.d ? 'reserved_by' AND o.at <= tk.t ORDER BY o.at DESC, o.event_seq DESC LIMIT 1),
                  (SELECT NULLIF(o.d->'reserved_by'->>'from','') FROM ev o WHERE o.stall_id = p.stall_id AND o.d ? 'reserved_by' AND o.at > tk.t ORDER BY o.at, o.event_seq LIMIT 1)) AS reserved,
         EXISTS (SELECT 1 FROM ocpp_sessions s, run WHERE s.sim_run_id = run.sim_run_id AND s.stall_id = p.stall_id
                    AND s.started_at <= tk.t AND COALESCE(s.ended_at, 'infinity') > tk.t) AS charging,
         (SELECT s.status FROM ocpp_sessions s, run WHERE s.sim_run_id = run.sim_run_id AND s.stall_id = p.stall_id AND s.ended_at <= tk.t
           ORDER BY s.ended_at DESC LIMIT 1) = 'faulted' AS after_fault
    FROM ticks tk CROSS JOIN posts p),
vis AS (
  SELECT vn.visit_id, vn.vehicle_id, vn.arrived_at,
         (SELECT min(s.started_at) FROM ocpp_sessions s, run WHERE s.sim_run_id = run.sim_run_id AND s.vehicle_id = vn.vehicle_id AND s.started_at >= vn.arrived_at) AS first_charge
    FROM ottoq_visit_needs vn, run WHERE vn.sim_run_id = run.sim_run_id
     AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'cancelled')),
vstate AS (
  SELECT tk.t, v.visit_id,
         (SELECT COALESCE(e.payload->>'to', e.payload->'diff'->'current_state'->>'to') FROM ottoq_events e
           WHERE e.entity_id = v.vehicle_id AND e.event_type = 'vehicle.state_changed' AND e.sim_clock_at <= tk.t
             AND (e.payload ? 'to' OR e.payload->'diff' ? 'current_state') ORDER BY e.sim_clock_at DESC, e.event_seq DESC LIMIT 1) AS st
    FROM ticks tk JOIN vis v ON v.arrived_at <= tk.t AND (v.first_charge IS NULL OR v.first_charge > tk.t))
SELECT json_build_object(
  't', g.t,
  'waiting', (SELECT count(*) FROM vstate s WHERE s.t = g.t AND s.st IN ('staged_awaiting_service', 'arrived_at_gate')),
  'charging', count(*) FILTER (WHERE g.charging),
  'held_not_charging', count(*) FILTER (WHERE NOT g.charging AND g.occupant IS NOT NULL),
  'reserved_empty', count(*) FILTER (WHERE NOT g.charging AND g.occupant IS NULL AND g.reserved IS NOT NULL),
  'free_after_fault', count(*) FILTER (WHERE NOT g.charging AND g.occupant IS NULL AND g.reserved IS NULL AND COALESCE(g.after_fault, false)),
  'free', count(*) FILTER (WHERE NOT g.charging AND g.occupant IS NULL AND g.reserved IS NULL AND NOT COALESCE(g.after_fault, false)))
FROM grid g GROUP BY g.t ORDER BY g.t;

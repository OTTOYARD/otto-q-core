-- P4, when each job was asked for. LAB ONLY; run any time after p4_traps.sql. It changes nothing the engine does.
--
-- A car parked for the night can come due for a wash or a service while it stands there, and the engine then adds the job to
-- the open visit without noting the hour. Timed from the end of its charge, such a car reads as having waited all night for a
-- job nobody had asked for yet (smoke day 300_171717_smoke2: 9 of 106 "waits", the longest 935 minutes). This keeps the clock
-- at which each job of a visit first stands open, and score_day.py times the wait from there.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE TABLE IF NOT EXISTS lab.asked (visit_id uuid, svc text, vehicle_id uuid, bay text, at timestamptz, PRIMARY KEY (visit_id, svc));
CREATE OR REPLACE FUNCTION lab.note_asked() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  INSERT INTO lab.asked (visit_id, svc, vehicle_id, bay, at)
  SELECT NEW.visit_id, a->>'svc', NEW.vehicle_id, a->>'requires_bay', r.sim_clock_current
    FROM jsonb_array_elements(NEW.atoms) a, public.ottoq_sim_runs r
   WHERE r.sim_run_id = NEW.sim_run_id AND a->>'svc' IS NOT NULL AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
  ON CONFLICT DO NOTHING;
  RETURN NULL;
END $f$;
DROP TRIGGER IF EXISTS lab_asked ON public.ottoq_visit_needs;
CREATE TRIGGER lab_asked AFTER INSERT OR UPDATE OF atoms ON public.ottoq_visit_needs FOR EACH ROW EXECUTE FUNCTION lab.note_asked();
-- the jobs already open
INSERT INTO lab.asked (visit_id, svc, vehicle_id, bay, at)
SELECT n.visit_id, a->>'svc', n.vehicle_id, a->>'requires_bay', n.arrived_at
  FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
 WHERE n.status IN ('open', 'in_progress') AND a->>'svc' IS NOT NULL AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
ON CONFLICT DO NOTHING;

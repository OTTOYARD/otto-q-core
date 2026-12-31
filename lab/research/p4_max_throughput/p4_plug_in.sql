-- P4, the drive to the post and the plug. LAB ONLY; run after p4_traps.sql. Never applied to production.
--
-- What was missing: the twin puts a car on a post and starts the power in the same instant, so the drive in from the gate and
-- the arm's reach cost the post nothing. On the screen the same car takes about a minute and a half from the gate to its
-- stall at the site's 8.6 mph, and the arm needs 18.5 s more to connect (public.ottoq_arm_timings). The post is held for
-- all of it. A charge now begins lab_plug_in_min after the car is given the post (2 minutes, probably the careful side: the posts are 64
-- to 243 feet from the gate in a straight line, 5 to 19 s at that speed before any turn). The wait still ends when the car is sent to its post, so a car has its charger within the
-- wait reported, and its power up to 2 minutes later. The charge step counts from a session's last reading, so the first reading
-- is dated at the moment the power starts, and a step before that moment adds nothing.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, default_value, min_value, max_value, description)
VALUES ('lab_plug_in_min', 2.0, 0, 15, 'LAB ONLY (p4_plug_in.sql): minutes a post is held before the power starts: the drive in and the arm.')
ON CONFLICT (param_key) DO NOTHING;
CREATE OR REPLACE FUNCTION lab.plug_in() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  NEW.last_meter_value := COALESCE(NEW.last_meter_value, '{}'::jsonb) || jsonb_build_object('at',
    NEW.started_at + make_interval(secs => 60.0 * COALESCE(public.ottoq_policy_get(NEW.sim_run_id, 'lab_plug_in_min', 2.0), 2.0)::float8));
  RETURN NEW;
END $f$;
DROP TRIGGER IF EXISTS lab_plug_in ON public.ocpp_sessions;
CREATE TRIGGER lab_plug_in BEFORE INSERT ON public.ocpp_sessions FOR EACH ROW WHEN (NEW.sim_run_id IS NOT NULL AND NEW.status = 'active') EXECUTE FUNCTION lab.plug_in();

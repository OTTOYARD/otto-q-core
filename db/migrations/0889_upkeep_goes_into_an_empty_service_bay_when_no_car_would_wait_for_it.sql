-- migration-version: 20270102055329
-- migration-name:    0889_upkeep_goes_into_an_empty_service_bay_when_no_car_would_wait_for_it
--
-- 0889  **Planned upkeep that is nearly due is done in an empty service bay while the car stands finished, and one visit
--       does the jobs that fall due together. Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rules 9 and 15). The hour of a repair cannot be chosen, the hour of upkeep can. Today maintenance and
--   calibration are done on the visit on which they fall due, whatever the two service bays are doing, so upkeep and
--   broken cars meet at the bays, and a maintenance and a calibration a few days apart are two visits. In the calculation
--   of the two bays alone (lab/research/p4_max_throughput, bays_alone.c, 20,000 days a line, every car charging first)
--   9.5 in 100 waits for a service bay pass 30 minutes at 450 cars when upkeep is done ahead, and 23.7 when it is not; at
--   300 cars 4.1 and 10.3.
--
-- §1 WHAT THIS DOES, with the switch upkeep_by_timetable at 1 and service_bay_stay_by_work (0878) at 1.
--   (a) Together. When maintenance, calibration or the tire rotation is due on a visit, maintenance and calibration that
--       stand within a tenth of due are done on the same visit (public.ottoq_upkeep_due).
--   (b) Ahead. From nine tenths of its interval on, a car that stands finished at the depot may be given a turn: one job,
--       the one closest to due (public.ottoq_upkeep_next, at most one car a tick). It gets one only when a service bay
--       stands empty and a technician is free for it, when enough other cars are out or ready for what the riders ask,
--       and when no car that needs a bay would start more than a few minutes later for it. For that
--       public.ottoq_service_bay_timetable_admits puts the cars that are known to need a bay in the order in which they
--       will be ready (driving home, charging, being washed, waiting), once with this job and once without. The job is
--       let in only if it starts at once and, by the jobs' own minutes, starts nobody else more than a minute later. The
--       3 minutes to change cars after this job are not in that sum, so in fact another car can start up to about 4
--       minutes later.
--   (c) The turn is a row in public.ottoq_upkeep_turns, with the job, how near to due it was, when it was given and how
--       it ended. The needs card reads it (public.ottoq_card_work_owed), so the engine's own check of a finished car puts
--       the job on the visit, with the tire rotation if that is near too, and the car stays until it is done.
--
-- RULE 9: nothing is skipped or put off; work that has fallen due is done on the next visit whatever the bays are doing,
--   as before. RULE 14: the turn goes by how near to due, no owner's name. RULE 15: a job done at nine tenths comes back
--   up to a ninth sooner, and jobs done together save visits. The intervals stay the engine's own and are Chase's to set.
--
-- §2 OFF. With the switch at 0 the step returns before it reads anything, the card gets "no turn" for every car, and the
--   visit's list is the old one.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. The times in the timetable are estimates: the charge from each car's own curve
--   (0886), the repair from the visit. With the engine's present intervals (maintenance about every 36 days, calibration
--   about every 20 at the lab's mileage) two bays keep up with 300 cars and not with 400, in the same calculation; with
--   both once a quarter they keep up with 450.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the three bodies are those the files
--   before left, 0878 and 0886 are there, and the four functions and the table do not exist. P2 once. V2 each old text
--   stands once, and each function is stored as edited. V1 each function without its edits is the one from before. V3 on
--   a finished run, rolled back, one car that stands finished at 0.95 of its maintenance, both bays empty: no turn with
--   the switch at 0; one with it at 1, and the card then asks for the maintenance and the tire rotation; the turn is
--   closed when the job is done. With one bay taken for three hours there is still a turn; with a broken car ten minutes
--   from the gate as well there is none. A visit of a car with its maintenance due and its calibration at 0.95 gets one
--   job with the switch at 0 and both with it at 1. It stages the cars it needs itself, so it also runs after a demo that
--   was ended, which leaves every car offline, every open trip aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0889_pre'; DROP FUNCTION
--   public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,float8,float8),
--   public.ottoq_upkeep_next(uuid,uuid,timestamptz),
--   public.ottoq_upkeep_due(uuid,uuid,timestamptz,numeric,numeric,numeric,numeric),
--   public.ottoq_upkeep_turn_here(uuid,uuid,timestamptz,numeric,numeric); DELETE FROM public.ottoq_run_scope_registry
--   WHERE table_name IN ('ottoq_upkeep_turns'); DROP TABLE public.ottoq_upkeep_turns; DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('upkeep_by_timetable'); DELETE FROM public.ottoq_policy_param_catalog
--   WHERE param_key IN ('upkeep_by_timetable'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0889_%'.
--
-- APPLIED 2027-01-02 at 05:53:29 UTC (11:53 PM CT on 2027-01-01), ledger 20270102055329, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 5241712928f7c582533321355d4e4d5557d01bb32f045953c906d70e84befd10,
--   38683 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0889 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0889 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_service_bay_work_min(uuid,uuid,boolean)') IS NULL THEN RAISE EXCEPTION '0889 P1: public.ottoq_service_bay_work_min(uuid,uuid,boolean) does not exist: apply 0878 first'; END IF;
  IF to_regprocedure('public.ottoq_charge_curves_fill(uuid)') IS NULL THEN RAISE EXCEPTION '0889 P1: public.ottoq_charge_curves_fill(uuid) does not exist: apply 0886 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM '1812923396da5e0950ff3d742a1621d4' THEN
    RAISE EXCEPTION '0889 P1: ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_card_work_owed(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'dfb3abe65c0ac6d74dcd2d74647a1081' THEN
    RAISE EXCEPTION '0889 P1: public.ottoq_card_work_owed(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)'))
     IS DISTINCT FROM '8c345f2ea855857fad264b4bb05a5458' THEN
    RAISE EXCEPTION '0889 P1: twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid) is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_upkeep_turns') IS NOT NULL
     OR to_regprocedure('public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,float8,float8)') IS NOT NULL
     OR to_regprocedure('public.ottoq_upkeep_next(uuid,uuid,timestamptz)') IS NOT NULL
     OR to_regprocedure('public.ottoq_upkeep_due(uuid,uuid,timestamptz,numeric,numeric,numeric,numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_upkeep_turn_here(uuid,uuid,timestamptz,numeric,numeric)') IS NOT NULL THEN
    RAISE EXCEPTION '0889 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0889_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('upkeep_by_timetable')) THEN
    RAISE EXCEPTION '0889 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0889_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
                    'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
                    'twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('upkeep_by_timetable', '0889 (CLAUDE.md rules 9 and 15): at 1 maintenance and calibration within a tenth of due are done with the one that is due, and a finished car''s nearly due job goes into an empty service bay when no car that needs a bay would start more than a few minutes later for it. Works only while service_bay_stay_by_work is 1. At 0 each job is done on the visit on which it falls due, as before.', 0, 0, 1, 'ottoq_upkeep_next, ottoq_upkeep_turn_here, ottoq_derive_visit_needs, ottoq_card_work_owed', false);

-- ── who was given a turn, for which job, and how it ended ──
CREATE TABLE public.ottoq_upkeep_turns (
  turn_id       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sim_run_id    uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  depot_id      uuid NOT NULL,
  vehicle_id    uuid NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  job           text NOT NULL CHECK (job IN ('mechanical_pm', 'sensor_calibration')),
  ratio_at_turn numeric NOT NULL,
  given_at      timestamptz NOT NULL,
  closed_at     timestamptz,
  close_reason  text CHECK (close_reason IN ('job_done', 'car_left')),
  CHECK (closed_at IS NULL OR closed_at >= given_at),
  CHECK ((closed_at IS NULL) = (close_reason IS NULL))
);
COMMENT ON TABLE public.ottoq_upkeep_turns IS
  '0889: the finished cars that were given a turn in an empty service bay for upkeep that is nearly due. ratio_at_turn: how much of the interval was used (1 is due). closed_at NULL: the job is still to be done.';
CREATE UNIQUE INDEX ottoq_upkeep_turns_one_open ON public.ottoq_upkeep_turns (sim_run_id, vehicle_id) WHERE closed_at IS NULL;
CREATE INDEX ottoq_upkeep_turns_run ON public.ottoq_upkeep_turns (sim_run_id, given_at);
ALTER TABLE public.ottoq_upkeep_turns ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_upkeep_turns_read ON public.ottoq_upkeep_turns FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_upkeep_turns FROM anon, authenticated;
GRANT SELECT ON public.ottoq_upkeep_turns TO authenticated, service_role;
INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note) VALUES
  ('public', 'ottoq_upkeep_turns', 'sim_run_id', 'engine', '0889: the turns for upkeep given in this run; the purge takes them with the run');

-- ── would a job that is ready in p_ready_min minutes start at once and, by the jobs' own minutes, make no car that is known to need a bay start more than a minute later? ──
CREATE FUNCTION public.ottoq_service_bay_timetable_admits(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamptz, p_ready_min float8, p_work_min float8)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE r record; v_with float8[] := '{}'; v_without float8[]; v_n int; k1 int; k2 int; v_slow float8; v_a float8; v_b float8;
BEGIN
  FOR r IN SELECT v.id AS car, (v.config->>'service_ends_at')::timestamptz AS ends
             FROM public.stalls s LEFT JOIN public.vehicles v ON v.id = s.current_vehicle_id
            WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed') ORDER BY s.id LOOP
    v_with := v_with || CASE WHEN r.car IS NULL THEN 0 ELSE GREATEST(1, COALESCE(EXTRACT(EPOCH FROM (r.ends - p_clock)) / 60.0, public.ottoq_service_bay_work_min(p_sim_run_id, r.car, true), 60)) END::float8;
  END LOOP;
  v_n := COALESCE(array_length(v_with, 1), 0);
  IF v_n = 0 THEN RETURN false; END IF;
  v_without := v_with; v_slow := public.ottoq_charge_slowdown(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_clock));
  FOR r IN
    SELECT q.car, GREATEST(0, q.ready)::float8 AS ready, q.work::float8 AS work FROM (
      SELECT v.id AS car, COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, v.id, false), k.turn_min) AS work,
             CASE WHEN v.current_state = 'en_route_to_depot'
                    THEN (SELECT EXTRACT(EPOCH FROM (d.returning_started_at - p_clock)) / 60.0 + COALESCE(d.return_eta_minutes, 30) FROM public.ottoq_vehicle_dispatches d
                           WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status = 'returning' ORDER BY d.returning_started_at DESC LIMIT 1)
                  WHEN v.current_state IN ('charging_dcfc', 'charging_l2')
                    THEN public.ottoq_curve_minutes(c.post_min, v.current_soc::float8, public.ottoq_effective_target_soc_at(v.id, p_clock)::float8) * v_slow + 1      -- from the end of a charge to ready: 0 minutes in the median of four days
                  WHEN v.current_state IN ('in_wash_bay', 'in_detail_bay') THEN EXTRACT(EPOCH FROM ((v.config->>'service_ends_at')::timestamptz - p_clock)) / 60.0
                  WHEN v.current_state IN ('tow_requested', 'emergency_staged') THEN EXTRACT(EPOCH FROM (v.last_state_change - p_clock)) / 60.0 + 25
                  WHEN public.ottoq_wheel_set_waits(v.id) THEN 15 ELSE 0 END AS ready
        FROM (SELECT z.car, max(z.turn_min) AS turn_min FROM (
                SELECT n.vehicle_id AS car, NULL::numeric AS turn_min
                  FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a JOIN public.service_cadence_policy p ON p.svc = a->>'svc' AND p.is_active AND p.lane = 'service_bay'
                 WHERE n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress') AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled', 'skipped')
                UNION ALL SELECT t.vehicle_id, tp.est_min_default FROM public.ottoq_upkeep_turns t JOIN public.service_cadence_policy tp ON tp.svc = t.job AND tp.is_active
                           WHERE t.sim_run_id = p_sim_run_id AND t.closed_at IS NULL) z GROUP BY z.car) k
        JOIN public.vehicles v ON v.id = k.car LEFT JOIN public.stalls s ON s.id = v.current_stall_id LEFT JOIN public.ottoq_charge_curves c ON c.vehicle_id = v.id
       WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND s.stall_type::text IS DISTINCT FROM 'service_bay'
         AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'in_service_bay', 'out_of_service')
      UNION ALL SELECT NULL::uuid, p_work_min, p_ready_min) q
     WHERE q.work > 0 ORDER BY 2, q.car NULLS FIRST
  LOOP
    k1 := 1; k2 := 1;
    FOR i IN 2..v_n LOOP IF v_with[i] < v_with[k1] THEN k1 := i; END IF; IF v_without[i] < v_without[k2] THEN k2 := i; END IF; END LOOP;
    v_a := GREATEST(v_with[k1], r.ready);
    IF r.car IS NULL THEN                                                      -- the job itself
      IF v_a > r.ready + 1 THEN RETURN false; END IF;
      v_with[k1] := v_a + r.work; CONTINUE;
    END IF;
    v_b := GREATEST(v_without[k2], r.ready);
    IF v_a > v_b + 1 THEN RETURN false; END IF;
    v_with[k1] := v_a + r.work; v_without[k2] := v_b + r.work;
  END LOOP;
  RETURN true;
END
$function$;
COMMENT ON FUNCTION public.ottoq_service_bay_timetable_admits(uuid, uuid, timestamptz, float8, float8) IS
  '0889: true when a job of p_work_min minutes can start in a service bay p_ready_min minutes from now and, by the jobs'' own minutes (without the time to change cars after it), starts no car that is known to need a bay more than a minute later.';

-- ── at most one finished car a tick gets its turn, for the job closest to due ──
CREATE FUNCTION public.ottoq_upkeep_next(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamptz)
 RETURNS integer
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_car uuid; v_pm numeric; v_calib numeric; v_job float8; v_n int; v_empty int;
BEGIN
  IF p_sim_run_id IS NULL OR p_depot_id IS NULL OR p_clock IS NULL
     OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'upkeep_by_timetable', 0), 0) < 1
     OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) < 1 THEN
    RETURN 0;
  END IF;
  BEGIN
    UPDATE public.ottoq_upkeep_turns t      -- the job is done, or the car has gone
       SET closed_at = p_clock,
           close_reason = CASE WHEN v.current_state::text IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot', 'offline', 'tow_requested', 'out_of_service') THEN 'car_left' ELSE 'job_done' END
      FROM public.vehicles v, public.ottoq_vehicle_wear w, public.vehicle_need_profile n
     WHERE t.closed_at IS NULL AND t.sim_run_id = p_sim_run_id AND v.id = t.vehicle_id AND w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id AND n.vehicle_id = v.id
       AND (v.current_state::text IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot', 'offline', 'tow_requested', 'out_of_service')
            OR COALESCE(CASE WHEN t.job = 'mechanical_pm' THEN (w.drive_km_total - w.km_at_last_pm) / NULLIF(COALESCE(NULLIF(v.config->>'pm_interval_km', '')::numeric, n.pm_interval_km), 0)
                             ELSE (w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(COALESCE(NULLIF(v.config->>'calib_interval_h', '')::numeric, n.calib_interval_h), 0) END, 0) < 0.9);
    SELECT count(*), count(*) FILTER (WHERE s.current_vehicle_id IS NULL) INTO v_n, v_empty
      FROM public.stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text = 'service_bay' AND s.status::text NOT IN ('maintenance', 'closed');
    IF v_empty = 0 OR v_n - v_empty >= twin.ottoq_sim_lane_capacity(p_sim_run_id, 'service_staff', v_n) THEN RETURN 0; END IF;
    -- the finished car closest to due
    SELECT v.id, x.pm, x.calib INTO v_car, v_pm, v_calib
      FROM public.vehicles v JOIN public.ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id JOIN public.vehicle_need_profile n ON n.vehicle_id = v.id
      CROSS JOIN LATERAL (SELECT COALESCE((w.drive_km_total - w.km_at_last_pm) / NULLIF(COALESCE(NULLIF(v.config->>'pm_interval_km', '')::numeric, n.pm_interval_km), 0), 0) AS pm,
                                 COALESCE((w.drive_hours_total - w.hours_at_last_calibration) / NULLIF(COALESCE(NULLIF(v.config->>'calib_interval_h', '')::numeric, n.calib_interval_h), 0), 0) AS calib) x
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND GREATEST(x.pm, x.calib) >= 0.9
       AND (v.current_state = 'staged_for_departure' OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step', 'ready') = 'ready'))
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_upkeep_turns t WHERE t.sim_run_id = p_sim_run_id AND t.vehicle_id = v.id AND t.closed_at IS NULL)
       AND COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, v.id, false), 0) = 0
     ORDER BY GREATEST(x.pm, x.calib) DESC, v.id LIMIT 1;
    IF v_car IS NULL
       OR (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND v.id <> v_car
              AND v.current_state IN ('deployed', 'en_route_to_deployment', 'staged_for_departure')) < public.ottoq_deploy_target_now(p_sim_run_id, p_depot_id, p_clock) THEN RETURN 0; END IF;
    SELECT c.est_min_default + CASE WHEN v_pm > v_calib AND public.ottoq_brake_renewal_due((SELECT p.brake_wear_pct FROM public.vehicle_need_profile p WHERE p.vehicle_id = v_car))
                                    THEN public.ottoq_brake_job_minutes() ELSE 0 END
      INTO v_job FROM public.service_cadence_policy c WHERE c.svc = CASE WHEN v_pm > v_calib THEN 'mechanical_pm' ELSE 'sensor_calibration' END AND c.is_active;
    PERFORM public.ottoq_charge_curves_fill(p_depot_id);       -- 0886's curves are filled by the planner, which may be off
    PERFORM public.ottoq_charge_air_slowdown_fill();
    IF NOT public.ottoq_service_bay_timetable_admits(p_sim_run_id, p_depot_id, p_clock, 0, v_job) THEN RETURN 0; END IF;
    INSERT INTO public.ottoq_upkeep_turns (sim_run_id, depot_id, vehicle_id, job, ratio_at_turn, given_at)
    VALUES (p_sim_run_id, p_depot_id, v_car, CASE WHEN v_pm > v_calib THEN 'mechanical_pm' ELSE 'sensor_calibration' END, round(GREATEST(v_pm, v_calib), 4), p_clock);
    RETURN 1;
  EXCEPTION WHEN OTHERS THEN      -- never stops the service step
    RAISE WARNING 'upkeep_by_timetable at % failed safely, nobody gets a turn this tick: % %', p_clock, SQLSTATE, SQLERRM;
    RETURN 0;
  END;
END
$function$;
COMMENT ON FUNCTION public.ottoq_upkeep_next(uuid, uuid, timestamptz) IS
  '0889: closes the turns whose job is done or whose car has left, and gives at most one finished car a turn. Returns 1 when it gave one. Does nothing while upkeep_by_timetable or service_bay_stay_by_work is 0.';

-- ── what is due on this visit, and with it what is within a tenth of due ──
CREATE FUNCTION public.ottoq_upkeep_due(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, p_km numeric, p_pm_km numeric, p_hours numeric, p_calib_h numeric, OUT pm boolean, OUT calib boolean)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_pm numeric := COALESCE(COALESCE(p_km, 0) / NULLIF(p_pm_km, 0), 0); v_calib numeric := COALESCE(COALESCE(p_hours, 0) / NULLIF(p_calib_h, 0), 0);
  v_due boolean := GREATEST(v_pm, v_calib) >= 1 OR COALESCE((SELECT public.ottoq_tire_rotation_ratio(n.last_tire_rotation_at, p_clock) FROM public.vehicle_need_profile n WHERE n.vehicle_id = p_vehicle_id), 0) >= 1;
BEGIN
  pm := v_due AND v_pm >= 0.9;
  calib := v_due AND v_calib >= 0.9;
END
$function$;
COMMENT ON FUNCTION public.ottoq_upkeep_due(uuid, uuid, timestamptz, numeric, numeric, numeric, numeric) IS
  '0889: whether maintenance and calibration are done on this visit: when one of them or the tire rotation is due, each that has used nine tenths of its interval.';

-- ── the job of the car's open turn ──
CREATE FUNCTION public.ottoq_upkeep_turn_here(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, p_pm numeric, p_calib numeric, OUT pm boolean, OUT calib boolean)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  pm := false; calib := false;
  IF GREATEST(COALESCE(p_pm, 0), COALESCE(p_calib, 0)) >= 0.9 THEN
    SELECT t.job = 'mechanical_pm' AND p_pm >= 0.9, t.job = 'sensor_calibration' AND p_calib >= 0.9 INTO pm, calib
      FROM public.ottoq_upkeep_turns t WHERE t.sim_run_id = p_sim_run_id AND t.vehicle_id = p_vehicle_id AND t.closed_at IS NULL;
    pm := COALESCE(pm, false); calib := COALESCE(calib, false);
    -- a turn that was still open when the dial was switched off counts for nothing
    IF (pm OR calib) AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'upkeep_by_timetable', 0), 0) < 1 THEN pm := false; calib := false; END IF;
  END IF;
END
$function$;
COMMENT ON FUNCTION public.ottoq_upkeep_turn_here(uuid, uuid, timestamptz, numeric, numeric) IS
  '0889: the job of the car''s open turn, for the needs card. Both false when it has none, and while upkeep_by_timetable is 0.';
REVOKE ALL ON FUNCTION public.ottoq_service_bay_timetable_admits(uuid, uuid, timestamptz, float8, float8), public.ottoq_upkeep_next(uuid, uuid, timestamptz),
  public.ottoq_upkeep_due(uuid, uuid, timestamptz, numeric, numeric, numeric, numeric), public.ottoq_upkeep_turn_here(uuid, uuid, timestamptz, numeric, numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_service_bay_timetable_admits(uuid, uuid, timestamptz, float8, float8), public.ottoq_upkeep_next(uuid, uuid, timestamptz),
  public.ottoq_upkeep_due(uuid, uuid, timestamptz, numeric, numeric, numeric, numeric), public.ottoq_upkeep_turn_here(uuid, uuid, timestamptz, numeric, numeric) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0889_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0889_patch VALUES
(1, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'calib_interval_h', 250));
$o$,
$n$                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'calib_interval_h', 250));
  -- 0889: with upkeep_by_timetable on (and service_bay_stay_by_work, or the seat is too short for both jobs), a job within a
  -- tenth of due is done with the one that is due
  IF COALESCE(public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'upkeep_by_timetable', 0), 0) >= 1
     AND COALESCE(public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'service_bay_stay_by_work', 0), 0) >= 1 THEN
    SELECT x.pm, x.calib INTO v_pm_due, v_calib_due FROM public.ottoq_upkeep_due(COALESCE(p_sim_run_id, v_run), p_vehicle_id, v_clock, v_wear.km_since_pm,
      COALESCE(v_pm_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'pm_interval_km', 8000)), v_wear.h_since_calib,
      COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'calib_interval_h', 250))) x;
  END IF;
$n$),
(2, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$      FROM r CROSS JOIN LATERAL (VALUES
$o$,
$n$      -- 0889: h is the job of the car's open turn for upkeep ahead (none while upkeep_by_timetable is 0)
      FROM r CROSS JOIN LATERAL public.ottoq_upkeep_turn_here(p_sim_run_id, p_vehicle_id, p_clock, r.pm_ratio, r.calib_ratio) h CROSS JOIN LATERAL (VALUES
        ('tire_rotation', CASE WHEN h.pm THEN 'due' ELSE 'ok' END,
         EXISTS (SELECT 1 FROM public.vehicle_need_profile q WHERE q.vehicle_id = p_vehicle_id AND public.ottoq_tire_rotation_ratio(q.last_tire_rotation_at, p_clock) >= 0.85)),
$n$),
(3, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$public.ottoq_service_urgency('sensor_calibration', r.calib_ratio)$o$,
$n$CASE WHEN h.calib THEN 'due' ELSE public.ottoq_service_urgency('sensor_calibration', r.calib_ratio) END$n$),
(4, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$public.ottoq_service_urgency('mechanical_pm', r.pm_ratio)$o$,
$n$CASE WHEN h.pm THEN 'due' ELSE public.ottoq_service_urgency('mechanical_pm', r.pm_ratio) END$n$),
(5, 'twin.ottoq_sim_advance_service_flow(uuid,timestamptz,numeric,uuid)',
$o$  -- ───── STEP 1: complete in-progress services (elapsed timer OR null-timer stuck) ─────
$o$,
$n$  -- 0889: with upkeep_by_timetable on, one finished car whose upkeep is nearly due may get a turn in an empty service bay.
  -- Off, this returns at once and nothing changes.
  PERFORM public.ottoq_upkeep_next(p_sim_run_id, p_depot_id, p_sim_clock_now);
  -- ───── STEP 1: complete in-progress services (elapsed timer OR null-timer stuck) ─────
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0889_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0889 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0889 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0889_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0889_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0889_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0889 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0889_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'upkeep_by_timetable'; v_run uuid; v_depot uuid; v_clock timestamptz; v_cars uuid[]; v_car uuid; v_broken uuid; v_in_bay uuid; v_bays uuid[]; v_n integer; c record; v jsonb; v_atoms jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0889_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  -- three cars that stand on no stall and had a visit in this run, and two empty service bays
  SELECT array_agg(x.id ORDER BY x.id) INTO v_cars FROM (SELECT y.id FROM public.vehicles y JOIN public.ottoq_vehicle_wear w ON w.vehicle_id = y.id AND w.sim_run_id = v_run JOIN public.vehicle_need_profile p ON p.vehicle_id = y.id
     WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL AND p.pm_interval_km > 0 AND p.calib_interval_h > 0 AND NOT public.ottoq_wheel_set_waits(y.id)
       AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) ORDER BY y.id LIMIT 3) x;
  SELECT array_agg(s.id ORDER BY s.stall_code) INTO v_bays FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL;
  IF COALESCE(cardinality(v_cars), 0) < 3 OR COALESCE(cardinality(v_bays), 0) < 2 THEN INSERT INTO _0889_selftest VALUES ('{"ran": false, "why": "the newest finished run has not three cars out and two empty service bays"}'); RETURN; END IF;
  v_car := v_cars[1]; v_broken := v_cars[2]; v_in_bay := v_cars[3];
  FOR c IN SELECT * FROM (VALUES (1, 'off', 0, false, false), (2, 'on', 1, false, false), (3, 'on_and_one_bay_is_taken', 1, true, false), (4, 'on_and_a_broken_car_is_near', 1, true, true)) AS t(n, name, v_on, bay_taken, broken_near) ORDER BY n LOOP
    BEGIN
      PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);   -- the tick's own path
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'service_bay_stay_by_work', 'service_bay_changeover_min');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, c.v_on, '0889 self-test'), ('run', v_run, 'service_bay_stay_by_work', 1, '0889 self-test');
      -- nobody else needs a service bay, no car is near its upkeep, and the riders' wish is met by the cars that are out (a demo that was ended left every car offline: all but the three of the test are out here)
      UPDATE public.vehicles SET current_state = 'deployed' WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text = 'offline' AND id <> ALL (v_cars);
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_wear SET km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total WHERE sim_run_id = v_run;
      UPDATE public.vehicle_need_profile SET brake_wear_pct = 0, last_tire_rotation_at = v_clock WHERE vehicle_id IN (SELECT x.id FROM public.vehicles x WHERE x.home_depot_id = v_depot);
      UPDATE public.vehicles SET current_state = 'staged_for_departure' WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text = 'staged_awaiting_service' AND id <> ALL (v_cars);
      -- the car of the test stands finished, at 0.95 of its maintenance, and its tires are at 0.9 of their rotation
      UPDATE public.vehicles SET current_state = 'staged_for_departure', current_soc = 100, config = COALESCE(config, '{}'::jsonb) - 'exception' - 'pm_interval_km' - 'calib_interval_h' WHERE id = v_car;
      UPDATE public.ottoq_vehicle_wear w SET km_at_last_pm = w.drive_km_total - 0.95 * p.pm_interval_km FROM public.vehicle_need_profile p WHERE p.vehicle_id = w.vehicle_id AND w.vehicle_id = v_car AND w.sim_run_id = v_run;
      UPDATE public.vehicle_need_profile SET last_tire_rotation_at = v_clock - make_interval(hours => (0.9 * public.ottoq_tire_rotation_interval_h())::integer) WHERE vehicle_id = v_car;
      IF c.bay_taken THEN      -- one bay is taken for three hours
        UPDATE public.vehicles SET current_state = 'in_service_bay', current_stall_id = v_bays[1], config = COALESCE(config, '{}'::jsonb) || jsonb_build_object('service_ends_at', v_clock + interval '3 hours') WHERE id = v_in_bay;
        UPDATE public.stalls SET current_vehicle_id = v_in_bay, status = 'occupied' WHERE id = v_bays[1];
      END IF;
      IF c.broken_near THEN    -- and a broken car is ten minutes from the gate
        UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE id = v_broken;
        UPDATE public.ottoq_vehicle_dispatches d SET status = 'returning', returning_started_at = v_clock, return_eta_minutes = 10
         WHERE d.dispatch_id = (SELECT m.dispatch_id FROM public.ottoq_vehicle_dispatches m WHERE m.vehicle_id = v_broken AND m.sim_run_id = v_run ORDER BY m.dispatched_at DESC LIMIT 1);
        UPDATE public.ottoq_visit_needs n SET status = 'open', atoms = '[{"svc": "fault_repair", "est_min": 76, "must_do": true, "status": "pending"}]'::jsonb
         WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_broken AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
      END IF;
      v_n := public.ottoq_upkeep_next(v_run, v_depot, v_clock);
      SELECT jsonb_build_object('given', v_n, 'turns', count(*), 'job', max(t.job), 'at', max(t.ratio_at_turn), 'right_car', COALESCE(bool_and(t.vehicle_id = v_car), false)) INTO v FROM public.ottoq_upkeep_turns t WHERE t.sim_run_id = v_run;
      v := v || jsonb_build_object('card_asks_for', (SELECT COALESCE(jsonb_agg(x ORDER BY x), '[]'::jsonb) FROM unnest(public.ottoq_card_work_owed(v_car, v_run, v_clock)) x WHERE x IN ('mechanical_pm', 'sensor_calibration', 'tire_rotation')));
      -- the job is done: the turn is closed
      UPDATE public.ottoq_vehicle_wear SET km_at_last_pm = drive_km_total WHERE vehicle_id = v_car AND sim_run_id = v_run;
      PERFORM public.ottoq_upkeep_next(v_run, v_depot, v_clock + interval '1 minute');
      v := v || jsonb_build_object('closed', (SELECT max(t.close_reason) FROM public.ottoq_upkeep_turns t WHERE t.sim_run_id = v_run AND t.closed_at IS NOT NULL));
      -- a visit of the same car with its maintenance due and its calibration at 0.95
      UPDATE public.ottoq_vehicle_wear w SET km_at_last_pm = w.drive_km_total - 1.05 * p.pm_interval_km, hours_at_last_calibration = w.drive_hours_total - 0.95 * p.calib_interval_h
        FROM public.vehicle_need_profile p WHERE p.vehicle_id = w.vehicle_id AND w.vehicle_id = v_car AND w.sim_run_id = v_run;
      UPDATE public.vehicles v0 SET config = v0.config || jsonb_build_object('pm_interval_km', p.pm_interval_km, 'calib_interval_h', p.calib_interval_h) FROM public.vehicle_need_profile p WHERE p.vehicle_id = v0.id AND v0.id = v_car;
      v_atoms := ottoq.ottoq_derive_visit_needs(v_car, v_run, v_run, v_clock, v_depot, '{"observer": "0889 self-test"}'::jsonb);
      v := v || jsonb_build_object('visit_gets', (SELECT COALESCE(jsonb_agg(a->>'svc' ORDER BY a->>'svc'), '[]'::jsonb) FROM jsonb_array_elements(v_atoms) a WHERE a->>'svc' IN ('mechanical_pm', 'sensor_calibration')));
      RAISE EXCEPTION USING ERRCODE = 'P0889', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0889' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res <> '{"off": {"given": 0, "turns": 0, "job": null, "at": null, "right_car": false, "card_asks_for": [], "closed": null, "visit_gets": ["mechanical_pm"]},
                "on": {"given": 1, "turns": 1, "job": "mechanical_pm", "at": 0.9500, "right_car": true, "card_asks_for": ["mechanical_pm", "tire_rotation"], "closed": "job_done", "visit_gets": ["mechanical_pm", "sensor_calibration"]},
                "on_and_one_bay_is_taken": {"given": 1, "turns": 1, "job": "mechanical_pm", "at": 0.9500, "right_car": true, "card_asks_for": ["mechanical_pm", "tire_rotation"], "closed": "job_done", "visit_gets": ["mechanical_pm", "sensor_calibration"]},
                "on_and_a_broken_car_is_near": {"given": 0, "turns": 0, "job": null, "at": null, "right_car": false, "card_asks_for": [], "closed": null, "visit_gets": ["mechanical_pm", "sensor_calibration"]}}'::jsonb THEN
    RAISE EXCEPTION '0889 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_upkeep_turns) THEN RAISE EXCEPTION '0889 V3: the self-test left something behind'; END IF;
  INSERT INTO _0889_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0889_upkeep_goes_into_an_empty_service_bay_when_no_car_would_wait_for_it', false, false,
  '0889: maintenance and calibration within a tenth of due are done with the one that is due, and a finished car''s nearly due job goes into an empty service bay when no car would wait for it, behind the switch upkeep_by_timetable, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0889_selftest LIMIT 1), 'no result'), now());
COMMIT;

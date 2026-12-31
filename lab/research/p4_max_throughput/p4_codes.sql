-- P4, rules 11: no car works, or leaves the depot, with an open fault. LAB ONLY; run after p4_bays.sql. Never applied to production.
--
-- Chase, 2026-12-30, 8:30 PM CT: "a vehicle with an [error code] should never stay out on the road and due to regulation and safety concerns would need to
-- be recalled and addressed immediately at the depot." Until rules 10 a car worked on with one or two small codes, as the twin has it (dtc_debt_threshold 3).
--
--   1. What each code asks for (lab.code_says). The twin's list has 22 codes, and it counts all of them alike: "heavy rain" and "an update is waiting" too. Those
--      are messages: the car has no fault, and no car comes home for one alone. Every other code is a fault. It calls the car at once, and where it is put right
--      decides what the depot can carry:
--        service bay     lidar that turns too slowly, stereo cameras out of calibration, steering motor hot, brake pads worn, main computer fault, and three codes the
--                        twin never draws: battery sensor, battery coolant, motor inverter (p4_battery.sql has a rule of their own)
--        sensor clean    a front camera that something covers: the clean at the charging post
--        restart         the route planner timed out, the telemetry memory ran over: a restart, a self-check and the log, 15 minutes at the depot, while the car charges
--        a look          a door that something blocks, a tire that is low (four codes, which the twin never draws): a technician, 10 minutes, while the car charges. The cameras of the arch, which do the
--                        walkaround at the gate at night, do not answer it. (Put right on 2026-12-31, after the days were played: on seven of them 12 such codes came up, and
--                        a technician closed each one.)
--      OUR SORTING, not a car maker's. With every fault sent to a service bay the two bays carry about 260 cars, with this sorting about 470 (bays_alone.c).
--      An update that waits is done on the next visit, before the car leaves.
--   2. The open codes of each car, by name (lab.open_codes). The engine keeps a number and a worst rank and clears both with any repair or maintenance. Here a code
--      is closed by its own work, and the engine's number and rank follow the faults that are still open. A code that comes again while it is open is one code. (Since
--      2026-12-31. It changes none of the days played before: none of their 374 codes came a second time on a car that still had it.)
--   3. The call: any open fault, in the next minute. fault_major: it needs a service bay. fault_at_post: it does not. A ride under way is finished first (p4_road.sql).
--   4. The work goes on the visit from the call on, a fault that comes on the drive home when the car charges, and the check at the door holds a car with one left.
--   5. A collision is a fault for the service bay (it replaces p4_traps.sql, 7).
--
-- How often is the twin's own rate: 0.0001 a driving minute, 0.051 codes a car a day, 0.035 of them faults. Nobody publishes one. The twin lets a car with a failed main
-- computer drive home by itself; a real one stops where that is safe, and somebody fetches it.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES
  ('lab_code_restart_min', 'LAB: minutes of a restart with its self-check and log. An assumption.', 15, 0, 240, 'lab.code_work'),
  ('lab_code_look_min', 'LAB: minutes a technician needs for a blocked door or a low tire. An assumption.', 10, 0, 240, 'lab.code_work');

CREATE TABLE lab.code_says (code text PRIMARY KEY, fault boolean NOT NULL, service text);      -- service: the work that closes it; none: nothing to do
INSERT INTO lab.code_says VALUES
  ('AV-P0003', true, 'fault_repair'), ('AV-P0010', true, 'fault_repair'), ('AV-H0001', true, 'fault_repair'), ('AV-H0010', true, 'fault_repair'), ('AV-H0050', true, 'fault_repair'),
  ('AV-SN010', true, 'fault_repair'), ('AV-PT001', true, 'fault_repair'), ('AV-PT010', true, 'fault_repair'),
  ('AV-P0001', true, 'sensor_clean'), ('AV-P0002', true, 'sensor_clean'),
  ('AV-PL010', true, 'remote_diagnostics'), ('AV-S0010', true, 'remote_diagnostics'),
  ('AV-O0010', true, 'perimeter_walkaround'), ('AV-SN001', true, 'perimeter_walkaround'), ('AV-SN002', true, 'perimeter_walkaround'), ('AV-SN003', true, 'perimeter_walkaround'), ('AV-SN004', true, 'perimeter_walkaround'),
  ('AV-S0001', false, 'software_update'), ('AV-PL001', false, NULL), ('AV-W0001', false, NULL), ('AV-W0010', false, NULL), ('AV-O0001', false, NULL);
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM public.ottoq_dtc_catalog c FULL JOIN lab.code_says s ON s.code = c.dtc_code WHERE c.dtc_code IS NULL OR s.code IS NULL) THEN RAISE EXCEPTION 'the list of codes is not the one this file sorts'; END IF;
END $$;

CREATE TABLE lab.open_codes (sim_run_id uuid NOT NULL, vehicle_id uuid NOT NULL, code text NOT NULL, since timestamptz NOT NULL, fault boolean NOT NULL, rank integer NOT NULL, service text,
                             closed_at timestamptz, PRIMARY KEY (sim_run_id, vehicle_id, code, since));
CREATE INDEX lab_codes_still_open ON lab.open_codes (sim_run_id, vehicle_id) WHERE closed_at IS NULL;

CREATE OR REPLACE FUNCTION lab.codes_open(p_run uuid, p_car uuid, p_service text) RETURNS boolean LANGUAGE plpgsql STABLE AS $f$
BEGIN
  RETURN EXISTS (SELECT 1 FROM lab.open_codes o WHERE o.sim_run_id = p_run AND o.vehicle_id = p_car AND o.closed_at IS NULL AND o.service = p_service);
END $f$;
-- the engine's number and worst rank say what is open now: faults only
CREATE OR REPLACE FUNCTION lab.codes_count(p_run uuid, p_car uuid) RETURNS void LANGUAGE sql AS $f$
  UPDATE public.ottoq_vehicle_wear w SET open_dtc_count = q.n, worst_open_dtc_rank = q.worst
    FROM (SELECT count(*)::int AS n, COALESCE(min(o.rank), 99) AS worst FROM lab.open_codes o WHERE o.sim_run_id = p_run AND o.vehicle_id = p_car AND o.closed_at IS NULL AND o.fault) q
   WHERE w.vehicle_id = p_car AND w.sim_run_id = p_run
$f$;
-- the codes the cars sent in this tick, read where the engine reads them
CREATE OR REPLACE FUNCTION lab.codes_read(p_run uuid, p_clock timestamptz, p_tick_min numeric, p_trips uuid[]) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_car uuid;
BEGIN
  FOR v_car IN
    WITH sent AS (
      SELECT t.vehicle_id AS car, c.code, t.sim_clock_at AS at
        FROM public.ottoq_vehicle_dispatches d
        JOIN public.ottoq_telemetry_packets t ON t.vehicle_id = d.vehicle_id AND t.sim_run_id = p_run AND t.sim_clock_at <= p_clock AND t.sim_clock_at > p_clock - (p_tick_min || ' minutes')::interval
       CROSS JOIN LATERAL unnest(t.dtc_codes) c(code)
       WHERE d.dispatch_id = ANY (p_trips)),
    kept AS (
      INSERT INTO lab.open_codes (sim_run_id, vehicle_id, code, since, fault, rank, service, closed_at)
      SELECT p_run, s.car, s.code, s.at, y.fault, public.ottoq_dtc_severity_rank(k.severity), y.service, CASE WHEN y.service IS NULL THEN s.at END      -- a message with nothing to do is over as it comes
        FROM sent s JOIN lab.code_says y ON y.code = s.code JOIN public.ottoq_dtc_catalog k ON k.dtc_code = s.code
       WHERE NOT EXISTS (SELECT 1 FROM lab.open_codes o WHERE o.sim_run_id = p_run AND o.vehicle_id = s.car AND o.code = s.code AND o.closed_at IS NULL)
      ON CONFLICT DO NOTHING RETURNING 1)
    SELECT DISTINCT s.car FROM sent s
  LOOP
    PERFORM lab.codes_count(p_run, v_car);
  END LOOP;
END $f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_wear_counters'), '  RETURN COALESCE(v_written,0);', '  PERFORM lab.codes_read(p_sim_run_id, p_sim_clock_now, p_tick_minutes, p_dispatch_ids);
  RETURN COALESCE(v_written,0);');

-- closed by its own work. (A maintenance visit is no repair, and closes none.)
CREATE OR REPLACE FUNCTION lab.codes_done(p_run uuid, p_car uuid, p_service text, p_clock timestamptz) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
  UPDATE lab.open_codes o SET closed_at = p_clock WHERE o.sim_run_id = p_run AND o.vehicle_id = p_car AND o.closed_at IS NULL AND o.since <= p_clock
     AND (o.service = p_service OR (o.service = 'sensor_clean' AND p_service = 'exterior_wash'))
     AND NOT (p_service = 'perimeter_walkaround' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a      -- by the arch's cameras (0851)
                WHERE n.vehicle_id = p_car AND n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND a->>'svc' = p_service AND a->>'status' = 'in_progress' AND a->>'performed_by' = 'arrival_arch'));
  PERFORM lab.codes_count(p_run, p_car);
END $f$;
SELECT lab.swap(lab.fn('public', 'ottoq_wear_mark_serviced'), '  v_wear_found := FOUND;', '  v_wear_found := FOUND;
  PERFORM lab.codes_done(p_sim_run_id, p_vehicle_id, p_service, p_clock);');

-- the call
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  '  IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt THEN
    RETURN QUERY SELECT true,''fault_major'',''urgent'',2::smallint,false,1::smallint,v_eta_min,v_ev; RETURN;',
  '  IF COALESCE(v_w.open_dtc_count, 0) > 0 THEN      -- LAB (p4_codes.sql): one open fault is enough
    RETURN QUERY SELECT true, CASE WHEN lab.codes_open(p_sim_run_id, p_vehicle_id, ''fault_repair'') THEN ''fault_major'' ELSE ''fault_at_post'' END, ''urgent'', 2::smallint, false, 0::smallint, v_eta_min,
      v_ev || jsonb_build_object(''open_codes'', (SELECT jsonb_agg(o.code ORDER BY o.since, o.code) FROM lab.open_codes o WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.fault)); RETURN;');

-- the work on the visit: a repair in the bay for the codes that need one, and the rest beside the charge
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_observe_asset'),
  'OR EXISTS (SELECT 1 FROM public.ottoq_vehicle_wear wf WHERE wf.vehicle_id = p_vehicle_id AND wf.sim_run_id = p_sim_run_id
                          AND (wf.worst_open_dtc_rank <= 1 OR wf.open_dtc_count >= 3)),',
  'OR lab.codes_open(COALESCE(p_sim_run_id, p_run), p_vehicle_id, ''fault_repair''),');
CREATE OR REPLACE FUNCTION lab.code_work(p_run uuid, p_car uuid) RETURNS SETOF jsonb LANGUAGE sql STABLE AS $f$
  SELECT jsonb_build_object('svc', o.service, 'must_do', true, 'deferrable', false, 'confirm_required', false, 'confidence', 1.0,
                            'est_min', CASE o.service WHEN 'remote_diagnostics' THEN public.ottoq_policy_get(p_run, 'lab_code_restart_min', 15) WHEN 'perimeter_walkaround' THEN public.ottoq_policy_get(p_run, 'lab_code_look_min', 10)
                                                      WHEN 'software_update' THEN 30 ELSE 5 END,
                            'concurrency', CASE WHEN o.service IN ('remote_diagnostics', 'software_update') THEN 'digital' ELSE 'exterior' END,
                            'for_codes', jsonb_agg(o.code ORDER BY o.since, o.code))
         || CASE WHEN o.service = 'software_update' THEN '{"blocks_dispatch_while_running": true}'::jsonb ELSE '{}'::jsonb END
    FROM lab.open_codes o WHERE o.sim_run_id = p_run AND o.vehicle_id = p_car AND o.closed_at IS NULL AND o.service <> 'fault_repair' GROUP BY o.service ORDER BY o.service
$f$;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '      ''concurrency'',''bay'',''requires_bay'',''service_bay'',''requires_tech_greenlight'',true);
  END IF;
',
  '      ''concurrency'',''bay'',''requires_bay'',''service_bay'',''requires_tech_greenlight'',true);
  END IF;
  -- LAB (p4_codes.sql): the work of the open codes that need no service bay. A job that is on the visit already becomes one it cannot leave without
  FOR v_atom IN SELECT x FROM lab.code_work(COALESCE(p_sim_run_id, v_run), p_vehicle_id) x LOOP
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>''svc'' = v_atom->>''svc'') THEN
      v_m := (SELECT jsonb_agg(CASE WHEN e->>''svc'' = v_atom->>''svc'' THEN (e - ''performed_by'') || v_atom ELSE e END ORDER BY k) FROM jsonb_array_elements(v_m) WITH ORDINALITY z(e, k));
    ELSE v_m := v_m || v_atom; END IF;
  END LOOP;
');
-- a code that came on the drive home: the check at the charger puts its work on the visit, and the check at the door holds the car (it replaces p4_traps.sql, 6)
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'CASE WHEN w.worst_open_dtc_rank <= 1 THEN 1 WHEN w.open_dtc_count >= 3 THEN 3 END)::smallint', 'CASE WHEN lab.codes_open(p_sim_run_id, p_vehicle_id, ''fault_repair'') THEN 1 END)::smallint');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'r.software_version IS DISTINCT FROM r.sw_target_version),',
  'r.software_version IS DISTINCT FROM r.sw_target_version),
        (''software_update'', ''due'', lab.codes_open(p_sim_run_id, p_vehicle_id, ''software_update'')), (''sensor_clean'', ''due'', lab.codes_open(p_sim_run_id, p_vehicle_id, ''sensor_clean'')),
        (''remote_diagnostics'', ''due'', lab.codes_open(p_sim_run_id, p_vehicle_id, ''remote_diagnostics'')), (''perimeter_walkaround'', ''due'', lab.codes_open(p_sim_run_id, p_vehicle_id, ''perimeter_walkaround'')),');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'),
  'WHERE x.applies AND public.ottoq_service_must_do(x.svc, x.urg)', 'WHERE x.applies AND (public.ottoq_service_must_do(x.svc, x.urg) OR x.svc = ''remote_diagnostics'')');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'), 'SELECT COALESCE(array_agg(c.svc ORDER BY c.svc), ''{}''::text[])', 'SELECT COALESCE(array_agg(DISTINCT c.svc ORDER BY c.svc), ''{}''::text[])');
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_owed'), 'AND a->>''svc'' = c.svc)',
  'AND a->>''svc'' = c.svc AND (COALESCE(a->>''status'', ''pending'') NOT IN (''done'', ''cancelled'') OR NOT lab.codes_open(p_sim_run_id, p_vehicle_id, c.svc)))');      -- a job that was done before the code came does not answer it
SELECT lab.swap(lab.fn('public', 'ottoq_card_work_mark'), 'GREATEST(1, round(COALESCE(cp.est_min_default, 10)))::int AS est',
  'GREATEST(1, round(CASE WHEN o.svc = ''remote_diagnostics'' THEN public.ottoq_policy_get(p_sim_run_id, ''lab_code_restart_min'', 15) WHEN o.svc = ''perimeter_walkaround'' THEN public.ottoq_policy_get(p_sim_run_id, ''lab_code_look_min'', 10) ELSE COALESCE(cp.est_min_default, 10) END))::int AS est');

-- a collision (p4_traps.sql, 7, has how often and how long)
CREATE OR REPLACE FUNCTION lab.after_collision() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  INSERT INTO lab.open_codes VALUES (NEW.sim_run_id, NEW.vehicle_id, 'collision', NEW.occurred_at, true, 1, 'fault_repair', NULL) ON CONFLICT DO NOTHING;
  PERFORM lab.codes_count(NEW.sim_run_id, NEW.vehicle_id);
  RETURN NULL;
END $f$;

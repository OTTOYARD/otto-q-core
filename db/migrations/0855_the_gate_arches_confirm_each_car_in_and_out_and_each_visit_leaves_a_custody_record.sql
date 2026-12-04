-- migration-version: 20261204044253
-- migration-name:    0855_the_gate_arches_confirm_each_car_in_and_out_and_each_visit_leaves_a_custody_record
--
-- 0855  **An arch at the depot's way in and its way out: each pass confirms the car, reads it, leaves a signed record,
--        and each visit leaves a custody record of the car's condition as it came in and as it went out.**
--
-- WHY. Chase, 2026-12-03 (BUILD_QUEUE.md, item D): "There needs to be arches at the entrance and exit of the depot that
--   confirm arrival and departure, but also have sensors and cameras that can talk to OTTO-Q and then be relayed to
--   operators in their app, whether it is orchestra or pulse. [It] will also let us know or confirm details of vehicle.
--   Once it is entered the depot and then exited." And on 2026-12-04: "okay just start."
--   Until this file nothing physical confirmed that a car came in or went out. Arrival was the twin's state change
--   (en_route_to_depot -> arrived_at_gate), departure was the engine's decision (a dispatch the departure test allowed,
--   0543/0544), and neither left a reading of the car. The depot serves several owners and owns none of the cars (rule
--   14), so the record that settles "what state was my car in when you took it, and when you gave it back" is the record
--   an owner relationship stands on. The rental trade keeps exactly this pair, a condition record at pick-up and one at
--   drop-off in the same record (an inspection integration that "compare[s] a vehicle's condition at pickup and
--   drop-off within the same rental or loaner record": https://www.autorentalnews.com/news/tsd-mobility-uveye-partner-on-
--   automated-vehicle-inspections, read through a web search 2026-12-04). OTTO-Q's version is signed, and its departure
--   half is checked against the car's contract: every car leaves clean, charged and ready (rule 9).
--
-- §1 WHAT THIS ADDS.
--   (a) public.ottoq_gate_passes: one row per car per pass through an arch. direction 'in' (the arrival arch,
--       sitePlan.ARRIVAL_ARCH at the east gate) or 'out' (the exit arch at the west gate, EGRESS; ottoyarddepot-sim draws
--       it beside this file). It holds what the arch read (identity, tires, body, sensors, soil; the charge from the
--       car's own telematics at that moment), the verdict, and a payload hash and HMAC signature over it in the scheme
--       every event and service record uses (ottoq_compute_event_hash, ottoq_sign_event). Run-scoped like a service
--       detail record (class engine, registered).
--   (b) public.ottoq_record_gate_pass(...): ONE door for a pass, used by the twin and by a real arch alike. Given
--       readings it records them as the device's (source 'device'); given none it reads the car as the twin holds it
--       (source 'twin_truth', public.ottoq_gate_reading). It emits the signed event gate.pass_in or gate.pass_out, and
--       an alert event beside it when the pass found something a person must see now:
--         gate.arrived_unexpected       a car came in that was not on its way home (en_route_to_depot)
--         gate.identity_unconfirmed     no plate on record for the car, or the plate read is not the plate on record
--         gate.departed_with_open_work  a car went out while the departure test said it may not (rule 9: the exit arch
--                                       confirms, it does not decide; a car that reaches it unfinished is a defect)
--         gate.condition_changed        a car went out with body damage it did not come in with
--   (c) public.ottoq_departure_open_items(vehicle, run, clock, need_readiness): what public.ottoq_departure_clear says
--       no to, item by item (charge short of target, a fault open, each open service, an owner hold, a tire job owed, a
--       repair waiting on its green light). The departure test stays the one decider and is not changed; this is its
--       explanation, and V3 asserts the two agree on every car at the twin depot.
--   (d) public.ottoq_visit_custody: each 'in' pass paired with the car's next 'out' pass in the same run: when it came
--       and went, its charge, tread, soil and body damage in and out, the damage that appeared in the depot's custody,
--       the service records issued between (with their energy), the departure verdict, and contract_met (went out
--       clear, charged to its effective target).
--   (e) public.ottoq_gate_board(depot, owner, run, limit): the passes, custody records and alerts of a run, read-only,
--       for the two cockpits. With an owner named it returns that owner's cars only (OrchestrAV, rule 14); with none,
--       every owner's (OTTO-PULSE, the depot crew).
--   (f) A dial, exit_arch (default 0; 1 at the twin depot). The arrival arch's passes follow the existing arrival_arch
--       (0851). In the twin a pass is recorded by a trigger on vehicles when a car reaches the gate (-> arrived_at_gate)
--       and when it leaves (an on-site state -> en_route_to_deployment or deployed), inside a running sim run only and
--       never at or before the run's start (those are the day's initial conditions, as 0544 reads them). Production has
--       no trigger: a real arch posts through (b), so a pass is never recorded twice.
--
-- §2 WHAT THE TWIN'S ARCH READS, AND WHAT IT CANNOT (ASSUMPTIONS, each named in the reading itself).
--   The twin has no camera; its arch reads the car as the twin holds it, perfectly. Identity: the plate on record
--   (vehicles.license_plate), make, model, colour and class. Tires: tread depth (vehicle_need_profile.tire_tread_mm), one
--   value for the set, as the needs card keeps it. Body: damage the car carries, which in the twin is an open
--   cosmetic_repair on its visit or a technician's minor_cosmetic flag. Sensors: the car's sensor health. Soil: its
--   exterior soil level. Underbody: 'not_modeled' (the twin keeps no underbody truth: no leak, no strike). Charge: the
--   car's own reported SoC at the pass, labelled telematics, not read by the arch. A real arch replaces every one of
--   these with its own reading through (b); detection error is not modeled.
--   Departure time: the twin records the out pass when the car's state leaves the depot (its dispatch), a minute or two
--   before the car physically reaches the exit arch on its drive out. ASSUMPTION; the renderer draws the drive.
--
-- §3 RULES. 9: the exit arch confirms and never decides; a car that reaches it unfinished raises
--   gate.departed_with_open_work at once, and nothing here lets a car leave or keeps one. 14: OrchestrAV's read returns
--   one owner's cars only. 10: nothing here tunes anything. 12: no test or certification is run; a demo run checks it.
--   13: no ceiling. Readings raise no need yet: making the arch's readings the source of the tire, body, sensor and wash
--   needs is BUILD_QUEUE item A, gated by rule 15, and is not this file.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no run live at the twin depot. P1 the functions this
--   file reads exist with the signatures it calls. P2 once. V1 the run-scope registry check finds nothing about the new
--   table. V2 a probe, rolled back, on the twin depot's newest finished run: a car's 'in' and 'out' pass are recorded,
--   their signatures recompute, their events exist, the custody view pairs them with contract_met, an out pass for a car
--   with work open raises gate.departed_with_open_work, and the board returns the pair for the car's owner and for no
--   other owner. V3 ottoq_departure_open_items is empty exactly where ottoq_departure_clear is true, for every car at the
--   twin depot, on that run's last clock, with and without the readiness check.
--
-- §5 CLASSIFICATION. forces_recert TRUE: at the twin depot a run now writes gate passes and their events, so the events
--   atom of a canon there would differ. forces_dial_restart FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-04 at 04:42:53 UTC (10:42 PM CT on 2026-12-03), ledger 20261204044253, through apply_migration, on the
--   fourth send. The first failed inside its own transaction at V2 (text[] || 'literal' reads the literal as an array;
--   the four alert appends became array_append), after V2 had already passed its in pass, clear out pass and custody
--   pairing; the second and third stopped on the database server's confirmation prompt, which got no answer, and
--   applied nothing. No run was live. The ledger holds this whole file byte for byte as committed before this note and
--   the version line (md5 3c6836ff5e6ae1878adccf4b69ed8f2d). At the apply, on run a8138998 (its last clock 2026-12-03
--   15:25:41 UTC): V2 a Waymo car's in pass at 81% and out pass at 100% paired into one custody record, 30.0 minutes,
--   identity by plate both ways, contract_met; the same car going out at 40% raised gate.departed_with_open_work with
--   charge_short first; its owner's board read in 1, out 2, open work 1, and another owner's read nothing. V3 240
--   (car, readiness) pairs, 0 disagreeing with ottoq_departure_clear, 188 not clear at that run's end.
--
-- CHECKED ON A DEMO RUN 2026-12-04, with 0856 and 0857 applied part way through (79734636, busy_day, the twin depot;
--   started 10:44 PM CT on 2026-12-03, stopped 12:24 AM CT, at sim 9:35 AM CT, times read from the run row, the
--   passes and the stop's own now()). 117 passes by the arches, 57 in and 60 out, of 101 cars. All 60 cars that went
--   out read 99% or more at the exit arch (4 at 99%, the G244 tolerance), and none raised gate.departed_with_open_work.
--   5 visits closed both ways, each 51 to 90 minutes, each left at 100% with contract_met; their services in the order
--   done, e.g. inspect, interior_tidy, charge_dcfc, wash, inspect (the readiness check is `inspect` too, so a repeat is
--   real). 52 visits were still open at the stop, none with a verdict (0856). No body damage appeared in custody and no
--   car arrived without a plan. gate.identity_unconfirmed 16 times, for the 14 cars that passed with no plate on record:
--   the arch knew them by the car's own data alone. Both owners' cockpits read this board while it ran (field-ops#41,
--   ottoyard-OTTO-Q#46).
--
-- ROLLBACK: DROP TRIGGER trg_ottoq_gate_pass_twin ON public.vehicles; DROP FUNCTION public.ottoq_gate_pass_twin_trg(),
--   public.ottoq_gate_board(uuid,uuid,uuid,integer), public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,
--   uuid,text), public.ottoq_gate_reading(uuid,uuid), public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean),
--   public.ottoq_exit_arch(uuid); DROP VIEW public.ottoq_visit_custody; DROP TABLE public.ottoq_gate_passes; DELETE FROM
--   public.ottoq_run_scope_registry WHERE table_name = 'ottoq_gate_passes'; DELETE FROM public.ottoq_event_types_catalog
--   WHERE introduced_in = '0855'; DELETE FROM public.ottoq_policy_params WHERE param_key = 'exit_arch'; DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key = 'exit_arch'; DELETE FROM public.ottoq_cert_lineage WHERE name
--   LIKE '0855_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0855 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0855 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF to_regprocedure('public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)') IS NULL
     OR to_regprocedure('public.ottoq_effective_target_soc_at(uuid,timestamptz)') IS NULL
     OR to_regprocedure('public.ottoq_vehicle_fault_open(jsonb)') IS NULL
     OR to_regprocedure('public.ottoq_owner_departure_blocked(uuid,uuid,timestamptz)') IS NULL
     OR to_regprocedure('public.ottoq_tire_job_owed(uuid,timestamptz)') IS NULL
     OR to_regprocedure('public.ottoq_compute_event_hash(jsonb)') IS NULL
     OR to_regprocedure('public.ottoq_sign_event(uuid,timestamptz,text,text,text,uuid,text,text)') IS NULL
     OR to_regprocedure('public.ottoq_record_event(text,text,text,uuid,jsonb,text,jsonb,uuid,uuid,jsonb,jsonb,text,uuid,uuid,uuid,uuid,uuid,text,integer,text,text,text,uuid)') IS NULL
     OR to_regprocedure('public.ottoq_policy_get(uuid,text,numeric)') IS NULL
     OR to_regprocedure('public.ottoq_arrival_arch(uuid)') IS NULL
     OR to_regprocedure('ottoq.ottoq_active_sim_run_id()') IS NULL
     OR to_regprocedure('ottoq.ottoq_run_now()') IS NULL THEN
    RAISE EXCEPTION '0855 P1: a function this file calls is missing or has another signature';
  END IF;
  IF to_regclass('public.ottoq_gate_passes') IS NOT NULL
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key = 'exit_arch')
     OR EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0855_%') THEN
    RAISE EXCEPTION '0855 P2: already applied';
  END IF;
END $pre$;

-- ───────────────────────────────────────────────────────────────────────────────────────────────────── the dial
INSERT INTO public.ottoq_policy_param_catalog
       (param_key, description, default_value, min_value, max_value, affects, agent_writable)
VALUES
  ('exit_arch',
   '0855: 1 = the depot has an inspection arch over its outbound lane at the exit gate (ottoyarddepot-sim). Each car '
   'leaving passes it: the arch confirms the car and reads its condition, OTTO-Q records a signed gate pass and closes '
   'the visit''s custody record, and a car leaving with work open raises gate.departed_with_open_work. It confirms and '
   'never decides (rule 9). 0 = no exit arch: no out pass is recorded.',
   0, 0, 1, 'public.ottoq_exit_arch; public.ottoq_gate_pass_twin_trg', false);

CREATE FUNCTION public.ottoq_exit_arch(p_sim_run_id uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0855: the depot of this run has an exit inspection arch (dial exit_arch). Total: nothing here raises.
  SELECT COALESCE(public.ottoq_policy_get(p_sim_run_id, 'exit_arch', 0), 0) >= 1
$f$;
COMMENT ON FUNCTION public.ottoq_exit_arch(uuid) IS
  '0855: the run''s depot has an exit inspection arch (dial exit_arch), so each car leaving leaves a gate pass.';

-- ──────────────────────────────────────────────────────────────────────────────────────────────── event types
INSERT INTO public.ottoq_event_types_catalog (event_type, category, description, emitter, default_severity, introduced_in, deprecated)
VALUES
  ('gate.pass_in', 'business_event',
   'A car passed the arrival arch: the arch confirmed which car it is and read its condition as it came into the depot''s custody. The pass is a signed row of ottoq_gate_passes.',
   'public.ottoq_record_gate_pass (0855)', 'info', '0855', false),
  ('gate.pass_out', 'business_event',
   'A car passed the exit arch: the arch confirmed which car it is and read its condition as it left the depot''s custody, and the visit''s custody record closed (public.ottoq_visit_custody).',
   'public.ottoq_record_gate_pass (0855)', 'info', '0855', false),
  ('gate.arrived_unexpected', 'audit',
   'A car came through the arrival arch that was not on its way home: no recall and no arrival intent had marked it en route to the depot.',
   'public.ottoq_record_gate_pass (0855)', 'warning', '0855', false),
  ('gate.identity_unconfirmed', 'audit',
   'An arch could not confirm a car''s identity by its plate: the record holds no plate for the car, or the plate read is not the plate on record.',
   'public.ottoq_record_gate_pass (0855)', 'warning', '0855', false),
  ('gate.departed_with_open_work', 'audit',
   'A car went out through the exit arch while public.ottoq_departure_clear said it may not leave (CLAUDE.md rule 9). The arch confirms and does not decide: this is a defect to show the depot crew at once. The payload lists what was open.',
   'public.ottoq_record_gate_pass (0855)', 'critical', '0855', false),
  ('gate.condition_changed', 'audit',
   'A car went out through the exit arch with body damage its arrival pass did not record: damage that appeared in the depot''s custody.',
   'public.ottoq_record_gate_pass (0855)', 'error', '0855', false);

-- ────────────────────────────────────────────────────────────────────────────────────────────── the pass table
CREATE TABLE public.ottoq_gate_passes (
  pass_id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pass_seq            bigserial,
  sim_run_id          uuid REFERENCES public.ottoq_sim_runs(sim_run_id),
  data_source         text NOT NULL CHECK (data_source IN ('production', 'twin', 'replay', 'shadow')),
  depot_id            uuid NOT NULL,
  vehicle_id          uuid REFERENCES public.vehicles(id) ON DELETE SET NULL,
  fleet_operator_id   uuid,
  asset_class_code    text,
  direction           text NOT NULL CHECK (direction IN ('in', 'out')),
  arch                text NOT NULL CHECK (arch IN ('arrival_arch', 'exit_arch')),
  passed_at           timestamptz NOT NULL,
  prior_state         text,
  visit_id            uuid,
  reading_source      text NOT NULL CHECK (reading_source IN ('twin_truth', 'device')),
  identity            jsonb NOT NULL,
  readings            jsonb NOT NULL,
  verdict             text NOT NULL CHECK (verdict IN ('expected', 'unexpected', 'clear', 'open_work')),
  open_items          jsonb NOT NULL DEFAULT '[]'::jsonb,
  alerts              text[] NOT NULL DEFAULT '{}',
  event_id            uuid,
  payload_hash        text NOT NULL,
  signature           text,
  signature_key_id    text NOT NULL,
  signature_algorithm text NOT NULL DEFAULT 'hmac-sha256',
  recorded_at         timestamptz NOT NULL DEFAULT now(),
  CHECK ((direction = 'in'  AND arch = 'arrival_arch' AND verdict IN ('expected', 'unexpected'))
      OR (direction = 'out' AND arch = 'exit_arch'    AND verdict IN ('clear', 'open_work')))
);
CREATE INDEX ottoq_gate_passes_run_vehicle_idx ON public.ottoq_gate_passes (sim_run_id, vehicle_id, passed_at);
CREATE INDEX ottoq_gate_passes_depot_time_idx  ON public.ottoq_gate_passes (depot_id, passed_at DESC);
COMMENT ON TABLE public.ottoq_gate_passes IS
  '0855: one row per car per pass through a gate arch (in at the arrival arch, out at the exit arch): what the arch '
  'read, the verdict, and a payload hash and HMAC signature in the scheme of ottoq_events. Written only by '
  'public.ottoq_record_gate_pass. Run-scoped (class engine): a sim run''s passes die with the run, as its service '
  'records do. public.ottoq_visit_custody pairs them into one custody record per visit.';
ALTER TABLE public.ottoq_gate_passes ENABLE ROW LEVEL SECURITY;

INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note)
VALUES ('public', 'ottoq_gate_passes', 'sim_run_id', 'engine',
        '0855: a sim run''s gate passes die with the run, as its service detail records do; production passes (NULL) are permanent.');

-- ──────────────────────────────────────────────────────── what the departure test says no to, item by item
CREATE FUNCTION public.ottoq_departure_open_items(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamptz,
                                                  p_need_readiness boolean)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0855: public.ottoq_departure_clear's no, item by item. The test stays the one decider; this explains it, clause for
  -- clause in its order, and 0855 V3 asserts the two agree on every car at the twin depot. Empty = clear.
  WITH v AS (SELECT * FROM public.vehicles WHERE id = p_vehicle_id),
  items AS (
    SELECT 1 AS ord, jsonb_build_object('kind', 'charge_short', 'soc_pct', v.current_soc,
                                        'target_pct', public.ottoq_effective_target_soc_at(v.id, p_clock)) AS item
      FROM v WHERE NOT COALESCE(v.current_soc >= public.ottoq_effective_target_soc_at(v.id, p_clock) - 1, false)
    UNION ALL
    SELECT 2, jsonb_build_object('kind', 'fault_open') FROM v WHERE public.ottoq_vehicle_fault_open(v.config)
    UNION ALL
    SELECT 3, jsonb_build_object('kind', 'service_open', 'svc', a->>'svc', 'status', COALESCE(a->>'status', 'pending'),
                                 'visit_id', vn.visit_id)
      FROM public.ottoq_visit_needs vn
      CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
     WHERE vn.vehicle_id = p_vehicle_id
       AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       AND vn.status IN ('open', 'in_progress')
       AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')
       AND (p_need_readiness OR a->>'svc' <> 'readiness_check')
    UNION ALL
    SELECT 4, jsonb_build_object('kind', 'owner_hold') FROM v WHERE public.ottoq_owner_departure_blocked(v.id, p_sim_run_id, p_clock)
    UNION ALL
    SELECT 5, jsonb_build_object('kind', 'tire_job_owed') FROM v WHERE public.ottoq_tire_job_owed(v.id, p_clock)
    UNION ALL
    SELECT 6, jsonb_build_object('kind', 'repair_needs_green_light', 'visit_id', vg.visit_id, 'svc', g->>'svc')
      FROM public.ottoq_visit_needs vg
      CROSS JOIN LATERAL jsonb_array_elements(vg.atoms) g
     WHERE COALESCE(public.ottoq_policy_get(p_sim_run_id, 'repair_needs_its_green_light', 0), 0) >= 1
       AND vg.vehicle_id = p_vehicle_id
       AND COALESCE(vg.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       AND vg.status IN ('open', 'in_progress')
       AND COALESCE((g->>'requires_tech_greenlight')::boolean, false)
       AND COALESCE(g->>'status', 'pending') = 'done'
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_ops_approvals ap
                        WHERE ap.vehicle_id = p_vehicle_id AND ap.approval_type = 'tech_greenlight'
                          AND ap.status = 'approved' AND ap.created_at >= vg.created_at)
  )
  SELECT COALESCE(jsonb_agg(item ORDER BY ord, item->>'svc'), '[]'::jsonb) FROM items
$f$;
COMMENT ON FUNCTION public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean) IS
  '0855: what public.ottoq_departure_clear says no to, item by item (empty = clear). An explanation, never a decider.';

-- ─────────────────────────────────────────────────────────────── what the twin's arch reads (§2's assumptions)
CREATE FUNCTION public.ottoq_gate_reading(p_vehicle_id uuid, p_sim_run_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0855: the car as the twin holds it, read by a perfect arch. A real arch posts its own reading instead.
  SELECT jsonb_build_object(
           'identity', jsonb_build_object('plate', v.license_plate, 'vin', v.vin, 'make', v.make, 'model', v.model,
                                          'color', v.color, 'asset_class_code', v.vehicle_class_code),
           'tires', jsonb_build_object('tread_mm', p.tire_tread_mm, 'per', 'set'),
           'body_damage', COALESCE((
               SELECT jsonb_agg(DISTINCT 'cosmetic'::text)
                 FROM public.ottoq_visit_needs vn CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
                WHERE vn.vehicle_id = v.id
                  AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                    = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                  AND vn.status IN ('open', 'in_progress')
                  AND a->>'svc' = 'cosmetic_repair'
                  AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')),
             CASE WHEN v.config->>'flagged_issue_type' = 'minor_cosmetic' THEN '["cosmetic"]'::jsonb END,
             '[]'::jsonb),
           'sensors', jsonb_build_object('health_pct', p.sensor_health_pct),
           'exterior_soil', p.exterior_soil_level,
           'underbody', 'not_modeled',
           'charge', jsonb_build_object('soc_pct', v.current_soc, 'from', 'telematics'))
    FROM public.vehicles v
    LEFT JOIN public.vehicle_need_profile p ON p.vehicle_id = v.id
   WHERE v.id = p_vehicle_id
$f$;

-- ───────────────────────────────────────────────────────────────────────────────── the one door for a pass
CREATE FUNCTION public.ottoq_record_gate_pass(
  p_vehicle_id  uuid,
  p_direction   text,
  p_at          timestamptz,
  p_sim_run_id  uuid    DEFAULT NULL,
  p_readings    jsonb   DEFAULT NULL,
  p_source      text    DEFAULT 'twin_truth',
  p_depot_id    uuid    DEFAULT NULL,
  p_prior_state text    DEFAULT NULL)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0855: record one pass of a car through a gate arch: confirm it, keep what was read, judge it, sign it, tell people.
-- It never changes the car, its visit or its departure (rule 9: the arch confirms, it does not decide).
DECLARE
  v        public.vehicles%ROWTYPE;
  v_pass   uuid := gen_random_uuid();
  v_depot  uuid;
  v_arch   text;
  v_read   jsonb;
  v_ident  jsonb;
  v_plate  text;
  v_visit  uuid;
  v_verdict text;
  v_open   jsonb := '[]'::jsonb;
  v_alerts text[] := '{}';
  v_in     public.ottoq_gate_passes%ROWTYPE;
  v_new_dmg jsonb := '[]'::jsonb;
  v_ds     text;
  v_payload jsonb;
  v_hash   text;
  v_sig    text;
  v_key    text := 'system:v1';
  v_type   text;
  v_event  uuid;
BEGIN
  IF p_direction NOT IN ('in', 'out') THEN
    RAISE EXCEPTION '0855: a gate pass is in or out, not %', p_direction USING ERRCODE = 'check_violation';
  END IF;
  IF p_source NOT IN ('twin_truth', 'device') THEN
    RAISE EXCEPTION '0855: a reading comes from the twin or from a device, not %', p_source USING ERRCODE = 'check_violation';
  END IF;
  SELECT * INTO v FROM public.vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION '0855: no vehicle %', p_vehicle_id USING ERRCODE = 'no_data_found';
  END IF;
  v_depot := COALESCE(p_depot_id, v.current_depot_id, v.home_depot_id);
  v_arch  := CASE p_direction WHEN 'in' THEN 'arrival_arch' ELSE 'exit_arch' END;
  v_ds    := COALESCE((SELECT CASE WHEN d.feed_mode = 'external' THEN 'production' ELSE 'twin' END
                         FROM public.depots d WHERE d.id = v_depot), 'twin');
  v_read  := COALESCE(p_readings, public.ottoq_gate_reading(v.id, p_sim_run_id));

  -- identity: the plate read against the plate on record; the car's own data (its id and VIN) always names it
  v_plate := NULLIF(v_read #>> '{identity,plate}', '');
  v_ident := jsonb_build_object(
    'vehicle_id', v.id, 'vin', v.vin, 'plate_on_record', v.license_plate, 'plate_read', v_plate,
    'by', CASE WHEN v.license_plate IS NULL THEN 'vehicle_data_only'
               WHEN v_plate IS NULL          THEN 'vehicle_data_only'
               WHEN upper(v_plate) = upper(v.license_plate) THEN 'plate'
               ELSE 'plate_mismatch' END,
    'make', v.make, 'model', v.model, 'asset_class_code', v.vehicle_class_code);
  IF v_ident->>'by' <> 'plate' THEN
    v_alerts := array_append(v_alerts, 'gate.identity_unconfirmed'::text);
  END IF;

  -- the visit the pass belongs to: the car's newest visit in this run
  SELECT vn.visit_id INTO v_visit
    FROM public.ottoq_visit_needs vn
   WHERE vn.vehicle_id = v.id
     AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY vn.created_at DESC LIMIT 1;

  IF p_direction = 'in' THEN
    v_verdict := CASE WHEN COALESCE(p_prior_state, v.current_state::text) IN ('en_route_to_depot', 'arrived_at_gate')
                      THEN 'expected' ELSE 'unexpected' END;
    IF v_verdict = 'unexpected' THEN v_alerts := array_append(v_alerts, 'gate.arrived_unexpected'::text); END IF;
  ELSE
    v_open    := public.ottoq_departure_open_items(v.id, p_sim_run_id, p_at, true);
    v_verdict := CASE WHEN COALESCE(public.ottoq_departure_clear(v.id, p_sim_run_id, p_at, true), false)
                      THEN 'clear' ELSE 'open_work' END;
    IF v_verdict = 'open_work' THEN v_alerts := array_append(v_alerts, 'gate.departed_with_open_work'::text); END IF;
    -- damage that appeared in the depot's custody: on the way out and not on the way in
    SELECT * INTO v_in FROM public.ottoq_gate_passes g
     WHERE g.vehicle_id = v.id AND g.direction = 'in'
       AND g.sim_run_id IS NOT DISTINCT FROM p_sim_run_id AND g.passed_at <= p_at
     ORDER BY g.passed_at DESC LIMIT 1;
    IF FOUND THEN
      SELECT COALESCE(jsonb_agg(d), '[]'::jsonb) INTO v_new_dmg
        FROM jsonb_array_elements(COALESCE(v_read->'body_damage', '[]'::jsonb)) d
       WHERE NOT COALESCE(v_in.readings->'body_damage', '[]'::jsonb) @> jsonb_build_array(d);
      IF jsonb_array_length(v_new_dmg) > 0 THEN v_alerts := array_append(v_alerts, 'gate.condition_changed'::text); END IF;
    END IF;
  END IF;

  v_type := 'gate.pass_' || p_direction;
  v_payload := jsonb_build_object(
    'pass_id', v_pass, 'direction', p_direction, 'arch', v_arch, 'vehicle_id', v.id, 'depot_id', v_depot,
    'fleet_operator_id', v.fleet_operator_id, 'passed_at', p_at, 'visit_id', v_visit, 'reading_source', p_source,
    'identity', v_ident, 'readings', v_read, 'verdict', v_verdict, 'open_items', v_open, 'alerts', to_jsonb(v_alerts),
    'new_damage', v_new_dmg);
  v_hash := public.ottoq_compute_event_hash(v_payload);
  v_sig  := public.ottoq_sign_event(v_pass, p_at, 'external_sensor', v_type, 'gate_pass', v_pass, v_hash, v_key);

  v_event := public.ottoq_record_event(
    p_actor_type => 'external_sensor', p_event_type => v_type, p_entity_type => 'gate_pass', p_entity_id => v_pass,
    p_payload => v_payload, p_actor_id => v_arch, p_actor_metadata => jsonb_build_object('reading_source', p_source),
    p_fleet_operator_id => v.fleet_operator_id, p_depot_id => v_depot, p_outcome => 'succeeded',
    p_ingest_source => 'kernel', p_signing_key_id => v_key, p_data_source => v_ds, p_sim_run_id => p_sim_run_id);

  INSERT INTO public.ottoq_gate_passes
    (pass_id, sim_run_id, data_source, depot_id, vehicle_id, fleet_operator_id, asset_class_code, direction, arch,
     passed_at, prior_state, visit_id, reading_source, identity, readings, verdict, open_items, alerts, event_id,
     payload_hash, signature, signature_key_id)
  VALUES
    (v_pass, p_sim_run_id, v_ds, v_depot, v.id, v.fleet_operator_id, v.vehicle_class_code, p_direction, v_arch,
     p_at, COALESCE(p_prior_state, v.current_state::text), v_visit, p_source, v_ident, v_read, v_verdict, v_open,
     v_alerts, v_event, v_hash, v_sig, v_key);

  -- each alert is its own event, so a cockpit or a person can subscribe to it alone
  IF array_length(v_alerts, 1) > 0 THEN
    PERFORM public.ottoq_record_event(
      p_actor_type => 'external_sensor', p_event_type => a, p_entity_type => 'vehicle', p_entity_id => v.id,
      p_payload => jsonb_build_object('pass_id', v_pass, 'direction', p_direction, 'passed_at', p_at,
                                      'identity', v_ident, 'open_items', v_open, 'new_damage', v_new_dmg),
      p_actor_id => v_arch, p_fleet_operator_id => v.fleet_operator_id, p_depot_id => v_depot,
      p_parent_event_id => v_event, p_ingest_source => 'kernel', p_signing_key_id => v_key,
      p_data_source => v_ds, p_sim_run_id => p_sim_run_id)
      FROM unnest(v_alerts) a;
  END IF;
  RETURN v_pass;
END;
$f$;
COMMENT ON FUNCTION public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,uuid,text) IS
  '0855: the one door for a gate arch pass, the twin''s and a real arch''s. Records, signs and alerts; never changes the '
  'car, its visit or its departure.';
REVOKE ALL ON FUNCTION public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,uuid,text) FROM PUBLIC, anon, authenticated;

-- ───────────────────────────────────────────────────────────────────────────────── the twin's two arches
CREATE FUNCTION public.ottoq_gate_pass_twin_trg() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0855: in a running sim run, a car reaching the gate passes the arrival arch and a car leaving passes the exit arch.
-- Never at or before the run's start (the day's initial conditions, as 0544 reads them). Production has no trigger: a
-- real arch posts through public.ottoq_record_gate_pass. A pass that fails is reported and never stops the engine.
DECLARE
  v_run uuid; v_t0 timestamptz; v_clock timestamptz; v_dir text;
BEGIN
  IF NEW.current_state::text = 'arrived_at_gate' THEN
    v_dir := 'in';
  ELSIF NEW.current_state::text IN ('en_route_to_deployment', 'deployed')
        AND OLD.current_state::text IN ('arrived_at_gate', 'staged_awaiting_service', 'charging_dcfc', 'charging_l2',
                                        'charge_complete_holding', 'in_wash_bay', 'in_detail_bay', 'in_service_bay',
                                        'service_complete_holding', 'staged_for_departure', 'emergency_staged') THEN
    v_dir := 'out';
  ELSE
    RETURN NULL;
  END IF;
  SELECT r.sim_run_id, r.sim_clock_start, r.sim_clock_current INTO v_run, v_t0, v_clock
    FROM public.ottoq_sim_runs r
   WHERE r.depot_id = COALESCE(NEW.current_depot_id, NEW.home_depot_id) AND r.status = 'running'
   ORDER BY r.started_at DESC NULLS LAST LIMIT 1;
  IF v_run IS NULL THEN RETURN NULL; END IF;
  IF ottoq.ottoq_active_sim_run_id() IS NOT DISTINCT FROM v_run THEN
    v_clock := ottoq.ottoq_run_now();
  END IF;
  IF v_clock IS NULL OR v_clock <= v_t0 THEN RETURN NULL; END IF;
  IF (v_dir = 'in' AND NOT public.ottoq_arrival_arch(v_run)) OR (v_dir = 'out' AND NOT public.ottoq_exit_arch(v_run)) THEN
    RETURN NULL;
  END IF;
  BEGIN
    PERFORM public.ottoq_record_gate_pass(NEW.id, v_dir, v_clock, v_run, NULL, 'twin_truth',
                                          COALESCE(NEW.current_depot_id, NEW.home_depot_id), OLD.current_state::text);
  EXCEPTION WHEN OTHERS THEN
    BEGIN
      PERFORM public.ottoq_record_event(
        p_actor_type => 'ottoq_engine', p_event_type => 'gate.pass_failed', p_entity_type => 'vehicle',
        p_entity_id => NEW.id, p_payload => jsonb_build_object('direction', v_dir, 'sqlstate', SQLSTATE, 'error', SQLERRM),
        p_actor_id => 'ottoq_gate_pass_twin_trg', p_severity => 'error',
        p_depot_id => COALESCE(NEW.current_depot_id, NEW.home_depot_id), p_ingest_source => 'kernel',
        p_data_source => 'twin', p_sim_run_id => v_run);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0855: a gate pass for % failed (%) and its failure could not be recorded', NEW.id, SQLERRM;
    END;
  END;
  RETURN NULL;
END;
$f$;

CREATE TRIGGER trg_ottoq_gate_pass_twin
  AFTER UPDATE OF current_state ON public.vehicles
  FOR EACH ROW WHEN (OLD.current_state IS DISTINCT FROM NEW.current_state)
  EXECUTE FUNCTION public.ottoq_gate_pass_twin_trg();

INSERT INTO public.ottoq_event_types_catalog (event_type, category, description, emitter, default_severity, introduced_in, deprecated)
VALUES ('gate.pass_failed', 'system_event',
        'The twin''s gate arch could not record a pass. The engine went on; the payload names the error.',
        'public.ottoq_gate_pass_twin_trg (0855)', 'error', '0855', false);

-- ──────────────────────────────────────────────────────────────────────────── one custody record per visit
CREATE VIEW public.ottoq_visit_custody AS
SELECT
  i.sim_run_id, i.data_source, i.depot_id, i.vehicle_id, i.fleet_operator_id, i.asset_class_code,
  i.visit_id,
  i.passed_at                                   AS arrived_at,
  o.passed_at                                   AS departed_at,
  round(EXTRACT(EPOCH FROM (o.passed_at - i.passed_at)) / 60.0, 1) AS dwell_min,
  i.identity->>'by'                             AS identity_in,
  o.identity->>'by'                             AS identity_out,
  i.verdict                                     AS arrival_verdict,
  o.verdict                                     AS departure_verdict,
  (i.readings #>> '{charge,soc_pct}')::numeric  AS soc_in,
  (o.readings #>> '{charge,soc_pct}')::numeric  AS soc_out,
  (i.readings #>> '{tires,tread_mm}')::numeric  AS tread_in_mm,
  (o.readings #>> '{tires,tread_mm}')::numeric  AS tread_out_mm,
  (i.readings ->> 'exterior_soil')::numeric     AS soil_in,
  (o.readings ->> 'exterior_soil')::numeric     AS soil_out,
  COALESCE(i.readings->'body_damage', '[]'::jsonb) AS damage_in,
  o.readings->'body_damage'                     AS damage_out,
  (SELECT COALESCE(jsonb_agg(d), '[]'::jsonb)
     FROM jsonb_array_elements(COALESCE(o.readings->'body_damage', '[]'::jsonb)) d
    WHERE NOT COALESCE(i.readings->'body_damage', '[]'::jsonb) @> jsonb_build_array(d)) AS damage_in_custody,
  s.services                                    AS services_done,
  s.sdr_count,
  s.energy_kwh,
  o.open_items                                  AS open_items_at_exit,
  (o.pass_id IS NOT NULL AND o.verdict = 'clear') AS contract_met,
  i.pass_id                                     AS in_pass_id,
  o.pass_id                                     AS out_pass_id,
  i.signature                                   AS in_signature,
  o.signature                                   AS out_signature
FROM public.ottoq_gate_passes i
LEFT JOIN LATERAL (
  SELECT g.* FROM public.ottoq_gate_passes g
   WHERE g.vehicle_id = i.vehicle_id AND g.direction = 'out'
     AND g.sim_run_id IS NOT DISTINCT FROM i.sim_run_id AND g.passed_at >= i.passed_at
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_gate_passes n
                      WHERE n.vehicle_id = i.vehicle_id AND n.direction = 'in'
                        AND n.sim_run_id IS NOT DISTINCT FROM i.sim_run_id
                        AND n.passed_at > i.passed_at AND n.passed_at < g.passed_at)
   ORDER BY g.passed_at LIMIT 1) o ON true
LEFT JOIN LATERAL (
  SELECT COALESCE(jsonb_agg(r.operation_code ORDER BY r.ended_at), '[]'::jsonb) AS services,
         count(*) AS sdr_count, round(COALESCE(sum(r.energy_kwh), 0), 2) AS energy_kwh
    FROM public.ottoq_service_detail_records r
   WHERE r.vehicle_id = i.vehicle_id AND r.sim_run_id IS NOT DISTINCT FROM i.sim_run_id
     AND r.ended_at >= i.passed_at AND (o.passed_at IS NULL OR r.ended_at <= o.passed_at)) s ON true
WHERE i.direction = 'in';
COMMENT ON VIEW public.ottoq_visit_custody IS
  '0855: one custody record per car per visit: its arrival pass paired with its next exit pass in the same run. '
  'Condition in and out, the damage that appeared in the depot''s custody, the service records issued between, and '
  'contract_met (the car went out with nothing open, which includes its charge at its effective target: rule 9). A '
  'visit still in custody has no departure yet.';

-- ─────────────────────────────────────────────────────────────────────────────── the cockpits' one read
CREATE FUNCTION public.ottoq_gate_board(p_depot_id uuid, p_fleet_operator_id uuid DEFAULT NULL,
                                        p_sim_run_id uuid DEFAULT NULL, p_limit integer DEFAULT 200)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
/* 0855. The gate arches' passes, custody records and alerts of one run at one depot, newest first, read-only.
   With an owner named: that owner's cars only (OrchestrAV; CLAUDE.md rule 14). With none: every owner's (OTTO-PULSE).
   Never a signature secret; the signature itself is returned so a reader can check it. */
DECLARE
  v_run uuid; v_clock timestamptz; v_status text; v_lim integer := LEAST(GREATEST(COALESCE(p_limit, 200), 1), 1000);
  v_passes jsonb; v_custody jsonb; v_alerts jsonb; v_counts jsonb;
BEGIN
  IF p_depot_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'depot_required', 'message', 'Name the depot to read.');
  END IF;
  IF p_fleet_operator_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.fleet_operators WHERE id = p_fleet_operator_id) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'unknown_fleet_operator', 'message', 'No such fleet operator.');
  END IF;
  SELECT r.sim_run_id, r.sim_clock_current, r.status INTO v_run, v_clock, v_status
    FROM public.ottoq_sim_runs r
   WHERE r.depot_id = p_depot_id AND (p_sim_run_id IS NULL OR r.sim_run_id = p_sim_run_id)
   ORDER BY (r.status IN ('running', 'paused')) DESC, r.started_at DESC NULLS LAST LIMIT 1;

  SELECT COALESCE(jsonb_agg(x ORDER BY x->>'passed_at' DESC), '[]'::jsonb) INTO v_passes FROM (
    SELECT jsonb_build_object(
             'pass_id', g.pass_id, 'direction', g.direction, 'arch', g.arch, 'passed_at', g.passed_at,
             'vehicle_id', g.vehicle_id, 'vehicle', ve.display_name, 'make', ve.make, 'model', ve.model,
             'fleet_operator_id', g.fleet_operator_id, 'owner', fo.name, 'visit_id', g.visit_id,
             'identity', g.identity, 'readings', g.readings, 'verdict', g.verdict, 'open_items', g.open_items,
             'alerts', to_jsonb(g.alerts), 'reading_source', g.reading_source,
             'payload_hash', g.payload_hash, 'signature', g.signature, 'signature_key_id', g.signature_key_id) AS x
      FROM public.ottoq_gate_passes g
      LEFT JOIN public.vehicles ve ON ve.id = g.vehicle_id
      LEFT JOIN public.fleet_operators fo ON fo.id = g.fleet_operator_id
     WHERE g.depot_id = p_depot_id AND g.sim_run_id IS NOT DISTINCT FROM v_run
       AND (p_fleet_operator_id IS NULL OR g.fleet_operator_id = p_fleet_operator_id)
     ORDER BY g.passed_at DESC LIMIT v_lim) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY x->>'arrived_at' DESC), '[]'::jsonb) INTO v_custody FROM (
    SELECT to_jsonb(c) - 'in_signature' - 'out_signature' || jsonb_build_object('vehicle', ve.display_name, 'owner', fo.name) AS x
      FROM public.ottoq_visit_custody c
      LEFT JOIN public.vehicles ve ON ve.id = c.vehicle_id
      LEFT JOIN public.fleet_operators fo ON fo.id = c.fleet_operator_id
     WHERE c.depot_id = p_depot_id AND c.sim_run_id IS NOT DISTINCT FROM v_run
       AND (p_fleet_operator_id IS NULL OR c.fleet_operator_id = p_fleet_operator_id)
     ORDER BY c.arrived_at DESC LIMIT v_lim) s;

  SELECT COALESCE(jsonb_agg(x ORDER BY x->>'passed_at' DESC), '[]'::jsonb) INTO v_alerts FROM (
    SELECT jsonb_build_object('alert', a, 'pass_id', g.pass_id, 'direction', g.direction, 'passed_at', g.passed_at,
                              'vehicle_id', g.vehicle_id, 'vehicle', ve.display_name, 'owner', fo.name,
                              'open_items', g.open_items, 'identity', g.identity) AS x
      FROM public.ottoq_gate_passes g
      CROSS JOIN LATERAL unnest(g.alerts) a
      LEFT JOIN public.vehicles ve ON ve.id = g.vehicle_id
      LEFT JOIN public.fleet_operators fo ON fo.id = g.fleet_operator_id
     WHERE g.depot_id = p_depot_id AND g.sim_run_id IS NOT DISTINCT FROM v_run
       AND (p_fleet_operator_id IS NULL OR g.fleet_operator_id = p_fleet_operator_id)
     ORDER BY g.passed_at DESC LIMIT v_lim) s;

  SELECT jsonb_build_object(
           'in', count(*) FILTER (WHERE g.direction = 'in'),
           'out', count(*) FILTER (WHERE g.direction = 'out'),
           'in_custody', (SELECT count(*) FROM public.ottoq_visit_custody c
                           WHERE c.depot_id = p_depot_id AND c.sim_run_id IS NOT DISTINCT FROM v_run
                             AND c.departed_at IS NULL
                             AND (p_fleet_operator_id IS NULL OR c.fleet_operator_id = p_fleet_operator_id)),
           'departed_with_open_work', count(*) FILTER (WHERE 'gate.departed_with_open_work' = ANY (g.alerts)),
           'identity_unconfirmed', count(*) FILTER (WHERE 'gate.identity_unconfirmed' = ANY (g.alerts)),
           'arrived_unexpected', count(*) FILTER (WHERE 'gate.arrived_unexpected' = ANY (g.alerts)),
           'condition_changed', count(*) FILTER (WHERE 'gate.condition_changed' = ANY (g.alerts)))
    INTO v_counts
    FROM public.ottoq_gate_passes g
   WHERE g.depot_id = p_depot_id AND g.sim_run_id IS NOT DISTINCT FROM v_run
     AND (p_fleet_operator_id IS NULL OR g.fleet_operator_id = p_fleet_operator_id);

  RETURN jsonb_build_object(
    'ok', true, 'depot_id', p_depot_id, 'fleet_operator_id', p_fleet_operator_id,
    'run', jsonb_build_object('sim_run_id', v_run, 'status', v_status, 'sim_clock', v_clock),
    'arches', jsonb_build_object('arrival', public.ottoq_arrival_arch(v_run), 'exit', public.ottoq_exit_arch(v_run)),
    'counts', v_counts, 'alerts', v_alerts, 'passes', v_passes, 'custody', v_custody);
END;
$f$;
COMMENT ON FUNCTION public.ottoq_gate_board(uuid,uuid,uuid,integer) IS
  '0855: the gate arches'' passes, custody records and alerts of a run, read-only. Owner named: that owner''s cars only '
  '(OrchestrAV, rule 14). None: every owner''s (OTTO-PULSE).';
GRANT EXECUTE ON FUNCTION public.ottoq_gate_board(uuid,uuid,uuid,integer) TO anon, authenticated, service_role;

-- ─────────────────────────────────────────────────────────────────────────────────────────────── V1
DO $v1$
DECLARE v_n integer;
BEGIN
  SELECT count(*) INTO v_n FROM public.ottoq_check_run_scope_registry() f WHERE f.table_name = 'ottoq_gate_passes';
  IF v_n > 0 THEN RAISE EXCEPTION '0855 V1: the run-scope registry check names ottoq_gate_passes (% findings)', v_n; END IF;
END $v1$;

-- ─────────────────────────────────────────────────────────────── V2 (a probe, rolled back by its own raise)
CREATE TEMP TABLE _0855_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE
  v_run uuid; v_clock timestamptz; v_car uuid; v_owner uuid; v_other uuid;
  p_in uuid; p_out uuid; p_bad uuid; g public.ottoq_gate_passes%ROWTYPE; c record; b jsonb; b2 jsonb;
  v_r jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock
    FROM public.ottoq_sim_runs r
   WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.status <> 'running' AND r.sim_clock_current IS NOT NULL
     AND r.purged_at IS NULL
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0855 V2: no finished run at the twin depot to probe on'; END IF;
  SELECT v.id, v.fleet_operator_id INTO v_car, v_owner
    FROM public.vehicles v
   WHERE COALESCE(v.current_depot_id, v.home_depot_id) = '11111111-1111-1111-1111-111111111111'
     AND v.license_plate IS NOT NULL AND v.fleet_operator_id IS NOT NULL AND v.is_active
     AND NOT public.ottoq_vehicle_fault_open(v.config) AND NOT public.ottoq_tire_job_owed(v.id, v_clock)
     AND NOT public.ottoq_owner_departure_blocked(v.id, v_run, v_clock)
   ORDER BY v.id LIMIT 1;
  IF v_car IS NULL THEN RAISE EXCEPTION '0855 V2: no car at the twin depot to probe with'; END IF;
  SELECT f.id INTO v_other FROM public.fleet_operators f WHERE f.id <> v_owner ORDER BY f.id LIMIT 1;

  BEGIN
    p_in  := public.ottoq_record_gate_pass(v_car, 'in',  v_clock - interval '30 minutes', v_run, NULL, 'twin_truth', NULL, 'en_route_to_depot');
    -- the out pass with every check satisfied: a device reading of the same car, its charge at target, nothing open
    UPDATE public.vehicles SET current_soc = 100 WHERE id = v_car;
    UPDATE public.ottoq_visit_needs SET status = 'complete' WHERE vehicle_id = v_car AND sim_run_id = v_run AND status IN ('open', 'in_progress');
    p_out := public.ottoq_record_gate_pass(v_car, 'out', v_clock, v_run, NULL, 'twin_truth', NULL, 'staged_for_departure');

    SELECT * INTO g FROM public.ottoq_gate_passes WHERE pass_id = p_in;
    IF g.verdict <> 'expected' OR g.identity->>'by' <> 'plate' OR g.signature IS NULL
       OR g.signature IS DISTINCT FROM public.ottoq_sign_event(g.pass_id, g.passed_at, 'external_sensor', 'gate.pass_in',
                                                              'gate_pass', g.pass_id, g.payload_hash, g.signature_key_id)
       OR NOT EXISTS (SELECT 1 FROM public.ottoq_events e WHERE e.event_id = g.event_id AND e.event_type = 'gate.pass_in'
                        AND e.payload_hash = g.payload_hash) THEN
      RAISE EXCEPTION '0855 V2: the in pass is not what was recorded: %', to_jsonb(g);
    END IF;
    SELECT * INTO g FROM public.ottoq_gate_passes WHERE pass_id = p_out;
    IF g.verdict <> 'clear' OR jsonb_array_length(g.open_items) <> 0 OR array_length(g.alerts, 1) IS NOT NULL THEN
      RAISE EXCEPTION '0855 V2: the clear out pass is not clear: %', to_jsonb(g);
    END IF;
    SELECT * INTO c FROM public.ottoq_visit_custody WHERE in_pass_id = p_in;
    IF c.out_pass_id IS DISTINCT FROM p_out OR NOT c.contract_met OR c.dwell_min <> 30.0 THEN
      RAISE EXCEPTION '0855 V2: the custody record does not pair the passes: %', to_jsonb(c);
    END IF;
    v_r := v_r || jsonb_build_object('custody', to_jsonb(c) - 'in_signature' - 'out_signature');

    -- an out pass for a car with work open raises the alert and is still recorded
    UPDATE public.vehicles SET current_soc = 40 WHERE id = v_car;
    p_bad := public.ottoq_record_gate_pass(v_car, 'out', v_clock + interval '1 minute', v_run, NULL, 'twin_truth', NULL, 'staged_for_departure');
    SELECT * INTO g FROM public.ottoq_gate_passes WHERE pass_id = p_bad;
    IF g.verdict <> 'open_work' OR NOT ('gate.departed_with_open_work' = ANY (g.alerts))
       OR g.open_items -> 0 ->> 'kind' <> 'charge_short'
       OR NOT EXISTS (SELECT 1 FROM public.ottoq_events e WHERE e.event_type = 'gate.departed_with_open_work'
                        AND e.parent_event_id = g.event_id AND e.severity = 'critical') THEN
      RAISE EXCEPTION '0855 V2: an unfinished departure did not raise its alert: %', to_jsonb(g);
    END IF;
    v_r := v_r || jsonb_build_object('open_work_pass', jsonb_build_object('verdict', g.verdict, 'alerts', g.alerts, 'open_items', g.open_items));

    -- the board: the owner sees the pair; another owner sees nothing of it
    b  := public.ottoq_gate_board('11111111-1111-1111-1111-111111111111', v_owner, v_run);
    b2 := public.ottoq_gate_board('11111111-1111-1111-1111-111111111111', v_other, v_run);
    IF (b->'counts'->>'in')::int <> 1 OR (b->'counts'->>'out')::int <> 2 OR (b->'counts'->>'departed_with_open_work')::int <> 1
       OR (b2->'counts'->>'in')::int <> 0 OR jsonb_array_length(b2->'passes') <> 0 THEN
      RAISE EXCEPTION '0855 V2: the board does not scope by owner: % / %', b->'counts', b2->'counts';
    END IF;
    v_r := v_r || jsonb_build_object('run', v_run, 'owner_counts', b->'counts', 'other_owner_counts', b2->'counts');
    RAISE EXCEPTION USING ERRCODE = 'P0855', MESSAGE = v_r::text;
  EXCEPTION WHEN SQLSTATE 'P0855' THEN
    v_r := SQLERRM::jsonb;
  END;
  IF EXISTS (SELECT 1 FROM public.ottoq_gate_passes) THEN RAISE EXCEPTION '0855 V2: the probe left passes behind'; END IF;
  INSERT INTO _0855_probe_result VALUES (v_r);
  RAISE NOTICE '0855 V2: %', v_r;
END $v2$;

-- ───────────────────────────────────────── V3: the explanation agrees with the decider on every car at the twin depot
DO $v3$
DECLARE v_run uuid; v_clock timestamptz; v_bad integer; v_n integer; v_open integer;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock
    FROM public.ottoq_sim_runs r
   WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.status <> 'running' AND r.sim_clock_current IS NOT NULL
     AND r.purged_at IS NULL
   ORDER BY r.started_at DESC LIMIT 1;
  SELECT count(*),
         count(*) FILTER (WHERE COALESCE(public.ottoq_departure_clear(v.id, v_run, v_clock, b.r), false)
                                <> (jsonb_array_length(public.ottoq_departure_open_items(v.id, v_run, v_clock, b.r)) = 0)),
         count(*) FILTER (WHERE jsonb_array_length(public.ottoq_departure_open_items(v.id, v_run, v_clock, b.r)) > 0)
    INTO v_n, v_bad, v_open
    FROM public.vehicles v CROSS JOIN (VALUES (true), (false)) b(r)
   WHERE COALESCE(v.current_depot_id, v.home_depot_id) = '11111111-1111-1111-1111-111111111111';
  IF v_bad > 0 THEN
    RAISE EXCEPTION '0855 V3: the open items disagree with the departure test on % of % (car, readiness) pairs', v_bad, v_n;
  END IF;
  UPDATE _0855_probe_result SET result = result || jsonb_build_object('v3', jsonb_build_object(
    'pairs', v_n, 'disagree', v_bad, 'not_clear', v_open, 'run', v_run, 'clock', v_clock));
END $v3$;

-- on at the twin depot, under the name of the person who decided it (rule 12)
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'exit_arch', 1, 'Chase (delegated to Claude Code: 0855)', now());

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0855_the_gate_arches_confirm_each_car_in_and_out_and_each_visit_leaves_a_custody_record', true, false,
        'exit_arch (default 0, 1 at the twin depot) and arrival_arch: each car''s pass through a gate arch leaves a signed '
        || 'ottoq_gate_passes row and its events; ottoq_visit_custody pairs them per visit. Probe at apply (rolled back): '
        || COALESCE((SELECT result::text FROM _0855_probe_result LIMIT 1), 'no result'), now());
COMMIT;

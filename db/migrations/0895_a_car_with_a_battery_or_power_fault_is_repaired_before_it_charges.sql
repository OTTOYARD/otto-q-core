-- migration-version: 20270102055500
-- migration-name:    0895_a_car_with_a_battery_or_power_fault_is_repaired_before_it_charges
--
-- 0895  **A car with an open battery or power fault waits for its repair in the service bay and charges only afterwards.
--       Behind a switch, which is off.**
--
-- WHY. 0872 sorts the twin's 22 codes, and three of them are about the battery or the power that drives the car: the
--   battery sensor gives bad readings (AV-SN010), the battery's coolant is too hot (AV-PT001), the motor inverter has a
--   fault (AV-PT010). Such a car is called home at once and gets its repair. But when both service bays are taken it
--   charges first, on a 350 kW post, with that fault open. 0891 helps only while a bay stands empty. A car whose own
--   record holds a battery fault from before the run slips past in the same way: the start of a run gives 2 cars in 1,000
--   the standard code P0AA6 (0847), and that code says that the high-voltage battery has lost its insulation (General
--   Motors bulletin 21-NA-224).
--
-- The engine already has the right rule for its other kind of fault. A car that breaks down in the depot carries
--   config.exception, and since 0557 and 0558 it is repaired before it charges: no charger is held for it, its plan
--   starts with the repair, and the gate for commands refuses its charge (ottoq.ottoq_validate_assignment,
--   vehicle_fault_open). Neither a code from the road nor one in the car's record sets that mark, and no rule in the
--   register that the shield asks (public.ottoq_rules) names them.
--
-- What others say (docs/research/direct/2026-12-30-error-codes-and-dirty-cars.md, section 5): Jaguar's recalls of the
--   I-PACE, a car that Waymo runs, say that faults inside its battery can overheat it, in the cars of 2019 and 2020 above
--   about 85% charge. The maker does not forbid the charge. It limits it, to 75, 80 or 90% by the recall, lets the car
--   drive on, and asks owners to charge and park outside, away from buildings, until the car has its update or its repair
--   (NHTSA 24V-183, 24V-633, 26V-067). This file is stricter: no charge at all before the service bay has looked. A maker
--   knows which fault its car has. The depot has a code. When the maker's own list allows a charge up to some level, that
--   code leaves the rule, and the level goes where the owner's charge limit is kept (0539, 0605).
--
-- THIS IS THE BUILD TRACK'S PROPOSAL. Chase's rule (CLAUDE.md rule 9, 2026-12-30) says that a car with an error code
--   comes home at once and is dealt with at the depot. Whether it may charge before its repair, he has not said. The
--   switch waits for his word.
--
-- §1 WHAT THIS DOES, with the switch repair_before_charge at 1. It acts only where no_car_works_with_an_open_fault (0872)
--   is 1 too, because only then are the codes kept by name.
--   (a) public.ottoq_dtc_response gets a column, no_charge_before_repair. It is true for the three codes. A code that
--       nobody has sorted counts as one of them until somebody has, P0AA6 among them. The name that 0873 writes down for
--       a collision is not on the list either, so a car that had one and can still drive is repaired before it charges
--       too: nobody knows what the crash did to its battery before somebody has looked. The car maker's own list replaces
--       all of this.
--   (b) At the start of each decision tick public.ottoq_mark_repair_before_charge puts a mark,
--       config.repair_before_charge, on every car with such a fault open, wherever the car is. One new function says
--       which faults these are, public.ottoq_faults_before_charge. It reads the same three sources as
--       public.ottoq_open_faults (0872): the codes from the road, the car's own record (a fault from before the run, or
--       one that its maker reports), and the ledger's count when nobody listed the fault. It takes only faults that a
--       repair closes, so no car is repaired for ever. The mark holds the codes and since when.
--       A repair that is done takes the mark off (public.ottoq_codes_done), in the same step and whatever the switches
--         say: the routing of broken-down cars runs before the next decision tick, and would send a car with a mark that
--         is over back for a second repair. The start of a run takes off what an earlier run left
--         (twin.ottoq_sim_seed_fleet), as it does with the record of a breakdown.
--   (c) public.ottoq_vehicle_fault_open is true for that mark as well. So all that the engine does today for a car that
--       broke down holds for this car too, at the 21 functions that ask it (20 of today's engine, and one of 0878): the
--       charging line passes it over, a post promised to it is given back, no post is booked for it, its plan starts with
--       the repair, its charge is refused at the gate for commands, and it does not leave.
--   (d) At the gate the car goes to a parking stall and into the line for the service bay, as a car without a charge to
--       do. Before, only a car that needed no charge took that way, and this one would have stood at the gate.
--   (e) A marked car that stands in a parking stall and still reads "at the gate" counts as parked from the next decision
--       on, and keeps the minute it was parked. That happens when the engine parks a car whose visit is not worked out
--       yet, or one that a solver looks at first (ottoq.ottoq_place_unplaced_vehicles; 0891 (c) tells it for the service
--       bays). The charging line passes such a car over, the way in at the gate is for cars without a stall, and the
--       service step reads only the parked cars: it would have stood there with its fault open and nobody to move it.
--   (f) A rule for the register that the shield asks, HW.007.repair_before_charge, for the choice of a charging post and
--       for the moment power begins. It reads the faults themselves and not the mark, so it holds also when a mark is
--       missing. It is written as a DRAFT: the shield asks only active and shadow rules. Who sets the switch sets the
--       rule to active too, so that no other door can start such a charge.
--
-- RULE 9: the car gets all of its work and its full charge, in the order that rule 9 names for a vehicle emergency. RULE
--   14: no car goes ahead of another. It takes its turn for a service bay by the time it came, and gets into the charging
--   line after its repair with the minutes that it has stood waiting. RULE 15: no car goes to a service bay that would
--   not have gone.
--
-- §2 WHAT IT COSTS. In the lab's bays-only test (lab/research/p4_max_throughput/sweeps/bays_alone.txt, 20,000 simulated
--   days a line) with 450 cars, 5.0 in 100 waits for a service bay pass 30 minutes with this rule, against 4.5 without
--   it. The mark is 5: with this rule 450 cars are as many as the two bays carry, without it about 470. That takes one
--   repair in ten as such a fault, which is an assumption. The cars that may not charge first pass 30 minutes in 9.3 of
--   100 cases. The test counts the wait for the bay, and not the charge after it. If no car whose fault needs a service
--   bay might charge before its repair, it would be 10.8 in 100, and the bays would hold about 310 cars. The twin never
--   sends one of the three codes (twin.ottoq_sim_maybe_spawn_dtc draws from six groups, and theirs is not among them), so
--   no day played so far changes with the switch.
--
-- So it was tried on a day that has such codes on purpose (battery_day.sql in the lab folder: 116 cars, 12 hours, codes
--   20 times as often as usual, a third of them set to be one of the three; 26 of its 61 codes were). 26 cars came home
--   with one. Without the rule 23 of them were put on a charger with the fault open. With it none was, in the lab's play
--   and in the engine with these files and with both rules of the register active (HW.007 here, HW.008 in 0896), which
--   gave the same day minute by minute. The two rules were asked 344 times and never had to say no: the engine's own
--   steps keep such a car away before them. Two bays cannot keep up with so many faults: 13 of the 26 were repaired, and
--   then charged, by the end of the day. One more stood in a bay, and 12 in line, off the road and off the chargers.
--
-- And on one plain day of today's engine with Chase's rules on (0872, 0874, 0875, 0884, 0885 and the line of 0896; run
--   2fd0b888-5bba-4bef-8847-2e9d09f3f67d, 116 cars): the car that began the day with P0AA6 was called at 6:01 PM and at
--   the gate at 7:12 PM. Without this file it was on a charger in that minute with the fault open, although a service bay
--   stood empty, and in the bay 67 minutes after the gate. From the same start with this switch, 0878 and 0891 on as well
--   it was in the bay 1 minute after the gate and charged after its repair.
--
-- §3 WHAT IT DOES NOT DO. It does not end a charge that is under way when the code comes, and it does not move a car that
--   stands on a post already. In the twin no code comes to a car in the depot. At a real depot ending the charge is the
--   work of the car's battery and the charger, and the car is not plugged in again before its repair. It does not say
--   where the car stands while it waits. For a car whose battery may be damaged in a crash the official advice is 50 feet
--   from buildings and other cars on all sides, or a barrier of earth, steel, concrete or solid masonry around it (NTSB
--   SR-20/01): a question for Chase about the depot's layout. It changes nothing for faults that have no part in the
--   battery or the drive: those take an empty bay first and otherwise charge first (0891).
--
-- §4 OFF. With this switch or that of 0872 at 0 the first step looks for a mark that is left over, takes it off, and
--   returns. No car carries the mark, so ottoq_vehicle_fault_open answers as before, and so do all its readers. The draft
--   rule is not asked.
--
-- §5 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the bodies are those this file was
--   written against, and the three new functions and the column do not exist. P2 once. V2 each old text stands once, and
--   each function is stored as edited. V1 each function without its edits is the one from before. V3 on a finished run,
--   rolled back: a car at the gate with 30% battery, the coolant code open and both service bays taken goes to a charging
--   post with the switch at 0, and with it at 1 to a parking stall and into the line for the bay; so does a car whose own
--   record holds P0AA6, and its repair takes the mark off for good; the rule, once active, refuses the post also after
--   the mark is taken off by hand; the mark goes when somebody turns the switch of 0872 off, and the next run starts with
--   none; one that stands in a parking stall, still reads "at the gate" and finds one bay empty goes to a charging post
--   with the switch at 0, and with it at 1 it reads as parked, keeps its minute and takes that bay; a parked one gives
--   its promised post back and is planned with the repair first; its charge is refused, by the gate for commands and by
--   the rule once that is active; when the repair is done the mark is gone, nobody sends the car back for a second one,
--   and it goes to a post; and a code about the steering sets no mark and moves no car.
--
-- §6 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0895_pre'; UPDATE public.vehicles SET config =
--   config - 'repair_before_charge' WHERE config ? 'repair_before_charge'; DELETE FROM public.ottoq_rules WHERE rule_code
--   = 'HW.007.repair_before_charge' (set it to archived instead when it has been asked, its evaluations name it); ALTER
--   TABLE public.ottoq_dtc_response DROP COLUMN no_charge_before_repair; DROP FUNCTION
--   public.ottoq_faults_before_charge(uuid,uuid,uuid), public.ottoq_mark_repair_before_charge(uuid,uuid),
--   public.ottoq_eval_hw_007_repair_before_charge(text,uuid,jsonb,jsonb); DELETE FROM public.ottoq_policy_params WHERE
--   param_key IN ('repair_before_charge'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('repair_before_charge'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0895_%'.
--
-- APPLIED 2027-01-02 at 05:55:00 UTC (11:55 PM CT on 2027-01-01), ledger 20270102055500, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 fdccc225c2a4b721a69865e72f7ff1fbfaafe27b10dc87845221439ae23ec30f,
--   55040 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0895 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0895 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regclass('public.ottoq_open_codes') IS NULL THEN RAISE EXCEPTION '0895 P1: public.ottoq_open_codes does not exist: apply 0872 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_codes_done(uuid,uuid,text,timestamptz)'))
     IS DISTINCT FROM '35e372c77a2f352e08011dd8bf449ea6' THEN
    RAISE EXCEPTION '0895 P1: public.ottoq_codes_done(uuid,uuid,text,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_vehicle_fault_open(jsonb)'))
     IS DISTINCT FROM 'ca078b301f00f91e4bb8691dd4a37a67' THEN
    RAISE EXCEPTION '0895 P1: public.ottoq_vehicle_fault_open(jsonb) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'a4194f34b218a09a46cfd03760e21a70' THEN
    RAISE EXCEPTION '0895 P1: ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_route_faulted_cars_to_repair(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'c35dd18bb69226bfdcacb800e2a86305' THEN
    RAISE EXCEPTION '0895 P1: ottoq.ottoq_route_faulted_cars_to_repair(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)'))
     IS DISTINCT FROM '49658b4cf27693e8f5287d3b7d711da5' THEN
    RAISE EXCEPTION '0895 P1: twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM 'fff3e62a5f8ffe81aba0d37788794715' THEN
    RAISE EXCEPTION '0895 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_faults_before_charge(uuid,uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_mark_repair_before_charge(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_eval_hw_007_repair_before_charge(text,uuid,jsonb,jsonb)') IS NOT NULL THEN
    RAISE EXCEPTION '0895 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0895_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('repair_before_charge')) THEN
    RAISE EXCEPTION '0895 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0895_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_codes_done(uuid,uuid,text,timestamptz)',
                    'public.ottoq_vehicle_fault_open(jsonb)',
                    'ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)',
                    'ottoq.ottoq_route_faulted_cars_to_repair(uuid,uuid,timestamptz)',
                    'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
                    'public.ottoq_decide_tick(uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('repair_before_charge', '0895 (proposed, CLAUDE.md rule 9): at 1 a car with an open code that ottoq_dtc_response marks no_charge_before_repair (battery, coolant, inverter) is repaired in the service bay before it charges, as a car that broke down is. Acts only where no_car_works_with_an_open_fault is 1. Set the rule HW.007.repair_before_charge to active with it. At 0 it charges first when both bays are taken, as before.', 0, 0, 1, 'ottoq_mark_repair_before_charge, ottoq_eval_hw_007_repair_before_charge, ottoq_codes_done, ottoq_vehicle_fault_open, ottoq_decide_tick', false);

-- ── which codes forbid a charge before the repair ──
ALTER TABLE public.ottoq_dtc_response ADD COLUMN no_charge_before_repair boolean NOT NULL DEFAULT false,
  ADD CONSTRAINT ottoq_dtc_response_only_a_repair_goes_before_the_charge CHECK (NOT no_charge_before_repair OR (is_fault AND service = 'fault_repair'));
COMMENT ON COLUMN public.ottoq_dtc_response.no_charge_before_repair IS
  '0895 (proposed): true when a car with this code is not charged before the service bay has cleared it. Read only while repair_before_charge is 1.';
UPDATE public.ottoq_dtc_response SET no_charge_before_repair = true, updated_at = now() WHERE dtc_code IN ('AV-SN010', 'AV-PT001', 'AV-PT010');
DO $three$ BEGIN
  IF (SELECT count(*) FROM public.ottoq_dtc_response WHERE no_charge_before_repair) <> 3 THEN RAISE EXCEPTION '0895: the three battery and power codes are not in ottoq_dtc_response'; END IF;
END $three$;

-- ── which open faults of a car go before its charge: one place for the mark and for the register's rule, from the same three sources as public.ottoq_open_faults (0872).
--    Only faults that a repair closes, so no car is repaired for ever ──
CREATE FUNCTION public.ottoq_faults_before_charge(p_sim_run_id uuid, p_depot_id uuid, p_vehicle_id uuid DEFAULT NULL) RETURNS TABLE (vehicle_id uuid, mark jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT x.car, jsonb_build_object('codes', jsonb_agg(x.code ORDER BY x.since, x.code), 'since', to_char(min(x.since) AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
    FROM (SELECT o.vehicle_id AS car, o.code, o.since      -- a code from the road
            FROM public.ottoq_open_codes o
           WHERE o.sim_run_id = p_sim_run_id AND o.closed_at IS NULL AND o.is_fault AND o.service = 'fault_repair'
          UNION ALL
          SELECT p.vehicle_id, c.code, NULL                -- a fault from before the run, or one that the car's maker reports
            FROM public.vehicle_need_profile p JOIN public.vehicles v ON v.id = p.vehicle_id AND v.home_depot_id = p_depot_id
           CROSS JOIN LATERAL unnest(CASE WHEN cardinality(p.open_fault_codes) > 0 THEN p.open_fault_codes WHEN p.worst_fault_severity < 99 THEN ARRAY['not listed'] END) AS c(code)
          UNION ALL
          SELECT w.vehicle_id, 'not listed', NULL          -- a fault that the ledger counts and nobody listed: the switch of 0872 went on in the middle of a run
            FROM public.ottoq_vehicle_wear w
           WHERE w.sim_run_id = p_sim_run_id AND w.open_dtc_count > 0
             AND NOT EXISTS (SELECT 1 FROM public.ottoq_open_codes o WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = w.vehicle_id AND o.closed_at IS NULL AND o.is_fault)) x
    LEFT JOIN public.ottoq_dtc_response r ON r.dtc_code = x.code
   WHERE COALESCE(r.no_charge_before_repair, true)         -- a code that nobody has sorted counts as one of them until somebody has
     AND (p_vehicle_id IS NULL OR x.car = p_vehicle_id)
   GROUP BY x.car
$fn$;
COMMENT ON FUNCTION public.ottoq_faults_before_charge(uuid, uuid, uuid) IS
  '0895: the cars of a depot (or the one named) with an open fault that is repaired before the car charges, and what it is: a code that ottoq_dtc_response marks no_charge_before_repair, or one that nobody has sorted or named. From the road (ottoq_open_codes), from the car''s own record (vehicle_need_profile), and from the ledger''s count when nobody listed the fault.';

-- ── the mark on the cars with such a fault open. Self-correcting: also a mark from an earlier run, or from before one of the two switches went off, is taken away here ──
CREATE FUNCTION public.ottoq_mark_repair_before_charge(p_sim_run_id uuid, p_depot_id uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE
  v_on boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'repair_before_charge', 0), 0) >= 1 AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1;
  v_n integer;
BEGIN
  IF NOT v_on AND NOT EXISTS (SELECT 1 FROM public.vehicles v WHERE v.home_depot_id = p_depot_id AND v.config ? 'repair_before_charge') THEN RETURN 0; END IF;
  UPDATE public.vehicles v
     SET config = CASE WHEN n.mark IS NULL THEN v.config - 'repair_before_charge' ELSE COALESCE(v.config, '{}'::jsonb) || jsonb_build_object('repair_before_charge', n.mark) END
    FROM public.vehicles c LEFT JOIN public.ottoq_faults_before_charge(p_sim_run_id, p_depot_id) n ON v_on AND n.vehicle_id = c.id
   WHERE c.id = v.id AND c.home_depot_id = p_depot_id AND c.category = 'autonomous' AND (c.config->'repair_before_charge') IS DISTINCT FROM n.mark;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  -- a marked car that was given a parking stall and still reads "at the gate": the charging line passes it over, the way in at the gate is for cars without a stall, and the service step reads the parked cars.
  -- So it counts as parked. It keeps the minute it was parked: the microsecond stops trg_vehicle_state_change from stamping the run's clock on it
  IF v_on THEN
    UPDATE public.vehicles v SET current_state = 'staged_awaiting_service', last_state_change = v.last_state_change + interval '1 microsecond'
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND v.current_state = 'arrived_at_gate' AND jsonb_typeof(v.config->'repair_before_charge') = 'object'
       AND EXISTS (SELECT 1 FROM public.stalls s WHERE s.id = v.current_stall_id AND s.stall_type::text = 'staging');
  END IF;
  RETURN v_n;
END $fn$;
COMMENT ON FUNCTION public.ottoq_mark_repair_before_charge(uuid, uuid) IS
  '0895: puts the mark config.repair_before_charge on every car of the depot with an open fault that is repaired before the car charges (ottoq_faults_before_charge), and takes it off when none is open. A marked car that stands in a parking stall and still reads "at the gate" is marked as parked, so that the service step sees it. Called at the start of each decision tick. While repair_before_charge or no_car_works_with_an_open_fault is 0 it only takes off marks that are left over.';

-- ── the same rule for the register that the shield asks ──
CREATE FUNCTION public.ottoq_eval_hw_007_repair_before_charge(p_entity_type text, p_entity_id uuid, p_context jsonb, p_parameters jsonb) RETURNS public.ottoq_rule_result
LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE v_stall uuid; v_kind text; v_car uuid; v_config jsonb; v_depot uuid; v_run uuid; v_on boolean; v_mark jsonb;
BEGIN
  v_stall := COALESCE(NULLIF(p_context->>'stall_id', '')::uuid, CASE WHEN p_entity_type = 'stall' THEN p_entity_id END);
  SELECT s.stall_type::text, s.current_vehicle_id INTO v_kind, v_car FROM public.stalls s WHERE s.id = v_stall;
  IF v_kind IS NULL OR v_kind NOT IN ('dcfc', 'l2') THEN
    RETURN ROW(true, 'no charging post in this step', NULL, '{}'::jsonb, NULL)::public.ottoq_rule_result;
  END IF;
  v_car := COALESCE(NULLIF(p_context->>'vehicle_id', '')::uuid, CASE WHEN p_entity_type = 'vehicle' THEN p_entity_id END, v_car);
  SELECT v.config, v.home_depot_id INTO v_config, v_depot FROM public.vehicles v WHERE v.id = v_car;
  IF jsonb_typeof(v_config->'exception') = 'object' THEN
    RETURN ROW(false, 'the car broke down: it is repaired before it charges', 'safety_critical',
               jsonb_strip_nulls(jsonb_build_object('vehicle_id', v_car, 'broke_down', v_config#>'{exception,fault_class}')), 'send_it_to_the_service_bay')::public.ottoq_rule_result;
  END IF;
  -- the faults themselves are read and not the mark: the second lock holds also when the mark could not be set
  SELECT r.sim_run_id INTO v_run FROM public.ottoq_sim_runs r WHERE r.status = 'running' AND r.depot_id = v_depot ORDER BY r.started_at DESC LIMIT 1;
  -- the switches as that run reads them. ottoq_policy_get finds a depot only through a run: without a live one the depot's own row is read here, and then the global one
  SELECT bool_and(COALESCE(CASE WHEN v_run IS NOT NULL THEN public.ottoq_policy_get(v_run, k.dial, 0)
                                ELSE (SELECT p.param_value FROM public.ottoq_policy_params p WHERE p.param_key = k.dial
                                         AND ((p.scope_type = 'depot' AND p.scope_id = v_depot) OR (p.scope_type = 'global' AND p.scope_id = '00000000-0000-0000-0000-000000000000'::uuid))
                                       ORDER BY (p.scope_type = 'depot') DESC LIMIT 1) END, 0) >= 1)
    INTO v_on FROM unnest(ARRAY['repair_before_charge', 'no_car_works_with_an_open_fault']) AS k(dial);
  IF v_on THEN
    SELECT n.mark INTO v_mark FROM public.ottoq_faults_before_charge(v_run, v_depot, v_car) n;
    IF v_mark IS NOT NULL THEN
      RETURN ROW(false, 'the car has an open fault that is repaired before it charges', 'safety_critical', jsonb_build_object('vehicle_id', v_car, 'codes', v_mark->'codes'), 'send_it_to_the_service_bay')::public.ottoq_rule_result;
    END IF;
  END IF;
  RETURN ROW(true, 'no fault that is repaired before the charge', NULL, '{}'::jsonb, NULL)::public.ottoq_rule_result;
END $fn$;
COMMENT ON FUNCTION public.ottoq_eval_hw_007_repair_before_charge(text, uuid, jsonb, jsonb) IS
  '0895: the evaluator of HW.007.repair_before_charge. False when the car that would take a charging post, or stands on it, broke down and is not repaired, or, while repair_before_charge and no_car_works_with_an_open_fault are 1, has an open fault that is repaired before it charges (ottoq_faults_before_charge).';
REVOKE ALL ON FUNCTION public.ottoq_faults_before_charge(uuid, uuid, uuid), public.ottoq_mark_repair_before_charge(uuid, uuid), public.ottoq_eval_hw_007_repair_before_charge(text, uuid, jsonb, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_faults_before_charge(uuid, uuid, uuid), public.ottoq_mark_repair_before_charge(uuid, uuid), public.ottoq_eval_hw_007_repair_before_charge(text, uuid, jsonb, jsonb) TO service_role;
INSERT INTO public.ottoq_rules (rule_code, version, category, title, description, rationale, severity, enforcement, scope, evaluator_function, default_parameters, applies_to_actions, applies_to_entities,
                                introduced_in, external_references, override_allowed, status) VALUES
  ('HW.007.repair_before_charge', 1, 'hardware_safety', 'A battery or power fault is repaired before the car charges',
   'No charging post is chosen for, and no power begins for, a car with an open fault that has to be repaired before it charges: one that broke down (0555), or one with a code that ottoq_dtc_response marks no_charge_before_repair or does not know (0895).',
   'A fast charge puts heat and stress on a battery. While its sensor, its cooling or its power electronics report a fault, nobody knows that it takes them safely.',
   'safety_critical', 'block', 'system', 'ottoq_eval_hw_007_repair_before_charge', '{}'::jsonb, ARRAY['stall_assignment', 'charge_session_start'], ARRAY['vehicle', 'stall'], '0895',
   '{"proposed_by": "OTTOYARD build track, 2026-12-31", "confirmed_by": null, "read": ["NHTSA 24V-183", "NHTSA 26V-067", "NTSB SR-20/01"]}'::jsonb, false, 'draft');

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0895_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0895_patch VALUES
(1, 'public.ottoq_codes_done(uuid,uuid,text,timestamptz)',
$o$BEGIN
  IF p_sim_run_id IS NULL OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN 0; END IF;
$o$,
$n$BEGIN
  -- 0895: a repair closes every fault that goes before the charge, so with it the car's mark goes, in this step and whatever the switches say: the routing of broken-down cars comes before the
  -- next tick's marks and would send the car back for a second repair
  IF p_service = 'fault_repair' THEN
    UPDATE public.vehicles v SET config = v.config - 'repair_before_charge' WHERE v.id = p_vehicle_id AND v.config ? 'repair_before_charge';
  END IF;
  IF p_sim_run_id IS NULL OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN 0; END IF;
$n$),
(2, 'public.ottoq_vehicle_fault_open(jsonb)',
$o$  SELECT COALESCE(jsonb_typeof(p_config->'exception') = 'object', false)
$o$,
$n$  -- 0895: and while it carries the mark of an open battery or power code (public.ottoq_mark_repair_before_charge). Nothing sets that mark while the switch repair_before_charge is 0.
  SELECT COALESCE(jsonb_typeof(p_config->'exception') = 'object', false) OR COALESCE(jsonb_typeof(p_config->'repair_before_charge') = 'object', false)
$n$),
(3, 'ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)',
$o$  v_exc := v_cfg->'exception';
$o$,
$n$  -- 0895: a car that did not break down but has an open battery or power code: the codes stand for the fault
  v_exc := CASE WHEN jsonb_typeof(v_cfg->'exception') = 'object' THEN v_cfg->'exception'
                ELSE jsonb_build_object('fault_class', (SELECT string_agg(c, ', ') FROM jsonb_array_elements_text(v_cfg#>'{repair_before_charge,codes}') c), 'severity', 'battery or power',
                                        'flagged_at', v_cfg#>>'{repair_before_charge,since}') END;
$n$),
(4, 'ottoq.ottoq_route_faulted_cars_to_repair(uuid,uuid,timestamptz)',
$o$         SET config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || jsonb_build_object('exception', (config->'exception')
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock))
$o$,
$n$         SET config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || CASE WHEN jsonb_typeof(config->'exception') = 'object' THEN jsonb_build_object('exception', (config->'exception')   -- 0895: a car with only the mark did not break down
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock)) ELSE '{}'::jsonb END
$n$),
(5, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$             THEN jsonb_set(COALESCE(v.config,'{}'::jsonb) - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'draining_item',
$o$,
$n$             THEN jsonb_set(COALESCE(v.config,'{}'::jsonb) - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'repair_before_charge' - 'draining_item',   -- 0895: no mark of an earlier run
$n$),
(6, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$           ELSE COALESCE(v.config,'{}'::jsonb) - 'svc_step' - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'draining_item'
$o$,
$n$           ELSE COALESCE(v.config,'{}'::jsonb) - 'svc_step' - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'repair_before_charge' - 'draining_item'
$n$),
(7, 'public.ottoq_decide_tick(uuid)',
$o$  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
$o$,
$n$  -- 0895: the mark on the cars that are repaired before they charge, right for this tick (nothing to do while repair_before_charge is 0). Never the tick's failure
  BEGIN
    PERFORM public.ottoq_mark_repair_before_charge(p_sim_run_id, v_depot);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING '0895 marks of cars that are repaired before they charge: % %', SQLSTATE, SQLERRM;
  END;

  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
$n$),
(8, 'public.ottoq_decide_tick(uuid)',
$o$                      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done'))
       -- 0493 (G210): nothing else sent this car to a stall this tick.$o$,
$n$                      AND (NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done')
                           OR jsonb_typeof(v.config->'repair_before_charge') = 'object'))   -- 0895: its charge comes after its repair, so it takes this way in
       -- 0493 (G210): nothing else sent this car to a stall this tick.$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0895_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0895 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0895 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0895_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0895_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0895_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0895 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0895_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text[] := ARRAY['repair_before_charge', 'no_car_works_with_an_open_fault', 'proposer_seat', 'service_bay_before_charge', 'service_bay_stay_by_work'];
  v_run uuid; v_depot uuid; v_clock timestamptz; v_car uuid; v_post uuid; v_place uuid; v_kind text; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb; v_visit uuid; v_code text; v_ctx jsonb; v_again boolean;
  c_work constant jsonb := '[{"svc": "charge", "est_min": 40, "must_do": true, "status": "pending", "target_soc": 100}, {"svc": "fault_repair", "est_min": 76, "must_do": true, "status": "pending", "concurrency": "bay", "requires_bay": "service_bay"}]';
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0895_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  SELECT y.id INTO v_car FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.is_active AND y.current_stall_id IS NULL
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) AND NOT public.ottoq_wheel_set_waits(y.id) AND NOT public.ottoq_tire_job_owed(y.id, v_clock)
     AND NOT public.ottoq_vehicle_fault_open(y.config) AND EXISTS (SELECT 1 FROM public.vehicle_need_profile p WHERE p.vehicle_id = y.id) ORDER BY y.id LIMIT 1;
  SELECT s.id INTO v_post FROM public.stalls s JOIN public.ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
   WHERE s.depot_id = v_depot AND s.stall_type::text = 'dcfc' AND s.status::text IN ('available', 'reserved') AND s.current_vehicle_id IS NULL AND public.ottoq_port_side_fits_stall(v_run, v_car, s.id) ORDER BY (c.station_state = 'Available') DESC, s.stall_code LIMIT 1;
  SELECT s.id INTO v_place FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'staging' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL AND s.reserved_by IS NULL ORDER BY s.stall_code LIMIT 1;
  IF v_car IS NULL OR v_post IS NULL OR v_place IS NULL THEN INSERT INTO _0895_selftest VALUES ('{"ran": false, "why": "the newest finished run has not a car out, a charging post and a parking stall without a car"}'); RETURN; END IF;
  SELECT m.visit_id INTO v_visit FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1;
  -- gate: a car at the gate, coolant too hot. before_the_run: the same, but the fault stands in the car's own record, where the twin's start puts it (P0AA6: lost insulation in the high-voltage battery).
  -- parked: the same car parked, with a post promised to it. parked_from_the_gate: the same car in its parking stall, but it still reads "at the gate", and one service bay is empty. steering: a car like that one with a code that has no part in the battery: it is none of this file's business
  FOREACH v_kind IN ARRAY ARRAY['gate', 'before_the_run', 'parked', 'parked_from_the_gate', 'steering'] LOOP
    FOR v_on IN 0..1 LOOP
      BEGIN
        v_code := CASE v_kind WHEN 'steering' THEN 'AV-H0001' ELSE 'AV-PT001' END;
        DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = ANY (k);
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'repair_before_charge', v_on, '0895 self-test'), ('run', v_run, 'no_car_works_with_an_open_fault', 1, '0895 self-test');
        UPDATE public.ottoq_sim_runs SET status = 'running', ended_at = NULL WHERE sim_run_id = v_run;
        UPDATE public.ottoq_ocpp_chargers c SET station_state = 'Available', last_heartbeat_at = v_clock FROM public.stalls s WHERE s.id = v_post AND c.charger_id = s.ocpp_charger_id;
        -- nobody else asks for a place, and both service bays are out of use
        UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
        UPDATE public.vehicles SET current_state = 'staged_for_departure' WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text IN ('staged_awaiting_service', 'arrived_at_gate');
        UPDATE public.stalls SET status = 'maintenance' WHERE depot_id = v_depot AND stall_type::text = 'service_bay';
        IF v_kind = 'parked_from_the_gate' THEN
          UPDATE public.vehicles SET current_state = 'staged_for_departure', current_stall_id = NULL WHERE home_depot_id = v_depot AND current_state::text = 'in_service_bay';
          UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) FROM public.stalls s WHERE s.id = b.stall_id AND s.depot_id = v_depot AND s.stall_type::text = 'service_bay' AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
          UPDATE public.stalls SET status = 'available', current_vehicle_id = NULL, reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
           WHERE id = (SELECT s.id FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_type::text = 'service_bay' ORDER BY s.stall_code LIMIT 1);
        END IF;
        UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) WHERE (b.stall_id = v_post OR b.vehicle_id = v_car) AND b.sim_run_id = v_run AND b.state IN ('held', 'active');
        -- the car owes nothing but what this test gives it, whatever the last demo left on its card
        UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run AND vehicle_id = v_car;
        DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = v_car;
        UPDATE public.vehicle_need_profile SET brake_wear_pct = 0, exterior_soil_level = 0, cabin_condition = 'clean', last_wash_at = v_clock, last_deep_clean_at = v_clock, last_calibration_at = v_clock, software_version = sw_target_version, item_retrieval_pending = false, rider_flag_pending = false, km_at_last_pm = odometer_km, last_tire_rotation_at = v_clock, open_fault_codes = CASE v_kind WHEN 'before_the_run' THEN ARRAY['P0AA6'] ELSE '{}'::text[] END,
               worst_fault_severity = CASE v_kind WHEN 'before_the_run' THEN 1 ELSE 99 END WHERE vehicle_id = v_car;
        UPDATE public.ottoq_itinerary_legs SET status = 'skipped' WHERE sim_run_id = v_run AND vehicle_id = v_car AND status IN ('planned', 'active');
        UPDATE public.ottoq_vehicle_itineraries SET status = 'completed' WHERE sim_run_id = v_run AND vehicle_id = v_car AND status = 'active';
        UPDATE public.ottoq_visit_needs SET status = 'in_progress', atoms = c_work WHERE visit_id = v_visit;
        INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
        SELECT v_run, v_car, v_code, v_clock - interval '30 minutes', true, 1, 'fault_repair' WHERE v_kind <> 'before_the_run';
        UPDATE public.vehicles SET current_state = CASE WHEN v_kind IN ('gate', 'before_the_run', 'parked_from_the_gate', 'steering') THEN 'arrived_at_gate' ELSE 'staged_awaiting_service' END::vehicle_state, current_stall_id = CASE WHEN v_kind IN ('gate', 'before_the_run') THEN NULL ELSE v_place END, current_soc = 30,
               last_state_change = v_clock - interval '2 minutes', config = (config - 'exception' - 'bay_need' - 'service_done' - 'repair_before_charge') || '{"svc_step": "need_charge"}' WHERE id = v_car;
        UPDATE public.vehicles SET last_state_change = v_clock - interval '2 minutes' WHERE id = v_car;   -- a trigger stamps the real time when the state changes
        IF v_kind NOT IN ('gate', 'before_the_run') THEN
          UPDATE public.stalls SET current_vehicle_id = v_car, status = 'occupied' WHERE id = v_place;
          UPDATE public.stalls SET reserved_by = v_car, reserved_at = v_clock, reservation_expires_at = v_clock + interval '20 minutes' WHERE id = v_post;
          INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, during, state, purpose, booked_at_sim, why)
          VALUES (v_run, v_post, v_car, tstzrange(v_clock + interval '1 second', v_clock + interval '40 minutes', '[)'), 'held', 'charge_dcfc', v_clock, '0895 self-test');
        END IF;
        PERFORM public.ottoq_decide_tick(v_run);
        PERFORM ottoq.ottoq_route_faulted_cars_to_repair(v_run, v_depot, v_clock);
        SELECT jsonb_build_object('goes_to', (SELECT s.stall_type FROM public.ottoq_vehicle_commands c JOIN public.stalls s ON s.id = (c.payload->>'stall_id')::uuid
                                                WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock ORDER BY c.command_id DESC LIMIT 1),
                                  'marked_for', y.config#>'{repair_before_charge,codes}', 'broke_down', y.config ? 'exception',
                                  'its_charge', COALESCE((SELECT x->>'code' FROM ottoq.ottoq_validate_assignment(v_car, v_post, 'begin_charge', v_clock, v_run) x), 'accepted')) INTO v FROM public.vehicles y WHERE y.id = v_car;
        IF v_kind IN ('gate', 'before_the_run') THEN
          v := v || jsonb_build_object('its_next_step', (SELECT c.payload->>'svc_step' FROM public.ottoq_vehicle_commands c WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock ORDER BY c.command_id DESC LIMIT 1));
          IF v_on = 1 THEN
            -- the second lock reads the faults, so it holds without the mark
            UPDATE public.vehicles SET config = config - 'repair_before_charge' WHERE id = v_car;
            UPDATE public.ottoq_rules SET status = 'active' WHERE rule_code = 'HW.007.repair_before_charge';
            v := v || jsonb_build_object('the_rule_without_the_mark', (SELECT CASE WHEN p.would_block THEN 'no' ELSE 'yes' END FROM public.ottoq_shield_probe('stall_assignment', 'vehicle', v_car,
                         jsonb_build_object('stall_id', v_post, 'now_ts', v_clock, 'depot_id', v_depot), NULL, v_depot) p WHERE p.rule_code = 'HW.007.repair_before_charge'));
            PERFORM public.ottoq_mark_repair_before_charge(v_run, v_depot);
            v := v || (SELECT jsonb_build_object('marked_again', y.config ? 'repair_before_charge') FROM public.vehicles y WHERE y.id = v_car);
            IF v_kind = 'gate' THEN     -- somebody turns the switch of 0872 off in the middle of the run
              UPDATE public.ottoq_policy_params SET param_value = 0 WHERE scope_type = 'run' AND scope_id = v_run AND param_key = 'no_car_works_with_an_open_fault';
              PERFORM public.ottoq_mark_repair_before_charge(v_run, v_depot);
              v := v || (SELECT jsonb_build_object('marked_without_0872', y.config ? 'repair_before_charge') FROM public.vehicles y WHERE y.id = v_car);
              -- a run that ended with marked cars, and the start of the next one
              UPDATE public.vehicles SET config = COALESCE(config, '{}'::jsonb) || '{"repair_before_charge": {"codes": ["AV-PT001"]}}' WHERE home_depot_id = v_depot AND category = 'autonomous';
              PERFORM twin.ottoq_sim_seed_fleet(v_depot, 1, 6, v_clock);
              v := v || jsonb_build_object('marked_in_the_next_run', (SELECT count(*) FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.config ? 'repair_before_charge'));
            ELSE                        -- the repair clears the car's own record, and nobody marks the car again
              PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'fault_repair', v_clock);
              PERFORM public.ottoq_mark_repair_before_charge(v_run, v_depot);
              v := v || (SELECT jsonb_build_object('marked_after_the_repair', y.config ? 'repair_before_charge') FROM public.vehicles y WHERE y.id = v_car);
            END IF;
          END IF;
        ELSIF v_kind IN ('parked_from_the_gate', 'steering') THEN
          v := v || (SELECT jsonb_build_object('reads', y.current_state, 'its_minute_is_kept', abs(EXTRACT(EPOCH FROM (v_clock - interval '2 minutes' - y.last_state_change))) < 1) FROM public.vehicles y WHERE y.id = v_car);
        ELSIF v_kind = 'parked' THEN
          v := v || jsonb_build_object('the_promised_post', (SELECT COALESCE(b.release_reason, b.state) FROM public.ottoq_stall_bookings b WHERE b.sim_run_id = v_run AND b.why = '0895 self-test'),
                 'step', (SELECT y.config->>'svc_step' FROM public.vehicles y WHERE y.id = v_car),
                 'first_in_its_plan', (SELECT l.leg_type FROM public.ottoq_itinerary_legs l JOIN public.ottoq_vehicle_itineraries i ON i.itinerary_id = l.itinerary_id
                                        WHERE i.vehicle_id = v_car AND i.sim_run_id = v_run AND i.status = 'active' AND l.status IN ('planned', 'active') AND l.leg_type <> 'stage' ORDER BY l.seq LIMIT 1));
          -- the rule, once a person has made it active
          UPDATE public.ottoq_rules SET status = 'active' WHERE rule_code = 'HW.007.repair_before_charge';
          v_ctx := jsonb_build_object('stall_id', v_post, 'now_ts', v_clock, 'depot_id', v_depot);
          v := v || jsonb_build_object('the_rule_says', (SELECT CASE WHEN p.would_block THEN 'no' ELSE 'yes' END FROM public.ottoq_shield_probe('stall_assignment', 'vehicle', v_car, v_ctx, NULL, v_depot) p WHERE p.rule_code = 'HW.007.repair_before_charge'));
          UPDATE public.stalls SET current_vehicle_id = v_car WHERE id = v_post;
          v := v || jsonb_build_object('and_when_power_begins', (SELECT CASE WHEN p.would_block THEN 'no' ELSE 'yes' END FROM public.ottoq_shield_probe('charge_session_start', 'stall', v_post, v_ctx, NULL, v_depot) p WHERE p.rule_code = 'HW.007.repair_before_charge'));
          UPDATE public.stalls SET current_vehicle_id = NULL WHERE id = v_post;
          IF v_on = 1 THEN   -- the repair is done; then the steps of the next minute in their order: the routing of broken-down cars, and the decision tick
            PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'fault_repair', v_clock);
            UPDATE public.ottoq_visit_needs SET atoms = jsonb_set(c_work, '{1,status}', '"done"') WHERE visit_id = v_visit;
            UPDATE public.vehicles SET config = config || '{"svc_step": "need_charge"}' WHERE id = v_car;
            UPDATE public.ottoq_itinerary_legs SET status = 'skipped' WHERE sim_run_id = v_run AND vehicle_id = v_car AND status IN ('planned', 'active');
            UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = GREATEST(v_clock, booked_at_sim) WHERE vehicle_id = v_car AND sim_run_id = v_run AND state IN ('held', 'active') AND stall_id <> v_place;
            PERFORM ottoq.ottoq_route_faulted_cars_to_repair(v_run, v_depot, v_clock);
            v_again := EXISTS (SELECT 1 FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a WHERE n.visit_id = v_visit AND a->>'svc' = 'fault_repair' AND a->>'status' <> 'done');
            PERFORM public.ottoq_decide_tick(v_run);
            v := v || (SELECT jsonb_build_object('repaired', jsonb_build_object('marked', y.config ? 'repair_before_charge', 'sent_back', v_again, 'goes_to', (SELECT s.stall_type FROM public.ottoq_vehicle_commands c JOIN public.stalls s ON s.id = (c.payload->>'stall_id')::uuid
                         WHERE c.vehicle_id = v_car AND c.sim_run_id = v_run AND c.issued_at = v_clock ORDER BY c.command_id DESC LIMIT 1))) FROM public.vehicles y WHERE y.id = v_car);
          END IF;
        END IF;
        RAISE EXCEPTION USING ERRCODE = 'P0895', MESSAGE = v::text;
      EXCEPTION WHEN SQLSTATE 'P0895' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on_' ELSE 'off_' END || v_kind, SQLERRM::jsonb);
      END;
    END LOOP;
  END LOOP;
  IF v_res#>'{on_gate,marked_for}' IS DISTINCT FROM '["AV-PT001"]'::jsonb OR v_res#>>'{on_gate,the_rule_without_the_mark}' IS DISTINCT FROM 'no' OR v_res#>'{on_gate,marked_again}' IS DISTINCT FROM 'true'::jsonb
     OR v_res#>'{on_gate,marked_without_0872}' IS DISTINCT FROM 'false'::jsonb OR v_res#>'{on_gate,marked_in_the_next_run}' IS DISTINCT FROM '0'::jsonb
     OR v_res#>>'{off_before_the_run,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>'{off_before_the_run,marked_for}' IS DISTINCT FROM 'null'::jsonb
     OR v_res#>>'{on_before_the_run,goes_to}' IS DISTINCT FROM 'staging' OR v_res#>>'{on_before_the_run,its_next_step}' IS DISTINCT FROM 'need_service' OR v_res#>'{on_before_the_run,marked_for}' IS DISTINCT FROM '["P0AA6"]'::jsonb
     OR v_res#>>'{on_before_the_run,its_charge}' IS DISTINCT FROM 'vehicle_fault_open' OR v_res#>>'{on_before_the_run,the_rule_without_the_mark}' IS DISTINCT FROM 'no'
     OR v_res#>'{on_before_the_run,marked_again}' IS DISTINCT FROM 'true'::jsonb OR v_res#>'{on_before_the_run,marked_after_the_repair}' IS DISTINCT FROM 'false'::jsonb
     OR v_res#>>'{off_gate,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>>'{off_gate,its_charge}' = 'vehicle_fault_open' OR v_res#>'{off_gate,marked_for}' IS DISTINCT FROM 'null'::jsonb
     OR v_res#>>'{on_gate,goes_to}' IS DISTINCT FROM 'staging' OR v_res#>>'{on_gate,its_next_step}' IS DISTINCT FROM 'need_service' OR v_res#>>'{on_gate,its_charge}' IS DISTINCT FROM 'vehicle_fault_open'
     OR v_res#>>'{off_parked,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>>'{off_parked,the_rule_says}' IS DISTINCT FROM 'yes' OR v_res#>>'{off_parked,and_when_power_begins}' IS DISTINCT FROM 'yes'
     OR v_res#>>'{on_parked,goes_to}' = 'dcfc' OR v_res#>>'{on_parked,the_promised_post}' IS DISTINCT FROM 'vehicle_fault_open' OR v_res#>>'{on_parked,step}' IS DISTINCT FROM 'need_service' OR v_res#>>'{on_parked,first_in_its_plan}' IS DISTINCT FROM 'service'
     OR v_res#>>'{on_parked,the_rule_says}' IS DISTINCT FROM 'no' OR v_res#>>'{on_parked,and_when_power_begins}' IS DISTINCT FROM 'no' OR v_res#>'{on_parked,broke_down}' IS DISTINCT FROM 'false'::jsonb
     OR v_res#>'{on_parked,repaired}' IS DISTINCT FROM '{"marked": false, "sent_back": false, "goes_to": "dcfc"}'::jsonb
     OR v_res#>>'{off_parked_from_the_gate,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>>'{off_parked_from_the_gate,reads}' IS DISTINCT FROM 'arrived_at_gate'
     OR v_res#>>'{on_parked_from_the_gate,goes_to}' IS DISTINCT FROM 'service_bay' OR v_res#>>'{on_parked_from_the_gate,reads}' IS DISTINCT FROM 'staged_awaiting_service' OR v_res#>'{on_parked_from_the_gate,its_minute_is_kept}' IS DISTINCT FROM 'true'::jsonb
     OR v_res#>>'{on_steering,goes_to}' IS DISTINCT FROM 'dcfc' OR v_res#>'{on_steering,marked_for}' IS DISTINCT FROM 'null'::jsonb OR v_res#>>'{on_steering,reads}' IS DISTINCT FROM 'arrived_at_gate' THEN
    RAISE EXCEPTION '0895 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0895 self-test') OR EXISTS (SELECT 1 FROM public.ottoq_stall_bookings WHERE why = '0895 self-test') OR EXISTS (SELECT 1 FROM public.vehicles WHERE config ? 'repair_before_charge')
     OR (SELECT status FROM public.ottoq_rules WHERE rule_code = 'HW.007.repair_before_charge') <> 'draft' THEN RAISE EXCEPTION '0895 V3: the self-test left something behind'; END IF;
  INSERT INTO _0895_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0895_a_car_with_a_battery_or_power_fault_is_repaired_before_it_charges', false, false,
  '0895: a car with an open battery or power code is repaired before it charges, behind the switch repair_before_charge, which is 0, and as the draft rule HW.007.repair_before_charge, so nothing changes and no certification is needed. A proposal: who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0895_selftest LIMIT 1), 'no result'), now());
COMMIT;

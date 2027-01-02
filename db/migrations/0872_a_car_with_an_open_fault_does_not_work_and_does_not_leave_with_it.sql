-- migration-version: 20270102053611
-- migration-name:    0872_a_car_with_an_open_fault_does_not_work_and_does_not_leave_with_it
--
-- 0872  **No car works with an open fault, and none leaves the depot with one. The first fault calls its car home at
--       once, however small it is, the work that closes it goes on the visit, and the check at the door holds the car
--       until it is done. A plain message is not a fault. Behind a switch, which is off.**
--
-- WHY (CLAUDE.md rule 9, "NO CAR WORKS WITH AN OPEN FAULT, AND NONE LEAVES THE DEPOT WITH ONE"). Chase, 2026-12-30 (8:30
--   PM CT): "a vehicle with an [error code] should never stay out on the road and due to regulation and safety concerns
--   would need to be recalled and addressed immediately at the depot." Today's engine does otherwise, in five ways, each
--   read in the code this file changes:
--   (1) A small fault calls nobody. public.ottoq_recall_naive_threshold_v1 calls a car for a serious fault
--       (worst_open_dtc_rank 0 or 1) or for three codes (dtc_debt_threshold 3). With one or two small ones the car works
--       on, and it leaves the depot with them. On the lab's days that had this rule, 1,661 of 3,482 cars left with one or
--       two.
--   (2) A message counts like a fault. The ledger (public.ottoq_vehicle_wear.open_dtc_count) adds one for every telemetry
--       packet that carries a code, "heavy rain" and "an update is waiting" among them: 32 in 100 of the codes the twin
--       sends.
--   (3) The call brings the car home, and nothing is repaired. twin.ottoq_sim_observe_asset draws a repair at random and
--       does not read the ledger, so the visit of a car that came home for its fault carries no repair for it.
--   (4) Any repair, and any maintenance visit, sets the count to 0 and the rank to 99 for all codes at once, those that
--       it did not touch too.
--   (5) A fault the car had before the run calls nobody. It stands in public.vehicle_need_profile (open_fault_codes,
--       worst_fault_severity; about 1 car in 200 at a run's start, 0847), and the call home reads only the run's ledger.
--       At the door the severities 1 to 3 hold the car, 4 does not.
--   How that looks in one day: on a lab copy of today's engine (run 5d7ae604-358b-4531-804d-4a005b0c324c, 116 cars,
--     Friday 6 PM to Saturday 6 PM CT) four faults came up. Two cars were called after 190 and 193 minutes, both for a
--     low battery, and went out again with the code open. The other two were still at work with it at the end of the day,
--     71 and 103 minutes later. A car with a battery fault from before the run (P0AA6) was called at 8:05 PM, for its low
--     battery. The same day with Chase's rules on (this file, 0874, 0875, 0884, 0885 and the line of 0896; run
--     2fd0b888-5bba-4bef-8847-2e9d09f3f67d): each of the four was called after 1 minute and the fifth car at 6:01 PM,
--     three of the four were put right and out again the same day, the last one was in the depot when the day ended, and
--     none of the 403 departures carried a fault. It is one day of one seed.
--
-- §1 WHAT THIS DOES, with the switch no_car_works_with_an_open_fault at 1.
--   (a) public.ottoq_dtc_response says of each code whether it is a fault or a message, which work closes it, and how
--       long that takes. The sorting is OTTOYARD's proposal, not a car maker's (decided_by): the maker's own list
--       replaces it, row by row. A code without a row is a fault for the service bay. Of the 22 codes 17 are faults: 8
--       for a service bay, 2 blocked cameras for the sensor clean at the charging post, 2 software faults for a restart
--       with its self-check and log, 5 for a technician's look (a blocked door, a low tire). 5 are messages; one of them,
--       a waiting update, asks for the update on the next visit.
--   (b) public.ottoq_open_codes keeps the codes of each car by name, with the moment they came and the moment they were
--       closed. twin.ottoq_sim_codes_read writes them in the tick in which the car sends them, from the source the wear
--       counters read. The ledger's count and rank are then the faults that are open now (public.ottoq_codes_recount):
--       messages do not count.
--   (c) The call: any open fault, in the list or in the car's own profile, calls the car in the next tick, a minute later
--       in a run with one-minute ticks (the tick asks about the call before it reads the codes). fault_major: it needs a
--       service bay. fault_at_post: it does not. Urgent, rung 2 as today, no lead time, and nobody may put it off. A
--       fault of rank 0 is fault_safety_critical as today, and an empty battery still comes first.
--   (d) The work: the visit gets a repair when a fault needs a service bay (public.ottoq_codes_need_a_bay in the twin's
--       observer), and beside the charge the clean, the restart, the look or the update that the other codes ask for
--       (public.ottoq_code_work in the visit writer). Work of the same kind that is on the visit already becomes work the
--       car cannot leave without.
--   (e) The door: public.ottoq_card_work_owed names the work of every open code, and a repair for a fault in the car's
--       profile at any severity. So a fault that comes on the drive home, or in the yard, is put on the visit by the
--       departure recheck and holds the car. Today that check reads a car once a visit, when it begins to charge. With
--       the switch on it reads a car with an open fault as soon as it is through the gate, so that an empty service bay
--       can take it before the charge (0891) and a car that may not charge before its repair (0895) gets one. (The
--       recheck's event counts it under card_work_at_the_gate: any car read before its charge, also one that is parked in
--       the yard by then.) Without this a car whose fault came on its drive home charged first beside two empty bays and
--       was in the bay 106 minutes after the gate (run de6ce5cf-8a1a-45b2-8031-5d2d2ed1dc9f). A job of the same kind that
--       was finished before the code came does not answer it. Nor does the walkaround that the cameras of the arrival
--       arch do at night in 30 seconds (0851): a low tire or a blocked door asks for a technician, and a car that charges
--       by then is read on until the look is on its visit.
--   (f) The signature: a technician signs for the repair of a fault before the car leaves (0753,
--       repair_needs_its_green_light). The visit writer has always asked for it. The departure recheck and the repair of
--       a car that broke down in the yard (ottoq.ottoq_add_fault_repair, 0555) did not, so with a fault from the drive
--       home the car left unsigned: on a day with such faults 9 of 9 repairs (run d1e08554-c3c3-4f14-93f3-29d10a4311d0).
--       Now every repair of a fault in a service bay asks, whichever way it came onto the visit. The nine codes that are
--       put right at the charging post (two blocked cameras, two software faults, four low tires, a blocked door) close
--       with the clean, the restart or the technician's look itself, and nobody signs for them. And 0753 takes one
--       signature for a visit: a car that breaks down in the yard after its repair was signed, or while that question is
--       still open, is repaired again and nobody is asked a second time. That is as today, by the twin's rates it happens
--       about once in a year and a half with 116 cars, and it needs a file of its own.
--   (g) The close: public.ottoq_wear_mark_serviced closes the codes whose own work is done (public.ottoq_codes_done). An
--       exterior wash cleans the cameras too, as it does for the ledger's dirt. A maintenance visit is no repair and
--       closes none.
--
-- RULE 9: work is only added, none is skipped or put off, and no charge ends early. RULE 14: no order between cars
--   changes. RULE 13: no limit on what a person can ask for. RULE 15, service bays: at the twin's rate (0.0001 codes a
--   driving minute, about 0.05 a car and day) the codes send 0.016 cars a day to a service bay for each car of the fleet,
--   so 116 cars about 2 a day. That is at the rule's line of two or three. With every fault sent to a bay it would be 4 a
--   day, and the two bays of the standard depot would then carry about 260 cars; with this sorting they carry about 470
--   (lab, bays_alone.c). RULES 10 and 12: this file switches nothing on.
--
-- §2 OFF. With the switch at 0 each of the nine edited functions asks it, itself or through a helper that returns at
--   once: no row is written, no answer changes. Both new tables are read only behind the switch. Turn it on between runs,
--   not in the middle of one: codes that the ledger counted before are not in the list, and such a car goes to a service
--   bay once.
--
-- §3 WHAT THIS DOES NOT DO.
--   A collision is 0873. A car that has to be towed gets no visit in the twin, with or without this file.
--   In the twin a car whose main computer fails drives home by itself. A real one stops where that is safe and somebody
--     fetches it: that is the car maker's system, not OTTO-Q's.
--   ottoq.ottoq_observe_asset, the observer of a real depot, reads any open fault of the profile already and stays as it
--     is. A real depot has no list of open codes yet: a partner's messages go to the profile.
--   The needs card (public.ottoq_vehicle_needs_card) still shows a small fault as due soon, and
--     public.ottoq_bay_uptime_order_key reads only the profile's severity. While a service bay is free that does not
--     matter. With both taken a repair does not go first: that key puts a car with a repair behind the cars without one
--     until it has waited 90 minutes (Chase, 2026-10-17: a repair is fitted in around the planned cars), and
--     public.ottoq_service_priority_propose gives 80 points for the urgency tech_hold, which the visit writer sets for a
--     fault that it knows and which a visit keeps without when the repair is added at the depot. Whose turn it is then is
--     Chase's to say. public.ottoq_recall_interval_scheduled_v1 is retired and keeps its old rungs. dtc_debt_threshold
--     stays for the days with the switch at 0.
--   recall/RECALL.md, recall/recall_decision.py with its parity test, docs/DECISION_INVENTORY.md §5 and db/fn_current
--     follow when this file is applied.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the nine bodies are those this file was
--   written against, and nothing it creates exists. P2 once. V2 each old text stands once, and each function is stored as
--   edited. V1 each function without its edits is its snapshot. V3 a self-test on the newest finished run, rolled back:
--   one car with a blocked camera and a slow lidar. With the switch at 0 nobody is called for them and the door does not
--   ask for them. At 1 the call is fault_major, the door asks for both jobs, and the work for the visit names the sensor
--   clean (public.ottoq_code_work, which the visit writer asks). A maintenance visit closes neither. The repair closes
--   the lidar and leaves the camera (fault_at_post), the clean closes the camera, and then no fault calls the car. A low
--   tire stays open when the arch's cameras end their walkaround, the door still asks for the look, and a technician's
--   look closes it. A fault of severity 4 in the profile calls it (fault_major) and holds it. A car at the gate whose
--   visit knows only the charge gets the repair of an open fault, once and with the signature asked for, and with the
--   switch at 0 nothing. A car that charges with a low tire, after the cameras' walkaround, gets the technician's look. A
--   car that broke down in the yard gets its repair with the signature asked for, and at 0 as today. V3 writes the open
--   codes by hand: the twin's observer, the visit writer, the wear counters, and the technician's question with its
--   answer are not played here but on the whole days of the rehearsals (lab/research/p4_max_throughput/TO_PRODUCTION.md;
--   there 11 of 11 repairs were asked about in the minute they ended, and no car left before its answer).
--
-- §5 EVIDENCE (lab copies of this engine, simulation only, lab/research/p4_max_throughput, rules 11, where p4_codes.sql
--   has the same rule but for the read at the gate and the signature, which came after them: on the nine full days of
--   rules 12 one of 69 faults came on a drive home). 116 cars with 40 times the codes, 7 hours (run
--   ef230d94-0b46-4762-ba19-1f7ce8dab65a): 55 of 55 faults on the road called their car after 1 minute, and no car left
--   with one. 125 cars on a January Saturday, 36 hours (run 6bdcfd87-3e57-49c7-830f-70bb484a83db): 7 faults, all called
--   after 1 minute, none open at the end; from the gate until it was put right a repair took 69 minutes on average and 88
--   at most, a restart 15, a look 10, a sensor clean 5. The research behind the rule and the sorting:
--   docs/research/direct/2026-12-30-error-codes-and-dirty-cars.md.
--
-- §6 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 nothing changes. Who turns the switch on
--   certifies with it on.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0896, 0895, 0894, 0889, 0887, 0886, 0885, 0882, 0879, 0876, 0875, 0874,
--   0873 must be undone before this one, in that order (those of them that are applied). They change the same functions
--   or use what this file makes, and a snapshot holds a whole function: put back too early it takes their changes out
--   without a word, and their own rollback then brings this file's half back. Then EXECUTE each `definition` in
--   ottoq_schema_snapshots WHERE label = '0872_pre'; DROP FUNCTION
--   twin.ottoq_sim_codes_read(uuid,timestamptz,numeric,uuid[]), public.ottoq_codes_done(uuid,uuid,text,timestamptz),
--   public.ottoq_codes_recount(uuid,uuid), public.ottoq_codes_need_a_bay(uuid,uuid),
--   public.ottoq_open_code_services(uuid,uuid), public.ottoq_code_work(uuid,uuid),
--   public.ottoq_code_work_min(uuid,uuid,text), public.ottoq_open_faults(uuid,uuid); DELETE FROM
--   public.ottoq_run_scope_registry WHERE table_name IN ('ottoq_open_codes', 'ottoq_dtc_response'); DROP TABLE
--   public.ottoq_open_codes, public.ottoq_dtc_response; DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('no_car_works_with_an_open_fault'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('no_car_works_with_an_open_fault'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0872_%'.
--
-- APPLIED 2027-01-02 at 05:36:11 UTC (11:36 PM CT on 2027-01-01), ledger 20270102053611, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 82b89c6bd78033c18506c4f72bcf21174e0c84afc19f9fa74011a4725faeb278,
--   66967 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0872 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0872 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)'))
     IS DISTINCT FROM '0c0b2cf76c96e72153c9292a91bc995e' THEN
    RAISE EXCEPTION '0872 P1: twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_wear_counters(uuid,timestamptz,numeric,bigint,uuid[])'))
     IS DISTINCT FROM 'c5668054ce9f168d75a56a70e2077d52' THEN
    RAISE EXCEPTION '0872 P1: twin.ottoq_sim_advance_wear_counters(uuid,timestamptz,numeric,bigint,uuid[]) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)'))
     IS DISTINCT FROM '7a9f9c6c9c5fa0047086ad7d78d838ba' THEN
    RAISE EXCEPTION '0872 P1: public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM '098ade627348b08e58941eb510f49dae' THEN
    RAISE EXCEPTION '0872 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)'))
     IS DISTINCT FROM '415db8b9a4f53674eb26ced4f2d16583' THEN
    RAISE EXCEPTION '0872 P1: twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM '87279530412c25f0d1cc3dbbe91a322c' THEN
    RAISE EXCEPTION '0872 P1: ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_card_work_owed(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '0160a16cd96bdc934b758f305f1818cc' THEN
    RAISE EXCEPTION '0872 P1: public.ottoq_card_work_owed(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean)'))
     IS DISTINCT FROM '0392ab0fac8fa417082c194b9c8b9437' THEN
    RAISE EXCEPTION '0872 P1: public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '5afa406f350096aeea5e3ea88a7a456b' THEN
    RAISE EXCEPTION '0872 P1: ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_open_codes') IS NOT NULL
     OR to_regclass('public.ottoq_dtc_response') IS NOT NULL
     OR to_regprocedure('twin.ottoq_sim_codes_read(uuid,timestamptz,numeric,uuid[])') IS NOT NULL
     OR to_regprocedure('public.ottoq_codes_done(uuid,uuid,text,timestamptz)') IS NOT NULL
     OR to_regprocedure('public.ottoq_codes_recount(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_codes_need_a_bay(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_open_code_services(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_code_work(uuid,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_code_work_min(uuid,uuid,text)') IS NOT NULL
     OR to_regprocedure('public.ottoq_open_faults(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0872 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0872_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('no_car_works_with_an_open_fault')) THEN
    RAISE EXCEPTION '0872 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0872_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
                    'twin.ottoq_sim_advance_wear_counters(uuid,timestamptz,numeric,bigint,uuid[])',
                    'public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)',
                    'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
                    'twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)',
                    'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
                    'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
                    'public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean)',
                    'ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('no_car_works_with_an_open_fault', '0872 (CLAUDE.md rule 9; Chase, 2026-12-30): at 1 the first open fault calls its car home at once, its work goes on the visit, and the car does not leave with it. Codes are kept by name (ottoq_open_codes) and sorted by ottoq_dtc_response; a message is not a fault. At 0 a car is called for a serious fault or for dtc_debt_threshold codes, as before. Turn it on between runs.', 0, 0, 1, 'ottoq_recall_naive_threshold_v1, ottoq_card_work_owed, ottoq_card_work_mark, ottoq_derive_visit_needs, ottoq_sim_observe_asset, ottoq_sim_advance_wear_counters, ottoq_wear_mark_serviced, ottoq_sim_departure_recheck, ottoq_add_fault_repair', false);

-- ── what each code asks for ──
CREATE TABLE public.ottoq_dtc_response (
  dtc_code   text PRIMARY KEY REFERENCES public.ottoq_dtc_catalog(dtc_code),
  is_fault   boolean NOT NULL,
  service    text CHECK (service IN ('fault_repair', 'sensor_clean', 'remote_diagnostics', 'perimeter_walkaround', 'software_update')),
  work_min   integer CHECK (work_min BETWEEN 1 AND 240),
  decided_by text NOT NULL,
  why        text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ottoq_dtc_response_a_fault_has_its_work CHECK (service IS NOT NULL OR NOT is_fault)
);
COMMENT ON TABLE public.ottoq_dtc_response IS
  '0872 (CLAUDE.md rule 9): what each code of ottoq_dtc_catalog asks for. is_fault: the car comes home at once and does not leave with it. service: the work that '
  'closes it (NULL: a message, nothing to do). work_min: its minutes, NULL where the visit''s own time holds. decided_by ''proposed'': OTTOYARD''s sorting, which the '
  'car maker''s own list replaces. A code without a row is a fault for the service bay.';
INSERT INTO public.ottoq_dtc_response (dtc_code, is_fault, service, work_min, decided_by, why) VALUES
  ('AV-P0003', true,  'fault_repair',         NULL, 'proposed', 'The lidar turns too slowly: checked and put right in a service bay'),
  ('AV-P0010', true,  'fault_repair',         NULL, 'proposed', 'The stereo cameras are out of calibration: put right and checked in a service bay'),
  ('AV-H0001', true,  'fault_repair',         NULL, 'proposed', 'The steering motor runs hot: a service bay'),
  ('AV-H0010', true,  'fault_repair',         NULL, 'proposed', 'The brake pads are worn: a service bay'),
  ('AV-H0050', true,  'fault_repair',         NULL, 'proposed', 'The main computer has a fault: a service bay. A real car stops where that is safe and is fetched'),
  ('AV-SN010', true,  'fault_repair',         NULL, 'proposed', 'The battery sensor gives bad readings: a service bay'),
  ('AV-PT001', true,  'fault_repair',         NULL, 'proposed', 'The coolant is too hot: a service bay'),
  ('AV-PT010', true,  'fault_repair',         NULL, 'proposed', 'The motor inverter has a fault: a service bay'),
  ('AV-P0001', true,  'sensor_clean',         5,    'proposed', 'Something covers the front left camera: the sensor clean at the charging post'),
  ('AV-P0002', true,  'sensor_clean',         5,    'proposed', 'Something covers the front right camera: the sensor clean at the charging post'),
  ('AV-PL010', true,  'remote_diagnostics',   15,   'proposed', 'The route planner timed out: a restart, the self-check and the log, while the car charges'),
  ('AV-S0010', true,  'remote_diagnostics',   15,   'proposed', 'The telemetry memory ran over: a restart, the self-check and the log, while the car charges'),
  ('AV-O0010', true,  'perimeter_walkaround', 10,   'proposed', 'Something blocks a passenger door: a technician looks, while the car charges'),
  ('AV-SN001', true,  'perimeter_walkaround', 10,   'proposed', 'The front left tire is low: a technician fills it and looks for the cause'),
  ('AV-SN002', true,  'perimeter_walkaround', 10,   'proposed', 'The front right tire is low: a technician fills it and looks for the cause'),
  ('AV-SN003', true,  'perimeter_walkaround', 10,   'proposed', 'The rear left tire is low: a technician fills it and looks for the cause'),
  ('AV-SN004', true,  'perimeter_walkaround', 10,   'proposed', 'The rear right tire is low: a technician fills it and looks for the cause'),
  ('AV-S0001', false, 'software_update',      30,   'proposed', 'A message: an update is waiting. It is done on the next visit, before the car leaves'),
  ('AV-PL001', false, NULL,                   NULL, 'proposed', 'A message: the car changes its route often'),
  ('AV-W0001', false, NULL,                   NULL, 'proposed', 'A message: heavy rain. Dirt on the sensors is measured and called for on its own'),
  ('AV-W0010', false, NULL,                   NULL, 'proposed', 'A message: the road is slick'),
  ('AV-O0001', false, NULL,                   NULL, 'proposed', 'A message: a person took over');

-- ── the codes of each car, by name ──
CREATE TABLE public.ottoq_open_codes (
  sim_run_id    uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  vehicle_id    uuid NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  code          text NOT NULL,
  since         timestamptz NOT NULL,
  is_fault      boolean NOT NULL,
  severity_rank smallint NOT NULL,
  service       text,
  closed_at     timestamptz,
  closed_by     text,
  PRIMARY KEY (sim_run_id, vehicle_id, code, since)
);
CREATE INDEX ottoq_open_codes_still_open ON public.ottoq_open_codes (sim_run_id, vehicle_id) WHERE closed_at IS NULL;
COMMENT ON TABLE public.ottoq_open_codes IS
  '0872 (CLAUDE.md rule 9): each code that a car sent in a run, since when, and the work that closed it. closed_at NULL: open. Written only while the switch '
  'no_car_works_with_an_open_fault is on. A message with nothing to do is closed as it comes.';
ALTER TABLE public.ottoq_dtc_response ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_open_codes   ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_dtc_response_read ON public.ottoq_dtc_response FOR SELECT TO authenticated USING (true);
CREATE POLICY ottoq_open_codes_read   ON public.ottoq_open_codes   FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_dtc_response, public.ottoq_open_codes FROM anon, authenticated;
GRANT SELECT ON public.ottoq_dtc_response, public.ottoq_open_codes TO authenticated, service_role;
INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note) VALUES
  ('public', 'ottoq_open_codes', 'sim_run_id', 'engine', '0872: the codes a car sent in this run; the purge takes them with the run');

-- ── the ledger's count and rank: the faults that are open now ──
CREATE FUNCTION public.ottoq_codes_recount(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  UPDATE public.ottoq_vehicle_wear w
     SET open_dtc_count = q.n, worst_open_dtc_rank = q.worst
    FROM (SELECT count(*)::integer AS n, COALESCE(min(o.severity_rank), 99)::smallint AS worst
            FROM public.ottoq_open_codes o
           WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.is_fault) q
   WHERE w.vehicle_id = p_vehicle_id AND w.sim_run_id = p_sim_run_id
$fn$;

-- ── the codes the cars sent in this tick, read where twin.ottoq_sim_advance_wear_counters reads them. Never raises ──
CREATE FUNCTION twin.ottoq_sim_codes_read(p_sim_run_id uuid, p_clock timestamptz, p_tick_minutes numeric, p_dispatch_ids uuid[]) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE
  v_from timestamptz; v_log boolean; v_car uuid; v_cars integer := 0;
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN 0; END IF;
  v_from := p_clock - make_interval(secs => (p_tick_minutes * 60)::double precision);
  v_log  := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'twin_operator_publish', 0), 0) >= 1;
  INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service, closed_at, closed_by)
  SELECT DISTINCT ON (s.car, s.code)
         p_sim_run_id, s.car, s.code, s.at,
         COALESCE(y.is_fault, true),
         -- a code nobody has sorted is taken as a serious fault for the service bay
         CASE WHEN y.dtc_code IS NULL THEN LEAST(1, public.ottoq_dtc_severity_rank(k.severity)) ELSE public.ottoq_dtc_severity_rank(k.severity) END::smallint,
         CASE WHEN y.dtc_code IS NULL THEN 'fault_repair' ELSE y.service END,
         CASE WHEN y.dtc_code IS NOT NULL AND y.service IS NULL THEN s.at END,
         CASE WHEN y.dtc_code IS NOT NULL AND y.service IS NULL THEN 'a message' END
    FROM (SELECT dl.vehicle_id AS car, dl.dtc_code AS code, dl.sim_clock_at AS at
            FROM public.ottoq_vehicle_dispatches d
            JOIN twin.ottoq_twin_drive_log dl ON dl.sim_run_id = p_sim_run_id AND dl.vehicle_id = d.vehicle_id
                 AND dl.sim_clock_at > v_from AND dl.sim_clock_at <= p_clock
           WHERE v_log AND d.dispatch_id = ANY (p_dispatch_ids) AND dl.dtc_code IS NOT NULL
          UNION ALL
          SELECT tp.vehicle_id, c.code, tp.sim_clock_at
            FROM public.ottoq_vehicle_dispatches d
            JOIN public.ottoq_telemetry_packets tp ON tp.sim_run_id = p_sim_run_id AND tp.vehicle_id = d.vehicle_id
                 AND tp.sim_clock_at > v_from AND tp.sim_clock_at <= p_clock
           CROSS JOIN LATERAL unnest(tp.dtc_codes) AS c(code)
           WHERE NOT v_log AND d.dispatch_id = ANY (p_dispatch_ids) AND c.code IS NOT NULL) s
    LEFT JOIN public.ottoq_dtc_response y ON y.dtc_code = s.code
    LEFT JOIN public.ottoq_dtc_catalog  k ON k.dtc_code = s.code
   WHERE NOT EXISTS (SELECT 1 FROM public.ottoq_open_codes o      -- a code that is still open is not opened a second time
                      WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = s.car AND o.code = s.code AND o.closed_at IS NULL)
   ORDER BY s.car, s.code, s.at
  ON CONFLICT DO NOTHING;
  -- every car that sent one: the ledger has just counted its packets, messages too
  FOR v_car IN
    SELECT DISTINCT d.vehicle_id
      FROM public.ottoq_vehicle_dispatches d
     WHERE d.dispatch_id = ANY (p_dispatch_ids)
       AND EXISTS (SELECT 1 FROM public.ottoq_open_codes o WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = d.vehicle_id
                      AND (o.closed_at IS NULL OR (o.since > v_from AND o.since <= p_clock)))
     ORDER BY 1
  LOOP
    PERFORM public.ottoq_codes_recount(p_sim_run_id, v_car);
    v_cars := v_cars + 1;
  END LOOP;
  RETURN v_cars;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'ottoq_sim_codes_read FAILED SAFELY for run % at %: % %', p_sim_run_id, p_clock, SQLSTATE, SQLERRM;
  RETURN 0;
END $fn$;

-- ── what is wrong with this car now: its open codes, and the faults that stand in its own profile. It does not read the switch: who asks does ──
CREATE FUNCTION public.ottoq_open_faults(p_sim_run_id uuid, p_vehicle_id uuid, OUT faults integer, OUT needs_a_bay boolean, OUT codes jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE
  v_count integer; v_brought text[];
BEGIN
  SELECT count(*)::integer, COALESCE(bool_or(o.service = 'fault_repair'), false), COALESCE(jsonb_agg(o.code ORDER BY o.since, o.code), '[]'::jsonb)
    INTO faults, needs_a_bay, codes
    FROM public.ottoq_open_codes o
   WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.is_fault;
  IF faults = 0 THEN
    -- the ledger counts a fault that nobody listed (the switch went on in the middle of a run): a service bay looks at it
    SELECT w.open_dtc_count INTO v_count
      FROM public.ottoq_vehicle_wear w
     WHERE w.vehicle_id = p_vehicle_id AND w.sim_run_id = p_sim_run_id AND w.open_dtc_count > 0;
    IF FOUND THEN
      faults := v_count; needs_a_bay := true; codes := '["not listed"]'::jsonb;
    END IF;
  END IF;
  -- a fault the car had before this run, or one that its maker reports
  SELECT array_agg(c.code ORDER BY c.n) INTO v_brought
    FROM public.vehicle_need_profile p
   CROSS JOIN LATERAL unnest(CASE WHEN cardinality(p.open_fault_codes) > 0 THEN p.open_fault_codes
                                  WHEN p.worst_fault_severity < 99 THEN ARRAY['not listed'] END) WITH ORDINALITY AS c(code, n)
    LEFT JOIN public.ottoq_dtc_response y ON y.dtc_code = c.code
   WHERE p.vehicle_id = p_vehicle_id AND COALESCE(y.is_fault, true);
  IF v_brought IS NOT NULL THEN
    faults := faults + cardinality(v_brought); needs_a_bay := true; codes := codes || to_jsonb(v_brought);
  END IF;
END $fn$;

-- ── does an open fault of this car need a service bay? false while the switch is off ──
CREATE FUNCTION public.ottoq_codes_need_a_bay(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN false; END IF;
  RETURN COALESCE((SELECT f.needs_a_bay FROM public.ottoq_open_faults(p_sim_run_id, p_vehicle_id) f), false);
END $fn$;

-- ── the services the open codes of this car ask for; none while the switch is off ──
CREATE FUNCTION public.ottoq_open_code_services(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS text[]
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE v_svcs text[];
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN '{}'::text[]; END IF;
  SELECT COALESCE(array_agg(DISTINCT o.service ORDER BY o.service), '{}'::text[]) INTO v_svcs
    FROM public.ottoq_open_codes o
   WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.service IS NOT NULL;
  IF NOT 'fault_repair' = ANY (v_svcs) AND COALESCE((SELECT f.needs_a_bay FROM public.ottoq_open_faults(p_sim_run_id, p_vehicle_id) f), false) THEN
    v_svcs := v_svcs || 'fault_repair'::text;
  END IF;
  RETURN v_svcs;
END $fn$;

-- ── the minutes of that work, where the list of codes gives them; NULL while the switch is off ──
CREATE FUNCTION public.ottoq_code_work_min(p_sim_run_id uuid, p_vehicle_id uuid, p_service text) RETURNS integer
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN NULL; END IF;
  RETURN (SELECT max(y.work_min)
            FROM public.ottoq_open_codes o
            JOIN public.ottoq_dtc_response y ON y.dtc_code = o.code
           WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.service = p_service);
END $fn$;

-- ── the work that needs no service bay, as the visit writer puts it on the visit; nothing while the switch is off ──
CREATE FUNCTION public.ottoq_code_work(p_sim_run_id uuid, p_vehicle_id uuid) RETURNS SETOF jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
BEGIN
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN; END IF;
  RETURN QUERY
    SELECT jsonb_build_object(
             'svc', o.service, 'must_do', true, 'deferrable', false, 'confirm_required', false, 'confidence', 1.0,
             'est_min', COALESCE(max(y.work_min), GREATEST(1, round(max(cp.est_min_default)))::integer, 10),
             'concurrency', COALESCE(max(cp.lane), 'exterior'),
             'for_codes', jsonb_agg(o.code ORDER BY o.since, o.code))
           || CASE WHEN o.service = 'software_update' THEN jsonb_build_object('blocks_dispatch_while_running', true) ELSE '{}'::jsonb END
      FROM public.ottoq_open_codes o
      LEFT JOIN public.ottoq_dtc_response y ON y.dtc_code = o.code
      LEFT JOIN public.service_cadence_policy cp ON cp.svc = o.service AND cp.is_active
     WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.service <> 'fault_repair'
     GROUP BY o.service
     ORDER BY o.service;
END $fn$;

-- ── a finished job closes the codes that asked for it. Never raises ──
CREATE FUNCTION public.ottoq_codes_done(p_sim_run_id uuid, p_vehicle_id uuid, p_service text, p_clock timestamptz) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE v_closed integer := 0; v_by_a_camera boolean;
BEGIN
  IF p_sim_run_id IS NULL OR COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) < 1 THEN RETURN 0; END IF;
  -- 0851: at night the arch's cameras do the walkaround at the gate. A camera fills no tire: it closes no code that asks for a technician
  v_by_a_camera := p_service = 'perimeter_walkaround' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
       WHERE n.vehicle_id = p_vehicle_id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
         AND a->>'svc' = p_service AND a->>'status' = 'in_progress' AND a->>'performed_by' = 'arrival_arch');
  UPDATE public.ottoq_open_codes o
     SET closed_at = p_clock, closed_by = p_service
   WHERE NOT v_by_a_camera AND o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL AND o.since <= p_clock
     AND (o.service = p_service OR (o.service = 'sensor_clean' AND p_service = 'exterior_wash'));
  GET DIAGNOSTICS v_closed = ROW_COUNT;
  -- ottoq_wear_mark_serviced sets the ledger's count to 0 with any repair or maintenance: what is still open counts again
  IF v_closed > 0 OR EXISTS (SELECT 1 FROM public.ottoq_open_codes o WHERE o.sim_run_id = p_sim_run_id AND o.vehicle_id = p_vehicle_id AND o.closed_at IS NULL) THEN
    PERFORM public.ottoq_codes_recount(p_sim_run_id, p_vehicle_id);
  END IF;
  RETURN v_closed;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'ottoq_codes_done FAILED SAFELY for vehicle % service %: % %', p_vehicle_id, p_service, SQLSTATE, SQLERRM;
  RETURN 0;
END $fn$;

COMMENT ON FUNCTION public.ottoq_open_faults(uuid, uuid) IS
  '0872: how many faults of a car are open in a run (its codes by name, plus those in its own profile), whether one needs a service bay, and which they are.';
REVOKE ALL ON FUNCTION twin.ottoq_sim_codes_read(uuid, timestamptz, numeric, uuid[]), public.ottoq_codes_done(uuid, uuid, text, timestamptz), public.ottoq_codes_recount(uuid, uuid),
  public.ottoq_codes_need_a_bay(uuid, uuid), public.ottoq_open_code_services(uuid, uuid), public.ottoq_code_work(uuid, uuid), public.ottoq_code_work_min(uuid, uuid, text),
  public.ottoq_open_faults(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION twin.ottoq_sim_codes_read(uuid, timestamptz, numeric, uuid[]), public.ottoq_codes_done(uuid, uuid, text, timestamptz), public.ottoq_codes_recount(uuid, uuid),
  public.ottoq_codes_need_a_bay(uuid, uuid), public.ottoq_open_code_services(uuid, uuid), public.ottoq_code_work(uuid, uuid), public.ottoq_code_work_min(uuid, uuid, text),
  public.ottoq_open_faults(uuid, uuid) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0872_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0872_patch VALUES
(1, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$        v_moved jsonb := '[]'::jsonb; v_back_cars jsonb := '[]'::jsonb;
$o$,
$n$        v_moved jsonb := '[]'::jsonb; v_back_cars jsonb := '[]'::jsonb;
        v_faults boolean := COALESCE(ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1; v_gate int := 0;   -- 0872
$n$),
(2, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$  FOR v_rec0 IN
    SELECT v.id
$o$,
$n$  -- 0872: a car with an open fault is read as soon as it is through the gate. The fault may have come on its drive home, when no visit could carry it, and its turn for a charger comes before the charge:
  -- an empty service bay takes it first (0891), and a car that may not charge before its repair needs the repair on its visit (0895). While it charges it is read on, until each
  -- open fault has its work on the visit: at night the cameras' own walkaround is still open when the car is through the gate, and it does not answer a code.
  FOR v_rec0 IN
    SELECT v.id, v.current_state::text AS state
$n$),
(3, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$       AND v.current_state IN ('charging_dcfc', 'charging_l2')
       AND NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'card_work')
$o$,
$n$       AND ((v.current_state IN ('charging_dcfc', 'charging_l2') AND NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'card_work'))
            OR (v_faults AND v.current_state IN ('arrived_at_gate', 'staged_awaiting_service', 'charging_dcfc', 'charging_l2') AND (SELECT f.faults FROM public.ottoq_open_faults(p_sim_run_id, v.id) f) > 0))
$n$),
(4, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$'svcs', to_jsonb(v_card), 'when', 'charging'));
$o$,
$n$'svcs', to_jsonb(v_card), 'when', CASE WHEN v_rec0.state LIKE 'charging%' THEN 'charging' ELSE 'at the gate' END));
$n$),
(5, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$      v_early := v_early + 1;
$o$,
$n$      IF v_rec0.state LIKE 'charging%' THEN v_early := v_early + 1; ELSE v_gate := v_gate + 1; END IF;   -- 0872
$n$),
(6, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$  IF v_n + v_back + v_card_n + v_early > 0 THEN
$o$,
$n$  IF v_n + v_back + v_card_n + v_early + v_gate > 0 THEN
$n$),
(7, 'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)',
$o$                || 'a charge goes back to the gate (CLAUDE.md rule 9)'),
$o$,
$n$                || 'a charge goes back to the gate (CLAUDE.md rule 9)')
        || CASE WHEN v_faults THEN jsonb_build_object('card_work_at_the_gate', v_gate) ELSE '{}'::jsonb END,   -- 0872
$n$),
(8, 'twin.ottoq_sim_advance_wear_counters(uuid,timestamptz,numeric,bigint,uuid[])',
$o$  RETURN COALESCE(v_written,0);$o$,
$n$  -- 0872: the codes the cars sent in this tick, by name; the ledger's count and rank are then the faults that are open now
  PERFORM twin.ottoq_sim_codes_read(p_sim_run_id, p_sim_clock_now, p_tick_minutes, p_dispatch_ids);
  RETURN COALESCE(v_written,0);$n$),
(9, 'public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)',
$o$  v_wear_found := FOUND;
$o$,
$n$  v_wear_found := FOUND;
  -- 0872: a finished job closes the codes that asked for it, and no others
  PERFORM public.ottoq_codes_done(p_sim_run_id, p_vehicle_id, p_service, p_clock);
$n$),
(10, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_rf RECORD;   -- 0018
$o$,
$n$  v_rf RECORD;   -- 0018
  v_open RECORD;   -- 0872
$n$),
(11, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt THEN
$o$,
$n$  -- 0872 (CLAUDE.md rule 9; Chase, 2026-12-30): with no_car_works_with_an_open_fault at 1 one open fault is enough, however small
  -- it is, and nobody may put the call off. fault_major: it needs a service bay. fault_at_post: it is put right while the car charges.
  IF ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0) >= 1 THEN
    SELECT f.faults, f.needs_a_bay, f.codes INTO v_open FROM public.ottoq_open_faults(p_sim_run_id, p_vehicle_id) f;
    IF v_open.faults > 0 THEN
      RETURN QUERY SELECT true, CASE WHEN v_open.needs_a_bay THEN 'fault_major' ELSE 'fault_at_post' END, 'urgent', 2::smallint, false,
                          0::smallint, v_eta_min, v_ev || jsonb_build_object('open_codes', v_open.codes); RETURN;
    END IF;
  END IF;
  IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt THEN
$n$),
(12, 'twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)',
$o$    'fault', ottoq_sim_seeded_random(p_seed, v_salt || ':fault') < COALESCE((v_plan->>'fault_repair_p')::numeric, 0.02),
$o$,
$n$    -- 0872: or a fault that the car has, when it needs a service bay
    'fault', ottoq_sim_seeded_random(p_seed, v_salt || ':fault') < COALESCE((v_plan->>'fault_repair_p')::numeric, 0.02)
             OR public.ottoq_codes_need_a_bay(COALESCE(p_sim_run_id, p_run), p_vehicle_id),
$n$),
(13, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$      'concurrency','bay','requires_bay','service_bay','requires_tech_greenlight',true);
  END IF;
$o$,
$n$      'concurrency','bay','requires_bay','service_bay','requires_tech_greenlight',true);
  END IF;
  -- 0872: the work of the open codes that need no service bay. A job that is on the visit already becomes one it cannot leave without
  FOR v_atom IN SELECT x FROM public.ottoq_code_work(COALESCE(p_sim_run_id, v_run), p_vehicle_id) x LOOP
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_atom->>'svc') THEN
      v_m := (SELECT jsonb_agg(CASE WHEN z.e->>'svc' = v_atom->>'svc' THEN (z.e - 'performed_by') || v_atom ELSE z.e END ORDER BY z.k)
                FROM jsonb_array_elements(v_m) WITH ORDINALITY z(e, k));
    ELSE
      v_m := v_m || v_atom;
    END IF;
  END LOOP;
$n$),
(14, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$           p.worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,
$o$,
$n$           p.worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,
           -- 0872: the services its open codes ask for (none while no_car_works_with_an_open_fault is 0)
           public.ottoq_open_code_services(p_sim_run_id, p_vehicle_id) AS code_svcs,
$n$),
(15, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$    SELECT x.svc
      FROM r CROSS JOIN LATERAL (VALUES
$o$,
$n$    SELECT x.svc, x.svc = ANY (r.code_svcs) AS of_a_code
      FROM r CROSS JOIN LATERAL (VALUES
$n$),
(16, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$           CASE WHEN r.worst_fault_severity = 1 THEN 2.00 WHEN r.worst_fault_severity <= 3 THEN 1.30
$o$,
$n$           CASE WHEN r.worst_fault_severity = 1 OR 'fault_repair' = ANY (r.code_svcs) THEN 2.00 WHEN r.worst_fault_severity <= 3 THEN 1.30
$n$),
(17, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$         COALESCE(r.worst_fault_severity::integer, 99) <= 3),
$o$,
$n$         COALESCE(r.worst_fault_severity::integer, 99) <= 3 OR 'fault_repair' = ANY (r.code_svcs)),
        -- 0872: the work of an open code that needs no service bay
        ('software_update',      'due', 'software_update'      = ANY (r.code_svcs)),
        ('sensor_clean',         'due', 'sensor_clean'         = ANY (r.code_svcs)),
        ('remote_diagnostics',   'due', 'remote_diagnostics'   = ANY (r.code_svcs)),
        ('perimeter_walkaround', 'due', 'perimeter_walkaround' = ANY (r.code_svcs)),
$n$),
(18, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$     WHERE x.applies AND public.ottoq_service_must_do(x.svc, x.urg)
$o$,
$n$     WHERE x.applies AND (public.ottoq_service_must_do(x.svc, x.urg) OR x.svc = 'remote_diagnostics')
$n$),
(19, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$  SELECT COALESCE(array_agg(c.svc ORDER BY c.svc), '{}'::text[])
$o$,
$n$  SELECT COALESCE(array_agg(DISTINCT c.svc ORDER BY c.svc), '{}'::text[])
$n$),
(20, 'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
$o$              AND a->>'svc' = c.svc)
$o$,
$n$              AND a->>'svc' = c.svc
              -- 0872: a job that was finished before the code came does not answer it
              AND (COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled') OR NOT c.of_a_code))
$n$),
(21, 'public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean)',
$o$GREATEST(1, round(COALESCE(cp.est_min_default, 10)))::int AS est
$o$,
$n$GREATEST(1, round(COALESCE(public.ottoq_code_work_min(p_sim_run_id, p_vehicle, o.svc), cp.est_min_default, 10)))::int AS est
$n$),
(22, 'public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean)',
$o$                    WHEN 'mechanical_pm'      THEN jsonb_build_object('interval_due', true)
$o$,
$n$                    WHEN 'mechanical_pm'      THEN jsonb_build_object('interval_due', true)
                    -- 0872: a technician signs for the repair of a fault before the car leaves (0753), whichever way the repair came onto the visit
                    WHEN 'fault_repair'       THEN CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1
                                                        THEN jsonb_build_object('requires_tech_greenlight', true) ELSE '{}'::jsonb END
$n$),
(23, 'ottoq.ottoq_add_fault_repair(uuid,uuid,uuid,timestamptz)',
$o$  -- the newest open visit of the run: the one twin.ottoq_sim_advance_service_flow's bay exit reads and credits
$o$,
$n$  -- 0872: a technician signs for the repair of a fault before the car leaves (0753), whichever way the repair came onto the visit
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'no_car_works_with_an_open_fault', 0), 0) >= 1 THEN
    v_atom := v_atom || jsonb_build_object('requires_tech_greenlight', true);
  END IF;

  -- the newest open visit of the run: the one twin.ottoq_sim_advance_service_flow's bay exit reads and credits
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0872_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0872 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0872 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0872_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0872_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0872_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0872 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0872_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'no_car_works_with_an_open_fault';
  v_run uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_res jsonb; v jsonb := '{}'::jsonb; v_visit uuid; v_depot uuid; i integer;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id, r.depot_id INTO v_run, v_clock, v_car, v_trip, v_depot
    FROM public.ottoq_sim_runs r
    JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id
    JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = d.vehicle_id AND n.sim_run_id = r.sim_run_id)
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN
    INSERT INTO _0872_selftest VALUES ('{"ran": false, "why": "no finished run with a trip in it"}');
    RETURN;
  END IF;
  BEGIN
    DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
    UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_trip;
    INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES
      (v_run, v_car, 'AV-P0001', v_clock - interval '2 minutes', true, 3, 'sensor_clean'),
      (v_run, v_car, 'AV-P0003', v_clock - interval '1 minute',  true, 2, 'fault_repair');
    PERFORM public.ottoq_codes_recount(v_run, v_car);
    v := v || jsonb_build_object('off_call', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'off_door', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)), 'off_bay', public.ottoq_codes_need_a_bay(v_run, v_car),
                                 'off_work', (SELECT count(*) FROM public.ottoq_code_work(v_run, v_car)));
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 1, '0872 self-test');
    v := v || jsonb_build_object('on_call', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'on_door', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)), 'on_bay', public.ottoq_codes_need_a_bay(v_run, v_car),
                                 'on_work', (SELECT jsonb_agg(x->>'svc') FROM public.ottoq_code_work(v_run, v_car) x));
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'mechanical_pm', v_clock);
    v := v || jsonb_build_object('open_after_maintenance', (SELECT w.open_dtc_count FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = v_car AND w.sim_run_id = v_run));
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'fault_repair', v_clock);
    v := v || jsonb_build_object('call_after_repair', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'door_after_repair', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'sensor_clean', v_clock);
    v := v || jsonb_build_object('call_after_clean', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'open_after_clean', (SELECT w.open_dtc_count FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = v_car AND w.sim_run_id = v_run),
                                 'door_after_clean', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    -- a low tire that came on the drive home: the arch's cameras do the walkaround at the gate, then a technician does his
    INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES (v_run, v_car, 'AV-SN001', v_clock - interval '1 minute', true, 3, 'perimeter_walkaround');
    UPDATE public.ottoq_visit_needs n SET status = 'in_progress', atoms = '[{"svc": "perimeter_walkaround", "status": "in_progress", "performed_by": "arrival_arch", "must_do": true, "est_min": 0.5}]'
     WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'perimeter_walkaround', v_clock);
    UPDATE public.ottoq_visit_needs n SET atoms = jsonb_set(n.atoms, '{0,status}', '"done"') WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status = 'in_progress';
    v := v || jsonb_build_object('open_after_the_cameras', (SELECT w.open_dtc_count FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = v_car AND w.sim_run_id = v_run),
                                 'door_after_the_cameras', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    UPDATE public.ottoq_visit_needs n SET atoms = '[{"svc": "perimeter_walkaround", "status": "in_progress", "must_do": true, "est_min": 10}]' WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status = 'in_progress';
    PERFORM public.ottoq_wear_mark_serviced(v_car, v_run, 'perimeter_walkaround', v_clock);
    v := v || jsonb_build_object('open_after_the_technician', (SELECT w.open_dtc_count FROM public.ottoq_vehicle_wear w WHERE w.vehicle_id = v_car AND w.sim_run_id = v_run));
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{C1A55}', worst_fault_severity = 4 WHERE vehicle_id = v_car;
    v := v || jsonb_build_object('call_for_an_old_fault', (SELECT q.return_trigger FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 30, 100) q),
                                 'door_for_an_old_fault', to_jsonb(public.ottoq_card_work_owed(v_car, v_run, v_clock)));
    -- a fault that came on the drive home: the visit of the call knows only the charge, and the car is through the gate
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
    INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES (v_run, v_car, 'AV-P0003', v_clock - interval '30 seconds', true, 2, 'fault_repair');
    UPDATE public.ottoq_visit_needs n SET status = 'open', meta = COALESCE(n.meta, '{}'::jsonb) - 'card_work', atoms = '[{"svc": "charge", "status": "pending", "must_do": true}]'
     WHERE n.visit_id = (SELECT m.visit_id FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1);
    UPDATE public.vehicles SET current_state = 'arrived_at_gate' WHERE id = v_car;
    UPDATE public.ottoq_policy_params SET param_value = 0 WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['P0AA6'], worst_fault_severity = 1 WHERE vehicle_id = v_car;   -- off, not even a fault in the car's own record is read at the gate
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, (SELECT r.depot_id FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_run));
    v := v || jsonb_build_object('off_at_the_gate', (SELECT jsonb_agg(a->>'svc') FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status = 'open'));
    UPDATE public.ottoq_policy_params SET param_value = 1 WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
    UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;   -- on, only the code from the drive home
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, (SELECT r.depot_id FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_run));
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock + interval '1 minute', (SELECT r.depot_id FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_run));   -- read twice, written once
    v := v || jsonb_build_object('on_at_the_gate', (SELECT jsonb_agg(a->>'svc') FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status = 'open'));
    v := v || jsonb_build_object('on_at_the_gate_signed', (SELECT bool_and(COALESCE((a->>'requires_tech_greenlight')::boolean, false)) FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                                            WHERE n.vehicle_id = v_car AND n.sim_run_id = v_run AND n.status = 'open' AND a->>'svc' = 'fault_repair'));
    -- three more scenes, each with the switch at 0 and at 1: a car that charges with a low tire and was read while the cameras still walked around it, a car that charges with a fault in its own record,
    -- and a car that broke down in the yard
    SELECT m.visit_id INTO v_visit FROM public.ottoq_visit_needs m WHERE m.vehicle_id = v_car AND m.sim_run_id = v_run ORDER BY m.created_at DESC, m.visit_key DESC LIMIT 1;
    UPDATE public.ottoq_open_codes SET closed_at = v_clock WHERE sim_run_id = v_run AND vehicle_id = v_car AND closed_at IS NULL;
    UPDATE public.vehicles SET current_state = 'charging_dcfc' WHERE id = v_car;
    FOR i IN 0..1 LOOP
      UPDATE public.ottoq_policy_params SET param_value = i WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service) VALUES (v_run, v_car, 'AV-SN002', v_clock + make_interval(secs => i), true, 3, 'perimeter_walkaround');
      UPDATE public.ottoq_visit_needs SET meta = COALESCE(meta, '{}'::jsonb) || '{"card_work": {"owed": []}}',
             atoms = '[{"svc": "charge", "status": "in_progress", "must_do": true}, {"svc": "perimeter_walkaround", "status": "done", "performed_by": "arrival_arch"}]' WHERE visit_id = v_visit;
      PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, v_depot);
      v := v || jsonb_build_object(CASE i WHEN 0 THEN 'off' ELSE 'on' END || '_look_while_charging', (SELECT count(*) FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                    WHERE n.visit_id = v_visit AND a->>'svc' = 'perimeter_walkaround' AND a->>'status' = 'pending'));
      UPDATE public.ottoq_open_codes SET closed_at = v_clock + interval '2 seconds' WHERE sim_run_id = v_run AND vehicle_id = v_car AND closed_at IS NULL;
      UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['P0AA6'], worst_fault_severity = 1 WHERE vehicle_id = v_car;
      UPDATE public.ottoq_visit_needs SET meta = COALESCE(meta, '{}'::jsonb) - 'card_work', atoms = '[{"svc": "charge", "status": "in_progress", "must_do": true}]' WHERE visit_id = v_visit;
      PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, v_depot);
      v := v || jsonb_build_object(CASE i WHEN 0 THEN 'off' ELSE 'on' END || '_own_fault_while_charging', (SELECT jsonb_agg(a->'requires_tech_greenlight') FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                    WHERE n.visit_id = v_visit AND a->>'svc' = 'fault_repair'));
      UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99 WHERE vehicle_id = v_car;
      UPDATE public.ottoq_visit_needs SET atoms = '[{"svc": "charge", "status": "in_progress", "must_do": true}]' WHERE visit_id = v_visit;
      UPDATE public.vehicles SET config = COALESCE(config, '{}'::jsonb) || '{"exception": {"fault_class": "self_test", "severity": "major"}}' WHERE id = v_car;
      PERFORM ottoq.ottoq_add_fault_repair(v_run, v_depot, v_car, v_clock);
      v := v || jsonb_build_object(CASE i WHEN 0 THEN 'off' ELSE 'on' END || '_broke_down', (SELECT jsonb_agg(a->'requires_tech_greenlight') FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                    WHERE n.visit_id = v_visit AND a->>'svc' = 'fault_repair'));
      UPDATE public.vehicles SET config = config - 'exception' WHERE id = v_car;
    END LOOP;
    RAISE EXCEPTION USING ERRCODE = 'P0872', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0872' THEN
    v_res := SQLERRM::jsonb;
  END;
  IF COALESCE(v_res->>'off_call', '') IN ('fault_major', 'fault_at_post') OR v_res->'off_door' ?| ARRAY['fault_repair', 'sensor_clean'] OR (v_res->>'off_bay')::boolean OR (v_res->>'off_work')::integer <> 0
     OR v_res->'off_at_the_gate' IS DISTINCT FROM '["charge"]'::jsonb OR (v_res->>'off_look_while_charging')::integer <> 0 OR v_res->'off_own_fault_while_charging' IS DISTINCT FROM '[null]'::jsonb
     OR v_res->'off_broke_down' IS DISTINCT FROM '[null]'::jsonb THEN
    RAISE EXCEPTION '0872 V3: the switch is off and something acts: %', v_res;
  END IF;
  IF v_res->>'on_call' IS DISTINCT FROM 'fault_major' OR NOT v_res->'on_door' ?& ARRAY['fault_repair', 'sensor_clean'] OR NOT (v_res->>'on_bay')::boolean
     OR v_res->'on_work' IS DISTINCT FROM '["sensor_clean"]'::jsonb OR (v_res->>'open_after_maintenance')::integer <> 2
     OR v_res->>'call_after_repair' IS DISTINCT FROM 'fault_at_post' OR v_res->'door_after_repair' ? 'fault_repair' OR NOT v_res->'door_after_repair' ? 'sensor_clean'
     OR COALESCE(v_res->>'call_after_clean', '') IN ('fault_major', 'fault_at_post') OR (v_res->>'open_after_clean')::integer <> 0 OR v_res->'door_after_clean' ?| ARRAY['fault_repair', 'sensor_clean']
     OR (v_res->>'open_after_the_cameras')::integer <> 1 OR NOT v_res->'door_after_the_cameras' ? 'perimeter_walkaround' OR (v_res->>'open_after_the_technician')::integer <> 0
     OR v_res->>'call_for_an_old_fault' IS DISTINCT FROM 'fault_major' OR NOT v_res->'door_for_an_old_fault' ? 'fault_repair'
     OR NOT v_res->'on_at_the_gate' ? 'charge' OR (SELECT count(*) FROM jsonb_array_elements_text(v_res->'on_at_the_gate') s WHERE s = 'fault_repair') <> 1
     OR NOT COALESCE((v_res->>'on_at_the_gate_signed')::boolean, false) OR (v_res->>'on_look_while_charging')::integer <> 1 OR v_res->'on_own_fault_while_charging' IS DISTINCT FROM '[true]'::jsonb
     OR v_res->'on_broke_down' IS DISTINCT FROM '[true]'::jsonb THEN
    RAISE EXCEPTION '0872 V3: the switch is on and the rule does not hold: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_open_codes) OR EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN
    RAISE EXCEPTION '0872 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0872_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0872_a_car_with_an_open_fault_does_not_work_and_does_not_leave_with_it', false, false,
  '0872: no car works with an open fault, and none leaves the depot with one (CLAUDE.md rule 9; Chase, 2026-12-30), behind the switch no_car_works_with_an_open_fault, which is 0. At 0 every edited function answers as before, so no certification is needed. Who turns it on certifies with it on.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0872_selftest LIMIT 1), 'no result'), now());
COMMIT;

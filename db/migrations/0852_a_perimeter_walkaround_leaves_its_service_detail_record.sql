-- migration-version: 20261201201109
-- migration-name:    0852_a_perimeter_walkaround_leaves_its_service_detail_record
--
-- 0852  **A perimeter walkaround that finishes leaves its service detail record, as every other service does.**
--
-- WHY. The build's contract: every completed operation terminates in a service detail record (CLAUDE.md, Part 5).
--   public.ottoq_trg_leg_done_sdr writes one when a leg turns done, for the leg's type in ottoq_operation_catalog
--   (emits_sdr). perimeter_walkaround has never had a row there: 0383 declared the service in service_cadence_policy and
--   made it performable, and the catalog was not given it. Measured 2026-12-01: on demo run 0c665fe5 (the run that
--   checked 0851), 23 done walkaround legs and 0 records, while every other service leg on it and on runs aeb8bb35 and
--   0d96587e emitted one (inspect 41 of 41, interior_tidy 25 of 25, wash 20 of 20, detail 19 of 19, charge_dcfc 67 of
--   67, triage_check 1 of 1, service 2 of 2). 38 done walkaround legs in the database, none with a record. It holds
--   whoever performs the walkaround (a technician, or the arrival arch since 0851).
--
-- §1 WHAT THIS DOES. One row in ottoq_operation_catalog: pack robotaxi, operation perimeter_walkaround ("Perimeter
--   walkaround"), category inspection, leg_type and svc_code perimeter_walkaround, done beside a charge
--   (parallel_with_charge, as 0383 made it: exterior, at the vehicle), not a movement, not energy-bearing, emits_sdr.
--   No tariff is added: ottoq_emit_sdr records a null tariff when none is found, as it does for other operations.
--   No record is written for the 38 legs already done: their runs are over, and a record signed now for a leg done then
--   would say something that did not happen when it says.
--
-- §2 RULES. 9, 13, 14: nothing a car needs changes. 10: no setting. 12: no test or certification; a demo run checks it.
--
-- §3 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P2 once (no catalog row
--   for the leg type yet). V1 a probe, rolled back: one done walkaround leg turned active and done again writes exactly
--   one record for that leg, with operation perimeter_walkaround and pack robotaxi.
--
-- §4 CLASSIFICATION. forces_recert TRUE: a canon whose run does walkarounds gains records (the SDR atom). forces_dial_restart
--   FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-01 at 20:11:09 UTC (2:11 PM CT), ledger 20261201201109, through apply_migration, on the first send.
--   No run was live. A dry run ending in a forced raise came first and passed. The ledger holds this whole file byte for
--   byte as committed before this note and the version line (md5 cef1cdf7104a9970f8f9c03a2cb454de). V1 at the apply: 1
--   record, operation perimeter_walkaround, pack robotaxi.
--
-- CHECKED ON A DEMO RUN 2026-12-01 (b1e34650, busy_day, operator start at 21:00 CT sim, 8x live; started 2:11 PM CT,
--   stopped 2:13 PM CT, at sim 21:19 CT, times read from the run row): 5 done walkaround legs, 5 records, each 0.50 minutes (the arch's step, 0851);
--   36 walkaround steps by the arch on the run by then.
--
-- ROLLBACK: DELETE FROM public.ottoq_operation_catalog WHERE pack_id = 'robotaxi' AND operation_code =
--   'perimeter_walkaround' (only while no record names it); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0852_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0852 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0852 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0852_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_operation_catalog WHERE leg_type = 'perimeter_walkaround') THEN
    RAISE EXCEPTION '0852 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_operation_catalog
       (pack_id, operation_code, display_name, category, leg_type, booking_purpose, svc_code,
        parallel_with_charge, is_movement, energy_bearing, emits_sdr)
VALUES ('robotaxi', 'perimeter_walkaround', 'Perimeter walkaround', 'inspection', 'perimeter_walkaround', NULL,
        'perimeter_walkaround', true, false, false, true);

-- V1: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0852_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE v_leg uuid; v_r jsonb; v_detail text;
BEGIN
  SELECT l.leg_id INTO v_leg FROM public.ottoq_itinerary_legs l
   WHERE l.leg_type = 'perimeter_walkaround' AND l.status = 'done'
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_service_detail_records s WHERE s.leg_id = l.leg_id)
   ORDER BY l.leg_id LIMIT 1;
  IF v_leg IS NULL THEN RAISE EXCEPTION '0852 V1: no done walkaround leg to probe with'; END IF;
  BEGIN
    UPDATE public.ottoq_itinerary_legs SET status = 'active' WHERE leg_id = v_leg;
    UPDATE public.ottoq_itinerary_legs SET status = 'done' WHERE leg_id = v_leg;
    SELECT jsonb_build_object('records', count(*), 'operation', min(s.operation_code), 'pack', min(s.pack_id))
      INTO v_r FROM public.ottoq_service_detail_records s WHERE s.leg_id = v_leg;
    RAISE EXCEPTION USING ERRCODE = 'OQ852', MESSAGE = '0852 V1 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ852' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0852_probe_result (result jsonb) ON COMMIT DROP;
DO $v1$
DECLARE v_r jsonb := pg_temp._0852_probe();
BEGIN
  IF (v_r->>'records')::int IS DISTINCT FROM 1 OR v_r->>'operation' IS DISTINCT FROM 'perimeter_walkaround'
     OR v_r->>'pack' IS DISTINCT FROM 'robotaxi' THEN
    RAISE EXCEPTION '0852 V1: a done walkaround leg did not leave its record: %', v_r;
  END IF;
  INSERT INTO _0852_probe_result VALUES (v_r);
  RAISE NOTICE '0852 V1: %', v_r;
END $v1$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0852_a_perimeter_walkaround_leaves_its_service_detail_record', true, false,
        'ottoq_operation_catalog gains perimeter_walkaround (robotaxi, inspection, emits_sdr): a done walkaround leg now '
        || 'writes its service detail record, as every other service leg does. No backfill. V1 probe at apply (rolled '
        || 'back): ' || COALESCE((SELECT result::text FROM _0852_probe_result LIMIT 1), 'no result'), now());
COMMIT;

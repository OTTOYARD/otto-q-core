-- migration-version: 20261204050950
-- migration-name:    0857_the_gate_arch_reads_a_cars_soil_where_the_engine_does_from_the_runs_wear_ledger
--
-- 0857  **The gate arch reads a car's soil where the engine does: from the run's wear ledger, not the need profile's
--        seeded value.**
--
-- WHY. Read on demo run 79734636 at 05:06 UTC (11:06 PM CT on 2026-12-03), after 0856: the exit arch passed Zoox-AV-099
--   out as returned_ready with exterior_soil 1.0, the dirtiest a car can read. Its own counters disagreed. The run's wear
--   ledger (ottoq_vehicle_wear.soil_index) held 0.021, and its need profile (vehicle_need_profile.exterior_soil_level) held
--   1.0, last written when the profiles were seeded, and its last wash was 2026-12-02 23:00. The engine's own observer
--   reads the ledger first (ottoq.ottoq_observe_asset: COALESCE(wear soil_index, profile exterior_soil_level), the run's
--   latest wear row); 0855's twin arch (public.ottoq_gate_reading) read the profile alone. Over all 19 passes on that run
--   at 05:07 UTC: 16 read soil more than 0.2 away from the run's wear ledger, the mean read was 0.455 against 0.047 in the
--   ledger, and 3 read 0.9 or more where the ledger held no car that dirty. The owners' cockpits show soil in and out on
--   every custody record (0856), so they were shown dirty cars that were clean.
--   Read every counter before naming the wrong one (CLAUDE.md rule 15's lesson from G555): tread and sensor health come
--   from the need profile in the arch and in the engine alike (ottoq_tire_job_owed and ottoq_observe_asset read
--   vehicle_need_profile.tire_tread_mm and sensor_health_pct), so only soil is out of step. condition_changed compares
--   body damage only, so no alert was wrong.
--
-- §1 WHAT THIS CHANGES. public.ottoq_gate_reading: exterior_soil is the run's latest wear row's soil_index for the car,
--   as the observer reads it, and the need profile's level only where the run has no wear row for it; a new key,
--   exterior_soil_from ('wear_ledger' or 'need_profile'), says which. Nothing else in the reading changes.
--   Passes recorded before this file keep what they recorded: each is signed over its readings, and a signed record is
--   never rewritten. On 79734636 the 19 passes before 05:07 UTC (and any after it until this applied) carry the
--   profile's soil, with no exterior_soil_from key, which is how a reader tells them apart.
--
-- §2 CHECKS (in this file):
--   V1 for every car at the twin depot with a wear row on the latest run there, the reading's exterior_soil is that row's
--      soil_index and exterior_soil_from is 'wear_ledger'.
--   V2 for a run with no wear rows (a run id no run has), the reading falls back to the need profile's level, from
--      'need_profile', for every car with a profile.
--
-- §5 CLASSIFICATION. forces_recert FALSE: no event, decision or atom changes (the events atom digests event type,
--   entity and clock; a gate pass's readings are in no atom). forces_dial_restart FALSE.
--
-- APPLIED 2026-12-04 at 05:09:50 UTC (11:09 PM CT on 2026-12-03), ledger 20261204050950, through apply_migration, on the
--   first send, while demo run 79734636 was live. The ledger holds this whole file byte for byte as committed before this
--   note and the version line, without its final newline (md5 45c66a1300193d2405440d88a43d56c0). Checks at the apply, on
--   79734636: V1 all 116 cars at the twin depot read soil from the run's wear ledger; 84 of them had a profile level more
--   than 0.2 away from it, so 84 of 116 cars would have shown wrong soil at an arch. V2 all 116 fall back to the need
--   profile on a run with no wear rows. The run's first 21 passes (to 05:09:57 UTC) carry the profile's soil.
--
-- CHECKED ON A DEMO RUN, the same run to its stop at 12:24 AM CT (see 0855): 50 of its 60 exit passes carry
--   exterior_soil_from 'wear_ledger', the 10 before this file none. All 5 visits that closed both ways came in before
--   this file, so their soil in is the profile's and their soil out the ledger's, and soil in against soil out says
--   nothing on them; the cockpits mark such a reading out of date. The ledger's soil_index is an unrounded numeric
--   (e.g. 0.0383851087715294789...), and the reading carries it as stored; both cockpits round it to a whole percent.
--
-- ROLLBACK: re-run 0855's CREATE FUNCTION public.ottoq_gate_reading as CREATE OR REPLACE; DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0857_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0857 P0: a certification is in flight'; END IF;
  IF to_regprocedure('public.ottoq_gate_reading(uuid,uuid)') IS NULL
     OR to_regclass('public.ottoq_vehicle_wear') IS NULL
     OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = 'public'
                     AND table_name = 'ottoq_vehicle_wear' AND column_name = 'soil_index') THEN
    RAISE EXCEPTION '0857 P1: 0855 is not applied, or the wear ledger has no soil_index';
  END IF;
  IF position('exterior_soil_from' in pg_get_functiondef('public.ottoq_gate_reading(uuid,uuid)'::regprocedure)) > 0
     OR EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0857_%') THEN
    RAISE EXCEPTION '0857 P2: already applied';
  END IF;
END $pre$;

CREATE OR REPLACE FUNCTION public.ottoq_gate_reading(p_vehicle_id uuid, p_sim_run_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0855: the car as the twin holds it, read by a perfect arch. A real arch posts its own reading instead.
  -- 0857: soil from the run's wear ledger first, as ottoq.ottoq_observe_asset reads it; the need profile only without one.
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
           'exterior_soil', COALESCE(w.soil_index, p.exterior_soil_level),
           'exterior_soil_from', CASE WHEN w.soil_index IS NOT NULL THEN 'wear_ledger'
                                      WHEN p.exterior_soil_level IS NOT NULL THEN 'need_profile' END,
           'underbody', 'not_modeled',
           'charge', jsonb_build_object('soc_pct', v.current_soc, 'from', 'telematics'))
    FROM public.vehicles v
    LEFT JOIN public.vehicle_need_profile p ON p.vehicle_id = v.id
    LEFT JOIN LATERAL (
      SELECT wl.soil_index FROM public.ottoq_vehicle_wear wl
       WHERE wl.vehicle_id = v.id AND (p_sim_run_id IS NULL OR wl.sim_run_id = p_sim_run_id)
       ORDER BY wl.updated_at DESC LIMIT 1) w ON true
   WHERE v.id = p_vehicle_id
$f$;
COMMENT ON FUNCTION public.ottoq_gate_reading(uuid, uuid) IS
  '0855, 0857: the car as the twin holds it, read by a perfect arch: identity, tread, body damage, sensor health, soil '
  '(the run''s wear ledger first, as the engine''s observer reads it; exterior_soil_from says which) and the charge from '
  'telematics. A real arch posts its own reading to ottoq_record_gate_pass instead.';

CREATE TEMP TABLE _0857_probe_result (result jsonb) ON COMMIT DROP;

DO $v$
DECLARE
  v_run uuid; v_cars int := 0; v_bad int := 0; v_fallback int := 0; v_bad_fallback int := 0; v_moved int := 0;
BEGIN
  SELECT r.sim_run_id INTO v_run FROM public.ottoq_sim_runs r
   WHERE r.depot_id = '11111111-1111-1111-1111-111111111111'
     AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_wear w WHERE w.sim_run_id = r.sim_run_id)
   ORDER BY r.started_at DESC NULLS LAST LIMIT 1;
  IF v_run IS NOT NULL THEN
    SELECT count(*),
           count(*) FILTER (WHERE (rd->>'exterior_soil')::numeric IS DISTINCT FROM x.soil_index
                              OR rd->>'exterior_soil_from' IS DISTINCT FROM 'wear_ledger'),
           count(*) FILTER (WHERE abs(x.soil_index - COALESCE(x.profile_soil, x.soil_index)) > 0.2)
      INTO v_cars, v_bad, v_moved
      FROM (SELECT DISTINCT ON (w.vehicle_id) w.vehicle_id, w.soil_index, p.exterior_soil_level AS profile_soil,
                   public.ottoq_gate_reading(w.vehicle_id, v_run) AS rd
              FROM public.ottoq_vehicle_wear w
              JOIN public.vehicles v ON v.id = w.vehicle_id
              LEFT JOIN public.vehicle_need_profile p ON p.vehicle_id = w.vehicle_id
             WHERE w.sim_run_id = v_run AND w.soil_index IS NOT NULL
               AND COALESCE(v.current_depot_id, v.home_depot_id) = '11111111-1111-1111-1111-111111111111'
             ORDER BY w.vehicle_id, w.updated_at DESC) x;
    IF v_bad > 0 THEN RAISE EXCEPTION '0857 V1: % of % cars read soil other than their wear ledger (run %)', v_bad, v_cars, v_run; END IF;
  END IF;

  SELECT count(*),
         count(*) FILTER (WHERE (public.ottoq_gate_reading(p.vehicle_id, '00000000-0000-0000-0000-000000000857')->>'exterior_soil')::numeric
                                  IS DISTINCT FROM p.exterior_soil_level
                            OR public.ottoq_gate_reading(p.vehicle_id, '00000000-0000-0000-0000-000000000857')->>'exterior_soil_from'
                                  IS DISTINCT FROM 'need_profile')
    INTO v_fallback, v_bad_fallback
    FROM public.vehicle_need_profile p
    JOIN public.vehicles v ON v.id = p.vehicle_id
   WHERE p.exterior_soil_level IS NOT NULL
     AND COALESCE(v.current_depot_id, v.home_depot_id) = '11111111-1111-1111-1111-111111111111';
  IF v_bad_fallback > 0 THEN RAISE EXCEPTION '0857 V2: % of % cars did not fall back to the need profile', v_bad_fallback, v_fallback; END IF;

  INSERT INTO _0857_probe_result VALUES (jsonb_build_object(
    'run', v_run, 'cars_read_from_wear', v_cars, 'cars_whose_reading_moved_more_than_0_2', v_moved,
    'cars_checked_on_fallback', v_fallback));
  RAISE NOTICE '0857 checks: %', (SELECT result FROM _0857_probe_result);
END $v$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0857_the_gate_arch_reads_a_cars_soil_where_the_engine_does_from_the_runs_wear_ledger', false, false,
        'ottoq_gate_reading: exterior_soil from the run''s wear ledger first (as ottoq_observe_asset), the need profile '
        || 'only without one; exterior_soil_from names the source. Checks at apply: '
        || COALESCE((SELECT result::text FROM _0857_probe_result LIMIT 1), 'no result'), now());
COMMIT;

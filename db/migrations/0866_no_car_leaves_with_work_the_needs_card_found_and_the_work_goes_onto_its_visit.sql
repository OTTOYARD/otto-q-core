-- migration-version: 20261206051547
-- migration-name:    0866_no_car_leaves_with_work_the_needs_card_found_and_the_work_goes_onto_its_visit
--
-- 0866  **A car does not leave the depot while its needs card grades a service must-do that no open visit carries, and
--        that work is put on its visit, so the visit machinery does it and the visit holds the car until it is done.**
--
-- WHY (G554, CLAUDE.md rule 9: no car leaves with a service still needed, EVER). public.ottoq_departure_clear is the one
--   departure test (0543): section (2) of the decide tick, ottoq_plan_dispatch_tick, twin.ottoq_sim_dispatch_vehicle,
--   ottoq_v2_apply and the 0544 refusal trigger all read it. It asks whether a service on the car's OPEN VISIT is
--   unfinished. 0845 closed the gap for the two tire jobs only and named the rest: "any must-do the card raises for a car
--   with no visit is invisible to the departure test". Read on 2026-12-06 against the twin depot's newest run (d18e75f2,
--   card clock sim 17:24):
--   (a) the gap is not only cars with no visit. The card and the visit are two sources and they disagree: 17 of 116 cars
--       carry an overdue software update (profile version 2026.26.2) that the twin's observer never raises, because it
--       draws a visit's update from a fleet-wide daily wave (p 0.08). A car with a visit that lacks the atom passes the
--       departure test exactly as a car with no visit does. At that clock the card graded 29 services must-do that no
--       open visit carried: 17 software updates, 7 exterior washes, 5 item retrievals.
--   (b) cars did leave through it. Of that run's 113 cars that left after its start, 17 left still on 2026.26.2 (all 17
--       such cars in the fleet; a done update sets the version to the target, ottoq_wear_mark_serviced), and 5 left with
--       a rider's item reported before they left still pending. Washes are not counted: the observer redraws soil at an
--       arrival, so the soil read after the run does not say what it was at the car's departure.
--   (c) the needs card view cannot be read per car on a tick: it materializes every car (about 291 ms for one car).
--
-- §1 WHAT THIS DOES.
--   public.ottoq_card_work_owed(vehicle, run, clock) -> text[]: the needs card's own must-do rule for its seven
--     non-charge, non-tire services (exterior_wash, interior_deep_clean, sensor_calibration, mechanical_pm, fault_repair,
--     software_update, item_retrieval), read from the car's profile row and its run's wear ledger as the card reads them,
--     less every service already on an open visit of the run (in any status). V2 M2 asserts it agrees with the card on
--     every car at the twin depot. One deliberate difference: mechanical_pm counts the maintenance cycle alone and not
--     brake wear, because no service resets brake wear (G556) and a hold for brake wear alone would never end. G556 stays
--     Chase's question; this file names it and does not answer it.
--   public.ottoq_card_work_mark(run, depot, vehicle, clock, may_open) -> text[]: puts what the helper finds on the car's
--     newest open visit of the run as must-do, not deferrable atoms shaped as the depot's own in-depot atoms
--     (ottoq_add_fault_repair's), lane from service_cadence_policy. An interior deep clean goes on through
--     public.ottoq_cabin_stop_mark (0817), so it is the cleaning arm's at a post, as the card's other deep cleans are.
--     With no open visit and may_open, it opens one (archetype K_needs_card_work, source needs_card_work). Records what it
--     read and wrote on the visit's meta.card_work. Returns the services written.
--   public.ottoq_departure_clear: and the helper finds nothing owed.
--   public.ottoq_departure_open_items (0855): an item card_work_owed per service, so the gate boards say why.
--   twin.ottoq_sim_departure_recheck:
--     (0) once a visit, when its car is charging, the card's work goes on the visit (may_open false), so a software
--         update or an item retrieval runs during the charge, as the visit's own cabin and digital work does;
--     (1) a car staged to leave that is not clear has the card's work put on its visit (may_open true) before its remedy
--         is chosen. Service-bay work: need_service. Wash or detail work: need_deploy. In-place work (cabin, digital) is
--         done where the car stands by the visit starter, as the recheck has always left it.
--     Every car written is named in the twin.departure_recheck event.
--   Nothing a car needs is skipped, and no car is released with a need open (9). No setting, no dial (10, 12). No
--   ceiling (13). No owner's car moves in any line: the work joins the car's own visit (14). Service-bay visits (15): at
--   the clock read, the card graded no service-bay work that no visit carried.
--
-- §2 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the three bodies (md5
--   of prosrc, as 0845 and 0855 left them). P2 once. V1 each anchor matched once; each function is stored as patched, and
--   with its patches reversed is its snapshot. V2 a probe, rolled back, on the run and clock the needs card reads (the
--   twin depot's newest finished run): six cars with nothing owed but what each is given, charged, no exception, no owner
--   hold. A owes a software update, B an exterior wash, C a fault repair (worst severity 2), D an item retrieval and has
--   an open visit, E nothing; A to E staged for departure, A, B, C, E with no visit. F charges on an open visit and owes
--   a software update. V2a before the patches, V2b after:
--     M1 departure_clear: A to E clear before (the defect); after, A to D held, E clear.
--     M2 the helper agrees with the needs card on every car at the depot (brake-only maintenance set aside and counted).
--     M3 the recheck: before, nothing moves and no visit changes. After, A stays staged with a software update on a new
--        needs_card_work visit, B goes to need_deploy with a wash on its visit, C to need_service with a fault repair, D
--        stays staged with an item retrieval on its own visit (no second visit), E as it was.
--     M4 section (0): after, F's visit carries the update and meta.card_work; before, it is unchanged.
--     M5 departure_open_items is empty exactly where departure_clear is true, on every car at the depot, and names A's
--        update as card_work_owed.
--     M6 the starter, the run marked running: after, A's update is under way.
--     M7 a second recheck writes nothing more: one atom per service, one needs_card_work visit for A.
--
-- §3 CLASSIFICATION. forces_recert TRUE: departures, visits and dwell change. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 05:15:47 UTC (11:15 PM CT on 2026-12-05), ledger 20261206051547, through apply_migration, on the
--   first send. No run was live. A dry run of the same statements, ending in a raise that rolled everything back, ran
--   first, on run d18e75f2's clock. Before the patches A to E were clear to leave, the recheck moved nothing, F's visit
--   held only its charge, and departure_open_items agreed with departure_clear on every car. After: A to D held and E
--   clear; the helper agreed with the needs card on all 116 cars (32 services owed with the probe's cars counted:
--   18 software updates, 7 exterior washes, 6 item retrievals, 1 fault repair; 0 brake-only); A stayed staged with its
--   update on one needs_card_work visit, B went to need_deploy with a wash, C to need_service with a fault repair, D
--   stayed staged with an item retrieval on its own visit and no second visit, E as it was, F's visit took the update
--   and meta.card_work; the starter put A's update and D's retrieval under way; a second recheck wrote nothing more.
--   The apply's own V2a and V2b passed. The ledger holds this whole file byte for byte as committed before this note
--   (md5 0ba972bf0d3f6e939b1df50837561b92). Read after the apply, md5(prosrc):
--   public.ottoq_departure_clear 01df6c1d11252c490dc184f7ffe4c946 (was 55eb702247598a5c68353c42c7279cd0),
--   public.ottoq_departure_open_items febdbdd33e9d9ba19ec815237f081e9f (was 590c488e178f37fe7288c66c015ed0b1),
--   twin.ottoq_sim_departure_recheck 0c0b2cf76c96e72153c9292a91bc995e (was ec37116e43fd821d81e8cf567efd0101), and the
--   new public.ottoq_card_work_owed 987840f2f440d515e69a0784b82593fc (postgres, service_role, authenticated) and
--   public.ottoq_card_work_mark 0392ab0fac8fa417082c194b9c8b9437 (postgres, service_role).
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0866_pre'; DROP FUNCTION
--   public.ottoq_card_work_mark(uuid, uuid, uuid, timestamptz, boolean); DROP FUNCTION
--   public.ottoq_card_work_owed(uuid, uuid, timestamptz); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0866_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0866 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0866 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)'))
     IS DISTINCT FROM '55eb702247598a5c68353c42c7279cd0' THEN
    RAISE EXCEPTION '0866 P1: public.ottoq_departure_clear is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)'))
     IS DISTINCT FROM '590c488e178f37fe7288c66c015ed0b1' THEN
    RAISE EXCEPTION '0866 P1: public.ottoq_departure_open_items is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)'))
     IS DISTINCT FROM 'ec37116e43fd821d81e8cf567efd0101' THEN
    RAISE EXCEPTION '0866 P1: twin.ottoq_sim_departure_recheck is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_card_work_owed(uuid,uuid,timestamptz)') IS NOT NULL
     OR to_regprocedure('public.ottoq_card_work_mark(uuid,uuid,uuid,timestamptz,boolean)') IS NOT NULL
     OR EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0866_%') THEN
    RAISE EXCEPTION '0866 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0866_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)',
                    'public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)',
                    'twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)']) AS f;

-- §1 the needs card's must-do rule for its seven non-charge, non-tire services, less what an open visit carries
CREATE FUNCTION public.ottoq_card_work_owed(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamptz) RETURNS text[]
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0866 (CLAUDE.md rule 9, G554): the services public.ottoq_vehicle_needs_card grades must-do for the car at p_clock,
  -- of the seven it raises that are neither the charge nor a tire job (0845), read as the card reads them (the profile
  -- row, and the run's wear ledger for calibration hours and maintenance km, 0847), less every service already on an
  -- open visit of the run, in any status. The card view materializes every car; this reads one. 0866 V2 M2 asserts the
  -- two agree on every car at the twin depot. mechanical_pm reads the maintenance cycle alone, not brake wear (G556).
  WITH b AS (
    SELECT p.vehicle_id, p.exterior_soil_level, p.cabin_condition, p.last_wash_at, p.wash_interval_h,
           p.last_deep_clean_at, p.deep_clean_interval_h, p.calib_interval_h, p.last_calibration_at, p.sensor_health_pct,
           p.software_version, p.sw_target_version, p.odometer_km, p.pm_interval_km, p.km_at_last_pm,
           p.worst_fault_severity, p.item_retrieval_pending,
           w.drive_hours_total AS w_h, w.hours_at_last_calibration AS w_h_cal,
           w.drive_km_total AS w_km, w.km_at_last_pm AS w_km_pm,
           NULLIF(v.config ->> 'calib_interval_h', '')::numeric AS cfg_calib_h,
           NULLIF(v.config ->> 'pm_interval_km', '')::numeric AS cfg_pm_km
      FROM public.vehicle_need_profile p
      JOIN public.vehicles v ON v.id = p.vehicle_id
      LEFT JOIN public.ottoq_vehicle_wear w ON w.vehicle_id = p.vehicle_id AND w.sim_run_id = p_sim_run_id
     WHERE p.vehicle_id = p_vehicle_id
  ), r AS (
    SELECT b.*,
           round(EXTRACT(epoch FROM p_clock - b.last_wash_at) / 3600.0 / NULLIF(b.wash_interval_h, 0::numeric), 3) AS wash_ratio,
           round(EXTRACT(epoch FROM p_clock - b.last_deep_clean_at) / 3600.0 / NULLIF(b.deep_clean_interval_h, 0::numeric), 3) AS deep_ratio,
           round(CASE WHEN b.w_h IS NOT NULL
                      THEN (b.w_h - COALESCE(b.w_h_cal, 0::numeric)) / NULLIF(COALESCE(b.cfg_calib_h, b.calib_interval_h), 0::numeric)
                      ELSE EXTRACT(epoch FROM p_clock - b.last_calibration_at) / 3600.0 / NULLIF(b.calib_interval_h, 0::numeric) END, 3) AS calib_ratio,
           round(CASE WHEN b.w_km IS NOT NULL
                      THEN (b.w_km - COALESCE(b.w_km_pm, 0::numeric)) / NULLIF(COALESCE(b.cfg_pm_km, b.pm_interval_km), 0::numeric)
                      ELSE GREATEST(0::numeric, b.odometer_km - COALESCE(b.km_at_last_pm, 0::numeric)) / NULLIF(b.pm_interval_km, 0::numeric) END, 3) AS pm_ratio
      FROM b
  ), c AS (
    SELECT x.svc
      FROM r CROSS JOIN LATERAL (VALUES
        ('exterior_wash',
         public.ottoq_urgency_max(public.ottoq_service_urgency('exterior_wash', r.wash_ratio),
           CASE WHEN r.exterior_soil_level >= 0.85 THEN 'overdue' WHEN r.exterior_soil_level >= 0.65 THEN 'due'
                WHEN r.exterior_soil_level >= 0.45 THEN 'due_soon' ELSE 'ok' END), true),
        ('interior_deep_clean',
         public.ottoq_urgency_max(public.ottoq_service_urgency('interior_deep_clean', r.deep_ratio),
           CASE WHEN r.cabin_condition = 'biohazard' THEN 'critical' WHEN r.cabin_condition = 'soiled' THEN 'overdue'
                WHEN r.cabin_condition = 'light_litter' THEN 'due_soon' ELSE 'ok' END), true),
        ('sensor_calibration',
         public.ottoq_urgency_max(public.ottoq_service_urgency('sensor_calibration', r.calib_ratio),
           CASE WHEN r.sensor_health_pct < 89::numeric THEN 'due' WHEN r.sensor_health_pct < 91::numeric THEN 'due_soon'
                ELSE 'ok' END), true),
        -- the preventive-maintenance cycle alone: no service resets brake wear (G556), so a hold for it would never end
        ('mechanical_pm', public.ottoq_service_urgency('mechanical_pm', r.pm_ratio), true),
        ('fault_repair',
         public.ottoq_service_urgency('fault_repair',
           CASE WHEN r.worst_fault_severity = 1 THEN 2.00 WHEN r.worst_fault_severity <= 3 THEN 1.30
                WHEN r.worst_fault_severity <= 5 THEN 0.80 ELSE 0.00 END),
         COALESCE(r.worst_fault_severity::integer, 99) <= 3),
        ('software_update',
         public.ottoq_service_urgency('software_update',
           CASE WHEN NOT r.software_version IS DISTINCT FROM r.sw_target_version THEN 0.00
                WHEN r.software_version = '2026.26.2' THEN 1.30 ELSE 0.80 END),
         r.software_version IS DISTINCT FROM r.sw_target_version),
        ('item_retrieval', CASE WHEN r.item_retrieval_pending THEN 'due' ELSE 'ok' END, r.item_retrieval_pending)
      ) x(svc, urg, applies)
     WHERE x.applies AND public.ottoq_service_must_do(x.svc, x.urg)
  )
  SELECT COALESCE(array_agg(c.svc ORDER BY c.svc), '{}'::text[])
    FROM c
   WHERE NOT EXISTS (
           SELECT 1
             FROM public.ottoq_visit_needs vn
             CROSS JOIN LATERAL jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
            WHERE vn.vehicle_id = p_vehicle_id AND vn.status IN ('open', 'in_progress')
              AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
              AND a->>'svc' = c.svc)
$f$;
COMMENT ON FUNCTION public.ottoq_card_work_owed(uuid, uuid, timestamptz) IS
  '0866: the services the needs card grades must-do for the car at the clock (of the seven that are neither the charge '
  'nor a tire job) that no open visit of the run carries. Read by ottoq_departure_clear, ottoq_departure_open_items and '
  'ottoq_card_work_mark. Maintenance counts its cycle alone, not brake wear (G556).';
GRANT EXECUTE ON FUNCTION public.ottoq_card_work_owed(uuid, uuid, timestamptz) TO authenticated;

-- §1 the card's work goes on the car's visit, so the visit machinery does it and the visit holds the car
CREATE FUNCTION public.ottoq_card_work_mark(p_sim_run_id uuid, p_depot uuid, p_vehicle uuid, p_clock timestamptz,
                                            p_may_open boolean) RETURNS text[]
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $f$
DECLARE
  v_owed text[]; v_visit uuid; v_meta jsonb; v_deep uuid; v_key text; r record;
  v_atoms jsonb := '[]'::jsonb; v_written text[] := '{}'::text[];
BEGIN
  -- 0866 (CLAUDE.md rule 9, G554): what public.ottoq_card_work_owed finds goes on the car's newest open visit of the run
  -- (the one the visit starter and the bay exits read) as must-do, not deferrable atoms, shaped as the depot's own
  -- in-depot atoms (ottoq_add_fault_repair, 0555). An interior deep clean goes on through ottoq_cabin_stop_mark (0817),
  -- so the cleaning arm of a post does it. With no open visit, p_may_open opens one whose whole content is the card's
  -- work; without it nothing is written. A visit read is stamped in meta.card_work, which the departure recheck's
  -- section (0) reads as "checked". Returns the services written.
  v_owed := public.ottoq_card_work_owed(p_vehicle, p_sim_run_id, p_clock);
  SELECT n.visit_id, n.meta INTO v_visit, v_meta
    FROM public.ottoq_visit_needs n
   WHERE n.vehicle_id = p_vehicle AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
   ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1;

  IF cardinality(v_owed) = 0 OR (v_visit IS NULL AND NOT p_may_open) THEN
    IF v_visit IS NOT NULL AND NOT (COALESCE(v_meta, '{}'::jsonb) ? 'card_work') THEN
      UPDATE public.ottoq_visit_needs
         SET meta = COALESCE(meta, '{}'::jsonb) || jsonb_build_object('card_work',
               jsonb_build_object('at', p_clock, 'owed', to_jsonb(v_owed), 'written', '[]'::jsonb))
       WHERE visit_id = v_visit;
    END IF;
    RETURN '{}'::text[];
  END IF;

  FOR r IN SELECT o.svc, cp.lane, GREATEST(1, round(COALESCE(cp.est_min_default, 10)))::int AS est
             FROM unnest(v_owed) AS o(svc)
             JOIN public.service_cadence_policy cp ON cp.svc = o.svc AND cp.is_active
            WHERE o.svc <> 'interior_deep_clean'
            ORDER BY cp.sequence_order, o.svc
  LOOP
    v_atoms := v_atoms || jsonb_build_array(
      jsonb_build_object(
        'svc', r.svc, 'must_do', true, 'deferrable', false, 'est_min', r.est, 'status', 'pending',
        'concurrency', CASE WHEN r.lane IN ('wash_bay', 'detail', 'service_bay') THEN 'bay' ELSE r.lane END,
        'carryover_eligible', false, 'raised_in_depot', true, 'raised_by', 'needs_card',
        'why', format('The needs card grades %s must-do and no open visit carried it, so OTTO-Q put it on the visit. '
                      || 'The car does not leave until it is done (CLAUDE.md rule 9, 0866).', replace(r.svc, '_', ' ')))
      || CASE WHEN r.lane IN ('wash_bay', 'service_bay') THEN jsonb_build_object('requires_bay', r.lane) ELSE '{}'::jsonb END
      || CASE r.svc WHEN 'software_update'    THEN jsonb_build_object('blocks_dispatch_while_running', true)
                    WHEN 'item_retrieval'     THEN jsonb_build_object('confirm_required', false, 'confidence', 1)
                    WHEN 'sensor_calibration' THEN jsonb_build_object('interval_due', true)
                    WHEN 'mechanical_pm'      THEN jsonb_build_object('interval_due', true)
                    ELSE '{}'::jsonb END);
    v_written := v_written || r.svc;
  END LOOP;

  IF jsonb_array_length(v_atoms) > 0 THEN
    IF v_visit IS NOT NULL THEN
      UPDATE public.ottoq_visit_needs SET atoms = COALESCE(atoms, '[]'::jsonb) || v_atoms WHERE visit_id = v_visit;
    ELSE
      -- no open visit in the run (a car on the depot when its run began, or one whose visit has closed): open one
      v_key := p_vehicle::text || ':nc:' || to_char(p_clock AT TIME ZONE 'UTC', 'YYYYMMDDHH24MISS');
      INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                            atoms, status, source, meta)
      VALUES (p_vehicle, p_sim_run_id, p_depot, p_clock, v_key, 'K_needs_card_work', 'standard', v_atoms, 'open',
              'needs_card_work', jsonb_build_object('generator', 'ottoq_card_work_mark'))
      ON CONFLICT (vehicle_id, visit_key, (COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)))
      DO UPDATE SET atoms = EXCLUDED.atoms, status = 'open', meta = EXCLUDED.meta
      RETURNING visit_id INTO v_visit;
    END IF;
  END IF;

  IF 'interior_deep_clean' = ANY (v_owed) THEN
    v_deep := public.ottoq_cabin_stop_mark(p_sim_run_id, p_depot, p_vehicle, p_clock, NULL);
    IF v_deep IS NOT NULL THEN
      v_written := v_written || 'interior_deep_clean'::text;
      v_visit := COALESCE(v_visit, v_deep);
    END IF;
  END IF;

  IF v_visit IS NOT NULL THEN
    UPDATE public.ottoq_visit_needs
       SET meta = COALESCE(meta, '{}'::jsonb) || jsonb_build_object('card_work',
             jsonb_build_object('at', p_clock, 'owed', to_jsonb(v_owed), 'written', to_jsonb(v_written)))
     WHERE visit_id = v_visit;
  END IF;
  RETURN v_written;
END;
$f$;
COMMENT ON FUNCTION public.ottoq_card_work_mark(uuid, uuid, uuid, timestamptz, boolean) IS
  '0866: puts the needs card''s must-do work that no open visit carries on the car''s newest open visit of the run (or, '
  'with may_open, on a new needs_card_work visit). Called by the departure recheck. Returns the services written.';

CREATE TEMP TABLE _0866_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0866_patch VALUES
('public.ottoq_departure_clear(uuid,uuid,timestamptz,boolean)', 1,
$o$     AND NOT public.ottoq_tire_job_owed(v.id, p_clock)$o$,
$n$     AND NOT public.ottoq_tire_job_owed(v.id, p_clock)
     -- 0866 (rule 9, G554): and the needs card grades no other service must-do that no open visit carries. A car on
     -- the depot when its run began has no visit, and a visit need not carry every must-do the card raises (a software
     -- update the observer's daily wave never drew), so a car could leave with one open. The departure recheck puts the
     -- work on the visit, which then holds the car until it is done.
     AND cardinality(public.ottoq_card_work_owed(v.id, p_sim_run_id, p_clock)) = 0$n$),
('public.ottoq_departure_open_items(uuid,uuid,timestamptz,boolean)', 1,
$o$    UNION ALL
    SELECT 6, jsonb_build_object('kind', 'repair_needs_green_light'$o$,
$n$    UNION ALL
    -- 0866 (G554): a service the needs card grades must-do that no open visit carries, one item a service
    SELECT 6, jsonb_build_object('kind', 'card_work_owed', 'svc', s.svc)
      FROM unnest(public.ottoq_card_work_owed(p_vehicle_id, p_sim_run_id, p_clock)) AS s(svc)
    UNION ALL
    SELECT 7, jsonb_build_object('kind', 'repair_needs_green_light'$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 1,
$o$DECLARE v_rec record; v_remedy text; v_n int := 0; v_back int := 0;$o$,
$n$DECLARE v_rec record; v_remedy text; v_n int := 0; v_back int := 0;
        v_rec0 record; v_card text[]; v_card_n int := 0; v_early int := 0; v_card_cars jsonb := '[]'::jsonb;   -- 0866$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 2,
$o$BEGIN
  -- 0543 (CLAUDE.md rule 9). (1) A car in staged_for_departure$o$,
$n$BEGIN
  -- 0866 (CLAUDE.md rule 9, G554). (0) Once a visit, when its car is charging, the needs card's must-do work that the
  -- visit does not carry goes on it (public.ottoq_card_work_mark, opening no visit), so a software update or an item
  -- retrieval runs during the charge, as the visit's own digital and cabin work does, and the visit holds the car until
  -- it is done. A visit read is stamped in meta.card_work and not read here again. The departure test reads the card as
  -- well, so a must-do the card raises later in the visit, or for a car with no visit, still holds the car, and (1) below
  -- puts that work on a visit.
  FOR v_rec0 IN
    SELECT v.id
      FROM vehicles v
      JOIN LATERAL (SELECT n.meta FROM ottoq_visit_needs n
                     WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
                     ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1) vn ON true
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state IN ('charging_dcfc', 'charging_l2')
       AND NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'card_work')
     ORDER BY v.id
  LOOP
    v_card := public.ottoq_card_work_mark(p_sim_run_id, p_depot_id, v_rec0.id, p_sim_clock_now, false);
    IF cardinality(v_card) > 0 THEN
      v_early := v_early + 1;
      v_card_cars := v_card_cars || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec0.id,
                       'svcs', to_jsonb(v_card), 'when', 'charging'));
    END IF;
  END LOOP;

  -- 0543 (CLAUDE.md rule 9). (1) A car in staged_for_departure$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 3,
$o$  LOOP
    v_remedy := CASE$o$,
$n$  LOOP
    -- 0866 (rule 9, G554): the needs card's must-do work that no open visit carries goes on the visit first (a visit is
    -- opened for a car with none), so the visit machinery does it and the visit holds the car: in-place work (a software
    -- update, an item retrieval) where the car stands, as below; bay work through the remedies below.
    v_card := public.ottoq_card_work_mark(p_sim_run_id, p_depot_id, v_rec.id, p_sim_clock_now, true);
    IF cardinality(v_card) > 0 THEN
      v_card_n := v_card_n + 1;
      v_card_cars := v_card_cars || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec.id,
                       'svcs', to_jsonb(v_card), 'when', 'staged'));
    END IF;
    v_remedy := CASE$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 4,
$o$                  WHEN public.ottoq_tire_job_owed(v_rec.id, p_sim_clock_now)        THEN 'need_service'
                  ELSE NULL END;$o$,
$n$                  WHEN public.ottoq_tire_job_owed(v_rec.id, p_sim_clock_now)        THEN 'need_service'
                  -- 0866 (G554): the needs card's bay work just put on the visit, as the visit's own bay work above
                  WHEN EXISTS (SELECT 1 FROM service_cadence_policy cp
                                WHERE cp.svc = ANY (v_card) AND cp.is_active AND cp.lane = 'service_bay')
                                                                                    THEN 'need_service'
                  WHEN EXISTS (SELECT 1 FROM service_cadence_policy cp
                                WHERE cp.svc = ANY (v_card) AND cp.is_active AND cp.lane IN ('wash_bay', 'detail'))
                                                                                    THEN 'need_deploy'
                  ELSE NULL END;$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 5,
$o$                         'at', p_sim_clock_now, 'run', p_sim_run_id, 'remedy', v_remedy,$o$,
$n$                         'at', p_sim_clock_now, 'run', p_sim_run_id, 'remedy', v_remedy,
                         'card_work', to_jsonb(v_card),$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 6,
$o$    v_moved := v_moved || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec.id, 'remedy', v_remedy,$o$,
$n$    v_moved := v_moved || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec.id, 'remedy', v_remedy,
                 'card_work', to_jsonb(v_card),$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 7,
$o$  IF v_n + v_back > 0 THEN$o$,
$n$  IF v_n + v_back + v_card_n + v_early > 0 THEN$n$),
('twin.ottoq_sim_departure_recheck(uuid,timestamptz,uuid)', 8,
$o$      p_payload := jsonb_build_object('rerouted', v_n, 'cars', v_moved,$o$,
$n$      p_payload := jsonb_build_object('rerouted', v_n, 'cars', v_moved,
        'card_work_staged', v_card_n, 'card_work_charging', v_early, 'card_work_cars', v_card_cars,$n$);

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0866_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_newest uuid; v_cars uuid[];
  v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_e uuid; v_f uuid; v_r jsonb := '{}'::jsonb; v_detail text;
BEGIN
  -- the run and clock the needs card reads, which must be the twin depot's newest run (finished: P0)
  SELECT c.run_id, c.sim_clock INTO v_run, v_clock FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot LIMIT 1;
  SELECT r.sim_run_id INTO v_newest FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL OR v_run IS DISTINCT FROM v_newest THEN
    RAISE EXCEPTION '0866 V2: the needs card does not read the twin depot''s newest run';
  END IF;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_cars FROM (
    SELECT v.id FROM public.vehicles v
     WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 6) s;
  v_a := v_cars[1]; v_b := v_cars[2]; v_c := v_cars[3]; v_d := v_cars[4]; v_e := v_cars[5]; v_f := v_cars[6];
  IF v_f IS NULL THEN RAISE EXCEPTION '0866 V2: not enough cars to probe with'; END IF;
  BEGIN
    -- nothing owed but what each car is given: A a software update, B an exterior wash, C a fault repair, D an item
    -- retrieval, E nothing, F a software update
    UPDATE public.vehicle_need_profile
       SET tire_tread_mm = 6.0, last_tire_rotation_at = v_clock - interval '10 days',
           km_at_last_pm = odometer_km, brake_wear_pct = 10, last_calibration_at = v_clock, sensor_health_pct = 99,
           worst_fault_severity = CASE WHEN vehicle_id = v_c THEN 2 ELSE 99 END,
           open_fault_codes = CASE WHEN vehicle_id = v_c THEN '{B1234}'::text[] ELSE '{}'::text[] END,
           exterior_soil_level = CASE WHEN vehicle_id = v_b THEN 0.9 ELSE 0 END, cabin_condition = 'clean',
           last_wash_at = v_clock, last_deep_clean_at = v_clock,
           software_version = CASE WHEN vehicle_id IN (v_a, v_f) THEN '2026.26.2' ELSE sw_target_version END,
           sw_target_version = CASE WHEN vehicle_id IN (v_a, v_f) THEN '2026.32.4' ELSE sw_target_version END,
           item_retrieval_pending = (vehicle_id = v_d)
     WHERE vehicle_id = ANY (v_cars);
    UPDATE public.ottoq_vehicle_wear SET km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total
     WHERE vehicle_id = ANY (v_cars) AND sim_run_id = v_run;
    UPDATE public.ottoq_visit_needs SET status = 'complete' WHERE vehicle_id = ANY (v_cars) AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_stall_bookings SET state = 'released'
     WHERE vehicle_id = ANY (v_cars) AND sim_run_id = v_run AND state IN ('held', 'active', 'interrupted');
    UPDATE public.vehicles
       SET current_soc = 100,
           current_state = CASE WHEN id = v_f THEN 'charging_dcfc' ELSE 'staged_for_departure' END::vehicle_state,
           last_state_change = v_clock - interval '30 minutes',
           config = (COALESCE(config, '{}'::jsonb) - 'exception' - 'deploy_gate' - 'departure_hold' - 'flagged_issue'
                     - 'flagged_issue_type' - 'bay_need' - 'service_ends_at') || '{"svc_step": "ready"}'::jsonb
     WHERE id = ANY (v_cars);
    -- D's open visit, its charge done; F's, its charge under way
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    VALUES (v_d, v_run, c_depot, v_clock - interval '2 hours', v_d::text || ':0866probe', 'std_mixed', 'standard',
            '[{"svc": "charge", "must_do": true, "deferrable": false, "est_min": 40, "concurrency": "anchor", "status": "done"}]'::jsonb,
            'in_progress', 'twin_generator', '{}'::jsonb),
           (v_f, v_run, c_depot, v_clock - interval '1 hour', v_f::text || ':0866probe', 'std_mixed', 'standard',
            '[{"svc": "charge", "must_do": true, "deferrable": false, "est_min": 40, "concurrency": "anchor", "status": "in_progress"}]'::jsonb,
            'in_progress', 'twin_generator', '{}'::jsonb);

    -- M1 the departure test
    v_r := v_r || jsonb_build_object('m1', jsonb_build_object(
             'a', public.ottoq_departure_clear(v_a, v_run, v_clock, true),
             'b', public.ottoq_departure_clear(v_b, v_run, v_clock, true),
             'c', public.ottoq_departure_clear(v_c, v_run, v_clock, true),
             'd', public.ottoq_departure_clear(v_d, v_run, v_clock, true),
             'e', public.ottoq_departure_clear(v_e, v_run, v_clock, true)));

    -- M2 the helper against the needs card, on every car at the depot
    v_r := v_r || jsonb_build_object('m2', (
      WITH k AS (
        SELECT c.vehicle_id,
               ARRAY(SELECT s FROM unnest(COALESCE(c.must_do_now, '{}'::text[])) s
                      WHERE s IN ('exterior_wash', 'interior_deep_clean', 'sensor_calibration', 'mechanical_pm',
                                  'fault_repair', 'software_update', 'item_retrieval')
                        AND NOT (s = 'mechanical_pm' AND NOT public.ottoq_service_must_do('mechanical_pm', c.pm_urgency))
                        AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn
                                          CROSS JOIN LATERAL jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
                                         WHERE vn.vehicle_id = c.vehicle_id AND vn.sim_run_id = c.run_id
                                           AND vn.status IN ('open', 'in_progress') AND a->>'svc' = s)
                      ORDER BY s) AS card_owed,
               public.ottoq_card_work_owed(c.vehicle_id, c.run_id, c.sim_clock) AS helper_owed,
               ('mechanical_pm' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
                AND NOT public.ottoq_service_must_do('mechanical_pm', c.pm_urgency)) AS brake_only
          FROM public.ottoq_vehicle_needs_card c
         WHERE c.depot_id = c_depot)
      SELECT jsonb_build_object(
               'cars', count(*), 'owed', COALESCE(sum(cardinality(k.helper_owed)), 0),
               'brake_only', count(*) FILTER (WHERE k.brake_only),
               'disagree', count(*) FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed),
               'disagreeing', COALESCE(jsonb_agg(jsonb_build_object('car', k.vehicle_id, 'card', k.card_owed,
                                                                    'helper', k.helper_owed))
                                FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed), '[]'::jsonb),
               'by_svc', (SELECT COALESCE(jsonb_object_agg(z.s, z.n), '{}'::jsonb)
                            FROM (SELECT s, count(*) AS n FROM k k2, unnest(k2.helper_owed) s GROUP BY s) z),
               'probe_cars', jsonb_object_agg(k.vehicle_id, k.helper_owed) FILTER (WHERE k.vehicle_id = ANY (v_cars)))
        FROM k));

    -- M5 the gate board's reasons against the departure test, on every car at the depot
    v_r := v_r || jsonb_build_object('m5', (
      SELECT jsonb_build_object(
               'cars', count(*),
               'disagree', count(*) FILTER (WHERE (public.ottoq_departure_open_items(v.id, v_run, v_clock, true) = '[]'::jsonb)
                                           IS DISTINCT FROM COALESCE(public.ottoq_departure_clear(v.id, v_run, v_clock, true), false)),
               'a_items', public.ottoq_departure_open_items(v_a, v_run, v_clock, true))
        FROM public.vehicles v WHERE v.home_depot_id = c_depot AND v.category = 'autonomous'));

    -- M3 the departure recheck; M4 section (0) on F
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, c_depot);
    v_r := v_r || jsonb_build_object('m3', (
      SELECT jsonb_object_agg(l.lbl, jsonb_build_object(
               'at', v.current_state::text || '/' || COALESCE(v.config ->> 'svc_step', ''),
               'visits', (SELECT count(*) FROM public.ottoq_visit_needs n
                           WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')),
               'card_visits', (SELECT count(*) FROM public.ottoq_visit_needs n
                                WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                                  AND n.source = 'needs_card_work'),
               'pending', (SELECT COALESCE(jsonb_agg(a->>'svc' ORDER BY a->>'svc'), '[]'::jsonb)
                             FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                            WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                              AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')),
               'card_meta', (SELECT n.meta -> 'card_work' FROM public.ottoq_visit_needs n
                              WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                              ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1)))
        FROM public.vehicles v
        JOIN (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f)) l(lbl, id) ON l.id = v.id));

    -- M7 a second recheck writes nothing more
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, c_depot);
    v_r := v_r || jsonb_build_object('m7', jsonb_build_object(
      'max_per_svc', (SELECT COALESCE(max(z.n), 0) FROM (
                        SELECT n.vehicle_id, a->>'svc' AS svc, count(*) AS n
                          FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                         WHERE n.vehicle_id = ANY (v_cars) AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                         GROUP BY 1, 2) z),
      'a_card_visits', (SELECT count(*) FROM public.ottoq_visit_needs n
                         WHERE n.vehicle_id = v_a AND n.sim_run_id = v_run AND n.source = 'needs_card_work')));

    -- M6 the visit starter, with the run marked running (rolled back with the rest)
    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    PERFORM set_config('search_path', 'twin, ottoq, public, extensions', true);
    PERFORM public.ottoq_start_concurrent_atoms(v_a, v_clock);
    PERFORM public.ottoq_start_concurrent_atoms(v_d, v_clock);
    v_r := v_r || jsonb_build_object('m6', jsonb_build_object(
      'a', (SELECT COALESCE(jsonb_agg(a->>'svc' || ':' || COALESCE(a->>'status', 'pending') ORDER BY a->>'svc'), '[]'::jsonb)
              FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
             WHERE n.vehicle_id = v_a AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')),
      'd', (SELECT COALESCE(jsonb_agg(a->>'svc' || ':' || COALESCE(a->>'status', 'pending') ORDER BY a->>'svc'), '[]'::jsonb)
              FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
             WHERE n.vehicle_id = v_d AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress'))));

    RAISE EXCEPTION USING ERRCODE = 'OQ866', MESSAGE = '0866 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ866' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0866_out (phase text, r jsonb) ON COMMIT DROP;

DO $v2a$
DECLARE v_r jsonb := pg_temp._0866_probe();
BEGIN
  INSERT INTO _0866_out VALUES ('before', v_r);
  IF (v_r -> 'm1') IS DISTINCT FROM '{"a": true, "b": true, "c": true, "d": true, "e": true}'::jsonb THEN
    RAISE EXCEPTION '0866 V2a M1: the departure test did not clear the five staged cars as it was: %', v_r;
  END IF;
  IF COALESCE((v_r #>> '{m2,disagree}')::int, -1) <> 0 OR COALESCE((v_r #>> '{m2,owed}')::int, 0) < 5 THEN
    RAISE EXCEPTION '0866 V2a M2: the helper does not agree with the needs card: %', v_r;
  END IF;
  IF COALESCE((v_r #>> '{m5,disagree}')::int, -1) <> 0 OR (v_r #> '{m5,a_items}') IS DISTINCT FROM '[]'::jsonb THEN
    RAISE EXCEPTION '0866 V2a M5: the gate board''s reasons and the departure test disagree as they were: %', v_r;
  END IF;
  IF (v_r #>> '{m3,a,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #>> '{m3,b,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #>> '{m3,c,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #>> '{m3,d,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #> '{m3,a,pending}') IS DISTINCT FROM '[]'::jsonb OR (v_r #> '{m3,d,pending}') IS DISTINCT FROM '[]'::jsonb
     OR (v_r #> '{m3,f,pending}') IS DISTINCT FROM '["charge"]'::jsonb THEN
    RAISE EXCEPTION '0866 V2a M3/M4: the recheck moved a car or wrote a visit as it was: %', v_r;
  END IF;
  RAISE NOTICE '0866 V2a (before): %', v_r;
END $v2a$;

DO $patch$
DECLARE f text; p record; v_def text; v_rev text; n int;
BEGIN
  FOR f IN SELECT DISTINCT fn FROM _0866_patch ORDER BY fn LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0866_patch WHERE fn = f ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0866 V1: anchor % in % matches % times, not 1', p.ord, f, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(f)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0866 V1: % is not stored as patched', f;
    END IF;
    v_rev := v_def;
    FOR p IN SELECT * FROM _0866_patch WHERE fn = f ORDER BY ord DESC LOOP
      v_rev := replace(v_rev, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_rev) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0866_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0866 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $v2b$
DECLARE v_r jsonb := pg_temp._0866_probe();
BEGIN
  INSERT INTO _0866_out VALUES ('after', v_r);
  IF (v_r -> 'm1') IS DISTINCT FROM '{"a": false, "b": false, "c": false, "d": false, "e": true}'::jsonb THEN
    RAISE EXCEPTION '0866 V2b M1: A to D are not held at departure, or E is: %', v_r;
  END IF;
  IF COALESCE((v_r #>> '{m2,disagree}')::int, -1) <> 0 THEN
    RAISE EXCEPTION '0866 V2b M2: the helper does not agree with the needs card: %', v_r;
  END IF;
  IF COALESCE((v_r #>> '{m5,disagree}')::int, -1) <> 0
     OR NOT ((v_r #> '{m5,a_items}') @> '[{"kind": "card_work_owed", "svc": "software_update"}]'::jsonb) THEN
    RAISE EXCEPTION '0866 V2b M5: the gate board''s reasons disagree with the departure test, or do not name A''s update: %', v_r;
  END IF;
  IF (v_r #>> '{m3,a,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #> '{m3,a,pending}') IS DISTINCT FROM '["software_update"]'::jsonb
     OR (v_r #>> '{m3,a,card_visits}') IS DISTINCT FROM '1'
     OR (v_r #>> '{m3,b,at}') IS DISTINCT FROM 'staged_awaiting_service/need_deploy'
     OR (v_r #> '{m3,b,pending}') IS DISTINCT FROM '["exterior_wash"]'::jsonb
     OR (v_r #>> '{m3,c,at}') IS DISTINCT FROM 'staged_awaiting_service/need_service'
     OR (v_r #> '{m3,c,pending}') IS DISTINCT FROM '["fault_repair"]'::jsonb
     OR (v_r #>> '{m3,d,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #> '{m3,d,pending}') IS DISTINCT FROM '["item_retrieval"]'::jsonb
     OR (v_r #>> '{m3,d,visits}') IS DISTINCT FROM '1' OR (v_r #>> '{m3,d,card_visits}') IS DISTINCT FROM '0'
     OR (v_r #>> '{m3,e,at}') IS DISTINCT FROM 'staged_for_departure/ready'
     OR (v_r #> '{m3,e,pending}') IS DISTINCT FROM '[]'::jsonb THEN
    RAISE EXCEPTION '0866 V2b M3: the recheck did not put each car''s card work on its visit and route it: %', v_r;
  END IF;
  IF (v_r #> '{m3,f,pending}') IS DISTINCT FROM '["charge", "software_update"]'::jsonb
     OR (v_r #> '{m3,f,card_meta}') IS NULL THEN
    RAISE EXCEPTION '0866 V2b M4: section (0) did not put the charging car''s update on its visit: %', v_r;
  END IF;
  IF COALESCE((v_r #>> '{m7,max_per_svc}')::int, -1) <> 1 OR COALESCE((v_r #>> '{m7,a_card_visits}')::int, -1) <> 1 THEN
    RAISE EXCEPTION '0866 V2b M7: a second recheck wrote the card''s work again: %', v_r;
  END IF;
  IF NOT ((v_r #> '{m6,a}') @> '["software_update:in_progress"]'::jsonb) THEN
    RAISE EXCEPTION '0866 V2b M6: the starter did not start A''s update: %', v_r;
  END IF;
  RAISE NOTICE '0866 V2b (after): %', v_r;
END $v2b$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0866_no_car_leaves_with_work_the_needs_card_found_and_the_work_goes_onto_its_visit', true, false,
        'A car whose needs card grades a service must-do that no open visit carries is not departure-clear; the departure '
        || 'recheck puts that work on its visit (a new needs_card_work visit for a car with none), so the visit starter '
        || 'and the bay doors do it, and puts it on a charging car''s visit once a visit. Before, the departure test read '
        || 'only the visit, and 17 cars carried an overdue software update their visits never drew (G554). New helpers '
        || 'public.ottoq_card_work_owed and public.ottoq_card_work_mark. Pre-image 0866_pre.', now());
COMMIT;

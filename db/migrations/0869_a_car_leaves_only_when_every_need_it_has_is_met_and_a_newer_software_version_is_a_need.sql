-- migration-version: 20261206172304
-- migration-name:    0869_a_car_leaves_only_when_every_need_it_has_is_met_and_a_newer_software_version_is_a_need
--
-- 0869  **A car does not leave the depot with a need the needs card has found: a service is must-do once it is due,
--        not only once it is overdue or critical, and a newer software version for the car is a need. The twin raises
--        a car's software update from the car's own version.**
--
-- WHY (G565, CLAUDE.md rule 9). Chase, 2026-12-06, received before 10:59:57 AM CT, when it was read: "if a
--   car/vehicle/asset has a need, it should never leave a depot without it being addressed first. OTTO-Q should idenify
--   and orchestrate that." That answers G565: on run 818f096f, 12 cars left on 2026.28.9 with 2026.31.4 their target,
--   because the needs card graded a software update must-do only once it was overdue (two versions behind). The same
--   gap is in four more of the card's services, whose must-do line is past the point where the card itself grades the
--   service due (service_cadence_policy.must_do_at, read 2026-12-06 17:10 UTC):
--     exterior_wash        overdue   (1.25 of its interval, or soil 0.85)  graded due at 1.00 or soil 0.65
--     interior_deep_clean  overdue   (1.08, or a soiled cabin)             due at 1.00
--     mechanical_pm        critical  (1.40 of its km)                      due at 1.00
--     sensor_calibration   critical  (1.45 of its driving hours)           due at 1.00
--     software_update      overdue   (version 2026.26.2)                   any version behind the car's target
--   A due service is a need now, not a forecast: its interval has passed or the car's condition has crossed its line.
--   Read on the twin depot's newest run (b7f4f22f, card clock sim 15:29), the card graded 22 washes, 2 deep cleans, 1
--   maintenance and 27 software updates due or behind that no rule held a car for. (due_soon stays a forecast and holds
--   nothing.) Separately, the twin's arrival observer drew a visit's update from a fleet-wide daily wave (p 0.08), the
--   same for every car on a day, not from the car's version, so a visit carried an update for a car that needed none
--   and none for a car that did.
--
-- §1 WHAT THIS DOES.
--   (a) service_cadence_policy.must_do_at: exterior_wash, interior_deep_clean, mechanical_pm and sensor_calibration
--       become 'due'; software_update becomes 'always', so it is must-do exactly where the card's own gate for it holds
--       (sw_behind: the version is not the car's target). The card's graded columns are not changed: overall_urgency
--       (read by the decide tick and the inspection seam) and every *_urgency read as before.
--   (b) Two of the card's signals cannot be cleared by any service in the twin, and stay at the line they had:
--       - sensor health under 89% grades calibration due, and nothing raises sensor health (G559): a hold for it would
--         send the car to a service bay at every stay and never end. It was never a must-do (its highest grade is due
--         and the line was critical). Calibration is must-do on its own interval.
--       - brake wear grades maintenance due at 80% and critical at 82%, and no service resets brake wear (G556).
--         Maintenance is must-do on its km cycle, and on brake wear only at critical, as before.
--       public.ottoq_vehicle_needs_card's must-do test, public.ottoq_card_work_owed and public.ottoq_apply_need_escalation
--       read these two the same way. Calibration from sensor health and maintenance from brake wear at 80-82% stay on the
--       card's deferrable_now list, where a person sees them.
--   (c) public.ottoq_apply_need_escalation promotes a software update on a visit only for a car behind its target.
--   (d) twin.ottoq_sim_observe_asset: ota_pending is the car's own version against its target, as the production
--       observer (ottoq.ottoq_observe_asset) has always read it. A behind car's update goes on its visit at the gate and
--       runs during the charge (digital, in place, no technician). The plan's ota_wave_daily_p is no longer read. The
--       twin's draws are stateless (a hash of seed and salt), so dropping one changes no other draw.
--   The orchestration is 0866's and 0543's, unchanged: the departure test holds a car while the card owes a service no
--   open visit carries; the departure recheck puts that work on the car's visit (once while it charges, and again if it
--   is staged to leave unfinished); the decide tick's bay doors seat a car for wash, detail and service-bay work in its
--   must_do_now; a deep clean goes to a fast-charger post (0817, 0820-0822). Nothing a car needs is skipped, and no car is
--   released with a need open (9). No setting, no dial (10, 12). No ceiling (13). The work joins the car's own visit and
--   no owner's car moves in any line (14).
--   Service bays (15): at the clock read, the change adds 1 maintenance (a car at 1.0-1.4 of its km) and 0 calibrations
--   (no car at 1.0-1.45 of its hours; all 14 cars graded calibration-due are due on sensor health alone, left out above).
--   Over a long horizon the change brings each car's scheduled visit to its interval instead of 40-45% past it. Rule 15
--   names the intervals as about 42 days (maintenance) and 68 days (calibration) at this fleet's driving, so for 116 cars
--   that is about 116/42 = 2.8 maintenance and 116/68 = 1.7 calibration visits a day, against 116/(42 x 1.40) = 2.0 and
--   116/(68 x 1.45) = 1.2 with the old lines (arithmetic, not a measurement). The intervals, not the line, set that
--   number, and they are Chase's (rule 15). A twin run draws each car's place in its cycles afresh (0847), so a demo run
--   sees only the first figure.
--
-- §2 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the three bodies (md5
--   of prosrc), the card (md5 of pg_get_viewdef), and the five policy lines as read. P2 once. V1 each anchor matched
--   once; each function is stored as patched, and with its patches reversed is its snapshot; the card keeps its columns
--   and holds its new must-do test; five policy rows changed. V2 a probe, rolled back, on the run and clock the needs card
--   reads (the twin depot's newest run, finished: P0). M0 is read on the fleet as it stands, before the probe changes
--   anything. Then twelve cars, all charged and staged to leave, no exception, no visit, nothing owed but what each is
--   given: A a newer version (2026.28.9, target 2026.31.4); B a wash at 1.11 of its interval; C a deep clean at 1.03; D a
--   maintenance at 1.10 of its km; E a calibration at 1.10 of its hours; F sensor health 85%; G brake wear 81%; H brake
--   wear 83%; I nothing; J the version two behind (2026.26.2); K a newer version and L none, each with an open visit
--   carrying a software update not marked must-do. V2a before the patches, V2b after:
--     M0 on the untouched fleet: the card's must-do services and the helper's owed services, by service.
--     M1 departure_clear: before, A to I clear and J held; after, A to E held, F to I clear, J held.
--     M2 the helper agrees with the needs card on every car at the depot (brake-only maintenance set aside and counted),
--        and names A to E's one service each after.
--     M3 the departure recheck: before, A to I as they were and J given its update; after, A to E each given its
--        service on its visit, F to I as they were.
--     M4 the escalation: K's update promoted after and not before; L's never.
--     M5 the twin observer: before, K and L read the same wave; after, K's update is pending and L's is not.
--     M6 the card's graded columns, as a digest over the untouched fleet, are the same before and after.
--
-- §3 CLASSIFICATION. forces_recert TRUE: departures, visits, dwell and bay seats change. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 17:23:04 UTC (11:23 AM CT), ledger 20261206172304, through apply_migration, on the first send.
--   No run was live. A dry run of the same statements, ending in a raise that rolled everything back, ran first, on run
--   b7f4f22f's clock. M0 on the fleet as it stood, must-do and owed by service, before -> after: exterior_wash 12 -> 34,
--   interior_deep_clean 13 -> 15, mechanical_pm 0 -> 1, software_update 4 -> 31, sensor_calibration 0 -> 0 (the 22, 2,
--   1 and 27 the WHY names). The probe: before, A to I clear and J held; after, A to E and J held, F to I clear, each of
--   A to E owed its one service and given it on its visit by the recheck (A's update in place; B and C to need_deploy;
--   D and E to need_service), F's calibration and G's maintenance on deferrable_now, H's maintenance on must_do_now
--   (brake wear critical, owed nothing the helper counts, as before); the helper and the card agreed on all 116 cars
--   (1 brake-only maintenance set aside); K's update promoted and L's not; the twin observer read K behind and L not;
--   the graded columns' digest unchanged (cd46c0e7). The ledger's statements hash to the file's md5 (1b28901a).
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0869_pre' AND object_kind IN ('function',
--   'view'); restore must_do_at from the 'table_row' snapshot (a jsonb array of {svc, must_do_at, notes}); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0869_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0869 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0869 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_card_work_owed(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '987840f2f440d515e69a0784b82593fc' THEN
    RAISE EXCEPTION '0869 P1: public.ottoq_card_work_owed is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_apply_need_escalation(uuid,boolean)'))
     IS DISTINCT FROM '949d56821774f4cec645371f7b64a83e' THEN
    RAISE EXCEPTION '0869 P1: public.ottoq_apply_need_escalation is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)'))
     IS DISTINCT FROM '7cc869e6423fa79edc15000e0c2ca406' THEN
    RAISE EXCEPTION '0869 P1: twin.ottoq_sim_observe_asset is not the body this file was written against';
  END IF;
  IF md5(pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true)) IS DISTINCT FROM 'd8ca456bc1e42feb6989ba3fde74c338' THEN
    RAISE EXCEPTION '0869 P1: public.ottoq_vehicle_needs_card is not the view this file was written against';
  END IF;
  IF (SELECT string_agg(svc || '=' || must_do_at, ',' ORDER BY svc) FROM public.service_cadence_policy
       WHERE svc IN ('exterior_wash', 'interior_deep_clean', 'mechanical_pm', 'sensor_calibration', 'software_update') AND is_active)
     IS DISTINCT FROM 'exterior_wash=overdue,interior_deep_clean=overdue,mechanical_pm=critical,sensor_calibration=critical,software_update=overdue' THEN
    RAISE EXCEPTION '0869 P1: the five must-do lines are not as this file read them';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0869_%') THEN
    RAISE EXCEPTION '0869 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0869_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
                    'public.ottoq_apply_need_escalation(uuid,boolean)',
                    'twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)']) AS f;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0869_pre', 'view', 'public', 'public.ottoq_vehicle_needs_card',
       'CREATE OR REPLACE VIEW public.ottoq_vehicle_needs_card AS ' || pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true),
       md5(pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true));

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0869_pre', 'table_row', 'public', 'service_cadence_policy', d::text, md5(d::text)
  FROM (SELECT jsonb_agg(jsonb_build_object('svc', c.svc, 'must_do_at', c.must_do_at, 'notes', c.notes) ORDER BY c.svc) AS d
          FROM public.service_cadence_policy c
         WHERE c.svc IN ('exterior_wash', 'interior_deep_clean', 'mechanical_pm', 'sensor_calibration', 'software_update')) x;

CREATE TEMP TABLE _0869_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0869_patch VALUES
('public.ottoq_card_work_owed(uuid,uuid,timestamptz)', 1,
$o$        ('sensor_calibration',
         public.ottoq_urgency_max(public.ottoq_service_urgency('sensor_calibration', r.calib_ratio),
           CASE WHEN r.sensor_health_pct < 89::numeric THEN 'due' WHEN r.sensor_health_pct < 91::numeric THEN 'due_soon'
                ELSE 'ok' END), true),
$o$,
$n$        -- 0869 (G565): calibration on its own interval. Sensor health under 89% grades it due on the card, and nothing
        -- raises sensor health in the twin (G559), so a hold for it would never end; it was never a must-do.
        ('sensor_calibration', public.ottoq_service_urgency('sensor_calibration', r.calib_ratio), true),
$n$),
('public.ottoq_apply_need_escalation(uuid,boolean)', 1,
$o$             WHEN 'sensor_calibration'  THEN c.calib_urgency
             WHEN 'mechanical_pm'       THEN ottoq_urgency_max(c.pm_urgency, c.brake_urgency)   -- 0842: tires are their own
$o$,
$n$             -- 0869 (G565): calibration on its own interval (sensor health never moves in the twin, G559), and
             -- maintenance on its km cycle with brake wear only at critical, as before (no service resets it, G556)
             WHEN 'sensor_calibration'  THEN ottoq_service_urgency('sensor_calibration', c.calib_ratio)
             WHEN 'mechanical_pm'       THEN ottoq_urgency_max(c.pm_urgency,
                                               CASE WHEN c.brake_urgency = 'critical' THEN 'critical' ELSE 'ok' END)   -- 0842: tires are their own
$n$),
('public.ottoq_apply_need_escalation(uuid,boolean)', 2,
$o$             WHEN 'software_update'     THEN c.software_urgency
$o$,
$n$             WHEN 'software_update'     THEN CASE WHEN c.sw_behind THEN c.software_urgency END   -- 0869: a car behind its target
$n$),
('twin.ottoq_sim_observe_asset(uuid,uuid,uuid,bigint,timestamptz,uuid)', 1,
$o$    'ota_pending', ottoq_sim_seeded_random(p_seed, 'ota_wave:' || v_sim_day::text) < COALESCE((v_plan->>'ota_wave_daily_p')::numeric, 0.08),
$o$,
$n$    -- 0869 (G565): the car's own version against its target, as ottoq.ottoq_observe_asset reads it, not a fleet-wide
    -- daily wave (p 0.08) that was the same for every car on a day
    'ota_pending', COALESCE((SELECT np.sw_target_version IS NOT NULL AND np.sw_target_version IS DISTINCT FROM np.software_version
                               FROM public.vehicle_need_profile np WHERE np.vehicle_id = p_vehicle_id), false),
$n$);

-- the card's must-do test: one expression, so its graded columns and deferrable_now are as they were
CREATE TEMP TABLE _0869_card (ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0869_card VALUES
(1, $o$ottoq_service_must_do(x.svc, x.urg) AS is_must_do$o$,
$n$
                CASE x.svc
                    WHEN 'sensor_calibration'::text THEN ottoq_service_must_do(x.svc, ottoq_service_urgency('sensor_calibration'::text, m.calib_ratio))
                    WHEN 'mechanical_pm'::text THEN ottoq_service_must_do(x.svc, ottoq_urgency_max(m.pm_urgency,
                    CASE
                        WHEN m.brake_urgency = 'critical'::text THEN 'critical'::text
                        ELSE 'ok'::text
                    END))
                    ELSE ottoq_service_must_do(x.svc, x.urg)
                END AS is_must_do$n$);

CREATE TEMP TABLE _0869_out (phase text, r jsonb) ON COMMIT DROP;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0869_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  c_svcs CONSTANT text[] := ARRAY['exterior_wash', 'interior_deep_clean', 'sensor_calibration', 'mechanical_pm',
                                  'fault_repair', 'software_update', 'item_retrieval'];
  v_run uuid; v_clock timestamptz; v_newest uuid; v_seed bigint; v_cars uuid[];
  v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_e uuid; v_f uuid; v_g uuid; v_h uuid; v_i uuid; v_j uuid; v_k uuid; v_l uuid;
  v_r jsonb := '{}'::jsonb; v_detail text;
BEGIN
  -- the run and clock the needs card reads, which must be the twin depot's newest run (finished: P0)
  SELECT c.run_id, c.sim_clock INTO v_run, v_clock FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot LIMIT 1;
  SELECT r.sim_run_id, COALESCE(r.random_seed, 42) INTO v_newest, v_seed
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL OR v_run IS DISTINCT FROM v_newest THEN
    RAISE EXCEPTION '0869 V2: the needs card does not read the twin depot''s newest run';
  END IF;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_cars FROM (
    SELECT v.id FROM public.vehicles v
     WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 12) s;
  v_a := v_cars[1]; v_b := v_cars[2]; v_c := v_cars[3]; v_d := v_cars[4]; v_e := v_cars[5]; v_f := v_cars[6];
  v_g := v_cars[7]; v_h := v_cars[8]; v_i := v_cars[9]; v_j := v_cars[10]; v_k := v_cars[11]; v_l := v_cars[12];
  IF v_l IS NULL THEN RAISE EXCEPTION '0869 V2: not enough cars to probe with'; END IF;
  v_r := jsonb_build_object('run', v_run, 'clock', v_clock);

  -- M0 and M6 on the fleet as it stands
  v_r := v_r || jsonb_build_object('m0', (
    WITH k AS (SELECT c.vehicle_id, c.must_do_now, public.ottoq_card_work_owed(c.vehicle_id, c.run_id, c.sim_clock) AS owed
                 FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot)
    SELECT jsonb_build_object(
             'cars', (SELECT count(*) FROM k),
             'card_must_do', (SELECT COALESCE(jsonb_object_agg(z.s, z.n), '{}'::jsonb) FROM (
                                SELECT s, count(*) AS n FROM k, unnest(k.must_do_now) s WHERE s = ANY (c_svcs) GROUP BY s) z),
             'owed', (SELECT COALESCE(jsonb_object_agg(z.s, z.n), '{}'::jsonb) FROM (
                        SELECT s, count(*) AS n FROM k, unnest(k.owed) s GROUP BY s) z))),
    'm6', (SELECT md5(string_agg(c.vehicle_id::text || ':' || concat_ws('/', c.overall_urgency, c.energy_urgency,
                                   c.wash_urgency, c.cabin_urgency, c.calib_urgency, c.pm_urgency, c.brake_urgency,
                                   c.software_urgency, c.fault_urgency, c.tire_urgency, c.tire_rotation_urgency,
                                   c.item_urgency), ',' ORDER BY c.vehicle_id))
             FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot));

  BEGIN
    -- nothing owed but what each car is given
    UPDATE public.vehicle_need_profile p
       SET tire_tread_mm = 6.0, last_tire_rotation_at = v_clock - interval '10 days',
           worst_fault_severity = 99, open_fault_codes = '{}'::text[], item_retrieval_pending = false,
           exterior_soil_level = 0, cabin_condition = 'clean',
           wash_interval_h = 72, last_wash_at = v_clock - CASE WHEN p.vehicle_id = v_b THEN interval '80 hours' ELSE interval '0' END,
           deep_clean_interval_h = 336,
           last_deep_clean_at = v_clock - CASE WHEN p.vehicle_id = v_c THEN interval '346 hours' ELSE interval '0' END,
           sensor_health_pct = CASE WHEN p.vehicle_id = v_f THEN 85 ELSE 99 END,
           brake_wear_pct = CASE WHEN p.vehicle_id = v_g THEN 81 WHEN p.vehicle_id = v_h THEN 83 ELSE 10 END,
           km_at_last_pm = p.odometer_km - CASE WHEN p.vehicle_id = v_d THEN 1.10 * p.pm_interval_km ELSE 0 END,
           last_calibration_at = v_clock - CASE WHEN p.vehicle_id = v_e THEN (1.10 * p.calib_interval_h)::float8 * interval '1 hour'
                                                ELSE interval '0' END,
           software_version = CASE WHEN p.vehicle_id IN (v_a, v_k) THEN '2026.28.9' WHEN p.vehicle_id = v_j THEN '2026.26.2'
                                   ELSE '2026.31.4' END,
           sw_target_version = '2026.31.4'
     WHERE p.vehicle_id = ANY (v_cars);
    UPDATE public.ottoq_vehicle_wear w
       SET km_at_last_pm = w.drive_km_total
                           - CASE WHEN w.vehicle_id = v_d
                                  THEN 1.10 * COALESCE(NULLIF(v.config ->> 'pm_interval_km', '')::numeric, p.pm_interval_km)
                                  ELSE 0 END,
           hours_at_last_calibration = w.drive_hours_total
                           - CASE WHEN w.vehicle_id = v_e
                                  THEN 1.10 * COALESCE(NULLIF(v.config ->> 'calib_interval_h', '')::numeric, p.calib_interval_h)
                                  ELSE 0 END
      FROM public.vehicles v, public.vehicle_need_profile p
     WHERE v.id = w.vehicle_id AND p.vehicle_id = w.vehicle_id AND w.vehicle_id = ANY (v_cars) AND w.sim_run_id = v_run;
    UPDATE public.ottoq_visit_needs SET status = 'complete' WHERE vehicle_id = ANY (v_cars) AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_stall_bookings SET state = 'released'
     WHERE vehicle_id = ANY (v_cars) AND sim_run_id = v_run AND state IN ('held', 'active', 'interrupted');
    UPDATE public.vehicles
       SET current_soc = 100, current_state = 'staged_for_departure'::vehicle_state,
           last_state_change = v_clock - interval '30 minutes',
           config = (COALESCE(config, '{}'::jsonb) - 'exception' - 'deploy_gate' - 'departure_hold' - 'flagged_issue'
                     - 'flagged_issue_type' - 'bay_need' - 'service_ends_at') || '{"svc_step": "ready"}'::jsonb
     WHERE id = ANY (v_cars);
    -- K's and L's open visits, each carrying an update not marked must-do
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    SELECT x.id, v_run, c_depot, v_clock - interval '1 hour', x.id::text || ':0869probe', 'std_mixed', 'standard',
           '[{"svc": "charge", "must_do": true, "deferrable": false, "est_min": 40, "concurrency": "anchor", "status": "done"},
             {"svc": "software_update", "must_do": false, "deferrable": true, "est_min": 30, "concurrency": "digital", "status": "pending"}]'::jsonb,
           'in_progress', 'twin_generator', '{}'::jsonb
      FROM unnest(ARRAY[v_k, v_l]) AS x(id);

    -- M1 the departure test
    v_r := v_r || jsonb_build_object('m1', (
      SELECT jsonb_object_agg(l.lbl, public.ottoq_departure_clear(l.id, v_run, v_clock, true))
        FROM (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f), ('g', v_g), ('h', v_h),
                     ('i', v_i), ('j', v_j)) l(lbl, id)));

    -- M2 the helper against the needs card, on every car at the depot
    v_r := v_r || jsonb_build_object('m2', (
      WITH k AS (
        SELECT c.vehicle_id,
               ARRAY(SELECT s FROM unnest(COALESCE(c.must_do_now, '{}'::text[])) s
                      WHERE s = ANY (c_svcs)
                        AND NOT (s = 'mechanical_pm' AND NOT public.ottoq_service_must_do('mechanical_pm', c.pm_urgency))
                        AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn
                                          CROSS JOIN LATERAL jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
                                         WHERE vn.vehicle_id = c.vehicle_id AND vn.sim_run_id = c.run_id
                                           AND vn.status IN ('open', 'in_progress') AND a->>'svc' = s)
                      ORDER BY s) AS card_owed,
               public.ottoq_card_work_owed(c.vehicle_id, c.run_id, c.sim_clock) AS helper_owed,
               ('mechanical_pm' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
                AND NOT public.ottoq_service_must_do('mechanical_pm', c.pm_urgency)) AS brake_only,
               c.must_do_now, c.deferrable_now
          FROM public.ottoq_vehicle_needs_card c
         WHERE c.depot_id = c_depot)
      SELECT jsonb_build_object(
               'cars', count(*), 'brake_only', count(*) FILTER (WHERE k.brake_only),
               'disagree', count(*) FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed),
               'disagreeing', COALESCE(jsonb_agg(jsonb_build_object('car', k.vehicle_id, 'card', k.card_owed,
                                                                    'helper', k.helper_owed))
                                FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed), '[]'::jsonb),
               'probe', (SELECT jsonb_object_agg(l.lbl, jsonb_build_object('owed', k2.helper_owed,
                                                    'must', k2.must_do_now, 'deferrable', k2.deferrable_now))
                           FROM k k2 JOIN (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f),
                                                  ('g', v_g), ('h', v_h), ('i', v_i), ('j', v_j)) l(lbl, id)
                             ON l.id = k2.vehicle_id))
        FROM k));

    -- M5 the twin observer, read before the recheck and the escalation touch anything
    v_r := v_r || jsonb_build_object('m5', jsonb_build_object(
             'k', twin.ottoq_sim_observe_asset(v_k, v_run, v_run, v_seed, v_clock, c_depot) -> 'ota_pending',
             'l', twin.ottoq_sim_observe_asset(v_l, v_run, v_run, v_seed, v_clock, c_depot) -> 'ota_pending'));

    -- M4 the escalation
    PERFORM public.ottoq_apply_need_escalation(v_run, false);
    v_r := v_r || jsonb_build_object('m4', (
      SELECT jsonb_object_agg(l.lbl, (SELECT COALESCE((a->>'must_do')::boolean, false)
                                        FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                       WHERE n.vehicle_id = l.id AND n.visit_key = l.id::text || ':0869probe'
                                         AND a->>'svc' = 'software_update'))
        FROM (VALUES ('k', v_k), ('l', v_l)) l(lbl, id)));

    -- M3 the departure recheck
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, c_depot);
    v_r := v_r || jsonb_build_object('m3', (
      SELECT jsonb_object_agg(l.lbl, jsonb_build_object(
               'at', v.current_state::text || '/' || COALESCE(v.config ->> 'svc_step', ''),
               'visits', (SELECT count(*) FROM public.ottoq_visit_needs n
                           WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')),
               'pending', (SELECT COALESCE(jsonb_agg(a->>'svc' ORDER BY a->>'svc'), '[]'::jsonb)
                             FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                            WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                              AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))))
        FROM public.vehicles v
        JOIN (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f), ('g', v_g), ('h', v_h),
                     ('i', v_i), ('j', v_j)) l(lbl, id) ON l.id = v.id));

    RAISE EXCEPTION USING ERRCODE = 'OQ869', MESSAGE = '0869 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ869' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2a$
DECLARE v_r jsonb := pg_temp._0869_probe(); x text;
BEGIN
  INSERT INTO _0869_out VALUES ('before', v_r);
  FOREACH x IN ARRAY ARRAY['a','b','c','d','e','f','g','h','i'] LOOP
    IF NOT (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0869 V2a M1: car % was not clear before the change: %', x, v_r;
    END IF;
  END LOOP;
  IF (v_r #>> '{m1,j}')::boolean THEN RAISE EXCEPTION '0869 V2a M1: J (two versions behind) was clear: %', v_r; END IF;
  IF (v_r #>> '{m2,disagree}')::int <> 0 THEN RAISE EXCEPTION '0869 V2a M2: the helper and the card disagree: %', v_r; END IF;
  IF NOT (v_r #>> '{m3,a,visits}' = '0' AND v_r #>> '{m3,e,visits}' = '0' AND v_r #> '{m3,j,pending}' ? 'software_update') THEN
    RAISE EXCEPTION '0869 V2a M3: the recheck did not leave A to I and give J its update: %', v_r;
  END IF;
  IF (v_r #>> '{m4,k}')::boolean OR (v_r #>> '{m4,l}')::boolean THEN
    RAISE EXCEPTION '0869 V2a M4: an update was promoted before the change: %', v_r;
  END IF;
  IF (v_r #> '{m5,k}') IS DISTINCT FROM (v_r #> '{m5,l}') THEN
    RAISE EXCEPTION '0869 V2a M5: K and L did not read the same wave: %', v_r;
  END IF;
  RAISE NOTICE '0869 V2a (before): %', v_r;
END $v2a$;

DO $patch$
DECLARE f text; p record; v_def text; v_rev text; n int;
BEGIN
  FOR f IN SELECT DISTINCT fn FROM _0869_patch ORDER BY fn LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0869_patch WHERE fn = f ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0869 V1: anchor % in % matches % times, not 1', p.ord, f, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(f)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0869 V1: % is not stored as patched', f;
    END IF;
    v_rev := v_def;
    FOR p IN SELECT * FROM _0869_patch WHERE fn = f ORDER BY ord DESC LOOP
      v_rev := replace(v_rev, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_rev) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0869_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0869 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $card$
DECLARE p record; v_def text; v_cols_before text; v_cols_after text; n int;
BEGIN
  v_def := pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true);
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum) INTO v_cols_before
    FROM pg_attribute a WHERE a.attrelid = 'public.ottoq_vehicle_needs_card'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  FOR p IN SELECT * FROM _0869_card ORDER BY ord LOOP
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0869 V1: the card''s anchor % matches % times, not 1', p.ord, n; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
  END LOOP;
  EXECUTE 'CREATE OR REPLACE VIEW public.ottoq_vehicle_needs_card AS ' || rtrim(btrim(v_def), ';');
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum) INTO v_cols_after
    FROM pg_attribute a WHERE a.attrelid = 'public.ottoq_vehicle_needs_card'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  IF v_cols_after IS DISTINCT FROM v_cols_before THEN
    RAISE EXCEPTION '0869 V1: the card''s columns changed: % -> %', v_cols_before, v_cols_after;
  END IF;
  IF pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true) !~ 'ottoq_service_urgency\(''sensor_calibration''::text, m\.calib_ratio\)'
     OR pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true) ~ 'ottoq_service_must_do\(x\.svc, x\.urg\) AS is_must_do' THEN
    RAISE EXCEPTION '0869 V1: the card does not hold its new must-do test';
  END IF;
END $card$;

DO $lines$
DECLARE n int;
BEGIN
  UPDATE public.service_cadence_policy
     SET must_do_at = CASE svc WHEN 'software_update' THEN 'always' ELSE 'due' END,
         notes = notes || CASE svc
           WHEN 'software_update' THEN ' 0869 (Chase 2026-12-06, G565): must-do whenever the car is behind its target version'
                                       || ' (the card''s sw_behind gate), not only two versions behind.'
           WHEN 'sensor_calibration' THEN ' 0869 (Chase 2026-12-06, G565): must-do once due on its own interval; sensor health'
                                       || ' is left out until it moves in the twin (G559).'
           WHEN 'mechanical_pm' THEN ' 0869 (Chase 2026-12-06, G565): must-do once due on its km cycle; brake wear only at'
                                       || ' critical, as before (G556).'
           ELSE ' 0869 (Chase 2026-12-06, G565): must-do once due.' END
   WHERE is_active
     AND ((svc IN ('exterior_wash', 'interior_deep_clean', 'software_update') AND must_do_at = 'overdue')
          OR (svc IN ('mechanical_pm', 'sensor_calibration') AND must_do_at = 'critical'));
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 5 THEN RAISE EXCEPTION '0869 V1: % must-do lines changed, not 5', n; END IF;
END $lines$;

DO $v2b$
DECLARE v_r jsonb := pg_temp._0869_probe(); v_a jsonb := (SELECT r FROM _0869_out WHERE phase = 'before'); x text;
BEGIN
  INSERT INTO _0869_out VALUES ('after', v_r);
  FOREACH x IN ARRAY ARRAY['a','b','c','d','e','j'] LOOP
    IF (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0869 V2b M1: car % was clear to leave with its need open: %', x, v_r;
    END IF;
  END LOOP;
  FOREACH x IN ARRAY ARRAY['f','g','h','i'] LOOP
    IF NOT (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0869 V2b M1: car % was held, and nothing the twin can clear is open on it: %', x, v_r;
    END IF;
  END LOOP;
  IF (v_r #>> '{m2,disagree}')::int <> 0 THEN RAISE EXCEPTION '0869 V2b M2: the helper and the card disagree: %', v_r; END IF;
  IF NOT (v_r #> '{m2,probe,a,owed}' = '["software_update"]' AND v_r #> '{m2,probe,b,owed}' = '["exterior_wash"]'
          AND v_r #> '{m2,probe,c,owed}' = '["interior_deep_clean"]' AND v_r #> '{m2,probe,d,owed}' = '["mechanical_pm"]'
          AND v_r #> '{m2,probe,e,owed}' = '["sensor_calibration"]' AND v_r #> '{m2,probe,f,owed}' = '[]'
          AND v_r #> '{m2,probe,g,owed}' = '[]' AND v_r #> '{m2,probe,h,owed}' = '[]' AND v_r #> '{m2,probe,i,owed}' = '[]'
          AND v_r #> '{m2,probe,f,deferrable}' ? 'sensor_calibration' AND v_r #> '{m2,probe,g,deferrable}' ? 'mechanical_pm'
          AND v_r #> '{m2,probe,h,must}' ? 'mechanical_pm') THEN
    RAISE EXCEPTION '0869 V2b M2: the probe cars are not owed what each was given: %', v_r;
  END IF;
  IF NOT (v_r #> '{m3,a,pending}' ? 'software_update' AND v_r #> '{m3,b,pending}' ? 'exterior_wash'
          AND v_r #> '{m3,c,pending}' ? 'interior_deep_clean' AND v_r #> '{m3,d,pending}' ? 'mechanical_pm'
          AND v_r #> '{m3,e,pending}' ? 'sensor_calibration'
          AND v_r #>> '{m3,f,visits}' = '0' AND v_r #>> '{m3,g,visits}' = '0' AND v_r #>> '{m3,h,visits}' = '0'
          AND v_r #>> '{m3,i,visits}' = '0' AND v_r #> '{m3,j,pending}' ? 'software_update') THEN
    RAISE EXCEPTION '0869 V2b M3: the recheck did not put each car''s need on its visit: %', v_r;
  END IF;
  IF NOT ((v_r #>> '{m4,k}')::boolean AND NOT (v_r #>> '{m4,l}')::boolean) THEN
    RAISE EXCEPTION '0869 V2b M4: the escalation did not promote K''s update alone: %', v_r;
  END IF;
  IF NOT ((v_r #>> '{m5,k}')::boolean AND NOT (v_r #>> '{m5,l}')::boolean) THEN
    RAISE EXCEPTION '0869 V2b M5: the twin observer does not read the car''s own version: %', v_r;
  END IF;
  IF (v_r ->> 'm6') IS DISTINCT FROM (v_a ->> 'm6') THEN
    RAISE EXCEPTION '0869 V2b M6: the card''s graded columns moved: % -> %', v_a ->> 'm6', v_r ->> 'm6';
  END IF;
  RAISE NOTICE '0869 V2b (after): %', v_r;
END $v2b$;

COMMENT ON VIEW public.ottoq_vehicle_needs_card IS
  'One row per vehicle: every need dimension (energy / cleanliness / sensor+software / mechanical / operational commitment '
  '/ items) with a value AND a due/urgency signal, plus must_do_now escalation and whether the work fits before '
  'next_deploy_at. Run column is run_id (never sim_run_id) so ottoq_purge_prior_runs cannot target it. 0847: calib_ratio, '
  'pm_ratio and km_since_pm count driving hours and km on the run''s wear ledger when it has a row for the car (as '
  'ottoq.ottoq_observe_asset counts them), else from the profile; calib_due_at is NULL when the ratio is in driving hours. '
  '0869: must_do_now reads calibration on its interval alone (sensor health, G559) and maintenance on its km cycle with '
  'brake wear only at critical (G556); the graded columns are unchanged.';

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0869_a_car_leaves_only_when_every_need_it_has_is_met_and_a_newer_software_version_is_a_need', true, false,
        'A service the needs card grades due is must-do (Chase 2026-12-06, G565): exterior_wash and interior_deep_clean '
        || 'from overdue, mechanical_pm and sensor_calibration from critical, and software_update whenever the car is '
        || 'behind its target version. Calibration from sensor health (G559) and maintenance from brake wear under '
        || 'critical (G556) stay out: no service clears them in the twin. The twin observer raises an update from the '
        || 'car''s own version, not a fleet-wide daily wave. Pre-image 0869_pre.', now());
COMMIT;

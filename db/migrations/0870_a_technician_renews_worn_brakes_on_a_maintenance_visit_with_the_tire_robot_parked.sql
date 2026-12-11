-- migration-version: 20261206191317
-- migration-name:    0870_a_technician_renews_worn_brakes_on_a_maintenance_visit_with_the_tire_robot_parked
--
-- 0870  **A maintenance visit renews worn brakes. A technician fits new pads in the service bay while the tire robot's
--        arms are parked out of the way, the seat is long enough for the job, and brake wear goes back to zero. So
--        brake wear at the card's due line is a need again, and a car with worn brakes does not leave.**
--
-- WHY (G556, CLAUDE.md rules 9 and 15). Chase, 2026-12-06 (received before 18:46 UTC): "Brakes will take place by a
--   technician with the robotic arms out of the way for now." G556 was that no service in the twin reset brake wear,
--   so 0869 had to leave brake wear out of the must-do test below critical (a hold for it would never end), and the
--   helper the departure test reads (public.ottoq_card_work_owed) left it out at every grade. Read on 0869's own probe:
--   a car with brake wear at 83% (critical on the needs card, must_do_now holding mechanical_pm) was clear to leave,
--   because the helper owed it nothing. Rule 9: no car leaves with a service still needed, and worn brakes are one.
--
-- §1 WHAT THIS DOES.
--   (a) public.ottoq_wear_mark_serviced: a completed mechanical_pm sets brake_wear_pct to 0 when the brakes were at or
--       over 65% (the card's due_soon line; public.ottoq_brake_renewal_due). Under 65% they are left as they are. It is
--       the one writer that credits a completed service, in the twin (twin.ottoq_sim_advance_service_flow and
--       twin.ottoq_sim_advance_visit_atoms) and in production (ottoq_ingest_service_complete). In production OTTO-Q's
--       maintenance visit includes the brake job by this definition and times its seat for it, so a report that the
--       visit is complete is a report of that job; the next telemetry reading of the brakes replaces the value.
--   (b) public.ottoq_service_bay_seat_base_min: a service-bay seat that holds maintenance (the need it was made for, or
--       a maintenance atom open on the car's visit) for a car whose brakes are at or over 65% is longer by the brake
--       job, public.ottoq_brake_job_minutes() = 90. All three doors that time a service-bay seat read this function:
--       the decide tick's card door (40 min default) and L2 door (45), and the twin's service flow, step 2 (40). So a
--       maintenance seat with a brake job is 130 minutes at the card door, against 40.
--       ASSUMPTION, Chase's to set: 90 minutes is pads on both axles by one technician. "A professional technician
--       working in a well-equipped shop can typically complete a brake pad replacement on one axle (both front or both
--       rear wheels) in about 30 to 60 minutes of labor time" (https://engineerfix.com/how-long-does-it-take-to-change-brake-pads/,
--       read 2026-12-06), so 60 to 120 minutes for both axles, and 90 is the middle. The twin models pad wear only (one
--       number); rotors, calipers and a captured rear rotor are not modeled.
--   (c) The must-do test reads brake wear as the needs card grades it (82% critical, 80% due, 65% due_soon), at the
--       maintenance line 0869 set ('due'): public.ottoq_vehicle_needs_card (must_do_now), public.ottoq_card_work_owed
--       (the departure test, the departure recheck, the decide tick's card work) and public.ottoq_apply_need_escalation
--       (a maintenance atom already on a visit). 0869's carve-out for brakes is taken back out; nothing else in the
--       card moves. public.ottoq_brake_urgency(numeric) is the card's grade as a function, so the helper and the card
--       read one rule.
--   (d) public.ottoq_service_reason: a maintenance seat says "a technician renews the brakes" when it does.
--   (e) public.ottoq_twin_snapshot: a car's bay seat carries 'brakes' (true when its seat renews the brakes,
--       public.ottoq_seat_renews_brakes), so the yard parks the tire robot's arms and shows the technician at the wheels.
--   No dial (10, 12). No ceiling (13). The brake job joins the car's own maintenance seat and moves no owner's car in
--   any line (14).
--   Service bays (15): no new visits in the twin today. A run's starting draws put brake wear under 80% unless the car's
--   maintenance is due (0847), and nothing raises brake wear during a run, so every car the brakes now send to the bay
--   was already owed maintenance. About a quarter of those (wear 65 to 85 on that draw) get the longer seat. In
--   production a car whose brakes read 80% goes to the bay for them, which is what a fleet manager would expect.
--   Not modeled, and named: how fast brakes wear in the twin (G556's open half).
--
-- §2 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the six bodies (md5
--   of prosrc) and the card (md5 of pg_get_viewdef), and none of the four new functions exists. P2 once. V1 each anchor
--   matched once; each function is stored as patched, and with its patches reversed is its snapshot; the card keeps its
--   columns and no longer holds 0869's brake carve-out. V2 a probe, rolled back, on the run and clock the needs card
--   reads (the twin depot's newest run, finished: P0). Eight cars, charged and staged to leave, no exception, no visit,
--   nothing owed but what each is given: A brakes 81, maintenance fresh; B brakes 70, fresh; C brakes 70, maintenance
--   due (1.10 of its km); D brakes 50, maintenance due; E brakes 83, fresh; F brakes 10, nothing; G brakes 81 and H
--   brakes 50, each fresh with an open visit carrying a maintenance atom not marked must-do. V2a before the patches, V2b
--   after:
--     M0 on the untouched fleet: the card's must-do services and the helper's owed services, by service.
--     M1 departure_clear: before, A B E F clear (0869 read brakes only at critical, and the helper not at all) and C D
--        held; after, A C D E held, B F clear.
--     M2 the helper agrees with the needs card on every car at the depot: before with 0869's brake-only set-aside, after
--        with none. After, A C D E owe mechanical_pm and B F nothing.
--     M3 the seat: public.ottoq_service_bay_seat_base_min(run, car, 'mechanical_pm', 40) for A C D F, and with the need
--        NULL for G H: before all 40; after A C G 130, D F H 40.
--     M4 the escalation: G's maintenance atom promoted after and not before; H's never.
--     M5 the snapshot, with G and H in a service bay: bay_seat.brakes true for G and false for H after; absent before.
--     M6 the departure recheck: after, A and E are given maintenance on their visits; B and F are not.
--     M7 the exit: public.ottoq_wear_mark_serviced(car, run, 'mechanical_pm', clock) for C and D, and 'exterior_wash' for
--        F: before, brakes stay 70, 50 and 10; after, C's go to 0 and D's and F's stay.
--     M8 the card's graded columns, as a digest over the untouched fleet, are the same before and after.
--
-- §3 CLASSIFICATION. forces_recert TRUE: departures, bay seats and their lengths change. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-06 at 19:13:17 UTC (1:13 PM CT), ledger 20261206191317, through apply_migration, on the first send.
--   No run was live. A dry run of the same statements, ending in a raise that rolled everything back, ran first, on run
--   6d12fa35's clock (sim 15:26:59). M0 on the fleet as it stood: brake wear 65 to 80 on 27 cars and 80 or more on none,
--   so the card's must-do services and the helper's owed services are the same before and after on the untouched fleet.
--   The probe: before, A B E F clear and C D held; after, A C D E held and B F clear, each of A C D E owed maintenance
--   and none owed to B or F; the helper and the card agreed on every car at the depot (0 disagreeing); the seats 40
--   minutes each before, and A C G 130, D F H 40 after; G's maintenance atom promoted and H's not; the snapshot's bay seat
--   read brakes true for G ("brake wear 81%, at or over the 80% line: a technician renews the brakes") and false for H;
--   the recheck put maintenance on A's and E's visits (need_service) and not on B's or F's; at the exit C's brakes went
--   70 -> 0 and D's (50) and F's (10, a wash) stayed; the graded columns' digest unchanged (c46f5674). The apply ran the
--   same probe, V2a and V2b, and passed it. The ledger's statements hash to the file's md5 (33dda0d9).
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0870_pre' AND object_kind IN ('function',
--   'view'); restore mechanical_pm's notes from the 'table_row' snapshot; DROP FUNCTION public.ottoq_seat_renews_brakes(uuid,
--   text[]), public.ottoq_brake_job_minutes(), public.ottoq_brake_renewal_due(numeric), public.ottoq_brake_urgency(numeric);
--   DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0870_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0870 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0870 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)'))
     IS DISTINCT FROM '701d366874d21c6370ea054a39a47f35' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_wear_mark_serviced is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_service_bay_seat_base_min(uuid,uuid,text,numeric)'))
     IS DISTINCT FROM '1b20d6a155ee3116c79c0e2922b1dea4' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_service_bay_seat_base_min is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_card_work_owed(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'b32e9972569856cbf384c57eb4fbbd3c' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_card_work_owed is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_apply_need_escalation(uuid,boolean)'))
     IS DISTINCT FROM '9e7838b8ff4c7a92790654d05ff31939' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_apply_need_escalation is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_service_reason(uuid,text,timestamptz)'))
     IS DISTINCT FROM 'cb8fe891004a07b6fa03c6f1c73c2cc9' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_service_reason is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_twin_snapshot(uuid)'))
     IS DISTINCT FROM 'b7f5d12fad1d617700fdb7632b29db4e' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_twin_snapshot is not the body this file was written against';
  END IF;
  IF md5(pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true)) IS DISTINCT FROM 'dbf21cd3fc02ac3488104c7e1d243895' THEN
    RAISE EXCEPTION '0870 P1: public.ottoq_vehicle_needs_card is not the view this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_brake_urgency(numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_brake_renewal_due(numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_brake_job_minutes()') IS NOT NULL
     OR to_regprocedure('public.ottoq_seat_renews_brakes(uuid,text[])') IS NOT NULL THEN
    RAISE EXCEPTION '0870 P1: a brake helper this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0870_%') THEN
    RAISE EXCEPTION '0870 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0870_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)',
                    'public.ottoq_service_bay_seat_base_min(uuid,uuid,text,numeric)',
                    'public.ottoq_card_work_owed(uuid,uuid,timestamptz)',
                    'public.ottoq_apply_need_escalation(uuid,boolean)',
                    'public.ottoq_service_reason(uuid,text,timestamptz)',
                    'public.ottoq_twin_snapshot(uuid)']) AS f;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0870_pre', 'view', 'public', 'public.ottoq_vehicle_needs_card',
       'CREATE OR REPLACE VIEW public.ottoq_vehicle_needs_card AS ' || pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true),
       md5(pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true));

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0870_pre', 'table_row', 'public', 'service_cadence_policy', d::text, md5(d::text)
  FROM (SELECT jsonb_agg(jsonb_build_object('svc', c.svc, 'notes', c.notes) ORDER BY c.svc) AS d
          FROM public.service_cadence_policy c WHERE c.svc = 'mechanical_pm') x;

-- ── the four helpers ─────────────────────────────────────────────────────────────────
CREATE FUNCTION public.ottoq_brake_urgency(p_brake_wear_pct numeric) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog', 'public' AS $f$
  -- 0870 (G556): the needs card's brake grade (public.ottoq_vehicle_needs_card.brake_urgency), as a function, so the
  -- departure test's helper reads the card's own rule. Unknown wear is ok.
  SELECT CASE WHEN p_brake_wear_pct >= 82 THEN 'critical' WHEN p_brake_wear_pct >= 80 THEN 'due'
              WHEN p_brake_wear_pct >= 65 THEN 'due_soon' ELSE 'ok' END
$f$;

CREATE FUNCTION public.ottoq_brake_renewal_due(p_brake_wear_pct numeric) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog', 'public' AS $f$
  -- 0870 (G556): brakes a technician renews on a maintenance visit: at or over 65% worn, the card's due_soon line (at 80%
  -- the brakes are the need themselves). Unknown wear is never due.
  SELECT COALESCE(p_brake_wear_pct >= 65, false)
$f$;

CREATE FUNCTION public.ottoq_brake_job_minutes() RETURNS numeric
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog', 'public' AS $f$
  -- 0870 (G556): how long a technician takes to renew the brakes, pads on both axles, in the service bay with the tire
  -- robot's arms parked. ASSUMPTION, Chase's to set: 30 to 60 minutes an axle for a professional technician
  -- (https://engineerfix.com/how-long-does-it-take-to-change-brake-pads/, read 2026-12-06), so 60 to 120 for two; 90.
  SELECT 90::numeric
$f$;

CREATE FUNCTION public.ottoq_seat_renews_brakes(p_vehicle_id uuid, p_work text[]) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $f$
  -- 0870 (G556): whether a service-bay seat doing p_work renews the car's brakes: its work holds maintenance and the
  -- brakes are due for renewal. Total: a missing input is false.
  SELECT COALESCE('mechanical_pm' = ANY (p_work), false)
     AND COALESCE((SELECT public.ottoq_brake_renewal_due(np.brake_wear_pct)
                     FROM public.vehicle_need_profile np WHERE np.vehicle_id = p_vehicle_id), false)
$f$;

REVOKE ALL ON FUNCTION public.ottoq_brake_urgency(numeric), public.ottoq_brake_renewal_due(numeric),
                       public.ottoq_brake_job_minutes(), public.ottoq_seat_renews_brakes(uuid, text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ottoq_brake_urgency(numeric), public.ottoq_brake_renewal_due(numeric),
                          public.ottoq_brake_job_minutes(), public.ottoq_seat_renews_brakes(uuid, text[])
  TO authenticated, service_role;

CREATE TEMP TABLE _0870_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0870_patch VALUES
('public.ottoq_wear_mark_serviced(uuid,uuid,text,timestamptz)', 1,
$o$      last_tire_rotation_at = CASE WHEN p_service IN ('tire_rotation', 'tire_replacement')
                          THEN p_clock ELSE p.last_tire_rotation_at END,
$o$,
$n$      last_tire_rotation_at = CASE WHEN p_service IN ('tire_rotation', 'tire_replacement')
                          THEN p_clock ELSE p.last_tire_rotation_at END,
      -- 0870 (G556): a maintenance visit renews worn brakes. A technician fits new pads on both axles in the service
      -- bay, with the tire robot's arms parked (Chase, 2026-12-06), when the brakes are at or over 65% (the card's
      -- due_soon line): wear goes back to 0. Under that line the brakes are left as they are.
      brake_wear_pct = CASE WHEN p_service = 'mechanical_pm' AND public.ottoq_brake_renewal_due(p.brake_wear_pct)
                          THEN 0 ELSE p.brake_wear_pct END,
$n$),
('public.ottoq_service_bay_seat_base_min(uuid,uuid,text,numeric)', 1,
$o$  SELECT CASE
           WHEN p_vehicle_id IS NULL THEN p_default
$o$,
$n$  SELECT (CASE
           WHEN p_vehicle_id IS NULL THEN p_default
$n$),
('public.ottoq_service_bay_seat_base_min(uuid,uuid,text,numeric)', 2,
$o$                         p_default)
         END
$o$,
$n$                         p_default)
         END)
         -- 0870 (G556): a seat that holds maintenance, for a car whose brakes are due for renewal, is longer by the
         -- brake job (a technician, pads on both axles, the tire robot's arms parked)
         + CASE WHEN p_vehicle_id IS NOT NULL
                     AND (p_svc = 'mechanical_pm' OR EXISTS (SELECT 1 FROM open_bay o WHERE o.svc = 'mechanical_pm'))
                     AND public.ottoq_brake_renewal_due((SELECT np.brake_wear_pct FROM public.vehicle_need_profile np
                                                          WHERE np.vehicle_id = p_vehicle_id))
                THEN public.ottoq_brake_job_minutes() ELSE 0 END
$n$),
('public.ottoq_card_work_owed(uuid,uuid,timestamptz)', 1,
$o$two agree on every car at the twin depot. mechanical_pm reads the maintenance cycle alone, not brake wear (G556).$o$,
$n$two agree on every car at the twin depot. mechanical_pm reads the maintenance cycle and the brakes, as the card does: a
  -- maintenance visit renews worn brakes (0870, G556).$n$),
('public.ottoq_card_work_owed(uuid,uuid,timestamptz)', 2,
$o$           p.worst_fault_severity, p.item_retrieval_pending,
$o$,
$n$           p.worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,
$n$),
('public.ottoq_card_work_owed(uuid,uuid,timestamptz)', 3,
$o$        -- the preventive-maintenance cycle alone: no service resets brake wear (G556), so a hold for it would never end
        ('mechanical_pm', public.ottoq_service_urgency('mechanical_pm', r.pm_ratio), true),
$o$,
$n$        -- 0870 (G556): the maintenance cycle or the brakes, as the card grades them; a maintenance visit renews worn brakes
        ('mechanical_pm', public.ottoq_urgency_max(public.ottoq_service_urgency('mechanical_pm', r.pm_ratio),
                                                   public.ottoq_brake_urgency(r.brake_wear_pct)), true),
$n$),
('public.ottoq_apply_need_escalation(uuid,boolean)', 1,
$o$             -- maintenance on its km cycle with brake wear only at critical, as before (no service resets it, G556)
$o$,
$n$             -- maintenance on its km cycle or its brakes (0870: a maintenance visit renews worn brakes, G556)
$n$),
('public.ottoq_apply_need_escalation(uuid,boolean)', 2,
$o$             WHEN 'mechanical_pm'       THEN ottoq_urgency_max(c.pm_urgency,
                                               CASE WHEN c.brake_urgency = 'critical' THEN 'critical' ELSE 'ok' END)   -- 0842: tires are their own
$o$,
$n$             WHEN 'mechanical_pm'       THEN ottoq_urgency_max(c.pm_urgency, c.brake_urgency)   -- 0842: tires are their own
$n$),
('public.ottoq_service_reason(uuid,text,timestamptz)', 1,
$o$    IF p.brake_wear_pct >= 80 THEN
      v_parts := v_parts || format('brake wear %s%%, at or over the 80%% line', round(p.brake_wear_pct));
    END IF;
$o$,
$n$    -- 0870 (G556): a technician renews the brakes on a maintenance visit at 65% or more; at 80% they are the need
    IF p.brake_wear_pct >= 80 THEN
      v_parts := v_parts || format('brake wear %s%%, at or over the 80%% line: a technician renews the brakes',
                                   round(p.brake_wear_pct));
    ELSIF public.ottoq_brake_renewal_due(p.brake_wear_pct) THEN
      v_parts := v_parts || format('brake wear %s%%: a technician renews the brakes while it is in the bay',
                                   round(p.brake_wear_pct));
    END IF;
$n$),
('public.ottoq_twin_snapshot(uuid)', 1,
$o$-- 0846: why OTTO-Q seated it, for each service of that work, in plain words (the$o$,
$n$-- 0870 (G556): true when a technician renews the car's brakes on this seat (its work holds
                                  -- maintenance and the brakes are due for renewal), so the yard parks the tire robot's
                                  -- arms and shows the technician at the wheels
                                  'brakes', public.ottoq_seat_renews_brakes(v.id,
                                              public.ottoq_bay_seat_work(v.id, v.current_state::text, v_run.sim_run_id, v.config)),
                                  -- 0846: why OTTO-Q seated it, for each service of that work, in plain words (the$n$);

-- the card's must-do test: 0869's brake carve-out comes out, so maintenance reads x.urg (its km and its brakes)
CREATE TEMP TABLE _0870_card (ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0870_card VALUES
(1, $o$                    WHEN 'mechanical_pm'::text THEN ottoq_service_must_do(x.svc, ottoq_urgency_max(m.pm_urgency,
                    CASE
                        WHEN m.brake_urgency = 'critical'::text THEN 'critical'::text
                        ELSE 'ok'::text
                    END))
$o$, '');

CREATE TEMP TABLE _0870_out (phase text, r jsonb) ON COMMIT DROP;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0870_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  c_svcs CONSTANT text[] := ARRAY['exterior_wash', 'interior_deep_clean', 'sensor_calibration', 'mechanical_pm',
                                  'fault_repair', 'software_update', 'item_retrieval'];
  v_run uuid; v_clock timestamptz; v_newest uuid; v_cars uuid[]; v_snap jsonb;
  v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_e uuid; v_f uuid; v_g uuid; v_h uuid;
  v_r jsonb := '{}'::jsonb; v_detail text;
BEGIN
  -- the run and clock the needs card reads, which must be the twin depot's newest run (finished: P0)
  SELECT c.run_id, c.sim_clock INTO v_run, v_clock FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot LIMIT 1;
  SELECT r.sim_run_id INTO v_newest FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL OR v_run IS DISTINCT FROM v_newest THEN
    RAISE EXCEPTION '0870 V2: the needs card does not read the twin depot''s newest run';
  END IF;
  SELECT array_agg(s.id ORDER BY s.id) INTO v_cars FROM (
    SELECT v.id FROM public.vehicles v
     WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 8) s;
  v_a := v_cars[1]; v_b := v_cars[2]; v_c := v_cars[3]; v_d := v_cars[4]; v_e := v_cars[5]; v_f := v_cars[6];
  v_g := v_cars[7]; v_h := v_cars[8];
  IF v_h IS NULL THEN RAISE EXCEPTION '0870 V2: not enough cars to probe with'; END IF;
  v_r := jsonb_build_object('run', v_run, 'clock', v_clock);

  -- M0 and M8 on the fleet as it stands
  v_r := v_r || jsonb_build_object('m0', (
    WITH k AS (SELECT c.vehicle_id, c.must_do_now, public.ottoq_card_work_owed(c.vehicle_id, c.run_id, c.sim_clock) AS owed
                 FROM public.ottoq_vehicle_needs_card c WHERE c.depot_id = c_depot)
    SELECT jsonb_build_object(
             'cars', (SELECT count(*) FROM k),
             'card_must_do', (SELECT COALESCE(jsonb_object_agg(z.s, z.n), '{}'::jsonb) FROM (
                                SELECT s, count(*) AS n FROM k, unnest(k.must_do_now) s WHERE s = ANY (c_svcs) GROUP BY s) z),
             'owed', (SELECT COALESCE(jsonb_object_agg(z.s, z.n), '{}'::jsonb) FROM (
                        SELECT s, count(*) AS n FROM k, unnest(k.owed) s GROUP BY s) z),
             'brakes_65_80', (SELECT count(*) FROM public.vehicle_need_profile p JOIN k ON k.vehicle_id = p.vehicle_id
                               WHERE p.brake_wear_pct >= 65 AND p.brake_wear_pct < 80),
             'brakes_80_up', (SELECT count(*) FROM public.vehicle_need_profile p JOIN k ON k.vehicle_id = p.vehicle_id
                               WHERE p.brake_wear_pct >= 80))),
    'm8', (SELECT md5(string_agg(c.vehicle_id::text || ':' || concat_ws('/', c.overall_urgency, c.energy_urgency,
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
           wash_interval_h = 72, last_wash_at = v_clock, deep_clean_interval_h = 336, last_deep_clean_at = v_clock,
           sensor_health_pct = 99, last_calibration_at = v_clock,
           brake_wear_pct = CASE WHEN p.vehicle_id IN (v_a, v_g) THEN 81 WHEN p.vehicle_id IN (v_b, v_c) THEN 70
                                 WHEN p.vehicle_id IN (v_d, v_h) THEN 50 WHEN p.vehicle_id = v_e THEN 83 ELSE 10 END,
           km_at_last_pm = p.odometer_km - CASE WHEN p.vehicle_id IN (v_c, v_d) THEN 1.10 * p.pm_interval_km ELSE 0 END,
           software_version = '2026.31.4', sw_target_version = '2026.31.4'
     WHERE p.vehicle_id = ANY (v_cars);
    UPDATE public.ottoq_vehicle_wear w
       SET km_at_last_pm = w.drive_km_total
                           - CASE WHEN w.vehicle_id IN (v_c, v_d)
                                  THEN 1.10 * COALESCE(NULLIF(v.config ->> 'pm_interval_km', '')::numeric, p.pm_interval_km)
                                  ELSE 0 END,
           hours_at_last_calibration = w.drive_hours_total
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
    -- G's and H's open visits, each carrying a maintenance atom not marked must-do
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    SELECT x.id, v_run, c_depot, v_clock - interval '1 hour', x.id::text || ':0870probe', 'std_mixed', 'standard',
           '[{"svc": "charge", "must_do": true, "deferrable": false, "est_min": 40, "concurrency": "anchor", "status": "done"},
             {"svc": "mechanical_pm", "must_do": false, "deferrable": true, "est_min": 40, "concurrency": "bay", "status": "pending",
              "requires_bay": "service_bay"}]'::jsonb,
           'in_progress', 'twin_generator', '{}'::jsonb
      FROM unnest(ARRAY[v_g, v_h]) AS x(id);

    -- M1 the departure test
    v_r := v_r || jsonb_build_object('m1', (
      SELECT jsonb_object_agg(l.lbl, public.ottoq_departure_clear(l.id, v_run, v_clock, true))
        FROM (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f)) l(lbl, id)));

    -- M2 the helper against the needs card, on every car at the depot (brake-only maintenance counted, and set aside
    -- only where the helper could not read brakes: before this file)
    v_r := v_r || jsonb_build_object('m2', (
      WITH k AS (
        SELECT c.vehicle_id,
               ARRAY(SELECT s FROM unnest(COALESCE(c.must_do_now, '{}'::text[])) s
                      WHERE s = ANY (c_svcs)
                        AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn
                                          CROSS JOIN LATERAL jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
                                         WHERE vn.vehicle_id = c.vehicle_id AND vn.sim_run_id = c.run_id
                                           AND vn.status IN ('open', 'in_progress') AND a->>'svc' = s)
                      ORDER BY s) AS card_owed,
               public.ottoq_card_work_owed(c.vehicle_id, c.run_id, c.sim_clock) AS helper_owed,
               ('mechanical_pm' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
                AND NOT public.ottoq_service_must_do('mechanical_pm', c.pm_urgency)) AS brake_only,
               c.must_do_now
          FROM public.ottoq_vehicle_needs_card c
         WHERE c.depot_id = c_depot)
      SELECT jsonb_build_object(
               'cars', count(*), 'brake_only', count(*) FILTER (WHERE k.brake_only),
               'disagree', count(*) FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed),
               'disagree_not_brake_only', count(*) FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed
                                                             AND NOT k.brake_only),
               'disagreeing', COALESCE(jsonb_agg(jsonb_build_object('car', k.vehicle_id, 'card', k.card_owed,
                                                                    'helper', k.helper_owed, 'brake_only', k.brake_only))
                                FILTER (WHERE k.card_owed IS DISTINCT FROM k.helper_owed), '[]'::jsonb),
               'probe', (SELECT jsonb_object_agg(l.lbl, jsonb_build_object('owed', k2.helper_owed, 'must', k2.must_do_now))
                           FROM k k2 JOIN (VALUES ('a', v_a), ('b', v_b), ('c', v_c), ('d', v_d), ('e', v_e), ('f', v_f))
                                          l(lbl, id) ON l.id = k2.vehicle_id))
        FROM k));

    -- M3 the seat
    v_r := v_r || jsonb_build_object('m3', jsonb_build_object(
             'a', public.ottoq_service_bay_seat_base_min(v_run, v_a, 'mechanical_pm', 40),
             'c', public.ottoq_service_bay_seat_base_min(v_run, v_c, 'mechanical_pm', 40),
             'd', public.ottoq_service_bay_seat_base_min(v_run, v_d, 'mechanical_pm', 40),
             'f', public.ottoq_service_bay_seat_base_min(v_run, v_f, 'mechanical_pm', 40),
             'g', public.ottoq_service_bay_seat_base_min(v_run, v_g, NULL, 40),
             'h', public.ottoq_service_bay_seat_base_min(v_run, v_h, NULL, 40)));

    -- M4 the escalation
    PERFORM public.ottoq_apply_need_escalation(v_run, false);
    v_r := v_r || jsonb_build_object('m4', (
      SELECT jsonb_object_agg(l.lbl, (SELECT COALESCE((a->>'must_do')::boolean, false)
                                        FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                       WHERE n.vehicle_id = l.id AND n.visit_key = l.id::text || ':0870probe'
                                         AND a->>'svc' = 'mechanical_pm'))
        FROM (VALUES ('g', v_g), ('h', v_h)) l(lbl, id)));

    -- M5 the snapshot, with G and H in a service bay
    UPDATE public.vehicles SET current_state = 'in_service_bay'::vehicle_state, last_state_change = v_clock - interval '5 minutes'
     WHERE id IN (v_g, v_h);
    v_snap := public.ottoq_twin_snapshot(v_run);
    v_r := v_r || jsonb_build_object('m5', (
      SELECT jsonb_object_agg(l.lbl, jsonb_build_object('brakes', e -> 'bay_seat' -> 'brakes', 'work', e -> 'bay_seat' -> 'work',
                                                        'why', e -> 'bay_seat' -> 'why'))
        FROM jsonb_array_elements(v_snap -> 'fleet' -> 'vehicles') e
        JOIN (VALUES ('g', v_g), ('h', v_h)) l(lbl, id) ON l.id::text = e ->> 'id'));

    -- M6 the departure recheck
    PERFORM twin.ottoq_sim_departure_recheck(v_run, v_clock, c_depot);
    v_r := v_r || jsonb_build_object('m6', (
      SELECT jsonb_object_agg(l.lbl, jsonb_build_object(
               'at', v.current_state::text || '/' || COALESCE(v.config ->> 'svc_step', ''),
               'pending', (SELECT COALESCE(jsonb_agg(a->>'svc' ORDER BY a->>'svc'), '[]'::jsonb)
                             FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                            WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run AND n.status IN ('open', 'in_progress')
                              AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))))
        FROM public.vehicles v
        JOIN (VALUES ('a', v_a), ('b', v_b), ('e', v_e), ('f', v_f)) l(lbl, id) ON l.id = v.id));

    -- M7 the exit
    PERFORM public.ottoq_wear_mark_serviced(v_c, v_run, 'mechanical_pm', v_clock);
    PERFORM public.ottoq_wear_mark_serviced(v_d, v_run, 'mechanical_pm', v_clock);
    PERFORM public.ottoq_wear_mark_serviced(v_f, v_run, 'exterior_wash', v_clock);
    v_r := v_r || jsonb_build_object('m7', (
      SELECT jsonb_object_agg(l.lbl, p.brake_wear_pct)
        FROM public.vehicle_need_profile p JOIN (VALUES ('c', v_c), ('d', v_d), ('f', v_f)) l(lbl, id) ON l.id = p.vehicle_id));

    RAISE EXCEPTION USING ERRCODE = 'OQ870', MESSAGE = '0870 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ870' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

DO $v2a$
DECLARE v_r jsonb := pg_temp._0870_probe(); x text;
BEGIN
  INSERT INTO _0870_out VALUES ('before', v_r);
  FOREACH x IN ARRAY ARRAY['a','b','e','f'] LOOP
    IF NOT (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0870 V2a M1: car % was not clear before the change: %', x, v_r;
    END IF;
  END LOOP;
  IF (v_r #>> '{m1,c}')::boolean OR (v_r #>> '{m1,d}')::boolean THEN
    RAISE EXCEPTION '0870 V2a M1: a car owed maintenance on its km was clear: %', v_r;
  END IF;
  IF (v_r #>> '{m2,disagree_not_brake_only}')::int <> 0 THEN
    RAISE EXCEPTION '0870 V2a M2: the helper and the card disagree beyond brake-only maintenance: %', v_r;
  END IF;
  IF (SELECT bool_or(v::numeric <> 40) FROM jsonb_each_text(v_r -> 'm3') AS t(k, v)) THEN
    RAISE EXCEPTION '0870 V2a M3: a seat was not 40 minutes before the change: %', v_r;
  END IF;
  IF (v_r #>> '{m4,g}')::boolean OR (v_r #>> '{m4,h}')::boolean THEN
    RAISE EXCEPTION '0870 V2a M4: a maintenance atom was promoted on brakes under critical before the change: %', v_r;
  END IF;
  IF (v_r #> '{m5,g,brakes}') IS NOT NULL AND (v_r #> '{m5,g,brakes}') <> 'null'::jsonb THEN
    RAISE EXCEPTION '0870 V2a M5: the snapshot carried brakes before the change: %', v_r;
  END IF;
  IF NOT (v_r #> '{m7}' = '{"c": 70, "d": 50, "f": 10}'::jsonb) THEN
    RAISE EXCEPTION '0870 V2a M7: brake wear moved at the exit before the change: %', v_r;
  END IF;
  RAISE NOTICE '0870 V2a (before): %', v_r;
END $v2a$;

DO $patch$
DECLARE f text; p record; v_def text; v_rev text; n int;
BEGIN
  FOR f IN SELECT DISTINCT fn FROM _0870_patch ORDER BY fn LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0870_patch WHERE fn = f ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0870 V1: anchor % in % matches % times, not 1', p.ord, f, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(f)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0870 V1: % is not stored as patched', f;
    END IF;
    v_rev := v_def;
    FOR p IN SELECT * FROM _0870_patch WHERE fn = f ORDER BY ord DESC LOOP
      v_rev := replace(v_rev, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_rev) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0870_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0870 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $card$
DECLARE p record; v_def text; v_cols_before text; v_cols_after text; n int;
BEGIN
  v_def := pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true);
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum) INTO v_cols_before
    FROM pg_attribute a WHERE a.attrelid = 'public.ottoq_vehicle_needs_card'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  FOR p IN SELECT * FROM _0870_card ORDER BY ord LOOP
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0870 V1: the card''s anchor % matches % times, not 1', p.ord, n; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
  END LOOP;
  EXECUTE 'CREATE OR REPLACE VIEW public.ottoq_vehicle_needs_card AS ' || rtrim(btrim(v_def), ';');
  SELECT string_agg(a.attname || ':' || format_type(a.atttypid, a.atttypmod), ',' ORDER BY a.attnum) INTO v_cols_after
    FROM pg_attribute a WHERE a.attrelid = 'public.ottoq_vehicle_needs_card'::regclass AND a.attnum > 0 AND NOT a.attisdropped;
  IF v_cols_after IS DISTINCT FROM v_cols_before THEN
    RAISE EXCEPTION '0870 V1: the card''s columns changed: % -> %', v_cols_before, v_cols_after;
  END IF;
  IF pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true) ~ 'WHEN m\.brake_urgency = ''critical''::text THEN ''critical''::text'
     OR pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true) !~ 'ottoq_service_urgency\(''sensor_calibration''::text, m\.calib_ratio\)' THEN
    RAISE EXCEPTION '0870 V1: the card still holds 0869''s brake carve-out, or lost its calibration test';
  END IF;
END $card$;

DO $lines$
DECLARE n int;
BEGIN
  UPDATE public.service_cadence_policy
     SET notes = notes || ' 0870 (Chase 2026-12-06, G556): brake wear at the card''s due line (80%) makes maintenance'
                       || ' must-do; a maintenance visit renews brakes at 65% or more (a technician, 90 minutes, the tire'
                       || ' robot''s arms parked), and wear goes back to 0.'
   WHERE svc = 'mechanical_pm' AND is_active;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION '0870 V1: % maintenance rows noted, not 1', n; END IF;
END $lines$;

DO $v2b$
DECLARE v_r jsonb := pg_temp._0870_probe(); v_a jsonb := (SELECT r FROM _0870_out WHERE phase = 'before'); x text;
BEGIN
  INSERT INTO _0870_out VALUES ('after', v_r);
  FOREACH x IN ARRAY ARRAY['a','c','d','e'] LOOP
    IF (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0870 V2b M1: car % was clear to leave with maintenance or brakes owed: %', x, v_r;
    END IF;
  END LOOP;
  FOREACH x IN ARRAY ARRAY['b','f'] LOOP
    IF NOT (v_r #>> ARRAY['m1', x])::boolean THEN
      RAISE EXCEPTION '0870 V2b M1: car % was held, and nothing is owed on it: %', x, v_r;
    END IF;
  END LOOP;
  IF (v_r #>> '{m2,disagree}')::int <> 0 THEN RAISE EXCEPTION '0870 V2b M2: the helper and the card disagree: %', v_r; END IF;
  IF NOT (v_r #> '{m2,probe,a,owed}' = '["mechanical_pm"]' AND v_r #> '{m2,probe,c,owed}' = '["mechanical_pm"]'
          AND v_r #> '{m2,probe,d,owed}' = '["mechanical_pm"]' AND v_r #> '{m2,probe,e,owed}' = '["mechanical_pm"]'
          AND v_r #> '{m2,probe,b,owed}' = '[]' AND v_r #> '{m2,probe,f,owed}' = '[]') THEN
    RAISE EXCEPTION '0870 V2b M2: the probe cars are not owed what each was given: %', v_r;
  END IF;
  IF NOT (v_r #> '{m3}' = '{"a": 130, "c": 130, "d": 40, "f": 40, "g": 130, "h": 40}'::jsonb) THEN
    RAISE EXCEPTION '0870 V2b M3: the seats are not timed for the brake job: %', v_r;
  END IF;
  IF NOT ((v_r #>> '{m4,g}')::boolean AND NOT (v_r #>> '{m4,h}')::boolean) THEN
    RAISE EXCEPTION '0870 V2b M4: the escalation did not promote G''s maintenance alone: %', v_r;
  END IF;
  IF NOT (v_r #> '{m5,g,brakes}' = 'true'::jsonb AND v_r #> '{m5,h,brakes}' = 'false'::jsonb) THEN
    RAISE EXCEPTION '0870 V2b M5: the snapshot does not say which seat renews the brakes: %', v_r;
  END IF;
  IF NOT (v_r #> '{m6,a,pending}' ? 'mechanical_pm' AND v_r #> '{m6,e,pending}' ? 'mechanical_pm'
          AND NOT (v_r #> '{m6,b,pending}' ? 'mechanical_pm') AND NOT (v_r #> '{m6,f,pending}' ? 'mechanical_pm')) THEN
    RAISE EXCEPTION '0870 V2b M6: the recheck did not put maintenance on A''s and E''s visits alone: %', v_r;
  END IF;
  IF NOT (v_r #> '{m7}' = '{"c": 0, "d": 50, "f": 10}'::jsonb) THEN
    RAISE EXCEPTION '0870 V2b M7: the exit did not renew C''s brakes alone: %', v_r;
  END IF;
  IF (v_r ->> 'm8') IS DISTINCT FROM (v_a ->> 'm8') THEN
    RAISE EXCEPTION '0870 V2b M8: the card''s graded columns moved: % -> %', v_a ->> 'm8', v_r ->> 'm8';
  END IF;
  RAISE NOTICE '0870 V2b (after): %', v_r;
END $v2b$;

COMMENT ON VIEW public.ottoq_vehicle_needs_card IS
  'One row per vehicle: every need dimension (energy / cleanliness / sensor+software / mechanical / operational commitment '
  '/ items) with a value AND a due/urgency signal, plus must_do_now escalation and whether the work fits before '
  'next_deploy_at. Run column is run_id (never sim_run_id) so ottoq_purge_prior_runs cannot target it. 0847: calib_ratio, '
  'pm_ratio and km_since_pm count driving hours and km on the run''s wear ledger when it has a row for the car (as '
  'ottoq.ottoq_observe_asset counts them), else from the profile; calib_due_at is NULL when the ratio is in driving hours. '
  '0869: must_do_now reads calibration on its interval alone (sensor health, G559); the graded columns are unchanged. '
  '0870: maintenance is must-do on its km cycle or its brakes (due at 80%), because a maintenance visit renews worn brakes (G556).';

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0870_a_technician_renews_worn_brakes_on_a_maintenance_visit_with_the_tire_robot_parked', true, false,
        'A maintenance visit renews worn brakes (Chase 2026-12-06, G556): a technician, with the tire robot''s arms '
        || 'parked, renews brakes at 65% or more; the seat is 90 minutes longer (ASSUMPTION) and wear goes back to 0. '
        || 'Brake wear at the card''s due line (80%) makes maintenance must-do in the card, the departure test''s helper '
        || 'and the escalation. The snapshot''s bay seat carries brakes. Pre-image 0870_pre.', now());
COMMIT;

-- migration-version: 20270102055304
-- migration-name:    0887_a_wash_goes_by_the_cars_own_clock_on_a_visit_it_makes_anyway
--
-- 0887  **A scheduled wash goes by the car's own last wash, at any hour, on a visit the car makes anyway. Behind a
--       switch, which is off.**
--
-- WHY (Chase, 2026-12-30: "there are scheduled washes that occur based on timing and a next normal depot arrival";
--   CLAUDE.md rule 9). A wash is put on a visit when it is night and this is the car's night in three. Nobody asks when
--   the car was washed last. So clean cars are washed and cars that are due drive off without. In the four hours from 6
--   PM of a simulated day with 116 cars (run 5d7ae604-358b-4531-804d-4a005b0c324c, today's engine, lab copy) 73 visits
--   got a wash. 39 of them were cars that had used less than 0.83 of their own wash interval, and 21 had been washed less
--   than 18 hours before. In the same hours 15 visits of cars at 0.83 or more got none, 5 of them past the full interval.
--   A visit by day gets none until the car is a quarter over its interval.
--
-- §1 WHAT THIS DOES. With the switch wash_by_car_clock at 1:
--   (a) a visit gets a wash once the car has used wash_by_car_clock_ratio (0.83) of its own wash interval, at any hour.
--       The interval is the car's own (48 to 96 hours in the twin, 72 on average: a wash every three days). A car with no
--       wash on record gets one. The night in three no longer counts.
--   (b) while wash_by_car_clock_line_max (9) or more cars at the depot still wait for a wash, a car that is only near its
--       interval is left for its next visit. That keeps the three wash bays free for the cars that are due.
--   (c) the other ways to a wash stay: dirt at 0.75, nine visits without one, 1.25 of the interval, a rider's or a
--       camera's report. And from the full interval on the needs card asks for the wash before the car may leave (0869),
--       however long the line is. So no car drives off with a wash that is due.
--
-- §2 OFF. With the switch at 0 the condition is the old one, word for word.
--
-- §3 WHAT THIS DOES NOT DO. It calls no car home: that a car is called for its wash night is 0874's switch, and the
--   planner's (0886). Turn this one on together with one of them, or cars come home on a night on which they get no wash.
--   How often each owner wants a wash is the owner's to say: vehicle_need_profile.wash_interval_h is drawn for the twin's
--   cars. RULE 9: no wash that is due is skipped or put off past the visit. RULE 14: the line counts cars, no owner's
--   name.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back, one car that stands at the depot, a visit each
--   time. By day at 0.90 of its interval with an empty line: no wash with the switch at 0, one with it at 1. On its own
--   night at 0.50: one at 0, none at 1. With nine cars in the line at 0.90: none at 1. With nine in the line at 1.30: one
--   at both. It stages the cars it needs itself, so it also runs after a demo that was ended, which leaves every car
--   offline, every open trip aborted and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0889 must be undone before this one, in that order (those of them that are applied).
--   They change the same functions or use what this file makes, and a snapshot holds a whole function: put back too early
--   it takes their changes out without a word, and their own rollback then brings this file's half back. Then EXECUTE
--   each `definition` in ottoq_schema_snapshots WHERE label = '0887_pre'; DROP FUNCTION
--   ottoq.ottoq_wash_line_cars(uuid,uuid); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('wash_by_car_clock', 'wash_by_car_clock_ratio', 'wash_by_car_clock_line_max'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('wash_by_car_clock', 'wash_by_car_clock_ratio',
--   'wash_by_car_clock_line_max'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0887_%'.
--
-- APPLIED 2027-01-02 at 05:53:04 UTC (11:53 PM CT on 2027-01-01), ledger 20270102055304, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 9dbda2d90fe9c9a36a569f69e2e4681caf98847e669b84bc4b2566add88d07a9,
--   17442 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0887 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0887 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)'))
     IS DISTINCT FROM 'be824d918a144e2b75b1d17e715ce715' THEN
    RAISE EXCEPTION '0887 P1: ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb) is not the body this file was written against';
  END IF;
  IF to_regprocedure('ottoq.ottoq_wash_line_cars(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0887 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0887_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('wash_by_car_clock', 'wash_by_car_clock_ratio', 'wash_by_car_clock_line_max')) THEN
    RAISE EXCEPTION '0887 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0887_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('wash_by_car_clock', '0887 (Chase, 2026-12-30): at 1 a visit gets a scheduled wash when the car has used wash_by_car_clock_ratio of its own wash interval, at any hour, while fewer than wash_by_car_clock_line_max cars wait for a wash. At 0 on the car''s night in three. Dirt, reports and an overdue wash count either way. Turn on together with scheduled_wash_waits_for_a_visit or the planner.', 0, 0, 1, 'ottoq_derive_visit_needs', false),
  ('wash_by_car_clock_ratio', '0887: the part of a car''s own wash interval after which a visit gets a wash, with wash_by_car_clock at 1.', 0.83, 0, 1.25, 'ottoq_derive_visit_needs', false),
  ('wash_by_car_clock_line_max', '0887: with this many cars or more at the depot that still wait for a wash, a car that is only near its interval is left for its next visit, with wash_by_car_clock at 1.', 9, 0, 100, 'ottoq_derive_visit_needs', false);

CREATE FUNCTION ottoq.ottoq_wash_line_cars(p_sim_run_id uuid, p_depot_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'ottoq', 'public', 'extensions'
AS $function$
-- 0887: the cars at the depot whose open visit still owes an exterior wash: the wash line. ottoq.ottoq_derive_visit_needs
-- reads it with wash_by_car_clock on. Two statements, so that each keeps idx_visit_needs_run_status (sim_run_id, status).
BEGIN
  IF p_sim_run_id IS NULL THEN
    RETURN (SELECT count(DISTINCT n.vehicle_id)
              FROM public.ottoq_visit_needs n
              JOIN public.vehicles v ON v.id = n.vehicle_id
             CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(n.atoms) = 'array' THEN n.atoms ELSE '[]'::jsonb END) a
             WHERE n.sim_run_id IS NULL AND n.depot_id = p_depot_id AND n.status IN ('open', 'in_progress')
               AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot')
               AND a->>'svc' = 'exterior_wash' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'));
  END IF;
  RETURN (SELECT count(DISTINCT n.vehicle_id)
            FROM public.ottoq_visit_needs n
            JOIN public.vehicles v ON v.id = n.vehicle_id
           CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(n.atoms) = 'array' THEN n.atoms ELSE '[]'::jsonb END) a
           WHERE n.sim_run_id = p_sim_run_id AND n.depot_id = p_depot_id AND n.status IN ('open', 'in_progress')
             AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot')
             AND a->>'svc' = 'exterior_wash' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'));
END;
$function$;
REVOKE ALL ON FUNCTION ottoq.ottoq_wash_line_cars(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION ottoq.ottoq_wash_line_cars(uuid, uuid) TO service_role;
COMMENT ON FUNCTION ottoq.ottoq_wash_line_cars(uuid, uuid) IS '0887: how many cars at the depot still wait for an exterior wash on their open visit.';

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0887_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0887_patch VALUES
(1, 'ottoq.ottoq_derive_visit_needs(uuid,uuid,uuid,timestamptz,uuid,jsonb)',
$o$  IF (v_is_night
       AND COALESCE((SELECT (config->>'wash_group')::int FROM public.vehicles WHERE id = p_vehicle_id),
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3)) = (v_sim_day % 3))$o$,
$n$  IF (CASE WHEN COALESCE(public.ottoq_policy_get(v_run, 'wash_by_car_clock', 0), 0) >= 1
           THEN COALESCE(v_wash_ratio, 1) >= public.ottoq_policy_get(v_run, 'wash_by_car_clock_ratio', 0.83)
                AND ottoq.ottoq_wash_line_cars(p_sim_run_id, v_depot) < public.ottoq_policy_get(v_run, 'wash_by_car_clock_line_max', 9)
           ELSE (v_is_night
       AND COALESCE((SELECT (config->>'wash_group')::int FROM public.vehicles WHERE id = p_vehicle_id),
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3)) = (v_sim_day % 3)) END)$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0887_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0887 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0887 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0887_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0887_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0887_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0887 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0887_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'wash_by_car_clock'; v_run uuid; v_depot uuid; v_clock timestamptz; v_day timestamptz; v_night timestamptz; v_car uuid; v_int numeric; v_others uuid[]; c record; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0887_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  SELECT v.id, p.wash_interval_h INTO v_car, v_int FROM public.vehicles v JOIN public.vehicle_need_profile p ON p.vehicle_id = v.id
   WHERE v.home_depot_id = v_depot AND v.category = 'autonomous' AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot') AND p.wash_interval_h > 0
     AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run) ORDER BY v.id LIMIT 1;
  SELECT array_agg(q.id) INTO v_others FROM (SELECT v.id FROM public.vehicles v WHERE v.home_depot_id = v_depot AND v.category = 'autonomous' AND v.id <> v_car
     AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot') AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = v.id AND n.sim_run_id = v_run) ORDER BY v.id LIMIT 9) q;
  IF v_car IS NULL OR COALESCE(cardinality(v_others), 0) < 9 THEN INSERT INTO _0887_selftest VALUES ('{"ran": false, "why": "fewer than ten cars with a visit stand at the depot of the newest finished run"}'); RETURN; END IF;
  -- noon, and one in the morning, of the day after the run's clock, by the depot's time
  v_day := ((v_clock AT TIME ZONE 'America/Chicago')::date + 1 + time '12:00') AT TIME ZONE 'America/Chicago';
  v_night := ((v_clock AT TIME ZONE 'America/Chicago')::date + 2 + time '01:00') AT TIME ZONE 'America/Chicago';
  FOR c IN SELECT * FROM (VALUES (1, 'day_near_due_line_empty', false, 0.90, 0), (2, 'own_night_half_way', true, 0.50, 0), (3, 'day_near_due_nine_in_line', false, 0.90, 9), (4, 'day_overdue_nine_in_line', false, 1.30, 9)) AS t(n, name, night, ratio, line)
           CROSS JOIN generate_series(0, 1) AS g(v_on) ORDER BY 1, 6 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, c.v_on, '0887 self-test');
      UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id = ANY (v_others || v_car) AND current_state::text = 'offline';   -- a demo that was ended left its cars offline: they are in the depot here
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run AND vehicle_id = v_car;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0 WHERE vehicle_id = v_car;
      -- the car's own night in three is the one of the test, and it has made no visit without a wash
      UPDATE public.vehicles SET config = COALESCE(config, '{}'::jsonb) || jsonb_build_object('cycles_since_wash', 0, 'wash_group', (((CASE WHEN c.night THEN v_night ELSE v_day END)::date - DATE '2020-01-01') % 3)) WHERE id = v_car;
      UPDATE public.vehicle_need_profile SET last_wash_at = (CASE WHEN c.night THEN v_night ELSE v_day END) - make_interval(secs => (c.ratio * v_int * 3600)::float8) WHERE vehicle_id = v_car;
      -- the line: nobody waits for a wash, or nine others do
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_visit_needs n SET status = 'open', atoms = '[{"svc": "exterior_wash", "must_do": true, "status": "pending"}]'::jsonb
       WHERE n.visit_id IN (SELECT DISTINCT ON (m.vehicle_id) m.visit_id FROM public.ottoq_visit_needs m WHERE m.sim_run_id = v_run AND m.vehicle_id = ANY (v_others[1:c.line]) ORDER BY m.vehicle_id, m.arrived_at DESC, m.visit_id);
      IF ottoq.ottoq_wash_line_cars(v_run, v_depot) <> c.line THEN RAISE EXCEPTION '0887 V3: % cars planted in the line, % counted', c.line, ottoq.ottoq_wash_line_cars(v_run, v_depot); END IF;
      v := ottoq.ottoq_derive_visit_needs(v_car, v_run, v_run, CASE WHEN c.night THEN v_night ELSE v_day END, v_depot, '{"observer": "0887 self-test"}'::jsonb);
      RAISE EXCEPTION USING ERRCODE = 'P0887', MESSAGE = to_jsonb(v @> '[{"svc": "exterior_wash"}]'::jsonb)::text;
    EXCEPTION WHEN SQLSTATE 'P0887' THEN v_res := v_res || jsonb_build_object(c.name, COALESCE(v_res->c.name, '{}'::jsonb) || jsonb_build_object(CASE c.v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb));
    END;
  END LOOP;
  IF v_res <> '{"day_near_due_line_empty": {"off": false, "on": true}, "own_night_half_way": {"off": true, "on": false}, "day_near_due_nine_in_line": {"off": false, "on": false}, "day_overdue_nine_in_line": {"off": true, "on": true}}'::jsonb THEN
    RAISE EXCEPTION '0887 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0887 V3: the self-test left something behind'; END IF;
  INSERT INTO _0887_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0887_a_wash_goes_by_the_cars_own_clock_on_a_visit_it_makes_anyway', false, false,
  '0887: a scheduled wash goes by the car''s own last wash and interval on any visit, behind the switch wash_by_car_clock, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0887_selftest LIMIT 1), 'no result'), now());
COMMIT;

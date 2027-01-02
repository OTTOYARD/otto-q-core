-- migration-version: 20270102053552
-- migration-name:    0871_a_wait_for_a_charger_is_timed_from_the_gate_and_not_from_the_call_home
--
-- 0871  **A car's wait for a charger, and its minutes from door to door, are timed from its arrival at the gate, not from
--       the moment it was called home. Reports only: no step of the engine reads this. Behind a switch, which is off.**
--
-- WHY. Chase's pass mark is that no car waits longer than 30 minutes for a charge or a service (2026-12-30: "20 to 30
--   minutes or 30 minutes max for a charge or service to occur"). The engine's own report cannot answer that.
--   public.ottoq_kpi_charge_wait counts from public.ottoq_visit_needs.arrived_at, and that stamp is written when the car
--   is called home, not when it arrives: the visit is written in the minute of the call. So the drive home counts as
--   waiting.
--
-- On a finished lab day (run 03222382-8fde-49d0-82c3-ea3451152769, 116 cars, simulation only) 268 of 282 visits carry a
--   stamp from before the gate, 25 minutes before it on average. By the report the middle wait was 23 minutes and the
--   95th percentile 54. From the gate both are 0. The true minute is on record:
--   public.ottoq_vehicle_dispatches.actual_return_at, equal to the second to the arrival arch's own pass (0855).
--
-- §1 WHAT THIS DOES, with the switch waits_timed_from_the_gate at 1.
--   (a) public.ottoq_visit_gate_times(run) gives, for each visit written while its car was on the road, the minute the
--       car came through the gate. A car that has not come yet, was towed, or got a newer visit on the same trip is
--       marked as on its way. A visit written while the car was already in the depot has no row and keeps its own stamp.
--   (b) public.ottoq_kpi_charge_wait counts from there, does not count a car that is still on its way home, and leaves
--       out the minutes in a wash, detail or service bay on the way to the charger: they are service, not waiting. Its
--       text ("meaning") says which clock it used.
--   (c) public.ottoq_visit_outcomes counts its door-to-door minutes from there (225 of the 282 rows on that day; 168
--       minutes on average, 192 before). On time and late do not move: they compare the departure with its due time.
--   (d) The two readings of the challenger that ask whether a car waited while a charger stood free
--       (public.ottoq_challenger_waiting, public.ottoq_challenger_taper_tax) use the same minute.
--
-- The stamp arrived_at itself does not change: eight functions of the engine order visits by it or match sessions to it.
--
-- RULES 9, 13, 14 and 15: no car, no order, no limit and no bay is touched. Two reports and two readings change their
--   clock.
--
-- §2 OFF. With the switch at 0 the new function returns no row, and all four give the answers they gave before.
--
-- §3 WHAT THIS DOES NOT DO.
--   A report is worked out when somebody asks for it. So the switch, once set for the depot, also re-times the reports of
--     runs that are over. Scorecards stored in public.ottoq_throughput_scores keep the clock they were written with.
--   public.ottoq_ready_promise learns door-to-ready times on the old stamp and applies them on the old stamp, so it
--     agrees with itself and stays. The agent's grounding (public.ottoq_agent_board_grounding) and the watch for visits
--     that stay open long (public.ottoq_vehicle_scouts_scan) stay too: they change what an agent is told, which is a file
--     of its own. public.ottoq_charge_order_realized takes the stamp for the gate, a defect of its own.
--   An immediate turnaround is due 45 minutes after the call, with the drive home inside it
--     (ottoq.ottoq_derive_visit_needs). From the call or from the gate is a question for Chase.
--   A real depot writes no trip with a return, so the helper finds none there and the wait would still be timed from the
--     call. The arrival arch's pass, or an arrival message, has to take its place.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the four bodies are those this file was
--   written against, and the helper does not exist. P2 once. V2 each old text stands once, and each function is stored as
--   edited. V1 each function without its edits is the one from before. V3 on the newest finished run, rolled back: with
--   the switch at 0 both reports are what they were before this file, to the letter; with it at 1 no wait is longer than
--   before, and no car that is still on its way counts.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: no row of a run is written from these reports,
--   with the switch on or off.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0871_pre'; DROP FUNCTION
--   public.ottoq_visit_gate_times(uuid); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('waits_timed_from_the_gate'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('waits_timed_from_the_gate'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0871_%'.
--
-- APPLIED 2027-01-02 at 05:35:52 UTC (11:35 PM CT on 2027-01-01), ledger 20270102053552, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 1a53aed92301f80a48841d3d0ffc71094454681faba8ed9d34675316eea75f69,
--   22150 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0871 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0871 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_kpi_charge_wait(uuid)'))
     IS DISTINCT FROM 'c4973c85e3d1a2987907e82cc4caddf0' THEN
    RAISE EXCEPTION '0871 P1: public.ottoq_kpi_charge_wait(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_visit_outcomes(uuid)'))
     IS DISTINCT FROM '6f53b127bfb8bce83d360e2c59b0d9f2' THEN
    RAISE EXCEPTION '0871 P1: public.ottoq_visit_outcomes(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_challenger_waiting(uuid,timestamptz)'))
     IS DISTINCT FROM '2549ecbeff5ae4c68a15c92c6e4f194c' THEN
    RAISE EXCEPTION '0871 P1: public.ottoq_challenger_waiting(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_challenger_taper_tax(uuid)'))
     IS DISTINCT FROM '694f41c594e6d4d97beb1fb7ac886fdf' THEN
    RAISE EXCEPTION '0871 P1: public.ottoq_challenger_taper_tax(uuid) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_visit_gate_times(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0871 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0871_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('waits_timed_from_the_gate')) THEN
    RAISE EXCEPTION '0871 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0871_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_kpi_charge_wait(uuid)',
                    'public.ottoq_visit_outcomes(uuid)',
                    'public.ottoq_challenger_waiting(uuid,timestamptz)',
                    'public.ottoq_challenger_taper_tax(uuid)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('waits_timed_from_the_gate', '0871: at 1 the reports time a car''s wait for a charger, and its minutes from door to door, from its arrival at the gate; minutes in a wash, detail or service bay on the way to the post are not counted as waiting, a visit written while the car was already in the depot is timed from then, and a car still on its way home is not counted. At 0 from the moment the car was called home (ottoq_visit_needs.arrived_at), as before. Reports only: no step of the engine reads it. It is read when a report is asked for, so it re-times the reports of runs that are over as well.', 0, 0, 1, 'ottoq_visit_gate_times, ottoq_kpi_charge_wait, ottoq_visit_outcomes, ottoq_challenger_waiting, ottoq_challenger_taper_tax', false);

-- ── both reports of the newest finished run, as they are before this file (V3 compares) ──
CREATE TEMP TABLE _0871_before ON COMMIT DROP AS
SELECT r.sim_run_id AS run, public.ottoq_kpi_charge_wait(r.sim_run_id) AS waits,
       (SELECT md5(COALESCE(string_agg(o::text, ';' ORDER BY o::text), '')) FROM public.ottoq_visit_outcomes(r.sim_run_id) o) AS outcomes
  FROM (SELECT q.sim_run_id FROM public.ottoq_sim_runs q
         WHERE q.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = q.sim_run_id)
         ORDER BY q.started_at DESC LIMIT 1) r;

-- ── the minute each car came through the gate, for the visits that were written while it was on the road ──
CREATE FUNCTION public.ottoq_visit_gate_times(p_run uuid)
 RETURNS TABLE(visit_id uuid, gate_at timestamp with time zone, on_the_way boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT t.visit_id,
         CASE WHEN t.newest = 1 AND t.status = 'completed' THEN t.actual_return_at END AS gate_at,
         NOT (t.newest = 1 AND t.status = 'completed')                                 AS on_the_way
    FROM (SELECT vn.visit_id, x.status, x.actual_return_at,
                 row_number() OVER (PARTITION BY x.dispatch_id
                                    ORDER BY vn.arrived_at DESC, vn.created_at DESC, vn.visit_id DESC) AS newest
            FROM public.ottoq_visit_needs vn
            JOIN LATERAL (SELECT d.dispatch_id, d.status, d.actual_return_at
                            FROM public.ottoq_vehicle_dispatches d
                           WHERE d.sim_run_id = p_run AND d.vehicle_id = vn.vehicle_id AND d.dispatched_at <= vn.arrived_at
                           ORDER BY d.dispatched_at DESC, d.dispatch_id DESC LIMIT 1) x
              ON x.actual_return_at IS NULL OR x.actual_return_at >= vn.arrived_at
           WHERE public.ottoq_policy_get(p_run, 'waits_timed_from_the_gate', 0) >= 1
             AND vn.sim_run_id = p_run AND vn.arrived_at IS NOT NULL) t
$function$;
COMMENT ON FUNCTION public.ottoq_visit_gate_times(uuid) IS
  '0871: for each visit of a run that was written while its car was on the road, the minute the car came through the gate, or on_the_way. No row while waits_timed_from_the_gate is 0.';
REVOKE ALL ON FUNCTION public.ottoq_visit_gate_times(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_visit_gate_times(uuid) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0871_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0871_patch VALUES
(1, 'public.ottoq_kpi_charge_wait(uuid)',
$o$    SELECT r.sim_run_id AS run, r.sim_clock_current AS horizon
$o$,
$n$    SELECT r.sim_run_id AS run, r.sim_clock_current AS horizon,
           public.ottoq_policy_get(p_run, 'waits_timed_from_the_gate', 0) >= 1 AS from_the_gate
$n$),
(2, 'public.ottoq_kpi_charge_wait(uuid)',
$o$      FROM public.ottoq_visit_needs vn, h
     WHERE vn.sim_run_id = h.run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= h.horizon
$o$,
$n$      FROM public.ottoq_visit_needs vn LEFT JOIN public.ottoq_visit_gate_times(p_run) g ON g.visit_id = vn.visit_id, h
     WHERE vn.sim_run_id = h.run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= h.horizon
       AND NOT COALESCE(g.on_the_way, false)   -- a car on its way home is not waiting for a charger
$n$),
(3, 'public.ottoq_kpi_charge_wait(uuid)',
$o$    SELECT vn.visit_id, vn.vehicle_id, vn.arrived_at,
$o$,
$n$    SELECT vn.visit_id, vn.vehicle_id, COALESCE(g.gate_at, vn.arrived_at) AS arrived_at,
$n$),
(4, 'public.ottoq_kpi_charge_wait(uuid)',
$o$    SELECT v.*, h.horizon,
$o$,
$n$    SELECT v.*, h.horizon, h.from_the_gate,
$n$),
(5, 'public.ottoq_kpi_charge_wait(uuid)',
$o$           EXTRACT(epoch FROM COALESCE(w.first_plug, w.horizon) - w.arrived_at) / 60.0 AS m
$o$,
$n$           EXTRACT(epoch FROM COALESCE(w.first_plug, w.horizon) - w.arrived_at) / 60.0
             - CASE WHEN w.from_the_gate THEN COALESCE((
                 -- minutes in a wash, detail or service bay on the way to the post are service, not waiting
                 SELECT sum(EXTRACT(epoch FROM upper(z.r) - lower(z.r)) / 60.0)
                   FROM unnest((SELECT range_agg(b.during * tstzrange(w.arrived_at, COALESCE(w.first_plug, w.horizon)))
                                  FROM public.ottoq_stall_bookings b
                                 WHERE b.sim_run_id = p_run AND b.vehicle_id = w.vehicle_id
                                   AND b.state IN ('active', 'done', 'interrupted') AND b.purpose IN ('wash', 'detail', 'service')
                                   AND COALESCE(w.first_plug, w.horizon) > w.arrived_at
                                   AND b.during && tstzrange(w.arrived_at, COALESCE(w.first_plug, w.horizon)))) AS z(r)), 0)
               ELSE 0 END AS m
$n$),
(6, 'public.ottoq_kpi_charge_wait(uuid)',
$o$    'meaning', 'Minutes from a visit''s arrival to its first charging session, for visits that arrived owing a '
               'charge. The p50/p95/max are over visits that charged. A visit still owed at the horizon is waiting: '
               'its minutes so far are a floor on its wait, and p95_wait_floor_min, which counts them at that floor, '
               'is a floor on the true p95. A companion to KPI 5 (p95_time_to_service), whose definition is unchanged.')
$o$,
$n$    'meaning', CASE WHEN (SELECT h.from_the_gate FROM h) THEN
               'Minutes from a car''s arrival at the gate to its first charging session, less the minutes it was in a wash, '
               'detail or service bay on the way, for visits that owed a charge. A visit written while the car was already in '
               'the depot is timed from then, and a car still on its way home is not counted. The p50/p95/max are over visits '
               'that charged. A visit still owed at the horizon is waiting: its minutes so far are a floor on its wait, and '
               'p95_wait_floor_min, which counts them at that floor, is a floor on the true p95. A companion to KPI 5 '
               '(p95_time_to_service), whose definition is unchanged.'
               ELSE
               'Minutes from a visit''s arrival to its first charging session, for visits that arrived owing a '
               'charge. The p50/p95/max are over visits that charged. A visit still owed at the horizon is waiting: '
               'its minutes so far are a floor on its wait, and p95_wait_floor_min, which counts them at that floor, '
               'is a floor on the true p95. A companion to KPI 5 (p95_time_to_service), whose definition is unchanged.' END)
$n$),
(7, 'public.ottoq_visit_outcomes(uuid)',
$o$    FROM v
    JOIN d USING (visit_id)
    LEFT JOIN a USING (visit_id)
$o$,
$n$    FROM v
    JOIN d USING (visit_id)
    LEFT JOIN a USING (visit_id)
    LEFT JOIN public.ottoq_visit_gate_times(p_run) g ON g.visit_id = v.visit_id
$n$),
(8, 'public.ottoq_visit_outcomes(uuid)',
$o$         round((extract(epoch FROM (d.dispatched_at - v.arrived_at)) / 60.0)::numeric, 1),
$o$,
$n$         round((extract(epoch FROM (d.dispatched_at - COALESCE(g.gate_at, v.arrived_at))) / 60.0)::numeric, 1),
$n$),
(9, 'public.ottoq_challenger_waiting(uuid,timestamptz)',
$o$  SELECT DISTINCT ON (vn.vehicle_id) vn.vehicle_id, v.display_name, v.current_soc::numeric, vn.arrived_at,
         round((extract(epoch FROM p_now - vn.arrived_at) / 60.0)::numeric, 1)
    FROM public.ottoq_visit_needs vn JOIN public.vehicles v ON v.id = vn.vehicle_id
$o$,
$n$  SELECT DISTINCT ON (vn.vehicle_id) vn.vehicle_id, v.display_name, v.current_soc::numeric, COALESCE(g.gate_at, vn.arrived_at),
         round((extract(epoch FROM p_now - COALESCE(g.gate_at, vn.arrived_at)) / 60.0)::numeric, 1)
    FROM public.ottoq_visit_needs vn JOIN public.vehicles v ON v.id = vn.vehicle_id
    LEFT JOIN public.ottoq_visit_gate_times(p_run) g ON g.visit_id = vn.visit_id
$n$),
(10, 'public.ottoq_challenger_taper_tax(uuid)',
$o$    SELECT vn.vehicle_id, vn.arrived_at, (SELECT a FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge' LIMIT 1) AS ca
      FROM public.ottoq_visit_needs vn, r
     WHERE vn.sim_run_id = p_run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= r.sim_clock_current
$o$,
$n$    SELECT vn.vehicle_id, COALESCE(g.gate_at, vn.arrived_at) AS arrived_at, (SELECT a FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge' LIMIT 1) AS ca
      FROM public.ottoq_visit_needs vn LEFT JOIN public.ottoq_visit_gate_times(p_run) g ON g.visit_id = vn.visit_id, r
     WHERE vn.sim_run_id = p_run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= r.sim_clock_current
       AND NOT COALESCE(g.on_the_way, false)
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0871_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0871 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0871 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0871_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0871_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0871_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0871 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0871_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'waits_timed_from_the_gate';
  b record; v_off jsonb; v_off_out text; v_res jsonb; v jsonb := '{}'::jsonb; w jsonb;
BEGIN
  SELECT * INTO b FROM _0871_before;
  IF NOT FOUND THEN
    INSERT INTO _0871_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}');
    RETURN;
  END IF;
  IF (SELECT public.ottoq_policy_get(b.run, k, 0)) <> 0 THEN RAISE EXCEPTION '0871 V3: the switch is on already'; END IF;
  v_off := public.ottoq_kpi_charge_wait(b.run);
  SELECT md5(COALESCE(string_agg(o::text, ';' ORDER BY o::text), '')) INTO v_off_out FROM public.ottoq_visit_outcomes(b.run) o;
  IF v_off IS DISTINCT FROM b.waits OR v_off_out IS DISTINCT FROM b.outcomes THEN
    RAISE EXCEPTION '0871 V3: the switch is off and a report has changed: % was %', v_off, b.waits;
  END IF;
  BEGIN
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', b.run, k, 1, '0871 self-test');
    w := public.ottoq_kpi_charge_wait(b.run);
    v := jsonb_build_object('run', b.run, 'before', b.waits - 'meaning', 'from_the_gate', w - 'meaning', 'says_so', w->>'meaning' LIKE '%at the gate%',
           'gate_times', (SELECT count(*) FROM public.ottoq_visit_gate_times(b.run) g WHERE g.gate_at IS NOT NULL),
           'on_the_way', (SELECT count(*) FROM public.ottoq_visit_gate_times(b.run) g WHERE g.on_the_way),
           'gate_before_the_call', (SELECT count(*) FROM public.ottoq_visit_gate_times(b.run) g JOIN public.ottoq_visit_needs n ON n.visit_id = g.visit_id WHERE g.gate_at < n.arrived_at),
           'longer_from_the_gate', (SELECT count(*) FROM public.ottoq_visit_outcomes(b.run) o
                                     WHERE o.door_min > round((EXTRACT(epoch FROM (o.departed_at - o.arrived_at)) / 60.0)::numeric, 1)));
    RAISE EXCEPTION USING ERRCODE = 'P0871', MESSAGE = v::text;
  EXCEPTION WHEN SQLSTATE 'P0871' THEN
    v_res := SQLERRM::jsonb;
  END;
  IF NOT (v_res->>'says_so')::boolean OR (v_res->>'gate_before_the_call')::integer <> 0 OR (v_res->>'longer_from_the_gate')::integer <> 0
     OR COALESCE((v_res#>>'{from_the_gate,max_wait_min}')::numeric, 0) > COALESCE((v_res#>>'{before,max_wait_min}')::numeric, 0) THEN
    RAISE EXCEPTION '0871 V3: the switch is on and a wait grew, or the report does not say which clock it used: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0871 V3: the self-test left something behind'; END IF;
  INSERT INTO _0871_selftest VALUES (v_res || '{"ran": true}'::jsonb);
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0871_a_wait_for_a_charger_is_timed_from_the_gate_and_not_from_the_call_home', false, false,
  '0871: a wait for a charger, and the minutes from door to door, are timed from the gate and not from the call home, behind the switch waits_timed_from_the_gate, which is 0. Two reports and two readings of the challenger. No step of the engine reads them, so no certification is needed.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0871_selftest LIMIT 1), 'no result'), now());
COMMIT;

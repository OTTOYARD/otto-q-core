-- migration-version: 20261204050253
-- migration-name:    0856_a_visit_still_open_has_no_verdict_and_a_car_on_site_before_the_run_still_leaves_a_custody_record
--
-- 0856  **A visit still open has no verdict, and a car that was on site before the run began still leaves a custody
--        record when it goes out.**
--
-- WHY. 0855 (applied 10:42 PM CT on 2026-12-03) gave each visit a custody record: the car's arrival pass paired with its
--   exit pass. Read on the first demo run after it (79734636, started 10:44 PM CT; read at 04:57:06 UTC, 10:57 PM CT, sim
--   clock 14:12), the record said two wrong things to the owners' cockpits:
--   (a) all 5 visits still in custody read contract_met = false. The column was (out pass exists AND verdict 'clear'),
--       which is false, not unknown, while the car is still in the depot. ottoq_gate_board hands the record to OrchestrAV
--       and OTTO-PULSE whole (to_jsonb(c)), so each owner would have seen every car still being served as a broken
--       contract. A car still in the depot has no departure, so it has no verdict yet.
--   (b) the 4 cars that had gone out through the exit arch had no custody record at all, because each was on site when
--       the run began and so had no arrival pass to pair with. Their exit passes are signed and on the board's pass list,
--       but the record an owner reads ("did my car leave ready?") skipped them. At a real depot this is every car on site
--       the day the arches go in, and every car on site when a run starts in the twin.
--
-- §1 WHAT THIS CHANGES. public.ottoq_visit_custody, same 32 columns in the same order, and two at the end:
--   (a) contract_met is NULL while the visit is open, and (departure verdict = 'clear') once the car has gone out.
--   (b) custody_state: 'in_custody' (no exit pass yet), 'returned_ready' (exit verdict clear: nothing open, its charge at
--       its effective target, rule 9) or 'returned_with_open_work' (the exit arch raised gate.departed_with_open_work).
--   (c) custody_began: 'arrival_pass', or 'before_the_run' for an exit pass with no arrival pass before it in the same
--       run. Such a record has the exit half only: no arrival time, no arrival reading, and damage_in_custody NULL
--       (unknown: nothing read the car when its custody began), never '[]' (none found). Its services are the service
--       records issued to that car in the run up to its exit.
--   public.ottoq_gate_board: unchanged except that it orders custody records by arrival, or by departure where there was
--   no arrival, so a record with no arrival time does not sort to the top of the list and take the limit.
--   The view and the board change no engine state, read no dial and refuse nothing; the exit arch still confirms and never
--   decides (rule 9).
--
-- §2 CHECKS (in this file, read over every gate pass in the table, live run included):
--   V1 no open visit (no exit pass) carries a verdict: contract_met NULL and custody_state 'in_custody' on every one.
--   V2 every closed record's contract_met equals (departure verdict = 'clear'), and its custody_state agrees.
--   V3 every exit pass is in exactly one custody record and every arrival pass in exactly one, so no departure is missing
--      and none is counted twice.
--   V4 the board's custody list holds as many records as the view does for its run, and its first record is no older than
--      any other (by arrival, or departure where there was none).
--
-- §5 CLASSIFICATION. forces_recert FALSE: a view and a read-only function; no engine write, event or atom changes.
--   forces_dial_restart FALSE.
--
-- APPLIED 2026-12-04 at 05:02:53 UTC (11:02 PM CT on 2026-12-03), ledger 20261204050253, through apply_migration, on the
--   first send, while demo run 79734636 was live (the file changes a view and a read-only function and has no live-run
--   guard). The ledger holds this whole file byte for byte as committed before this note and the version line, without
--   its final newline (md5 2d73fa6bcee66a23dd8afc6250ef1bdd). Checks at the apply, over every gate pass in the table (all
--   on that run): 7 arrival passes and 6 exit passes, each in exactly one custody record; 7 visits open, none with a
--   verdict; 6 closed, all 6 begun before the run, all returned_ready; the board listed all 13 records.
--
-- ROLLBACK: re-run 0855's CREATE VIEW public.ottoq_visit_custody (after DROP VIEW public.ottoq_visit_custody) and its
--   CREATE FUNCTION public.ottoq_gate_board as CREATE OR REPLACE; DELETE FROM public.ottoq_cert_lineage WHERE name LIKE
--   '0856_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0856 P0: a certification is in flight'; END IF;
  IF to_regclass('public.ottoq_visit_custody') IS NULL
     OR to_regprocedure('public.ottoq_gate_board(uuid,uuid,uuid,integer)') IS NULL
     OR to_regprocedure('public.ottoq_exit_arch(uuid)') IS NULL THEN
    RAISE EXCEPTION '0856 P1: 0855 is not applied';
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_schema = 'public' AND table_name = 'ottoq_visit_custody' AND column_name = 'custody_state')
     OR EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0856_%') THEN
    RAISE EXCEPTION '0856 P2: already applied';
  END IF;
END $pre$;

-- ──────────────────────────────────────────────────────────────────────────── one custody record per visit
CREATE OR REPLACE VIEW public.ottoq_visit_custody AS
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
  CASE WHEN o.pass_id IS NULL THEN NULL ELSE o.verdict = 'clear' END AS contract_met,
  i.pass_id                                     AS in_pass_id,
  o.pass_id                                     AS out_pass_id,
  i.signature                                   AS in_signature,
  o.signature                                   AS out_signature,
  CASE WHEN o.pass_id IS NULL THEN 'in_custody'
       WHEN o.verdict = 'clear' THEN 'returned_ready'
       ELSE 'returned_with_open_work' END       AS custody_state,
  'arrival_pass'::text                          AS custody_began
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
WHERE i.direction = 'in'
UNION ALL
-- a car on site before the run began: its first exit pass of the run, with no arrival pass before it
SELECT
  o.sim_run_id, o.data_source, o.depot_id, o.vehicle_id, o.fleet_operator_id, o.asset_class_code,
  o.visit_id,
  NULL::timestamptz, o.passed_at, NULL::numeric,
  NULL::text, o.identity->>'by',
  NULL::text, o.verdict,
  NULL::numeric, (o.readings #>> '{charge,soc_pct}')::numeric,
  NULL::numeric, (o.readings #>> '{tires,tread_mm}')::numeric,
  NULL::numeric, (o.readings ->> 'exterior_soil')::numeric,
  NULL::jsonb, o.readings->'body_damage',
  NULL::jsonb,
  s.services, s.sdr_count, s.energy_kwh,
  o.open_items,
  o.verdict = 'clear',
  NULL::uuid, o.pass_id,
  NULL::text, o.signature,
  CASE WHEN o.verdict = 'clear' THEN 'returned_ready' ELSE 'returned_with_open_work' END,
  'before_the_run'::text
FROM public.ottoq_gate_passes o
LEFT JOIN LATERAL (
  SELECT COALESCE(jsonb_agg(r.operation_code ORDER BY r.ended_at), '[]'::jsonb) AS services,
         count(*) AS sdr_count, round(COALESCE(sum(r.energy_kwh), 0), 2) AS energy_kwh
    FROM public.ottoq_service_detail_records r
   WHERE r.vehicle_id = o.vehicle_id AND r.sim_run_id IS NOT DISTINCT FROM o.sim_run_id
     AND r.ended_at <= o.passed_at) s ON true
WHERE o.direction = 'out'
  AND NOT EXISTS (SELECT 1 FROM public.ottoq_gate_passes p
                   WHERE p.vehicle_id = o.vehicle_id AND p.sim_run_id IS NOT DISTINCT FROM o.sim_run_id
                     AND p.passed_at <= o.passed_at AND p.pass_id <> o.pass_id
                     AND (p.direction = 'in' OR p.passed_at < o.passed_at));
COMMENT ON VIEW public.ottoq_visit_custody IS
  '0855, 0856: one custody record per car per visit: its arrival pass paired with its next exit pass in the same run, '
  'or, for a car on site before the run began, its first exit pass alone (custody_began before_the_run). Condition in '
  'and out, the damage that appeared in the depot''s custody (NULL where nothing read the car when custody began), the '
  'service records issued, custody_state (in_custody, returned_ready, returned_with_open_work) and contract_met (NULL '
  'while the car is still in the depot; then whether it went out with nothing open, its charge at its effective target '
  'included: rule 9).';

-- ─────────────────────────────────────────────────────────────────────────────── the cockpits' one read
CREATE OR REPLACE FUNCTION public.ottoq_gate_board(p_depot_id uuid, p_fleet_operator_id uuid DEFAULT NULL,
                                        p_sim_run_id uuid DEFAULT NULL, p_limit integer DEFAULT 200)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
/* 0855, 0856. The gate arches' passes, custody records and alerts of one run at one depot, newest first, read-only.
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

  SELECT COALESCE(jsonb_agg(x ORDER BY COALESCE(x->>'arrived_at', x->>'departed_at') DESC), '[]'::jsonb) INTO v_custody FROM (
    SELECT to_jsonb(c) - 'in_signature' - 'out_signature' || jsonb_build_object('vehicle', ve.display_name, 'owner', fo.name) AS x
      FROM public.ottoq_visit_custody c
      LEFT JOIN public.vehicles ve ON ve.id = c.vehicle_id
      LEFT JOIN public.fleet_operators fo ON fo.id = c.fleet_operator_id
     WHERE c.depot_id = p_depot_id AND c.sim_run_id IS NOT DISTINCT FROM v_run
       AND (p_fleet_operator_id IS NULL OR c.fleet_operator_id = p_fleet_operator_id)
     ORDER BY COALESCE(c.arrived_at, c.departed_at) DESC LIMIT v_lim) s;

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
  '0855, 0856: the gate arches'' passes, custody records and alerts of a run, read-only. Owner named: that owner''s cars '
  'only (OrchestrAV, rule 14). None: every owner''s (OTTO-PULSE). Custody records newest first by arrival, or by '
  'departure where custody began before the run.';

-- ──────────────────────────────────────────────────────────────────────────────────────────────── checks
CREATE TEMP TABLE _0856_probe_result (result jsonb) ON COMMIT DROP;

DO $v$
DECLARE
  v_open int; v_bad_open int; v_closed int; v_bad_closed int; v_before int;
  v_out int; v_out_rows int; v_out_distinct int; v_in int; v_in_rows int; v_in_distinct int;
  v_run uuid; v_board jsonb; v_view_n int; v_first timestamptz; v_newest timestamptz;
BEGIN
  SELECT count(*) FILTER (WHERE out_pass_id IS NULL),
         count(*) FILTER (WHERE out_pass_id IS NULL AND (contract_met IS NOT NULL OR custody_state <> 'in_custody')),
         count(*) FILTER (WHERE out_pass_id IS NOT NULL),
         count(*) FILTER (WHERE out_pass_id IS NOT NULL AND (contract_met IS DISTINCT FROM (departure_verdict = 'clear')
                            OR custody_state <> CASE WHEN departure_verdict = 'clear' THEN 'returned_ready'
                                                     ELSE 'returned_with_open_work' END)),
         count(*) FILTER (WHERE custody_began = 'before_the_run')
    INTO v_open, v_bad_open, v_closed, v_bad_closed, v_before
    FROM public.ottoq_visit_custody;
  IF v_bad_open > 0 THEN RAISE EXCEPTION '0856 V1: % of % open visits carry a verdict', v_bad_open, v_open; END IF;
  IF v_bad_closed > 0 THEN RAISE EXCEPTION '0856 V2: % of % closed records disagree with their exit verdict', v_bad_closed, v_closed; END IF;

  SELECT count(*) FILTER (WHERE direction = 'out'), count(*) FILTER (WHERE direction = 'in')
    INTO v_out, v_in FROM public.ottoq_gate_passes;
  SELECT count(out_pass_id), count(DISTINCT out_pass_id), count(in_pass_id), count(DISTINCT in_pass_id)
    INTO v_out_rows, v_out_distinct, v_in_rows, v_in_distinct FROM public.ottoq_visit_custody;
  IF v_out_rows <> v_out OR v_out_distinct <> v_out THEN
    RAISE EXCEPTION '0856 V3: % exit passes, % in custody records (% distinct)', v_out, v_out_rows, v_out_distinct;
  END IF;
  IF v_in_rows <> v_in OR v_in_distinct <> v_in THEN
    RAISE EXCEPTION '0856 V3: % arrival passes, % in custody records (% distinct)', v_in, v_in_rows, v_in_distinct;
  END IF;

  SELECT g.sim_run_id INTO v_run FROM public.ottoq_gate_passes g
   WHERE g.depot_id = '11111111-1111-1111-1111-111111111111' ORDER BY g.recorded_at DESC LIMIT 1;
  IF v_run IS NOT NULL THEN
    v_board := public.ottoq_gate_board('11111111-1111-1111-1111-111111111111', NULL, v_run, 1000);
    SELECT count(*), max(COALESCE(arrived_at, departed_at)) INTO v_view_n, v_newest
      FROM public.ottoq_visit_custody WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND sim_run_id = v_run;
    IF jsonb_array_length(v_board->'custody') <> v_view_n THEN
      RAISE EXCEPTION '0856 V4: the board lists % custody records, the view % (run %)', jsonb_array_length(v_board->'custody'), v_view_n, v_run;
    END IF;
    IF v_view_n > 0 THEN
      v_first := COALESCE(v_board->'custody'->0->>'arrived_at', v_board->'custody'->0->>'departed_at')::timestamptz;
      IF v_first IS DISTINCT FROM v_newest THEN
        RAISE EXCEPTION '0856 V4: the board''s first custody record is %, the newest %', v_first, v_newest;
      END IF;
    END IF;
  END IF;

  INSERT INTO _0856_probe_result VALUES (jsonb_build_object(
    'open', v_open, 'closed', v_closed, 'before_the_run', v_before, 'exit_passes', v_out, 'arrival_passes', v_in,
    'run', v_run, 'board_custody', COALESCE(v_view_n, 0)));
  RAISE NOTICE '0856 checks: %', (SELECT result FROM _0856_probe_result);
END $v$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0856_a_visit_still_open_has_no_verdict_and_a_car_on_site_before_the_run_still_leaves_a_custody_record', false, false,
        'ottoq_visit_custody: contract_met NULL while a visit is open; custody_state and custody_began added; a car on site '
        || 'before the run gets a record from its exit pass. ottoq_gate_board orders custody by arrival, else departure. '
        || 'Checks at apply: ' || COALESCE((SELECT result::text FROM _0856_probe_result LIMIT 1), 'no result'), now());
COMMIT;

-- migration-version: 20261205014648
-- migration-name:    0864_the_twin_snapshot_carries_each_wheel_walls_sets_and_the_cell_each_stands_in
--
-- 0864  **Each wheel set in a wall has a numbered cell, and the twin's snapshot carries each wall's sets, so the yard
--        draws the stock OTTO-Q holds and not a stand-in.**
--
-- WHY. 0862 gave OTTO-Q the wheel walls' stock (a set of 4 wheels for a named car, in the wall of one service bay), and
--   db/checks/0503 section 4 left this open: "The twin's snapshot does not carry the walls; the 3D bay still draws a
--   stand-in stock." A renderer only draws (ottoyarddepot-sim AGENTS.md), so the twin must say what each wall holds.
--   A count is not enough to draw from: when a set leaves a wall, the sets that stay must not move, so each set needs a
--   place of its own. Chase, 2026-12-05: "Go build the next phase: the yard reads the wall's real stock".
--
-- §1 WHAT THIS DOES.
--   public.ottoq_wheel_sets.wall_cell (integer, NULL unless the set is in a wall): the set's cell in its wall, from 0,
--     counted apart for new sets (the upper tier) and worn sets (the floor tier). One set cell is the place of the 4
--     wheels of one set: 2 wheel cells in each side wall of the bay.
--   Trigger ottoq_wheel_sets_take_cell (BEFORE INSERT OR UPDATE, row): a set that enters a wall takes the lowest cell
--     no other set of its kind holds in that wall; a set that stays keeps its cell; a set that leaves has none. So no
--     function that moves a set (the load, the fitting, a person's receipt or collection, the twin's injector) changes.
--     There is no unique index on (wall, kind, cell): two writers at one moment could give two sets one cell, which
--     would be drawn wrong, and an index would turn that into a raised error inside a tick. Not seen; named here.
--   The sets in a wall at the apply take cells in the order they were loaded.
--   public.ottoq_wheel_wall_board: each set in `sets` also carries its `cell`.
--   public.ottoq_wheel_walls_state(run) -> jsonb array, one element for each wheel wall of the run's depot:
--     {stall_id, stall_code, new_set_cells, worn_set_cells,
--      new_sets:  [{set_id, vehicle_id, cell}],   -- in the upper tier
--      worn_sets: [{set_id, vehicle_id, cell}]}   -- in the floor tier
--     Only the sets of the world this run drew (drawn_for_run): an older run's snapshot shows its walls empty, because
--     the sets are one row a car across runs, as the need profile is (G163). A depot with no wall gives [].
--   public.ottoq_twin_snapshot adds it as `wheel_walls`; an older reader ignores the key.
--
-- §2 WHAT THIS DOES NOT DO. No decision reads the cell or the snapshot: which bay a car is sent to is 0862's and 0863's
--   rule, unchanged. Nothing a car needs changes (rule 9), no setting (10), no test (12), no ceiling (13). The sets on
--   order and on site are not in the snapshot: they are in no wall. Read them in public.ottoq_wheel_sets_waiting.
--
-- §3 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the snapshot's body
--   (md5 of prosrc). P2 once. V1 the anchor matched once and the snapshot is stored as patched, from its pre-image.
--   V2 after the backfill no two sets of one kind in one wall share a cell, and no cell is at or past the wall's count.
--   V3 a probe, rolled back, on the twin depot's newest finished run, with the depot's sets cleared: 3 new sets enter
--   NASH-SVC-01's wall and read cells 0, 1, 2; the set in cell 1 is fitted and reads no cell, and the other 2 keep 0
--   and 2; its worn set reads cell 0 of the floor tier; a fourth new set takes cell 1; and the snapshot's
--   `wheel_walls` is the function's answer and names those sets in those cells.
--
-- §4 CLASSIFICATION. forces_recert FALSE (no decision reads it). forces_dial_restart FALSE.
--
-- APPLIED 2026-12-05 at 01:46:48 UTC (7:46 PM CT on 2026-12-04), ledger 20261205014648, through apply_migration, on the
--   first send, with no dry run before it (the file is one transaction, so a failed check would have written nothing).
--   No run was live. The ledger holds this whole file byte for byte as committed before this note and the version
--   line (md5 6cc6051a3027735247f1833c9ddcacb7). V3 at the apply: 3 sets in read cells 0, 1, 2; the fitted set read no
--   cell and the other 2 kept 0 and 2; its worn set read cell 0; the fourth set took cell 1; the snapshot agreed.
--   Read after the apply: md5(prosrc) of public.ottoq_twin_snapshot b7f5d12fad1d617700fdb7632b29db4e (was
--   31a20cddc7b182408d011831609585cb); the 2 worn sets left in the walls by run 1723c09e each read cell 0.
--   CHECKED ON A DEMO RUN: db/checks/0504.
--
-- ROLLBACK: EXECUTE the `definition` rows in ottoq_schema_snapshots WHERE label = '0864_pre' (the snapshot function
--   and the board view); DROP TRIGGER ottoq_wheel_sets_take_cell ON public.ottoq_wheel_sets; DROP FUNCTION
--   public.ottoq_wheel_sets_take_cell(); DROP FUNCTION public.ottoq_wheel_walls_state(uuid); ALTER TABLE
--   public.ottoq_wheel_sets DROP COLUMN wall_cell; DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0864_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0864 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0864 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_twin_snapshot(uuid)'))
     IS DISTINCT FROM '31a20cddc7b182408d011831609585cb' THEN
    RAISE EXCEPTION '0864 P1: public.ottoq_twin_snapshot is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0864_%')
     OR to_regprocedure('public.ottoq_wheel_walls_state(uuid)') IS NOT NULL
     OR EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_schema = 'public' AND table_name = 'ottoq_wheel_sets' AND column_name = 'wall_cell') THEN
    RAISE EXCEPTION '0864 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0864_pre', 'function', 'public', f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_twin_snapshot(uuid)']) AS f;
INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0864_pre', 'view', 'public', 'public.ottoq_wheel_wall_board',
       'CREATE OR REPLACE VIEW public.ottoq_wheel_wall_board WITH (security_invoker = true) AS ' || pg_get_viewdef('public.ottoq_wheel_wall_board'::regclass),
       md5(pg_get_viewdef('public.ottoq_wheel_wall_board'::regclass));

-- §A the cell
ALTER TABLE public.ottoq_wheel_sets
  ADD COLUMN wall_cell integer CHECK (wall_cell IS NULL OR wall_cell >= 0);
COMMENT ON COLUMN public.ottoq_wheel_sets.wall_cell IS
  '0864: the set''s cell in its wall, from 0, counted apart for new sets (upper tier) and worn sets (floor tier). NULL '
  'unless the set is in a wall. Given by the trigger ottoq_wheel_sets_take_cell; a set keeps its cell while it stays.';

CREATE FUNCTION public.ottoq_wheel_sets_take_cell() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $f$
-- 0864: a set that enters a wall takes the lowest free cell of its kind there; one that stays keeps its cell; one that
-- leaves has none.
BEGIN
  IF NEW.state IS DISTINCT FROM 'in_wall' OR NEW.wall_stall_id IS NULL THEN
    NEW.wall_cell := NULL;
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.state = 'in_wall' AND OLD.wall_stall_id = NEW.wall_stall_id AND OLD.kind = NEW.kind
     AND OLD.wall_cell IS NOT NULL THEN
    NEW.wall_cell := OLD.wall_cell;
    RETURN NEW;
  END IF;
  SELECT min(g.n) INTO NEW.wall_cell
    FROM generate_series(0, (SELECT count(*)::int FROM public.ottoq_wheel_sets x
                              WHERE x.wall_stall_id = NEW.wall_stall_id AND x.kind = NEW.kind AND x.state = 'in_wall')) AS g(n)
   WHERE NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_sets x
                      WHERE x.wall_stall_id = NEW.wall_stall_id AND x.kind = NEW.kind AND x.state = 'in_wall'
                        AND x.wall_cell = g.n AND x.set_id IS DISTINCT FROM NEW.set_id);
  RETURN NEW;
END $f$;
CREATE TRIGGER ottoq_wheel_sets_take_cell BEFORE INSERT OR UPDATE ON public.ottoq_wheel_sets
  FOR EACH ROW EXECUTE FUNCTION public.ottoq_wheel_sets_take_cell();

-- the sets in a wall now take cells in the order they were loaded (one at a time, so each sees the ones before it)
DO $fill$
DECLARE r record;
BEGIN
  FOR r IN SELECT set_id FROM public.ottoq_wheel_sets WHERE state = 'in_wall'
            ORDER BY wall_stall_id, kind, loaded_at NULLS LAST, created_at, set_id LOOP
    UPDATE public.ottoq_wheel_sets SET wall_cell = NULL WHERE set_id = r.set_id;
  END LOOP;
END $fill$;

-- §B the reads
CREATE OR REPLACE VIEW public.ottoq_wheel_wall_board WITH (security_invoker = true) AS
SELECT w.depot_id, w.stall_id, st.stall_code, w.new_set_cells, w.worn_set_cells,
       (SELECT count(*)::int FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.kind = 'new' AND s.state = 'in_wall') AS new_sets,
       (SELECT count(*)::int FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.kind = 'worn' AND s.state = 'in_wall') AS worn_sets,
       COALESCE((SELECT jsonb_agg(jsonb_build_object('set_id', s.set_id, 'kind', s.kind, 'vehicle_id', s.vehicle_id,
                                    'fleet_operator_id', s.fleet_operator_id, 'loaded_at', s.loaded_at, 'cell', s.wall_cell)
                                  ORDER BY s.kind, s.loaded_at, s.vehicle_id)
                   FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.state = 'in_wall'), '[]'::jsonb) AS sets
  FROM public.ottoq_wheel_walls w JOIN public.stalls st ON st.id = w.stall_id;
COMMENT ON VIEW public.ottoq_wheel_wall_board IS
  '0862, 0864: each wheel wall, its cells and the sets in it, each with its car, its owner and its cell.';

CREATE FUNCTION public.ottoq_wheel_walls_state(p_sim_run_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0864: each wheel wall of the run's depot and the sets of this run's world that stand in it, each with its cell.
  -- Read-only and total: no decision reads it.
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'stall_id', w.stall_id, 'stall_code', st.stall_code,
           'new_set_cells', w.new_set_cells, 'worn_set_cells', w.worn_set_cells,
           'new_sets', COALESCE((SELECT jsonb_agg(jsonb_build_object('set_id', s.set_id, 'vehicle_id', s.vehicle_id, 'cell', s.wall_cell)
                                                  ORDER BY s.wall_cell, s.set_id)
                                   FROM public.ottoq_wheel_sets s
                                  WHERE s.wall_stall_id = w.stall_id AND s.kind = 'new' AND s.state = 'in_wall'
                                    AND s.drawn_for_run = r.sim_run_id), '[]'::jsonb),
           'worn_sets', COALESCE((SELECT jsonb_agg(jsonb_build_object('set_id', s.set_id, 'vehicle_id', s.vehicle_id, 'cell', s.wall_cell)
                                                   ORDER BY s.wall_cell, s.set_id)
                                    FROM public.ottoq_wheel_sets s
                                   WHERE s.wall_stall_id = w.stall_id AND s.kind = 'worn' AND s.state = 'in_wall'
                                     AND s.drawn_for_run = r.sim_run_id), '[]'::jsonb))
         ORDER BY st.stall_code), '[]'::jsonb)
    FROM public.ottoq_sim_runs r
    JOIN public.ottoq_wheel_walls w ON w.depot_id = r.depot_id
    JOIN public.stalls st ON st.id = w.stall_id
   WHERE r.sim_run_id = p_sim_run_id
$f$;
COMMENT ON FUNCTION public.ottoq_wheel_walls_state(uuid) IS
  '0864: each wheel wall of the run''s depot and the sets of this run''s world in it (new in the upper tier, worn in the '
  'floor tier), each with its car and its cell. The twin snapshot carries it as `wheel_walls`. Read-only.';
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_walls_state(uuid) TO authenticated, service_role;

-- §C the snapshot
CREATE TEMP TABLE _0864_patch (c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0864_patch VALUES (
$o$    'hall_doors', public.ottoq_hall_doors(p_sim_run_id),$o$,
$n$    'hall_doors', public.ottoq_hall_doors(p_sim_run_id),
    -- 0864: each service bay's wheel walls: the sets OTTO-Q holds there and the cell each stands in (the yard draws)
    'wheel_walls', public.ottoq_wheel_walls_state(p_sim_run_id),$n$);

DO $patch$
DECLARE p record; v_def text; v_old text; n int;
BEGIN
  SELECT * INTO p FROM _0864_patch;
  v_old := pg_get_functiondef(to_regprocedure('public.ottoq_twin_snapshot(uuid)'));
  n := (length(v_old) - length(replace(v_old, p.c_old, ''))) / length(p.c_old);
  IF n <> 1 THEN RAISE EXCEPTION '0864 V1: the anchor matches % times, not 1', n; END IF;
  v_def := replace(v_old, p.c_old, p.c_new);
  EXECUTE v_def;
  IF pg_get_functiondef(to_regprocedure('public.ottoq_twin_snapshot(uuid)')) IS DISTINCT FROM v_def THEN
    RAISE EXCEPTION '0864 V1: the snapshot is not stored as patched';
  END IF;
  IF md5(replace(v_def, p.c_new, p.c_old)) IS DISTINCT FROM
     (SELECT def_md5 FROM public.ottoq_schema_snapshots
       WHERE label = '0864_pre' AND object_kind = 'function' ORDER BY snapshot_id DESC LIMIT 1) THEN
    RAISE EXCEPTION '0864 V1: the patched definition with the patch reversed is not the snapshot';
  END IF;
END $patch$;

-- V2: the backfill
DO $v2$
DECLARE v_bad int;
BEGIN
  SELECT count(*) INTO v_bad FROM (
    SELECT 1 FROM public.ottoq_wheel_sets WHERE state = 'in_wall'
     GROUP BY wall_stall_id, kind, wall_cell HAVING count(*) > 1 OR wall_cell IS NULL) x;
  IF v_bad > 0 THEN RAISE EXCEPTION '0864 V2: % cells are shared or missing after the backfill', v_bad; END IF;
  SELECT count(*) INTO v_bad
    FROM public.ottoq_wheel_sets s JOIN public.ottoq_wheel_walls w ON w.stall_id = s.wall_stall_id
   WHERE s.state = 'in_wall' AND s.wall_cell >= CASE s.kind WHEN 'new' THEN w.new_set_cells ELSE w.worn_set_cells END;
  IF v_bad > 0 THEN RAISE EXCEPTION '0864 V2: % sets stand past their wall''s cells', v_bad; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_wheel_sets WHERE state <> 'in_wall' AND wall_cell IS NOT NULL) THEN
    RAISE EXCEPTION '0864 V2: a set that is in no wall has a cell';
  END IF;
END $v2$;

-- V3: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0864_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot constant uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_wall uuid; v_clock timestamptz; v_cars uuid[]; v_own uuid[];
  v_r jsonb := '{}'::jsonb; v_detail text; v_snap jsonb; v_w jsonb; i int;
BEGIN
  SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.started_at) INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot AND r.status <> 'running'
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0864 V3: no finished run to probe with'; END IF;
  SELECT w.stall_id INTO v_wall FROM public.ottoq_wheel_walls w JOIN public.stalls st ON st.id = w.stall_id
   WHERE w.depot_id = c_depot ORDER BY st.stall_code LIMIT 1;
  SELECT array_agg(x.id), array_agg(x.fleet_operator_id) INTO v_cars, v_own
    FROM (SELECT v.id, v.fleet_operator_id FROM public.vehicles v WHERE v.home_depot_id = c_depot ORDER BY v.id LIMIT 4) x;
  BEGIN
    DELETE FROM public.ottoq_wheel_sets WHERE depot_id = c_depot;
    FOR i IN 1..3 LOOP
      INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state, wall_stall_id,
                                           ordered_at, on_site_at, loaded_at, note)
      VALUES (c_depot, v_cars[i], v_own[i], v_run, 'new', 'in_wall', v_wall, v_clock, v_clock, v_clock, '0864 probe');
    END LOOP;
    v_r := v_r || jsonb_build_object('three_in', (SELECT jsonb_agg(s.wall_cell ORDER BY array_position(v_cars, s.vehicle_id))
                                                    FROM public.ottoq_wheel_sets s WHERE s.kind = 'new' AND s.state = 'in_wall'));
    -- the set in cell 1 is fitted, and its old wheels are a worn set in the floor tier
    UPDATE public.ottoq_wheel_sets SET state = 'fitted', fitted_at = v_clock, fitted_in_stall_id = v_wall
     WHERE vehicle_id = v_cars[2] AND kind = 'new';
    INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state, wall_stall_id, loaded_at, note)
    VALUES (c_depot, v_cars[2], v_own[2], v_run, 'worn', 'in_wall', v_wall, v_clock, '0864 probe');
    v_r := v_r || jsonb_build_object(
      'fitted_cell', (SELECT to_jsonb(s.wall_cell) FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_cars[2] AND s.kind = 'new'),
      'stay', (SELECT jsonb_agg(s.wall_cell ORDER BY array_position(v_cars, s.vehicle_id))
                 FROM public.ottoq_wheel_sets s WHERE s.kind = 'new' AND s.state = 'in_wall'),
      'worn_cell', (SELECT s.wall_cell FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_cars[2] AND s.kind = 'worn'));
    INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state, wall_stall_id,
                                         ordered_at, on_site_at, loaded_at, note)
    VALUES (c_depot, v_cars[4], v_own[4], v_run, 'new', 'in_wall', v_wall, v_clock, v_clock, v_clock, '0864 probe');
    v_r := v_r || jsonb_build_object('fourth_cell', (SELECT s.wall_cell FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = v_cars[4] AND s.kind = 'new'));
    v_snap := public.ottoq_twin_snapshot(v_run);
    SELECT e INTO v_w FROM jsonb_array_elements(v_snap -> 'wheel_walls') e WHERE (e ->> 'stall_id')::uuid = v_wall;
    v_r := v_r || jsonb_build_object(
      'snapshot_agrees', (v_snap -> 'wheel_walls') = public.ottoq_wheel_walls_state(v_run),
      'walls', jsonb_array_length(v_snap -> 'wheel_walls'),
      'snap_new', (SELECT jsonb_agg(jsonb_build_array(array_position(v_cars, (e ->> 'vehicle_id')::uuid), e -> 'cell') ORDER BY (e ->> 'cell')::int)
                     FROM jsonb_array_elements(v_w -> 'new_sets') e),
      'snap_worn', (SELECT jsonb_agg(jsonb_build_array(array_position(v_cars, (e ->> 'vehicle_id')::uuid), e -> 'cell') ORDER BY (e ->> 'cell')::int)
                      FROM jsonb_array_elements(v_w -> 'worn_sets') e));
    RAISE EXCEPTION USING ERRCODE = 'OQ864', MESSAGE = '0864 V3 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ864' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0864_probe_result (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE v_r jsonb := pg_temp._0864_probe();
BEGIN
  IF (v_r -> 'three_in') IS DISTINCT FROM '[0, 1, 2]'::jsonb OR (v_r -> 'fitted_cell') IS DISTINCT FROM 'null'::jsonb
     OR (v_r -> 'stay') IS DISTINCT FROM '[0, 2]'::jsonb OR (v_r -> 'worn_cell') IS DISTINCT FROM '0'::jsonb
     OR (v_r -> 'fourth_cell') IS DISTINCT FROM '1'::jsonb OR (v_r ->> 'snapshot_agrees') IS DISTINCT FROM 'true'
     OR (v_r -> 'snap_new') IS DISTINCT FROM '[[1, 0], [4, 1], [3, 2]]'::jsonb
     OR (v_r -> 'snap_worn') IS DISTINCT FROM '[[2, 0]]'::jsonb THEN
    RAISE EXCEPTION '0864 V3: the cells are not as the rule gives them: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_wheel_sets WHERE note = '0864 probe') THEN
    RAISE EXCEPTION '0864 V3: the probe left something behind';
  END IF;
  INSERT INTO _0864_probe_result VALUES (v_r);
  RAISE NOTICE '0864 V3: %', v_r;
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0864_the_twin_snapshot_carries_each_wheel_walls_sets_and_the_cell_each_stands_in', false, false,
        'ottoq_wheel_sets.wall_cell (a set that enters a wall takes the lowest free cell of its kind and keeps it), and '
        || 'the twin snapshot carries `wheel_walls` (public.ottoq_wheel_walls_state): each wall''s new and worn sets of '
        || 'the run''s world, each with its car and cell. Read-only; no decision reads it. Pre-image 0864_pre. V3 probe '
        || 'at apply (rolled back): ' || COALESCE((SELECT result::text FROM _0864_probe_result LIMIT 1), 'no result'), now());
COMMIT;

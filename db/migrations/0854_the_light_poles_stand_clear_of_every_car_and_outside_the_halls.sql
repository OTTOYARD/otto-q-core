-- migration-version: 20261204033341
-- migration-name:    0854_the_light_poles_stand_clear_of_every_car_and_outside_the_halls
--
-- 0854  **The twin depot's eleven light poles stand where the site plan puts them: on footings no recorded car drives
--       through, the three canopy end-caps outside the charging halls, and each row the size of its footing.** Eleven
--       ottoq_site_structures rows (origin_x_ft, origin_y_ft, width_ft, length_ft, absolute_lat, absolute_lng). Nothing
--       else changes, and nothing that decides, or that a certification hashes, reads these rows.
--
-- ══ §1 WHAT CHANGED IN THE WORLD ════════════════════════════════════════════════════════════════════════════════════
--
--   Chase, 2026-12-03 (evening CT): "Go ahead and fix the light pole footings too."
--
--   Each pole stands on a round concrete footing 0.7 plan units (1.0989 ft) in radius. In the twin (ottoyarddepot-sim
--   src/lib/sitePlan.ts, LIGHT_POLES and LIGHT_POLE_FOOTING_R) no solid set held the footings, so no test drove a car
--   against them. Replayed over the twin's five recorded captures, cars drove through four of them: the three west poles
--   at plan x 38 (a west-column staging car's back-out reverses east to a cusp, and its tail corner reaches x 37.6..37.9,
--   past the footing's west edge at 37.3) and canopy B's end-cap. And the three end-caps at y 165.3 stood inside the
--   charging halls the twin closed on 2026-11-30: each footing in its hall's south wall (y 165.6..166.0), each 18-unit
--   pole under the roof the hall carries to y 166. The twin moves the west poles to x 40 (y 60 / 120 / 162 -> 57 / 109.5
--   / 153.5) and the end-caps to y 167.5, makes the footings solids, and writes each pole's footprint as its footing,
--   centred on the pole (it was a 1.5 ft square with its corner, not its centre, on the pole). Replayed at the new
--   positions, the least a car body keeps from any footing is 1.42 plan units (0.68 m, LIGHT-08); with the largest model
--   the twin draws (Lucid Gravity, 5.03 x 2.0 m) it is 1.13 units (0.54 m, LIGHT-02).
--
--   THE DATABASE HAD DRIFTED FURTHER THAN THE TWIN. It held the eleven rows as seeded on 2026-08-06, apart from 0853's
--   move of LIGHT-07 and LIGHT-08 west. So LIGHT-03 still stood inside the south collector's westbound lane and LIGHT-04..06
--   inside the east avenue (the four poles check 9 of the twin's scripts/checkLayoutGeometry.mjs found standing in a lane,
--   which the twin moved and nothing carried here), LIGHT-01..03 stood at plan x 36, and LIGHT-07..09 at y 166. This file
--   writes the seed's eleven rows (ottoyarddepot-sim unreal/layoutSeed.sql, md5 a74e2a495702e513a8f7374d37540cab):
--
--     code       plan (x, y)              origin_x_ft, origin_y_ft             absolute_lat / absolute_lng (new)
--                old        -> new        old                -> new
--     LIGHT-01   (36, 60)   -> (40, 57)       47.0965, 229.2028 ->  52.2771, 232.8135   36.14034262 / -86.77261842
--     LIGHT-02   (36, 120)  -> (40, 109.5)    47.0965, 135.0098 ->  52.2771, 150.3947   36.14011619 / -86.77261842
--     LIGHT-03   (36, 174)  -> (40, 153.5)    47.0965,  50.2362 ->  52.2771,  81.3199   36.13992643 / -86.77261842
--     LIGHT-04   (268, 60)  -> (233.5, 81.7) 411.3091, 229.2028 -> 356.0492, 194.0374   36.14023609 / -86.77158504
--     LIGHT-05   (268, 120) -> (260.5, 81.7) 411.3091, 135.0098 -> 398.4360, 194.0374   36.14023609 / -86.77144085
--     LIGHT-06   (268, 174) -> (260.5, 165)  411.3091,  50.2362 -> 398.4360,  63.2662   36.13987683 / -86.77144085
--     LIGHT-07   (67.5, 166)  -> (67.5, 167.5)    96.5477, 62.7953 ->  95.4488, 59.3415   36.13986605 / -86.77247156
--     LIGHT-08   (132.5, 166) -> (132.5, 167.5)  198.5901, 62.7953 -> 197.4911, 59.3415   36.13986605 / -86.77212443
--     LIGHT-09   (197, 166)   -> (197, 167.5)    299.8474, 62.7953 -> 298.7485, 59.3415   36.13986605 / -86.77177997
--     LIGHT-10   (52, 9)    unmoved           72.2146, 309.2667 ->  71.1156, 308.1678   36.14054963 / -86.77255434
--     LIGHT-11   (218, 29)  unmoved          332.8150, 277.8691 -> 331.7160, 276.7702   36.14046338 / -86.77166782
--
--   width_ft and length_ft 1.5 -> 2.1978 on all eleven (the footing's 1.4 plan units across). LIGHT-10 and LIGHT-11 do
--   not move: their origin moves 1.0989 ft south-west because the footprint is now centred on the pole. Every new
--   latitude and longitude is public.ottoq_local_to_latlng's at the footprint's centre from the depot's origin (36.1397,
--   -86.7728), as for every other structure here: it reproduces the seed's to the eighth decimal on all eleven (read
--   2026-12-04). The stored old values are at the old footprint's centre, 0.75 ft north-east of each pole.
--
-- ══ §2 WHAT THIS FILE DOES NOT CHANGE ═══════════════════════════════════════════════════════════════════════════════
--
--   Any stall, booking, charger, vehicle or other structure; the poles' codes, kind, title, height_ft (28.2579),
--   rotation_deg, status, properties and introduced_in; the 22 lighting_pole rows at other depots (rule 8: the twin depot
--   only; they are fixture copies, and a fixture made after this file copies these rows, through
--   twin.ottoq_grid_fixture_create).
--
-- ══ §3 WHO READS WHAT THIS FILE WRITES (measured 2026-12-04; P2 re-asserts it at apply time) ═══════════════════════
--
--   Three functions name ottoq_site_structures, comment-stripped, and no view does:
--     public.ottoq_twin_depot_layout     serves every structure to the cockpits (x_ft, y_ft, width_ft, length_ft).
--     public.ottoq_check_fence_containment   perimeter_wall structures only. The twin depot's fence is a fence_segment.
--     twin.ottoq_grid_fixture_create     copies a source depot's structures, row for row, into a new fixture depot.
--   No fingerprint or digest reads the table (ottoq_world_fingerprint and its sections, ottoq_boot_state_fingerprint,
--   ottoq_calibration_fingerprint, ottoq_frame_hash_payload, ottoq_twin_run_digest, ottoq_vehicle_scouts_digest: none
--   names it, and none reads tables by dynamic SQL). It carries no trigger and is not in ottoq_run_scope_registry. No
--   engine decision, taxi leg or learned model reads where a light pole stands.
--
--   SO forces_recert AND forces_dial_restart ARE BOTH FALSE, as for 0813 (the other structures-only change).
--
--   db/checks/depot_geometry_guard.sql check 4 tests every stall footprint against lighting_pole structures: 0 stalls
--   inside a pole before and after (computed 2026-12-04 over the twin depot's positioned stalls). The tightest pole is
--   now LIGHT-04 and LIGHT-05, 0.89 ft from the painted box of temporary-block stall 1 south of each (the twin replays a
--   parked car there 1.75 plan units, 0.84 m, from the footing). V2 re-asserts the 0.
--
-- ══ §4 THE EVENTS IT WRITES ═════════════════════════════════════════════════════════════════════════════════════════
--
--   None. ottoq_site_structures carries no trigger, and no signed event names a structure. The file still detaches from
--   any run and names itself (actor_type migration_script, actor_id 0854), as 0853 did.
--
-- ══ §5 WHEN TO APPLY ════════════════════════════════════════════════════════════════════════════════════════════════
--
--   On either side of the twin's pull request: the twin draws its poles from its own site plan, not from this table, and
--   the cockpits draw structures from ottoq_twin_depot_layout. With no run live at the twin depot and no pair or recert
--   runner in flight (P0): nothing in a run reads these rows, but engine migrations are applied between runs.
--
-- APPLIED 2026-12-04 at 03:33:41 UTC (9:33 PM CT on 2026-12-03), ledger 20261204033341, through apply_migration, on the
--   first send. No run was live and no pair or recert runner was in flight (read at 03:32:07 UTC). A dry run ending in a
--   forced raise came first and passed every premise and check, with all 11 poles at the seed's values and lineage
--   false/false. The ledger holds this whole file as committed before this note and the version line (commit 9c7a8490,
--   md5 e899e1c7b4a70f8a4c8e27d06c2bb87c) byte for byte except the file's final newline: the ledger's md5,
--   52e7dc54f875f05a2189d1dda31f0983, is the committed file's without it. Read after the apply (03:33:52 UTC): all 11
--   rows at the table's new origin, latitude and longitude, each 2.1978 x 2.1978 ft; ottoq_twin_depot_layout serves 11 of
--   11 at that place and size; stall-overlap failures 0 and fence failures 0, as before (V4); no event filed as
--   migration_script/0854; 35 structures at the twin depot, as before; the other depots' 22 lighting_pole rows unchanged
--   (V3 compared their md5); ottoq_cert_lineage forces_recert false, forces_dial_restart false.
--   NOT CHECKED ON A DEMO RUN, and why: no function a run calls reads ottoq_site_structures (§3, P2 at apply time), so a
--   run cannot show this change working. The twin's replay of its five recorded captures against the footings as solids
--   is the check (ottoyarddepot-sim src/engine/structureClearance.replay.test.ts: no car body inside any footing).
--
-- CORRECTION 2026-12-04, to §1 (left as applied, because the ledger holds it): cars drove through THREE footings, not
--   four, and canopy B's end-cap was not one of them. Replayed at the old places on the twin's branch, the three west
--   poles' footings were crossed by 0.40, 0.56 and 0.63 plan units (0.19, 0.27, 0.30 m; LIGHT-01, 02, 03), each by a
--   west-column back-out's tail at its cusp. No moving car came within 3.62 units (1.73 m) of an end-cap footing at y
--   165.3. The end-caps' fault was the halls alone: footing in the south wall, pole under the roof. The four came from
--   reading a scan of candidate places (canopy B's footing is crossed from y 169 south) as the old place.

BEGIN;

-- ── P0: no pair, no recert runner, and no live run at the twin depot ──
DO $inflight$
DECLARE v_pairs int; v_runs text;
BEGIN
  SELECT count(*) INTO v_pairs FROM pg_stat_activity
   WHERE (query ILIKE '%ottoq_determinism_pair%' OR query ILIKE '%ottoq_dial_pair%'
          OR query ILIKE '%ottoq_dial_experiment_runner%' OR query ILIKE '%ottoq_ab_pair%'
          -- G194: the recert runner names the pair past pg_stat_activity's 1 kB of query text.
          OR query ILIKE '%ottoq_recert_runner%')
     AND state = 'active' AND pid <> pg_backend_pid();
  IF v_pairs > 0 THEN RAISE EXCEPTION '0854 P0: a pair or the recert runner is running right now'; END IF;

  SELECT string_agg(sim_run_id::text || ' (' || status || ', ' || scenario_code || ')', ', ') INTO v_runs
    FROM public.ottoq_sim_runs
   WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status IN ('initializing', 'running', 'paused');
  IF v_runs IS NOT NULL THEN
    RAISE EXCEPTION '0854 P0: a run is live at the twin depot (%). Apply when it has ended.', v_runs;
  END IF;
END $inflight$;

-- The eleven rows: as stored (read 2026-12-04) and as the seed declares them (unreal/layoutSeed.sql, md5
-- a74e2a495702e513a8f7374d37540cab). The footprint is the footing, 2.1978 ft square, centred on the pole.
CREATE TEMP TABLE _0854_pole (
  structure_code text PRIMARY KEY,
  old_x numeric, old_y numeric, old_wl numeric, old_lat numeric, old_lng numeric,
  new_x numeric, new_y numeric, new_wl numeric, new_lat numeric, new_lng numeric
) ON COMMIT DROP;
INSERT INTO _0854_pole VALUES
  ('LIGHT-01',  47.0965, 229.2028, 1.5, 36.14033174, -86.77263723,  52.2771, 232.8135, 2.1978, 36.14034262, -86.77261842),
  ('LIGHT-02',  47.0965, 135.0098, 1.5, 36.14007297, -86.77263723,  52.2771, 150.3947, 2.1978, 36.14011619, -86.77261842),
  ('LIGHT-03',  47.0965,  50.2362, 1.5, 36.13984007, -86.77263723,  52.2771,  81.3199, 2.1978, 36.13992643, -86.77261842),
  ('LIGHT-04', 411.3091, 229.2028, 1.5, 36.14033174, -86.77139825, 356.0492, 194.0374, 2.1978, 36.14023609, -86.77158504),
  ('LIGHT-05', 411.3091, 135.0098, 1.5, 36.14007297, -86.77139825, 398.4360, 194.0374, 2.1978, 36.14023609, -86.77144085),
  ('LIGHT-06', 411.3091,  50.2362, 1.5, 36.13984007, -86.77139825, 398.4360,  63.2662, 2.1978, 36.13987683, -86.77144085),
  ('LIGHT-07',  96.5477,  62.7953, 1.5, 36.13987457, -86.77246901,  95.4488,  59.3415, 2.1978, 36.13986605, -86.77247156),
  ('LIGHT-08', 198.5901,  62.7953, 1.5, 36.13987457, -86.77212188, 197.4911,  59.3415, 2.1978, 36.13986605, -86.77212443),
  ('LIGHT-09', 299.8474,  62.7953, 1.5, 36.13987457, -86.77177742, 298.7485,  59.3415, 2.1978, 36.13986605, -86.77177997),
  ('LIGHT-10',  72.2146, 309.2667, 1.5, 36.14055169, -86.77255179,  71.1156, 308.1678, 2.1978, 36.14054963, -86.77255434),
  ('LIGHT-11', 332.8150, 277.8691, 1.5, 36.14046544, -86.77166527, 331.7160, 276.7702, 2.1978, 36.14046338, -86.77166782);

-- ── P1: the twin depot has exactly these eleven poles, each at its stored place or already at the new ──
DO $premises$
DECLARE
  v_depot uuid := '11111111-1111-1111-1111-111111111111';
  v_bad   text;
  v_n     int;
BEGIN
  SELECT count(*) INTO v_n FROM public.ottoq_site_structures WHERE depot_id = v_depot AND structure_kind = 'lighting_pole';
  IF v_n <> 11 THEN
    RAISE EXCEPTION '0854 P1: the twin depot has % lighting_pole structures, not 11 — the site record changed since this file was written', v_n;
  END IF;

  SELECT string_agg(t.structure_code, ', ' ORDER BY t.structure_code) INTO v_bad
    FROM _0854_pole t
    LEFT JOIN public.ottoq_site_structures s
      ON s.structure_code = t.structure_code AND s.depot_id = v_depot AND s.structure_kind = 'lighting_pole'
   WHERE s.structure_id IS NULL OR s.status <> 'active'
      OR NOT (   (abs(s.origin_x_ft - t.old_x) <= 0.001 AND abs(s.origin_y_ft - t.old_y) <= 0.001
                  AND abs(s.width_ft - t.old_wl) <= 0.001 AND abs(s.length_ft - t.old_wl) <= 0.001
                  AND abs(s.absolute_lat - t.old_lat) <= 1e-7 AND abs(s.absolute_lng - t.old_lng) <= 1e-7)
              OR (abs(s.origin_x_ft - t.new_x) <= 0.001 AND abs(s.origin_y_ft - t.new_y) <= 0.001
                  AND abs(s.width_ft - t.new_wl) <= 0.001 AND abs(s.length_ft - t.new_wl) <= 0.001
                  AND abs(s.absolute_lat - t.new_lat) <= 1e-7 AND abs(s.absolute_lng - t.new_lng) <= 1e-7));
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0854 P1: poles neither where this file read them nor where it puts them (missing, moved or half-applied): %', v_bad;
  END IF;

  -- each new latitude and longitude is the depot's own conversion at the footprint's centre
  SELECT string_agg(t.structure_code, ', ' ORDER BY t.structure_code) INTO v_bad
    FROM _0854_pole t
   CROSS JOIN public.depots d
   CROSS JOIN LATERAL public.ottoq_local_to_latlng(d.origin_lat, d.origin_lng,
                                                   (t.new_x + t.new_wl / 2)::float8, (t.new_y + t.new_wl / 2)::float8) f
   WHERE d.id = v_depot
     AND (abs(round(f.out_lat, 8) - t.new_lat) > 1e-8 OR abs(round(f.out_lng, 8) - t.new_lng) > 1e-8);
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0854 P1: ottoq_local_to_latlng does not give the seed''s latitude and longitude for: %', v_bad;
  END IF;
END $premises$;

-- ── P2: nobody new reads ottoq_site_structures (the §3 list, from the catalog, comment-stripped) ──
DO $readers$
DECLARE v_new text;
BEGIN
  SELECT string_agg(obj, ', ' ORDER BY obj) INTO v_new FROM (
    SELECT n.nspname || '.' || p.proname AS obj
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname NOT IN ('pg_catalog','information_schema')
       AND regexp_replace(regexp_replace(p.prosrc, '/\*.*?\*/', '', 'g'), '--[^' || chr(10) || ']*', '', 'g')
           ~* 'ottoq_site_structures'
    UNION
    SELECT schemaname || '.' || viewname FROM pg_views
     WHERE schemaname NOT IN ('pg_catalog','information_schema') AND definition ~* 'ottoq_site_structures'
    UNION
    SELECT schemaname || '.' || matviewname FROM pg_matviews WHERE definition ~* 'ottoq_site_structures'
  ) r
  WHERE obj NOT IN ('public.ottoq_check_fence_containment', 'public.ottoq_twin_depot_layout', 'twin.ottoq_grid_fixture_create');
  IF v_new IS NOT NULL THEN
    RAISE EXCEPTION '0854 P2: ottoq_site_structures has readers this file did not measure: % — read them before moving poles', v_new;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid = 'public.ottoq_site_structures'::regclass AND NOT tgisinternal) THEN
    RAISE EXCEPTION '0854 P2: ottoq_site_structures has a trigger now; §4 says it has none';
  END IF;
END $readers$;

-- The before-state, for V1-V4 and the rollback note.
CREATE TEMP TABLE _0854_before ON COMMIT DROP AS
SELECT s.structure_id, s.structure_code, to_jsonb(s) AS row_json
  FROM public.ottoq_site_structures s WHERE s.depot_id = '11111111-1111-1111-1111-111111111111';
CREATE TEMP TABLE _0854_mark ON COMMIT DROP AS
SELECT (SELECT max(event_seq) FROM public.ottoq_events) AS seq0,
       (SELECT count(*) FROM public.ottoq_site_structures WHERE depot_id <> '11111111-1111-1111-1111-111111111111') AS other0,
       (SELECT md5(string_agg(to_jsonb(s)::text, '|' ORDER BY s.structure_id))
          FROM public.ottoq_site_structures s WHERE s.depot_id <> '11111111-1111-1111-1111-111111111111') AS other_md5,
       (public.ottoq_check_stall_overlap('11111111-1111-1111-1111-111111111111'::uuid) ->> 'failure_count')::int AS overlap0,
       jsonb_array_length(public.ottoq_check_fence_containment('11111111-1111-1111-1111-111111111111'::uuid) -> 'failures') AS fence0;

-- ── the change: detached from any live run, and named ──
SELECT set_config('ottoq.sim_run_id', 'none', true),
       set_config('ottoq.actor_type', 'migration_script', true),
       set_config('ottoq.actor_id', '0854', true);

UPDATE public.ottoq_site_structures s
   SET origin_x_ft  = t.new_x,
       origin_y_ft  = t.new_y,
       width_ft     = t.new_wl,
       length_ft    = t.new_wl,
       absolute_lat = t.new_lat,
       absolute_lng = t.new_lng
  FROM _0854_pole t
 WHERE s.structure_code = t.structure_code
   AND s.depot_id = '11111111-1111-1111-1111-111111111111'
   AND s.structure_kind = 'lighting_pole'
   AND (   abs(s.origin_x_ft - t.new_x) > 0.001 OR abs(s.origin_y_ft - t.new_y) > 0.001
        OR abs(s.width_ft - t.new_wl) > 0.001 OR abs(s.length_ft - t.new_wl) > 0.001
        OR abs(s.absolute_lat - t.new_lat) > 1e-7 OR abs(s.absolute_lng - t.new_lng) > 1e-7);

-- ═══ verification ══════════════════════════════════════════════════════════════════════════════════════════════════
DO $verify$
DECLARE
  v_depot  uuid := '11111111-1111-1111-1111-111111111111';
  v_bad    text;
  v_n      int;
  v_moved  int;
  v_ov0    int;
  v_ov1    int;
  v_fe0    int;
  v_fe1    int;
  v_layout jsonb;
  v_cols   text[] := ARRAY['origin_x_ft', 'origin_y_ft', 'width_ft', 'length_ft', 'absolute_lat', 'absolute_lng'];
BEGIN
  -- V1: the eleven at the seed's place and size, every other column of theirs and every other structure at the depot
  -- as it was
  SELECT string_agg(b.structure_code, ', ' ORDER BY b.structure_code) INTO v_bad
    FROM _0854_before b
    JOIN public.ottoq_site_structures s ON s.structure_id = b.structure_id
    LEFT JOIN _0854_pole t ON t.structure_code = b.structure_code AND s.structure_kind = 'lighting_pole'
   WHERE (t.structure_code IS NULL AND to_jsonb(s) IS DISTINCT FROM b.row_json)
      OR (t.structure_code IS NOT NULL
          AND (   abs(s.origin_x_ft - t.new_x) > 0.001 OR abs(s.origin_y_ft - t.new_y) > 0.001
               OR abs(s.width_ft - t.new_wl) > 0.001 OR abs(s.length_ft - t.new_wl) > 0.001
               OR abs(s.absolute_lat - t.new_lat) > 1e-7 OR abs(s.absolute_lng - t.new_lng) > 1e-7
               OR (to_jsonb(s) - v_cols) IS DISTINCT FROM (b.row_json - v_cols)));
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0854 V1: structures not at the seed''s place, or changed beyond it: %', v_bad; END IF;
  IF (SELECT count(*) FROM public.ottoq_site_structures WHERE depot_id = v_depot) <> (SELECT count(*) FROM _0854_before) THEN
    RAISE EXCEPTION '0854 V1: the twin depot holds a different number of structures than before';
  END IF;
  SELECT count(*) INTO v_moved
    FROM _0854_before b JOIN _0854_pole t USING (structure_code)
   WHERE abs((b.row_json->>'origin_x_ft')::numeric - t.new_x) > 0.001 OR abs((b.row_json->>'origin_y_ft')::numeric - t.new_y) > 0.001
      OR abs((b.row_json->>'width_ft')::numeric - t.new_wl) > 0.001;

  -- V2: no positioned stall at the depot stands inside a pole's footprint (db/checks/depot_geometry_guard.sql check 4's
  -- stall box and test, for lighting_pole), and every pole stands inside the perimeter fence
  WITH b AS (
    SELECT stall_code,
           relative_x - (CASE WHEN heading_degrees IN (0,180) THEN stall_width_ft ELSE stall_depth_ft END)/2 AS x0,
           relative_x + (CASE WHEN heading_degrees IN (0,180) THEN stall_width_ft ELSE stall_depth_ft END)/2 AS x1,
           relative_y - (CASE WHEN heading_degrees IN (0,180) THEN stall_depth_ft ELSE stall_width_ft END)/2 AS y0,
           relative_y + (CASE WHEN heading_degrees IN (0,180) THEN stall_depth_ft ELSE stall_width_ft END)/2 AS y1
      FROM public.stalls
     WHERE depot_id = v_depot AND stall_width_ft > 0 AND stall_depth_ft > 0
       AND relative_x IS NOT NULL AND relative_y IS NOT NULL)
  SELECT string_agg(b.stall_code || ' in ' || t.structure_code, ', ') INTO v_bad
    FROM b JOIN public.ottoq_site_structures t
      ON t.depot_id = v_depot AND t.structure_kind = 'lighting_pole' AND t.status = 'active'
     AND LEAST(b.x1, t.origin_x_ft + t.width_ft)  - GREATEST(b.x0, t.origin_x_ft) > 0.000001
     AND LEAST(b.y1, t.origin_y_ft + t.length_ft) - GREATEST(b.y0, t.origin_y_ft) > 0.000001;
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0854 V2: stalls inside a pole''s footprint: %', v_bad; END IF;
  SELECT string_agg(p.structure_code, ', ') INTO v_bad
    FROM public.ottoq_site_structures p
    JOIN public.ottoq_site_structures f ON f.depot_id = p.depot_id AND f.structure_code = 'FENCE-PERIMETER'
   WHERE p.depot_id = v_depot AND p.structure_kind = 'lighting_pole'
     AND (p.origin_x_ft < f.origin_x_ft OR p.origin_y_ft < f.origin_y_ft
          OR p.origin_x_ft + p.width_ft > f.origin_x_ft + f.width_ft OR p.origin_y_ft + p.length_ft > f.origin_y_ft + f.length_ft);
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0854 V2: poles outside the perimeter fence: %', v_bad; END IF;

  -- V3: no other depot's structures changed, and no event was written
  IF (SELECT count(*) FROM public.ottoq_site_structures WHERE depot_id <> v_depot) <> (SELECT other0 FROM _0854_mark)
     OR (SELECT md5(string_agg(to_jsonb(s)::text, '|' ORDER BY s.structure_id))
           FROM public.ottoq_site_structures s WHERE s.depot_id <> v_depot) IS DISTINCT FROM (SELECT other_md5 FROM _0854_mark) THEN
    RAISE EXCEPTION '0854 V3: a structure at another depot changed (rule 8)';
  END IF;
  -- (named by actor, not by sequence alone: a cron job may file its own events while this runs)
  SELECT count(*) INTO v_n FROM public.ottoq_events
   WHERE event_seq > (SELECT seq0 FROM _0854_mark) AND actor_type = 'migration_script' AND actor_id = '0854';
  IF v_n > 0 THEN RAISE EXCEPTION '0854 V3: % events were written; §4 says none', v_n; END IF;

  -- V4: the database's own stall-overlap and fence-containment guards read as before
  SELECT overlap0, fence0 INTO v_ov0, v_fe0 FROM _0854_mark;
  v_ov1 := (public.ottoq_check_stall_overlap(v_depot) ->> 'failure_count')::int;
  v_fe1 := jsonb_array_length(public.ottoq_check_fence_containment(v_depot) -> 'failures');
  IF v_ov1 <> v_ov0 THEN RAISE EXCEPTION '0854 V4: ottoq_check_stall_overlap went from % to % failures', v_ov0, v_ov1; END IF;
  IF v_fe1 <> v_fe0 THEN RAISE EXCEPTION '0854 V4: ottoq_check_fence_containment went from % to % failures', v_fe0, v_fe1; END IF;

  -- V5: the layout the cockpits are served says so
  v_layout := public.ottoq_twin_depot_layout(v_depot);
  SELECT count(*) INTO v_n
    FROM jsonb_array_elements(v_layout->'structures') s JOIN _0854_pole t ON t.structure_code = s->>'code'
   WHERE abs((s->>'x_ft')::numeric - t.new_x) <= 0.001 AND abs((s->>'y_ft')::numeric - t.new_y) <= 0.001
     AND abs((s->>'width_ft')::numeric - t.new_wl) <= 0.001 AND abs((s->>'length_ft')::numeric - t.new_wl) <= 0.001;
  IF v_n <> 11 THEN RAISE EXCEPTION '0854 V5: ottoq_twin_depot_layout serves % of the 11 poles at the seed''s place and size', v_n; END IF;

  RAISE NOTICE '0854: % of 11 light poles rewritten to the seed''s place and footing; 0 stalls inside a pole; stall-overlap failures % -> %; fence failures % -> %; no event written',
    v_moved, v_ov0, v_ov1, v_fe0, v_fe1;
END $verify$;

-- Rollback (the before-state; _0854_pole carries it): for each of the eleven, origin_x_ft = old_x, origin_y_ft = old_y,
-- width_ft = length_ft = 1.5, absolute_lat = old_lat, absolute_lng = old_lng (the table above). Run it with no run live,
-- after reverting the twin's pole move, and
-- DELETE FROM public.ottoq_cert_lineage WHERE name = '0854_the_light_poles_stand_clear_of_every_car_and_outside_the_halls'.

INSERT INTO public.ottoq_cert_lineage(name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0854_the_light_poles_stand_clear_of_every_car_and_outside_the_halls', false, false,
  'Site record only: the twin depot''s 11 light poles (ottoq_site_structures LIGHT-01..11) take the seed''s place and their footing''s size (ottoyarddepot-sim sitePlan LIGHT_POLES, Chase 2026-12-03): the west poles clear of the staging back-outs, the canopy end-caps outside the charging halls, LIGHT-03..06 out of the lanes they had stood in since 2026-08-06. The readers of ottoq_site_structures are the cockpit layout RPC, the fence check (perimeter_wall only) and the fixture copier; no decision, taxi leg, learned model or digest reads them, and the table has no trigger.',
  now())
ON CONFLICT (name) DO NOTHING;
COMMIT;

-- migration-version: 20261204001054
-- migration-name:    0853_the_charging_canopies_stand_twice_as_far_apart_and_the_database_says_so
--
-- 0853  **Canopies A and B stand further west at the twin depot, so the charging halls are more than twice as far
--       apart, and the database says so.** 20 fast-charger stalls (relative_x, absolute_lng), 4 structures (CANOPY-01,
--       CANOPY-02 and their end-cap light poles LIGHT-07, LIGHT-08: origin_x_ft, absolute_lng), and the 8 canopy-B
--       entries in each of 7 saved build-outs (relative_x, absolute_lng). Nothing moves north or south, and nothing else
--       moves.
--
-- ══ §1 WHAT CHANGED IN THE WORLD ════════════════════════════════════════════════════════════════════════════════════
--
--   Chase, 2026-12-03: "the charging columns are too close together. The far 'left' charging enclosure needs to be
--   shifted further left into the open space. and then the middle column/structure can then move over as well. Probably
--   need to at least double the space in between them, and then make sure the lines on the ground are correct."
--
--   ottoyarddepot-sim (src/lib/sitePlan.ts, CANOPIES) moves canopy A's roof from plan x 88..118 to 52.5..82.5 (35.5 plan
--   units, 55.7308 ft, west) and canopy B's from 135..165 to 117.5..147.5 (17.5u, 27.4729 ft, west). Canopy C stays
--   beside the temporary staging block. The halls' walls now stand 30.0u (14.4 m) apart between A and B and 29.5u
--   (14.1 m) between B and C, where both gaps were 12.0u (5.7 m). The gap lanes follow (each centred in its gap; the lane
--   between A and B on the exit gate's line, so one junction serves the lane and the exit) and the paint is generated
--   from the lane graph, as always. The seed this table is built from (unreal/layoutSeed.sql; builder SEED MD5
--   08c9a970abdc083d6dec260d43c9a42d, was 4da9a8d7bc209dfeaa5dbfcd46a34f4c) now declares, for the columns this depot has:
--
--     canopy A, west column  relative_x 141.2894 ->  85.5586   absolute_lng -86.77231936 -> -86.77250894   DCFC-01..05
--     canopy A, east column            163.2677 -> 107.5369                -86.77224459 -> -86.77243418   DCFC-06..10
--     canopy B, west column            215.0738 -> 187.6009                -86.77206836 -> -86.77216181   DCFC-11..15
--     canopy B, east column            237.0522 -> 209.5792                -86.77199359 -> -86.77208705   DCFC-16..20
--     CANOPY-01  origin_x_ft 128.7303 ->  72.9995   absolute_lng -86.77228197 -> -86.77247156
--     CANOPY-02              202.5148 -> 175.0418                -86.77203097 -> -86.77212443
--     LIGHT-07               152.2785 ->  96.5477                -86.77227942 -> -86.77246901   (canopy A's end-cap pole)
--     LIGHT-08               226.0630 -> 198.5901                -86.77202842 -> -86.77212188   (canopy B's end-cap pole)
--
--   Every new longitude is public.ottoq_local_to_latlng's for the new x at the depot's origin: it reproduces the seed's
--   to the eighth decimal, and the stored old values exactly (read 2026-12-03). Latitude does not change.
--
-- ══ §2 WHAT THIS FILE DOES NOT CHANGE ═══════════════════════════════════════════════════════════════════════════════
--
--   relative_y, absolute_lat, heading (60 / 300), footprint (10 x 19.0276 ft), codes, types, chargers, status, pointers,
--   reservations and bookings; canopy C's ten stalls, CANOPY-03 and LIGHT-09; any other depot (rule 8).
--   distance_from_entrance. It is an ordering key, not a measured distance: ten functions order by it (the decide tick's
--   staging pick among them), nothing maintains it, and 0759 §2(a) interpolated canopy B's values. It is kept, so every
--   function that orders by it keeps its order. The taxi length the engine does measure is ottoq_itin_travel_leg's, from
--   relative_x / relative_y, and that changes (§3).
--   absolute_point. Read only by twin.ottoq_grid_fixture_create (fixture depots). No writer maintains it and it already
--   disagrees with absolute_lat on canopy B's rows. Kept.
--   LIGHT-07..09's y. The database holds origin_y_ft 62.7953 where the seed has 63.8942 (0.7 plan units). That drift is
--   older than this change and is not this file's.
--   The build-out entries that set no relative_x (canopy B's own rows, which a build-out re-types or re-rows in place)
--   take the base row's x, which this file moves, so they follow without an edit. Only the 8 entries per build-out that
--   place a stall on a canopy B column by x (3 on the west column, 5 on the east) carry the old x, and they are moved.
--
-- ══ §3 WHO READS WHAT THIS FILE WRITES (measured 2026-12-03; P2 re-asserts it at apply time) ═══════════════════════
--
--   relative_x
--     public.ottoq_itin_travel_leg              taxi-leg length between two stalls: a straight line, feet to metres, at
--                                                yard_taxi_speed_mps (3.5) plus a 20 s manoeuvre. A leg to or from
--                                                canopy A changes by 55.73 ft (16.99 m, 4.85 s) at most, canopy B by
--                                                27.47 ft (8.37 m, 2.39 s).
--     public.ottoq_promote_proposal_candidates  the stall nearest a proposal's own (squared distance). Canopy A's east
--                                                column now stands 80.1 ft from B's west column (was 51.8) and B's east
--                                                79.3 ft from C's west (was 51.8), so a stall's nearest alternatives are
--                                                its own canopy's before the next canopy's.
--     twin.ottoq_sim_dispatch_vehicle           ORDER BY relative_x DESC over staging stalls only: unaffected.
--     public.ottoq_twin_snapshot, public.ottoq_twin_depot_layout, public.ottoq_twin_playback_timeline
--                                                what the cockpits and a 3D layer read.
--     public.ottoq_check_stall_overlap, public.ottoq_check_fence_containment, public.ottoq_site_geometry
--                                                guards (V4, V5) and a description.
--     public.ottoq_site_buildout_apply          copies a build-out's stall_set onto the stalls.
--   absolute_lng   ottoq_site_buildout_apply only (it copies it).
--   origin_x_ft    ottoq_twin_depot_layout (served to the cockpits) and ottoq_check_fence_containment, which checks
--                  perimeter_wall structures only; the twin depot's fence is a fence_segment, so it checks nothing here.
--   stall_set      ottoq_site_buildout_apply and ottoq_site_buildout_restore.
--
--   SO forces_recert AND forces_dial_restart ARE BOTH TRUE, as for 0561. Taxi legs change length, so a certified cell
--   re-run after this file does not reproduce its digests, and a dial experiment spanning it would compare arms run on
--   two different depots. No learned model reads where a stall stands (ottoq_evidence_regimes holds charge_time_v2 only,
--   and a charge's length does not depend on where its post is), so no regime is recorded.
--
-- ══ §4 THE EVENTS IT WRITES ═════════════════════════════════════════════════════════════════════════════════════════
--
--   trg_ottoq_stalls_state_change writes one signed stall.state_changed per moved stall (20). The file detaches from any
--   run the way 0421 detaches harness setup (ottoq.sim_run_id = 'none') and names itself, actor_type migration_script,
--   actor_id 0853, as 0561 did; V3 counts them. ottoq_site_structures and ottoq_site_buildouts carry no trigger.
--
-- ══ §5 WHEN TO APPLY ════════════════════════════════════════════════════════════════════════════════════════════════
--
--   (a) On either side of the twin's pull request. The renderer maps a twin charger stall by column and rank where the
--       column stands in both worlds, and by code where it does not (TwinMotionDriver.setTwinStallMap). Checked
--       2026-12-03 on the twin's served 30-post layout (fixture twinLayout.served1102.json) with these 20 stalls moved:
--       the renderer on main draws all 30 fast chargers at the same renderer stall before and after (canopies A and B
--       by code, C by column), and the branch's renderer draws the old and the new positions alike
--       (TwinMotionDriver.traffic.test, the stall-identity case). The cockpits draw canopies from their own site plan,
--       not from ottoq_site_structures.
--   (b) With NO run live at the twin depot, no pair or recert runner in flight, and no build-out applied (P0). A live run
--       would see its leg lengths change from one tick to the next, and an applied build-out's restore would put back
--       the positions it found.
--
-- APPLIED 2026-12-04 at 00:10:54 UTC (6:10 PM CT on 2026-12-03), ledger 20261204001054, through apply_migration, on the
--   first send. No run was live and no pair or build-out was in flight. A dry run ending in a forced raise came first and
--   passed every premise and check: 20 stalls updated, 20 stall.state_changed events filed under no run as
--   migration_script/0853, 4 of 4 structures at their new x, 56 build-out entries in 7 build-outs on canopy B's new
--   columns, ottoq_twin_depot_layout serving CANOPY-01 at x_ft 72.9995 and DCFC-01 at x 85.5586, stall-overlap failures
--   0 -> 0, fence failures 0 -> 0. The ledger holds this whole file byte for byte as committed before this note and the
--   version line (md5 d384990ddc5b39bf552739230f7fa5fc). Read after the apply: DCFC-01 85.5586, DCFC-06 107.5369,
--   DCFC-11 187.6009, DCFC-16 209.5792, DCFC-21 288.8583 (canopy C, unmoved); CANOPY-03 and LIGHT-09 unmoved;
--   ottoq_cert_lineage forces_recert true, forces_dial_restart true.
--
-- CHECKED ON A DEMO RUN 2026-12-03 (a8138998, busy_day, operator start at 8:00 CT sim, 1x; started 6:31 PM CT,
--   stopped 7:57 PM CT, at sim 9:25 CT, 574 ticks, times read from the run row): all 30 fast chargers held a car at
--   6:34 PM CT, those of canopies A and B at their new x; 25 of 59 legs read during the run went to canopy A and B
--   stalls, all at the new x and none at the old; stall-overlap failures 0 and fence failures 0 at 7:13 PM and again at
--   7:57 PM CT; tick 124 at 6:49 PM CT with no failure. The twin's renderer played the run with the halls at their new
--   place (live shots, ottoyarddepot-sim docs/CHARGE-HALL.md section 8).

BEGIN;

-- ── P0: no pair, no recert runner, no live run at the twin depot, and no build-out applied there ──
DO $inflight$
DECLARE v_pairs int; v_runs text;
BEGIN
  SELECT count(*) INTO v_pairs FROM pg_stat_activity
   WHERE (query ILIKE '%ottoq_determinism_pair%' OR query ILIKE '%ottoq_dial_pair%'
          OR query ILIKE '%ottoq_dial_experiment_runner%' OR query ILIKE '%ottoq_ab_pair%'
          -- G194: the recert runner names the pair past pg_stat_activity's 1 kB of query text.
          OR query ILIKE '%ottoq_recert_runner%')
     AND state = 'active' AND pid <> pg_backend_pid();
  IF v_pairs > 0 THEN RAISE EXCEPTION '0853 P0: a pair or the recert runner is running right now'; END IF;

  SELECT string_agg(sim_run_id::text || ' (' || status || ', ' || scenario_code || ')', ', ') INTO v_runs
    FROM public.ottoq_sim_runs
   WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status IN ('initializing', 'running', 'paused');
  IF v_runs IS NOT NULL THEN
    RAISE EXCEPTION '0853 P0: a run is live at the twin depot (%); moving stalls mid-run changes its leg lengths from one tick to the next. Apply when it has ended.', v_runs;
  END IF;

  IF EXISTS (SELECT 1 FROM public.ottoq_site_buildout_active WHERE depot_id = '11111111-1111-1111-1111-111111111111') THEN
    RAISE EXCEPTION '0853 P0: a build-out is applied at the twin depot; its restore would put back the stall positions it found. Restore it first.';
  END IF;
END $inflight$;

-- The four columns that move: where they stand (the seed on ottoyarddepot-sim main, which the database equals) and where
-- the spread seed puts them (builder SEED MD5 08c9a970abdc083d6dec260d43c9a42d).
CREATE TEMP TABLE _0853_col (
  col text PRIMARY KEY, old_x double precision, new_x double precision,
  old_lng double precision, new_lng double precision, first_no int, last_no int
) ON COMMIT DROP;
INSERT INTO _0853_col VALUES
  ('A-W', 141.2894,  85.5586, -86.77231936, -86.77250894,  1,  5),
  ('A-E', 163.2677, 107.5369, -86.77224459, -86.77243418,  6, 10),
  ('B-W', 215.0738, 187.6009, -86.77206836, -86.77216181, 11, 15),
  ('B-E', 237.0522, 209.5792, -86.77199359, -86.77208705, 16, 20);

CREATE TEMP TABLE _0853_target ON COMMIT DROP AS
SELECT format('NASH-DCFC-STALL-%s', lpad(n::text, 2, '0')) AS stall_code, c.*
  FROM generate_series(1, 20) AS n JOIN _0853_col c ON n BETWEEN c.first_no AND c.last_no;

CREATE TEMP TABLE _0853_struct (
  structure_code text PRIMARY KEY, old_x numeric, new_x numeric, old_lng numeric, new_lng numeric
) ON COMMIT DROP;
INSERT INTO _0853_struct VALUES
  ('CANOPY-01', 128.7303,  72.9995, -86.77228197, -86.77247156),
  ('CANOPY-02', 202.5148, 175.0418, -86.77203097, -86.77212443),
  ('LIGHT-07',  152.2785,  96.5477, -86.77227942, -86.77246901),
  ('LIGHT-08',  226.0630, 198.5901, -86.77202842, -86.77212188);

-- ── P1: the twin depot is the 30-post build, and everything this file moves is at its old place or already the new ──
DO $premises$
DECLARE
  v_depot uuid := '11111111-1111-1111-1111-111111111111';
  v_dcfc  int;
  v_l2    int;
  v_bad   text;
BEGIN
  SELECT count(*) FILTER (WHERE stall_type::text = 'dcfc'), count(*) FILTER (WHERE stall_type::text = 'l2')
    INTO v_dcfc, v_l2 FROM public.stalls WHERE depot_id = v_depot;
  IF v_dcfc <> 30 OR v_l2 <> 0 THEN
    RAISE EXCEPTION '0853 P1: the twin depot has % fast-charger and % standard-charger stalls, not 30 and 0 (0763) — the layout changed since this file was written', v_dcfc, v_l2;
  END IF;

  -- each of the 20: a fast charger, at its column's old x and longitude, or already at the new (anything else is a
  -- third layout, or this file half-applied)
  SELECT string_agg(t.stall_code, ', ' ORDER BY t.stall_code) INTO v_bad
    FROM _0853_target t
    LEFT JOIN public.stalls s ON s.stall_code = t.stall_code AND s.depot_id = v_depot
   WHERE s.id IS NULL OR s.stall_type::text <> 'dcfc'
      OR NOT (   (abs(s.relative_x - t.old_x) <= 0.001 AND abs(s.absolute_lng - t.old_lng) <= 1e-7)
              OR (abs(s.relative_x - t.new_x) <= 0.001 AND abs(s.absolute_lng - t.new_lng) <= 1e-7));
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0853 P1: neither at the old column nor the new (missing, retyped, moved or half-applied): %', v_bad;
  END IF;

  -- no other stall at the depot stands on a column this file reads or writes
  SELECT string_agg(s.stall_code, ', ' ORDER BY s.stall_code) INTO v_bad
    FROM public.stalls s
   WHERE s.depot_id = v_depot AND s.stall_code NOT IN (SELECT stall_code FROM _0853_target)
     AND EXISTS (SELECT 1 FROM _0853_col c
                  WHERE abs(s.relative_x - c.old_x) <= 0.001 OR abs(s.relative_x - c.new_x) <= 0.001);
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0853 P1: stalls this file does not list stand on a column it moves: %', v_bad;
  END IF;

  SELECT string_agg(t.structure_code, ', ' ORDER BY t.structure_code) INTO v_bad
    FROM _0853_struct t
    LEFT JOIN public.ottoq_site_structures s ON s.structure_code = t.structure_code AND s.depot_id = v_depot
   WHERE s.structure_id IS NULL OR s.status <> 'active'
      OR NOT (   (abs(s.origin_x_ft - t.old_x) <= 0.001 AND abs(s.absolute_lng - t.old_lng) <= 1e-7)
              OR (abs(s.origin_x_ft - t.new_x) <= 0.001 AND abs(s.absolute_lng - t.new_lng) <= 1e-7));
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0853 P1: structures neither at the old x nor the new: %', v_bad;
  END IF;

  -- build-outs: an entry that places a stall by x on a column this file moves is on canopy B, at the old or the new
  -- column, with that column's longitude. None places one on canopy A (0759, 0763 and every 20- and 40-post build-out
  -- leave canopy A's ten fast chargers as they are).
  SELECT string_agg(DISTINCT b.buildout_code, ', ') INTO v_bad
    FROM public.ottoq_site_buildouts b
   CROSS JOIN LATERAL jsonb_array_elements(COALESCE(b.stall_set, '[]'::jsonb)) AS e(x)
    JOIN _0853_col c
      ON jsonb_typeof(e.x->'stall'->'relative_x') = 'number'
     AND (abs((e.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001
          OR abs((e.x->'stall'->>'relative_x')::float8 - c.new_x) <= 0.001)
   WHERE b.depot_id = v_depot
     AND (c.col LIKE 'A-%'
          OR COALESCE(jsonb_typeof(e.x->'stall'->'absolute_lng'), 'missing') <> 'number'
          OR NOT (   (abs((e.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001
                      AND abs((e.x->'stall'->>'absolute_lng')::float8 - c.old_lng) <= 1e-7)
                  OR (abs((e.x->'stall'->>'relative_x')::float8 - c.new_x) <= 0.001
                      AND abs((e.x->'stall'->>'absolute_lng')::float8 - c.new_lng) <= 1e-7)));
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION '0853 P1: build-outs with an entry on a moved column this file cannot place: %', v_bad;
  END IF;
END $premises$;

-- ── P2: nobody new reads what this file writes (the §3 list, from the catalog, comment-stripped) ──
DO $readers$
DECLARE v_new text;
BEGIN
  SELECT string_agg(obj, ', ' ORDER BY obj) INTO v_new FROM (
    SELECT n.nspname || '.' || p.proname AS obj
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname NOT IN ('pg_catalog','information_schema')
       AND regexp_replace(regexp_replace(p.prosrc, '/\*.*?\*/', '', 'g'), '--[^' || chr(10) || ']*', '', 'g')
           ~* '(relative_x|absolute_lng|origin_x_ft|stall_set)'
    UNION
    SELECT schemaname || '.' || viewname FROM pg_views
     WHERE schemaname NOT IN ('pg_catalog','information_schema')
       AND definition ~* '(relative_x|absolute_lng|origin_x_ft|stall_set)'
    UNION
    SELECT schemaname || '.' || matviewname FROM pg_matviews
     WHERE definition ~* '(relative_x|absolute_lng|origin_x_ft|stall_set)'
  ) r
  WHERE obj NOT IN ('public.ottoq_check_fence_containment', 'public.ottoq_check_stall_overlap', 'public.ottoq_itin_travel_leg',
                    'public.ottoq_promote_proposal_candidates', 'public.ottoq_site_buildout_apply',
                    'public.ottoq_site_buildout_restore', 'public.ottoq_site_geometry', 'public.ottoq_twin_depot_layout',
                    'public.ottoq_twin_playback_timeline', 'public.ottoq_twin_snapshot', 'twin.ottoq_sim_dispatch_vehicle');
  IF v_new IS NOT NULL THEN
    RAISE EXCEPTION '0853 P2: what this file writes has readers it did not measure: % — read them before moving stalls', v_new;
  END IF;
END $readers$;

-- The before-state, for V1-V8 and the rollback note.
CREATE TEMP TABLE _0853_before ON COMMIT DROP AS
SELECT s.id, s.stall_code, s.stall_type::text AS stall_type, s.relative_x, s.relative_y, s.absolute_lat, s.absolute_lng,
       s.heading_degrees, s.stall_width_ft, s.stall_depth_ft, s.distance_from_entrance, s.status, s.current_vehicle_id,
       s.reserved_by, t.new_x, t.new_lng,
       (t.stall_code IS NOT NULL
        AND (abs(s.relative_x - t.new_x) > 0.001 OR abs(s.absolute_lng - t.new_lng) > 1e-7)) AS will_change
  FROM public.stalls s LEFT JOIN _0853_target t ON t.stall_code = s.stall_code
 WHERE s.depot_id = '11111111-1111-1111-1111-111111111111';
CREATE TEMP TABLE _0853_struct_before ON COMMIT DROP AS
SELECT s.structure_id, s.structure_code, to_jsonb(s) AS row_json
  FROM public.ottoq_site_structures s WHERE s.depot_id = '11111111-1111-1111-1111-111111111111';
CREATE TEMP TABLE _0853_bo_before ON COMMIT DROP AS
SELECT b.buildout_code, e.o, e.x
  FROM public.ottoq_site_buildouts b
 CROSS JOIN LATERAL jsonb_array_elements(COALESCE(b.stall_set, '[]'::jsonb)) WITH ORDINALITY AS e(x, o)
 WHERE b.depot_id = '11111111-1111-1111-1111-111111111111';
CREATE TEMP TABLE _0853_mark ON COMMIT DROP AS
SELECT (SELECT max(event_seq) FROM public.ottoq_events) AS seq0,
       (public.ottoq_check_stall_overlap('11111111-1111-1111-1111-111111111111'::uuid) ->> 'failure_count')::int AS overlap0,
       jsonb_array_length(public.ottoq_check_fence_containment('11111111-1111-1111-1111-111111111111'::uuid) -> 'failures') AS fence0;

-- ── the change: detached from any live run, and named ──
SELECT set_config('ottoq.sim_run_id', 'none', true),
       set_config('ottoq.actor_type', 'migration_script', true),
       set_config('ottoq.actor_id', '0853', true);

UPDATE public.stalls s
   SET relative_x   = t.new_x,
       absolute_lng = t.new_lng
  FROM _0853_target t
 WHERE s.stall_code = t.stall_code
   AND s.depot_id = '11111111-1111-1111-1111-111111111111'
   AND (abs(s.relative_x - t.new_x) > 0.001 OR abs(s.absolute_lng - t.new_lng) > 1e-7);

UPDATE public.ottoq_site_structures s
   SET origin_x_ft  = t.new_x,
       absolute_lng = t.new_lng
  FROM _0853_struct t
 WHERE s.structure_code = t.structure_code
   AND s.depot_id = '11111111-1111-1111-1111-111111111111'
   AND (abs(s.origin_x_ft - t.new_x) > 0.001 OR abs(s.absolute_lng - t.new_lng) > 1e-7);

-- each build-out keeps its entries in their order; an entry on canopy B's old column gets the new x and longitude
UPDATE public.ottoq_site_buildouts b
   SET stall_set = (
         SELECT jsonb_agg(CASE WHEN c.col IS NULL THEN e.x
                               ELSE jsonb_set(jsonb_set(e.x, '{stall,relative_x}', to_jsonb(round(c.new_x::numeric, 4))),
                                              '{stall,absolute_lng}', to_jsonb(round(c.new_lng::numeric, 8)))
                          END ORDER BY e.o)
           FROM jsonb_array_elements(b.stall_set) WITH ORDINALITY AS e(x, o)
           LEFT JOIN _0853_col c
             ON c.col LIKE 'B-%'
            AND jsonb_typeof(e.x->'stall'->'relative_x') = 'number'
            AND abs((e.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001)
 WHERE b.depot_id = '11111111-1111-1111-1111-111111111111'
   AND EXISTS (SELECT 1
                 FROM jsonb_array_elements(COALESCE(b.stall_set, '[]'::jsonb)) AS x(v), _0853_col c
                WHERE c.col LIKE 'B-%' AND jsonb_typeof(x.v->'stall'->'relative_x') = 'number'
                  AND abs((x.v->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001);

-- ═══ verification ══════════════════════════════════════════════════════════════════════════════════════════════════
DO $verify$
DECLARE
  v_depot  uuid := '11111111-1111-1111-1111-111111111111';
  v_bad    text;
  v_n      int;
  v_want   int;
  v_ev     int;
  v_evbad  int;
  v_seq0   bigint;
  v_ov0    int;
  v_ov1    int;
  v_fe0    int;
  v_fe1    int;
  v_cols   double precision[];
  v_moved  int;
  v_bo     int;
  v_layout jsonb;
BEGIN
  -- V1: the 20 at their new column and longitude, and nothing else about any stall at the depot changed
  SELECT string_agg(b.stall_code, ', ' ORDER BY b.stall_code) INTO v_bad
    FROM _0853_before b JOIN public.stalls s ON s.id = b.id
   WHERE (b.new_x IS NOT NULL AND (abs(s.relative_x - b.new_x) > 0.001 OR abs(s.absolute_lng - b.new_lng) > 1e-7))
      OR (b.new_x IS NULL AND (s.relative_x IS DISTINCT FROM b.relative_x OR s.absolute_lng IS DISTINCT FROM b.absolute_lng))
      OR s.relative_y IS DISTINCT FROM b.relative_y OR s.absolute_lat IS DISTINCT FROM b.absolute_lat
      OR s.heading_degrees IS DISTINCT FROM b.heading_degrees OR s.stall_width_ft IS DISTINCT FROM b.stall_width_ft
      OR s.stall_depth_ft IS DISTINCT FROM b.stall_depth_ft
      OR s.distance_from_entrance IS DISTINCT FROM b.distance_from_entrance
      OR s.stall_type::text IS DISTINCT FROM b.stall_type OR s.status IS DISTINCT FROM b.status
      OR s.current_vehicle_id IS DISTINCT FROM b.current_vehicle_id OR s.reserved_by IS DISTINCT FROM b.reserved_by;
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0853 V1: not at the spread seed''s place, or changed beyond it: %', v_bad; END IF;

  -- V1b: the six fast-charger columns keep their west-to-east order, five stalls each, on the same five rows as before
  SELECT array_agg(x ORDER BY x) INTO v_cols FROM (
    SELECT round(relative_x::numeric, 3)::float8 AS x FROM public.stalls
     WHERE depot_id = v_depot AND stall_type::text = 'dcfc' GROUP BY 1 HAVING count(*) = 5) c;
  IF v_cols IS DISTINCT FROM ARRAY[85.559, 107.537, 187.601, 209.579, 288.858, 310.837]::float8[] THEN
    RAISE EXCEPTION '0853 V1b: the fast-charger columns read %, not A 85.559 / 107.537, B 187.601 / 209.579, C 288.858 / 310.837', v_cols;
  END IF;

  -- V2: the stalls updated in this transaction are exactly the ones that had to move
  SELECT count(*) INTO v_n FROM public.stalls WHERE depot_id = v_depot AND updated_at = now();
  SELECT count(*) INTO v_want FROM _0853_before WHERE will_change;
  IF v_n <> v_want THEN
    RAISE EXCEPTION '0853 V2: % stall rows at the twin depot were updated in this transaction, expected %', v_n, v_want;
  END IF;

  -- V3: one stall.state_changed per moved stall, filed under no run and named migration_script / 0853
  SELECT seq0 INTO v_seq0 FROM _0853_mark;
  SELECT count(*), count(*) FILTER (WHERE e.sim_run_id IS NOT NULL OR e.actor_type <> 'migration_script'
                                        OR e.actor_id IS DISTINCT FROM '0853')
    INTO v_ev, v_evbad
    FROM public.ottoq_events e
   WHERE e.event_seq > v_seq0 AND e.entity_type = 'stall' AND e.event_type = 'stall.state_changed'
     AND e.entity_id IN (SELECT id FROM _0853_before);
  IF v_ev <> v_want OR v_evbad > 0 THEN
    RAISE EXCEPTION '0853 V3: % stall.state_changed events (% misattributed), expected % filed under no run as migration_script/0853',
      v_ev, v_evbad, v_want;
  END IF;

  -- V4 / V5: the database's own stall-overlap and fence-containment guards read no worse than before
  SELECT overlap0, fence0 INTO v_ov0, v_fe0 FROM _0853_mark;
  v_ov1 := (public.ottoq_check_stall_overlap(v_depot) ->> 'failure_count')::int;
  v_fe1 := jsonb_array_length(public.ottoq_check_fence_containment(v_depot) -> 'failures');
  IF v_ov1 > v_ov0 THEN RAISE EXCEPTION '0853 V4: ottoq_check_stall_overlap went from % to % failures', v_ov0, v_ov1; END IF;
  IF v_fe1 > v_fe0 THEN RAISE EXCEPTION '0853 V5: ottoq_check_fence_containment went from % to % failures', v_fe0, v_fe1; END IF;

  -- V6: the four structures at their new x and longitude, every other column of theirs and every other structure at
  -- the depot as it was
  SELECT string_agg(b.structure_code, ', ' ORDER BY b.structure_code) INTO v_bad
    FROM _0853_struct_before b
    JOIN public.ottoq_site_structures s ON s.structure_id = b.structure_id
    LEFT JOIN _0853_struct t ON t.structure_code = b.structure_code
   WHERE (t.structure_code IS NULL AND to_jsonb(s) IS DISTINCT FROM b.row_json)
      OR (t.structure_code IS NOT NULL
          AND (abs(s.origin_x_ft - t.new_x) > 0.001 OR abs(s.absolute_lng - t.new_lng) > 1e-7
               OR (to_jsonb(s) - 'origin_x_ft' - 'absolute_lng') IS DISTINCT FROM (b.row_json - 'origin_x_ft' - 'absolute_lng')));
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0853 V6: structures not at the spread seed''s place, or changed beyond it: %', v_bad; END IF;

  -- V7: every build-out holds the same entries in the same order; the ones on canopy B's old columns now stand on the
  -- new, with the new longitude and nothing else changed; no entry anywhere is left on an old canopy A or B column
  SELECT string_agg(DISTINCT b.buildout_code, ', ') INTO v_bad
    FROM _0853_bo_before b
    LEFT JOIN public.ottoq_site_buildouts n ON n.buildout_code = b.buildout_code
    LEFT JOIN LATERAL (SELECT a.x FROM jsonb_array_elements(n.stall_set) WITH ORDINALITY AS a(x, o) WHERE a.o = b.o) aft ON true
    LEFT JOIN _0853_col c
      ON c.col LIKE 'B-%' AND jsonb_typeof(b.x->'stall'->'relative_x') = 'number'
     AND abs((b.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001
   WHERE aft.x IS NULL
      OR (c.col IS NULL AND aft.x IS DISTINCT FROM b.x)
      OR (c.col IS NOT NULL
          AND (abs((aft.x->'stall'->>'relative_x')::float8 - c.new_x) > 0.001
               OR abs((aft.x->'stall'->>'absolute_lng')::float8 - c.new_lng) > 1e-7
               OR (aft.x #- '{stall,relative_x}' #- '{stall,absolute_lng}')
                  IS DISTINCT FROM (b.x #- '{stall,relative_x}' #- '{stall,absolute_lng}')));
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION '0853 V7: build-outs not moved exactly: %', v_bad; END IF;
  SELECT count(*) INTO v_n
    FROM public.ottoq_site_buildouts b
   CROSS JOIN LATERAL jsonb_array_elements(COALESCE(b.stall_set, '[]'::jsonb)) AS e(x), _0853_col c
   WHERE b.depot_id = v_depot AND jsonb_typeof(e.x->'stall'->'relative_x') = 'number'
     AND abs((e.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001;
  IF v_n > 0 THEN RAISE EXCEPTION '0853 V7: % build-out entries still stand on an old canopy A or B column', v_n; END IF;
  IF (SELECT count(*) FROM _0853_bo_before) <> (SELECT count(*) FROM public.ottoq_site_buildouts b
        CROSS JOIN LATERAL jsonb_array_elements(COALESCE(b.stall_set, '[]'::jsonb)) AS e(x) WHERE b.depot_id = v_depot) THEN
    RAISE EXCEPTION '0853 V7: the build-outs hold a different number of entries than before';
  END IF;
  SELECT count(*) INTO v_moved FROM _0853_bo_before b JOIN _0853_col c
      ON c.col LIKE 'B-%' AND jsonb_typeof(b.x->'stall'->'relative_x') = 'number'
     AND abs((b.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001;
  SELECT count(DISTINCT b.buildout_code) INTO v_bo FROM _0853_bo_before b JOIN _0853_col c
      ON c.col LIKE 'B-%' AND jsonb_typeof(b.x->'stall'->'relative_x') = 'number'
     AND abs((b.x->'stall'->>'relative_x')::float8 - c.old_x) <= 0.001;

  -- V8: the layout the cockpits are served says so
  v_layout := public.ottoq_twin_depot_layout(v_depot);
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_layout->'structures') s
                  WHERE s->>'code' = 'CANOPY-01' AND abs((s->>'x_ft')::numeric - 72.9995) <= 0.001)
     OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_layout->'stalls') s
                     WHERE s->>'code' = 'NASH-DCFC-STALL-01' AND abs((s->>'x')::float8 - 85.5586) <= 0.001) THEN
    RAISE EXCEPTION '0853 V8: ottoq_twin_depot_layout does not serve canopy A at its new place';
  END IF;

  RAISE NOTICE '0853: % of 20 fast-charger stalls moved west; % events filed under no run; % of 4 structures moved; % build-out entries in % build-outs moved; stall-overlap failures % -> %; fence failures % -> %',
    v_want, v_ev,
    (SELECT count(*) FROM _0853_struct_before b JOIN _0853_struct t USING (structure_code)
      WHERE abs((b.row_json->>'origin_x_ft')::numeric - t.new_x) > 0.001),
    v_moved, v_bo, v_ov0, v_ov1, v_fe0, v_fe1;
END $verify$;

-- Rollback (the before-state; _0853_col and _0853_struct carry it): for the 20 stalls relative_x = old_x and
-- absolute_lng = old_lng by column (A-W 141.2894 / -86.77231936, A-E 163.2677 / -86.77224459, B-W 215.0738 /
-- -86.77206836, B-E 237.0522 / -86.77199359); for the four structures origin_x_ft = old_x and absolute_lng = old_lng;
-- in every twin-depot build-out, each stall_set entry at x 187.6009 back to 215.0738 / -86.77206836 and at 209.5792 back
-- to 237.0522 / -86.77199359. Run it the same way (ottoq.sim_run_id 'none', actor migration_script), with no run live
-- and no build-out applied, after reverting the twin's canopy move, and
-- DELETE FROM public.ottoq_cert_lineage WHERE name = '0853_the_charging_canopies_stand_twice_as_far_apart_and_the_database_says_so'.

INSERT INTO public.ottoq_cert_lineage(name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0853_the_charging_canopies_stand_twice_as_far_apart_and_the_database_says_so', true, true,
  'Canopies A and B at the twin depot stand further west (ottoyarddepot-sim sitePlan CANOPIES, Chase 2026-12-03): canopy A''s 10 fast-charger stalls move 55.7308 ft west and canopy B''s 27.4729 ft (relative_x, absolute_lng), with CANOPY-01, CANOPY-02, LIGHT-07 and LIGHT-08 and the canopy-B entries of 7 build-outs. relative_y, headings and distance_from_entrance unchanged. ottoq_itin_travel_leg reads stall positions, so taxi legs to and from canopies A and B change length (at most 4.85 s): a certified cell re-run after this does not reproduce its digests, and a dial experiment spanning it compares two depots.',
  now())
ON CONFLICT (name) DO NOTHING;
COMMIT;

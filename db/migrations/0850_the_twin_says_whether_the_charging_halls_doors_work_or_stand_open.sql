-- migration-version: 20261130183150
-- migration-name:    0850_the_twin_says_whether_the_charging_halls_doors_work_or_stand_open
--
-- 0850  **The twin says whether the charging halls' stall doors work or stand open, from its own weather.**
--
-- WHY. Chase, 2026-11-30: "some type of metal building, almost like large storage units, where garage doors can be
--   lifted automatically when a vehicle arrives for its service. The door can open when triggered by vehicle arrival,
--   close after it enters and then opens and closes to release the vehicle. Doors can stay open during more mild
--   months/weather." He said GO on the build order in ottoyarddepot-sim docs/CHARGE-HALL.md (PR 184), which built the
--   walls and a door opening for each charger stall in the yard. A renderer only draws (ottoyarddepot-sim AGENTS.md):
--   whether a door works or stands open is a fact of the twin's world, so the twin must say it.
--
-- §1 WHAT THIS DOES. Two dials and one read-only function, and the snapshot carries its answer.
--   hall_doors (default 0; 1 at the twin depot): the depot's charging canopies are halls with a door for each stall.
--   hall_doors_work_below_c (default 10): the doors work while the air is colder than this, or while it rains.
--   public.ottoq_hall_doors(run) -> {mode, reason, temp_c, precip, work_below_c}:
--     mode 'none'       hall_doors is 0
--     mode 'working'    each door opens for its car and closes behind it (cold, or precipitation)
--     mode 'held_open'  every door stands open (mild and dry, or the run has no weather yet)
--   public.ottoq_twin_snapshot adds it as `hall_doors`; an older reader ignores the key.
--   ASSUMPTION: 10 degrees C. No source; it is Chase's to set. Read 2026-11-30 over all stored weather: air from -1.4 to
--   35.5 C, precip dry / drizzle / rain / heavy_rain / storm.
--
-- §2 WHAT THIS DOES NOT DO. No decision reads the answer. No door holds, slows or refuses a car (rules 9 and 13): door
--   time in a visit, door faults and what OTTO-Q does about a stuck door are not built, and each is its own change.
--   No setting changes itself (rule 10): the mode is read from the weather on each call and stored nowhere.
--
-- §3 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the snapshot's body
--   (md5 of prosrc). P2 once. V1 the anchor matched once and the snapshot is stored as patched, from its pre-image.
--   V2 a probe, rolled back, on the twin depot's newest finished run: with the dial 0 the mode is none; with it 1 and
--   the run's newest weather set to 20 C dry, 5 C dry and 20 C rain it reads held_open, working and working; and the
--   snapshot's `hall_doors` is the function's answer.
--
-- §4 CLASSIFICATION. forces_recert FALSE (no decision reads it). forces_dial_restart FALSE.
--
-- APPLIED 2026-11-30 at 18:31:50 UTC (12:31 PM CT), ledger 20261130183150, through apply_migration, on the first send.
--   No run was live. A dry run ending in a forced raise ran first and failed in V2 on the probe's own id type
--   (snapshot_id is a uuid); nothing was written, and the type was corrected before the apply. The ledger holds this
--   whole file byte for byte as committed before this note and the version line (md5 9d924b46dad4ac4c5a028a1c9f8b3362).
--   V2 at the apply: dial 0 none; 20 C dry held_open; 5 C dry working; 20 C rain working; the snapshot agrees.
--   Read after the apply: md5(prosrc) of public.ottoq_twin_snapshot 31a20cddc7b182408d011831609585cb (was
--   1fb122c51b98d756fee5691092e8d8a4); hall_doors is 1 at the twin depot; on the depot's newest run the answer is
--   held_open (11.5 C, dry).
--   CHECKED ON A DEMO RUN 2026-11-30 (aeb8bb35, busy_day, started by an operator start, stopped after the check): read
--   at 20:00:03 UTC (2:00 PM CT), tick 12, the live snapshot's hall_doors was {mode working, reason cold, temp_c 9.6,
--   precip dry}, and the yard (ottoyarddepot-sim PR 184) read working and drew cars charging behind doors that were down.
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0850_pre'; DROP FUNCTION
--   public.ottoq_hall_doors(uuid); DELETE FROM public.ottoq_policy_params WHERE param_key LIKE 'hall_doors%'; DELETE
--   FROM public.ottoq_policy_param_catalog WHERE param_key LIKE 'hall_doors%'; DELETE FROM public.ottoq_cert_lineage
--   WHERE name LIKE '0850_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0850 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0850 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_twin_snapshot(uuid)'))
     IS DISTINCT FROM '1fb122c51b98d756fee5691092e8d8a4' THEN
    RAISE EXCEPTION '0850 P1: public.ottoq_twin_snapshot is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0850_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key LIKE 'hall_doors%')
     OR to_regprocedure('public.ottoq_hall_doors(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0850 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0850_pre', 'function', 'public', f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_twin_snapshot(uuid)']) AS f;

INSERT INTO public.ottoq_policy_param_catalog
       (param_key, description, default_value, min_value, max_value, affects, agent_writable)
VALUES
  ('hall_doors',
   '0850: 1 = the depot''s charging canopies are halls, with walls and a door for each charger stall (Chase, '
   '2026-11-30). The twin then says whether the doors work or stand open (public.ottoq_hall_doors), and the yard '
   'draws them so. 0 = open canopies, as before 0850. No decision reads it: no door holds, slows or refuses a car.',
   0, 0, 1, 'public.ottoq_hall_doors; public.ottoq_twin_snapshot', false),
  ('hall_doors_work_below_c',
   '0850: with hall_doors at 1, each stall door opens for its car and closes behind it while the air is colder than '
   'this many degrees C, or while it rains. Warmer and dry, every door stands open (Chase, 2026-11-30: "Doors can '
   'stay open during more mild months/weather"). 10 is an assumption with no source.',
   10, -40, 60, 'public.ottoq_hall_doors', false);

CREATE FUNCTION public.ottoq_hall_doors(p_sim_run_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0850: whether the charging halls' stall doors work or stand open in this run, from the run's newest weather.
  -- Read-only and total: nothing here raises, and no decision reads it.
  WITH d AS (
    SELECT COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_doors', 0), 0) >= 1                AS built,
           COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_doors_work_below_c', 10), 10)     AS below_c
  ), w AS (
    SELECT w.ambient_temp_c AS temp_c, w.precip_state::text AS precip
      FROM public.ottoq_weather_snapshots w
     WHERE w.sim_run_id = p_sim_run_id
     ORDER BY w.sim_clock_at DESC, w.snapshot_id DESC LIMIT 1
  ), a AS (
    SELECT d.built, d.below_c, w.temp_c, w.precip,
           CASE WHEN NOT d.built THEN 'none'
                WHEN w.precip IS NOT NULL AND w.precip <> 'dry' THEN 'working'
                WHEN w.temp_c IS NOT NULL AND w.temp_c < d.below_c THEN 'working'
                ELSE 'held_open' END AS mode,
           CASE WHEN NOT d.built THEN 'not_built'
                WHEN w.precip IS NOT NULL AND w.precip <> 'dry' THEN 'precipitation'
                WHEN w.temp_c IS NOT NULL AND w.temp_c < d.below_c THEN 'cold'
                WHEN w.temp_c IS NULL AND w.precip IS NULL THEN 'no_weather'
                ELSE 'mild_and_dry' END AS reason
      FROM d LEFT JOIN w ON true
  )
  SELECT jsonb_build_object('mode', a.mode, 'reason', a.reason, 'temp_c', a.temp_c, 'precip', a.precip,
                            'work_below_c', a.below_c)
    FROM a
$f$;

COMMENT ON FUNCTION public.ottoq_hall_doors(uuid) IS
  '0850: whether the charging halls'' stall doors work (each opens for its car and closes behind it) or stand open, '
  'from the run''s newest weather and the dials hall_doors and hall_doors_work_below_c. Read-only; no decision reads it.';

CREATE TEMP TABLE _0850_patch (c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0850_patch VALUES (
$o$    'geometry', public.ottoq_site_geometry(p_sim_run_id),$o$,
$n$    'geometry', public.ottoq_site_geometry(p_sim_run_id),
    -- 0850: whether the charging halls' stall doors work or stand open (the twin's weather decides; the yard draws)
    'hall_doors', public.ottoq_hall_doors(p_sim_run_id),$n$);

DO $patch$
DECLARE p record; v_def text; v_old text; n int;
BEGIN
  SELECT * INTO p FROM _0850_patch;
  v_old := pg_get_functiondef(to_regprocedure('public.ottoq_twin_snapshot(uuid)'));
  n := (length(v_old) - length(replace(v_old, p.c_old, ''))) / length(p.c_old);
  IF n <> 1 THEN RAISE EXCEPTION '0850 V1: the anchor matches % times, not 1', n; END IF;
  v_def := replace(v_old, p.c_old, p.c_new);
  EXECUTE v_def;
  IF pg_get_functiondef(to_regprocedure('public.ottoq_twin_snapshot(uuid)')) IS DISTINCT FROM v_def THEN
    RAISE EXCEPTION '0850 V1: the snapshot is not stored as patched';
  END IF;
  IF md5(replace(v_def, p.c_new, p.c_old)) IS DISTINCT FROM
     (SELECT def_md5 FROM public.ottoq_schema_snapshots WHERE label = '0850_pre' ORDER BY snapshot_id DESC LIMIT 1) THEN
    RAISE EXCEPTION '0850 V1: the patched definition with the patch reversed is not the snapshot';
  END IF;
END $patch$;

-- V2: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0850_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  v_run uuid; v_id uuid; v_r jsonb := '{}'::jsonb; v_detail text; v_snap jsonb;
BEGIN
  SELECT r.sim_run_id INTO v_run
    FROM public.ottoq_sim_runs r
   WHERE r.depot_id = '11111111-1111-1111-1111-111111111111' AND r.status = 'completed'
     AND EXISTS (SELECT 1 FROM public.ottoq_weather_snapshots w WHERE w.sim_run_id = r.sim_run_id)
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0850 V2: no finished run with weather to probe with'; END IF;
  SELECT w.snapshot_id INTO v_id FROM public.ottoq_weather_snapshots w
   WHERE w.sim_run_id = v_run ORDER BY w.sim_clock_at DESC, w.snapshot_id DESC LIMIT 1;
  BEGIN
    v_r := v_r || jsonb_build_object('dial_0', public.ottoq_hall_doors(v_run) ->> 'mode');
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'hall_doors', 1, '0850 probe', now());
    UPDATE public.ottoq_weather_snapshots SET ambient_temp_c = 20, precip_state = 'dry' WHERE snapshot_id = v_id;
    v_r := v_r || jsonb_build_object('c20_dry', public.ottoq_hall_doors(v_run) ->> 'mode');
    UPDATE public.ottoq_weather_snapshots SET ambient_temp_c = 5, precip_state = 'dry' WHERE snapshot_id = v_id;
    v_r := v_r || jsonb_build_object('c5_dry', public.ottoq_hall_doors(v_run) ->> 'mode');
    UPDATE public.ottoq_weather_snapshots SET ambient_temp_c = 20, precip_state = 'rain' WHERE snapshot_id = v_id;
    v_r := v_r || jsonb_build_object('c20_rain', public.ottoq_hall_doors(v_run) ->> 'mode');
    v_snap := public.ottoq_twin_snapshot(v_run);
    v_r := v_r || jsonb_build_object('snapshot_agrees', (v_snap -> 'hall_doors') = public.ottoq_hall_doors(v_run),
                                     'snapshot', v_snap -> 'hall_doors');
    RAISE EXCEPTION USING ERRCODE = 'OQ850', MESSAGE = '0850 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ850' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0850_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE v_r jsonb := pg_temp._0850_probe();
BEGIN
  IF (v_r ->> 'dial_0') IS DISTINCT FROM 'none' OR (v_r ->> 'c20_dry') IS DISTINCT FROM 'held_open'
     OR (v_r ->> 'c5_dry') IS DISTINCT FROM 'working' OR (v_r ->> 'c20_rain') IS DISTINCT FROM 'working'
     OR (v_r ->> 'snapshot_agrees') IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION '0850 V2: the hall doors do not follow the weather: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0850 probe') THEN
    RAISE EXCEPTION '0850 V2: the probe left something behind';
  END IF;
  INSERT INTO _0850_probe_result VALUES (v_r);
  RAISE NOTICE '0850 V2: %', v_r;
END $v2$;

-- on at the twin depot, under the name of the person who decided it (rule 12)
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'hall_doors', 1, 'Chase (delegated to Claude Code: 0850)', now());

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0850_the_twin_says_whether_the_charging_halls_doors_work_or_stand_open', false, false,
        'hall_doors (default 0, 1 at the twin depot) and hall_doors_work_below_c (default 10 C, an assumption): the twin '
        || 'snapshot carries `hall_doors`, working in cold or precipitation and held open otherwise. Read-only; no '
        || 'decision reads it and no door holds a car. Pre-image 0850_pre. V2 probe at apply (rolled back): '
        || COALESCE((SELECT result::text FROM _0850_probe_result LIMIT 1), 'no result'), now());
COMMIT;

-- migration-version: PENDING
-- migration-name:    0899_riders_ask_by_the_hour_and_the_day_of_the_week
--
-- 0899  **Riders ask for cars by the hour and by the day of the week, as they were measured to. Behind a switch, which is
--       off.**
--
-- WHY. The twin knows the hour and not the day. Its curve (public.ottoq_deploy_target_fraction) is set by hand: it asks
--   for 88 to 100% of the peak from 8 AM to 6 PM and for 0.5 to 3% of it from midnight to 4 AM, and it is the same on
--   every day. Measured ride-hail looks different. Chicago publishes every trip of its ride-hail companies: 6,996,805 of
--   them from 2024-09-08 to 2024-10-05, four whole weeks (City of Chicago, Transportation Network Providers - Trips, 2023
--   to 2024, https://data.cityofchicago.org/d/n26f-ihde, read 2026-12-29). Against the busiest hour of an average Tuesday
--   to Thursday, a Tuesday at 8 AM has 0.87 and a Sunday at 8 AM 0.49, a night at 3 AM has 0.10 in the week and 0.30 to
--   0.39 on a weekend, and a Friday or a Saturday evening passes 1.0. A Friday, counted from 6 AM to 6 AM as a depot's
--   day runs, has 1.33 times the trips of that average and a Saturday 1.40. By the calendar day it is 1.26 and 1.38. A
--   fleet is one size all week, so the busy days decide how many cars a depot can look after, and the days after them
--   give the batteries back what the busy ones took out.
--
-- §1 WHAT THIS DOES. A table, public.ottoq_riders_week, holds the share for each of the 168 hours of a week, as the lab
--   has it (lab/research/p4_max_throughput/p4_week.sql, and ridehail/ for how it was counted). One function reads it,
--   public.ottoq_riders_share. With the switch riders_by_weekday at 1 the five places that ask how many cars riders want
--   take the share of the run's own day and hour, in Central time, in place of the hand-set one: the dispatcher of the
--   twin (twin.ottoq_sim_auto_dispatch_tick), the decision tick (public.ottoq_decide_tick), the number that everybody
--   else reads (public.ottoq_deploy_target_now, the planner of 0886 among them), and the two steps that open a run
--   (public.ottoq_sim_run_scenario, twin.ottoq_sim_seed_fleet). The scenario's own peak (90% of the cars on the Normal
--   Day) is kept: the share is taken of it, and no hour asks for more than it.
--
-- §2 OFF. With the switch at 0 public.ottoq_riders_share gives NULL, and each of the five places then reads the hand-set
--   curve, by the same words as before. It gives NULL as well in a run of the real depot (run_by production_live),
--   whatever the switch says: a row at the depot is read by such a run too.
--
-- §3 WHAT THIS DOES NOT DO. It calls no car and holds none. It is not a forecast for Nashville: nobody has published
--   Nashville's trips by the hour, and the shape of Chicago's week stands in for it. It does not say how many trips there
--   are, only when they come: the peak of the scenario says how many cars are asked for. Holidays, games and concerts are
--   not in it. It is for the twin: a real depot is told by its operators which cars they want out. The older form of the
--   seed without an hour (twin.ottoq_sim_seed_fleet(uuid, bigint)) is left as it is; no run is opened with it.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back. Through all 168 hours of a week: at 0 the
--   number of cars asked for is the one of the hand-set curve, at 1 it is the table's share of the peak and never more
--   than the peak. And the dispatcher itself, with the same cars out at 8 AM on a Tuesday and on a Sunday: at 0 it sends
--   cars on both days, at 1 on the Tuesday only. The decision tick on that Sunday at 8 AM lets cars out at 0 and none at
--   1. And the seed of a run that opens then: at 1 it makes fewer cars ready to leave than at 0, by the share. In a run
--   of the real depot the hand-set curve stays through all 168 hours with the switch at 1. And the app's own role
--   (authenticated), which may ask how many cars riders want today, still gets its answer. At last it opens a Normal Day
--   on that Sunday at 8 AM, by the function that a demo's start calls: at 0 the run sends out the hand-set share of the
--   cars, at 1 the table's, each of the peak that the scenario names.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0907 must be undone before this one, in that order (those of them that are applied).
--   They change the same functions or use what this file makes, and a snapshot holds a whole function: put back too early
--   it takes their changes out without a word, and their own rollback then brings this file's half back. Then EXECUTE
--   each `definition` in ottoq_schema_snapshots WHERE label = '0899_pre'; DROP FUNCTION
--   public.ottoq_riders_share(uuid,timestamptz,numeric); DELETE FROM public.ottoq_run_scope_registry WHERE table_name IN
--   ('ottoq_riders_week'); DROP TABLE public.ottoq_riders_week; DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('riders_by_weekday'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN ('riders_by_weekday'); DELETE
--   FROM public.ottoq_cert_lineage WHERE name LIKE '0899_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0899 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0899 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_deploy_target_now(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'ad2a0e7320988b83f3daef27fe2883fd' THEN
    RAISE EXCEPTION '0899 P1: public.ottoq_deploy_target_now(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM 'a465586e821fad5ce495e5fd316688aa' THEN
    RAISE EXCEPTION '0899 P1: public.ottoq_decide_tick(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'fd00627affbf22f9bf45be446793bc73' THEN
    RAISE EXCEPTION '0899 P1: twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)'))
     IS DISTINCT FROM '62dd166f49dabe1d2ec5894704884e61' THEN
    RAISE EXCEPTION '0899 P1: public.ottoq_sim_run_scenario(text,bigint,text,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)'))
     IS DISTINCT FROM '2cc52437acfa2c549832b25b3659c76d' THEN
    RAISE EXCEPTION '0899 P1: twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_riders_week') IS NOT NULL
     OR to_regprocedure('public.ottoq_riders_share(uuid,timestamptz,numeric)') IS NOT NULL THEN
    RAISE EXCEPTION '0899 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0899_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('riders_by_weekday')) THEN
    RAISE EXCEPTION '0899 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0899_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_deploy_target_now(uuid,uuid,timestamptz)',
                    'public.ottoq_decide_tick(uuid)',
                    'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)',
                    'public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)',
                    'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('riders_by_weekday', '0899: at 1 riders ask for cars by the hour and the day of the week (ottoq_riders_week, counted from Chicago''s published ride-hail trips), as a share of the scenario''s peak. At 0 by the hand-set curve of the hour, the same on every day, as before. Twin only.', 0, 0, 1, 'ottoq_riders_share, and through it ottoq_deploy_target_now, ottoq_decide_tick, ottoq_sim_auto_dispatch_tick, ottoq_sim_run_scenario, ottoq_sim_seed_fleet', false);

-- ── how many cars riders ask for in each hour of a week, as a share of the busiest hour of an average Tuesday to Thursday ──
CREATE TABLE public.ottoq_riders_week (
  dow   integer NOT NULL CHECK (dow BETWEEN 0 AND 6),
  hour  integer NOT NULL CHECK (hour BETWEEN 0 AND 23),
  share numeric NOT NULL CHECK (share > 0 AND share < 3),
  PRIMARY KEY (dow, hour)
);
COMMENT ON TABLE public.ottoq_riders_week IS
  '0899: ride-hail trips by the day of the week (0 is Sunday) and the hour, Central time, against the busiest hour of an average Tuesday to Thursday. Chicago, 2024-09-08 to 2024-10-05, 6,996,805 trips (https://data.cityofchicago.org/d/n26f-ihde). Read only while riders_by_weekday is 1. Hours above 1 read as the peak.';
INSERT INTO public.ottoq_riders_week (dow, hour, share) VALUES
  (0, 0, 1.097), (0, 1, 0.796), (0, 2, 0.594), (0, 3, 0.391), (0, 4, 0.291), (0, 5, 0.282), (0, 6, 0.345), (0, 7, 0.394), (0, 8, 0.488), (0, 9, 0.657), (0, 10, 0.840), (0, 11, 0.904), (0, 12, 0.890), (0, 13, 0.847), (0, 14, 0.856), (0, 15, 0.895), (0, 16, 0.868), (0, 17, 0.889), (0, 18, 0.878), (0, 19, 0.822), (0, 20, 0.737), (0, 21, 0.657), (0, 22, 0.603), (0, 23, 0.480),
  (1, 0, 0.312), (1, 1, 0.193), (1, 2, 0.133), (1, 3, 0.133), (1, 4, 0.203), (1, 5, 0.329), (1, 6, 0.480), (1, 7, 0.649), (1, 8, 0.837), (1, 9, 0.785), (1, 10, 0.717), (1, 11, 0.689), (1, 12, 0.715), (1, 13, 0.715), (1, 14, 0.737), (1, 15, 0.782), (1, 16, 0.783), (1, 17, 0.819), (1, 18, 0.816), (1, 19, 0.743), (1, 20, 0.644), (1, 21, 0.597), (1, 22, 0.511), (1, 23, 0.386),
  (2, 0, 0.241), (2, 1, 0.143), (2, 2, 0.100), (2, 3, 0.098), (2, 4, 0.151), (2, 5, 0.288), (2, 6, 0.467), (2, 7, 0.665), (2, 8, 0.872), (2, 9, 0.846), (2, 10, 0.714), (2, 11, 0.724), (2, 12, 0.742), (2, 13, 0.758), (2, 14, 0.769), (2, 15, 0.813), (2, 16, 0.836), (2, 17, 0.900), (2, 18, 0.944), (2, 19, 0.879), (2, 20, 0.747), (2, 21, 0.701), (2, 22, 0.610), (2, 23, 0.431),
  (3, 0, 0.259), (3, 1, 0.150), (3, 2, 0.097), (3, 3, 0.098), (3, 4, 0.154), (3, 5, 0.294), (3, 6, 0.475), (3, 7, 0.668), (3, 8, 0.882), (3, 9, 0.873), (3, 10, 0.740), (3, 11, 0.731), (3, 12, 0.760), (3, 13, 0.775), (3, 14, 0.782), (3, 15, 0.826), (3, 16, 0.838), (3, 17, 0.921), (3, 18, 0.976), (3, 19, 0.930), (3, 20, 0.811), (3, 21, 0.772), (3, 22, 0.677), (3, 23, 0.499),
  (4, 0, 0.307), (4, 1, 0.177), (4, 2, 0.117), (4, 3, 0.122), (4, 4, 0.189), (4, 5, 0.316), (4, 6, 0.483), (4, 7, 0.696), (4, 8, 0.914), (4, 9, 0.881), (4, 10, 0.772), (4, 11, 0.770), (4, 12, 0.796), (4, 13, 0.802), (4, 14, 0.829), (4, 15, 0.862), (4, 16, 0.889), (4, 17, 0.994), (4, 18, 1.080), (4, 19, 1.050), (4, 20, 0.903), (4, 21, 0.887), (4, 22, 0.847), (4, 23, 0.657),
  (5, 0, 0.450), (5, 1, 0.281), (5, 2, 0.179), (5, 3, 0.158), (5, 4, 0.212), (5, 5, 0.329), (5, 6, 0.484), (5, 7, 0.657), (5, 8, 0.855), (5, 9, 0.838), (5, 10, 0.818), (5, 11, 0.822), (5, 12, 0.846), (5, 13, 0.870), (5, 14, 0.902), (5, 15, 0.957), (5, 16, 1.017), (5, 17, 1.188), (5, 18, 1.329), (5, 19, 1.362), (5, 20, 1.180), (5, 21, 1.156), (5, 22, 1.236), (5, 23, 1.139),
  (6, 0, 0.923), (6, 1, 0.700), (6, 2, 0.491), (6, 3, 0.302), (6, 4, 0.243), (6, 5, 0.257), (6, 6, 0.350), (6, 7, 0.442), (6, 8, 0.589), (6, 9, 0.712), (6, 10, 0.850), (6, 11, 0.901), (6, 12, 0.951), (6, 13, 0.978), (6, 14, 1.043), (6, 15, 1.083), (6, 16, 1.177), (6, 17, 1.290), (6, 18, 1.383), (6, 19, 1.405), (6, 20, 1.240), (6, 21, 1.207), (6, 22, 1.291), (6, 23, 1.243);
DO $week$ BEGIN
  IF (SELECT count(*) FROM public.ottoq_riders_week) <> 168 THEN RAISE EXCEPTION '0899: the week does not have its 168 hours'; END IF;
END $week$;
ALTER TABLE public.ottoq_riders_week ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_riders_week_read ON public.ottoq_riders_week FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_riders_week FROM anon, authenticated;
GRANT SELECT ON public.ottoq_riders_week TO authenticated, service_role;

-- ── the share of the fleet that riders ask for at a minute of the run. NULL while the switch is off: the caller then reads the hand-set curve, as it always did ──
CREATE FUNCTION public.ottoq_riders_share(p_sim_run_id uuid, p_at timestamptz, p_peak numeric) RETURNS numeric
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak, 0.90), COALESCE(p_peak, 0.90) * w.share))
    FROM (SELECT p_at AT TIME ZONE 'America/Chicago' AS at) t
    JOIN public.ottoq_riders_week w ON w.dow = EXTRACT(DOW FROM t.at)::integer AND w.hour = EXTRACT(HOUR FROM t.at)::integer
   WHERE COALESCE(public.ottoq_policy_get(p_sim_run_id, 'riders_by_weekday', 0), 0) >= 1
     AND EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id AND COALESCE(r.run_by, '') <> 'production_live')   -- the twin only: a real depot is told by its operators
$fn$;
COMMENT ON FUNCTION public.ottoq_riders_share(uuid, timestamptz, numeric) IS
  '0899: the share of the fleet that riders ask for at this minute, by ottoq_riders_week and the peak given. NULL while riders_by_weekday is 0, without a run and in a run of the real depot: read it as COALESCE(ottoq_riders_share(...), ottoq_deploy_target_fraction(...)).';
REVOKE ALL ON FUNCTION public.ottoq_riders_share(uuid, timestamptz, numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_riders_share(uuid, timestamptz, numeric) TO authenticated, service_role;   -- the app asks ottoq_deploy_target_now under its own role, and that one asks here

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0899_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0899_patch VALUES
(1, 'public.ottoq_deploy_target_now(uuid,uuid,timestamptz)',
$o$         * public.ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int,
                                               public.ottoq_deploy_peak_fraction(p_sim_run_id))
$o$,
$n$         * COALESCE(public.ottoq_riders_share(p_sim_run_id, p_clock, public.ottoq_deploy_peak_fraction(p_sim_run_id)),   -- 0899: by the day of the week
                    public.ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int,
                                               public.ottoq_deploy_peak_fraction(p_sim_run_id)))
$n$),
(2, 'public.ottoq_decide_tick(uuid)',
$o$  v_demand_target := FLOOR(v_total_fleet * ottoq_deploy_target_fraction(EXTRACT(HOUR FROM (v_clock AT TIME ZONE 'America/Chicago'))::int, public.ottoq_deploy_peak_fraction(p_sim_run_id) /* 0434: the dispatcher's resolution, not this function's 0.55 */));
$o$,
$n$  v_demand_target := FLOOR(v_total_fleet * COALESCE(public.ottoq_riders_share(p_sim_run_id, v_clock, public.ottoq_deploy_peak_fraction(p_sim_run_id)),   -- 0899: by the day of the week
                                                    ottoq_deploy_target_fraction(EXTRACT(HOUR FROM (v_clock AT TIME ZONE 'America/Chicago'))::int, public.ottoq_deploy_peak_fraction(p_sim_run_id) /* 0434: the dispatcher's resolution, not this function's 0.55 */)));
$n$),
(3, 'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)',
$o$  v_desired_deployed := FLOOR(v_total_fleet * ottoq_deploy_target_fraction(
      v_hour, ottoq_policy_get(p_sim_run_id,'deploy_peak_fraction', v_target_deployed_pct)) * v_dispatch_mult);
$o$,
$n$  v_desired_deployed := FLOOR(v_total_fleet * COALESCE(
      public.ottoq_riders_share(p_sim_run_id, p_sim_clock_now, ottoq_policy_get(p_sim_run_id,'deploy_peak_fraction', v_target_deployed_pct)),   -- 0899: by the day of the week
      ottoq_deploy_target_fraction(
      v_hour, ottoq_policy_get(p_sim_run_id,'deploy_peak_fraction', v_target_deployed_pct))) * v_dispatch_mult);
$n$),
(4, 'public.ottoq_sim_run_scenario(text,bigint,text,timestamptz)',
$o$        v_prime_frac := ottoq_deploy_target_fraction(
                          v_start_hour,
                          COALESCE((v_scenario.fleet_overrides->>'target_deployed_fraction')::numeric, 0.92));
$o$,
$n$        v_prime_frac := COALESCE(
                          public.ottoq_riders_share(v_sim_run_id, v_start, COALESCE((v_scenario.fleet_overrides->>'target_deployed_fraction')::numeric, 0.92)),   -- 0899: by the day of the week
                          ottoq_deploy_target_fraction(
                          v_start_hour,
                          COALESCE((v_scenario.fleet_overrides->>'target_deployed_fraction')::numeric, 0.92)));
$n$),
(5, 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)',
$o$  v_deploy_frac NUMERIC := ottoq_deploy_target_fraction(v_hour, 0.90);
$o$,
$n$  v_deploy_frac NUMERIC := COALESCE(public.ottoq_riders_share((SELECT r.sim_run_id FROM public.ottoq_sim_runs r WHERE r.depot_id = p_depot_id AND r.status = 'running' ORDER BY r.started_at DESC LIMIT 1), v_as_of, 0.90),   -- 0899: the run that opens, by its day of the week
                                    ottoq_deploy_target_fraction(v_hour, 0.90));
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0899_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0899 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0899 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0899_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0899_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0899_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0899 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0899_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'riders_by_weekday'; v_run uuid; v_depot uuid; v_clock timestamptz; v_sunday timestamptz; v_peak numeric; v_cars integer; v_mult numeric; v_out integer; v_let_out integer; v_on integer; v_live boolean; v_new uuid; v_role text := current_setting('role'); v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id) >= 40
     AND (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = r.depot_id AND v.category::text = 'autonomous') >= 40 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0899_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of forty cars in it"}'); RETURN; END IF;
  SELECT count(*) INTO v_cars FROM public.vehicles v WHERE v.home_depot_id = v_depot AND v.category::text = 'autonomous';
  -- the first Sunday after the run's own day, at midnight in Central time
  v_sunday := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + make_interval(days => 7 - EXTRACT(DOW FROM v_clock AT TIME ZONE 'America/Chicago')::integer)) AT TIME ZONE 'America/Chicago';
  SELECT COALESCE((s.fleet_overrides->>'dispatch_rate_multiplier')::numeric, 1.0) INTO v_mult FROM public.ottoq_sim_scenarios s JOIN public.ottoq_sim_runs r ON r.sim_run_id = v_run AND s.scenario_code = COALESCE(r.scenario_code, 'normal_day') LIMIT 1;
  v_mult := COALESCE(v_mult, 1.0);
  SELECT EXISTS (SELECT 1 FROM public.ottoq_sim_runs r WHERE r.depot_id = v_depot AND r.status = 'running') INTO v_live;   -- P0 refuses then. Without it a second run could not open below
  FOR v_on IN 0..2 LOOP   -- 0 off, 1 on, 2 on and a run of the real depot
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'deploy_peak_fraction', 'yard_holds_only_its_places', 'overnight_recall_enabled', 'deploy_release_per_tick_cap');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, LEAST(v_on, 1), '0899 self-test'), ('run', v_run, 'yard_holds_only_its_places', 0, '0899 self-test'),
        ('run', v_run, 'overnight_recall_enabled', 0, '0899 self-test'), ('run', v_run, 'deploy_release_per_tick_cap', 20, '0899 self-test');
      IF v_on = 2 THEN UPDATE public.ottoq_sim_runs SET run_by = 'production_live' WHERE sim_run_id = v_run; END IF;
      v_peak := public.ottoq_deploy_peak_fraction(v_run);
      -- every hour of the week, by the number that everybody reads
      SELECT jsonb_build_object('hours', count(*), 'by_hand', count(*) FILTER (WHERE q.asked = floor(v_cars * public.ottoq_deploy_target_fraction(q.h, v_peak) * v_mult)),
               'by_the_week', count(*) FILTER (WHERE q.asked = floor(v_cars * GREATEST(0.005, LEAST(v_peak, v_peak * w.share)) * v_mult)),
               'over_the_peak', count(*) FILTER (WHERE q.asked > floor(v_cars * v_peak * v_mult)), 'at_the_peak', count(*) FILTER (WHERE q.asked = floor(v_cars * v_peak * v_mult)))
        INTO v
        FROM (SELECT g.n / 24 AS d, g.n % 24 AS h, public.ottoq_deploy_target_now(v_run, v_depot, ((v_sunday AT TIME ZONE 'America/Chicago') + make_interval(hours => g.n, mins => 30)) AT TIME ZONE 'America/Chicago') AS asked
                FROM generate_series(0, 167) AS g(n)) q JOIN public.ottoq_riders_week w ON w.dow = q.d AND w.hour = q.h;
      BEGIN   -- the app asks for this number under its own role
        PERFORM set_config('role', 'authenticated', true);
        PERFORM public.ottoq_deploy_target_now(v_run, v_depot, v_clock);
        PERFORM set_config('role', v_role, true);
        v := v || '{"the_app_may_ask": true}'::jsonb;
      EXCEPTION WHEN insufficient_privilege THEN v := v || '{"the_app_may_ask": false}'::jsonb;   -- the role went back with this block
      END;
      IF v_on = 2 THEN RAISE EXCEPTION USING ERRCODE = 'P0899', MESSAGE = v::text; END IF;
      -- the dispatcher: a demo that was ended left every car offline and its open trips aborted, so the cars of those trips are out again here, and the others are full, sound and parked for leaving
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status IN ('active', 'returning');
      UPDATE public.ottoq_vehicle_dispatches d SET status = 'active' FROM (SELECT DISTINCT ON (x.vehicle_id) x.dispatch_id FROM public.ottoq_vehicle_dispatches x WHERE x.sim_run_id = v_run ORDER BY x.vehicle_id, x.dispatched_at DESC LIMIT 30) t WHERE d.dispatch_id = t.dispatch_id;
      GET DIAGNOSTICS v_out = ROW_COUNT;
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE home_depot_id = v_depot AND robotic_tether_until IS NOT NULL;
      UPDATE public.vehicles x SET current_soc = 100, config = x.config - 'exception', current_state = CASE WHEN EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status = 'active') THEN 'deployed'::public.vehicle_state ELSE 'staged_for_departure'::public.vehicle_state END
       WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous';
      UPDATE public.vehicle_need_profile p SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_sunday, last_deep_clean_at = v_sunday FROM public.vehicles x WHERE x.id = p.vehicle_id AND x.home_depot_id = v_depot;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      -- a peak at which these cars are too few for a Tuesday at 8 AM and too many for a Sunday at 8 AM
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'deploy_peak_fraction', round(v_out / (v_cars * 0.68 * v_mult), 4), '0899 self-test');
      BEGIN   -- the decisions of that Sunday, rolled back by themselves
        UPDATE public.ottoq_sim_runs SET status = 'running', sim_clock_current = ((v_sunday AT TIME ZONE 'America/Chicago') + interval '8 hours 10 minutes') AT TIME ZONE 'America/Chicago' WHERE sim_run_id = v_run;
        PERFORM public.ottoq_decide_tick(v_run);
        SELECT count(*) INTO v_let_out FROM public.ottoq_decisions d WHERE d.sim_run_id = v_run AND d.action_context = 'redeployment' AND d.sim_clock > v_sunday;
        RAISE EXCEPTION USING ERRCODE = 'P0898';
      EXCEPTION WHEN SQLSTATE 'P0898' THEN v := v || jsonb_build_object('let_out_on_a_sunday', v_let_out);
      END;
      v := v || jsonb_build_object('out', v_out, 'sent_on_a_sunday', twin.ottoq_sim_auto_dispatch_tick(v_run, ((v_sunday AT TIME ZONE 'America/Chicago') + interval '8 hours 10 minutes') AT TIME ZONE 'America/Chicago', 1));
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status = 'active' AND dispatched_at > v_sunday;
      v := v || jsonb_build_object('sent_on_a_tuesday', twin.ottoq_sim_auto_dispatch_tick(v_run, ((v_sunday AT TIME ZONE 'America/Chicago') + interval '2 days 8 hours 10 minutes') AT TIME ZONE 'America/Chicago', 1));
      -- the seed of a run that opens on that Sunday at 8 AM
      UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
      PERFORM twin.ottoq_sim_seed_fleet(v_depot, 1, 8, ((v_sunday AT TIME ZONE 'America/Chicago') + interval '8 hours') AT TIME ZONE 'America/Chicago');
      v := v || jsonb_build_object('ready_on_a_sunday', (SELECT count(*) FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category::text = 'autonomous' AND x.current_state = 'staged_for_departure'));
      -- and a run that does open then: the share of the cars that are out at its start. The switch stands at the depot for it, because a new run has no row of its own
      IF NOT v_live THEN
        UPDATE public.ottoq_sim_runs SET status = 'completed' WHERE sim_run_id = v_run;
        DELETE FROM public.ottoq_policy_params WHERE scope_type = 'depot' AND scope_id = v_depot AND param_key = k;
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('depot', v_depot, k, v_on, '0899 self-test');
        v_new := public.ottoq_sim_run_scenario('normal_day', 899, 'system_scheduler', ((v_sunday AT TIME ZONE 'America/Chicago') + interval '8 hours') AT TIME ZONE 'America/Chicago');
        v := v || (SELECT jsonb_build_object('out_at_the_start', r.payload#>'{boot_prime,prime_fraction}', 'asked_for', COALESCE((s.fleet_overrides->>'target_deployed_fraction')::numeric, 0.92))
                     FROM public.ottoq_sim_runs r JOIN public.ottoq_sim_scenarios s ON s.scenario_code = 'normal_day' WHERE r.sim_run_id = v_new LIMIT 1);
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'P0899', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0899' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 0 THEN 'off' WHEN 1 THEN 'on' ELSE 'real' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res#>>'{off,hours}' IS DISTINCT FROM '168' OR v_res#>>'{off,by_hand}' IS DISTINCT FROM '168' OR v_res#>>'{on,by_the_week}' IS DISTINCT FROM '168' OR (v_res#>>'{on,by_hand}')::integer > 84
     OR v_res#>>'{on,over_the_peak}' IS DISTINCT FROM '0' OR (v_res#>>'{on,at_the_peak}')::integer < 10
     OR v_res#>>'{real,by_hand}' IS DISTINCT FROM '168' OR v_res->'real' ? 'out'
     OR (has_function_privilege('authenticated', 'public.ottoq_deploy_target_now(uuid,uuid,timestamptz)', 'EXECUTE')
         AND NOT ((v_res#>>'{off,the_app_may_ask}')::boolean AND (v_res#>>'{on,the_app_may_ask}')::boolean AND (v_res#>>'{real,the_app_may_ask}')::boolean))
     OR (v_res#>>'{off,sent_on_a_tuesday}')::integer < 1 OR (v_res#>>'{off,sent_on_a_sunday}')::integer < 1 OR (v_res#>>'{on,sent_on_a_tuesday}')::integer < 1 OR v_res#>>'{on,sent_on_a_sunday}' IS DISTINCT FROM '0'
     OR (v_res#>>'{off,let_out_on_a_sunday}')::integer < 1 OR v_res#>>'{on,let_out_on_a_sunday}' IS DISTINCT FROM '0'
     OR (v_res#>>'{off,ready_on_a_sunday}')::integer <> floor(v_cars * public.ottoq_deploy_target_fraction(8, 0.90))::integer
     OR (v_res#>>'{on,ready_on_a_sunday}')::integer <> floor(v_cars * (SELECT 0.90 * w.share FROM public.ottoq_riders_week w WHERE w.dow = 0 AND w.hour = 8))::integer
     OR (NOT v_live AND ((v_res#>>'{off,out_at_the_start}')::numeric IS DISTINCT FROM public.ottoq_deploy_target_fraction(8, (v_res#>>'{off,asked_for}')::numeric)
                      OR (v_res#>>'{on,out_at_the_start}')::numeric IS DISTINCT FROM (SELECT LEAST((v_res#>>'{on,asked_for}')::numeric, (v_res#>>'{on,asked_for}')::numeric * w.share) FROM public.ottoq_riders_week w WHERE w.dow = 0 AND w.hour = 8)
                      OR v_res#>'{on,out_at_the_start}' = v_res#>'{off,out_at_the_start}')) THEN
    RAISE EXCEPTION '0899 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0899 V3: the self-test left something behind'; END IF;
  INSERT INTO _0899_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0899_riders_ask_by_the_hour_and_the_day_of_the_week', false, false,
  '0899: riders ask for cars by the hour and the day of the week (ottoq_riders_week), behind the switch riders_by_weekday, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0899_selftest LIMIT 1), 'no result'), now());
COMMIT;

-- migration-version: PENDING
-- migration-name:    0901_a_battery_is_cooled_while_it_fast_charges
--
-- 0901  **A car cools its battery while it fast-charges, so warm air no longer slows its charge as it does in the twin
--       today. Behind a switch, which is off.**
--
-- WHY. The battery in the twin's charge model has no cooling (G186, FINDINGS.md). It sits 5 to 13 degrees above the air,
--   warms by 15 more in its first half hour on the post, and takes 2% less power for every degree above 35. So a charge
--   that starts in air of 20 degrees takes 13% longer than the car's own curve says, one in 24 degrees 23%, and one in 40
--   degrees 2.1 times as long (public.ottoq_charge_air_slowdown, 0886, and measured on finished lab days). Cars do not do
--   that. Eight cars of 2022 or later, charged at up to 350 kW in 40 degrees and in 23, needed 1.04 times as long in the
--   heat on average: six from Argonne National Laboratory, EV Profile Capture 2024, figures 28 and 29
--   (https://www.osti.gov/servlets/purl/2572891), which found a "negligible effect" of the heat on the shape of their
--   charging, and two from NREL's EVs@Scale NextGen Profiles, Station Impact Analysis 2025
--   (https://www.osti.gov/servlets/purl/3013242). Both read 2026-12-30; the ratios are read off charts, good to about
--   0.03. The whole list, with the cars of 2013 to 2015 that did worse in 50 degrees, stands in
--   lab/research/p4_max_throughput/p4_cooled_pack.sql.
--
-- §1 WHAT THIS DOES, with the switch battery_cooled_on_the_post at 1. A battery on a post gets no warmer than
--   public.ottoq_battery_most_c says: 35 degrees up to 30 degrees of air, which is full speed, 0.25 more for each degree
--   of air from 30 to 40 (1.05 times as long at 40), and 1.05 more for each degree above 40 (1.35 times as long at 50,
--   the mean of the four cars measured there). One function applies it, public.ottoq_battery_on_post_c, and every place
--   that reckons a battery on a post from the air asks it, eleven places in ten functions: the charge step
--   (twin.ottoq_sim_advance_charge_sessions), the first reading of a charge (twin.ottoq_sim_start_charge_session), the
--   plan of a shared power pool (twin.ottoq_sim_dc_pool_plan, 0726), the power that the site's own battery makes room for
--   (public.ottoq_energy_orchestrate), the three forecasts of the chargers' power (public.ottoq_forecast_ev_known_kw,
--   public.ottoq_forecast_ev_on_charger_kw, public.ottoq_forecast_ev_queue_kw), the minutes that the screen gives for a
--   charge (public.ottoq_decision_options, public.ottoq_depot_cards, two places), and the look at whether the robot's
--   work fits into what is left of a charge (public.ottoq_start_concurrent_atoms).
--
-- The planner foresees the charges with it: the table of 0886 gets a second column for the cooled battery, and the three
--   places that ask how slow a charge will be (public.ottoq_hours_ahead, public.ottoq_plan_calls,
--   public.ottoq_service_bay_timetable_admits) ask for this run's kind (public.ottoq_charge_slowdown_in).
--
-- §2 OFF. With the switch at 0 public.ottoq_battery_on_post_c gives back the warmth it was given, so each place reckons
--   as before, and the planner reads the first column, which is worked out as before.
--
-- §3 WHAT THIS DOES NOT DO. Below 35 degrees nothing changes: a cold battery charges as slowly as before. At 7 below zero
--   the engine's rule gives 1.24 times as long, and seven of the cars above took 1.22 times as long on average. No charge
--   ends earlier or later than at its target, and no car is asked to charge less (CLAUDE.md rule 9). The engine's own
--   estimate of a charge in a visit (est_min) and the plan of a visit reckon with a battery of 20 or 25 degrees in any
--   weather, and are left as they are. It is not only for the twin: a real car cools its battery too, and where OTTO-Q
--   reckons with a battery it may say so for a real depot as well. What a real charger gives is measured and not
--   reckoned, and nothing of this touches it.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 on a finished run, rolled back, with one charge that has been on its post
--   for half an hour. In air of 36 degrees the power at 1 is the power at 0 times what the two temperatures allow (36.5
--   degrees against the uncooled 56 to 64), in the charge step and in the plan of the power pool, the three forecasts of
--   the chargers' power grow alike, and a charge that opens then has a battery of 36.5 degrees. In air of 5 degrees all
--   of it is the same to the last digit. And the planner's number: at 40 degrees of air 1.05 in place of 2.1, at 5
--   degrees the same, and the hours it looks ahead have the one that fits. At last the engine's own text is read: no
--   function reckons a battery on a post from the air without asking ottoq_battery_on_post_c, and none asks the planner's
--   table for an uncooled battery.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0902 must be undone before this one, in that order (those of them that are applied).
--   They change the same functions or use what this file makes, and a snapshot holds a whole function: put back too early
--   it takes their changes out without a word, and their own rollback then brings this file's half back. Then EXECUTE
--   each `definition` in ottoq_schema_snapshots WHERE label = '0901_pre'; ALTER TABLE public.ottoq_charge_air_slowdown
--   DROP COLUMN slow_cooled (after the definitions and before the three functions); DROP FUNCTION
--   public.ottoq_battery_most_c(numeric), public.ottoq_battery_on_post_c(uuid,numeric,numeric),
--   public.ottoq_charge_slowdown_in(uuid,numeric); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('battery_cooled_on_the_post'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('battery_cooled_on_the_post'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0901_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0901 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0901 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_charge_slowdown(numeric)') IS NULL THEN RAISE EXCEPTION '0901 P1: public.ottoq_charge_slowdown(numeric) does not exist: apply 0886 first'; END IF;
  IF to_regprocedure('public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision)') IS NULL THEN RAISE EXCEPTION '0901 P1: public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision) does not exist: apply 0889 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_charge_sessions(uuid,timestamptz)'))
     IS DISTINCT FROM '405225263102691eeefdfa045170674a' THEN
    RAISE EXCEPTION '0901 P1: twin.ottoq_sim_advance_charge_sessions(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)'))
     IS DISTINCT FROM 'f5e511c6706a55ae8ccf556c982390f6' THEN
    RAISE EXCEPTION '0901 P1: twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_dc_pool_plan(uuid,timestamptz,bigint)'))
     IS DISTINCT FROM '34830619d8873790b83a008a139dbc05' THEN
    RAISE EXCEPTION '0901 P1: twin.ottoq_sim_dc_pool_plan(uuid,timestamptz,bigint) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_charge_air_slowdown_fill()'))
     IS DISTINCT FROM '919f9cd36acbe17226b2385b1af765a5' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_charge_air_slowdown_fill() is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)'))
     IS DISTINCT FROM '307442a4bbcd65a0b3323468308fcb11' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_plan_calls(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '69670bc109879c2a7f9050911d55e709' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_plan_calls(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_forecast_ev_known_kw(uuid,uuid,timestamptz,integer,numeric,numeric)'))
     IS DISTINCT FROM 'af4b07d25ae6444ab45eda444d482dd5' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_forecast_ev_known_kw(uuid,uuid,timestamptz,integer,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_forecast_ev_on_charger_kw(uuid,uuid,timestamptz,integer,numeric)'))
     IS DISTINCT FROM '2491a08581f28117a099fa369087b657' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_forecast_ev_on_charger_kw(uuid,uuid,timestamptz,integer,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_forecast_ev_queue_kw(uuid,uuid,timestamptz,integer,numeric)'))
     IS DISTINCT FROM 'cf10c4c9059e3a84962ab19c13637210' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_forecast_ev_queue_kw(uuid,uuid,timestamptz,integer,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_energy_orchestrate(uuid,uuid,timestamptz,bigint)'))
     IS DISTINCT FROM '5ae3ea6336d7c15d343ae6b82c394285' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_energy_orchestrate(uuid,uuid,timestamptz,bigint) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decision_options(uuid,uuid)'))
     IS DISTINCT FROM '893ca515cbac7d6832fbaf3fec8c0897' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_decision_options(uuid,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_depot_cards(uuid,uuid)'))
     IS DISTINCT FROM '8257d524058e30d39d453475f5941f84' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_depot_cards(uuid,uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_start_concurrent_atoms(uuid,timestamptz)'))
     IS DISTINCT FROM 'e8ceaafbbe193a5a66abac7c6f44a16d' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_start_concurrent_atoms(uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision)'))
     IS DISTINCT FROM '43d6925f73571d655e614d4b99ca2594' THEN
    RAISE EXCEPTION '0901 P1: public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_battery_most_c(numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_battery_on_post_c(uuid,numeric,numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_charge_slowdown_in(uuid,numeric)') IS NOT NULL THEN
    RAISE EXCEPTION '0901 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0901_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('battery_cooled_on_the_post')) THEN
    RAISE EXCEPTION '0901 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0901_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_advance_charge_sessions(uuid,timestamptz)',
                    'twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
                    'twin.ottoq_sim_dc_pool_plan(uuid,timestamptz,bigint)',
                    'public.ottoq_charge_air_slowdown_fill()',
                    'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
                    'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
                    'public.ottoq_forecast_ev_known_kw(uuid,uuid,timestamptz,integer,numeric,numeric)',
                    'public.ottoq_forecast_ev_on_charger_kw(uuid,uuid,timestamptz,integer,numeric)',
                    'public.ottoq_forecast_ev_queue_kw(uuid,uuid,timestamptz,integer,numeric)',
                    'public.ottoq_energy_orchestrate(uuid,uuid,timestamptz,bigint)',
                    'public.ottoq_decision_options(uuid,uuid)',
                    'public.ottoq_depot_cards(uuid,uuid)',
                    'public.ottoq_start_concurrent_atoms(uuid,timestamptz)',
                    'public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('battery_cooled_on_the_post', '0901: at 1 a car cools its battery while it fast-charges: no warmer than 35 degrees up to 30 degrees of air, 37.5 at 40 (ottoq_battery_most_c). At 0 the battery warms with the air and the charge and slows it, as before.', 0, 0, 1, 'ottoq_battery_on_post_c, ottoq_charge_slowdown_in, and through them the charge step, the power pool, the site''s power and its forecasts, and the planner', false);

-- ── how warm a battery gets at most while the car cools it, by the air ──
CREATE FUNCTION public.ottoq_battery_most_c(p_air_c numeric) RETURNS numeric
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT 35 + 0.25 * GREATEST(0, p_air_c - 30) + 0.80 * GREATEST(0, p_air_c - 40)
$fn$;
COMMENT ON FUNCTION public.ottoq_battery_most_c(numeric) IS '0901: the battery''s temperature while the car cools it on a post, at most: 35 degrees up to 30 degrees of air, then 0.25 more for each degree, above 40 another 0.80.';

-- ── a battery on a post, as warm as the caller reckons it from the air: in a run that cools it, no warmer than the car lets it get ──
CREATE FUNCTION public.ottoq_battery_on_post_c(p_sim_run_id uuid, p_battery_c numeric, p_air_c numeric) RETURNS numeric
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'battery_cooled_on_the_post', 0), 0) >= 1 THEN LEAST(p_battery_c, public.ottoq_battery_most_c(p_air_c)) ELSE p_battery_c END
$fn$;
COMMENT ON FUNCTION public.ottoq_battery_on_post_c(uuid, numeric, numeric) IS '0901: the temperature of a battery on a post as the caller reckons it from the air, and no more than ottoq_battery_most_c while battery_cooled_on_the_post is 1. Every place that reckons one asks here.';

-- ── the planner's table gets a column for it ──
ALTER TABLE public.ottoq_charge_air_slowdown ADD COLUMN slow_cooled float8;
COMMENT ON COLUMN public.ottoq_charge_air_slowdown.slow_cooled IS '0901: the same for a battery that the car cools while it charges (ottoq_battery_most_c). Read while battery_cooled_on_the_post is 1.';
CREATE FUNCTION public.ottoq_charge_slowdown_in(p_sim_run_id uuid, p_air_c numeric) RETURNS float8
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT COALESCE((SELECT CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'battery_cooled_on_the_post', 0), 0) >= 1 THEN s.slow_cooled ELSE s.slow END
                     FROM public.ottoq_charge_air_slowdown s WHERE s.air_c = LEAST(50, GREATEST(-35, round(p_air_c)))::integer), 1)
$fn$;
COMMENT ON FUNCTION public.ottoq_charge_slowdown_in(uuid, numeric) IS '0901: how many times as long a charge takes that starts in this air as one at 25 degrees, for the kind of battery this run has; 1 when it is not known.';
REVOKE ALL ON FUNCTION public.ottoq_battery_most_c(numeric), public.ottoq_battery_on_post_c(uuid, numeric, numeric), public.ottoq_charge_slowdown_in(uuid, numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_battery_most_c(numeric), public.ottoq_battery_on_post_c(uuid, numeric, numeric), public.ottoq_charge_slowdown_in(uuid, numeric) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0901_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0901_patch VALUES
(1, 'twin.ottoq_sim_advance_charge_sessions(uuid,timestamptz)',
$o$    v_rate_kw := ottoq_sim_compute_charge_rate(
$o$,
$n$    v_battery_temp := public.ottoq_battery_on_post_c(p_sim_run_id, v_battery_temp, v_ambient_temp);   -- 0901: the car cools it
    v_rate_kw := ottoq_sim_compute_charge_rate(
$n$),
(2, 'twin.ottoq_sim_start_charge_session(uuid,uuid,uuid,numeric,timestamptz)',
$o$  v_battery_temp := v_ambient_temp + 5 + ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10;
$o$,
$n$  v_battery_temp := v_ambient_temp + 5 + ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10;
  v_battery_temp := public.ottoq_battery_on_post_c(p_sim_run_id, v_battery_temp, v_ambient_temp);   -- 0901
$n$),
(3, 'twin.ottoq_sim_dc_pool_plan(uuid,timestamptz,bigint)',
$o$    v_rate := public.ottoq_sim_compute_charge_rate(
$o$,
$n$    v_bt := public.ottoq_battery_on_post_c(p_sim_run_id, v_bt, v_amb);   -- 0901: the battery of the charge step
    v_rate := public.ottoq_sim_compute_charge_rate(
$n$),
(4, 'public.ottoq_charge_air_slowdown_fill()',
$o$  v_rule text := (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = 'public.ottoq_sim_compute_charge_rate(numeric,numeric,numeric,numeric,numeric,numeric,numeric,bigint,text)'::regprocedure);
$o$,
$n$  v_rule text := (SELECT md5(string_agg(p.prosrc, '|' ORDER BY p.proname)) FROM pg_proc p   -- 0901: and of the rule for a cooled battery
                   WHERE p.oid IN ('public.ottoq_sim_compute_charge_rate(numeric,numeric,numeric,numeric,numeric,numeric,numeric,bigint,text)'::regprocedure, 'public.ottoq_battery_most_c(numeric)'::regprocedure));
$n$),
(5, 'public.ottoq_charge_air_slowdown_fill()',
$o$  INSERT INTO public.ottoq_charge_air_slowdown AS o (air_c, slow, made_from)
  SELECT a, avg(v_kw / GREATEST(0.1, public.ottoq_sim_compute_charge_rate(50, a + 5 + u * 0.5 + LEAST(15, m * 0.5), a, 350, 200, 93, 95, 0, 'plan'))), v_rule
$o$,
$n$  INSERT INTO public.ottoq_charge_air_slowdown AS o (air_c, slow, slow_cooled, made_from)
  SELECT a, avg(v_kw / GREATEST(0.1, public.ottoq_sim_compute_charge_rate(50, a + 5 + u * 0.5 + LEAST(15, m * 0.5), a, 350, 200, 93, 95, 0, 'plan'))),
         avg(v_kw / GREATEST(0.1, public.ottoq_sim_compute_charge_rate(50, LEAST(public.ottoq_battery_most_c(a), a + 5 + u * 0.5 + LEAST(15, m * 0.5)), a, 350, 200, 93, 95, 0, 'plan'))), v_rule   -- 0901
$n$),
(6, 'public.ottoq_charge_air_slowdown_fill()',
$o$SET slow = EXCLUDED.slow, made_from = EXCLUDED.made_from;
$o$,
$n$SET slow = EXCLUDED.slow, slow_cooled = EXCLUDED.slow_cooled, made_from = EXCLUDED.made_from;
$n$),
(7, 'public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)',
$o$public.ottoq_charge_slowdown(v_t::numeric)$o$,
$n$public.ottoq_charge_slowdown_in(p_sim_run_id, v_t::numeric)$n$),
(8, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$v_slow := public.ottoq_charge_slowdown(ottoq_sim_site_ambient_c(p_sim_run_id, p_clock));$o$,
$n$v_slow := public.ottoq_charge_slowdown_in(p_sim_run_id, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock));   -- 0901$n$),
(9, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$public.ottoq_charge_slowdown(COALESCE(o.ambient_temp_c, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock))) AS slow$o$,
$n$public.ottoq_charge_slowdown_in(p_sim_run_id, COALESCE(o.ambient_temp_c, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock))) AS slow$n$),
(10, 'public.ottoq_forecast_ev_known_kw(uuid,uuid,timestamptz,integer,numeric,numeric)',
$o$p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,$o$,
$n$p_battery_temp_c := public.ottoq_battery_on_post_c(p_sim_run_id, COALESCE(s.ambient_temp_c,22)+5, COALESCE(s.ambient_temp_c,22)),$n$),
(11, 'public.ottoq_forecast_ev_on_charger_kw(uuid,uuid,timestamptz,integer,numeric)',
$o$p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,$o$,
$n$p_battery_temp_c := public.ottoq_battery_on_post_c(p_sim_run_id, COALESCE(s.ambient_temp_c,22)+5, COALESCE(s.ambient_temp_c,22)),$n$),
(12, 'public.ottoq_forecast_ev_queue_kw(uuid,uuid,timestamptz,integer,numeric)',
$o$p_battery_temp_c := COALESCE(s.ambient_temp_c,22)+5,$o$,
$n$p_battery_temp_c := public.ottoq_battery_on_post_c(p_sim_run_id, COALESCE(s.ambient_temp_c,22)+5, COALESCE(s.ambient_temp_c,22)),$n$),
(13, 'public.ottoq_energy_orchestrate(uuid,uuid,timestamptz,bigint)',
$o$      p_battery_temp_c := COALESCE(s.ambient_temp_c,22) + 5 + ottoq_sim_seeded_random(v_seed,'btemp:'||s.vehicle_id::text)*8 + LEAST(15, EXTRACT(EPOCH FROM (p_sim_clock - s.started_at))/600.0*5),
$o$,
$n$      p_battery_temp_c := public.ottoq_battery_on_post_c(p_sim_run_id,   -- 0901: the battery of the charge step
        COALESCE(s.ambient_temp_c,22) + 5 + ottoq_sim_seeded_random(v_seed,'btemp:'||s.vehicle_id::text)*8 + LEAST(15, EXTRACT(EPOCH FROM (p_sim_clock - s.started_at))/600.0*5), COALESCE(s.ambient_temp_c,22)),
$n$),
(14, 'public.ottoq_decision_options(uuid,uuid)',
$o$                         COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, ch.clk), 20) + 5
                           + twin.ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10,
$o$,
$n$                         public.ottoq_battery_on_post_c(p_sim_run_id,   -- 0901: the battery that the charge would open with
                           COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, ch.clk), 20) + 5
                           + twin.ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10, COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, ch.clk), 20)),
$n$),
(15, 'public.ottoq_depot_cards(uuid,uuid)',
$o$                        COALESCE(os.ambient_temp_c, 22) + 5 AS temp_c,
$o$,
$n$                        public.ottoq_battery_on_post_c(l.sim_run_id, COALESCE(os.ambient_temp_c, 22) + 5, COALESCE(os.ambient_temp_c, 22)) AS temp_c,   -- 0901
$n$),
(16, 'public.ottoq_depot_cards(uuid,uuid)',
$o$                          v.battery_capacity_kwh, COALESCE(os.ambient_temp_c, 22) + 5,
$o$,
$n$                          v.battery_capacity_kwh, public.ottoq_battery_on_post_c(l.sim_run_id, COALESCE(os.ambient_temp_c, 22) + 5, COALESCE(os.ambient_temp_c, 22)),   -- 0901
$n$),
(17, 'public.ottoq_start_concurrent_atoms(uuid,timestamptz)',
$o$             v.battery_capacity_kwh, COALESCE(os.ambient_temp_c, 22) + 5,
$o$,
$n$             v.battery_capacity_kwh, public.ottoq_battery_on_post_c(v_run, COALESCE(os.ambient_temp_c, 22) + 5, COALESCE(os.ambient_temp_c, 22)),   -- 0901
$n$),
(18, 'public.ottoq_service_bay_timetable_admits(uuid,uuid,timestamptz,double precision,double precision)',
$o$public.ottoq_charge_slowdown(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_clock))$o$,
$n$public.ottoq_charge_slowdown_in(p_sim_run_id, twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_clock))$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0901_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0901 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0901 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0901_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0901_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0901_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0901 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

COMMENT ON FUNCTION public.ottoq_charge_air_slowdown_fill() IS '0886, 0901: works out ottoq_charge_air_slowdown, for a battery without cooling and for a cooled one, when it is empty or made from another charging function. A file that changes how warm a battery gets on the post has to change this one too.';

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0901_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'battery_cooled_on_the_post'; v_run uuid; v_depot uuid; v_clock timestamptz; v_session uuid; v_car uuid; v_post uuid; v_on integer; v_air numeric; v jsonb; v_res jsonb := '{}'::jsonb; v_places text;
BEGIN
  -- every place that reckons a battery on a post from the air (ambient + 5) asks the one function, and nobody asks the planner's table for an uncooled battery
  SELECT string_agg(q.f || ' ' || q.n || ' and ' || q.asks, ', ') INTO v_places
    FROM (SELECT n.nspname || '.' || p.proname AS f, regexp_count(p.prosrc, '(ambient_temp_c, ?22\)|site_ambient_c\(p_sim_run_id, ch\.clk\), 20\)|v_ambient_temp|v_amb) ?\+ ?5[^0-9.]') AS n, regexp_count(p.prosrc, 'public\.ottoq_battery_on_post_c\(') AS asks,
                 p.prosrc ~ 'ottoq_charge_slowdown\(' AS uncooled
            FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin') AND p.proname NOT IN ('ottoq_battery_on_post_c', 'ottoq_charge_slowdown')) q
   WHERE q.n <> q.asks OR q.uncooled;
  IF v_places IS NOT NULL THEN RAISE EXCEPTION '0901 V3: a battery that nobody cools: %', v_places; END IF;
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current, s.id, s.vehicle_id, s.stall_id INTO v_run, v_depot, v_clock, v_session, v_car, v_post
    FROM public.ottoq_sim_runs r JOIN public.ocpp_sessions s ON s.sim_run_id = r.sim_run_id AND s.id_token LIKE 'TWIN-%'
    JOIN public.stalls st ON st.id = s.stall_id AND st.stall_type::text = 'dcfc' JOIN public.vehicles x ON x.id = s.vehicle_id AND x.battery_capacity_kwh > 60
   WHERE r.status <> 'running' ORDER BY r.started_at DESC, s.started_at DESC, s.id LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0901_selftest VALUES ('{"ran": false, "why": "no finished run with a fast charge in it"}'); RETURN; END IF;
  FOREACH v_air IN ARRAY ARRAY[36, 5]::numeric[] LOOP
    FOR v_on IN 0..1 LOOP
      BEGIN
        DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key = k;
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0901 self-test');
        UPDATE public.ottoq_variability_profiles SET knobs = '{}' WHERE sim_run_id = v_run;   -- a day without the scenario's own exaggerations: a Busy Day drains a car by 30 points an hour
        UPDATE public.ocpp_sessions SET status = 'completed' WHERE sim_run_id = v_run AND status = 'active';
        UPDATE public.vehicles SET current_soc = 40, target_soc = 100, current_state = 'charging_dcfc' WHERE id = v_car;
        UPDATE public.ocpp_sessions SET status = 'active', ended_at = NULL, stopped_reason = NULL, started_at = v_clock - interval '30 minutes', ambient_temp_c = v_air, soc_start = 20, energy_delivered_kwh = 15,
               last_meter_value = jsonb_build_object('at', v_clock - interval '1 minute', 'power_kw', 100) WHERE id = v_session;
        UPDATE public.ottoq_weather_snapshots SET ambient_temp_c = v_air WHERE sim_run_id = v_run;   -- and the air over the depot
        INSERT INTO public.ottoq_weather_snapshots (depot_id, sim_run_id, sim_clock_at, ambient_temp_c) VALUES (v_depot, v_run, v_clock - interval '1 second', v_air);
        v := jsonb_build_object('pool_kw', twin.ottoq_sim_dc_pool_plan(v_run, v_clock, 42)->'dc_demand_kw', 'on_post_kw', round((public.ottoq_forecast_ev_on_charger_kw(v_run, v_depot, v_clock, 1, 10))[1], 3),
                                'known_kw', round((public.ottoq_forecast_ev_known_kw(v_run, v_depot, v_clock, 1, 10, 30))[1], 3), 'queue_kw', (SELECT round(f.load_kw[1], 3) FROM public.ottoq_forecast_ev_queue_kw(v_run, v_depot, v_clock, 1, 10) f));
        SELECT v || jsonb_build_object('kw', round(a.out_charge_rate_kw, 3)) INTO v FROM twin.ottoq_sim_advance_charge_sessions(v_run, v_clock) a WHERE a.out_session_id = v_session;
        PERFORM public.ottoq_charge_air_slowdown_fill();
        v := v || jsonb_build_object('plan_at_40', round(public.ottoq_charge_slowdown_in(v_run, 40)::numeric, 3), 'plan_at_5', round(public.ottoq_charge_slowdown_in(v_run, 5)::numeric, 3),
                                     'table_at_5', round(public.ottoq_charge_slowdown(5)::numeric, 3), 'table_at_40', round(public.ottoq_charge_slowdown(40)::numeric, 3),
                                     'hours_slow', (SELECT round(h.slow[1]::numeric, 3) FROM public.ottoq_hours_ahead(v_run, v_depot, v_clock, 3) h));
        -- a charge that opens in this air, on the same post, which is free for it
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, 'shield_enforce_charge_session_start', 0, '0901 self-test')
          ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value;   -- the shield is not what is tested: a post of a finished run has not reported for days
        UPDATE public.ocpp_sessions SET status = 'completed' WHERE sim_run_id = v_run AND status = 'active';
        UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE (current_stall_id = v_post OR id = v_car) AND robotic_tether_until IS NOT NULL;
        UPDATE public.vehicles SET current_stall_id = NULL WHERE current_stall_id = v_post OR id = v_car;
        UPDATE public.stalls SET status = 'available', current_vehicle_id = NULL WHERE id = v_post;
        UPDATE public.vehicles SET current_soc = 20, target_soc = 100, current_state = 'staged_awaiting_service', config = config - 'exception' - 'repair_before_charge' WHERE id = v_car;
        PERFORM twin.ottoq_sim_start_charge_session(v_car, v_post, v_run, NULL::numeric, v_clock);
        v := v || jsonb_build_object('opens_at_c', (SELECT s.last_meter_value->'battery_temp_c' FROM public.ocpp_sessions s WHERE s.sim_run_id = v_run AND s.vehicle_id = v_car AND s.status = 'active' ORDER BY s.created_at DESC LIMIT 1));
        RAISE EXCEPTION USING ERRCODE = 'P0901', MESSAGE = v::text;
      EXCEPTION WHEN SQLSTATE 'P0901' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END || '_at_' || v_air::integer, SQLERRM::jsonb);
      END;
    END LOOP;
  END LOOP;
  -- uncooled: 36 + 5 to 13 + 15, so 56 to 64 degrees and 58 to 42% of the power. Cooled: 36.5 degrees and 97%
  IF COALESCE((v_res#>>'{off_at_36,kw}')::numeric, 0) <= 0 OR (v_res#>>'{on_at_36,kw}')::numeric / (v_res#>>'{off_at_36,kw}')::numeric NOT BETWEEN 1.6 AND 2.35
     OR (v_res#>>'{on_at_36,pool_kw}')::numeric / NULLIF((v_res#>>'{off_at_36,pool_kw}')::numeric, 0) NOT BETWEEN 1.6 AND 2.35 OR COALESCE((v_res#>>'{off_at_36,pool_kw}')::numeric, 0) <= 0
     -- the forecasts reckon with 5 degrees over the air: 41 uncooled and 36.5 cooled, 88 and 97% of the power
     OR (v_res#>>'{on_at_36,on_post_kw}')::numeric / NULLIF((v_res#>>'{off_at_36,on_post_kw}')::numeric, 0) NOT BETWEEN 1.05 AND 1.16
     OR abs((v_res#>>'{on_at_36,known_kw}')::numeric - (v_res#>>'{off_at_36,known_kw}')::numeric - (v_res#>>'{on_at_36,on_post_kw}')::numeric + (v_res#>>'{off_at_36,on_post_kw}')::numeric) > 0.01
     OR abs((v_res#>>'{on_at_36,queue_kw}')::numeric - (v_res#>>'{off_at_36,queue_kw}')::numeric - (v_res#>>'{on_at_36,on_post_kw}')::numeric + (v_res#>>'{off_at_36,on_post_kw}')::numeric) > 0.01
     OR (v_res#>>'{on_at_36,hours_slow}')::numeric NOT BETWEEN 1.0 AND 1.06 OR (v_res#>>'{off_at_36,hours_slow}')::numeric NOT BETWEEN 1.4 AND 2.2
     OR (v_res#>>'{on_at_36,opens_at_c}')::numeric <> 36.5 OR (v_res#>>'{off_at_36,opens_at_c}')::numeric NOT BETWEEN 41 AND 51
     OR (v_res->'on_at_5') - 'plan_at_40' IS DISTINCT FROM (v_res->'off_at_5') - 'plan_at_40'
     OR v_res#>'{on_at_5,kw}' IS DISTINCT FROM v_res#>'{off_at_5,kw}' OR COALESCE((v_res#>>'{off_at_5,kw}')::numeric, 0) <= 0
     OR (v_res#>>'{on_at_36,plan_at_40}')::numeric NOT BETWEEN 1.03 AND 1.07 OR (v_res#>>'{off_at_36,plan_at_40}')::numeric NOT BETWEEN 1.9 AND 2.3 OR v_res#>'{off_at_36,plan_at_40}' IS DISTINCT FROM v_res#>'{off_at_36,table_at_40}'
     OR v_res#>'{on_at_36,plan_at_5}' IS DISTINCT FROM v_res#>'{off_at_36,plan_at_5}' OR v_res#>'{off_at_36,plan_at_5}' IS DISTINCT FROM v_res#>'{off_at_36,table_at_5}' THEN
    RAISE EXCEPTION '0901 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0901 V3: the self-test left something behind'; END IF;
  INSERT INTO _0901_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0901_a_battery_is_cooled_while_it_fast_charges', false, false,
  '0901: a car cools its battery while it fast-charges, behind the switch battery_cooled_on_the_post, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0901_selftest LIMIT 1), 'no result'), now());
COMMIT;

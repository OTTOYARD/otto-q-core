-- migration-version: 20270102055247
-- migration-name:    0886_a_car_comes_home_by_appointment
--
-- 0886  **OTTO-Q can call a car home for the minute a charging post opens. It is a fourth way to decide a call, parked:
--       the ladder decides as before until a person chooses it.**
--
-- WHY. Today a car is called home at a battery line, or in a night wave, and nobody asks when a charging post will be
--   open. So low cars meet at the gate at some hours and posts stand empty at others. That, and not the number of posts,
--   sets how many cars the depot can look after. On a simulated Friday with 450 cars and 30 posts none of 546 charges
--   waited over 30 minutes with the plan below (run 591c3895-7d71-40eb-8ed9-d5a20e8e0af9, lab copy); with each car called
--   at its own low battery and no plan 37 of 521 did (run a7b423b7-1eb1-4d0f-90f9-91f1c2be06c9, lab copy).
--
-- §1 WHAT THIS DOES.
--   (a) A plan, once a tick, for the whole fleet (public.ottoq_plan_calls). It works out when each working post opens to
--       a new car, from each car's own charging curve. The cars that wait here and the cars that drive in take those
--       openings first. Each other car that needs the depot gets the next opening, and is called when its drive home ends
--       at that opening. Until then it stays out and earns.
--   (b) Who gets an opening, in this order. low_soc_reserve: a car at call_plan_soc_pct (8.5%) or less, plus what its own
--       drive home uses, so at about 10% for a car a normal drive away; the car that has been at its line the longest
--       goes first. A car that would reach the gate with less than it must keep (5%, more in cold weather) is called
--       whatever the posts do. ahead_of_rush: a car that a rush for the posts would catch, called while a post would else
--       stand open, never above call_plan_ahead_max_pct (20%). sensor_clean_ahead: the same for a car whose sensors fall
--       due before its battery. Both are off by themselves: call_plan_ahead_h is 0, because it is Chase's decision
--       whether a car may come home early.
--   (c) The plan goes through the engine's own registry of who decides a call (0206,
--       public.ottoq_recall_implementations). Number 4 is appointment_v1, and it is parked: a production run refuses it
--       (OQ210) until a person marks it active. The refusal is an error, and it stops the telemetry step for every car of
--       that run, so in production the row is marked active first and the dial is set after it. Number 3 is retired and
--       refused in every run (OQ211). The dial's ceiling of 2 kept it out until now; with the ceiling at 4 a check on
--       public.ottoq_policy_params does (1, 2 or 4). Its evaluator, public.ottoq_recall_by_appointment_v1, asks the
--       ladder first. A fault, a report of a dirty car, lost contact, a battery at its last reserve or sensors that are
--       due call the car as the ladder says, plan or no plan. Only the ladder's battery line, its night wave and its wash
--       day wait for the plan. If the plan fails, the ladder decides that minute as before and the server log says so.
--   (d) A car that the plan holds at its line still answers every other question. The ladder names one reason only, the
--       first; if that is the battery line, it is asked again with a full battery. Without that a report of a dirty car
--       stayed unseen until the car's appointment.
--   (e) What was planned stays readable: public.ottoq_call_plans (one row a tick), public.ottoq_call_plan_calls (one row
--       a call, with its numbers) and public.ottoq_call_line_waits (how long a car stood at its line). Each answer is in
--       ottoq_recall_decisions like before, under the name appointment_v1.
--   (f) With number 4 chosen, the dispatcher's own night recall (surplus_to_demand) is silent. One planner calls cars
--       home, nobody beside it.
--
-- RULE 9: no target is lowered and no service skipped; a need that is due still calls. RULE 13: the plan has no limit on
--   cars. RULE 14: within a line only battery and hours count, no owner's name.
--
-- §2 OFF. recall_implementation_id stays 1. public.ottoq_plan_calls_tick then reads that number and returns. Nothing else
--   changes.
--
-- §3 WHAT TO KNOW BEFORE IT IS CHOSEN. (i) Each car's own reserve stays under the plan as a net: 20% for 100 of the
--   twin's cars and 15% for 16 today, plus the burn guard. So a car is still called at about 25%, and the plan never gets
--   to 10%. The lab's cars keep 5% with p99_burn_pct_per_min at 0.11. That reserve belongs to the owners' contracts and
--   is not in this file. (ii) call_plan_burn_kw is 6.5 kW for mild weather; the lab uses 11 in January. (iii)
--   call_plan_sensor_from needs recall_sensor_due_at_once (0885) and sensor_clean_every_visit (0884). (iv) The engine's
--   charge-line forecast (ottoq_recall_threshold_soc) knows no calling battery for number 4 and falls back to the one the
--   depot's returns show. (v) The plan does not know when a rider gets out: public.ottoq_car_on_the_road says that each
--   car is free at once until an operator's feed says better.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the bodies of the two changed functions
--   are the ones the files before left, and 0883 is there. P2 once. V2 each old text stands once, and each function is
--   stored as edited. V1 each function without its edit is the one from before. V3 on a finished run, rolled back, with
--   planted cars out and a reserve of 5%: number 1 calls the cars at 8% and at 25% for their battery. Number 4 with every
--   post taken for long calls neither, but calls a car at 8% with a report of a dirty cabin, for that report. With one
--   post open it calls the car at 8% and holds the one at 25%. With ten cars at 18% before a rush it calls none early
--   while call_plan_ahead_h is 0, and at 24 it does. Without a plan row the ladder's answer stands. It stages the cars it
--   needs itself, so it also runs after a demo that was ended, which leaves every car offline, every open trip aborted
--   and every stall empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: with recall_implementation_id at 1 every new
--   branch is the old one. Who chooses number 4 certifies with it.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889 must be undone before this one, in that order (those of them
--   that are applied). They change the same functions or use what this file makes, and a snapshot holds a whole function:
--   put back too early it takes their changes out without a word, and their own rollback then brings this file's half
--   back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0886_pre'; ALTER TABLE
--   public.ottoq_policy_params DROP CONSTRAINT ottoq_policy_params_recall_implementation_known; DELETE FROM
--   public.ottoq_policy_params WHERE param_key = 'recall_implementation_id' AND param_value = 4; DELETE FROM
--   public.ottoq_recall_implementations WHERE impl_id = 4 (the dial's old ceiling and words are among the definitions);
--   DROP FUNCTION public.ottoq_call_planner_on(uuid), public.ottoq_curve_at(float8[],float8),
--   public.ottoq_curve_minutes(float8[],float8,float8), public.ottoq_charge_curves_fill(uuid),
--   public.ottoq_charge_air_slowdown_fill(), public.ottoq_charge_slowdown(numeric),
--   public.ottoq_gate_keep(uuid,timestamptz), public.ottoq_car_on_the_road(uuid,uuid,timestamptz),
--   public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer),
--   public.ottoq_dirt_due_step(float8,float8,float8[],float8,float8),
--   public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer), public.ottoq_plan_calls(uuid,timestamptz,numeric),
--   public.ottoq_plan_calls_tick(uuid,timestamptz,numeric),
--   public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric); DELETE FROM
--   public.ottoq_run_scope_registry WHERE table_name IN ('ottoq_charge_curves', 'ottoq_charge_air_slowdown',
--   'ottoq_call_plans', 'ottoq_call_plan_calls', 'ottoq_call_line_waits'); DROP TABLE public.ottoq_charge_curves,
--   public.ottoq_charge_air_slowdown, public.ottoq_call_plans, public.ottoq_call_plan_calls,
--   public.ottoq_call_line_waits; DELETE FROM public.ottoq_policy_params WHERE param_key IN ('call_plan_soc_pct',
--   'call_plan_floor_pct', 'call_plan_delay_min', 'call_plan_early_min', 'call_plan_change_before_min',
--   'call_plan_change_after_min', 'call_plan_burn_kw', 'call_plan_speed_kmh', 'call_plan_standby_kw',
--   'call_plan_ahead_h', 'call_plan_ahead_spare_posts', 'call_plan_ahead_slack_min', 'call_plan_ahead_max_pct',
--   'call_plan_sensor_from'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN ('call_plan_soc_pct',
--   'call_plan_floor_pct', 'call_plan_delay_min', 'call_plan_early_min', 'call_plan_change_before_min',
--   'call_plan_change_after_min', 'call_plan_burn_kw', 'call_plan_speed_kmh', 'call_plan_standby_kw',
--   'call_plan_ahead_h', 'call_plan_ahead_spare_posts', 'call_plan_ahead_slack_min', 'call_plan_ahead_max_pct',
--   'call_plan_sensor_from'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0886_%'.
--
-- APPLIED 2027-01-02 at 05:52:47 UTC (11:52 PM CT on 2027-01-01), ledger 20270102055247, through apply_migration, on the second send.
--   The database fetched the text itself from commit 2490c35 (sha256 cd84f7d2be5f62e96767eb9203a58e75682bd363a970466514233f2f668341aa,
--   73198 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The first send, from commit 61e210c, was refused by its own self-test and left nothing behind: the test had moved
--   each car's departure after it had looked for the nearest car, which then stood 25 minutes away and was rightly
--   called. The test was mended in commit 2490c35, the engine's part was not touched.
--   The self-test passed on run 50ff39ea-1851-487d-a9a3-cac9cb7912a2 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0886 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0886 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_depot_places(uuid)') IS NULL THEN RAISE EXCEPTION '0886 P1: public.ottoq_depot_places(uuid) does not exist: apply 0883 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '95f1c44a4105607aabeb508b9730a05a' THEN
    RAISE EXCEPTION '0886 P1: twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'b9a810101c430b02a9da3759b8e9c2e7' THEN
    RAISE EXCEPTION '0886 P1: twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_charge_curves') IS NOT NULL
     OR to_regclass('public.ottoq_charge_air_slowdown') IS NOT NULL
     OR to_regclass('public.ottoq_call_plans') IS NOT NULL
     OR to_regclass('public.ottoq_call_plan_calls') IS NOT NULL
     OR to_regclass('public.ottoq_call_line_waits') IS NOT NULL
     OR to_regprocedure('public.ottoq_call_planner_on(uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_curve_at(float8[],float8)') IS NOT NULL
     OR to_regprocedure('public.ottoq_curve_minutes(float8[],float8,float8)') IS NOT NULL
     OR to_regprocedure('public.ottoq_charge_curves_fill(uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_charge_air_slowdown_fill()') IS NOT NULL
     OR to_regprocedure('public.ottoq_charge_slowdown(numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_gate_keep(uuid,timestamptz)') IS NOT NULL
     OR to_regprocedure('public.ottoq_car_on_the_road(uuid,uuid,timestamptz)') IS NOT NULL
     OR to_regprocedure('public.ottoq_hours_ahead(uuid,uuid,timestamptz,integer)') IS NOT NULL
     OR to_regprocedure('public.ottoq_dirt_due_step(float8,float8,float8[],float8,float8)') IS NOT NULL
     OR to_regprocedure('public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer)') IS NOT NULL
     OR to_regprocedure('public.ottoq_plan_calls(uuid,timestamptz,numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_plan_calls_tick(uuid,timestamptz,numeric)') IS NOT NULL
     OR to_regprocedure('public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric)') IS NOT NULL THEN
    RAISE EXCEPTION '0886 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0886_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('call_plan_soc_pct', 'call_plan_floor_pct', 'call_plan_delay_min', 'call_plan_early_min', 'call_plan_change_before_min', 'call_plan_change_after_min', 'call_plan_burn_kw', 'call_plan_speed_kmh', 'call_plan_standby_kw', 'call_plan_ahead_h', 'call_plan_ahead_spare_posts', 'call_plan_ahead_slack_min', 'call_plan_ahead_max_pct', 'call_plan_sensor_from')) THEN
    RAISE EXCEPTION '0886 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0886_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
                    'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('call_plan_soc_pct', '0886: battery at or under which appointment_v1 may call a car home to charge, plus what its own drive home uses.', 8.5, 0, 100, 'ottoq_plan_calls, ottoq_call_look_ahead', false),
  ('call_plan_floor_pct', '0886: battery a car keeps when it reaches the gate, in the plan of appointment_v1.', 5, 0, 50, 'ottoq_gate_keep', false),
  ('call_plan_delay_min', '0886: or more than that floor: what the car would use to stand this many minutes in traffic in this hour''s weather, and 1%. 0: always the floor.', 90, 0, 240, 'ottoq_gate_keep', false),
  ('call_plan_early_min', '0886: how many minutes before its post opens a called car may reach the gate.', 15, 0, 60, 'ottoq_plan_calls', false),
  ('call_plan_change_before_min', '0886: minutes a post is taken before the charge starts (car in, arm connects), for the plan.', 2, 0, 30, 'ottoq_plan_calls, ottoq_call_look_ahead', false),
  ('call_plan_change_after_min', '0886: minutes a post is taken after the charge ends (arm off, car out), for the plan.', 3, 0, 30, 'ottoq_plan_calls, ottoq_call_look_ahead', false),
  ('call_plan_burn_kw', '0886: what a car that drives home draws at most, in kW, to size its last drive. 6.5 in mild weather, 11 in the lab''s January.', 6.5, 1, 30, 'ottoq_plan_calls, ottoq_call_look_ahead', false),
  ('call_plan_speed_kmh', '0886: a working car''s speed with stops and empty driving, in km/h, to foresee the hours ahead.', 16.8, 1, 80, 'ottoq_hours_ahead', false),
  ('call_plan_standby_kw', '0886: what a car that is out and parked draws, in kW, to foresee the hours ahead.', 0.5, 0, 5, 'ottoq_hours_ahead', false),
  ('call_plan_ahead_h', '0886: hours of charging that the plan looks ahead, so that a rush for the posts is started early. 0: no car is called early. The lab''s tested value is 24.', 0, 0, 40, 'ottoq_call_look_ahead', false),
  ('call_plan_ahead_spare_posts', '0886: posts that the look-ahead leaves out, for the cars nobody could foresee.', 3, 0, 29, 'ottoq_call_look_ahead', false),
  ('call_plan_ahead_slack_min', '0886: how many minutes before its latest minute a car that a rush would catch may come.', 60, 0, 240, 'ottoq_plan_calls', false),
  ('call_plan_ahead_max_pct', '0886: the look-ahead calls no car above this battery.', 20, 0, 100, 'ottoq_plan_calls', false),
  ('call_plan_sensor_from', '0886: dirt from which a car whose sensors fall due before its battery may be called a little early for the clean, when a rush would catch it. 0: never. The lab''s tested value is 0.25.', 0, 0, 1, 'ottoq_plan_calls', false);

-- ── number 4 in the registry of who decides a call home, parked, and room for it in the dial that chooses ──
DO $reg$
DECLARE n integer;
BEGIN
  IF EXISTS (SELECT 1 FROM public.ottoq_recall_implementations WHERE impl_id = 4 OR implementation = 'appointment_v1') THEN RAISE EXCEPTION '0886 P1: number 4 is taken'; END IF;
  INSERT INTO public.ottoq_recall_implementations (impl_id, implementation, evaluator_function, status, note) VALUES
    (4, 'appointment_v1', 'ottoq_recall_by_appointment_v1', 'parked',
     '0886. naive_threshold_v1 with one change: the battery line, the night wave and the wash day call nobody by themselves. A car that needs the depot is called when its drive home ends at the minute a charging post opens (public.ottoq_plan_calls, once a tick). Parked: twin runs only, until a person marks it active.');
  INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
  SELECT '0886_pre', 'table_row', 'public', 'ottoq_policy_param_catalog', x.d, md5(x.d)
    FROM (SELECT format('UPDATE public.ottoq_policy_param_catalog SET max_value = %s, description = %L WHERE param_key = %L', c.max_value, c.description, c.param_key) AS d
            FROM public.ottoq_policy_param_catalog c WHERE c.param_key = 'recall_implementation_id') x;
  UPDATE public.ottoq_policy_param_catalog SET max_value = 4,
         description = replace(description, 'so the ceiling is 2 and the resolver refuses it in any run.', 'and the resolver refuses it in any run (OQ211).')
                       || ' 0886: 4 = appointment_v1, a car comes home by appointment; parked, so twin runs only until a person marks it active.'
   WHERE param_key = 'recall_implementation_id' AND max_value = 2 AND description LIKE '%so the ceiling is 2 and the resolver refuses it in any run.%';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION '0886 P1: the row of recall_implementation_id is not the one of 0542'; END IF;
END $reg$;
-- number 3 is retired, and the resolver answers it with an error that stops every tick. NOT VALID: rows of runs that ended before 0542 hold a 3 and stay as they are
ALTER TABLE public.ottoq_policy_params
  ADD CONSTRAINT ottoq_policy_params_recall_implementation_known
  CHECK (param_key <> 'recall_implementation_id' OR param_value IN (1, 2, 4)) NOT VALID;

-- ── what each car needs on a post, by its own battery, and how the air changes it: worked out once, and again when a car or the charging function changes ──
CREATE TABLE public.ottoq_charge_curves (
  vehicle_id uuid PRIMARY KEY REFERENCES public.vehicles(id) ON DELETE CASCADE,
  kwh        float8 NOT NULL,
  post_min   float8[] NOT NULL,
  made_from  text NOT NULL
);
COMMENT ON TABLE public.ottoq_charge_curves IS
  '0886: minutes on a charging post from empty to 0, 1, ... 100%, for each car, by the engine''s own charging function at 25 degrees (post_min[1] is 0%). made_from: the fingerprint of that function and of the car''s battery, plug and health; a row with another one is worked out again.';
CREATE TABLE public.ottoq_charge_air_slowdown (
  air_c     integer PRIMARY KEY,
  slow      float8 NOT NULL,
  made_from text NOT NULL
);
COMMENT ON TABLE public.ottoq_charge_air_slowdown IS
  '0886: how many times as long a charge takes as at 25 degrees, by the air when it starts (an average over an hour on the post, by the engine''s own charging function).';

-- ── the plan of each tick, the calls it made, and how long a car stood at its calling line ──
CREATE TABLE public.ottoq_call_plans (
  sim_run_id   uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  planned_at   timestamptz NOT NULL,
  posts        integer NOT NULL,
  posts_open   integer NOT NULL,
  waiting      integer NOT NULL,
  driving_home integer NOT NULL,
  inside       integer NOT NULL,
  out_cars     integer NOT NULL,
  riders_ask   integer,
  called       integer NOT NULL,
  why_none     text,
  PRIMARY KEY (sim_run_id, planned_at)
);
COMMENT ON TABLE public.ottoq_call_plans IS
  '0886: one row for each tick in which appointment_v1 planned the calls. No row: no plan was made and the ladder decided. why_none: why no plan could call anybody.';
CREATE TABLE public.ottoq_call_plan_calls (
  sim_run_id     uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  planned_at     timestamptz NOT NULL,
  vehicle_id     uuid NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  return_trigger text NOT NULL,
  must           boolean NOT NULL,
  opens_in_min   numeric NOT NULL,
  drive_min      float8 NOT NULL,
  soc            numeric NOT NULL,
  keeps          numeric NOT NULL,
  hours_out      numeric NOT NULL,
  soil           numeric NOT NULL,
  PRIMARY KEY (sim_run_id, planned_at, vehicle_id)
);
COMMENT ON TABLE public.ottoq_call_plan_calls IS
  '0886: the cars that a tick''s plan calls home. must: called whatever the posts do, because it would else reach the gate with less than it must keep. opens_in_min: when its post opens. drive_min: its drive home. keeps: battery it must keep at the gate.';
CREATE TABLE public.ottoq_call_line_waits (
  dispatch_id uuid PRIMARY KEY,
  sim_run_id  uuid NOT NULL REFERENCES public.ottoq_sim_runs(sim_run_id),
  vehicle_id  uuid NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  since       timestamptz NOT NULL,
  at_line_min float8 NOT NULL,
  parked_min  float8 NOT NULL
);
COMMENT ON TABLE public.ottoq_call_line_waits IS
  '0886: for each trip, since when the car was low enough to be called for its battery, how many minutes it was held there, and how many of them it stood parked with no rider. Those are a wait for a post.';
CREATE INDEX ottoq_call_line_waits_run ON public.ottoq_call_line_waits (sim_run_id, vehicle_id);
ALTER TABLE public.ottoq_charge_curves       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_charge_air_slowdown ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_call_plans          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_call_plan_calls     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_call_line_waits     ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_call_plans_read      ON public.ottoq_call_plans      FOR SELECT TO authenticated USING (true);
CREATE POLICY ottoq_call_plan_calls_read ON public.ottoq_call_plan_calls FOR SELECT TO authenticated USING (true);
CREATE POLICY ottoq_call_line_waits_read ON public.ottoq_call_line_waits FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_charge_curves, public.ottoq_charge_air_slowdown, public.ottoq_call_plans, public.ottoq_call_plan_calls, public.ottoq_call_line_waits FROM anon, authenticated;
GRANT SELECT ON public.ottoq_call_plans, public.ottoq_call_plan_calls, public.ottoq_call_line_waits TO authenticated;
GRANT SELECT ON public.ottoq_charge_curves, public.ottoq_charge_air_slowdown, public.ottoq_call_plans, public.ottoq_call_plan_calls, public.ottoq_call_line_waits TO service_role;
INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note) VALUES
  ('public', 'ottoq_call_plans', 'sim_run_id', 'engine', '0886: the plan of calls of each tick; the purge takes it with the run'),
  ('public', 'ottoq_call_plan_calls', 'sim_run_id', 'engine', '0886: the calls of those plans; the purge takes them with the run'),
  ('public', 'ottoq_call_line_waits', 'sim_run_id', 'engine', '0886: how long a car stood at its calling line on each trip; the purge takes it with the run');

-- ── is number 4 the one that decides in this run ──
CREATE FUNCTION public.ottoq_call_planner_on(p_sim_run_id uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT EXISTS (SELECT 1 FROM public.ottoq_recall_implementations i
                  WHERE i.impl_id = public.ottoq_policy_get(p_sim_run_id, 'recall_implementation_id', 1)::integer AND i.evaluator_function = 'ottoq_recall_by_appointment_v1')
$fn$;
COMMENT ON FUNCTION public.ottoq_call_planner_on(uuid) IS '0886: true when the run''s recall_implementation_id chooses appointment_v1.';

-- ── minutes on a post by the car's own curve ──
CREATE FUNCTION public.ottoq_curve_at(p_curve float8[], p_pct float8) RETURNS float8
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT p_curve[k + 1] + (LEAST(100, GREATEST(0, p_pct)) - k) * (p_curve[LEAST(k + 2, 101)] - p_curve[k + 1]) FROM (SELECT floor(LEAST(100, GREATEST(0, p_pct)))::integer AS k) q
$fn$;
CREATE FUNCTION public.ottoq_curve_minutes(p_curve float8[], p_from float8, p_to float8) RETURNS float8
LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT GREATEST(0, public.ottoq_curve_at(p_curve, p_to) - public.ottoq_curve_at(p_curve, p_from))
$fn$;
COMMENT ON FUNCTION public.ottoq_curve_at(float8[], float8) IS '0886: minutes from empty to a battery level, on a curve of ottoq_charge_curves.';
COMMENT ON FUNCTION public.ottoq_curve_minutes(float8[], float8, float8) IS '0886: minutes on a post from one battery level to another, on a curve of ottoq_charge_curves.';

CREATE FUNCTION public.ottoq_charge_curves_fill(p_depot_id uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE
  v_rule text := (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = 'public.ottoq_sim_compute_charge_rate(numeric,numeric,numeric,numeric,numeric,numeric,numeric,bigint,text)'::regprocedure);
  v_post_kw numeric := COALESCE((SELECT max(h.max_kw) FROM ottoq_ocpp_chargers h WHERE h.depot_id = p_depot_id AND h.decommissioned_at IS NULL), 350);
  v_n integer;
BEGIN
  INSERT INTO public.ottoq_charge_curves AS o (vehicle_id, kwh, post_min, made_from)
  SELECT v.id, v.battery_capacity_kwh, array_prepend(0::float8, array_agg(q.m::float8 ORDER BY q.k)), v.made_from
    FROM (SELECT x.id, x.battery_capacity_kwh, x.inlet_max_kw, COALESCE((x.config->>'battery_soh_pct')::numeric, 95) AS soh,
                 md5(concat_ws('|', v_rule, v_post_kw, x.battery_capacity_kwh, x.inlet_max_kw, x.config->>'battery_soh_pct')) AS made_from
            FROM vehicles x WHERE x.home_depot_id = p_depot_id AND x.category = 'autonomous' AND x.battery_capacity_kwh > 0) v
    CROSS JOIN LATERAL (
      SELECT k, sum(v.battery_capacity_kwh / 100.0 * 60.0 / GREATEST(0.5, public.ottoq_sim_compute_charge_rate(
                  p_soc_pct := k - 0.5, p_battery_temp_c := 25, p_ambient_temp_c := 25, p_charger_max_kw := v_post_kw,
                  p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
                  p_battery_soh_pct := v.soh, p_noise_seed := 0, p_noise_salt := 'plan')))
                OVER (ORDER BY k) AS m
        FROM generate_series(1, 100) k) q
   WHERE NOT EXISTS (SELECT 1 FROM public.ottoq_charge_curves c WHERE c.vehicle_id = v.id AND c.made_from = v.made_from)
   GROUP BY v.id, v.battery_capacity_kwh, v.made_from
  ON CONFLICT (vehicle_id) DO UPDATE SET kwh = EXCLUDED.kwh, post_min = EXCLUDED.post_min, made_from = EXCLUDED.made_from;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END $fn$;
COMMENT ON FUNCTION public.ottoq_charge_curves_fill(uuid) IS '0886: works out ottoq_charge_curves for the cars of a depot that have no row or an outdated one, and says how many.';

-- the engine puts a battery 5 to 13 degrees above the air, warms it by up to 15 more in the first half hour on the post, and slows its charge under 15 and over 35 degrees
CREATE FUNCTION public.ottoq_charge_air_slowdown_fill() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE
  v_rule text := (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = 'public.ottoq_sim_compute_charge_rate(numeric,numeric,numeric,numeric,numeric,numeric,numeric,bigint,text)'::regprocedure);
  v_kw numeric; v_n integer;
BEGIN
  IF (SELECT count(*) FROM public.ottoq_charge_air_slowdown WHERE made_from = v_rule) = 86 THEN RETURN 0; END IF;
  v_kw := public.ottoq_sim_compute_charge_rate(50, 25, 25, 350, 200, 93, 95, 0, 'plan');
  INSERT INTO public.ottoq_charge_air_slowdown AS o (air_c, slow, made_from)
  SELECT a, avg(v_kw / GREATEST(0.1, public.ottoq_sim_compute_charge_rate(50, a + 5 + u * 0.5 + LEAST(15, m * 0.5), a, 350, 200, 93, 95, 0, 'plan'))), v_rule
    FROM generate_series(-35, 50) a, generate_series(0, 16) u, generate_series(0, 55, 5) m
   GROUP BY a
  ON CONFLICT (air_c) DO UPDATE SET slow = EXCLUDED.slow, made_from = EXCLUDED.made_from;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  RETURN v_n;
END $fn$;
COMMENT ON FUNCTION public.ottoq_charge_air_slowdown_fill() IS '0886: works out ottoq_charge_air_slowdown when it is empty or made from another charging function. A file that changes how warm a battery gets on the post has to change this one too.';
CREATE FUNCTION public.ottoq_charge_slowdown(p_air_c numeric) RETURNS float8
LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT COALESCE((SELECT s.slow FROM public.ottoq_charge_air_slowdown s WHERE s.air_c = LEAST(50, GREATEST(-35, round(p_air_c)))::integer), 1)
$fn$;
COMMENT ON FUNCTION public.ottoq_charge_slowdown(numeric) IS '0886: how many times as long a charge takes that starts in this air as one at 25 degrees; 1 when it is not known.';

-- ── what a car keeps when it reaches the gate. 5% is enough for a delay of 90 minutes in mild air (cabin and computer draw about 1.5 kW). In frost the same delay takes 8%,
--    and a car that left with 5% to spare would stop on the road. So the reserve follows the weather and the battery, and the calling line moves up with it ──
CREATE FUNCTION public.ottoq_gate_keep(p_sim_run_id uuid, p_clock timestamptz, OUT floor_pct float8, OUT kwh float8)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
  SELECT ottoq_policy_get(p_sim_run_id, 'call_plan_floor_pct', 5)::float8,
         ottoq_policy_get(p_sim_run_id, 'call_plan_delay_min', 90)::float8 / 60.0 * 1.10 * ottoq_sim_compute_discharge_rate(0, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock), 90, 0, NULL, 0, 'plan')::float8
$fn$;
COMMENT ON FUNCTION public.ottoq_gate_keep(uuid, timestamptz) IS '0886: the least battery a car may have at the gate, as a percentage and as the energy a long delay takes in this hour''s weather. The larger one counts.';

-- ── does a car that is out have riders, and when is it free to drive home. No operator says so yet ──
CREATE FUNCTION public.ottoq_car_on_the_road(p_sim_run_id uuid, p_vehicle_id uuid, p_clock timestamptz, OUT has_riders boolean, OUT free_in_min numeric)
LANGUAGE sql STABLE SET search_path TO 'pg_catalog' AS $fn$
  SELECT true, 0::numeric
$fn$;
COMMENT ON FUNCTION public.ottoq_car_on_the_road(uuid, uuid, timestamptz) IS
  '0886: whether a car that is out has riders to serve, and in how many minutes its ride is over. Nobody tells OTTO-Q yet, so: busy, and free at once. The place for an operator''s own word.';

-- ── what the hours ahead hold, in steps of ten minutes: the energy that a car out will have used by the end of each step, on average (riders by hour, the cars that must be out
--    because the depot holds only so many, the engine's energy formula), how slow a charge will be, and the dirt that this driving puts on the sensors. The air is today's with
--    the month's usual swing by hour. Dry: the engine counts no rain ──
CREATE FUNCTION public.ottoq_hours_ahead(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamptz, p_steps integer, OUT used float8[], OUT slow float8[], OUT dirt float8[])
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE
  v_air float8 := COALESCE(ottoq_sim_site_ambient_c(p_sim_run_id, p_clock), 20); v_now int := EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int;
  v_half float8 := COALESCE((ottoq_feed_plan('ambient_temp_c')->'monthly'->to_char(p_clock AT TIME ZONE 'America/Chicago', 'MM')->>'diurnal_half_c')::float8, 5);
  v_places float8 := public.ottoq_depot_places(p_depot_id); v_kmh float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_speed_kmh', 16.8); v_parked float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_standby_kw', 0.5);
  v_fleet float8; v_at timestamptz; v_h int; v_last int := -1; v_kw float8; v_t float8; v_slow float8; v_ask float8; v_work float8; v_sum float8 := 0;
  v_soil float8 := ottoq_policy_get(p_sim_run_id, 'soil_rate_per_km', 0.0016) * v_kmh / 6; v_dirt float8 := 0;
BEGIN
  SELECT count(*) INTO v_fleet FROM vehicles v WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous';
  used := '{}'; slow := '{}'; dirt := '{}';
  FOR k IN 0..p_steps - 1 LOOP
    v_at := p_clock + k * interval '10 minutes'; v_h := EXTRACT(HOUR FROM v_at AT TIME ZONE 'America/Chicago')::int;
    IF v_h <> v_last THEN
      v_last := v_h; v_t := v_air + v_half * (cos(radians(15.0 * (v_h - 14))) - cos(radians(15.0 * (v_now - 14))));
      v_slow := public.ottoq_charge_slowdown(v_t::numeric); v_ask := public.ottoq_deploy_target_now(p_sim_run_id, p_depot_id, v_at);
      v_work := LEAST(1, v_ask / GREATEST(1, v_ask, v_fleet - v_places));
      v_kw := v_work * 1.02 * ottoq_sim_compute_discharge_rate((v_kmh / 0.625)::numeric, v_t::numeric, 90, 0.625, NULL, 0, 'plan') + (1 - v_work) * v_parked;
    END IF;
    v_sum := v_sum + v_kw / 6; used := used || v_sum; slow := slow || v_slow; v_dirt := v_dirt + v_work * v_soil; dirt := dirt || v_dirt;
  END LOOP;
END $fn$;
COMMENT ON FUNCTION public.ottoq_hours_ahead(uuid, uuid, timestamptz, integer) IS '0886: energy in kWh, charging slowness and sensor dirt of an average car out, at the end of each ten minutes from now.';

-- ── the first of those steps at whose end a car's sensors are due: 0 if they are due now, NULL if not within the hours looked at. p_rate: how fast this car gathers dirt (1 on
--    average). p_dries: what dries off in ten minutes. The dirt never falls below nothing ──
CREATE FUNCTION public.ottoq_dirt_due_step(p_soil float8, p_rate float8, p_dirt float8[], p_dries float8, p_due float8) RETURNS integer
LANGUAGE plpgsql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
DECLARE s float8 := p_soil; n int := array_length(p_dirt, 1);
BEGIN
  IF s >= p_due THEN RETURN 0; END IF;
  IF s + p_rate * p_dirt[n] < p_due THEN RETURN NULL; END IF;                       -- not even if nothing dried
  s := GREATEST(0, s + p_rate * p_dirt[1] - p_dries);
  IF s >= p_due THEN RETURN 1; END IF;
  FOR k IN 2..n LOOP
    s := GREATEST(0, s + p_rate * (p_dirt[k] - p_dirt[k - 1]) - p_dries);
    IF s >= p_due THEN RETURN k; END IF;
  END LOOP;
  RETURN NULL;
END $fn$;
COMMENT ON FUNCTION public.ottoq_dirt_due_step(float8, float8, float8[], float8, float8) IS '0886: in how many steps of ten minutes a car''s sensors fall due, on the dirt of ottoq_hours_ahead.';

-- ── the look-ahead. Each car out has a latest minute at which its charge can start: its battery, less what the hours ahead will take, reaches the calling line, or its sensors are
--    due, whichever comes first. The posts are given to those charges from the last one backwards, each as late as it can be and still leave room for the ones after it. With no
--    rush ahead each car keeps its own latest minute and nobody comes early. With one, the charges that do not fit slide forward into the quiet hours before. Only the cars that
--    the plan had to move are returned. late: minutes from now. sensors_first: the car's sensors fall due before its battery ──
CREATE FUNCTION public.ottoq_call_look_ahead(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamptz, p_posts integer) RETURNS TABLE (car uuid, late float8, sensors_first boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
#variable_conflict use_column
DECLARE
  v_steps int := (ottoq_policy_get(p_sim_run_id, 'call_plan_ahead_h', 0) * 6)::int; v_np int := GREATEST(1, p_posts - ottoq_policy_get(p_sim_run_id, 'call_plan_ahead_spare_posts', 3)::int);
  v_call_at float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_soc_pct', 8.5);
  v_hold float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_change_before_min', 2) + ottoq_policy_get(p_sim_run_id, 'call_plan_change_after_min', 3);
  v_burn_kw float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_burn_kw', 6.5); v_drive float8 := 14;       -- the average drive home, a rider dropped off first
  v_used float8[]; v_slow float8[]; v_dirt float8[]; v_from float8[]; b int; r record; v_at float8; v_need float8; v_soc float8; v_keep record;
  v_due float8 := CASE WHEN ottoq_policy_get(p_sim_run_id, 'recall_sensor_due_at_once', 0) >= 1 THEN ottoq_policy_get(p_sim_run_id, 'sensor_soil_threshold', 0.35) ELSE 1e9 END;
  v_dries float8 := ottoq_policy_get(p_sim_run_id, 'soil_decay_per_tick', 0.010) / 3.0;        -- the engine's number is for 30 minutes on the road
BEGIN
  IF v_steps < 1 THEN RETURN; END IF;
  SELECT * INTO v_keep FROM public.ottoq_gate_keep(p_sim_run_id, p_clock);
  SELECT h.used, h.slow, h.dirt INTO v_used, v_slow, v_dirt FROM public.ottoq_hours_ahead(p_sim_run_id, p_depot_id, p_clock, v_steps) h;
  v_from := array_fill(1e9::float8, ARRAY[v_np]);
  FOR r IN
    SELECT q.car, q.kwh, q.post_min, q.soc, q.target, q.first AS dirt_first, 10.0 * CASE WHEN q.first THEN q.dirty ELSE q.flat END + v_drive AS by_min,
           CASE WHEN q.first THEN GREATEST(q.line, q.soc - (CASE WHEN q.dirty > 0 THEN v_used[q.dirty] ELSE 0 END + v_burn_kw * v_drive / 60.0) / q.kwh * 100.0) ELSE q.line END AS low      -- its battery when that charge starts
      FROM (SELECT z.*, z.dirty IS NOT NULL AND (z.flat IS NULL OR z.dirty < z.flat) AS first
              FROM (SELECT o.*, public.ottoq_dirt_due_step(o.soil, o.rate, v_dirt, v_dries, v_due) AS dirty, CASE WHEN o.spare < v_used[v_steps] THEN width_bucket(o.spare, v_used) + 1 END AS flat
                      FROM (SELECT p.*, (p.soc - p.line) / 100.0 * p.kwh - v_burn_kw * v_drive / 60.0 AS spare
                              FROM (SELECT d.vehicle_id AS car, c.kwh, c.post_min, v_call_at + GREATEST(0, 1 + v_keep.kwh / c.kwh * 100.0 - v_keep.floor_pct) AS line, ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target,
                                           GREATEST(0, d.soc_at_dispatch_pct - COALESCE(d.energy_consumed_kwh, 0) / v.battery_capacity_kwh * 100.0)::float8 AS soc,
                                           COALESCE(w.soil_index, 0)::float8 AS soil, COALESCE(NULLIF(v.config->>'soil_rate', '')::float8, 1) AS rate
                                      FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id JOIN public.ottoq_charge_curves c ON c.vehicle_id = v.id
                                      LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
                                     WHERE d.sim_run_id = p_sim_run_id AND d.status = 'active') p) o) z) q
     WHERE q.first OR q.flat IS NOT NULL
     ORDER BY by_min DESC, q.car
  LOOP
    b := 1; FOR i IN 2..v_np LOOP IF v_from[i] > v_from[b] THEN b := i; END IF; END LOOP;
    v_need := v_hold + public.ottoq_curve_minutes(r.post_min, r.low, r.target) * v_slow[LEAST(v_steps, GREATEST(1, (r.by_min / 10)::int))];
    v_at := LEAST(v_from[b] - v_need, r.by_min);
    IF v_at < r.by_min THEN                                                            -- earlier than it must: fuller, so quicker
      v_soc := LEAST(r.soc, r.low + (v_used[LEAST(v_steps, GREATEST(1, (r.by_min / 10)::int))] - v_used[LEAST(v_steps, GREATEST(1, (v_at / 10)::int))]) / r.kwh * 100.0);
      v_need := v_hold + public.ottoq_curve_minutes(r.post_min, v_soc, r.target) * v_slow[LEAST(v_steps, GREATEST(1, (v_at / 10)::int))];
      v_at := LEAST(v_from[b] - v_need, r.by_min);
    END IF;
    v_from[b] := v_at;
    IF v_at < r.by_min THEN car := r.car; late := v_at; sensors_first := r.dirt_first; RETURN NEXT; END IF;      -- a car that keeps its own latest minute has no rush ahead of it
  END LOOP;
END $fn$;
COMMENT ON FUNCTION public.ottoq_call_look_ahead(uuid, uuid, timestamptz, integer) IS
  '0886: the cars that a rush for the posts would catch in the next call_plan_ahead_h hours, and the latest minute from now at which each can start its charge. Empty while call_plan_ahead_h is 0.';

-- ── the plan of one tick: it writes one row of ottoq_call_plans and one of ottoq_call_plan_calls for each car to call now, and says how many ──
CREATE FUNCTION public.ottoq_plan_calls(p_sim_run_id uuid, p_clock timestamptz, p_tick_minutes numeric) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE
  v_depot uuid; v_start timestamptz; v_open float8[] := '{}'; v_n int; b int; r record; v_called int := 0; v_why_none text;
  v_tick float8 := GREATEST(p_tick_minutes, 0.1); v_arrive float8; v_must boolean; v_due boolean; v_keep record;
  v_early float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_early_min', 15); v_before float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_change_before_min', 2);
  v_after float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_change_after_min', 3); v_call_at float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_soc_pct', 8.5);
  v_burn_kw float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_burn_kw', 6.5); v_slack float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_ahead_slack_min', 60);
  v_ahead_max float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_ahead_max_pct', 20); v_dirt_early float8 := ottoq_policy_get(p_sim_run_id, 'call_plan_sensor_from', 0);
  v_eta_else numeric := GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id, 'return_eta_minutes', 30), 30));
  v_slow float8; v_inside int; v_homebound int := 0; v_out int; v_waiting int := 0; v_free int := 0;
BEGIN
  SELECT q.depot_id, q.sim_clock_start INTO v_depot, v_start FROM ottoq_sim_runs q WHERE q.sim_run_id = p_sim_run_id;
  PERFORM public.ottoq_charge_curves_fill(v_depot);
  PERFORM public.ottoq_charge_air_slowdown_fill();
  v_slow := public.ottoq_charge_slowdown(ottoq_sim_site_ambient_c(p_sim_run_id, p_clock));
  SELECT * INTO v_keep FROM public.ottoq_gate_keep(p_sim_run_id, p_clock);
  SELECT count(*) INTO v_out FROM ottoq_vehicle_dispatches WHERE sim_run_id = p_sim_run_id AND status = 'active';
  SELECT count(*) INTO v_inside FROM vehicles WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text NOT IN ('deployed', 'en_route_to_depot');

  -- 1. when each working post opens: a free one now, a taken one when its charge ends and the car is off it
  FOR r IN
    SELECT s.id, v.id AS car, v.current_soc::float8 AS soc, o.id AS session, c.post_min, public.ottoq_charge_slowdown(COALESCE(o.ambient_temp_c, ottoq_sim_site_ambient_c(p_sim_run_id, p_clock))) AS slow,
           CASE WHEN v.id IS NOT NULL THEN ottoq_effective_target_soc_at(v.id, p_clock)::float8 END AS target
      FROM stalls s JOIN ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id
      LEFT JOIN vehicles v ON v.id = s.current_vehicle_id
      LEFT JOIN ocpp_sessions o ON o.stall_id = s.id AND o.status = 'active' AND o.sim_run_id = p_sim_run_id
      LEFT JOIN public.ottoq_charge_curves c ON c.vehicle_id = v.id
     WHERE s.depot_id = v_depot AND s.stall_kind = 'charging' AND h.station_state::text NOT IN ('Faulted', 'Unavailable', 'Maintenance') AND s.status::text <> 'closed'
     ORDER BY s.id
  LOOP
    IF r.car IS NULL THEN v_open := v_open || 0::float8; v_free := v_free + 1;
    ELSIF r.session IS NOT NULL OR r.soc < r.target - 1 THEN
      v_open := v_open || (ceil(public.ottoq_curve_minutes(r.post_min, r.soc, r.target) * r.slow / v_tick) * v_tick + v_after);
    ELSE v_open := v_open || LEAST(v_after, v_tick);
    END IF;
  END LOOP;
  v_n := COALESCE(array_length(v_open, 1), 0);
  -- in the first five minutes of a run the cars that stood on the posts are still being put back on them, and each post looks free. No plan can be made then, or with no working
  -- post: a row that calls nobody, and the ladder's reserve, faults and reports go on calling
  v_why_none := CASE WHEN p_clock <= v_start + interval '5 minutes' THEN 'the first five minutes of the run' WHEN v_n = 0 THEN 'no charging post works' END;
  IF v_why_none IS NOT NULL THEN
    INSERT INTO public.ottoq_call_plans (sim_run_id, planned_at, posts, posts_open, waiting, driving_home, inside, out_cars, riders_ask, called, why_none)
    VALUES (p_sim_run_id, p_clock, v_n, v_free, 0, 0, v_inside, v_out, NULL, 0, v_why_none);
    RETURN 0;
  END IF;

  -- 2. the cars here that still need a post (one in a service bay when its stay ends), then the cars driving in, in the order they can take it
  FOR r IN
    SELECT q.*, c.post_min FROM (
      SELECT v.id AS car, CASE WHEN v.current_state = 'in_service_bay' THEN GREATEST(0, COALESCE(EXTRACT(EPOCH FROM ((v.config->>'service_ends_at')::timestamptz - p_clock)) / 60.0, 0)) ELSE 0 END::float8 AS arrive,
             min(n.arrived_at) AS since, v.current_soc::float8 AS soc, ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, false AS homebound
        FROM vehicles v JOIN ottoq_visit_needs n ON n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
        LEFT JOIN stalls s ON s.id = v.current_stall_id
       WHERE v.home_depot_id = v_depot AND v.category = 'autonomous' AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot', 'offline')
         AND s.stall_kind IS DISTINCT FROM 'charging'
         AND EXISTS (SELECT 1 FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))
       GROUP BY v.id
      UNION ALL
      SELECT d.vehicle_id, GREATEST(0, ceil((EXTRACT(EPOCH FROM (d.returning_started_at - p_clock)) / 60.0 + COALESCE(d.return_eta_minutes, 30)) / v_tick) * v_tick)::float8,
             d.returning_started_at, v.current_soc::float8, ottoq_effective_target_soc_at(v.id, p_clock)::float8, true
        FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id
       WHERE d.sim_run_id = p_sim_run_id AND d.status = 'returning') q
      JOIN public.ottoq_charge_curves c ON c.vehicle_id = q.car
     ORDER BY q.arrive, q.since, q.car
  LOOP
    IF r.homebound THEN v_homebound := v_homebound + 1; ELSE v_waiting := v_waiting + 1; END IF;
    CONTINUE WHEN r.soc >= r.target - 1;
    b := 1; FOR i IN 2..v_n LOOP IF v_open[i] < v_open[b] THEN b := i; END IF; END LOOP;
    v_open[b] := GREATEST(v_open[b], r.arrive) + v_before + public.ottoq_curve_minutes(r.post_min, r.soc, r.target) * v_slow + v_after;
  END LOOP;

  -- 3. the cars out, each given the next opening
  FOR r IN
    WITH outside AS MATERIALIZED (
      SELECT d.vehicle_id AS car, d.dispatch_id, c.kwh, c.post_min, GREATEST(v_keep.floor_pct, 1 + v_keep.kwh / c.kwh * 100.0) AS keep, EXTRACT(EPOCH FROM (p_clock - d.dispatched_at))::float8 / 3600.0 AS out_h,
             GREATEST(0, d.soc_at_dispatch_pct - COALESCE(d.energy_consumed_kwh, 0) / v.battery_capacity_kwh * 100.0)::float8 AS soc,
             ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, COALESCE(w.soil_index, 0)::float8 AS soil
        FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id JOIN public.ottoq_charge_curves c ON c.vehicle_id = v.id
        LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
       WHERE d.sim_run_id = p_sim_run_id AND d.status = 'active'),
    asked AS MATERIALIZED (
      SELECT x.*, l.late, x.soc <= v_call_at + x.keep - v_keep.floor_pct + 15 AS low, COALESCE(x.soc <= v_ahead_max AND l.late <= 60 + v_slack, false) AS ahead,
             COALESCE(v_dirt_early > 0 AND l.sensors_first AND x.soil >= v_dirt_early AND l.late <= 60 + v_slack, false) AS clean
        FROM outside x LEFT JOIN public.ottoq_call_look_ahead(p_sim_run_id, v_depot, p_clock, v_n) l USING (car)),
    timed AS MATERIALIZED (
      SELECT a.*, k.has_riders, (ceil((COALESCE(ottoq_computed_eta_minutes(a.car, v_depot, p_sim_run_id, p_clock), v_eta_else) + k.free_in_min) / v_tick) * v_tick)::float8 AS drive
        FROM asked a CROSS JOIN LATERAL public.ottoq_car_on_the_road(p_sim_run_id, a.car, p_clock) k WHERE a.low OR a.ahead OR a.clean),
    sorted AS (
      SELECT t.*, CASE WHEN t.soc <= v_call_at + t.keep - v_keep.floor_pct + v_burn_kw * t.drive / 60.0 / t.kwh * 100.0 THEN 1 WHEN t.ahead AND t.late <= t.drive + v_slack THEN 2 WHEN t.clean AND t.late <= t.drive + v_slack THEN 3 END AS why
        FROM timed t)
    SELECT s.*
      FROM sorted s LEFT JOIN public.ottoq_call_line_waits l ON l.dispatch_id = s.dispatch_id WHERE s.why IS NOT NULL
     ORDER BY s.why, CASE s.why WHEN 1 THEN -COALESCE(l.at_line_min, 0) ELSE s.late END, s.car
  LOOP
    IF r.why = 1 THEN
      INSERT INTO public.ottoq_call_line_waits AS q (dispatch_id, sim_run_id, vehicle_id, since, at_line_min, parked_min) VALUES (r.dispatch_id, p_sim_run_id, r.car, p_clock, v_tick, CASE WHEN r.has_riders THEN 0 ELSE v_tick END)
      ON CONFLICT (dispatch_id) DO UPDATE SET at_line_min = q.at_line_min + EXCLUDED.at_line_min, parked_min = q.parked_min + EXCLUDED.parked_min;
    END IF;
    b := 1; FOR i IN 2..v_n LOOP IF v_open[i] < v_open[b] THEN b := i; END IF; END LOOP;
    -- nobody further down can be on time for an opening more than an hour and a half off; only an empty car still matters
    EXIT WHEN r.why > 1 AND v_open[b] > 90;
    v_arrive := r.soc - v_burn_kw * r.drive / 60.0 / r.kwh * 100.0;
    v_must := r.why = 1 AND v_arrive - v_burn_kw * v_tick / 60.0 / r.kwh * 100.0 <= r.keep;
    v_due := v_open[b] <= r.drive + v_early;
    IF v_must OR v_due THEN
      INSERT INTO public.ottoq_call_plan_calls (sim_run_id, planned_at, vehicle_id, return_trigger, must, opens_in_min, drive_min, soc, keeps, hours_out, soil)
      VALUES (p_sim_run_id, p_clock, r.car, (ARRAY['low_soc_reserve', 'ahead_of_rush', 'sensor_clean_ahead'])[r.why], v_must, round(v_open[b]::numeric, 1), r.drive,
              round(r.soc::numeric, 1), round(r.keep::numeric, 1), round(r.out_h::numeric, 1), round(r.soil::numeric, 3));
      v_called := v_called + 1;
    END IF;
    -- called or not, the opening is this car's
    v_open[b] := GREATEST(v_open[b], r.drive) + v_before + public.ottoq_curve_minutes(r.post_min, GREATEST(2, v_arrive), r.target) * v_slow + v_after;
  END LOOP;
  INSERT INTO public.ottoq_call_plans (sim_run_id, planned_at, posts, posts_open, waiting, driving_home, inside, out_cars, riders_ask, called, why_none)
  VALUES (p_sim_run_id, p_clock, v_n, v_free, v_waiting, v_homebound, v_inside, v_out, public.ottoq_deploy_target_now(p_sim_run_id, v_depot, p_clock), v_called, NULL);
  RETURN v_called;
END $fn$;
COMMENT ON FUNCTION public.ottoq_plan_calls(uuid, timestamptz, numeric) IS '0886: plans which cars are called home in this tick, so that each reaches the gate when a charging post opens. Read by ottoq_recall_by_appointment_v1.';

-- ── what the tick calls: nothing unless number 4 decides; a plan that fails leaves no row, and the ladder decides that minute ──
CREATE FUNCTION public.ottoq_plan_calls_tick(p_sim_run_id uuid, p_clock timestamptz, p_tick_minutes numeric) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
BEGIN
  IF NOT public.ottoq_call_planner_on(p_sim_run_id) THEN RETURN; END IF;
  BEGIN
    IF EXISTS (SELECT 1 FROM public.ottoq_call_plans q WHERE q.sim_run_id = p_sim_run_id AND q.planned_at = p_clock) THEN RETURN; END IF;
    PERFORM public.ottoq_plan_calls(p_sim_run_id, p_clock, p_tick_minutes);
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING '0886 plan of calls at % failed safely, the ladder decides this tick: % %', p_clock, SQLSTATE, SQLERRM;
  END;
END $fn$;
COMMENT ON FUNCTION public.ottoq_plan_calls_tick(uuid, timestamptz, numeric) IS '0886: called once a tick before the cars out are looked at. Does nothing unless recall_implementation_id chooses appointment_v1. Never stops the tick.';

-- ── number 4: the ladder, with the battery line, the night wave and the wash day waiting for the plan ──
CREATE FUNCTION public.ottoq_recall_by_appointment_v1(p_vehicle_id uuid, p_sim_run_id uuid, p_sim_clock_now timestamptz, p_horizon_min numeric DEFAULT 30, p_soc_pct numeric DEFAULT NULL)
RETURNS TABLE(should_return boolean, return_trigger text, urgency text, rung smallint, is_deferrable boolean, lead_ticks smallint, projected_eta_min numeric, evidence jsonb)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $fn$
DECLARE a record; z record; c record;
BEGIN
  SELECT q.* INTO a FROM public.ottoq_recall_naive_threshold_v1(p_vehicle_id, p_sim_run_id, p_sim_clock_now, p_horizon_min, p_soc_pct) q;
  IF NOT EXISTS (SELECT 1 FROM public.ottoq_call_plans q WHERE q.sim_run_id = p_sim_run_id AND q.planned_at = p_sim_clock_now) THEN
    RETURN QUERY SELECT a.should_return, a.return_trigger, a.urgency, a.rung, a.is_deferrable, a.lead_ticks, a.projected_eta_min,
                        a.evidence || jsonb_build_object('appointment_plan', jsonb_build_object('made', false));
    RETURN;
  END IF;
  SELECT q.* INTO c FROM public.ottoq_call_plan_calls q WHERE q.sim_run_id = p_sim_run_id AND q.planned_at = p_sim_clock_now AND q.vehicle_id = p_vehicle_id;
  IF FOUND
     AND NOT (COALESCE(a.should_return, false) AND a.return_trigger IN ('critical_reserve', 'fault_safety_critical', 'fault_major', 'fault_at_post', 'rider_flag_cleaning', 'comms_stale'))
     AND NOT (COALESCE(a.should_return, false) AND a.return_trigger = 'sensor_soil' AND c.return_trigger <> 'low_soc_reserve') THEN
    RETURN QUERY SELECT true, c.return_trigger, CASE WHEN c.return_trigger = 'low_soc_reserve' THEN 'urgent' ELSE 'routine' END,
                        (CASE c.return_trigger WHEN 'low_soc_reserve' THEN 3 WHEN 'sensor_clean_ahead' THEN 5 ELSE 6 END)::smallint, false, 0::smallint, c.drive_min::numeric,
                        (a.evidence - 'decision') || jsonb_build_object('appointment_plan', jsonb_build_object('trigger', c.return_trigger, 'must', c.must, 'opens_in_min', c.opens_in_min, 'drive_min', c.drive_min,
                          'soc', c.soc, 'keeps', c.keeps, 'hours_out', c.hours_out, 'soil', c.soil))
                        || CASE WHEN a.should_return THEN jsonb_build_object('ladder_said', a.return_trigger) ELSE '{}'::jsonb END;
    RETURN;
  END IF;
  IF a.should_return AND a.return_trigger = 'low_soc_reserve' THEN
    -- the ladder names the first reason only. Its battery line waits for the plan, so what else does it see: the same question with a full battery
    SELECT q.* INTO z FROM public.ottoq_recall_naive_threshold_v1(p_vehicle_id, p_sim_run_id, p_sim_clock_now, p_horizon_min, 100) q;
    IF z.should_return AND z.return_trigger NOT IN ('overnight_prestage', 'wash_cadence') THEN
      RETURN QUERY SELECT true, z.return_trigger, z.urgency, z.rung, z.is_deferrable, z.lead_ticks, z.projected_eta_min,
                          z.evidence || jsonb_build_object('soc', a.evidence->'soc', 'also', 'low_soc_reserve');
      RETURN;
    END IF;
  END IF;
  IF a.should_return AND a.return_trigger IN ('low_soc_reserve', 'overnight_prestage', 'wash_cadence') THEN
    RETURN QUERY SELECT false, NULL::text, 'none', 10::smallint, NULL::boolean, NULL::smallint, NULL::numeric,
                        a.evidence || jsonb_build_object('decision', 'held for its appointment; stay deployed', 'ladder_said', a.return_trigger);
    RETURN;
  END IF;
  RETURN QUERY SELECT a.should_return, a.return_trigger, a.urgency, a.rung, a.is_deferrable, a.lead_ticks, a.projected_eta_min, a.evidence;
END $fn$;
COMMENT ON FUNCTION public.ottoq_recall_by_appointment_v1(uuid, uuid, timestamptz, numeric, numeric) IS
  '0886: number 4 of ottoq_recall_implementations. naive_threshold_v1''s answer, except that its battery line, night wave and wash day wait for the plan of the tick (ottoq_plan_calls). With no plan for the minute the ladder''s answer stands.';
REVOKE ALL ON FUNCTION public.ottoq_call_planner_on(uuid), public.ottoq_curve_at(float8[], float8), public.ottoq_curve_minutes(float8[], float8, float8), public.ottoq_charge_curves_fill(uuid),
  public.ottoq_charge_air_slowdown_fill(), public.ottoq_charge_slowdown(numeric), public.ottoq_gate_keep(uuid, timestamptz), public.ottoq_car_on_the_road(uuid, uuid, timestamptz),
  public.ottoq_hours_ahead(uuid, uuid, timestamptz, integer), public.ottoq_dirt_due_step(float8, float8, float8[], float8, float8), public.ottoq_call_look_ahead(uuid, uuid, timestamptz, integer),
  public.ottoq_plan_calls(uuid, timestamptz, numeric), public.ottoq_plan_calls_tick(uuid, timestamptz, numeric), public.ottoq_recall_by_appointment_v1(uuid, uuid, timestamptz, numeric, numeric)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_call_planner_on(uuid), public.ottoq_curve_at(float8[], float8), public.ottoq_curve_minutes(float8[], float8, float8), public.ottoq_charge_curves_fill(uuid),
  public.ottoq_charge_air_slowdown_fill(), public.ottoq_charge_slowdown(numeric), public.ottoq_gate_keep(uuid, timestamptz), public.ottoq_car_on_the_road(uuid, uuid, timestamptz),
  public.ottoq_hours_ahead(uuid, uuid, timestamptz, integer), public.ottoq_dirt_due_step(float8, float8, float8[], float8, float8), public.ottoq_call_look_ahead(uuid, uuid, timestamptz, integer),
  public.ottoq_plan_calls(uuid, timestamptz, numeric), public.ottoq_plan_calls_tick(uuid, timestamptz, numeric), public.ottoq_recall_by_appointment_v1(uuid, uuid, timestamptz, numeric, numeric)
  TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0886_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0886_patch VALUES
(1, 'twin.ottoq_sim_advance_deployed_telemetry(uuid,timestamptz,numeric)',
$o$  v_publish := ottoq_policy_get(p_sim_run_id, 'twin_operator_publish', 0) >= 1;
$o$,
$n$  v_publish := ottoq_policy_get(p_sim_run_id, 'twin_operator_publish', 0) >= 1;

  -- 0886: with appointment_v1 chosen the calls of this tick are planned once, before the cars are looked at one by one
  PERFORM public.ottoq_plan_calls_tick(p_sim_run_id, p_sim_clock_now, p_tick_minutes);
$n$),
(2, 'twin.ottoq_sim_auto_dispatch_tick(uuid,timestamptz,numeric)',
$o$  v_recall_on   := ottoq_policy_get(p_sim_run_id,'overnight_recall_enabled',1) > 0;
$o$,
$n$  v_recall_on   := ottoq_policy_get(p_sim_run_id,'overnight_recall_enabled',1) > 0
                   AND NOT public.ottoq_call_planner_on(p_sim_run_id);   -- 0886: one planner calls cars home, nobody beside it
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0886_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0886 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0886 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0886_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0886_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0886_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0886 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0886_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'recall_implementation_id'; v_run uuid; v_depot uuid; v_clock timestamptz; v_low uuid; v_mid uuid; v_told uuid; v_rush uuid[]; v_post uuid; v_guest uuid; c record; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND r.sim_clock_current >= r.sim_clock_start + interval '10 minutes'
     AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id AND d.status IN ('active', 'aborted')) >= 13 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0886_selftest VALUES ('{"ran": false, "why": "no finished run of ten minutes or longer with thirteen cars out at its end"}'); RETURN; END IF;
  -- the cars out, the nearest first: one at 8%, one at 25%, one that a rider reports dirty, and ten more for the rush.
  -- How far away a car is can only be asked while its trip is open. A demo that was ended aborted the open trips: they are opened for this one look, which is rolled back
  BEGIN
  UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE sim_run_id = v_run AND status = 'aborted' AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run AND d.status IN ('active', 'returning'));
  -- where a car is goes with the minute it left, and in the scenes below every car left a minute ago: so it is asked for that departure. On the live twin the car that was nearest by its own departure
  -- was 25 minutes away by the other one, and the plan rightly called it at 8% although every post was taken
  UPDATE public.ottoq_vehicle_dispatches SET dispatched_at = v_clock - interval '1 minute' WHERE sim_run_id = v_run AND status = 'active';
  SELECT (array_agg(q.vehicle_id ORDER BY q.eta, q.vehicle_id))[1], (array_agg(q.vehicle_id ORDER BY q.eta, q.vehicle_id))[2], (array_agg(q.vehicle_id ORDER BY q.eta, q.vehicle_id))[3], (array_agg(q.vehicle_id ORDER BY q.eta, q.vehicle_id))[4:13]
    INTO v_low, v_mid, v_told, v_rush
    FROM (SELECT d.vehicle_id, public.ottoq_computed_eta_minutes(d.vehicle_id, v_depot, v_run, v_clock) AS eta FROM public.ottoq_vehicle_dispatches d
           WHERE d.sim_run_id = v_run AND d.status = 'active' GROUP BY d.vehicle_id) q WHERE q.eta <= 20;
  RAISE EXCEPTION USING ERRCODE = 'P0886', MESSAGE = 'looked';
  EXCEPTION WHEN SQLSTATE 'P0886' THEN NULL;
  END;
  -- a post that works, and the car that stands on it. In a demo that was ended the posts are empty: there cars that were not out are put on them below, the first of them on this one
  SELECT s.id, s.current_vehicle_id INTO v_post, v_guest FROM public.stalls s JOIN public.ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id AND h.station_state <> 'Faulted'
   WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' ORDER BY (s.current_vehicle_id IS NULL), s.stall_code LIMIT 1;
  IF v_guest IS NULL THEN
    SELECT x.id INTO v_guest FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text = 'offline'
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status IN ('active', 'returning', 'aborted')) ORDER BY x.id LIMIT 1;
  END IF;
  IF COALESCE(cardinality(v_rush), 0) < 10 OR v_post IS NULL OR v_guest IS NULL THEN
    INSERT INTO _0886_selftest VALUES ('{"ran": false, "why": "that run has fewer than 13 cars out within 20 minutes of the depot, or no car for a charging post"}'); RETURN;
  END IF;
  FOR c IN SELECT * FROM (VALUES (1, 'ladder', 1, false, false, 0, true), (2, 'every_post_taken', 4, false, false, 0, true), (3, 'one_post_open', 4, true, false, 0, true),
                                 (4, 'rush_not_looked_at', 4, true, true, 0, true), (5, 'rush_seen_ahead', 4, true, true, 24, true), (6, 'no_plan_made', 4, false, false, 0, false)) AS t(n, name, impl, one_open, rush, ahead, planned) ORDER BY n LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'p99_burn_pct_per_min', 'reserve_margin_pct', 'call_plan_ahead_h', 'call_plan_ahead_spare_posts', 'call_plan_delay_min', 'comms_stale_ticks', 'timer_backstop_min', 'no_car_works_with_an_open_fault');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, c.impl, '0886 self-test'), ('run', v_run, 'p99_burn_pct_per_min', 0.11, '0886 self-test'),
        ('run', v_run, 'reserve_margin_pct', CASE WHEN c.ahead > 0 THEN 0 ELSE 25 END, '0886 self-test'), ('run', v_run, 'call_plan_ahead_h', c.ahead, '0886 self-test'), ('run', v_run, 'call_plan_ahead_spare_posts', 29, '0886 self-test'), ('run', v_run, 'call_plan_delay_min', 0, '0886 self-test'),
        -- a message that was lost at the demo's end, a trip that has lasted for hours or a fault on a car's card calls none of these cars
        ('run', v_run, 'comms_stale_ticks', 1000000, '0886 self-test'), ('run', v_run, 'timer_backstop_min', 1000000, '0886 self-test'), ('run', v_run, 'no_car_works_with_an_open_fault', 0, '0886 self-test');
      -- each car keeps 5% as its own reserve, has no fault, no report and clean sensors, and nobody waits in the depot or drives home
      UPDATE public.vehicles SET min_soc_threshold = 5 WHERE home_depot_id = v_depot AND category = 'autonomous';
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_dispatches SET status = 'completed' WHERE sim_run_id = v_run AND status = 'returning';
      -- a demo that was ended left every car offline and its open trips aborted: the cars of those trips are out again here
      UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE sim_run_id = v_run AND status = 'aborted' AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run AND d.status IN ('active', 'returning'));
      UPDATE public.vehicles x SET current_state = 'deployed' WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text = 'offline'
         AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = x.id AND d.sim_run_id = v_run AND d.status = 'active');
      WITH car AS (SELECT x.id, row_number() OVER (ORDER BY (x.id = v_guest) DESC, x.id) AS n FROM public.vehicles x WHERE x.home_depot_id = v_depot AND x.category = 'autonomous' AND x.current_state::text = 'offline'),
           post AS (SELECT s.id, row_number() OVER (ORDER BY (s.id = v_post) DESC, s.stall_code) AS n FROM public.stalls s JOIN public.ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id AND h.station_state <> 'Faulted'
                     WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' AND s.current_vehicle_id IS NULL)
      UPDATE public.vehicles x SET current_state = 'charging_dcfc', current_stall_id = post.id FROM car JOIN post USING (n) WHERE x.id = car.id;
      -- each post that works is taken for an hour or longer: its car is nearly empty. A post with no car is out of order
      UPDATE public.vehicles SET current_soc = 2 WHERE id IN (SELECT s.current_vehicle_id FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' AND s.current_vehicle_id IS NOT NULL);
      UPDATE public.ottoq_ocpp_chargers h SET station_state = 'Faulted' FROM public.stalls s WHERE s.ocpp_charger_id = h.charger_id AND s.depot_id = v_depot AND s.current_vehicle_id IS NULL;
      IF c.one_open THEN
        UPDATE public.vehicles SET current_soc = 100 WHERE id = v_guest;
        UPDATE public.ocpp_sessions SET status = 'completed' WHERE stall_id = v_post AND status = 'active';
      END IF;
      -- the cars out left a minute ago: no measured burn yet, the dial's holds
      UPDATE public.ottoq_vehicle_dispatches SET dispatched_at = v_clock - interval '1 minute', energy_consumed_kwh = 0,
             soc_at_dispatch_pct = CASE WHEN c.rush THEN CASE WHEN vehicle_id = ANY (v_rush) THEN 18 ELSE 90 END WHEN vehicle_id = v_low THEN 8 WHEN vehicle_id = v_mid THEN 25
                                        WHEN vehicle_id = v_told AND NOT c.one_open THEN 8 ELSE 90 END WHERE sim_run_id = v_run AND status = 'active';
      INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, raised_at_sim_clock) VALUES (v_run, v_told, v_depot, 'interior', 'pending', '0886 self-test', 'interior_deep_clean', v_clock);
      IF c.planned THEN PERFORM public.ottoq_plan_calls_tick(v_run, v_clock, 1); END IF;
      SELECT jsonb_object_agg(x.who, COALESCE(e.return_trigger, 'stays out') || CASE WHEN e.evidence#>>'{appointment_plan,opens_in_min}' IS NOT NULL THEN ' by appointment' ELSE '' END) INTO v
        FROM public.ottoq_vehicle_dispatches d JOIN (VALUES ('at_8', v_low), ('at_25', v_mid), ('dirty', v_told)) AS x(who, car) ON x.car = d.vehicle_id
        CROSS JOIN LATERAL public.ottoq_evaluate_return_need(x.car, v_run, v_clock, 1, d.soc_at_dispatch_pct) e WHERE d.sim_run_id = v_run AND d.status = 'active' AND NOT c.rush;
      v := COALESCE(v, '{}'::jsonb);
      v := v || jsonb_build_object('plan_rows', (SELECT count(*) FROM public.ottoq_call_plans q WHERE q.sim_run_id = v_run), 'ahead_of_rush', (SELECT count(*) FROM public.ottoq_call_plan_calls q WHERE q.sim_run_id = v_run AND q.return_trigger = 'ahead_of_rush'),
        'planner_on', public.ottoq_call_planner_on(v_run));
      -- a car that the ladder would leave out and the plan calls: its evidence does not say that it stays out
      IF c.ahead > 0 THEN
        v := v || (SELECT jsonb_build_object('called_against_the_ladder', count(*) FILTER (WHERE NOT l.should_return), 'told_to_stay', count(*) FILTER (WHERE e.should_return AND e.evidence ? 'decision'))
                     FROM public.ottoq_call_plan_calls q CROSS JOIN LATERAL public.ottoq_evaluate_return_need(q.vehicle_id, v_run, v_clock, 1, q.soc::numeric) e
                     CROSS JOIN LATERAL public.ottoq_recall_naive_threshold_v1(q.vehicle_id, v_run, v_clock, 1, q.soc::numeric) l WHERE q.sim_run_id = v_run);
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'P0886', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0886' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'ladder' <> '{"at_8": "low_soc_reserve", "at_25": "low_soc_reserve", "dirty": "low_soc_reserve", "plan_rows": 0, "ahead_of_rush": 0, "planner_on": false}'::jsonb
     OR v_res->'every_post_taken' <> '{"at_8": "stays out", "at_25": "stays out", "dirty": "rider_flag_cleaning", "plan_rows": 1, "ahead_of_rush": 0, "planner_on": true}'::jsonb
     OR v_res->'one_post_open' <> '{"at_8": "low_soc_reserve by appointment", "at_25": "stays out", "dirty": "rider_flag_cleaning", "plan_rows": 1, "ahead_of_rush": 0, "planner_on": true}'::jsonb
     OR v_res->'no_plan_made' <> '{"at_8": "low_soc_reserve", "at_25": "low_soc_reserve", "dirty": "low_soc_reserve", "plan_rows": 0, "ahead_of_rush": 0, "planner_on": true}'::jsonb
     OR v_res#>>'{rush_not_looked_at,ahead_of_rush}' IS DISTINCT FROM '0' OR COALESCE((v_res#>>'{rush_seen_ahead,ahead_of_rush}')::integer, 0) < 1
     OR COALESCE((v_res#>>'{rush_seen_ahead,called_against_the_ladder}')::integer, 0) < 1 OR v_res#>>'{rush_seen_ahead,told_to_stay}' IS DISTINCT FROM '0' THEN
    RAISE EXCEPTION '0886 V3: %', v_res;
  END IF;
  -- the retired number 3 cannot be chosen
  BEGIN
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, 3, '0886 self-test');
    RAISE EXCEPTION '0886 V3: number 3 was taken';
  EXCEPTION WHEN check_violation THEN v_res := v_res || '{"number_3": "refused"}';
  END;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key LIKE 'call_plan_%' OR (param_key = k AND scope_id = v_run)) OR EXISTS (SELECT 1 FROM public.ottoq_call_plans) OR EXISTS (SELECT 1 FROM public.ottoq_call_line_waits) THEN
    RAISE EXCEPTION '0886 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0886_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0886_a_car_comes_home_by_appointment', false, false,
  '0886: a fourth way to decide a call home, appointment_v1, parked in ottoq_recall_implementations. recall_implementation_id stays 1, so nothing changes and no certification is needed. Who chooses number 4 certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0886_selftest LIMIT 1), 'no result'), now());
COMMIT;

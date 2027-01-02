-- migration-version: 20270102055445
-- migration-name:    0894_the_charge_line_is_first_come_first_served
--
-- 0894  **The line for a charger is first come, first served. A PROPOSAL: it changes the order that rule 14 names, so
--       only Chase can turn it on. Behind a switch, which is off.**
--
-- WHY. The kernel orders its line by a ratio (0642): the minutes a car has waited and the minutes its charge takes, over
--   the minutes its charge takes. So a car with a short charge goes ahead of a car with a long one that came earlier. On
--   a plain evening of today's engine (run 5d7ae604-358b-4531-804d-4a005b0c324c, 116 cars, lab copy) 35 cars stood in the
--   line at 10 PM. The car that had waited longest, 65 minutes, stood 15th, and 29 of the 35 had a later car ahead of
--   them.
--
-- No owner is named in that order, and rule 14 calls it the neutral one. But the length of a charge belongs to the car
--   model, and at this depot a model belongs to one owner. The lab counted it on three played days: the cars of the owner
--   with the large batteries waited 5.0, 7.4 and 5.1 minutes on average, those of the owner with the small ones 3.2, 5.0
--   and 3.7, and a later car went ahead of a waiting car of the first owner 80, 97 and 64 times
--   (lab/research/p4_max_throughput/p4_fair.sql, header). Rule 14 also says that no owner's car waits for another owner's
--   because of our ordering. The two sentences pull in different directions here, so this is Chase's decision.
--
-- THE PRICE. Serving the shortest charge first keeps the sum of all waits lower. In the lab's quick model (24 days each)
--   the same fleets met the 30-minute mark in either order, and the longest wait was shorter with this one.
--
-- §1 WHAT THIS DOES, with the switch charge_line_first_come at 1.
--   (a) In public.ottoq_charge_order_keys the key after immediate dispatch and the 90-minute floor is the minutes a car
--       has waited, and not the ratio.
--   (b) The wait starts when the car stood parked at its calling line with no rider, in the city or here
--       (public.ottoq_street_waits, from the rows that the plan of calls keeps, 0886). A car that waited in the street
--       does not wait again at the gate. Who has no rider is the word of public.ottoq_car_on_the_road (0886), and today
--       it says 'has riders' for every car. So until an operator's feed or the twin fills it, the minutes in the city are
--       0 and the wait starts at the depot, as today; the same without the plan of calls.
--   (c) A car that waits for a post only for its cabin clean takes its turn by the same clock
--       (public.ottoq_cabin_post_stops).
--   (d) The check of the agent's orders plays its futures in the same order (public.ottoq_charge_line_state,
--       public.ottoq_charge_line_schedule), and the agent's board says so ('by': 'first_come').
--
-- What stays: immediate dispatch first, the floor, and 0781's exchange of places among one owner's own cars.
--
-- RULE 9: every car gets its full charge. RULE 14: see above.
--
-- §2 OFF. With the switch at 0 the ratio is the key as before, the street waits are not read, and the state and the board
--   are the ones from before, byte for byte.
--
-- §3 WHAT TO KNOW BEFORE IT GOES ON. It acts only where charge_order_minutes is 1, as at the twin depot. The agent's
--   instructions still ask for the shortest charge first (edge-functions/_shared/agent_charge_order.ts, point 3), so a
--   depot that lets the agent order its line needs new instructions with it. A caller without a login gets an error from
--   public.ottoq_charge_order_keys with the switch on, because it may not read the street waits.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the five bodies are those the files
--   before left, and the new function does not exist. P2 once. V2 each old text stands once, and each function is stored
--   as edited. V1 each function without its edits is the one from before. V3 on a finished run, rolled back, with two
--   cars alone in the line: one came 30 minutes ago with a long charge, one 20 minutes ago with a charge of less than
--   half that. At 0 the short charge is first, in the line and in the check's plan. At 1 it is the car that came first.
--   When the other car stood 15 minutes in the street before it came home, it is first at 1, and nothing changes at 0.
--   Not tested here: the cabin clean's turn (c), which the lab's days have played. It stages the cars it needs itself, so
--   it also runs after a demo that was ended, which leaves every car offline, every open trip aborted and every stall
--   empty.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0894_pre'; DROP FUNCTION
--   public.ottoq_street_waits(uuid,uuid); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('charge_line_first_come'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('charge_line_first_come'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0894_%'.
--
-- APPLIED 2027-01-02 at 05:54:45 UTC (11:54 PM CT on 2027-01-01), ledger 20270102055445, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 1fa61f45653a8724c36db3cd684931ae618425765f5306a3a3af3d3ee4ea9fef,
--   24256 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0894 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0894 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regclass('public.ottoq_call_line_waits') IS NULL THEN RAISE EXCEPTION '0894 P1: public.ottoq_call_line_waits does not exist: apply 0886 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_charge_order_keys(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM '65c8d53541e177fc46c11cbd609927dd' THEN
    RAISE EXCEPTION '0894 P1: public.ottoq_charge_order_keys(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)'))
     IS DISTINCT FROM 'd21146c19b0e9bb1bec281c5a7181f72' THEN
    RAISE EXCEPTION '0894 P1: public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_charge_line_state(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'a75fa6179b535fd36dee5f8bef1d52b8' THEN
    RAISE EXCEPTION '0894 P1: public.ottoq_charge_line_state(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean)'))
     IS DISTINCT FROM 'f692be80c245bdf35094ae6db5eb0d68' THEN
    RAISE EXCEPTION '0894 P1: public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'fabe3829c0f503c7eca37f400733fac0' THEN
    RAISE EXCEPTION '0894 P1: public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_street_waits(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0894 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0894_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('charge_line_first_come')) THEN
    RAISE EXCEPTION '0894 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0894_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_charge_order_keys(uuid,uuid,timestamptz)',
                    'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)',
                    'public.ottoq_charge_line_state(uuid,uuid,timestamptz)',
                    'public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean)',
                    'public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('charge_line_first_come', '0894, a proposal: at 1 the line for a charger is first come, first served, after immediate dispatch and the floor. The wait starts at the depot, and earlier for a car that stood parked at its calling line, once ottoq_car_on_the_road (0886) knows which cars have no rider. At 0 the line is ordered by wait against minutes of charge, as before (0642). It changes the order that rule 14 names, so the owner of the depot''s rules decides. Acts only where charge_order_minutes is 1.', 0, 0, 1, 'ottoq_charge_order_keys, ottoq_cabin_post_stops, ottoq_charge_line_state, ottoq_agent_charge_queue_board', false);

-- ── the minutes each car stood parked at its calling line, without a rider, before it came home on its newest trip ──
CREATE FUNCTION public.ottoq_street_waits(p_sim_run_id uuid, p_depot_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  SELECT COALESCE(jsonb_object_agg(v.id::text, l.parked_min::numeric), '{}'::jsonb)
    FROM public.vehicles v
    CROSS JOIN LATERAL (SELECT d.dispatch_id FROM public.ottoq_vehicle_dispatches d
                         WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id ORDER BY d.dispatched_at DESC LIMIT 1) t
    JOIN public.ottoq_call_line_waits l ON l.dispatch_id = t.dispatch_id
   WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous' AND l.parked_min > 0
$function$;
COMMENT ON FUNCTION public.ottoq_street_waits(uuid, uuid) IS
  '0894: {car: minutes} for the depot''s cars that stood parked at their calling line without a rider before they came home (ottoq_call_line_waits, 0886). Read only while charge_line_first_come is 1.';
REVOKE ALL ON FUNCTION public.ottoq_street_waits(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_street_waits(uuid, uuid) TO authenticated, service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0894_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0894_patch VALUES
(1, 'public.ottoq_charge_order_keys(uuid,uuid,timestamptz)',
$o$  v_xm numeric := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_margin_min', 30), 30), 0);
BEGIN
$o$,
$n$  v_xm numeric := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_margin_min', 30), 30), 0);
  v_fcfs boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_line_first_come', 0), 0) >= 1;       -- 0894: first come, first served
  v_street jsonb := '{}'::jsonb;
BEGIN
  IF v_fcfs THEN v_street := public.ottoq_street_waits(p_sim_run_id, p_depot_id); END IF;
$n$),
(2, 'public.ottoq_charge_order_keys(uuid,uuid,timestamptz)',
$o$CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END,
$o$,
$n$CASE WHEN v_mon AND m.minutes IS NOT NULL THEN CASE WHEN v_fcfs THEN w.wait_min + COALESCE((v_street ->> v.id::text)::numeric, 0) ELSE (w.wait_min + m.minutes) / m.minutes END END,
$n$),
(3, 'public.ottoq_charge_order_keys(uuid,uuid,timestamptz)',
$o$CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END AS minutes_key,$o$,
$n$CASE WHEN v_mon AND m.minutes IS NOT NULL THEN CASE WHEN v_fcfs THEN w.wait_min + COALESCE((v_street ->> v.id::text)::numeric, 0) ELSE (w.wait_min + m.minutes) / m.minutes END END AS minutes_key,$n$),
(4, 'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)',
$o$  v_due_clean boolean := false; v_in_line boolean := false; v_head_key numeric; v_head_first boolean;   -- 0822
$o$,
$n$  v_due_clean boolean := false; v_in_line boolean := false; v_head_key numeric; v_head_first boolean;   -- 0822
  v_fcfs boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_line_first_come', 0), 0) >= 1;   -- 0894: first come, first served
$n$),
(5, 'public.ottoq_cabin_post_stops(uuid,uuid,timestamptz,bigint,uuid,boolean)',
$o$(q.wait_min + v_cycle) / v_cycle >= v_head_key$o$,
$n$CASE WHEN v_fcfs THEN q.wait_min ELSE (q.wait_min + v_cycle) / v_cycle END >= v_head_key$n$),
(6, 'public.ottoq_charge_line_state(uuid,uuid,timestamptz)',
$o$  -- 0784 (G504): with agent_charge_order_owner_guard at 1 the check judges each owner on its own cars: the state says so,
$o$,
$n$  -- 0894: first come, first served, and the minutes each car stood in the street before it came
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_line_first_come', 0), 0) >= 1 THEN
    v_state := v_state || jsonb_build_object('first_come', true, 'street', public.ottoq_street_waits(p_sim_run_id, p_depot_id));
  END IF;
  -- 0784 (G504): with agent_charge_order_owner_guard at 1 the check judges each owner on its own cars: the state says so,
$n$),
(7, 'public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean)',
$o$  v_omon boolean := COALESCE((p_state ->> 'order_minutes')::boolean, false);
$o$,
$n$  v_omon boolean := COALESCE((p_state ->> 'order_minutes')::boolean, false);
  v_fcfs boolean := COALESCE((p_state ->> 'first_come')::boolean, false);   -- 0894: first come, first served
  v_street jsonb := COALESCE(p_state -> 'street', '{}'::jsonb);
$n$),
(8, 'public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean)',
$o$CASE WHEN v_omon THEN (x.w + x.om) / x.om END DESC NULLS LAST,$o$,
$n$CASE WHEN v_omon THEN CASE WHEN v_fcfs THEN x.w + COALESCE((v_street ->> c_id[x.i])::float8, 0) ELSE (x.w + x.om) / x.om END END DESC NULLS LAST,$n$),
(9, 'public.ottoq_charge_line_schedule(jsonb,jsonb,integer,text,boolean)',
$o$CASE WHEN v_omon THEN (u.w + u.om) / u.om END DESC NULLS LAST,$o$,
$n$CASE WHEN v_omon THEN CASE WHEN v_fcfs THEN u.w + COALESCE((v_street ->> c_id[u.i])::float8, 0) ELSE (u.w + u.om) / u.om END END DESC NULLS LAST,$n$),
(10, 'public.ottoq_agent_charge_queue_board(uuid,uuid,timestamptz)',
$o$                 THEN 'charge_minutes' ELSE 'points' END)
$o$,
$n$                 THEN CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_line_first_come', 0), 0) >= 1 THEN 'first_come' ELSE 'charge_minutes' END ELSE 'points' END)      -- 0894
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0894_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0894 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0894 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0894_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0894_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0894_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0894 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0894_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  k constant text := 'charge_line_first_come'; v_run uuid; v_depot uuid; v_clock timestamptz; v_long uuid; v_short uuid; v_trip uuid; v_on integer; v_street integer; v_who text; v_plan text; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0894_selftest VALUES ('{"ran": false, "why": "no finished run with a visit in it"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    FOR v_street IN 0..1 LOOP
      BEGIN
        DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'charge_order_minutes', 'charge_wait_floor_min', 'agent_charge_order_faults');
        INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0894 self-test'), ('run', v_run, 'charge_order_minutes', 1, '0894 self-test'),
          ('run', v_run, 'charge_wait_floor_min', 90, '0894 self-test'), ('run', v_run, 'agent_charge_order_faults', 0, '0894 self-test');
        UPDATE public.ottoq_visit_needs SET urgency = 'standard' WHERE sim_run_id = v_run AND urgency = 'immediate_dispatch' AND status IN ('open', 'in_progress');
        -- a demo that was ended has no parked car: twenty of its cars that made a trip and a visit are parked again
        IF NOT EXISTS (SELECT 1 FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.current_state::text = 'staged_awaiting_service') THEN
          UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id IN (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.current_state::text = 'offline'
             AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = y.id AND d.sim_run_id = v_run) AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.vehicle_id = y.id AND n.sim_run_id = v_run) ORDER BY y.id LIMIT 20);
        END IF;
        -- a car with an empty battery and one that needs little, alone in the line; both can use a fast charger and both charges can be timed
        IF v_long IS NULL THEN
          UPDATE public.vehicles SET current_soc = 10 WHERE id IN (SELECT y.id FROM public.vehicles y WHERE y.home_depot_id = v_depot AND y.category = 'autonomous' AND y.current_state::text = 'staged_awaiting_service');
          SELECT o.vehicle_id INTO v_long FROM public.ottoq_charge_queue_kernel_order(v_run, v_depot, v_clock) o JOIN public.ottoq_charge_order_minutes(v_run, v_depot, v_clock) m ON m.vehicle_id = o.vehicle_id AND m.dok
           WHERE NOT COALESCE(o.holds_charger, false) AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = o.vehicle_id AND d.sim_run_id = v_run) ORDER BY m.minutes DESC, o.vehicle_id LIMIT 1;
          SELECT o.vehicle_id INTO v_short FROM public.ottoq_charge_queue_kernel_order(v_run, v_depot, v_clock) o JOIN public.ottoq_charge_order_minutes(v_run, v_depot, v_clock) m ON m.vehicle_id = o.vehicle_id AND m.dok
           WHERE o.vehicle_id <> v_long AND NOT COALESCE(o.holds_charger, false) AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = o.vehicle_id AND d.sim_run_id = v_run) ORDER BY m.minutes, o.vehicle_id LIMIT 1;
          IF v_long IS NULL OR v_short IS NULL THEN RAISE EXCEPTION USING ERRCODE = 'P0894', MESSAGE = 'no pair'; END IF;
        END IF;
        UPDATE public.vehicles SET current_soc = CASE id WHEN v_long THEN 10 WHEN v_short THEN 80 ELSE 100 END, config = COALESCE(config, '{}'::jsonb) - 'charge_wait'
         WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text IN ('arrived_at_gate', 'staged_awaiting_service');
        UPDATE public.vehicles SET last_state_change = v_clock - CASE id WHEN v_long THEN interval '30 minutes' ELSE interval '20 minutes' END WHERE id IN (v_long, v_short);
        UPDATE public.ottoq_stall_bookings b SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim) WHERE b.sim_run_id = v_run AND b.state = 'held';
        IF v_street = 1 THEN
          SELECT d.dispatch_id INTO v_trip FROM public.ottoq_vehicle_dispatches d WHERE d.vehicle_id = v_short AND d.sim_run_id = v_run ORDER BY d.dispatched_at DESC LIMIT 1;
          INSERT INTO public.ottoq_call_line_waits (dispatch_id, sim_run_id, vehicle_id, since, at_line_min, parked_min) VALUES (v_trip, v_run, v_short, v_clock - interval '1 hour', 15, 15)
            ON CONFLICT (dispatch_id) DO UPDATE SET at_line_min = 15, parked_min = 15;
        END IF;
        SELECT CASE o.vehicle_id WHEN v_long THEN 'came first' WHEN v_short THEN 'short charge' ELSE 'another car' END INTO v_who FROM public.ottoq_charge_queue_kernel_order(v_run, v_depot, v_clock) o ORDER BY o.kernel_pos LIMIT 1;
        -- the check's plan with no order from the agent: who gets the first charger that comes free, among these two
        SELECT CASE split_part(f.x, '@', 1) WHEN v_long::text THEN 'came first' WHEN v_short::text THEN 'short charge' ELSE 'another car' END INTO v_plan
          FROM jsonb_array_elements(public.ottoq_charge_line_schedule(public.ottoq_charge_line_state(v_run, v_depot, v_clock), NULL, 0, 'v3', true) -> 'seats') s
          CROSS JOIN LATERAL (SELECT s ->> 'id' AS x) f WHERE f.x IN (v_long::text, v_short::text) AND s ->> 's0' IS NOT NULL ORDER BY (s ->> 's0')::numeric LIMIT 1;
        v := jsonb_build_object('line', v_who, 'plan', v_plan, 'board', public.ottoq_agent_charge_queue_board(v_run, v_depot, v_clock) #>> '{kernel_order,by}');
        RAISE EXCEPTION USING ERRCODE = 'P0894', MESSAGE = v::text;
      EXCEPTION WHEN SQLSTATE 'P0894' THEN
        IF SQLERRM = 'no pair' THEN INSERT INTO _0894_selftest VALUES ('{"ran": false, "why": "the newest finished run has not two parked cars whose charges can be timed"}'); RETURN; END IF;
        v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END || CASE v_street WHEN 1 THEN ', it stood 15 minutes in the street' ELSE '' END, SQLERRM::jsonb);
      END;
    END LOOP;
  END LOOP;
  IF v_res <> '{"off": {"line": "short charge", "plan": "short charge", "board": "charge_minutes"}, "off, it stood 15 minutes in the street": {"line": "short charge", "plan": "short charge", "board": "charge_minutes"},
                "on": {"line": "came first", "plan": "came first", "board": "first_come"}, "on, it stood 15 minutes in the street": {"line": "short charge", "plan": "short charge", "board": "first_come"}}'::jsonb THEN
    RAISE EXCEPTION '0894 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) OR EXISTS (SELECT 1 FROM public.ottoq_call_line_waits w WHERE w.sim_run_id = v_run AND w.at_line_min = 15 AND w.parked_min = 15) THEN RAISE EXCEPTION '0894 V3: the self-test left something behind'; END IF;
  INSERT INTO _0894_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0894_the_charge_line_is_first_come_first_served', false, false,
  '0894, a proposal: the line for a charger is first come, first served, behind the switch charge_line_first_come, which is 0, so nothing changes and no certification is needed. It changes the order that rule 14 names; Chase decides. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0894_selftest LIMIT 1), 'no result'), now());
COMMIT;

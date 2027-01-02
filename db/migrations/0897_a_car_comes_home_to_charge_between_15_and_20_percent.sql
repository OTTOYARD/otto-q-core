-- migration-version: 20270102055533
-- migration-name:    0897_a_car_comes_home_to_charge_between_15_and_20_percent
--
-- 0897  **The return percentage: a car comes home for a charge between 15 and 20% battery, or at the percentage that its
--       owner names. Behind a switch, which is off.**
--
-- WHY. Chase, 2026-12-31: "Recalling between 15 to 20%. Battery is fine with me. Although, ultimately it will be up to
--   the vehicle owner when they want their vehicle to return and it can theoretically return anytime for error, messages,
--   or dirt or other fault associated with the vehicle itself. But for now we can have that as a standing rule for a
--   return percentage." (CLAUDE.md rule 9.)
--
-- Today the ladder (public.ottoq_recall_naive_threshold_v1, rung 3) calls a car at its own reserve plus
--   reserve_margin_pct. That is 45% for 100 of the twin's cars and 40% for 16, and in a demo run, whose scenario sets the
--   margin to 30, 50 and 45%. In the newest finished demo (run 50ff39ea-1851-487d-a9a3-cac9cb7912a2, 8 AM to 5:03 PM)
--   that rung called 272 times, at 49.2% on average and never under 44.7%. In the night waves it calls every car that has
--   less battery than it needs to leave, whatever that battery is.
--
-- §1 WHAT THIS DOES, with return_latest_pct above 0. The standing rule is return_latest_pct 15 and return_earliest_pct
--   20.
--   (a) One place that says when a car comes home to charge: public.ottoq_return_windows. latest_pct: at this battery the
--       car is called at once. earliest_pct: from this battery down OTTO-Q may pick the minute. The owner's own words
--       come first. They have two new columns in the owner's contract, public.ottoq_fleet_operator_slas, both empty for
--       every owner today. return_battery_pct (5 to 70) is latest_pct for all cars of that owner, under the standing rule
--       or over it. return_early_battery_pct (up to 75) is earliest_pct. An owner who names only the first gets its cars
--       home at exactly that battery and never earlier for a charge. No car is called later than its reserve and its
--       drive home allow (rung 0): with a reserve of 10% an owner's 10% is about 10.5% for a car next door and about 15%
--       for one 24 minutes away.
--   (b) The ladder. Rung 3 asks that place instead of adding the margin to the reserve. At its latest battery a car is
--       called, whatever the chargers do. Between the two it is called when a charger stands open for it: the charger
--       works, is empty, and is not needed by a car that drives home, stands at the gate, or waits or is being serviced
--       in the depot with a charge to do (public.ottoq_chargers_to_spare), nor by a car on the road that is nearer to its
--       own latest battery. The twin asks its cars one after the other and each sees the cars called before it, so one
--       open charger brings one car home and not twenty. In the night waves a low battery alone calls nobody any more: a
--       car with a service that is due still comes. All other rungs stay as they are. A fault, a report of a dirty car,
--       sensors that are due, lost contact and a battery at its reserve call the car at any percentage.
--   (c) The planner (0886), when number 4 is chosen. A car at its latest battery is called at once and not for the next
--       opening, also in a minute without a plan: a run's first five minutes, or no charger that works. The look-ahead
--       sizes each charge from that battery. A car that a rush for the posts would catch is called from its own earliest
--       battery down, in place of call_plan_ahead_max_pct.
--   (d) What else names that battery: the forecasts of the charging line (public.ottoq_recall_threshold_soc, which had no
--       answer for the planner) and the two pages about a real car (public.ottoq_hw_vehicle_status and
--       public.ottoq_hw_set_return_threshold, effective_recall_pct). They name the latest battery, not the early one.
--
-- RULE 9: no target is lowered and no charge ends early. A car that comes home charges to its owner's target as before.
--   RULE 13: no limit on cars. RULE 14: one open charger calls the car that is nearest to its own latest battery, whoever
--   owns it. The depot's charging line ranks the cars that are there as it did before.
--
-- §2 WHAT IT IS WORTH (simulation only, lab/research/p4_max_throughput, quick model, 30 posts, no charge or service later
--   than 30 minutes on 95 of 100 days of each weekday; sweeps/limit.json, sweeps/simple.json). In mild weather 375 cars
--   hold with the planner and 400 do not. With the ladder, which calls a car early only while a charger stands open for
--   it, 250 hold and 275 do not. With the ladder and every car called at 15% and never earlier (return_earliest_pct 0)
--   200 hold and 225 do not. In January 125 cars hold with either and 150 with neither. The lab keeps 5% for the way
--   home. With the reserve that this rule needs in the engine, 10% plus 0.20 points for each minute of the drive (§3 i),
--   the same sizes hold.
--
-- §3 WHAT TO KNOW BEFORE IT IS SWITCHED ON.
--   (i) The twin's cars keep a reserve of their own, 20% (100 cars) and 15% (16 cars). With it the rule does not govern:
--       rung 0 calls such a car at its reserve plus what the drive home uses, as critical_reserve. The rule needs a
--       reserve of 10%, set for each car through public.ottoq_hw_set_return_threshold(car, 10, name), which keeps the old
--       value in an event. In the lab 99 of 100 cars that are called at 15% reach the gate with more than 10%.
--   (ii) A car may still be called above 20% for a charge alone, so that it reaches the gate with its reserve. Rung 0
--       does that for a car that is far out or uses a lot. In the demo named above the drive home and one tick used 1.7
--       points on average, and 25.8 for one car. In hard cold the planner's own line lies up to 3.5 points above what the
--       reserve and the drive ask for (call_plan_soc_pct less call_plan_floor_pct). In the lab 19 of 100 of the planner's
--       calls for a charge alone come above 20% in January, 1 of 1,000 in July and none in mild weather. We tried to hold
--       that line at 20%: in the same 48 January weeks 23 cars ran flat in place of 9, and 125 cars no longer hold on
--       Fridays. So it stays (proposed).
--   (iii) A real car is asked with 30 minutes ahead (ottoq.ottoq_decide_return_on_signal), a car of the twin with one
--     tick. So its reserve calls a real car up to 6 points earlier. No real car is connected today. When a partner
--     connects, those 30 minutes have to become the pace of its cars' signals. They are not changed here, because lost
--     contact is measured with the same number.
--   (iv) overnight_recall_enabled goes to 0 with this rule. Otherwise the twin's dispatcher goes on to call cars home in
--       the evening because riders need fewer (surplus_to_demand), whatever their battery is: 37 to 51 cars between 10 PM
--       and midnight on three lab days of today's engine.
--   (v) The start of a run sends 3 in 10 of its cars home whatever their battery is (twin.ottoq_sim_prime_deployment,
--       prime_inbound_fraction 0.30: 63 to 98% in the demo named above). They are a picture of a depot in the middle of
--       its day, not a decision.
--   (vi) With the planner the lab's values for this rule are call_plan_ahead_h 24, call_plan_ahead_slack_min 240,
--       call_plan_ahead_spare_posts 0 and call_plan_sensor_from 0.25, which needs recall_sensor_due_at_once (0885) and
--       sensor_clean_every_visit (0884). Without that early sensor clean 275 cars hold and 300 do not. Five points of
--       battery last 40 minutes to 2 hours in the lab's mild weather, by the size of the battery, and 14 to 27 minutes in
--       the live twin's January, where a car that is out drives all the time. So the look-ahead may use all of them.
--   (vii) Two old doors now show the owner's percentage, as they show the contract's reserve today: the page about a real
--     car to anyone who can open it, and public.ottoq_recall_threshold_soc to every signed-in user.
--   (viii) The contracts are locked for readers too from the first statement to the COMMIT, about 20 seconds with the
--     self-tests. Apply it in a quiet minute and start no run meanwhile.
--
-- §4 WHAT IT DOES NOT DO. A car at 15% does not work on until its charger is about to open. In the lab that is worth
--   about 50 more cars with the planner, and about 2 calls in 100 would then come under 14.5%: a question for Chase. No
--   owner can set the percentages in the app or through an agent yet (0605 has the charge limit, services and holds).
--   Until then they are set in the contract, for all cars of that owner.
--
-- §5 OFF. With return_latest_pct at 0 public.ottoq_return_windows gives no row, and every reader then uses what it used
--   before.
--
-- §6 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the bodies are the ones the files before
--   left, and 0886 is there. P2 once. V2 each old text stands once, and each function is stored as edited. V1 each
--   function without its edits is the one from before. V3 on a finished run, rolled back, with every dial that the ladder
--   and the planner read set by the test, one car out and a reserve of 5%. Switch off: it is called at 30% (its reserve
--   plus a margin of 25) and at 50% in the night. Switch on, no charger open: it stays out at 16% and by night at 50%,
--   and is called at 15%. With one charger open it is called early at 20% and not at 21%; not when another car drives
--   home to that charger, not when the charger is broken, and not before a car on the road at 18%, but at 16% it goes
--   first. With one charger open an owner who says 30% gets the car at 30% and not at 31%, one who says 10% gets it at
--   10% and not at 11%, one who says 10 and 30% gets it early from 30% down and at once at 10%, and one who says 30 twice
--   gets it at 30%. A car with a reserve of 20% is called at 20%, for its reserve. A report of a dirty car calls it at
--   60%. The forecast and the page about a real car name the same battery. And with number 4: a car at 15% is called at
--   once with every post taken for long, one at 16% is not, and before a rush the plan calls cars at 18% and none at 22%.
--   With no post that works, and in a run's third minute with a charger that stands open, there is no plan: the car at
--   15% is called and the one at 16% is not. With the switch off number 4 holds both, as before.
--
-- §7 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: with return_latest_pct at 0 every new branch is
--   the old one. Who sets the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0898 must be undone before this one, in that order (those of them that are applied).
--   They change the same functions or use what this file makes, and a snapshot holds a whole function: put back too early
--   it takes their changes out without a word, and their own rollback then brings this file's half back. Then EXECUTE
--   each `definition` in ottoq_schema_snapshots WHERE label = '0897_pre'; ALTER TABLE public.ottoq_fleet_operator_slas
--   DROP COLUMN return_battery_pct, DROP COLUMN return_early_battery_pct (after the definitions and before the two
--   functions); DROP FUNCTION public.ottoq_return_windows(uuid,uuid,timestamptz,uuid),
--   public.ottoq_chargers_to_spare(uuid,uuid); DELETE FROM public.ottoq_policy_params WHERE param_key IN
--   ('return_latest_pct', 'return_earliest_pct'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('return_latest_pct', 'return_earliest_pct'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0897_%'.
--
-- APPLIED 2027-01-02 at 05:55:33 UTC (11:55 PM CT on 2027-01-01), ledger 20270102055533, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 cc3b04b7901ec81deb01fcd828b33e4c12678fabf3a6bd0f8c5a84066e600809,
--   59893 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Its second part, the planner's (number 4, parked), was not tried: that run had fewer than 14 cars out near the depot.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0897 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0897 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_plan_calls(uuid,timestamptz,numeric)') IS NULL THEN RAISE EXCEPTION '0897 P1: public.ottoq_plan_calls(uuid,timestamptz,numeric) does not exist: apply 0886 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM '979a986ac13c69ed4eb9f14f911db742' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer)'))
     IS DISTINCT FROM 'a8bc4e17aa2184be4a9ac24068774cbb' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_plan_calls(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM 'd25f070ec14e7d0c66ec981d3cf3d479' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_plan_calls(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM 'eb0b3d393a52648114a9ffec9643a1c9' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_threshold_soc(uuid,uuid,timestamptz)'))
     IS DISTINCT FROM 'f12e2ae06c1baa27b51811e78c96a5cc' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_recall_threshold_soc(uuid,uuid,timestamptz) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_hw_vehicle_status(uuid)'))
     IS DISTINCT FROM 'ca8a62675a659222b4d76c98de9b820d' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_hw_vehicle_status(uuid) is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_hw_set_return_threshold(uuid,integer,text)'))
     IS DISTINCT FROM 'c31cd6eb63346db184556ae64a36f129' THEN
    RAISE EXCEPTION '0897 P1: public.ottoq_hw_set_return_threshold(uuid,integer,text) is not the body this file was written against';
  END IF;
  IF to_regprocedure('public.ottoq_return_windows(uuid,uuid,timestamptz,uuid)') IS NOT NULL
     OR to_regprocedure('public.ottoq_chargers_to_spare(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0897 P1: something this file creates already exists';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0897_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('return_latest_pct', 'return_earliest_pct')) THEN
    RAISE EXCEPTION '0897 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0897_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
                    'public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer)',
                    'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
                    'public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric)',
                    'public.ottoq_recall_threshold_soc(uuid,uuid,timestamptz)',
                    'public.ottoq_hw_vehicle_status(uuid)',
                    'public.ottoq_hw_set_return_threshold(uuid,integer,text)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('return_latest_pct', '0897 (CLAUDE.md rule 9): the return percentage. A car is called home for a charge at this battery at the latest. The standing rule is 15 (Chase, 2026-12-31: recalling between 15 and 20% battery). That the call comes whatever the chargers do is how we read those words. The owner''s own percentage (ottoq_fleet_operator_slas.return_battery_pct) comes first, and no car is called later than at its own reserve. At 0 a car is called at its reserve plus reserve_margin_pct, as before.', 0, 0, 50, 'ottoq_return_windows: ottoq_recall_naive_threshold_v1, ottoq_plan_calls, ottoq_call_look_ahead, ottoq_recall_threshold_soc, ottoq_hw_vehicle_status, ottoq_hw_set_return_threshold', false),
  ('return_earliest_pct', '0897: from this battery down a car may come home for a charge early, while a charger stands open for it (the ladder) or before a rush (the planner). The standing rule is 20. At or under return_latest_pct no car is called early. An owner may name its own (return_early_battery_pct). Read only while return_latest_pct is above 0.', 0, 0, 60, 'ottoq_return_windows: ottoq_recall_naive_threshold_v1, ottoq_plan_calls', false);

-- ── the owner's own return percentage, in the owner's contract ──
ALTER TABLE public.ottoq_fleet_operator_slas ADD COLUMN return_battery_pct numeric, ADD COLUMN return_early_battery_pct numeric,
  ADD CONSTRAINT ottoq_fleet_operator_slas_return_battery_pct_check CHECK (CASE WHEN return_battery_pct IS NULL THEN return_early_battery_pct IS NULL
    ELSE return_battery_pct BETWEEN 5 AND 70 AND COALESCE(return_early_battery_pct, return_battery_pct) BETWEEN return_battery_pct AND 75 END);
COMMENT ON COLUMN public.ottoq_fleet_operator_slas.return_battery_pct IS
  '0897: the owner''s own return percentage. This owner''s cars are called home for a charge at this battery at the latest. NULL: the depot''s standing rule (return_latest_pct). 5 to 70, so that a car that charged to the lowest charge limit there is (80, 0605) does not come home again at once. Not the reserve that a car keeps for the drive (return_reserve_soc_pct), which still comes first. Read only while return_latest_pct is above 0.';
COMMENT ON COLUMN public.ottoq_fleet_operator_slas.return_early_battery_pct IS
  '0897: from this battery down this owner''s cars may be called early, while a charger stands open for them or before a rush. Up to 75. NULL or the same number as return_battery_pct: never early, the cars come home at return_battery_pct.';

-- ── when a car comes home to charge: the one answer. No row while the switch is off. Outside a run the row of the car's own depot counts, then the global one ──
CREATE FUNCTION public.ottoq_return_windows(p_sim_run_id uuid, p_depot_id uuid, p_as_of timestamptz, p_vehicle_id uuid DEFAULT NULL)
 RETURNS TABLE (vehicle_id uuid, latest_pct numeric, earliest_pct numeric, set_by text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
DECLARE v_depot uuid := p_depot_id; v_latest numeric; v_earliest numeric;
BEGIN
  IF p_sim_run_id IS NOT NULL THEN
    v_latest := public.ottoq_policy_get(p_sim_run_id, 'return_latest_pct', 0);
    IF v_latest <= 0 THEN RETURN; END IF;
    v_earliest := public.ottoq_policy_get(p_sim_run_id, 'return_earliest_pct', 0);
  ELSE
    IF v_depot IS NULL THEN SELECT v.home_depot_id INTO v_depot FROM public.vehicles v WHERE v.id = p_vehicle_id; END IF;
    v_latest := COALESCE((SELECT q.param_value FROM public.ottoq_policy_params q WHERE q.scope_type = 'depot' AND q.scope_id = v_depot AND q.param_key = 'return_latest_pct'), public.ottoq_policy_get(NULL, 'return_latest_pct', 0));
    IF v_latest <= 0 THEN RETURN; END IF;
    v_earliest := COALESCE((SELECT q.param_value FROM public.ottoq_policy_params q WHERE q.scope_type = 'depot' AND q.scope_id = v_depot AND q.param_key = 'return_earliest_pct'), public.ottoq_policy_get(NULL, 'return_earliest_pct', 0));
  END IF;
  RETURN QUERY
  SELECT v.id, GREATEST(b.says, b.reserve), GREATEST(COALESCE(c.early, c.own, GREATEST(v_latest, v_earliest)), b.reserve),
         CASE WHEN b.reserve > b.says THEN 'car reserve' WHEN c.own IS NOT NULL THEN 'owner' ELSE 'standing rule' END
    FROM public.vehicles v
    LEFT JOIN LATERAL (SELECT s.return_battery_pct AS own, s.return_early_battery_pct AS early FROM public.ottoq_fleet_operator_slas s
                        WHERE s.fleet_operator_id = v.fleet_operator_id AND s.status = 'active' AND s.effective_from <= p_as_of AND (s.effective_until IS NULL OR s.effective_until > p_as_of)
                        ORDER BY s.version DESC LIMIT 1) c ON true
    CROSS JOIN LATERAL (SELECT COALESCE(c.own, v_latest) AS says, public.ottoq_effective_reserve_soc(v.id, p_as_of) AS reserve) b
   WHERE CASE WHEN p_vehicle_id IS NOT NULL THEN v.id = p_vehicle_id ELSE v.home_depot_id = v_depot AND v.category::text = 'autonomous' END;
END $fn$;
COMMENT ON FUNCTION public.ottoq_return_windows(uuid,uuid,timestamptz,uuid) IS
  '0897: the battery at which a car comes home to charge. latest_pct: called at once. earliest_pct: from here down it may be called early. The owner''s own percentage, else the standing rule (return_latest_pct, return_earliest_pct), and never later than the car''s reserve. One car, or all cars of a depot. No row while return_latest_pct is 0.';

-- ── how many more cars could plug in at once: chargers that work and stand empty, less the cars that want one first. A charger that is kept for a car counts as empty, for that car is counted too ──
CREATE FUNCTION public.ottoq_chargers_to_spare(p_sim_run_id uuid, p_depot_id uuid) RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog', 'public' AS $fn$
  SELECT (SELECT count(*) FROM public.stalls s JOIN public.ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id AND h.station_state::text IN ('Available', 'Reserved')
           WHERE s.depot_id = p_depot_id AND s.stall_kind::text = 'charging' AND s.status::text = 'available' AND s.current_vehicle_id IS NULL)::integer
       - (SELECT count(*) FROM public.vehicles v LEFT JOIN public.stalls s ON s.id = v.current_stall_id
           WHERE v.home_depot_id = p_depot_id AND v.category::text = 'autonomous'
             AND (v.current_state::text IN ('en_route_to_depot', 'arrived_at_gate')
                  OR (v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'out_of_service', 'tow_requested') AND s.stall_kind::text IS DISTINCT FROM 'charging'
                      AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                                   WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
                                     AND a ->> 'svc' = 'charge' AND COALESCE(a ->> 'status', 'pending') NOT IN ('done', 'cancelled')))))::integer
$fn$;
COMMENT ON FUNCTION public.ottoq_chargers_to_spare(uuid,uuid) IS
  '0897: how many more cars could plug in at once when they come: chargers that work and stand empty, less the cars that drive home, stand at the gate, or wait or are being serviced in the depot with a charge to do. Can be negative.';
REVOKE ALL ON FUNCTION public.ottoq_return_windows(uuid,uuid,timestamptz,uuid), public.ottoq_chargers_to_spare(uuid,uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_return_windows(uuid,uuid,timestamptz,uuid), public.ottoq_chargers_to_spare(uuid,uuid) TO service_role;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0897_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0897_patch VALUES
(1, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_wash_waits boolean;   -- 0874
$o$,
$n$  v_wash_waits boolean;   -- 0874
  v_home RECORD; v_spare integer;   -- 0897
$n$),
(2, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_overnight_need := v_has_service_need OR v_soc < v_floor;
$o$,
$n$  -- 0897 (CLAUDE.md rule 9; Chase, 2026-12-31): the battery at which this car comes home to charge, its owner's or the standing rule's. No row while return_latest_pct is 0.
  -- With it a low battery alone calls nobody in the night waves
  SELECT w.latest_pct, w.earliest_pct, w.set_by INTO v_home FROM public.ottoq_return_windows(p_sim_run_id, v_depot, p_sim_clock_now, p_vehicle_id) w;
  v_overnight_need := v_has_service_need OR (v_home.latest_pct IS NULL AND v_soc < v_floor);
$n$),
(3, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$    'worst_dtc_rank', v_w.worst_open_dtc_rank, 'soil', v_w.soil_index, 'hour_local', v_hour);
$o$,
$n$    'worst_dtc_rank', v_w.worst_open_dtc_rank, 'soil', v_w.soil_index, 'hour_local', v_hour)
    || CASE WHEN v_home.latest_pct IS NULL THEN '{}'::jsonb   -- 0897
            ELSE jsonb_build_object('return_rule', jsonb_build_object('latest_pct', v_home.latest_pct, 'earliest_pct', v_home.earliest_pct, 'set_by', v_home.set_by)) END;
$n$),
(4, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  IF v_soc <= v_reserve + v_reserve_margin THEN
$o$,
$n$  -- 0897: at its latest battery the car is called at once, whatever the chargers do; from its earliest battery down while a charger stands open for it
  IF v_home.latest_pct IS NOT NULL THEN
    v_spare := CASE WHEN v_soc > v_home.latest_pct AND v_soc <= v_home.earliest_pct THEN public.ottoq_chargers_to_spare(p_sim_run_id, v_depot) ELSE 0 END;
    -- the cars out that are nearer to their own latest battery come first, whoever owns them. In whole points, as vehicles.current_soc has them
    IF v_spare >= 1 THEN
      v_spare := v_spare - (SELECT count(*) FROM public.ottoq_return_windows(p_sim_run_id, v_depot, p_sim_clock_now) o JOIN public.vehicles q ON q.id = o.vehicle_id
                             WHERE q.id <> p_vehicle_id AND q.current_soc <= o.earliest_pct AND (q.current_soc - o.latest_pct, q.id) < (round(v_soc) - v_home.latest_pct, p_vehicle_id)
                               AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches k WHERE k.vehicle_id = q.id AND k.sim_run_id = p_sim_run_id AND k.status = 'active'))::integer;
    END IF;
    IF v_soc <= v_home.latest_pct OR v_spare >= 1 THEN
      RETURN QUERY SELECT true,'low_soc_reserve','urgent',3::smallint,false,1::smallint,v_eta_min,
                          v_ev || CASE WHEN v_spare >= 1 THEN jsonb_build_object('called_early', true, 'chargers_to_spare', v_spare) ELSE '{}'::jsonb END; RETURN;
    END IF;
  ELSIF v_soc <= v_reserve + v_reserve_margin THEN
$n$),
(5, 'public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer)',
$o$                                      LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
$o$,
$n$                                      LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
                                      LEFT JOIN public.ottoq_return_windows(p_sim_run_id, p_depot_id, p_clock) h ON h.vehicle_id = v.id      -- 0897
$n$),
(6, 'public.ottoq_call_look_ahead(uuid,uuid,timestamptz,integer)',
$o$v_call_at + GREATEST(0, 1 + v_keep.kwh / c.kwh * 100.0 - v_keep.floor_pct) AS line,$o$,
$n$GREATEST(v_call_at + GREATEST(0, 1 + v_keep.kwh / c.kwh * 100.0 - v_keep.floor_pct), h.latest_pct::float8 - v_burn_kw * v_drive / 60.0 / c.kwh * 100.0) AS line,$n$),
(7, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$             ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, COALESCE(w.soil_index, 0)::float8 AS soil
$o$,
$n$             ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, COALESCE(w.soil_index, 0)::float8 AS soil, h.latest_pct::float8 AS latest, h.earliest_pct::float8 AS earliest
$n$),
(8, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$        LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
$o$,
$n$        LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_sim_run_id
        LEFT JOIN public.ottoq_return_windows(p_sim_run_id, v_depot, p_clock) h ON h.vehicle_id = v.id      -- 0897: latest and earliest are empty while return_latest_pct is 0
$n$),
(9, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$x.soc <= v_call_at + x.keep - v_keep.floor_pct + 15 AS low, COALESCE(x.soc <= v_ahead_max AND$o$,
$n$x.soc <= GREATEST(v_call_at + x.keep - v_keep.floor_pct + 15, x.latest) AS low, COALESCE(x.soc <= COALESCE(x.earliest, v_ahead_max) AND$n$),
(10, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$WHEN t.soc <= v_call_at + t.keep - v_keep.floor_pct + v_burn_kw * t.drive / 60.0 / t.kwh * 100.0 THEN 1$o$,
$n$WHEN t.soc <= GREATEST(v_call_at + t.keep - v_keep.floor_pct + v_burn_kw * t.drive / 60.0 / t.kwh * 100.0, t.latest) THEN 1$n$),
(11, 'public.ottoq_plan_calls(uuid,timestamptz,numeric)',
$o$    v_must := r.why = 1 AND v_arrive - v_burn_kw * v_tick / 60.0 / r.kwh * 100.0 <= r.keep;
$o$,
$n$    v_must := r.why = 1 AND (v_arrive - v_burn_kw * v_tick / 60.0 / r.kwh * 100.0 <= r.keep OR COALESCE(r.soc <= r.latest, false));      -- 0897: at its latest battery at once
$n$),
(12, 'public.ottoq_recall_by_appointment_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  IF a.should_return AND a.return_trigger IN ('low_soc_reserve', 'overnight_prestage', 'wash_cadence') THEN
$o$,
$n$  -- 0897: not at its latest battery. The plan calls such a car itself, and with no plan for it (a run's first five minutes, no post that works, a battery size that is not on file) the ladder's call stands
  IF a.should_return AND a.return_trigger IN ('low_soc_reserve', 'overnight_prestage', 'wash_cadence')
     AND NOT COALESCE(a.return_trigger = 'low_soc_reserve' AND a.evidence ? 'return_rule' AND NOT a.evidence ? 'called_early', false) THEN
$n$),
(13, 'public.ottoq_recall_threshold_soc(uuid,uuid,timestamptz)',
$o$  SELECT CASE WHEN i.status <> 'retired' AND i.implementation IN ('naive_threshold_v1', 'interval_scheduled_v1')
              THEN public.ottoq_effective_reserve_soc(p_vehicle_id, p_clock)
                   + COALESCE(public.ottoq_policy_get(p_sim_run_id, 'reserve_margin_pct', 15), 15) END
$o$,
$n$  /* 0897: with the return percentage on (return_latest_pct) it is that battery, for the ladder and for the planner. */
  SELECT COALESCE((SELECT h.latest_pct FROM public.ottoq_return_windows(p_sim_run_id, NULL, p_clock, p_vehicle_id) h WHERE i.implementation IN ('naive_threshold_v1', 'appointment_v1')),
         CASE WHEN i.status <> 'retired' AND i.implementation IN ('naive_threshold_v1', 'interval_scheduled_v1')
              THEN public.ottoq_effective_reserve_soc(p_vehicle_id, p_clock)
                   + COALESCE(public.ottoq_policy_get(p_sim_run_id, 'reserve_margin_pct', 15), 15) END)
$n$),
(14, 'public.ottoq_hw_vehicle_status(uuid)',
$o$'effective_recall_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin,$o$,
$n$'effective_recall_pct', COALESCE((SELECT h.latest_pct FROM public.ottoq_return_windows(NULL, NULL, now(), p_vehicle_id) h),   -- 0897
                                     ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin),$n$),
(15, 'public.ottoq_hw_set_return_threshold(uuid,integer,text)',
$o$'effective_recall_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin,$o$,
$n$'effective_recall_pct', COALESCE((SELECT h.latest_pct FROM public.ottoq_return_windows(NULL, NULL, now(), p_vehicle_id) h),   -- 0897
                                     ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin),$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0897_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0897 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0897 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0897_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0897_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0897_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0897 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0897_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE
  v_run uuid; v_depot uuid; v_car uuid; v_trip uuid; v_owner uuid; v_post uuid; v_other uuid; v_other_trip uuid; v_clock timestamptz; v_day timestamptz; v_night timestamptz; c record; v jsonb; v_res jsonb := '{}'::jsonb; v_wrong text := '';
BEGIN
  -- a car that was out in the newest finished run and had no report of dirt, and another car of that run; the noon and the night after the run's last minute, by the depot's own clock
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id, q.fleet_operator_id INTO v_run, v_depot, v_clock, v_car, v_trip, v_owner
    FROM public.ottoq_sim_runs r JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.vehicles q ON q.id = d.vehicle_id AND q.category::text = 'autonomous' AND q.home_depot_id = r.depot_id
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running' AND NOT EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = r.sim_run_id AND f.vehicle_id = d.vehicle_id)
     AND EXISTS (SELECT 1 FROM public.ottoq_fleet_operator_slas s WHERE s.fleet_operator_id = q.fleet_operator_id AND s.status = 'active' AND s.effective_from <= r.sim_clock_current)
     AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches o JOIN public.vehicles oq ON oq.id = o.vehicle_id AND oq.category::text = 'autonomous' AND oq.home_depot_id = r.depot_id WHERE o.sim_run_id = r.sim_run_id AND o.vehicle_id <> d.vehicle_id)
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0897_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of two cars in it"}'); RETURN; END IF;
  SELECT o.vehicle_id, o.dispatch_id INTO v_other, v_other_trip FROM public.ottoq_vehicle_dispatches o JOIN public.vehicles oq ON oq.id = o.vehicle_id AND oq.category::text = 'autonomous' AND oq.home_depot_id = v_depot
   WHERE o.sim_run_id = v_run AND o.vehicle_id <> v_car ORDER BY o.vehicle_id, o.dispatched_at, o.dispatch_id LIMIT 1;
  v_day   := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '1 day 12 hours') AT TIME ZONE 'America/Chicago';
  v_night := (date_trunc('day', v_clock AT TIME ZONE 'America/Chicago') + interval '2 days 2 hours') AT TIME ZONE 'America/Chicago';
  SELECT s.id INTO v_post FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' AND s.ocpp_charger_id IS NOT NULL ORDER BY s.stall_code LIMIT 1;
  FOR c IN SELECT * FROM (VALUES (1, 'off',                        0,  0, 'none open',        NULL::numeric, NULL::numeric, 5),
                                 (2, 'on_none_open',              15, 20, 'none open',        NULL, NULL, 5),
                                 (3, 'on_one_open',               15, 20, 'one open',         NULL, NULL, 5),
                                 (4, 'on_one_open_taken',         15, 20, 'one comes home',   NULL, NULL, 5),
                                 (5, 'on_one_open_broken',        15, 20, 'broken',           NULL, NULL, 5),
                                 (6, 'on_one_open_another_at_18', 15, 20, 'another at 18',    NULL, NULL, 5),
                                 (7, 'on_never_early',            15,  0, 'one open',         NULL, NULL, 5),
                                 (8, 'owner_says_30',             15, 20, 'one open',         30, NULL, 5),
                                 (9, 'owner_says_10',             15, 20, 'one open',         10, NULL, 5),
                                 (10, 'owner_says_10_early_30',   15, 20, 'one open',         10, 30, 5),
                                 (11, 'owner_says_30_never_early', 15, 20, 'one open',        30, 30, 5),
                                 (12, 'reserve_of_20',            15, 20, 'one open',         NULL, NULL, 20)) AS t(n, name, latest, earliest, posts, owner_says, owner_early, reserve) ORDER BY n LOOP
    BEGIN
      -- every dial that the ladder reads, so that nothing that is set on this database today changes an answer
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run
         AND param_key IN ('return_latest_pct', 'return_earliest_pct', 'reserve_margin_pct', 'p99_burn_pct_per_min', 'comms_stale_ticks', 'timer_backstop_min', 'contention_wait_cap_min', 'overnight_holdout_pct', 'scheduled_wash_waits_for_a_visit', 'recall_implementation_id',
                           'no_car_works_with_an_open_fault', 'dtc_debt_threshold', 'recall_sensor_due_at_once', 'lost_message_is_no_call', 'sensor_soil_threshold', 'wash_soil_threshold', 'night_wave_start_hour', 'night_wave_end_hour', 'night_wave_bands');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
      SELECT 'run', v_run, x.k, x.v, '0897 self-test' FROM (VALUES ('return_latest_pct', c.latest), ('return_earliest_pct', c.earliest), ('reserve_margin_pct', 25), ('p99_burn_pct_per_min', 0), ('comms_stale_ticks', 1000000), ('timer_backstop_min', 1000000),
        ('contention_wait_cap_min', 0), ('overnight_holdout_pct', 0), ('scheduled_wash_waits_for_a_visit', 1), ('recall_implementation_id', 1), ('no_car_works_with_an_open_fault', 0), ('dtc_debt_threshold', 3), ('recall_sensor_due_at_once', 0),
        ('lost_message_is_no_call', 0), ('sensor_soil_threshold', 0.35), ('wash_soil_threshold', 0.5), ('night_wave_start_hour', 23), ('night_wave_end_hour', 6), ('night_wave_bands', 3)) AS x(k, v);
      -- the car is out, healthy, clean and just dispatched, so that no burn is measured; every other car works with a full battery, and nothing else is on its way
      UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_night WHERE vehicle_id = v_car;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_dispatches SET status = 'active', dispatched_at = v_day - interval '1 minute', energy_consumed_kwh = 0 WHERE dispatch_id = v_trip;
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE vehicle_id = v_car AND sim_run_id = v_run;
      UPDATE public.vehicles SET current_state = 'deployed', current_soc = 90, min_soc_threshold = 5 WHERE home_depot_id = v_depot AND category::text = 'autonomous';
      UPDATE public.vehicles SET min_soc_threshold = c.reserve WHERE id = v_car;
      UPDATE public.ottoq_fleet_operator_slas SET return_battery_pct = NULL, return_early_battery_pct = NULL, return_reserve_soc_pct = NULL, effective_until = NULL WHERE status = 'active';
      UPDATE public.ottoq_fleet_operator_slas SET return_battery_pct = c.owner_says, return_early_battery_pct = c.owner_early WHERE fleet_operator_id = v_owner AND status = 'active';
      -- every charger is taken, but for one
      UPDATE public.stalls SET status = 'occupied' WHERE depot_id = v_depot AND stall_kind::text = 'charging';
      IF c.posts <> 'none open' THEN
        UPDATE public.stalls SET status = 'available', current_vehicle_id = NULL WHERE id = v_post;
        UPDATE public.ottoq_ocpp_chargers h SET station_state = CASE c.posts WHEN 'broken' THEN 'Faulted' ELSE 'Available' END FROM public.stalls s WHERE s.id = v_post AND h.charger_id = s.ocpp_charger_id;
      END IF;
      IF c.posts = 'one comes home' THEN UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE id = v_other; END IF;
      IF c.posts = 'another at 18' THEN
        UPDATE public.vehicles SET current_soc = 18 WHERE id = v_other;
        UPDATE public.ottoq_vehicle_dispatches SET status = 'active' WHERE dispatch_id = v_other_trip;
      END IF;
      SELECT jsonb_object_agg(b.pct, COALESCE(e.return_trigger, 'stays out') || CASE WHEN e.evidence ? 'called_early' THEN ', early' ELSE '' END ORDER BY b.pct) INTO v
        FROM unnest(ARRAY[31, 30, 21, 20, 16, 15, 11, 10]) AS b(pct) CROSS JOIN LATERAL public.ottoq_evaluate_return_need(v_car, v_run, v_day, 1, b.pct) e;
      v := v || (SELECT jsonb_build_object('50, 2 AM', COALESCE(e.return_trigger, 'stays out')) FROM public.ottoq_evaluate_return_need(v_car, v_run, v_night, 1, 50) e)
             || jsonb_build_object('forecast', trim_scale(public.ottoq_recall_threshold_soc(v_car, v_run, v_day)), 'rule', (SELECT w.set_by FROM public.ottoq_return_windows(v_run, v_depot, v_day, v_car) w));
      INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, service_atom, raised_at_sim_clock) VALUES (v_run, v_car, v_depot, 'interior', 'pending', '0897 self-test', 'interior_deep_clean', v_clock);
      v := v || (SELECT jsonb_build_object('60, dirty', COALESCE(e.return_trigger, 'stays out')) FROM public.ottoq_evaluate_return_need(v_car, v_run, v_day, 1, 60) e);
      -- outside a run the depot's own row counts: the page about a real car, and the answer when its reserve is set
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'depot' AND scope_id = v_depot AND param_key IN ('return_latest_pct', 'return_earliest_pct');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('depot', v_depot, 'return_latest_pct', c.latest, '0897 self-test'), ('depot', v_depot, 'return_earliest_pct', c.earliest, '0897 self-test');
      v := v || jsonb_build_object('page', trim_scale((public.ottoq_hw_vehicle_status(v_car) ->> 'effective_recall_pct')::numeric - CASE WHEN c.latest = 0 THEN public.ottoq_policy_get(NULL, 'reserve_margin_pct', 15) ELSE 0 END));
      IF public.ottoq_hw_set_return_threshold(v_car, c.reserve, '0897 self-test') -> 'effective_recall_pct' IS DISTINCT FROM public.ottoq_hw_vehicle_status(v_car) -> 'effective_recall_pct' THEN v := v || '{"page": "two answers"}'; END IF;
      RAISE EXCEPTION USING ERRCODE = 'P0897', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0897' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  FOR c IN SELECT w.key AS name, w.value AS want, v_res -> w.key AS got FROM jsonb_each('{
      "off":                       {"31": "stays out", "30": "low_soc_reserve", "21": "low_soc_reserve", "20": "low_soc_reserve", "16": "low_soc_reserve", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "overnight_prestage", "60, dirty": "rider_flag_cleaning", "forecast": 30, "rule": null, "page": 5},
      "on_none_open":              {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "stays out", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "on_one_open":               {"31": "stays out", "30": "stays out", "21": "stays out", "20": "low_soc_reserve, early", "16": "low_soc_reserve, early", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "on_one_open_taken":         {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "stays out", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "on_one_open_broken":        {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "stays out", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "on_one_open_another_at_18": {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "low_soc_reserve, early", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "on_never_early":            {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "stays out", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 15, "rule": "standing rule", "page": 15},
      "owner_says_30":             {"31": "stays out", "30": "low_soc_reserve", "21": "low_soc_reserve", "20": "low_soc_reserve", "16": "low_soc_reserve", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 30, "rule": "owner", "page": 30},
      "owner_says_10":             {"31": "stays out", "30": "stays out", "21": "stays out", "20": "stays out", "16": "stays out", "15": "stays out", "11": "stays out", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 10, "rule": "owner", "page": 10},
      "owner_says_10_early_30":    {"31": "stays out", "30": "low_soc_reserve, early", "21": "low_soc_reserve, early", "20": "low_soc_reserve, early", "16": "low_soc_reserve, early", "15": "low_soc_reserve, early", "11": "low_soc_reserve, early", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 10, "rule": "owner", "page": 10},
      "owner_says_30_never_early": {"31": "stays out", "30": "low_soc_reserve", "21": "low_soc_reserve", "20": "low_soc_reserve", "16": "low_soc_reserve", "15": "low_soc_reserve", "11": "low_soc_reserve", "10": "low_soc_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 30, "rule": "owner", "page": 30},
      "reserve_of_20":             {"31": "stays out", "30": "stays out", "21": "stays out", "20": "critical_reserve", "16": "critical_reserve", "15": "critical_reserve", "11": "critical_reserve", "10": "critical_reserve", "50, 2 AM": "stays out", "60, dirty": "rider_flag_cleaning", "forecast": 20, "rule": "car reserve", "page": 20}}'::jsonb) w LOOP
    IF c.got IS DISTINCT FROM c.want THEN v_wrong := v_wrong || c.name || ' ' || COALESCE(c.got::text, 'nothing') || ' '; END IF;
  END LOOP;
  IF v_wrong <> '' THEN RAISE EXCEPTION '0897 V3: %', v_wrong; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key IN ('return_latest_pct', 'return_earliest_pct')) OR EXISTS (SELECT 1 FROM public.ottoq_fleet_operator_slas WHERE return_battery_pct IS NOT NULL OR return_early_battery_pct IS NOT NULL) THEN
    RAISE EXCEPTION '0897 V3: the self-test left something behind';
  END IF;
  INSERT INTO _0897_selftest VALUES (jsonb_build_object('ran', true, 'run', v_run, 'the ladder', '12 cases as written in the header'));
END $v3$;

DO $v3b$
DECLARE
  v_run uuid; v_depot uuid; v_clock timestamptz; v_plans bigint; v_cars uuid[]; v_post uuid; v_guest uuid; c record; v jsonb; v_res jsonb := '{}'::jsonb; v_wrong text := '';
BEGIN
  -- the planner: the cars out in the newest finished run, the nearest first
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_current INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND EXISTS (SELECT 1 FROM public.ottoq_visit_needs n WHERE n.sim_run_id = r.sim_run_id) ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN UPDATE _0897_selftest SET result = result || '{"the planner": "not tried: no finished run"}'; RETURN; END IF;
  SELECT array_agg(q.vehicle_id ORDER BY q.eta, q.vehicle_id) INTO v_cars
    FROM (SELECT d.vehicle_id, public.ottoq_computed_eta_minutes(d.vehicle_id, v_depot, v_run, v_clock) AS eta FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = v_run AND d.status = 'active' GROUP BY d.vehicle_id) q WHERE q.eta <= 20;
  SELECT s.id, s.current_vehicle_id INTO v_post, v_guest FROM public.stalls s JOIN public.ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id AND h.station_state <> 'Faulted'
   WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' AND s.current_vehicle_id IS NOT NULL ORDER BY s.stall_code LIMIT 1;
  IF COALESCE(cardinality(v_cars), 0) < 14 OR v_post IS NULL OR v_clock < (SELECT r.sim_clock_start FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_run) + interval '10 minutes' THEN
    UPDATE _0897_selftest SET result = result || '{"the planner": "not tried: the newest finished run has fewer than 14 cars out within 20 minutes of the depot, or no car on a post"}'; RETURN;
  END IF;
  SELECT count(*) INTO v_plans FROM public.ottoq_call_plans;
  FOR c IN SELECT * FROM (VALUES (1, 'off', 0, 0, NULL::numeric, 'every post taken'), (2, 'on', 15, 20, NULL, 'every post taken'), (3, 'owner_says_10', 15, 20, 10, 'every post taken'), (4, 'rush', 15, 20, NULL, 'rush'), (5, 'rush_owner_says_10', 15, 20, 10, 'rush'),
                                 (6, 'no_post_works', 15, 20, NULL, 'no post works'), (7, 'first_minutes', 15, 20, NULL, 'first minutes'), (8, 'no_post_works_off', 0, 0, NULL, 'no post works')) AS t(n, name, latest, earliest, owner_says, state) ORDER BY n LOOP
    BEGIN
      DELETE FROM public.ottoq_call_plan_calls WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_call_plans WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run
         AND (param_key LIKE 'call\_plan\_%' OR param_key IN ('return_latest_pct', 'return_earliest_pct', 'recall_implementation_id', 'p99_burn_pct_per_min', 'reserve_margin_pct', 'no_car_works_with_an_open_fault', 'dtc_debt_threshold', 'recall_sensor_due_at_once',
              'sensor_soil_threshold', 'wash_soil_threshold', 'comms_stale_ticks', 'timer_backstop_min', 'contention_wait_cap_min', 'scheduled_wash_waits_for_a_visit'));
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)
      SELECT 'run', v_run, x.k, x.v, '0897 self-test' FROM (VALUES ('return_latest_pct', c.latest), ('return_earliest_pct', c.earliest), ('recall_implementation_id', 4), ('p99_burn_pct_per_min', 0.05), ('reserve_margin_pct', 10),
        ('call_plan_ahead_h', CASE WHEN c.state = 'rush' THEN 24 ELSE 0 END), ('call_plan_ahead_spare_posts', 29), ('call_plan_ahead_slack_min', 240), ('call_plan_delay_min', 0), ('call_plan_soc_pct', 8.5), ('call_plan_floor_pct', 5), ('call_plan_early_min', 15),
        ('call_plan_change_before_min', 2), ('call_plan_change_after_min', 3), ('call_plan_burn_kw', 6.5), ('call_plan_speed_kmh', 16.8), ('call_plan_standby_kw', 0.5), ('call_plan_ahead_max_pct', 20), ('call_plan_sensor_from', 0),
        ('no_car_works_with_an_open_fault', 0), ('dtc_debt_threshold', 3), ('recall_sensor_due_at_once', 0), ('sensor_soil_threshold', 0.35), ('wash_soil_threshold', 0.5), ('comms_stale_ticks', 1000000), ('timer_backstop_min', 1000000), ('contention_wait_cap_min', 0),
        ('scheduled_wash_waits_for_a_visit', 1)) AS x(k, v);
      UPDATE public.ottoq_fleet_operator_slas SET return_battery_pct = c.owner_says, return_early_battery_pct = NULL, return_reserve_soc_pct = NULL, effective_until = NULL WHERE status = 'active';
      UPDATE public.vehicles SET min_soc_threshold = 5 WHERE home_depot_id = v_depot AND category::text = 'autonomous';
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE sim_run_id = v_run;
      DELETE FROM public.ottoq_rider_cleaning_flags WHERE sim_run_id = v_run;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_dispatches SET status = 'completed' WHERE sim_run_id = v_run AND status = 'returning';
      -- each post that works is taken for an hour or longer: its car is nearly empty. In the rush one of them opens now. Or no post works, or the run is three minutes old
      UPDATE public.vehicles SET current_soc = 2 WHERE id IN (SELECT s.current_vehicle_id FROM public.stalls s WHERE s.depot_id = v_depot AND s.stall_kind::text = 'charging' AND s.current_vehicle_id IS NOT NULL);
      UPDATE public.ottoq_ocpp_chargers h SET station_state = 'Faulted' FROM public.stalls s WHERE s.ocpp_charger_id = h.charger_id AND s.depot_id = v_depot AND (s.current_vehicle_id IS NULL OR c.state = 'no post works');
      IF c.state = 'rush' THEN
        UPDATE public.vehicles SET current_soc = 100 WHERE id = v_guest;
        UPDATE public.ocpp_sessions SET status = 'completed' WHERE stall_id = v_post AND status = 'active';
      ELSIF c.state = 'first minutes' THEN      -- and one charger stands open: the ladder would call the car at 16% early, and number 4 keeps that for the plan
        UPDATE public.ottoq_sim_runs SET sim_clock_start = v_clock - interval '3 minutes' WHERE sim_run_id = v_run;
        UPDATE public.vehicles SET current_soc = 90, current_state = 'deployed' WHERE home_depot_id = v_depot AND category::text = 'autonomous' AND (id = v_guest OR current_state::text IN ('deployed', 'en_route_to_depot', 'arrived_at_gate'));
        UPDATE public.stalls SET status = 'available', current_vehicle_id = NULL WHERE id = v_post;
        UPDATE public.ottoq_ocpp_chargers h SET station_state = 'Available' FROM public.stalls s WHERE s.id = v_post AND h.charger_id = s.ocpp_charger_id;
      END IF;
      -- without a rush: one car at 15%, one at 16, one at 11, all others at 90. With one: ten at 18% and two at 22
      UPDATE public.ottoq_vehicle_dispatches SET dispatched_at = v_clock - interval '1 minute', energy_consumed_kwh = 0,
             soc_at_dispatch_pct = CASE WHEN c.state = 'rush' THEN CASE WHEN vehicle_id = ANY (v_cars[1:10]) THEN 18 WHEN vehicle_id = ANY (v_cars[11:12]) THEN 22 ELSE 90 END
                                        WHEN vehicle_id = v_cars[1] THEN 15 WHEN vehicle_id = v_cars[2] THEN 16 WHEN vehicle_id = v_cars[3] THEN 11 ELSE 90 END WHERE sim_run_id = v_run AND status = 'active';
      PERFORM public.ottoq_plan_calls_tick(v_run, v_clock, 1);
      IF c.state = 'rush' THEN
        SELECT jsonb_build_object('at_18', count(*) FILTER (WHERE q.vehicle_id = ANY (v_cars[1:10]) AND q.return_trigger = 'ahead_of_rush'), 'at_22', count(*) FILTER (WHERE q.vehicle_id = ANY (v_cars[11:12])), 'planned', (SELECT count(*) FROM public.ottoq_call_plans p WHERE p.sim_run_id = v_run AND p.why_none IS NULL))
          INTO v FROM public.ottoq_call_plan_calls q WHERE q.sim_run_id = v_run;
      ELSE
        SELECT jsonb_object_agg(x.who, COALESCE(e.return_trigger || CASE WHEN (e.evidence #>> '{appointment_plan,must}')::boolean THEN ', at once' ELSE '' END, 'stays out')) INTO v
          FROM (VALUES ('at_15', v_cars[1], 15), ('at_16', v_cars[2], 16), ('at_11', v_cars[3], 11), ('at_90', v_cars[4], 90)) AS x(who, car, soc) CROSS JOIN LATERAL public.ottoq_evaluate_return_need(x.car, v_run, v_clock, 1, x.soc) e;
        IF c.state IN ('no post works', 'first minutes') THEN
          v := v || (SELECT jsonb_build_object('plan', CASE WHEN count(*) = 1 AND bool_and(p.why_none IS NOT NULL) THEN 'none' ELSE 'made' END) FROM public.ottoq_call_plans p WHERE p.sim_run_id = v_run)
                 || (SELECT jsonb_build_object('the ladder at 16', CASE WHEN e.evidence ? 'called_early' THEN 'early' ELSE 'stays out' END) FROM public.ottoq_recall_naive_threshold_v1(v_cars[2], v_run, v_clock, 1, 16) e);
        END IF;
      END IF;
      RAISE EXCEPTION USING ERRCODE = 'P0897', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0897' THEN v_res := v_res || jsonb_build_object(c.name, SQLERRM::jsonb);
    END;
  END LOOP;
  FOR c IN SELECT w.key AS name, w.value AS want, v_res -> w.key AS got FROM jsonb_each('{
      "off":                {"at_11": "stays out", "at_15": "stays out", "at_16": "stays out", "at_90": "stays out"},
      "on":                 {"at_11": "low_soc_reserve, at once", "at_15": "low_soc_reserve, at once", "at_16": "stays out", "at_90": "stays out"},
      "owner_says_10":      {"at_11": "stays out", "at_15": "stays out", "at_16": "stays out", "at_90": "stays out"},
      "rush_owner_says_10": {"at_18": 0, "at_22": 0, "planned": 1},
      "no_post_works":      {"at_11": "low_soc_reserve", "at_15": "low_soc_reserve", "at_16": "stays out", "at_90": "stays out", "plan": "none", "the ladder at 16": "stays out"},
      "first_minutes":      {"at_11": "low_soc_reserve", "at_15": "low_soc_reserve", "at_16": "stays out", "at_90": "stays out", "plan": "none", "the ladder at 16": "early"},
      "no_post_works_off":  {"at_11": "stays out", "at_15": "stays out", "at_16": "stays out", "at_90": "stays out", "plan": "none", "the ladder at 16": "stays out"}}'::jsonb) w LOOP
    IF c.got IS DISTINCT FROM c.want THEN v_wrong := v_wrong || c.name || ' ' || COALESCE(c.got::text, 'nothing') || ' '; END IF;
  END LOOP;
  IF v_wrong <> '' OR COALESCE((v_res #>> '{rush,at_18}')::integer, 0) < 1 OR v_res #>> '{rush,at_22}' IS DISTINCT FROM '0' THEN RAISE EXCEPTION '0897 V3, the planner: %rush %', v_wrong, v_res -> 'rush'; END IF;
  IF (SELECT count(*) FROM public.ottoq_call_plans) <> v_plans OR EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key IN ('return_latest_pct', 'return_earliest_pct')) THEN RAISE EXCEPTION '0897 V3: the self-test of the planner left something behind'; END IF;
  UPDATE _0897_selftest SET result = result || jsonb_build_object('the planner', v_res);
END $v3b$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0897_a_car_comes_home_to_charge_between_15_and_20_percent', false, false,
  '0897: the return percentage (CLAUDE.md rule 9; Chase, 2026-12-31). With return_latest_pct 15 and return_earliest_pct 20 a car comes home for a charge between 15 and 20% battery, or at the percentage in its owner''s contract. Both switches are 0, so a car is called at its reserve plus reserve_margin_pct as before, and no certification is needed. Who sets them certifies with them.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0897_selftest LIMIT 1), 'no result'), now());
COMMIT;

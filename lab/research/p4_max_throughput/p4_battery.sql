-- P4: a car with an open battery or power fault is repaired before it charges. LAB ONLY; run after p4_codes.sql. Never applied to production.
--
-- THE BUILD TRACK'S PROPOSAL of 2026-12-31. The same rule for the live engine is db/migrations/0895, its switch off, until Chase has confirmed it.
--
-- Three of the twin's 22 codes are about the battery or the power that drives the car: its sensor gives bad readings (AV-SN010), its coolant is too hot (AV-PT001), the
-- motor inverter has a fault (AV-PT010). p4_codes.sql calls such a car home at once and sends it to a service bay. But when both bays are taken p4_bays.sql lets a car
-- charge first, and this one would stand on a 350 kW post with that fault open. The engine has the right rule for a car that broke down in the depot: with
-- config.exception on it, it is repaired before it charges (0557). A code from the road does not set that mark.
--
--   1. Which codes (lab.code_says.before_charge): the three, and a collision (p4_codes.sql, 5). It is no code on the list, and nobody knows what it did to the battery
--      before somebody has looked. Draft 0895 says the same of every code that is not on its list.
--   2. A mark on each car with one of them open (config.repair_before_charge), right at the start of every decision tick, and the engine's test for a car that broke down
--      says yes to it too. So the charging line passes the car over, a post promised to it is given back, its plan starts with the repair, and it does not leave. With the
--      last such code the mark goes in the same step (lab.codes_done): the engine routes broken-down cars before the next tick's marks, and would repair the car twice.
--   3. At the gate it goes to a parking stall and into the line for the bay, as a car without a charge to do.
--
-- What it costs: when one repair in ten may not charge first (an assumption), 3.1 in 100 waits for a bay pass 30 minutes with 375 cars, against 2.8 without this rule, and 5.0
-- against 4.5 with 450 cars (bays_alone.c, hold=0.1, 20,000 days). The mark is 5, so 450 cars are then as many as two bays carry. If no car whose fault needs a service bay might charge before its repair it would be 10.8 in 100, and
-- the mark would be met with about 310 cars. The calculation counts the wait for the bay and not the charge after it.
--
-- In 0895 and not in this file: a battery fault from before the run (the lab's start clears those).
--
-- THE TWIN NEVER DRAWS THE THREE CODES (twin.ottoq_sim_maybe_spawn_dtc has no group for them), so no day in the tables changes with them. battery_day.sql is a test day on
-- which it draws them. The line about the collision came on 2026-12-31 at noon CT, when the live engine's drafts and the lab played the same night side by side and parted
-- there. The days played before that are the Wednesday, the two weekends, the two January Saturdays, the July Saturday and the Friday without a plan of rules 12. Three of
-- their cars drove home after a collision. None charged before its repair, so these days stand as they are.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;

ALTER TABLE lab.code_says ADD COLUMN before_charge boolean NOT NULL DEFAULT false;
UPDATE lab.code_says SET before_charge = true WHERE code IN ('AV-SN010', 'AV-PT001', 'AV-PT010');

CREATE OR REPLACE FUNCTION lab.mark_repair_before_charge(p_run uuid, p_depot uuid) RETURNS void LANGUAGE sql AS $f$
  WITH open_now AS (
    SELECT o.vehicle_id, jsonb_build_object('codes', jsonb_agg(o.code ORDER BY o.since, o.code), 'since', to_char(min(o.since) AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')) AS mark
      FROM lab.open_codes o LEFT JOIN lab.code_says y ON y.code = o.code
     WHERE o.sim_run_id = p_run AND o.closed_at IS NULL AND o.fault AND o.service = 'fault_repair' AND COALESCE(y.before_charge, true) GROUP BY o.vehicle_id)
  UPDATE public.vehicles v
     SET config = CASE WHEN n.mark IS NULL THEN v.config - 'repair_before_charge' ELSE COALESCE(v.config, '{}'::jsonb) || jsonb_build_object('repair_before_charge', n.mark) END
    FROM public.vehicles c LEFT JOIN open_now n ON n.vehicle_id = c.id
   WHERE c.id = v.id AND c.home_depot_id = p_depot AND c.category = 'autonomous' AND (c.config->'repair_before_charge') IS DISTINCT FROM n.mark
$f$;

SELECT lab.swap(lab.fn('lab', 'codes_done'), $o$  PERFORM lab.codes_count(p_run, p_car);
$o$, $n$  PERFORM lab.codes_count(p_run, p_car);
  UPDATE public.vehicles v SET config = v.config - 'repair_before_charge' WHERE v.id = p_car AND v.config ? 'repair_before_charge'   -- p4_battery.sql
     AND NOT EXISTS (SELECT 1 FROM lab.open_codes o LEFT JOIN lab.code_says y ON y.code = o.code WHERE o.sim_run_id = p_run AND o.vehicle_id = p_car AND o.closed_at IS NULL
                                                 AND o.fault AND o.service = 'fault_repair' AND COALESCE(y.before_charge, true));
$n$);
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'), $o$  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
$o$, $n$  PERFORM lab.mark_repair_before_charge(p_sim_run_id, v_depot);   -- p4_battery.sql
  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
$n$);
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'), $o$                      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done'))
       -- 0493 (G210): nothing else sent this car to a stall this tick.$o$, $n$                      AND (NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done')
                           OR jsonb_typeof(v.config->'repair_before_charge') = 'object'))   -- p4_battery.sql: its charge comes after its repair, so it takes this way in
       -- 0493 (G210): nothing else sent this car to a stall this tick.$n$);
SELECT lab.swap(lab.fn('public', 'ottoq_vehicle_fault_open'), $o$  SELECT COALESCE(jsonb_typeof(p_config->'exception') = 'object', false)
$o$, $n$  SELECT COALESCE(jsonb_typeof(p_config->'exception') = 'object', false) OR COALESCE(jsonb_typeof(p_config->'repair_before_charge') = 'object', false)   -- p4_battery.sql
$n$);
-- the engine's repair for a car that broke down takes its words from config.exception: for a car with only the mark the codes stand for the fault, and no such record is written
SELECT lab.swap(lab.fn('ottoq', 'ottoq_add_fault_repair'), $o$  v_exc := v_cfg->'exception';
$o$, $n$  v_exc := CASE WHEN jsonb_typeof(v_cfg->'exception') = 'object' THEN v_cfg->'exception'
                ELSE jsonb_build_object('fault_class', (SELECT string_agg(c, ', ') FROM jsonb_array_elements_text(v_cfg#>'{repair_before_charge,codes}') c), 'severity', 'battery or power',
                                        'flagged_at', v_cfg#>>'{repair_before_charge,since}') END;   -- p4_battery.sql
$n$);
SELECT lab.swap(lab.fn('ottoq', 'ottoq_route_faulted_cars_to_repair'), $o$         SET config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || jsonb_build_object('exception', (config->'exception')
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock))
$o$, $n$         SET config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || CASE WHEN jsonb_typeof(config->'exception') = 'object' THEN jsonb_build_object('exception', (config->'exception')   -- p4_battery.sql: a car with only the mark did not break down
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock)) ELSE '{}'::jsonb END
$n$);

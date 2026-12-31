-- What-if for a lab day only (p2_capacity/capacity_day.py --lab-sql): every car's charge target is 90%, not 100%.
--
-- As production runs it, the twin depot charges every car to 100% (vehicles.target_soc 100; the fleet default,
-- vehicle_target_soc_default, 100). The lab day of 2026-12-29 showed what that costs a post: cars come home at about 60%
-- and leave at 99%, so the average session is 44 minutes at 49 kW on a post that can give several times that, most of it
-- spent in the taper above 80%. Every owner's contract at the twin depot allows a target from 80% to 100%
-- (ottoq_fleet_operator_slas.min_charge_target_pct 80, max_charge_target_pct 100) and prefers 90% at deployment.
--
-- Here every car at the twin depot asks for 90%, and so does the fleet default. Rule 9 holds as written: no car leaves
-- below its target; the target is what changes. Nothing else changes. LAB ONLY: this file is never applied to production.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.vehicles SET target_soc = 90 WHERE home_depot_id = '11111111-1111-1111-1111-111111111111';
UPDATE public.ottoq_policy_params SET param_value = 90, updated_by = 'lab: whatif_charge_target_90'
 WHERE scope_type = 'global' AND param_key = 'vehicle_target_soc_default';

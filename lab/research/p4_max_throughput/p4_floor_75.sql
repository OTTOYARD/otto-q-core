-- P4, with a charge target under 100%. LAB ONLY; run after whatif_charge_target_80.sql or _90.sql. Never for production.
--
-- A charge to 80% ends at 79-point-something, and three separate rules then hold the car for want of a fraction of a point:
-- the owner's floor at the gate (80), the dispatcher's own "80 or more" and each car's drawn "ready at" battery (75 to 85).
-- On the 80% days of 2026-12-29, 15 to 47 cars stood finished and unusable all day. Here all three are 75%. Every charge
-- still runs to its target (rule 9): what changes is that a car 0.4 of a point short of it is let out.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.ottoq_fleet_operator_slas SET min_soc_at_deployment_pct = 75 WHERE status = 'active' AND min_soc_at_deployment_pct > 75;
UPDATE public.vehicle_need_profile SET min_ready_soc_pct = 75 WHERE min_ready_soc_pct > 75;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_plan_dispatch_tick'), 'v.current_soc >= 80', 'v.current_soc >= 75');

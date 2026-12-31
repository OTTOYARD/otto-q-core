-- With whatif_charge_target_80.sql and --dial deploy_floor_soc=75. LAB ONLY.
--
-- Found 2026-12-29 on ottoq_cap_normal_day_116_171717_rhp: with the charge target at 80% and the deploy floor at 80%
-- (every owner's min_soc_at_deployment_pct, and the deploy_floor_soc dial), a charge closes at 79-point-something and the
-- deploy gate then holds the car as under the floor. 101 of 116 cars ended that day between 79% and 80%; the gate's last
-- summary held 94 of 94 candidates, 85 past its 240-minute cap; and the gate's own breaker sent them back to a post for
-- a fraction of a point. That is this what-if's own artefact, not the depot: a floor equal to the target.
-- This was meant to let a car leave at 75% or above. IT DOES NOT, on its own (found 2026-12-29): each car's ready line is
-- copied from its owner at the run's start, before this file runs, and stays at 80. p4_floor_75.sql moves that copy too.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.ottoq_fleet_operator_slas SET min_soc_at_deployment_pct = 75 WHERE status = 'active' AND min_soc_at_deployment_pct > 75;

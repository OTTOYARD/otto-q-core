-- What-if for a lab day only (p2_capacity/capacity_day.py --lab-sql, with --dial reserve_margin_pct=5): cars work their
-- battery down and come home for charge at 10-20%, not at 45%.
--
-- As production's twin runs it, the kernel's recall rule (ottoq_recall_naive_threshold_v1, rung 3 low_soc_reserve) turns
-- a working car home when its battery is at or below its reserve plus the depot's reserve_margin_pct: 20 (15 for 20 cars)
-- plus 25, so 40-45%. Measured on the lab day of 2026-12-29 (116 cars, seed 171717): the 109 charge recalls were decided
-- at 38.6-45.0% (mean 43.8) and plugged in at 43%; the other 174 returns (sensor soil 64, wash cadence 50, overnight
-- prestage 45, faults and comms 15) came home at 66-98% and were topped off to 100% all the same. Hence the 60% average
-- at plug-in. Chase, 2026-12-28: "Vehicles should probably arrive between 10 to 20% ... that doesn't even make sense."
--
-- Here every car's reserve is 10% (vehicles.min_soc_threshold; no contract at the twin depot sets return_reserve_soc_pct)
-- and the day's reserve margin is 5 (the run-scoped dial), so the charge recall is decided at 15% or below and the
-- critical rung (reserve plus the drive home's burn) stays above 10%. Nothing else changes. LAB ONLY.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.vehicles SET min_soc_threshold = 10 WHERE home_depot_id = '11111111-1111-1111-1111-111111111111';

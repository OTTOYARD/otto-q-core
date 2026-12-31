-- With ridehail_pull_recall.sql, after it: the pull rung's line is 30%, not 50%. LAB ONLY.
-- Why: at 200 cars the 50% line called cars home 451 times in a day at 49% (ottoq_cap_normal_day_200_171717_rhp), 3.9 visits
-- a car, and the share of the fleet out working fell to 53%. A lower line pulls only cars that are close to needing it.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.ottoq_policy_params SET param_value = 30
 WHERE scope_type = 'depot' AND scope_id = '11111111-1111-1111-1111-111111111111' AND param_key = 'opportunity_charge_soc';

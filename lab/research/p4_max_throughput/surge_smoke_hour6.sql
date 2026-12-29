-- LAB ONLY: smoke test helper, fires the surge 6 hours into the run.
UPDATE public.ottoq_policy_params SET param_value = 6 WHERE scope_type='depot' AND scope_id='11111111-1111-1111-1111-111111111111' AND param_key='surge_hour_of_run';

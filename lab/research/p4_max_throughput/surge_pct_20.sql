-- LAB ONLY: after surge_return.sql, sets the surge share to 20 percent of the fleet.
UPDATE public.ottoq_policy_params SET param_value = 20 WHERE scope_type='depot' AND scope_id='11111111-1111-1111-1111-111111111111' AND param_key='surge_pct';

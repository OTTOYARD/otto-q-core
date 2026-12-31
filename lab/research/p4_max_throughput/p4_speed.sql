-- P4, the same answers sooner. LAB ONLY; run after p4_traps.sql. Never applied to production.
--
-- ottoq_estimate_charge_minutes walks a charge one percent at a time, about 2,400 times a tick at 300 cars, and asks for
-- the same charge again and again. It is a pure function of its eight numbers, so each answer is kept and looked up the
-- next time. Nothing it returns changes (checked: the same events, tick for tick, with and without this file).
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE UNLOGGED TABLE IF NOT EXISTS lab.charge_memo (a numeric, b numeric, c numeric, d numeric, e numeric, f numeric, g numeric, h numeric, m numeric,
  PRIMARY KEY (a, b, c, d, e, f, g, h));
DO $do$
DECLARE v text := pg_get_functiondef('public.ottoq_estimate_charge_minutes'::regproc);
BEGIN
  EXECUTE replace(v, 'FUNCTION public.ottoq_estimate_charge_minutes(', 'FUNCTION lab.estimate_charge_minutes(');
END $do$;
CREATE OR REPLACE FUNCTION public.ottoq_estimate_charge_minutes(p_start_soc numeric, p_target_soc numeric, p_charger_max_kw numeric, p_vehicle_max_kw numeric, p_battery_capacity_kwh numeric, p_battery_temp_c numeric DEFAULT 25, p_battery_soh_pct numeric DEFAULT 95, p_rate_mult numeric DEFAULT 1.0)
 RETURNS numeric LANGUAGE plpgsql VOLATILE SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v numeric;
BEGIN
  IF p_start_soc IS NULL OR p_target_soc IS NULL OR p_charger_max_kw IS NULL OR p_vehicle_max_kw IS NULL OR p_battery_capacity_kwh IS NULL
     OR p_battery_temp_c IS NULL OR p_battery_soh_pct IS NULL OR p_rate_mult IS NULL THEN
    RETURN lab.estimate_charge_minutes(p_start_soc, p_target_soc, p_charger_max_kw, p_vehicle_max_kw, p_battery_capacity_kwh, p_battery_temp_c, p_battery_soh_pct, p_rate_mult);
  END IF;
  SELECT m INTO v FROM lab.charge_memo WHERE a = p_start_soc AND b = p_target_soc AND c = p_charger_max_kw AND d = p_vehicle_max_kw
     AND e = p_battery_capacity_kwh AND f = p_battery_temp_c AND g = p_battery_soh_pct AND h = p_rate_mult;
  IF FOUND THEN RETURN v; END IF;
  v := lab.estimate_charge_minutes(p_start_soc, p_target_soc, p_charger_max_kw, p_vehicle_max_kw, p_battery_capacity_kwh, p_battery_temp_c, p_battery_soh_pct, p_rate_mult);
  INSERT INTO lab.charge_memo VALUES (p_start_soc, p_target_soc, p_charger_max_kw, p_vehicle_max_kw, p_battery_capacity_kwh, p_battery_temp_c, p_battery_soh_pct, p_rate_mult, v) ON CONFLICT DO NOTHING;
  RETURN v;
END $f$;

-- The needs view asks these three small pure functions about 30,000 times a tick at 600 cars, and a function with its own
-- search path cannot be folded into the query that calls it. Their bodies name every function in full and use only
-- built-in operators, so the setting changes nothing; without it the view takes 0.3 s in place of 0.7 (same 600 rows).
ALTER FUNCTION public.ottoq_urgency_max(text, text) RESET ALL;
ALTER FUNCTION public.ottoq_urgency_rank(text) RESET ALL;
ALTER FUNCTION public.ottoq_tire_rotation_ratio(timestamptz, timestamptz) RESET ALL;

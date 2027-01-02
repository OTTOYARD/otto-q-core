-- first_step_on.sql : turns Chase's rules of 2026-12-30 and 2026-12-31 on at the twin depot, all of them or none ("The first step that is ready", TO_PRODUCTION.md).
-- After the files 0871 to 0898, and between two runs. Put the name of the person who decides it into the line "who" first. The way back is first_step_off.sql.
-- A setter answers {"ok": false} and raises nothing, so each answer is read here, and a part that was not done takes back the whole call.
DO $step$
DECLARE
  who  constant text := 'THE NAME OF THE PERSON WHO DECIDES';
  twin constant uuid := '11111111-1111-1111-1111-111111111111';
  n integer; cars integer; bad text;
BEGIN
  IF btrim(who) = '' OR who LIKE 'THE NAME OF%' THEN RAISE EXCEPTION 'first step: put the name of the person who decides it into the line "who"'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = twin AND status::text IN ('running', 'paused')) THEN RAISE EXCEPTION 'first step: a run is live at the twin depot, so nothing was changed'; END IF;

  -- the twelve switches
  SELECT count(*) FILTER (WHERE x.done), string_agg(x.key || ' ' || x.answer::text, '; ' ORDER BY x.key) FILTER (WHERE NOT x.done) INTO n, bad
    FROM (SELECT s.key, a.answer, COALESCE((a.answer->>'ok')::boolean AND (a.answer->>'applied')::numeric = s.value, false) AS done
            FROM (VALUES ('no_car_works_with_an_open_fault', 1), ('scheduled_wash_waits_for_a_visit', 1), ('camera_flag_daily_pct', 3), ('sensor_clean_every_visit', 1), ('recall_sensor_due_at_once', 1),
                         ('return_latest_pct', 15), ('return_earliest_pct', 20), ('overnight_recall_enabled', 0), ('service_bay_stay_by_work', 1), ('service_bay_before_charge', 1), ('repair_before_charge', 1),
                         ('boot_working_fleet', 1)) AS s(key, value)
           CROSS JOIN LATERAL (SELECT public.ottoq_policy_set('depot', twin, s.key, s.value, who) AS answer) a) x;
  IF n IS DISTINCT FROM 12 THEN RAISE EXCEPTION 'first step: % of 12 switches could be set, so nothing was changed. Not: %', n, bad; END IF;

  -- the two lines of the register
  UPDATE public.ottoq_rules SET status = 'active' WHERE rule_code IN ('HW.008.no_open_fault_on_the_road', 'HW.007.repair_before_charge');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 2 THEN RAISE EXCEPTION 'first step: % of 2 lines of the register are there, so nothing was changed', n; END IF;

  -- each car's own reserve at 10%, or it would call the car and not the rule. What it was stands in the car's event vehicle.state_changed, which belongs to no run and is not cleaned up
  SELECT count(*), count(*) FILTER (WHERE x.done), string_agg(DISTINCT x.answer->>'error', '; ') FILTER (WHERE NOT x.done) INTO cars, n, bad
    FROM (SELECT a.answer, COALESCE((a.answer->>'ok')::boolean, false) AS done
            FROM public.vehicles v CROSS JOIN LATERAL (SELECT public.ottoq_hw_set_return_threshold(v.id, 10, who) AS answer) a
           WHERE v.home_depot_id = twin AND v.category::text = 'autonomous') x;
  IF cars = 0 OR n <> cars THEN RAISE EXCEPTION 'first step: the reserve of % of % cars could be set, so nothing was changed. %', n, cars, bad; END IF;
  RAISE NOTICE 'first step: 12 switches, 2 lines of the register and the reserve of % cars are set', cars;
END
$step$;

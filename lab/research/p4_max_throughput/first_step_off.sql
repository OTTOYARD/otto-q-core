-- first_step_off.sql : the way back from first_step_on.sql. The twin depot then plays today's engine again, all of it or nothing ("The first step that is ready", TO_PRODUCTION.md).
-- Between two runs. Put the name of the person who decides it into the line "who" first. The files 0871 to 0898 stay in: with every switch off they change nothing.
DO $back$
DECLARE
  who  constant text := 'THE NAME OF THE PERSON WHO DECIDES';
  twin constant uuid := '11111111-1111-1111-1111-111111111111';
  n integer; cars integer; bad text;
BEGIN
  IF btrim(who) = '' OR who LIKE 'THE NAME OF%' THEN RAISE EXCEPTION 'way back: put the name of the person who decides it into the line "who"'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = twin AND status::text IN ('running', 'paused')) THEN RAISE EXCEPTION 'way back: a run is live at the twin depot, so nothing was changed'; END IF;

  -- night waves were on before, so that one goes to 1
  SELECT count(*) FILTER (WHERE x.done), string_agg(x.key || ' ' || x.answer::text, '; ' ORDER BY x.key) FILTER (WHERE NOT x.done) INTO n, bad
    FROM (SELECT s.key, a.answer, COALESCE((a.answer->>'ok')::boolean AND (a.answer->>'applied')::numeric = s.value, false) AS done
            FROM (VALUES ('no_car_works_with_an_open_fault', 0), ('scheduled_wash_waits_for_a_visit', 0), ('camera_flag_daily_pct', 0), ('sensor_clean_every_visit', 0), ('recall_sensor_due_at_once', 0),
                         ('return_latest_pct', 0), ('return_earliest_pct', 0), ('overnight_recall_enabled', 1), ('service_bay_stay_by_work', 0), ('service_bay_before_charge', 0), ('repair_before_charge', 0),
                         ('boot_working_fleet', 0)) AS s(key, value)
           CROSS JOIN LATERAL (SELECT public.ottoq_policy_set('depot', twin, s.key, s.value, who) AS answer) a) x;
  IF n IS DISTINCT FROM 12 THEN RAISE EXCEPTION 'way back: % of 12 switches could be set, so nothing was changed. Not: %', n, bad; END IF;

  UPDATE public.ottoq_rules SET status = 'draft' WHERE rule_code IN ('HW.008.no_open_fault_on_the_road', 'HW.007.repair_before_charge');
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 2 THEN RAISE EXCEPTION 'way back: % of 2 lines of the register are there, so nothing was changed', n; END IF;

  -- each car that still has the reserve of 10% gets back what it had before the step: the log of its own changes says what that was (ottoq_hw_set_return_threshold writes an event of its own too, but its table refuses that one
  -- without a word). A car whose reserve somebody has changed since keeps that
  SELECT count(*), count(*) FILTER (WHERE x.done), string_agg(DISTINCT COALESCE(x.answer->>'error', 'no event says what it was'), '; ') FILTER (WHERE NOT x.done) INTO cars, n, bad
    FROM (SELECT a.answer, COALESCE((a.answer->>'ok')::boolean, false) AS done
            FROM public.vehicles v
            LEFT JOIN LATERAL (SELECT (e.payload #>> '{diff,min_soc_threshold,from}')::integer AS was FROM public.ottoq_events e
                                WHERE e.entity_type = 'vehicle' AND e.entity_id = v.id AND e.event_type = 'vehicle.state_changed' AND e.payload #>> '{diff,min_soc_threshold,to}' = '10' AND e.payload #>> '{diff,min_soc_threshold,from}' <> '10'
                                ORDER BY e.event_seq DESC LIMIT 1) b ON true
           CROSS JOIN LATERAL (SELECT CASE WHEN b.was IS NOT NULL THEN public.ottoq_hw_set_return_threshold(v.id, b.was, who) END AS answer) a
           WHERE v.home_depot_id = twin AND v.category::text = 'autonomous' AND v.min_soc_threshold = 10) x;
  IF n <> cars THEN RAISE EXCEPTION 'way back: the former reserve of % of % cars could be set, so nothing was changed. %', n, cars, bad; END IF;
  RAISE NOTICE 'way back: 12 switches, 2 lines of the register and the reserve of % cars are as they were', cars;
END
$back$;

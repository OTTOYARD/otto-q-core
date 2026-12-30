-- P4, the wheel racks hold the wheels of the cars that are here. LAB ONLY; run after p4_appointments.sql. Never applied to production.
--
-- What was missing: each service bay's racks hold 3 new sets of wheels, each for a named car (0862), and the sets were loaded in the
-- order of wear, whoever was at the depot. On the 650-car day e7c980c3 the racks stood full of sets for cars out on the road, one of
-- them for 21 hours, and a car that stood charged and ready at 1:11 AM waited 3 hours and 34 minutes for a place in a rack, with both
-- bays empty for part of it.
--
-- What this does: a set goes into a rack when its car is called home, and a set whose car is out waits in the store. The drive home and
-- the charge give the technician 80 minutes or more to load it. A car whose tires are due does not leave without them (rule 9), so a set
-- is loaded once. The rack is still the one with the most free places, and an arm still reaches only its own bay's racks.
SELECT lab.swap(lab.fn('public', 'ottoq_wheel_wall_load'),
  'WHERE ws.kind = ''new'' AND ws.state = ''on_site'' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)',
  'WHERE ws.kind = ''new'' AND ws.state = ''on_site'' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)
              AND EXISTS (SELECT 1 FROM public.vehicles v WHERE v.id = ws.vehicle_id AND v.current_state::text NOT IN (''deployed'', ''en_route_to_deployment'', ''offline'', ''tow_requested''))');

CREATE OR REPLACE FUNCTION lab.racks(p_run uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_depot uuid;
BEGIN
  SELECT depot_id INTO v_depot FROM ottoq_sim_runs WHERE sim_run_id = p_run;
  UPDATE ottoq_wheel_sets s SET state = 'on_site', wall_stall_id = NULL, loaded_at = NULL
    FROM vehicles v WHERE v.id = s.vehicle_id AND s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'in_wall' AND v.current_state::text = 'deployed';
  IF EXISTS (SELECT 1 FROM ottoq_wheel_sets s JOIN vehicles v ON v.id = s.vehicle_id
              WHERE s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'on_site' AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'tow_requested')) THEN
    RETURN ottoq_wheel_wall_load(v_depot, p_clock);
  END IF;
  RETURN 0;
END $f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '  v_lab_calls jsonb := lab.appointments(p_sim_run_id, p_sim_clock_now, p_tick_minutes);',
  '  v_lab_calls jsonb := lab.appointments(p_sim_run_id, p_sim_clock_now, p_tick_minutes);
  v_lab_racks integer := lab.racks(p_sim_run_id, p_sim_clock_now);');

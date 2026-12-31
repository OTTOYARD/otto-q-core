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
--
-- And the set follows its car: when a car could take a bay now, the bay that holds its wheels is busy for more than 10 minutes and the other is
-- empty, a technician rolls the set over to the empty one, and the car's stay there is 10 minutes longer (AN ASSUMPTION: four wheels on a cart,
-- to the bay beside). Without this a car stood ready for 39 minutes beside an empty bay (550-car July day ee18d13c), and in the calculation of the
-- two bays alone 5.0 in 100 jobs wait over 30 minutes at 450 cars and not 4.0 (sweeps/bays_alone.txt).
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
SELECT lab.swap(lab.fn('public', 'ottoq_wheel_wall_load'),
  'WHERE ws.kind = ''new'' AND ws.state = ''on_site'' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)',
  'WHERE ws.kind = ''new'' AND ws.state = ''on_site'' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)
              AND EXISTS (SELECT 1 FROM public.vehicles v WHERE v.id = ws.vehicle_id AND v.current_state::text NOT IN (''deployed'', ''en_route_to_deployment'', ''offline'', ''tow_requested''))');

CREATE OR REPLACE FUNCTION lab.racks(p_run uuid, p_clock timestamptz) RETURNS integer LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_depot uuid; r record;
BEGIN
  SELECT depot_id INTO v_depot FROM ottoq_sim_runs WHERE sim_run_id = p_run;
  UPDATE ottoq_wheel_sets s SET state = 'on_site', wall_stall_id = NULL, loaded_at = NULL
    FROM vehicles v WHERE v.id = s.vehicle_id AND s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'in_wall' AND v.current_state::text = 'deployed';
  IF EXISTS (SELECT 1 FROM ottoq_wheel_sets s JOIN vehicles v ON v.id = s.vehicle_id
              WHERE s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'on_site' AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'offline', 'tow_requested')) THEN
    PERFORM ottoq_wheel_wall_load(v_depot, p_clock);
  END IF;
  -- the first car in the service step's line whose wheels stand by a busy bay
  FOR r IN
    SELECT s.set_id, s.vehicle_id, b.id AS bay
      FROM ottoq_wheel_sets s JOIN vehicles v ON v.id = s.vehicle_id JOIN vehicle_need_profile p ON p.vehicle_id = v.id
      JOIN stalls o ON o.id = s.wall_stall_id JOIN vehicles w ON w.id = o.current_vehicle_id AND w.id <> v.id
      CROSS JOIN LATERAL (SELECT st.id FROM stalls st JOIN ottoq_wheel_walls ww ON ww.stall_id = st.id
                           WHERE st.depot_id = v_depot AND st.stall_type::text = 'service_bay' AND st.status::text NOT IN ('maintenance', 'closed') AND st.current_vehicle_id IS NULL
                             AND (SELECT count(*) FROM ottoq_wheel_sets x WHERE x.wall_stall_id = st.id AND x.kind = 'new' AND x.state = 'in_wall') < ww.new_set_cells
                           ORDER BY st.stall_code LIMIT 1) b
     WHERE s.depot_id = v_depot AND s.kind = 'new' AND s.state = 'in_wall' AND ottoq_tire_replacement_due(p.tire_tread_mm)
       AND v.current_state IN ('arrived_at_gate', 'staged_awaiting_service', 'charge_complete_holding')
       AND COALESCE((w.config->>'service_ends_at')::timestamptz, p_clock + interval '1 hour') > p_clock + interval '10 minutes'
       AND NOT EXISTS (SELECT 1 FROM vehicles z WHERE z.home_depot_id = v_depot AND z.current_state = 'staged_awaiting_service' AND (z.last_state_change, z.id) < (v.last_state_change, v.id)
                          AND COALESCE(lab.bay_work(p_run, z.id, false), 0) > 0 AND NOT ottoq_wheel_set_waits(z.id))
     ORDER BY v.last_state_change, v.id LIMIT 1
  LOOP
    UPDATE ottoq_wheel_sets SET wall_stall_id = r.bay WHERE set_id = r.set_id;
    INSERT INTO lab.set_carried VALUES (p_run, r.vehicle_id, p_clock) ON CONFLICT (sim_run_id, vehicle_id) DO UPDATE SET at = EXCLUDED.at;
  END LOOP;
  RETURN 0;
END $f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '  v_lab_calls jsonb := lab.appointments(p_sim_run_id, p_sim_clock_now, p_tick_minutes);',
  '  v_lab_calls jsonb := lab.appointments(p_sim_run_id, p_sim_clock_now, p_tick_minutes);
  v_lab_racks integer := lab.racks(p_sim_run_id, p_sim_clock_now);');

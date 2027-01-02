-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (26c5ac4ee0f5e009d8367e74f83c4f81)
-- md5 at capture: 26c5ac4ee0f5e009d8367e74f83c4f81
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('twin.ottoq_sim_start_charge_session'::regproc);
CREATE OR REPLACE FUNCTION twin.ottoq_sim_start_charge_session(p_vehicle_id uuid, p_stall_id uuid, p_sim_run_id uuid, p_target_soc numeric DEFAULT NULL::numeric, p_sim_clock_now timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_session_id      UUID := gen_random_uuid();
  v_vehicle         RECORD;
  v_stall           RECORD;
  v_charger         ottoq_ocpp_chargers%ROWTYPE;
  v_clock           TIMESTAMPTZ;
  v_target_soc      NUMERIC;
  v_charge_kind     TEXT;
  v_state           vehicle_state;
  v_ambient_temp    NUMERIC;
  v_battery_temp    NUMERIC;
  v_init_rate       NUMERIC;
BEGIN
  v_clock := COALESCE(p_sim_clock_now, NOW());

  SELECT id, fleet_operator_id, current_soc, target_soc, battery_capacity_kwh, current_stall_id,
         inlet_max_kw, max_charge_rate_kw, current_depot_id,
         (config->>'battery_soh_pct')::NUMERIC AS soh, display_name
    INTO v_vehicle FROM vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'vehicle % not found', p_vehicle_id; END IF;

  SELECT s.id, s.depot_id, s.ocpp_charger_id, s.connector_max_kw, s.stall_type
    INTO v_stall FROM stalls s WHERE s.id = p_stall_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'stall % not found', p_stall_id; END IF;
  IF v_stall.ocpp_charger_id IS NULL THEN RAISE EXCEPTION 'stall % has no associated charger', p_stall_id; END IF;

  SELECT * INTO v_charger FROM ottoq_ocpp_chargers WHERE charger_id = v_stall.ocpp_charger_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'charger for stall % not found', p_stall_id; END IF;

  -- 0510 (G241): the air a car charges in is the depot's, as its weather reads it, not a per-car draw from the whole
  -- year. The battery's own offset below still varies by car.
  v_ambient_temp := twin.ottoq_sim_site_ambient_c(p_sim_run_id, v_clock);
  v_ambient_temp := COALESCE(v_ambient_temp, 20);
  v_battery_temp := v_ambient_temp + 5 + ottoq_sim_seeded_random(42, 'btemp:' || p_vehicle_id::text) * 10;

  v_target_soc := LEAST(COALESCE(p_target_soc, v_vehicle.target_soc, public.ottoq_default_target_soc()), public.ottoq_target_soc_cap(v_stall.stall_type::TEXT, COALESCE(p_sim_clock_now, NOW()), p_sim_run_id));
  v_charge_kind := CASE WHEN v_charger.max_kw > 50 THEN 'dcfc' ELSE 'l2' END;
  v_state := (CASE WHEN v_charger.max_kw > 50 THEN 'charging_dcfc' ELSE 'charging_l2' END)::vehicle_state;

  v_init_rate := ottoq_sim_compute_charge_rate(
    p_soc_pct := v_vehicle.current_soc, p_battery_temp_c := v_battery_temp,
    p_ambient_temp_c := v_ambient_temp, p_charger_max_kw := v_charger.max_kw,
    p_vehicle_max_kw := v_vehicle.inlet_max_kw, p_battery_capacity_kwh := v_vehicle.battery_capacity_kwh,
    p_battery_soh_pct := COALESCE(v_vehicle.soh, 95),
    p_noise_seed := abs(hashtextextended(COALESCE((SELECT random_seed::text FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id), '42'), 42)),
    p_noise_salt := p_vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, v_clock));

  -- ═══════════ 0356: THE SHIELD SEES POWER BEGIN ═══════════
  -- Five block-enforcement rules declare charge_session_start -- EN.001 grid
  -- capacity, EN.002 stall power ceiling, EN.004 demand response, EN.005 grid
  -- event hardstop, HW.002 charger state -- and until this probe existed not one
  -- of them had ever been evaluated, because nothing probed here. This is the
  -- moment power actually begins, which makes it the gate rather than a forecast.
  --
  -- MEASURED, NOT ENFORCED: the probe records and does NOT refuse the session,
  -- even on would_block. CLAUDE.md 2.9a -- measured first, enforced after a
  -- flagship round. Promotion reads ottoq_shield_probe.would_block.
  --
  -- IT SITS BEFORE THE INSERT ON PURPOSE. EN.001 reads
  -- ottoq_depot_current_demand_kw(depot, now_ts); after the insert that sum
  -- already contains this session and the check double-counts its own load.
  --
  -- entity_id IS p_stall_id, NOT v_session_id: the session id is gen_random_uuid()
  -- and differs between determinism-pair arms, and ottoq_hash_rule_evaluations
  -- digests entity_id (0139's class, fifth instance). A stall is arm-stable.
  -- now_ts IS v_clock, the SIM clock: wall clock makes every charger read stale
  -- against HW.002's 90-second threshold and refuses the whole depot.
  -- Never allowed to abort the session.
  DECLARE
    v_shield_blocks INT := 0;
    v_shield_codes  TEXT[];
  BEGIN
    BEGIN
      PERFORM set_config('ottoq.sim_run_id', p_sim_run_id::text, true);
      SELECT count(*) FILTER (WHERE sp.would_block),
             array_agg(sp.rule_code) FILTER (WHERE sp.would_block)
        INTO v_shield_blocks, v_shield_codes
        FROM public.ottoq_shield_probe(
          p_action_context    := 'charge_session_start',
          p_entity_type       := 'stall',
          p_entity_id         := p_stall_id,
          p_context           := jsonb_build_object(
                                   'depot_id',     v_stall.depot_id::text,
                                   'stall_id',      p_stall_id::text,
                                   'charger_id',    v_charger.charger_id::text,
                                   'requested_kw',  LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw),
                                   'now_ts',        v_clock::text)
                                 || twin.ottoq_sim_dc_managed_context(p_sim_run_id, v_clock, v_stall.stall_type::text),  -- 0729
          p_fleet_operator_id := v_vehicle.fleet_operator_id,
          p_depot_id          := v_stall.depot_id) sp;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'charge_session_start shield probe: %', SQLERRM;
      v_shield_blocks := 0;
    END;
    IF COALESCE(v_shield_blocks, 0) > 0 THEN
      PERFORM ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'twin_charge_orchestrator',
        p_event_type := 'ottoq.charge_start_refused',
        p_entity_type := 'stall', p_entity_id := p_stall_id,
        p_fleet_operator_id := v_vehicle.fleet_operator_id, p_depot_id := v_stall.depot_id,
        p_payload := jsonb_build_object(
          'vehicle_id', p_vehicle_id, 'charger_id', v_charger.charger_id,
          'blocking_rules', to_jsonb(v_shield_codes), 'block_count', v_shield_blocks,
          'requested_kw', LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw),
          'enforced', (public.ottoq_policy_get(p_sim_run_id,
                          'shield_enforce_charge_session_start', 1) >= 1)),
        p_severity := 'critical', p_ingest_source := 'twin', p_data_source := 'twin',
        p_sim_run_id := p_sim_run_id);
      IF public.ottoq_policy_get(p_sim_run_id,
           'shield_enforce_charge_session_start', 1) >= 1 THEN
        RETURN NULL;
      END IF;
    END IF;
  END;
  -- 0733 (G448): under a shared DC pool a new fast charge's first reading is what the pool has spare for it, at most its
  -- own rate (dial dc_power_first_reading); off, the helper returns v_init_rate unchanged. Energy is not touched: the
  -- charge step meters each interval at the rate it computes then.
  v_init_rate := twin.ottoq_sim_dc_first_reading_kw(p_sim_run_id, v_clock, v_stall.stall_type::text, v_init_rate);
  INSERT INTO ocpp_sessions (
    id, depot_id, stall_id, vehicle_id, sim_run_id,
    charge_point_id, transaction_id, evse_id, connector_id,
    status, started_at, soc_start,
    max_rate_limit_kw, ambient_temp_c, id_token,
    last_meter_value, peak_power_kw, meter_values_count
  ) VALUES (
    v_session_id, v_stall.depot_id, p_stall_id, p_vehicle_id, p_sim_run_id,
    v_charger.ocpp_identifier,
    'TXN-' || to_char(v_clock AT TIME ZONE 'UTC', 'YYYYMMDDHH24MISS') || '-' || substr(v_session_id::text, 1, 8),
    1, 1,
    'active', v_clock, v_vehicle.current_soc,
    LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw), v_ambient_temp,
    'TWIN-' || substr(v_vehicle.id::text, 1, 8),
    jsonb_build_object('at', v_clock, 'power_kw', ROUND(v_init_rate::numeric, 2),
      'soc_pct', ROUND(v_vehicle.current_soc::numeric, 1), 'battery_temp_c', ROUND(v_battery_temp::numeric, 1)),
    ROUND(v_init_rate::numeric, 2), 1
  );

  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'StatusNotification', jsonb_build_object('connectorId', 1, 'connectorStatus', 'Occupied', 'evseId', 1, 'timestamp', v_clock));
  -- 0694 (G412): what an OCPP 2.0.1 station sends. Authorize carries the token and nothing else; the transaction opens
  -- as TransactionEvent Started (seqNo 0) with the register at zero and the car's charge; the car's target and the air
  -- ride in customData
  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'Authorize', jsonb_build_object('idToken', jsonb_build_object('idToken', 'TWIN-' || substr(p_vehicle_id::text, 1, 8), 'type', 'ISO14443')));
  PERFORM ottoq_sim_emit_ocpp(v_session_id, v_charger.charger_id, p_vehicle_id, p_sim_run_id, v_clock,
    'cs_to_csms', 'TransactionEvent', twin.ottoq_ocpp201_tx_event(
      'Started', 'CablePluggedIn', 0, (SELECT s.transaction_id FROM ocpp_sessions s WHERE s.id = v_session_id),
      v_clock, 'Charging',
      twin.ottoq_ocpp201_samples(ARRAY[
        twin.ottoq_ocpp201_sample('Energy.Active.Import.Register', 0, 'kWh'),
        twin.ottoq_ocpp201_sample('SoC', v_vehicle.current_soc, 'Percent')]),
      jsonb_build_object('target_soc_pct', v_target_soc, 'ambient_temp_c', v_ambient_temp),
      'TWIN-' || substr(p_vehicle_id::text, 1, 8)));

  UPDATE ottoq_ocpp_chargers SET station_state = 'Occupied', station_state_changed_at = v_clock WHERE charger_id = v_charger.charger_id;
  UPDATE stalls SET current_vehicle_id = p_vehicle_id WHERE id = p_stall_id;
  UPDATE vehicles SET current_state = v_state, current_stall_id = p_stall_id, current_depot_id = v_stall.depot_id, last_state_change = v_clock WHERE id = p_vehicle_id;

  -- ═══════════ THE ARM REACHES IN ═══════════
  -- StartTransaction is not the plug going in any more than StopTransaction was
  -- it coming out. On a robot-served DCFC stall the arm now has to unstow,
  -- approach, align, insert and latch before this car is connected, and OTTO-Q
  -- must refuse to move it for that whole window. Opening the cycle also writes
  -- the tether, so there is no instant where the robot is moving and the car
  -- reads movable. Never allowed to abort the session.
  -- ...BUT NOT FOR A CAR THAT NEEDS NOTHING. A session opened for a vehicle
  -- already at its target completes on the next tick with 0.00 kWh delivered,
  -- and the demate behind it abandons this mate mid-approach. The live run of
  -- 2026-08-13 produced 25 demates against 20 latches that way -- five
  -- disconnects from a connector that was never inserted. The arm only reaches
  -- when there is charge to move.
  IF v_stall.stall_type = 'dcfc'::stall_type
     AND COALESCE(v_vehicle.current_soc, 0) < v_target_soc THEN
    BEGIN
      PERFORM twin.ottoq_arm_begin_cycle(p_sim_run_id, p_vehicle_id, p_stall_id,
                                         v_session_id, 'mate', v_clock);
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'arm mate begin: %', SQLERRM;
    END;
  END IF;

  PERFORM ottoq_record_event(
    p_actor_type := 'ottoq_engine', p_actor_id := 'twin_charge_orchestrator',
    p_event_type := 'charge.session_started', p_entity_type := 'ocpp_session', p_entity_id := v_session_id,
    p_fleet_operator_id := v_vehicle.fleet_operator_id, p_depot_id := v_stall.depot_id,
    p_payload := jsonb_build_object('vehicle_display_name', v_vehicle.display_name, 'charger', v_charger.ocpp_identifier,
      'charge_kind', v_charge_kind, 'soc_start', v_vehicle.current_soc, 'soc_target', v_target_soc,
      'max_rate_kw', LEAST(v_charger.max_kw, v_vehicle.inlet_max_kw), 'initial_rate_kw', ROUND(v_init_rate::numeric,1),
      'ambient_temp_c', v_ambient_temp, 'battery_temp_c', v_battery_temp, 'battery_soh_pct', v_vehicle.soh),
    p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);

  -- T3 RENDER CONTRACT: the taxi TO this charger. Emitted with the origin the
  -- vehicle still holds, so the renderer can interpolate the drive instead of
  -- teleporting the car into the stall. Never allowed to abort the session.
  BEGIN
    PERFORM ottoq_itin_travel_leg(p_sim_run_id, v_stall.depot_id, p_vehicle_id,
                                  v_vehicle.current_stall_id, p_stall_id, v_clock,
                                  'taxi_to_charger', 'twin_charge_orchestrator');
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'travel leg (charge): %', SQLERRM;
  END;

  PERFORM ottoq_itin_leg_open(p_sim_run_id, v_stall.depot_id, p_vehicle_id, v_clock,
    CASE WHEN v_charger.max_kw > 50 THEN 'charge_dcfc' ELSE 'charge_l2' END,
    p_stall_id,
    v_clock + (ottoq_estimate_charge_minutes(
      v_vehicle.current_soc, v_target_soc, v_charger.max_kw, v_vehicle.inlet_max_kw,
      v_vehicle.battery_capacity_kwh, v_battery_temp, COALESCE(v_vehicle.soh, 95),
      GREATEST(0.2, ottoq_profile_rate_mult(p_sim_run_id, 'charge_time'))) || ' minutes')::interval,
    jsonb_build_object('kind', 'charge_curve', 'start_soc', v_vehicle.current_soc, 'target_soc', v_target_soc,
      'charger_kw', v_charger.max_kw, 'vehicle_kw', v_vehicle.inlet_max_kw,
      'pack_kwh', v_vehicle.battery_capacity_kwh, 'battery_temp_c', ROUND(v_battery_temp::numeric, 1),
      'soh_pct', COALESCE(v_vehicle.soh, 95)),
    'twin_charge_orchestrator');

  RETURN v_session_id;
END;
$function$

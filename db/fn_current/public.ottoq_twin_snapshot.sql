-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (a3089c660f05d0c10259d05b7f423a4f)
-- md5 at capture: a3089c660f05d0c10259d05b7f423a4f
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_twin_snapshot'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_twin_snapshot(p_sim_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_run     ottoq_sim_runs%ROWTYPE;
  v_depot   UUID;
  v_clock   TIMESTAMPTZ;
  v_out     JSONB;
BEGIN
  SELECT * INTO v_run FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'sim_run not found', 'sim_run_id', p_sim_run_id);
  END IF;
  v_depot := v_run.depot_id;
  v_clock := v_run.sim_clock_current;

  SELECT jsonb_build_object(

    'run', jsonb_build_object(
      'sim_run_id',  v_run.sim_run_id,
      'scenario',    v_run.scenario_code,
      'status',      v_run.status,
      'sim_clock',   v_clock,
      'tick_count',  v_run.tick_count,
      'time_scale',  v_run.time_scale,
      'seed',        v_run.random_seed::text,
      -- PLAYBACK CONTRACT for the renderer.
      -- 'live'  => 1 real second advances the sim clock by speed_x sim seconds (true 1:1 at 1x)
      -- 'fixed' => historical tick_interval_seconds * time_scale behaviour (certs/benchmarks)
      'playback_mode', COALESCE(v_run.payload->>'playback_mode','fixed'),
      'speed_x',       COALESCE((v_run.payload->>'speed_x')::numeric, 1.0),
      -- T5: MEASURED, not configured. NULL until >=2 ticks are logged.
      'clock_measured', (
         SELECT jsonb_build_object(
                  'ratio',            f.ratio,
                  'target',           f.target_ratio,
                  'ticks',            f.ticks_measured,
                  'p50_tick_ms',      f.p50_tick_ms,
                  'p95_tick_ms',      f.p95_tick_ms,
                  'max_speed',        f.max_sustainable_speed,
                  'within_tolerance', f.within_tolerance,
                  'verdict',          f.verdict)
           FROM ottoq_clock_fidelity(v_run.sim_run_id, 20) f),
      -- present ONLY while a fast-forward is in flight; drives the planning pause + progress
      'jump',             v_run.payload->'jump',
      -- pacing inputs: elapsed-since-last-tick and clock skew
      'last_tick_at',     v_run.last_tick_at,
      'next_tick_due_at', v_run.next_tick_due_at,
      'server_now',       now()
    ),

    -- T3 RENDER CONTRACT: timed legs. The renderer INTERPOLATES these; it must
    -- never invent motion the contract did not specify.
    'legs', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'leg_id',      l.leg_id,
        'vehicle_id',  l.vehicle_id,
        'seq',         l.seq,
        'leg_type',    l.leg_type,
        'intent',      l.duration_basis->>'intent',
        'kind',        COALESCE(l.duration_basis->>'kind','dwell'),
        'from_stall',  l.from_stall_id,
        'to_stall',    l.to_stall_id,
        'from_x',      fs.relative_x, 'from_y', fs.relative_y,
        'to_x',        ts.relative_x, 'to_y',   ts.relative_y,
        'start_sim',   l.planned_start_sim,
        'end_sim',     l.planned_end_sim,
        'duration_s',  l.planned_duration_s,
        'status',      l.status,
        'geometry',    COALESCE(l.duration_basis->>'geometry','n/a'))
        ORDER BY l.vehicle_id, l.seq)
        FROM ottoq_itinerary_legs l
        LEFT JOIN stalls fs ON fs.id = l.from_stall_id
        LEFT JOIN stalls ts ON ts.id = l.to_stall_id
       WHERE l.sim_run_id = v_run.sim_run_id
         AND (
           CASE WHEN COALESCE(l.duration_basis->>'kind','dwell') = 'travel'
                -- TRAVEL: covered until CLOSED. ottoq_itin_close_travel_legs bounds
                -- it (arrived / superseded / stale), so a drive that overruns its
                -- estimate stays covered instead of falling off a time cliff.
                THEN l.status NOT IN ('done','amended','skipped')
                -- DWELL: durations are authoritative, keep the time window.
                ELSE l.status <> 'done'
                     AND l.planned_end_sim   >= v_clock - interval '10 minutes'
                     AND l.planned_start_sim <= v_clock + interval '10 minutes'
           END)
    ), '[]'::jsonb),

    -- #173 (D): server half of the CONTRACT COVERAGE ratio. The renderer knows
    -- how many cars are physically taxiing; only it can close the ratio. Publish
    -- the denominator so coverage is measurable instead of assumed.
    'legs_meta', jsonb_build_object(
      'open_travel_legs', (
        SELECT count(*) FROM ottoq_itinerary_legs l2
         WHERE l2.sim_run_id = v_run.sim_run_id
           AND l2.duration_basis->>'kind' = 'travel'
           AND l2.status NOT IN ('done','amended','skipped')),
      'vehicles_with_open_leg', (
        SELECT count(DISTINCT l3.vehicle_id) FROM ottoq_itinerary_legs l3
         WHERE l3.sim_run_id = v_run.sim_run_id
           AND l3.duration_basis->>'kind' = 'travel'
           AND l3.status NOT IN ('done','amended','skipped')),
      'closed_this_run', (
        SELECT count(*) FROM ottoq_itinerary_legs l4
         WHERE l4.sim_run_id = v_run.sim_run_id
           AND l4.duration_basis->>'kind' = 'travel'
           AND l4.status = 'done'),
      'median_deviation_s', (
        SELECT round(percentile_cont(0.5) WITHIN GROUP (ORDER BY l5.deviation_s)::numeric, 1)
          FROM ottoq_itinerary_legs l5
         WHERE l5.sim_run_id = v_run.sim_run_id
           AND l5.duration_basis->>'kind' = 'travel'
           AND l5.deviation_s IS NOT NULL)),

    'fleet', jsonb_build_object(
      'counts', (
        SELECT jsonb_object_agg(state, n) FROM (
          SELECT current_state::text AS state, COUNT(*) AS n
            FROM vehicles WHERE category = 'autonomous' AND home_depot_id = v_depot
           GROUP BY current_state
        ) c
      ),
      'total', (SELECT COUNT(*) FROM vehicles WHERE category = 'autonomous' AND home_depot_id = v_depot),
      'vehicles', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', v.id, 'av_id', v.av_api_vehicle_id, 'make', v.make,
          'platform', v.platform, 'state', v.current_state,
          -- 0824: which vehicle it is and where its charge inlet is, for the arms. NULL port: no profile.
          'model', v.model, 'port', public.ottoq_vehicle_port_json(v.id),
          'soc', ROUND(v.current_soc::numeric, 1), 'stall_id', v.current_stall_id,
          -- 0762 (G480): a car in a wash, detail or service bay carries its seat there: when it entered the bay (the
          -- bay door changes its state) and when the twin's timer ends its work (config.service_ends_at, which 0746
          -- times by the work). Both are on the sim clock. The renderer plays the bay's robot inside this window.
          -- The timer goes through public.ottoq_try_timestamptz, so a malformed one is null and cannot end the
          -- snapshot. NULL for a car in no bay.
          'bay_seat', CASE WHEN v.current_state::text IN ('in_wash_bay', 'in_detail_bay', 'in_service_bay')
                           THEN jsonb_build_object(
                                  'since', v.last_state_change,
                                  'ends_at', public.ottoq_try_timestamptz(v.config ->> 'service_ends_at'),
                                  -- 0843: the work the seat is doing, as the bay exit will credit it, so the renderer
                                  -- plays the right machine's program (the tire robot's for a tire job)
                                  'work', to_jsonb(public.ottoq_bay_seat_work(v.id, v.current_state::text,
                                                                              v_run.sim_run_id, v.config)),
                                  -- 0870 (G556): true when a technician renews the car's brakes on this seat (its work holds
                                  -- maintenance and the brakes are due for renewal), so the yard parks the tire robot's
                                  -- arms and shows the technician at the wheels
                                  'brakes', public.ottoq_seat_renews_brakes(v.id,
                                              public.ottoq_bay_seat_work(v.id, v.current_state::text, v_run.sim_run_id, v.config)),
                                  -- 0846: why OTTO-Q seated it, for each service of that work, in plain words (the
                                  -- needs card's own lines), so the car's card can say why it is in the bay
                                  'why', public.ottoq_service_reasons(v.id,
                                           public.ottoq_bay_seat_work(v.id, v.current_state::text, v_run.sim_run_id, v.config),
                                           v_clock))
                      END,
          -- VISIT WORKFLOW. What OTTO-Q decided this car needs THIS visit, and
          -- how far through it the car is. NULL when there is no open visit for
          -- this run — the renderer must show that as "no workflow published",
          -- never as an empty checklist meaning "nothing needed".
          -- Selection mirrors ottoq_mark_visit_atoms_done (open/in_progress,
          -- newest first) and is additionally scoped to THIS run so a snapshot
          -- of a finished run can never borrow a live run's workflow.
          'visit', vn.card
        ) ORDER BY v.av_api_vehicle_id)
        FROM vehicles v
        LEFT JOIN LATERAL (
          SELECT jsonb_build_object(
            'visit_id',       n.visit_id,
            'visit_status',   n.status,
            'archetype',      n.archetype,
            'urgency',        n.urgency,
            'arrived_at',     n.arrived_at,
            'target_soc',     n.target_soc,
            -- SoC the car ENTERED on, stamped by the needs generator.
            'soc_at_arrival', CASE WHEN n.meta->>'soc_at_arrival' ~ '^-?[0-9]+(\.[0-9]+)?$'
                                   THEN (n.meta->>'soc_at_arrival')::numeric END,
            -- OTTO-Q's OWN charge estimate, lifted from the charge atom, not a
            -- re-derivation. NULL when this visit has no charge atom.
            'est_charge_min', (
              SELECT CASE WHEN ca.value->>'est_min' ~ '^[0-9]+(\.[0-9]+)?$'
                          THEN round((ca.value->>'est_min')::numeric)::int END
                FROM jsonb_array_elements(COALESCE(n.atoms,'[]'::jsonb)) ca
               WHERE ca.value->>'svc' = 'charge'
               LIMIT 1),
            -- THE BULLET LIST, in the order OTTO-Q wrote it. An atom with no
            -- status key reads 'pending' — the same COALESCE decide_tick uses.
            -- est_min is regex-guarded before its cast so one malformed atom
            -- cannot abort the whole snapshot.
            'atoms', COALESCE((
              SELECT jsonb_agg(jsonb_build_object(
                       'svc',     a.value->>'svc',
                       'status',  lower(COALESCE(a.value->>'status','pending')),
                       'must_do', COALESCE((a.value->>'must_do')::boolean, false),
                       -- 0512 (G236): who performed it (charger_sensors; absent for a technician), whether it waits
                       -- on the triage check's verdict, and the verdict once given
                       'performed_by', a.value->>'performed_by',
                       'awaiting_triage', COALESCE((a.value->>'confirm_required')::boolean, false)
                                          AND lower(COALESCE(a.value->>'status','pending')) = 'pending',
                       'triage_verdict', a.value->>'triage_verdict',
                       'est_min', CASE WHEN a.value->>'est_min' ~ '^[0-9]+(\.[0-9]+)?$'
                                       THEN (a.value->>'est_min')::numeric END,
                       -- 0758: when the work started and ends and when it was done (the sim clock, as the engine wrote
                       -- them), and the stall whose cleaning arm does it, so the renderer plays the arm on the twin's own
                       -- times. Each is null when absent; a value that is not a JSON string reads null.
                       'started_at', CASE WHEN jsonb_typeof(a.value->'started_at') = 'string' THEN a.value->'started_at' END,
                       'ends_at', CASE WHEN jsonb_typeof(a.value->'ends_at') = 'string' THEN a.value->'ends_at' END,
                       'done_at', CASE WHEN jsonb_typeof(a.value->'done_at') = 'string' THEN a.value->'done_at' END,
                       'robot_stall_id', a.value->>'robot_stall_id',
                       -- 0818: the fast-charger post a car was sent to for a cabin stop (0817), while the stop is open
                       'cabin_stop_stall_id', a.value->>'cabin_stop_stall_id')
                     ORDER BY a.ord)
                FROM jsonb_array_elements(COALESCE(n.atoms,'[]'::jsonb))
                     WITH ORDINALITY AS a(value, ord)
            ), '[]'::jsonb)
          ) AS card
            FROM ottoq_visit_needs n
           WHERE n.vehicle_id = v.id
             AND n.sim_run_id = v_run.sim_run_id
             AND n.status IN ('open','in_progress')
           ORDER BY n.created_at DESC
           LIMIT 1
        ) vn ON TRUE
        WHERE v.category = 'autonomous' AND v.home_depot_id = v_depot
      ), '[]'::jsonb)
    ),

    -- Live stall status only (geometry comes from layout, cached once)
    -- 0011-TETHER: 'tethered' is what lets the cockpit draw a CONNECTED CABLE. The car is
    -- no longer charging and no longer points at the stall, so without this flag the
    -- renderer has nothing to distinguish "robot still mated" from "stall simply busy".
    -- 'tether_until' is the sim-clock demate deadline, so the arm retract can be animated
    -- against the same clock the legs use. The LEFT JOIN is filtered on v_clock, so an
    -- expired tether reads as false even in the beat before the sweep clears it.
    -- The status filter gains an OR: a tethered stall must stay in the payload even if
    -- something flips its status to 'available' mid-window, or the cable would vanish.
    'stalls_status', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', st.id,
        -- 0612: a stall whose charger is Faulted reads 'faulted' until the drawn repair ends, so the twin draws it down
        -- and its assignment pool drops it. The engine's own candidate source refuses it already (0372).
        'status', CASE WHEN oc.station_state = 'Faulted' THEN 'faulted' ELSE st.status::text END,
        'vehicle_id', st.current_vehicle_id,
        'charger_state', oc.station_state,
        'fault_code', CASE WHEN oc.station_state = 'Faulted' THEN oc.last_fault_code END,
        'fault_until', CASE WHEN oc.station_state = 'Faulted' THEN oc.station_state_changed_at
                              + ((oc.last_fault_payload ->> 'repair_minutes')::numeric || ' minutes')::interval END,
        -- WHO the stall is held for, so the renderer can drive the car to the
        -- stall OTTO-Q actually chose instead of picking one itself. Without
        -- this the cockpit knew only that a stall was 'reserved' and fell back
        -- to its own nearest-the-gate pool, which is the south perimeter — so a
        -- car parked on the ring while a short-term spot sat held for it.
        -- Scoped to LIVE reservations against the SIM clock, which is the clock
        -- ottoq_reserve_stall stamps the expiry in. An expired hold is not an
        -- instruction.
        'reserved_by', CASE WHEN st.reservation_expires_at IS NULL
                                OR st.reservation_expires_at > v_clock
                           THEN st.reserved_by END,
        'reserved_until', st.reservation_expires_at,
        'tethered', (tv.id IS NOT NULL),
        'tether_until', tv.robotic_tether_until,
        -- WHICH WAY the robot is going, and where it has got to. 'tethered' alone
        -- cannot distinguish an arm reaching in from an arm pulling out, and the
        -- renderer has to animate those in opposite directions.
        'tether_direction', tv.robotic_tether_direction,
        'tether_phase', tv.robotic_tether_phase
      ))
      FROM stalls st
      LEFT JOIN public.ottoq_ocpp_chargers oc ON oc.charger_id = st.ocpp_charger_id   -- 0612
      LEFT JOIN vehicles tv
        ON tv.robotic_tether_stall_id = st.id
       AND tv.robotic_tether_until IS NOT NULL
       AND tv.robotic_tether_until > v_clock
      WHERE st.depot_id = v_depot
        AND (st.status::text <> 'available'       -- only occupied/charging/faulted (light payload)
             OR oc.station_state = 'Faulted'      -- 0612: ...plus any stall whose charger is down
             OR tv.id IS NOT NULL                 -- ...plus any stall a robot is still holding
             OR (st.reserved_by IS NOT NULL       -- ...plus any stall HELD for an inbound car,
                 AND (st.reservation_expires_at IS NULL
                      OR st.reservation_expires_at > v_clock)))  -- which is usually still 'available'
    ), '[]'::jsonb),

    'energy', (
      SELECT jsonb_build_object(
        'grid_import_kw', se.grid_import_kw, 'grid_export_kw', se.grid_export_kw,
        'solar_kw', se.solar_generation_kw, 'bess_output_kw', se.bess_output_kw,
        'ev_charging_kw', se.total_ev_charging_kw, 'building_kw', se.building_load_kw,
        'peak_15min_kw', se.peak_demand_kw_15min,
        'tariff', se.current_tariff_label, 'rate_per_kwh', se.current_rate_per_kwh,
        'at', se.timestamp
      )
      FROM site_energy_snapshots se WHERE se.depot_id = v_depot
        AND se.sim_run_id = v_run.sim_run_id
        AND se.timestamp <= v_clock
        AND se.timestamp >= v_run.sim_clock_start   -- scope to THIS run's sim-time window
      ORDER BY se.timestamp DESC LIMIT 1
    ),

    'bess', (
      SELECT jsonb_build_object(
        'soc_pct', b.current_soc_pct, 'power_kw', b.current_power_kw,
        'state', b.current_state, 'temp_c', b.current_temperature_c,
        'soh_pct', b.current_soh_pct
      )
      FROM ottoq_bess_units b WHERE b.depot_id = v_depot LIMIT 1
    ),

    'weather', (
      SELECT jsonb_build_object(
        'temp_c', w.ambient_temp_c, 'cloud_pct', w.cloud_cover_pct,
        'conditions', w.conditions_label, 'precip', w.precip_state,
        'ghi_wm2', w.ghi_wm2, 'wind_kmh', w.wind_speed_kmh,
        'solar_elev_deg', w.solar_elevation_deg, 'at', w.sim_clock_at,
        'humidity_pct', w.relative_humidity_pct
      )
      FROM ottoq_weather_snapshots w WHERE w.sim_run_id = p_sim_run_id
      ORDER BY w.sim_clock_at DESC, w.snapshot_id DESC  /* 0134 */ LIMIT 1
    ),

    'grid', (
      SELECT jsonb_build_object(
        'lmp_usd_mwh', g.lmp_usd_per_mwh, 'tariff', g.current_tariff_label,
        'carbon_gco2_kwh', g.carbon_intensity_gco2_per_kwh,
        'voltage_status', g.voltage_status, 'frequency_hz', g.frequency_hz,
        'reserve_margin_pct', g.reserve_margin_pct,
        'dr_active', (g.active_dr_call_id IS NOT NULL),
        'dr_cap_kw', g.dr_required_load_cap_kw, 'at', g.sim_clock_at
      )
      FROM ottoq_grid_snapshots g WHERE g.sim_run_id = p_sim_run_id
      ORDER BY g.sim_clock_at DESC LIMIT 1
    ),

    'counters', jsonb_build_object(
      'dispatches_active', (SELECT COUNT(*) FROM ottoq_vehicle_dispatches
                             WHERE sim_run_id = p_sim_run_id AND status IN ('active','returning')),
      'dispatches_total',  (SELECT COUNT(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id = p_sim_run_id),
      'telemetry_packets', (SELECT COUNT(*) FROM ottoq_telemetry_packets WHERE sim_run_id = p_sim_run_id),
      'charge_sessions',   (SELECT COUNT(*) FROM ocpp_sessions cs WHERE cs.sim_run_id = p_sim_run_id),
      'events_total',      (SELECT COUNT(*) FROM ottoq_events WHERE sim_run_id = p_sim_run_id),
      'open_incidents',    (SELECT COUNT(*) FROM ottoq_vehicle_incidents
                             WHERE sim_run_id = p_sim_run_id AND resolution_status = 'open')
    ),

    'recent_events', COALESCE((
      SELECT jsonb_agg(e) FROM (
        SELECT jsonb_build_object(
          'type', event_type, 'severity', severity,
          'at', occurred_at, 'entity', entity_type,
          'payload', payload
        ) AS e
        FROM ottoq_events
        WHERE sim_run_id = p_sim_run_id
          AND event_type NOT IN (
            'twin.bess_dispatch','twin.weather_tick','twin.solar_tick','twin.grid_tick',
            'twin.sim_tick_advanced','twin.telemetry_emitted','twin.bess_soh_degradation'
          )
        ORDER BY occurred_at DESC LIMIT 15
      ) sub
    ), '[]'::jsonb),

    -- THE ARM CONTRACT. armStateMachine.ts in ottoyarddepot-sim used to DEFINE
    -- these numbers; it now READS them here, so retuning the arm is one edit to
    -- ottoq_policy_params and both worlds move together. demate_seconds is what
    -- OTTO-Q reserves the plug for; connect_seconds is the inbound mate window.
    -- SCALE AND UNITS, so a renderer never has to guess them. See
    -- the_site_geometry_contract_has_one_home.
    'geometry', public.ottoq_site_geometry(p_sim_run_id),
    -- 0850: whether the charging halls' stall doors work or stand open (the twin's weather decides; the yard draws)
    'hall_doors', public.ottoq_hall_doors(p_sim_run_id),
    -- 0864: each service bay's wheel walls: the sets OTTO-Q holds there and the cell each stands in (the yard draws)
    'wheel_walls', public.ottoq_wheel_walls_state(p_sim_run_id),
    'arm', jsonb_build_object(
      'timings', public.ottoq_arm_timings(p_sim_run_id),
      -- REGISTRATION ACCURACY. Millimetres between where the arm believed the
      -- inlet was and where it actually was, and how often that was close
      -- enough on the first reach. Empty reads as "nothing measured", never as
      -- a perfect score.
      'accuracy', twin.ottoq_arm_accuracy(p_sim_run_id),
      -- THE INBOUND HALF, which the cockpit could not see at all before: the arm
      -- reaching, aligning, inserting and latching, plus any retry it is on.
      -- Open cycles only — a closed one is history and belongs in the event log.
      'cycles', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'cycle_id', ac.cycle_id, 'stall_id', ac.stall_id, 'vehicle_id', ac.vehicle_id,
          'direction', ac.direction, 'phase', ac.phase,
          'phase_deadline', ac.phase_deadline, 'started_at', ac.started_at,
          'retry_count', ac.retry_count))
          FROM twin.arm_cycles ac
         WHERE ac.sim_run_id = p_sim_run_id AND ac.ended_at IS NULL
      ), '[]'::jsonb)),

    'variability', COALESCE((
      SELECT knobs FROM ottoq_variability_profiles WHERE sim_run_id = p_sim_run_id
    ), '{}'::jsonb)

  ) INTO v_out;

  RETURN v_out;
END;
$function$

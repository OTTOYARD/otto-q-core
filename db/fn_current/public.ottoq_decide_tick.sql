-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (c4695e811738a7e6e96d06ee99ebd168)
-- md5 at capture: c4695e811738a7e6e96d06ee99ebd168
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_decide_tick'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_decide_tick(p_sim_run_id uuid)
 RETURNS ottoq_decide_tick_result
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_depot uuid; v_clock timestamptz; v_tick bigint; v_snapshot_id uuid;
  v_seat int; /* 0261 */
  v_ao_order jsonb := '{}'::jsonb; v_ao_on boolean := false; v_ao_pin numeric := 90; v_ao_mode text := 'none';  /* 0614 */
  v_ao_kpos jsonb := '{}'::jsonb; v_ao_order_id bigint; v_ao_wait numeric;                                       /* 0614 */
  v_ok jsonb := '{}'::jsonb;                                                                                     /* 0642 */
  v_stay_by_work boolean := false;                                                                  /* 0878 */
  v_bay_first boolean := false;                                                                     /* 0891 */
  v_step_batch int := 40;                                                                           /* 0892 */
  v_open_shop boolean := false;                                                                     /* 0782 (G502) */
  v_req RECORD; v_ctx jsonb; v_proposal jsonb; v_action jsonb;
  v_blocks int; v_block_codes text[]; v_rule_rows jsonb; v_disarm jsonb;
  v_outcome text; v_over boolean; v_safe boolean;
  v_t0 timestamptz; v_prop_ms int; v_shield_ms int; v_enact_ms int;
  v_built int := 0; v_enacted int := 0; v_overc int := 0; v_deferred int := 0; v_errored int := 0; v_disn int := 0;
  v_bess RECORD; v_energy RECORD;
  v_total_fleet int; v_curr_deployed int; v_target_pct numeric; v_demand_target int; v_deploy_budget int;
  v_charge_cap_kw numeric; v_ev_committed_kw numeric := 0; v_stage_stall uuid;
  v_charge_leg RECORD; v_bkg uuid;
  v_cmd_id uuid; v_cmd_status text; v_cmd_code text; v_cmd_detail text; /* 0493 */
  v_stage_leg_id uuid; v_stage_until timestamptz;
  v_bay_leg_id uuid; v_bay_leg_type text; v_bay_dur interval; v_bay_until timestamptz;
  v_bay_bkg uuid; v_bay_purpose text;
  -- P1 (needs-card space routing)
  v_need RECORD; v_space jsonb;
  v_wash_phys int; v_svc_phys int; v_wash_open int; v_svc_open int;
  -- 0003 (bay work recovery): resumption budget per lane per tick.
  v_res_share numeric; v_wash_res_cap int; v_svc_res_cap int;
  v_wash_res_used int := 0; v_svc_res_used int := 0;
BEGIN
  SELECT depot_id, sim_clock_current, tick_count INTO v_depot, v_clock, v_tick
    FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF v_depot IS NULL THEN RETURN ROW(0,NULL,0,0,0,0,0,0,0)::ottoq_decide_tick_result; END IF;
  v_snapshot_id := ottoq_capture_decision_snapshot(p_sim_run_id, v_tick, v_depot, v_clock);
  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */
  v_step_batch := GREATEST(40, COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_step_batch', 40), 40))::int;   /* 0892 */
  v_bay_first := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_before_charge', 0), 0) >= 1
                 AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) >= 1;    /* 0891: only together */
  v_stay_by_work := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'service_bay_stay_by_work', 0), 0) >= 1;   /* 0878 */

  -- 0895: the mark on the cars that are repaired before they charge, right for this tick (nothing to do while repair_before_charge is 0). Never the tick's failure
  BEGIN
    PERFORM public.ottoq_mark_repair_before_charge(p_sim_run_id, v_depot);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING '0895 marks of cars that are repaired before they charge: % %', SQLSTATE, SQLERRM;
  END;

  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
  -- back to staged_awaiting_service and never clears stalls.current_vehicle_id or
  -- vehicles.current_stall_id; nothing else clears a bay either. Physical bay occupancy is
  -- switched ON below, so without this sweep the 3 wash / 2 service bays would fill and
  -- NEVER free - a permanent depot deadlock after five vehicles. Release-only: this call can
  -- free a space but can never claim one, and it never touches dcfc/l2 stalls.
  -- BOOKING LIFECYCLE. Promote held -> active for every booking whose vehicle is now
  -- physically standing on its stall, BEFORE the release sweep below. This is what gives
  -- 'active' a meaning, and what lets the sweep close a REAL occupancy as 'done' (with its
  -- window truncated to the true end) instead of lumping it in with forward reservations
  -- that nobody ever used. Release-only and non-fatal, like the sweep itself.
  PERFORM ottoq.ottoq_activate_present_bookings(p_sim_run_id, v_clock);

  -- HONOUR OR RE-PLAN, NEVER LET IT ROT (2026-08-02). Runs BEFORE the release sweep on
  -- purpose: a bay reservation whose vehicle is still bolted to a charger is slid forward
  -- to when the car can actually be there, so the sweep below never sees it as a no-show.
  -- Bounded defers + explicit give-up: it can free a window or move one, never claim one.
  PERFORM ottoq.ottoq_reconcile_bay_reservations(p_sim_run_id, v_depot, v_clock);

  PERFORM ottoq.ottoq_release_vacated_spaces(p_sim_run_id, v_depot, v_clock);

  -- NO BAY ENTRY WITHOUT A BOOKING. twin.ottoq_sim_advance_service_flow STEP 2 admits
  -- vehicles into wash/detail/service bays on STAFF capacity and claims no stall at all,
  -- so those occupancies were invisible to the forward calendar -- which is how 22
  -- vehicles came to be "in" 2 physical service bays. OTTO-Q reconciles here: book what
  -- is physically there, in place, against a real stall. Release-only for chargers,
  -- non-fatal, and it never moves a vehicle that is already standing in a real bay.
  PERFORM ottoq.ottoq_bind_unbooked_bay_occupants(p_sim_run_id, v_depot, v_clock);

  SELECT lmp_usd_per_mwh INTO v_energy FROM ottoq_grid_snapshots WHERE sim_run_id=p_sim_run_id ORDER BY sim_clock_at DESC LIMIT 1;

  -- (1) ENERGY / BESS
  FOR v_bess IN SELECT bess_id, current_soc_pct FROM ottoq_bess_units WHERE depot_id = v_depot ORDER BY bess_id   /* 0054: run-stable cursor order */ LOOP
    v_built := v_built + 1; v_t0 := clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := jsonb_build_object('depot_id',v_depot,'now_ts',v_clock,'sim_run_id',p_sim_run_id,  /* 0136 */'bess_id',v_bess.bess_id,
              'bess_soc_pct',v_bess.current_soc_pct,'lmp_usd_mwh',COALESCE(v_energy.lmp_usd_per_mwh,40));
    v_proposal := ottoq_l2_propose_bess(v_bess.bess_id, v_depot, v_ctx);
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN
      v_deferred := v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'bess_dispatch','bess',v_bess.bess_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE;
    END IF;
    v_ctx := v_ctx || jsonb_build_object('requested_kw', v_proposal->>'requested_kw', 'action', v_proposal->>'action');
    v_t0 := clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('bess_dispatch','bess',v_bess.bess_id,v_ctx,NULL,v_depot);
    v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_bess(v_bess.bess_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1; END IF;
    v_t0 := clock_timestamp();
    IF v_outcome='enacted' THEN PERFORM ottoq_apply_bess_setpoint(v_bess.bess_id, (v_action->>'requested_kw')::numeric, 250, v_clock); END IF;
    v_enact_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'bess_dispatch','bess_dispatch','bess',v_bess.bess_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- (2) DEPLOY-READINESS
  SELECT COUNT(*) INTO v_total_fleet FROM vehicles WHERE category='autonomous' AND home_depot_id=v_depot;
  SELECT COUNT(*) INTO v_curr_deployed FROM vehicles
    WHERE category='autonomous' AND home_depot_id=v_depot AND current_state IN ('deployed','en_route_to_deployment');
  SELECT COALESCE((s.fleet_overrides->>'target_deployed_fraction')::numeric, 0.55) INTO v_target_pct
    FROM ottoq_sim_runs r LEFT JOIN ottoq_sim_scenarios s ON s.scenario_code = COALESCE(r.scenario_code,'normal_day')
   WHERE r.sim_run_id = p_sim_run_id;
  v_demand_target := FLOOR(v_total_fleet * ottoq_deploy_target_fraction(EXTRACT(HOUR FROM (v_clock AT TIME ZONE 'America/Chicago'))::int, public.ottoq_deploy_peak_fraction(p_sim_run_id) /* 0434: the dispatcher's resolution, not this function's 0.55 */));
  v_deploy_budget := GREATEST(v_demand_target - v_curr_deployed, 0);

  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='staged_for_departure'
       AND public.ottoq_departure_clear(v.id, p_sim_run_id, v_clock, true)   /* 0543 (CLAUDE.md rule 9) */
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
             WHERE vn.vehicle_id = v.id AND (vn.sim_run_id = p_sim_run_id OR vn.sim_run_id IS NULL) AND vn.status IN ('open','in_progress')
               AND ((a->>'svc' = 'software_update' AND COALESCE(a->>'status','pending') = 'in_progress')
                 OR (COALESCE((a->>'must_do')::boolean,false) AND a->>'svc' <> 'readiness_check'
                     AND COALESCE(a->>'status','pending') IN ('pending','in_progress'))))
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn2 WHERE vn2.vehicle_id = v.id
             AND vn2.status IN ('open','in_progress') AND COALESCE(vn2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */ AND vn2.urgency = 'overnight_hold'
             AND vn2.dispatch_due_at IS NOT NULL AND vn2.dispatch_due_at > v_clock)
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn3, jsonb_array_elements(vn3.atoms) a3
             WHERE vn3.vehicle_id = v.id AND vn3.status IN ('open','in_progress') AND COALESCE(vn3.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
               AND COALESCE((a3->>'requires_tech_greenlight')::boolean,false)
               AND NOT EXISTS (SELECT 1 FROM ottoq_ops_approvals ap
                     WHERE ap.vehicle_id = v.id AND ap.approval_type = 'tech_greenlight'
                       AND ap.status = 'approved' AND ap.created_at >= vn3.created_at))
       AND NOT EXISTS (SELECT 1 FROM ottoq_decisions d
             WHERE d.sim_run_id = p_sim_run_id
               AND d.entity_id = v.id
               AND d.action_context = 'redeployment'
               AND d.outcome_status = 'enacted'
               AND d.sim_clock >= COALESCE(v.last_state_change, '-infinity'::timestamptz))
     ORDER BY v.current_soc DESC, v.id LIMIT GREATEST(v_deploy_budget,0)
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('redeployment','vehicle',v_req.vehicle_id,v_depot,v_clock);
    -- A1: cuOpt/Nemotron may propose the redeploy; heuristic is the safe fallback.
    v_proposal := COALESCE(
      ottoq_l2_external_proposal(p_sim_run_id, 'redeployment', 'vehicle', v_req.vehicle_id),
      ottoq_l2_propose_deploy(v_req.vehicle_id, v_depot, v_ctx));
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'redeployment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE; END IF;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('redeployment','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_deploy(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      -- BRAIN/TWIN SEPARATION: OTTO-Q does NOT mutate vehicle state. It emits the
      -- command below; ottoq_sim_dispatch_vehicle (twin) performs the transition
      -- atomically with the dispatch record. Writing 'en_route_to_deployment'
      -- here created a limbo the rate-limited twin could not drain (task #169).
      -- (0075) The 'dispatch' command was a NO-OP: confirm_commands has no 'dispatch' verb and
      -- nothing consumes it. The twin dispatches via ottoq_sim_auto_dispatch_tick, which ranks by
      -- ottoq_brain_deploy_rank (reading THIS decision). Emitting it 965x against 91 real
      -- dispatches corrupted the audit ledger. The decision row below IS the deploy signal.
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,deploy_readiness,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'redeployment','redeployment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,CASE WHEN v_outcome='enacted' THEN 'ready' ELSE 'held' END,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- P0 (2026-08-03): A REOPENED NEED IS A FIRST-CLASS DEMAND.
  -- ottoq.ottoq_readmit_resumed_visits was unreachable: its emergency_staged /
  -- retrieved_staged pair is produced ONLY by tow retrieval, whose dwell gate compares a
  -- REAL-clock last_state_change (clobbered by the BEFORE UPDATE trigger) against the SIM
  -- clock and is therefore never true. This stage is keyed on the NEED instead, so a
  -- cut-short charge competes for a plug in the SAME tick, through the SAME intake
  -- cursors below, as a fresh arrival. Self-silencing; can never abort the tick.
  PERFORM ottoq.ottoq_readmit_reopened_needs(p_sim_run_id, v_depot, v_clock);

  -- (2c) 0817 CABIN STOPS, the housekeeping and the cars that have waited the floor (public.ottoq_cabin_post_stops)
  IF public.ottoq_wash_bay_exterior_only(p_sim_run_id) THEN
    BEGIN
      PERFORM public.ottoq_cabin_post_stops(p_sim_run_id, v_depot, v_clock, v_tick, v_snapshot_id, true);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0817 cabin stops (floor): % %', SQLSTATE, SQLERRM;
    END;
  END IF;

  -- (3) STALL ASSIGNMENT
  -- P2 RIGHT OF FIRST REFUSAL (2026-08-02). Advance the cuOpt deferral
  -- ledger EXACTLY ONCE per decide tick, before the candidate cursor is opened.
  -- roll() step 1 releases every vehicle that a PREVIOUS tick held, so a hold can
  -- never span two consecutive decide ticks; step 2 then consumes this tick's
  -- freshly armed rows. roll() swallows its own errors: if the ledger is broken
  -- the engine simply behaves exactly as it did before this change.
  PERFORM public.ottoq_cuopt_defer_roll(p_sim_run_id, v_tick);
  v_charge_cap_kw := public.ottoq_ev_charge_allowance_kw(p_sim_run_id, v_depot, v_clock);  /* 0132; 0433: the cap is on grid import, so a DR call admits cap - building + solar + sustainable BESS */
  IF v_charge_cap_kw IS NOT NULL THEN
    IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'site_cap_gate_metered', 0), 0) >= 1 THEN
      /* 0727: a charge under way counts at the power its charger last metered (the field the site meter sums); a car
         not yet metered, at the band estimate below, as before. */
      SELECT COALESCE(SUM(COALESCE((cs.last_meter_value->>'power_kw')::numeric,
               LEAST(COALESCE(st.connector_max_kw,50), COALESCE(vv.inlet_max_kw,250)) * CASE WHEN COALESCE(st.connector_max_kw,50)<=50 THEN 1.0 WHEN COALESCE(vv.current_soc,50)<55 THEN 0.85 WHEN COALESCE(vv.current_soc,50)<75 THEN 0.55 ELSE 0.30 END)),0) INTO v_ev_committed_kw
        FROM vehicles vv JOIN stalls st ON st.id = vv.current_stall_id
        LEFT JOIN ocpp_sessions cs ON cs.stall_id = st.id AND cs.status = 'active' AND cs.vehicle_id = vv.id
       WHERE vv.home_depot_id = v_depot AND vv.current_state IN ('charging_dcfc','charging_l2');
    ELSE
    SELECT COALESCE(SUM(LEAST(COALESCE(st.connector_max_kw,50), COALESCE(vv.inlet_max_kw,250)) * CASE WHEN COALESCE(st.connector_max_kw,50)<=50 THEN 1.0 WHEN COALESCE(vv.current_soc,50)<55 THEN 0.85 WHEN COALESCE(vv.current_soc,50)<75 THEN 0.55 ELSE 0.30 END),0) INTO v_ev_committed_kw
      FROM vehicles vv JOIN stalls st ON st.id = vv.current_stall_id
     WHERE vv.home_depot_id = v_depot AND vv.current_state IN ('charging_dcfc','charging_l2');
    END IF;
  END IF;

  /* 0614: THE AGENT'S CHARGE ORDER, READ ONCE PER TICK. OTTO-Q's seat only, and only when this run's
     agent_charge_order dial is 1 and the agent's latest accepted order is younger than its ttl. Without one every
     variable keeps its default and the cursor's ORDER BY below is the one before 0614, key for key. A failure here is
     swallowed: the tick seats cars in the kernel's own order. */
  IF v_seat = 0 THEN
    BEGIN
      IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order', 0), 0) >= 1 THEN
        v_ao_order := COALESCE(public.ottoq_agent_charge_order_live(p_sim_run_id, v_tick), '{}'::jsonb);
        v_ao_on := (v_ao_order <> '{}'::jsonb);
        IF v_ao_on THEN
          v_ao_pin := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_pin_wait_min', 90), 90);
          v_ao_mode := COALESCE(public.ottoq_agent_charge_order_mode(p_sim_run_id, v_depot, v_clock), 'none');
          SELECT max((e.value ->> 'order_id')::bigint) INTO v_ao_order_id FROM jsonb_each(v_ao_order) e;
          SELECT COALESCE(jsonb_object_agg(k.vehicle_id::text, k.kernel_pos), '{}'::jsonb) INTO v_ao_kpos
            FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, v_depot, v_clock) k;
        END IF;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0614 agent charge order read: % %', SQLSTATE, SQLERRM;
      v_ao_order := '{}'::jsonb; v_ao_on := false; v_ao_mode := 'none'; v_ao_kpos := '{}'::jsonb; v_ao_order_id := NULL;
    END;
  END IF;

  /* 0642 (G384): OTTO-Q's seat's own two keys after the agent's, read once per tick (ottoq_charge_order_keys):
     {car: [floor_key, minutes_key]}. Every other seat, the dials at 0, and a failure here leave it empty, and the
     cursor's ORDER BY is the one before 0642, key for key. */
  IF v_seat = 0 THEN
    BEGIN
      /* 0781 (G501): and, with charge_order_exit_first at 1, each car's exit key, its turn in the bays and its place in
         the line with its owner's exchange made: {car: [floor_key, minutes_key, exit_key, bay_eta_min, exit_rank]}. At
         0 every rank is NULL and each car carries 0642's two keys, as before. */
      SELECT COALESCE(jsonb_object_agg(k.vehicle_id::text,
               CASE WHEN k.exit_rank IS NULL THEN jsonb_build_array(k.floor_key, k.minutes_key)
                    ELSE jsonb_build_array(k.floor_key, k.minutes_key, k.exit_key, k.bay_eta_min, k.exit_rank) END),
               '{}'::jsonb)
        INTO v_ok
        FROM public.ottoq_charge_order_keys(p_sim_run_id, v_depot, v_clock) k
       WHERE k.floor_key IS NOT NULL OR k.minutes_key IS NOT NULL OR k.exit_rank IS NOT NULL;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0642 charge order keys: % %', SQLSTATE, SQLERRM;
      v_ok := '{}'::jsonb;
    END;
  END IF;

  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id, v.config AS ao_config, v.last_state_change AS ao_lsc
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       -- P2 RIGHT OF FIRST REFUSAL (2026-08-02). Hold this vehicle out of the local
       -- greedy path for EXACTLY ONE decide tick while a cuOpt solve is in flight,
       -- so the optimizer's answer is not pre-empted by the stall it was solving for.
       -- ottoq_cuopt_defer_hold is READ-ONLY and goes FALSE the moment a usable
       -- proposal exists for this vehicle (right of FIRST REFUSAL, not veto) -- the
       -- vehicle then enters the cursor normally and the proposal is ENACTED here.
       -- It also goes FALSE unconditionally on the next decide tick. No vehicle can
       -- starve: see public.ottoq_cuopt_defer_roll / _arm.
       AND NOT public.ottoq_cuopt_defer_hold(p_sim_run_id, v.id, v_tick)
       -- 0557 (G291, CLAUDE.md rule 9): a car with an open vehicle fault is repaired before it charges. It waits in
       -- staging for the service bay, and this cursor reads a staged car by where it is parked, not what it waits for.
       AND NOT public.ottoq_vehicle_fault_open(v.config)
       AND (v.current_state = 'arrived_at_gate'
            OR (v.current_state = 'staged_awaiting_service' AND EXISTS (
                 SELECT 1 FROM stalls s2
                   JOIN ottoq_ocpp_chargers c2 ON c2.charger_id = s2.ocpp_charger_id
                  WHERE s2.depot_id = v_depot
                    AND s2.stall_type::text IN ('dcfc','l2')
                    AND s2.current_vehicle_id IS NULL
                    AND c2.station_state = 'Available'
                    AND (s2.reserved_by IS NULL OR s2.reserved_by = v.id
                         OR s2.reservation_expires_at <= v_clock))))
       -- 0493 (G210): the deriver's charge rule, below the visit target minus 1 (ottoq_derive_visit_needs and
       -- ottoq_reassess_charge_needs). At the target minus 1 the gate intake (3b) took the car as needing no charge
       -- while this cursor sent it to a charger, in the same tick.
       AND v.current_soc < COALESCE((SELECT vn.target_soc FROM ottoq_visit_needs vn
              WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0123 */
              ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), public.ottoq_default_target_soc()) - 1
     ORDER BY COALESCE((SELECT vn.urgency = 'immediate_dispatch' FROM ottoq_visit_needs vn
                 WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0123 */
                 ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), false) DESC,
              /* 0614: under a live agent charge order, a car that has waited the pin or longer goes first, in the
                 kernel's own order (the keys below); then the cars the agent ranked, in its order, the ones named for
                 the kind of charger free now first; then every other car, in the kernel's own order. Both keys are
                 NULL for every car without a live order, so they sort nothing. */
              CASE WHEN v_ao_on THEN public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id) >= v_ao_pin END DESC NULLS LAST,
              CASE WHEN v_ao_on AND public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id) < v_ao_pin
                   THEN public.ottoq_agent_charge_order_key(v_ao_order, v.id, v_ao_mode) END ASC NULLS LAST,
              /* 0546 (G271): a car with no open visit is not an immediate dispatch. As NULL it sorted, NULLS LAST,
                 after every car with a visit whatever it had waited: the boot cars G271 found at 91-98%. */
              /* 0261: under a baseline seat the queue order IS the policy: fifo by
                 arrival, greedy by depletion. Both keys are NULL for seat 0 and sort
                 nothing; the immediate_dispatch key above stays first for every seat. */
              CASE WHEN v_seat = 1 THEN v.last_state_change END ASC NULLS FIRST,
              CASE WHEN v_seat = 2 THEN v.current_soc END ASC,
              /* 0642 (G384): OTTO-Q's seat, after the agent's keys: a car that has waited charge_wait_floor_min (90)
                 or longer goes ahead of every car that has not, the longest wait first; then the highest response
                 ratio in minutes of charge, (minutes waited + minutes its charge takes) / minutes its charge takes.
                 Both NULL for every car on a baseline seat or with the dials at 0, and 0545's ratio below orders the
                 line as before; below the floor 0545's ratio breaks only the minutes' ties. */
              /* 0781 (G501): with charge_order_exit_first at 1, each car's place in the kernel's line
                 (ottoq_charge_order_keys' exit_rank): the order below, with each owner's cars below the floor and not
                 immediate reordered among the places that owner's cars hold, its cars whose charge is their exit first.
                 The floor and minutes after it then sort nothing. NULL for every car at 0: 0642's order. */
              (v_ok -> v.id::text ->> 4)::numeric ASC NULLS LAST,
              (v_ok -> v.id::text ->> 0)::numeric DESC NULLS LAST,
              (v_ok -> v.id::text ->> 1)::numeric DESC NULLS LAST,
              /* 0545 (G271, CLAUDE.md rule 9): OTTO-Q's seat takes the highest response ratio first, (minutes
                 waited in this state + points to charge) / points to charge. Lowest charge first starved a car that
                 needed only a top-off to 100%, which rule 9 keeps until it is full: nine cars sat the whole day at
                 91-98% on 9eab647f. The ratio rises for every car the longer it waits, so none starves. NULL for
                 the baseline seats, which keep their own keys above. */
              CASE WHEN v_seat = 0 THEN
                /* 0551 (G279): the wait is the car's whole wait in this run's episode, public.ottoq_charge_wait_min:
                   the minutes in its current waiting state plus those it banked earlier. A charger fault, or a move
                   from the gate to staging or to a bay, used to restart it at zero. */
                (public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id)
                 + GREATEST(public.ottoq_effective_target_soc_at(v.id, v_clock) - v.current_soc, 1))
                / GREATEST(public.ottoq_effective_target_soc_at(v.id, v_clock) - v.current_soc, 1)
              END DESC NULLS LAST,
              v.current_soc ASC, v.id
     -- charging_staff gate: general techs plug in / unplug and do the interior
     -- clean at the stall, so STAFF (not stalls) cap how many cars can be on
     -- charge at once. Neutral staffing (cap >= the 45 physical charge stalls)
     -- leaves the cursor unbounded, so this is a no-op until the knob moves.
     LIMIT (CASE
              WHEN ottoq_sim_lane_capacity(p_sim_run_id, 'charging_staff', 45) >= 45
                THEN 2147483647
              ELSE GREATEST(0,
                     ottoq_sim_lane_capacity(p_sim_run_id, 'charging_staff', 45)
                     - (SELECT count(*) FROM vehicles vc
                         WHERE vc.home_depot_id = v_depot
                           AND vc.current_state IN ('charging_dcfc','charging_l2')))
            END)
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('stall_assignment','vehicle',v_req.vehicle_id,v_depot,v_clock);
    IF v_ok ? v_req.vehicle_id::text THEN  /* 0642: the keys this car was served by, for the record */
      v_ctx := v_ctx || jsonb_build_object('charge_order', jsonb_build_object(
                 'floor_key', v_ok -> v_req.vehicle_id::text -> 0, 'minutes_key', v_ok -> v_req.vehicle_id::text -> 1));
    END IF;
    IF v_ok -> v_req.vehicle_id::text ->> 4 IS NOT NULL THEN   /* 0781 (G501): its exit key, its turn in the bays, its place */
      v_ctx := jsonb_set(v_ctx, '{charge_order}', (v_ctx -> 'charge_order')
                 || jsonb_build_object('exit_key', v_ok -> v_req.vehicle_id::text -> 2,
                                       'bay_eta_min', v_ok -> v_req.vehicle_id::text -> 3,
                                       'exit_rank', v_ok -> v_req.vehicle_id::text -> 4));
    END IF;
    IF v_ao_on THEN  /* 0614: the order this seat is made under, for the stall pick and for the record */
      v_ao_wait := public.ottoq_charge_wait_min(v_req.ao_config, v_req.ao_lsc, v_clock, p_sim_run_id);
      v_ctx := v_ctx || jsonb_build_object('agent_charge_order', jsonb_build_object(
                 'order_id', v_ao_order_id,
                 'rank', v_ao_order -> v_req.vehicle_id::text -> 'rank',
                 'kind', v_ao_order -> v_req.vehicle_id::text ->> 'kind',
                 'mode', v_ao_mode,
                 'pinned', COALESCE(v_ao_wait >= v_ao_pin, false),
                 'wait_min', round(v_ao_wait, 1),
                 'kernel_pos', v_ao_kpos -> v_req.vehicle_id::text));
    END IF;
    /* 0891: with service_bay_before_charge on, a car that needs a service bay and finds one empty takes it, and charges after */
    IF v_bay_first AND public.ottoq_takes_empty_service_bay_first(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock) THEN
      v_proposal := jsonb_build_object('abstain', true, 'reason', 'takes_an_empty_service_bay_before_its_charge');
    ELSE
      v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
    END IF;
    /* 0820: a car with a charge and a cabin clean to do is seated only on a fast-charger post, so both are done in one
       stop (Chase, 2026-11-12). Any proposer's other answer is declined, as an abstention that says what it declined;
       the car keeps its place in the charge line. */
    IF NOT COALESCE((v_proposal->>'abstain')::boolean, false)
       AND public.ottoq_charge_needs_cleaning_post(p_sim_run_id, v_req.vehicle_id)
       AND NOT EXISTS (SELECT 1 FROM stalls sp WHERE sp.id = NULLIF(v_proposal->>'stall_id', '')::uuid
                                                 AND sp.stall_type::text = 'dcfc') THEN
      v_proposal := jsonb_build_object('abstain', true, 'reason', 'waits_for_a_fast_charger_post_for_its_cabin_clean',
                                       'declined_stall_id', v_proposal->>'stall_id',
                                       'declined_source', v_proposal->>'source');
    END IF;
    /* 0824: a car is plugged in only at a post whose arm stands on its charge-port side (Chase, 2026-11-12). Any
       proposer's other answer is declined, as an abstention that says what it declined; the car keeps its place. */
    IF NOT COALESCE((v_proposal->>'abstain')::boolean, false)
       AND NULLIF(v_proposal->>'stall_id', '') IS NOT NULL
       AND NOT public.ottoq_port_side_fits_stall(p_sim_run_id, v_req.vehicle_id, NULLIF(v_proposal->>'stall_id', '')::uuid) THEN
      /* 0825 (rule 9): the car is not made to wait for that. The kernel's own proposer offers only posts that fit
         (0824 (d)); it is asked now, and its post is taken when it has one. The abstention is left for the case
         where the kernel has no fitting post either: the car then waits for capacity and for nothing else. */
      DECLARE v_own jsonb;
      BEGIN
        v_own := public.ottoq_l2_propose_stall_assignment(v_req.vehicle_id, v_depot, v_ctx);
        IF NOT COALESCE((v_own->>'abstain')::boolean, true)
           AND NULLIF(v_own->>'stall_id', '') IS NOT NULL
           AND public.ottoq_port_side_fits_stall(p_sim_run_id, v_req.vehicle_id, NULLIF(v_own->>'stall_id', '')::uuid) THEN
          v_proposal := v_own || jsonb_build_object('replaced_stall_id', v_proposal->>'stall_id',
                                                    'replaced_source', v_proposal->>'source',
                                                    'replaced_for', 'charge_port_side');
        ELSE
          v_proposal := jsonb_build_object('abstain', true, 'reason', 'waits_for_a_post_on_its_charge_port_side',
                                           'declined_stall_id', v_proposal->>'stall_id',
                                           'declined_source', v_proposal->>'source');
        END IF;
      END;
    END IF;
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      IF (SELECT current_stall_id FROM vehicles WHERE id = v_req.vehicle_id) IS NULL THEN
        -- DOCTRINE (Chase 2026-07-28): never a gate queue; temp vs perimeter is chosen by
          -- PURPOSE and duration, not by whichever staging stall sorts first.
          DECLARE v_disp jsonb; v_hold jsonb;
          BEGIN
            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
            IF v_bay_first AND v_proposal->>'reason' = 'takes_an_empty_service_bay_before_its_charge' AND v_disp->>'action' = 'proceed_to_charge' THEN   /* 0891 */
              v_disp := jsonb_build_object('action', 'temp_stage_await_resource', 'stage_from', v_clock, 'stage_until', v_clock + interval '15 minutes');
            END IF;
            IF (v_disp->>'action') IN ('perimeter_hold','temp_stage_await_resource','temp_stage_tech_hold','quarantine') THEN
              v_hold := ottoq_book_hold_stall(
                          p_sim_run_id, v_depot, v_req.vehicle_id,
                          COALESCE((v_disp->>'stage_from')::timestamptz, v_clock),
                          COALESCE((v_disp->>'stage_until')::timestamptz, v_clock + interval '30 minutes'));
              IF COALESCE((v_hold->>'booked')::boolean, false) THEN
                SELECT b.stall_id INTO v_stage_stall
                  FROM ottoq_stall_bookings b WHERE b.booking_id = (v_hold->>'booking_id')::uuid;
                IF v_stage_stall IS NOT NULL
                   AND ottoq_reserve_stall(v_stage_stall, v_req.vehicle_id, v_clock, 900) THEN
                  -- 0039: emit command instead of direct UPDATE
                  PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'proceed_to_stall',
                          jsonb_build_object('stall_id', v_stage_stall, 'new_state', 'staged_awaiting_service'), v_clock);
                ELSE
                  -- 0471 (G203): the car is not going to this stall, so the hold is released now instead of keeping
                  -- the stall off the calendar for every other car until its window runs out.
                  UPDATE ottoq_stall_bookings
                     SET state = 'released', released_at = v_clock, release_reason = 'reserve_refused_decide_tick'
                   WHERE booking_id = (v_hold->>'booking_id')::uuid AND state = 'held';
                END IF;
              END IF;
            END IF;
          END;
      END IF;
      CONTINUE; END IF;
    v_ctx := v_ctx || jsonb_build_object('stall_id', v_proposal->>'stall_id', 'requested_kw', v_proposal->>'requested_kw');
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_stall(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal;
      /* 0132: THE SITE POWER CAP IS A CONSTRAINT, NOT A NOTE. Refuse before the stall is
         reserved and before any command is emitted, so a refusal costs nothing and still
         falls through to the decision INSERT with its own reason code. */
      IF v_charge_cap_kw IS NOT NULL
         AND public.ottoq_policy_get(p_sim_run_id, 'enforce_site_charge_cap', 1) >= 1
         AND (COALESCE(v_ev_committed_kw,0) + COALESCE((v_action->>'requested_kw')::numeric,0)) > v_charge_cap_kw THEN
        v_outcome:='deferred_site_power_cap'; v_deferred:=v_deferred+1;
      ELSIF ottoq_reserve_stall((v_action->>'stall_id')::uuid, v_req.vehicle_id, v_clock, 600) THEN
        -- 0039: old-stall cleanup handled by twin on begin_charge confirmation
        -- 0039: emit charge command instead of direct UPDATE
        v_cmd_id := ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'begin_charge',
                jsonb_build_object(
                  'stall_id', (v_action->>'stall_id')::text,
                  'stall_type', v_action->>'stall_type',
                  'new_state', CASE WHEN v_action->>'stall_type'='dcfc' THEN 'charging_dcfc' ELSE 'charging_l2' END,
                  /* 0066: folded in from the duplicate emit removed below, so this one
                     command carries everything both used to. Nothing reads requested_kw
                     off a command -- ottoq_claim_tick_kw takes the real figure from
                     v_action on the next line -- but the record keeps it. */
                  'requested_kw', v_action->>'requested_kw'
                ), v_clock);
      -- 0039: charge stall claim handled by twin on command confirmation
        -- 0493 (G226): THE EMISSION GATE'S ANSWER IS READ. The gate refuses what ottoq_validate_assignment refuses,
        -- most often a live calendar booking held by another car. Everything below used to run anyway: the decision
        -- read enacted, the kW was claimed, and ottoq_record_enacted_booking superseded the other car's booking and
        -- booked this car on a charger it was not going to (57 of 217 on busy_day/171717/48, verdict 383). A refused
        -- command now claims, starts, plans and books nothing, the reservation taken above is released, and the
        -- refusal reactor reroutes it as before.
        SELECT c.status, c.reason_code, c.reason_detail INTO v_cmd_status, v_cmd_code, v_cmd_detail
          FROM public.ottoq_vehicle_commands c WHERE c.command_id = v_cmd_id;
        IF v_cmd_status = 'refused' THEN
          UPDATE public.stalls
             SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
           WHERE id = (v_action->>'stall_id')::uuid AND reserved_by = v_req.vehicle_id AND current_vehicle_id IS NULL;
          v_action := jsonb_build_object('verb', 'charger_refused', 'reason', COALESCE(v_cmd_code, 'refused'),
                                         'stall_type', v_action->>'stall_type', 'refused_detail', v_cmd_detail,
                                         'command_id', v_cmd_id);
          v_outcome := 'deferred_stale_entity'; v_deferred := v_deferred + 1;
        ELSE
        PERFORM ottoq_claim_tick_kw(p_sim_run_id, v_tick, v_depot, (v_action->>'requested_kw')::numeric, v_req.vehicle_id);
        PERFORM ottoq_start_concurrent_atoms(v_req.vehicle_id, v_clock);
        PERFORM ottoq_plan_visit_itinerary(p_sim_run_id, v_req.vehicle_id, v_clock);

        -- FORWARD AVAILABILITY / P0: ENACTMENT AND CALENDAR ARE ONE ACT.
        -- Every stall assignment that reaches this line - cuopt, deterministic, greedy and
        -- reservation_honoured all return through v_action above - is now recorded on the
        -- forward calendar in THIS transaction, against the EXACT stall enacted.
        --
        -- Previously the booking sat inside "IF v_charge_leg.leg_id IS NOT NULL", and the planner
        -- emits a charge leg only when the visit-need manifest carries an svc='charge' atom. When
        -- it does not, that branch never ran: 51 enacted charge assignments, 0 charge bookings,
        -- 0% end-to-end coverage. The booking no longer depends on a planned leg existing.
        --
        -- The leg is still PREFERRED when present, for two reasons: it carries the real timed
        -- window, and stamping to_stall_id is the existing sentinel that removes the leg from both
        -- booking cursors (ottoq_book_workflow / ottoq_find_and_book_stall), suppressing the second
        -- independent stall search. The calendar still RECORDS the decision, it never re-derives it.
        SELECT l.leg_id, l.leg_type, l.planned_start_sim, l.planned_end_sim
          INTO v_charge_leg
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id  = p_sim_run_id
           AND l.vehicle_id  = v_req.vehicle_id
           AND l.status      = 'planned'
           AND l.to_stall_id IS NULL
           AND l.leg_type IN ('charge_dcfc','charge_l2')
           AND l.planned_start_sim IS NOT NULL
           AND l.planned_end_sim   IS NOT NULL
           AND l.planned_end_sim   > v_clock
         ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;

        -- p_purpose is left NULL so the purpose is derived from the stall ACTUALLY taken, not from
        -- what the planner intended. The helper supersedes phantom overlaps, is idempotent on
        -- (run, stall, vehicle, purpose, window), and can never abort this tick.
        v_bkg := ottoq.ottoq_record_enacted_booking(
                   p_sim_run_id, (v_action->>'stall_id')::uuid, v_req.vehicle_id, v_clock,
                   v_charge_leg.leg_id, v_charge_leg.planned_start_sim, v_charge_leg.planned_end_sim,
                   NULL, COALESCE(v_action->>'source','deterministic'));

        IF v_bkg IS NOT NULL AND v_charge_leg.leg_id IS NOT NULL THEN
          UPDATE public.ottoq_itinerary_legs
             SET to_stall_id = (v_action->>'stall_id')::uuid
           WHERE leg_id = v_charge_leg.leg_id;
        END IF;

        v_outcome:='enacted'; v_enacted:=v_enacted+1;
        v_ev_committed_kw := v_ev_committed_kw + COALESCE((v_action->>'requested_kw')::numeric,0);
        END IF;  -- 0493 (G226): the refused command's branch opens above the kW claim
        /* ══════════ 0066: THE DUPLICATE begin_charge EMIT IS REMOVED HERE ══════════
           This line used to emit a SECOND begin_charge for the same vehicle, stall and
           tick as the one already emitted at the top of this branch -- same branch, no
           conditional between them, so both always fired. Measured in re-cert #18 arm A:
           589 refusals on the surviving variant, 584 on this one. It halved the refusal
           reactor (LIMIT 20 per tick against an unbounded backlog) by making it re-read
           decisions it had already handled, and it manufactured the byte-tied duplicate
           command rows that broke the supersede ordering in #16 and forced 0062.
           The surviving emit above now carries requested_kw as well. */
      ELSE v_action:=ottoq_l1_safe_default_stall(v_req.vehicle_id,v_ctx); v_outcome:='deferred_stale_entity'; v_deferred:=v_deferred+1; END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- (3b) GATE INTAKE — NO-CHARGE ARRIVALS
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v
     WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
       AND v.current_state = 'arrived_at_gate'
       AND v.current_stall_id IS NULL
       AND EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                    WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                      AND (NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done')
                           OR jsonb_typeof(v.config->'repair_before_charge') = 'object'))   -- 0895: its charge comes after its repair, so it takes this way in
       -- 0493 (G210): nothing else sent this car to a stall this tick. The charge step (3) runs first, and when both
       -- took a car the door kept one of the two by command type, not by what the car needed. 0472 gave the
       -- inspection seam the same guard.
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc
                        WHERE vc.vehicle_id = v.id AND vc.sim_run_id = p_sim_run_id
                          AND vc.issued_at = v_clock AND vc.status = 'issued'
                          AND vc.payload ? 'stall_id')
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id   /* 0054: the sibling cursors' own fairness idiom, made explicit here too */
  LOOP
    -- 0467 (G199): take the first stall, in the intake's own order, that the emission gate accepts.
    -- ottoq_emit_vehicle_command refuses pre-flight whatever ottoq_validate_assignment refuses (pointer,
    -- reservation, stall status, and a live calendar booking held by another car at this moment). The pick
    -- asked only the pointer, so 51 of 61 intakes on 317d4331 were refused and rerouted. OFFSET 0 keeps the
    -- validator above the sort, so it runs only until it finds a stall; the outer ORDER BY pins the choice.
    SELECT c.id INTO v_stage_stall
      FROM (SELECT s.id, (s.staging_role = 'temp') AS temp_first, s.distance_from_entrance AS dist
              FROM stalls s
             WHERE s.depot_id = v_depot AND s.stall_type = 'staging'
               AND s.zone IS DISTINCT FROM 'arrival_inspection'
               AND s.current_vehicle_id IS NULL
               AND (s.reserved_by IS NULL OR s.reservation_expires_at <= v_clock)
             ORDER BY (s.staging_role = 'temp') DESC, s.distance_from_entrance NULLS LAST, s.id
            OFFSET 0) c
     WHERE COALESCE((ottoq.ottoq_validate_assignment(v_req.vehicle_id, c.id, 'proceed_to_stall',
                                                     v_clock, p_sim_run_id)->>'ok')::boolean, false)
     ORDER BY c.temp_first DESC, c.dist NULLS LAST, c.id LIMIT 1;
    IF v_stage_stall IS NOT NULL AND ottoq_reserve_stall(v_stage_stall, v_req.vehicle_id, v_clock, 900) THEN
      -- 0039: emit command instead of direct UPDATE — twin owns vehicle state
      PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'proceed_to_stall',
              jsonb_build_object('stall_id', v_stage_stall,
                                 'reason', 'gate_intake',   -- 0467 (G199): from the second command, removed below
                                 'new_state', 'staged_awaiting_service',
                                 'svc_step', CASE WHEN EXISTS (SELECT 1 FROM ottoq_visit_needs vn2, jsonb_array_elements(vn2.atoms) a2
                                                               WHERE vn2.vehicle_id = v_req.vehicle_id AND vn2.status IN ('open','in_progress') AND COALESCE(vn2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                                                                 AND a2->>'svc' IN ('mechanical_pm','fault_repair','sensor_calibration','tire_replacement','tire_rotation') /* 0842 */
                                                                 AND COALESCE((a2->>'must_do')::boolean,false)
                                                                 AND COALESCE(a2->>'status','pending') = 'pending')
                                                THEN 'need_service' ELSE 'need_deploy' END), v_clock);
      -- 0039: stall claim now handled by twin on command confirmation
      PERFORM ottoq_start_concurrent_atoms(v_req.vehicle_id, v_clock);
      v_built := v_built + 1; v_enacted := v_enacted + 1;
      PERFORM ottoq_plan_visit_itinerary(p_sim_run_id, v_req.vehicle_id, v_clock);
      -- CALENDAR (staging). The single biggest gap: the whole service-only intake path
      -- enacted a stall and wrote NOTHING to the forward-occupancy calendar.
      -- We RECORD the stall the intake ALREADY picked above. We must NOT call
      -- ottoq_book_hold_stall here: it runs its OWN independent search, which is exactly
      -- the decision/calendar divergence fixed on 2026-08-01.
      SELECT l.leg_id INTO v_stage_leg_id
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.leg_type = 'stage' AND l.to_stall_id IS NULL
         AND l.planned_end_sim > v_clock
       ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      -- The car holds this staging stall until its itinerary is done: nothing in (4) or (5)
      -- clears stalls.current_vehicle_id, only (3)'s charge branch and redeploy do.
      -- Hard-capped so a runaway itinerary can never reserve a space indefinitely.
      SELECT max(l.planned_end_sim) INTO v_stage_until
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.planned_end_sim > v_clock;
      v_stage_until := GREATEST(
        LEAST(
          COALESCE(v_stage_until,
                   v_clock + make_interval(mins => ottoq_policy_get(p_sim_run_id,'staging_hold_default_min',30)::int)),
          v_clock + make_interval(mins => ottoq_policy_get(p_sim_run_id,'staging_hold_max_min',480)::int)),
        v_clock + interval '1 minute');
      -- 0476 (G206): recorded through the enacted-booking seam on the stall already picked, which runs no search of its
      -- own. A bare ottoq_book_stall collided with the car's own live hold on that stall (the validator exempts it) and
      -- the intake went on with no booking, 3 of 46 on 49c45bd4. The seam supersedes the car's own overlapping booking
      -- and truncates an overlapping done one first, as it does for every other enacted placement.
      v_bkg := ottoq.ottoq_record_enacted_booking(p_sim_run_id, v_stage_stall, v_req.vehicle_id, v_clock,
                 v_stage_leg_id, v_clock, v_stage_until, 'staging', 'gate_intake_staging');
      IF v_bkg IS NOT NULL THEN
        UPDATE public.ottoq_stall_bookings SET source = COALESCE(source, 'gate_intake_staging')
         WHERE booking_id = v_bkg;
      END IF;
      IF v_bkg IS NOT NULL AND v_stage_leg_id IS NOT NULL THEN
        -- same sentinel the charge path uses: a stamped to_stall_id removes the leg from
        -- ottoq_book_workflow's cursor, so no second independent search can re-derive it.
        UPDATE public.ottoq_itinerary_legs SET to_stall_id = v_stage_stall
         WHERE leg_id = v_stage_leg_id;
      END IF;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','gate_intake_no_charge','vehicle',v_req.vehicle_id,
              jsonb_build_object('stall_id',v_stage_stall,'staging_pick','temp_first'),
              jsonb_build_object('verb','gate_intake','stall_id',v_stage_stall),
              jsonb_build_object('verb','gate_intake','stall_id',v_stage_stall,'booking_id',v_bkg),
              'enacted',0,0);
      -- 0467 (G199): a second proceed_to_stall to the same stall used to follow here, carrying only
      -- `reason` (now on the command above). Refused, the two became two reroutes to two stalls; the door kept
      -- one by stall id and the other's hour-long reservation and booking stayed behind (49 on 317d4331).
    END IF;
  END LOOP;

  -- (3c) 0817 CABIN STOPS, on a post the charge step left free (public.ottoq_cabin_post_stops)
  IF public.ottoq_wash_bay_exterior_only(p_sim_run_id) THEN
    BEGIN
      PERFORM public.ottoq_cabin_post_stops(p_sim_run_id, v_depot, v_clock, v_tick, v_snapshot_id, false);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0817 cabin stops: % %', SQLSTATE, SQLERRM;
    END;
  END IF;

  -- (4) CHARGE DISPOSITION
  -- ═══════════ 0011-TETHER: THE IN-DEPOT MOVE DOOR ═══════════
  -- The founder decision is that a mated vehicle is blocked from ALL movement, not
  -- redeployment only. This cursor is the charge-stall -> wash-bay door, and it reads
  -- exactly the state a just-finished DCFC car is in, so without the predicate below a
  -- car would be sent to a wash bay while the arm is still retracting the cable.
  -- ottoq_vehicle_is_tethered is STABLE, NULL-safe and never raises, and fails OPEN, so
  -- it can only remove a candidate from this tick -- never abort the tick.
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='charge_complete_holding'
       AND NOT public.ottoq_vehicle_is_tethered(v.id, v_clock)
       -- 0695: nor a car whose data transfer holds it on its uplink stall (docs/DATA_OFFLOAD.md)
       AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 40
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('task_start','vehicle',v_req.vehicle_id,v_depot,v_clock) || jsonb_build_object('requires_charging','false','service','wash');
    v_proposal := ottoq_l2_propose_charge_disposition(v_req.vehicle_id, v_depot, v_ctx || jsonb_build_object('sim_run_id', p_sim_run_id));
    v_prop_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE; END IF;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('task_start','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_charge_disposition(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      IF COALESCE(v_action->>'verb','admit_wash') = 'skip_wash' THEN
        -- SERVICE-NEED ROUTING (2026-08-01): no wash/detail work outstanding, so do
        -- NOT burn one of the depot's 3 wash bays on a clean car. Advance the vehicle
        -- inside the SAME atomic visit to what it does still need. Nothing is booked
        -- and no stall is claimed, so the calendar cannot over-report.
        -- 0039: emit staging command instead of direct UPDATE
        PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'stage',
                jsonb_build_object('reason','no_wash_need','next_step',COALESCE(v_action->>'next_step','need_deploy')), v_clock);
        v_action := COALESCE(v_action,'{}'::jsonb) || jsonb_build_object('bay_booked', false, 'bay_stall_type', 'none');
      ELSE
      -- BAY ENTRY MOVED BELOW THE HELPER (Phase 3). It used to happen HERE, before any
      -- bay had been claimed or booked: if ottoq_enact_space_assignment then found no free
      -- bay, the vehicle was already 'in_wash_bay' with no stall and no calendar row --
      -- a bay physically occupied while the calendar showed it free. The state flip and
      -- the enter_wash command are now gated on the booking, exactly as (4b) already was.
      -- CALENDAR (wash/detail bay). CHOOSE + CLAIM + RECORD, one act.
      -- ottoq_enact_space_assignment picks the bay, reserves it, writes
      -- vehicles.current_stall_id and books the window in THIS transaction. The bay entry
      -- below is GATED on that result: no free bay means no entry, and the miss is recorded
      -- on the decision row as verb 'hold_no_bay'. The calendar can under-report a REFUSAL
      -- but it can no longer report a bay as free while a vehicle is standing in it.
      SELECT l.leg_id, l.leg_type, (l.planned_end_sim - l.planned_start_sim)
        INTO v_bay_leg_id, v_bay_leg_type, v_bay_dur
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.to_stall_id IS NULL
         AND l.leg_type IN ('wash','detail')
       ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      IF v_bay_leg_id IS NULL THEN
        -- FALLBACK -- THIS IS WHY leg_id WAS NULL ON EVERY ENACTED BOOKING (11 of 11 on
        -- run 4332b898, against 94 of 94 on the planner path). The forward planner
        -- ottoq_book_workflow books the leg AHEAD of time and stamps to_stall_id, so the
        -- cursor above (to_stall_id IS NULL) found nothing and enactment booked a SECOND
        -- row on a possibly different stall with no leg. Adopt the planned leg instead:
        -- ottoq_enact_space_assignment honours its reservation and
        -- ottoq_record_enacted_booking adopts that row rather than duplicating it.
        SELECT l.leg_id, l.leg_type, (l.planned_end_sim - l.planned_start_sim)
          INTO v_bay_leg_id, v_bay_leg_type, v_bay_dur
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
           AND l.status IN ('planned','active')
           AND l.leg_type IN ('wash','detail')
         ORDER BY (l.status = 'active') DESC, l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      END IF;
      -- TOTAL allow-list leg_type -> purpose. Only the two wash-lane leg types can reach
      -- here; nothing is ever passed through to the CLOSED 9-label purpose CHECK.
      -- (no detail_bay stalls are seeded - detail shares the wash lane, as in ottoq_book_workflow)
      v_bay_purpose := CASE WHEN COALESCE(v_action->>'bay_kind', v_bay_leg_type) = 'detail' THEN 'detail' ELSE 'wash' END;
      v_bay_until := v_clock + GREATEST(
        COALESCE(v_bay_dur,
                 make_interval(mins => ottoq_policy_get(p_sim_run_id,'wash_bay_default_min',25)::int)),
        interval '1 minute');
      v_space := ottoq.ottoq_enact_space_assignment(p_sim_run_id, v_depot, v_req.vehicle_id,
                     'wash_bay', v_bay_purpose, v_clock, v_bay_until,
                     v_bay_leg_id, 'charge_disposition');
      v_bay_bkg := NULLIF(v_space->>'booking_id','')::uuid;
      IF v_bay_bkg IS NOT NULL AND v_bay_leg_id IS NOT NULL THEN
        UPDATE public.ottoq_itinerary_legs
           SET to_stall_id = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                               WHERE b.booking_id = v_bay_bkg)
         WHERE leg_id = v_bay_leg_id;
      END IF;
      IF COALESCE((v_space->>'assigned')::boolean, false) THEN
        -- ENTRY AND CALENDAR ARE ONE ACT. A real wash bay has been claimed AND booked in
        -- this transaction, so the command names the stall, the booking and the leg.
      -- 0039: vehicle state update handled by twin on 'enter_wash' command confirmation
        PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'enter_wash',
                jsonb_build_object('stall_id',   v_space->>'stall_id',
                                   'booking_id', v_space->>'booking_id',
                                   'leg_id',     v_bay_leg_id,
                                   'purpose',    v_bay_purpose), v_clock);
        v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                    || jsonb_build_object('bay_booked', v_bay_bkg IS NOT NULL,
                                          'bay_purpose', v_bay_purpose,
                                          'bay_stall_type', 'wash_bay',
                                          'stall_id', v_space->>'stall_id',
                                          'booking_id', v_space->>'booking_id',
                                          'leg_id', v_bay_leg_id);
      ELSE
        -- NO BAY -> DO NOT ENTER ONE. The vehicle is left exactly where this proposer's own
        -- 'wash_lane_full_hold' abstain leaves it (charge_complete_holding) and is retried
        -- next tick. No state write, no command, no booking. Throughput cannot regress:
        -- this branch is only reachable when there is genuinely no bookable wash bay, and
        -- release step (b) hard-frees stale bay stalls earlier in this same tick.
        v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                    || jsonb_build_object('verb','hold_no_bay', 'bay_booked', false,
                                          'bay_purpose', v_bay_purpose,
                                          'bay_stall_type', 'wash_bay');
        v_outcome := 'noop_no_candidate'; v_enacted := v_enacted - 1; v_deferred := v_deferred + 1;
      END IF;
      END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- ══════════════════════════════════════════════════════════════════════════════════
  -- (4b) NEEDS-CARD SPACE ROUTING  —  P1, 2026-08-01
  --
  -- WHAT THIS CLOSES. Before this block the engine literally could not decide "send this
  -- vehicle to the wash bay". The ONLY door into in_wash_bay/in_detail_bay was section (4),
  -- whose cursor is current_state='charge_complete_holding'. Measured on run c177c1ca over
  -- 573 ticks: ZERO admit_wash decisions, 5 skip_wash — while 371 vehicles were promoted
  -- straight from staged_awaiting_service to staged_for_departure by (5), a state from which
  -- no wash/detail door existed at all. That is the whole reason 51 of 51 (and 209 of 209
  -- before) enacted assignments were charging while 3 wash bays sat 100 pct idle.
  --
  -- WHAT IT DOES. For each vehicle HOLDING in staging, read public.ottoq_vehicle_needs_card,
  -- take the highest-priority must-do need that requires a SPACE, and place the vehicle into
  -- the space that need's lane requires — through ottoq_enact_space_assignment, so choosing
  -- the stall and writing the forward-calendar booking are ONE act against the SAME stall
  -- (the P0 rule, now extended past chargers).
  --
  -- SPACE MAP is read from service_cadence_policy.lane, never hardcoded, and is TOTAL:
  --   lane 'wash_bay'    (exterior_wash)                        -> wash_bay,    purpose 'wash'
  --   lane 'detail'      (interior_deep_clean)                  -> wash_bay,    purpose 'detail'
  --        ^ zero detail_bay stalls are seeded; detail shares the wash lane, exactly as
  --          ottoq_book_workflow and twin STEP 2 already do.
  --   lane 'service_bay' (fault_repair, sensor_calibration,
  --                       mechanical_pm, cosmetic_repair)       -> service_bay, purpose 'service'
  --   lane 'anchor'      (charge)      -> NOT HANDLED HERE, see CHARGE FIREWALL.
  --   lane 'cabin'/'exterior'/'digital'/'gate' -> NO SPACE AT ALL. That work overlaps
  --        charging and is already started at the stall by ottoq_start_concurrent_atoms;
  --        spending one of 3 wash or 2 service bays on it would be a straight loss.
  --   any lane the catalogue gains later -> no space, silently skipped. TOTAL FUNCTION
  --        (the 2026-08-01 leg_type lesson): an unknown lane can never reach a CHECK.
  --
  -- ══ ORDERING / PRIORITY RULE ══
  --   WITHIN a vehicle : lowest service_cadence_policy.sequence_order wins, so the visit is
  --     worked in the catalogue's own order (fault_repair 30 -> wash 40 -> detail 45 ->
  --     calibration 55 -> pm 60 -> cosmetic 70). One space at a time; the vehicle comes back
  --     through this block on a later tick for the next item, inside ONE atomic visit.
  --   ACROSS vehicles  : 1. urgency rank DESC (critical > overdue > due > due_soon > ok)
  --                      2. (0545, G270: fits_window left this ordering. Under rule 9 no car leaves
  --                         unfinished, and a car past its deploy time never "fits", so it sorted
  --                         the latest cars last. Earliest deadline first below.) Was: do not burn a scarce bay on work that
  --                         provably cannot finish before the vehicle is due out
  --                      3. minutes_to_deploy ASC — earliest deadline first (EDF)
  --                      4. open_must_do_min ASC — shortest job first, so a scarce bay
  --                         clears more vehicles per hour
  --                      5. vehicle_id — deterministic, seed-stable tiebreak
  --
  -- ══ CHARGE FIREWALL — five independent reasons this cannot regress charging ══
  --  1. Sections (1),(2),(3),(3b) are byte-for-byte unchanged by this migration, including
  --     Gate B in ottoq_honour_reservation_proposal and the cuOpt 'source' passthrough.
  --  2. This block only ever asks for 'wash_bay' or 'service_bay', and
  --     ottoq_enact_space_assignment REFUSES 'dcfc'/'l2' outright. No path built here can
  --     reserve, occupy or book a charger.
  --  3. Any vehicle whose card still lists 'charge' in must_do_now is SKIPPED and left to
  --     section (3). Charge is the anchor leg (sequence_order 10): energy first, then bays.
  --  4. It runs AFTER (3), so every charge decision this tick is already made and its stalls
  --     already reserved before one bay is considered.
  --  5. Separate staff pools: charging is capped by 'charging_staff', wash by
  --     LEAST(cleaning_staff, wash_supervisor), service by 'service_staff'. Bay work cannot
  --     consume a charging tech.
  --  NET EFFECT ON CHARGING IS POSITIVE: today a vehicle in a bay still holds the l2/dcfc
  --  stall it charged on, because nothing clears it. Occupying the bay moves
  --  vehicles.current_stall_id, which fires trg_sync_stall_occupancy and hands that charger
  --  straight back to section (3). Chargers are freed sooner, never later.
  --
  -- ══ ANTI-STARVATION ══ wash and service headroom are computed with the TWIN'S OWN
  -- capacity formulas, verbatim, so this block can never admit past the lane the twin itself
  -- would allow, and the two lanes are counted separately so neither can starve the other.
  --
  -- ══ IN-DEPOT REASSIGNMENT / ZONES ══ the cursor is restricted to current_state
  -- 'staged_awaiting_service', a HOLDING state. It structurally cannot pick up a vehicle that
  -- is charging, washing or being serviced, so it can never re-route work in progress and
  -- therefore never needs ottoq_indepot_reassignment_guard — this is forward progression to
  -- the next due leg of the same visit, which is exactly what (4) and (5) already do. Zone C
  -- (malfunction / congestion / flag) vehicles are skipped and left to the exception path
  -- that owns them. Zone is NOT required to be 'A' here: ottoq_approach_zone fails closed to
  -- 'B' for any vehicle with no approach-band row, which is every in-depot vehicle, so an
  -- A-only test would silently disable the whole block.
  --
  -- ══ COST ══ ottoq_vehicle_needs_card is a 116-row / ~250 ms view. It is evaluated ONCE per
  -- tick and only after two cheap pre-checks find both a waiting vehicle and lane headroom.
  -- ══════════════════════════════════════════════════════════════════════════════════
  -- 0782 (G502): with bay_open_shop, the 0003 exception below admits any car, not only one owed interrupted bay work
  v_open_shop := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'bay_open_shop', 0), 0) >= 1;
  SELECT count(*) FILTER (WHERE s.stall_type = 'wash_bay'::stall_type),
         count(*) FILTER (WHERE s.stall_type = 'service_bay'::stall_type)
    INTO v_wash_phys, v_svc_phys
    FROM stalls s
   WHERE s.depot_id = v_depot AND s.status NOT IN ('maintenance','closed');

  IF COALESCE(v_wash_phys,0) + COALESCE(v_svc_phys,0) > 0
     AND EXISTS (SELECT 1 FROM vehicles v
                  WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
                    AND v.current_state = 'staged_awaiting_service') THEN

    v_wash_open := GREATEST(0,
      LEAST(ottoq_sim_lane_capacity(p_sim_run_id,'cleaning_staff', GREATEST(COALESCE(v_wash_phys,0),1)),
            public.ottoq_wash_lane_staff_gate(p_sim_run_id, v_depot))   -- 0746: the supervisors, or none for robotic lanes
      - (SELECT count(*) FROM vehicles
          WHERE home_depot_id = v_depot AND current_state IN ('in_wash_bay','in_detail_bay')));
    v_svc_open := GREATEST(0,
      ottoq_sim_lane_capacity(p_sim_run_id,'service_staff', GREATEST(COALESCE(v_svc_phys,0),1))
      - (SELECT count(*) FROM vehicles
          WHERE home_depot_id = v_depot AND current_state = 'in_service_bay'));

    -- ══════════════ 0003 ANTI-STARVATION BUDGET ══════════════
    -- Resumed bay work outranks fresh work at equal urgency (see the cursor below), so
    -- without a ceiling a queue of interrupted vehicles could take an entire lane and
    -- fresh arrivals would wait. This caps how many of THIS TICK'S admissions per lane
    -- may go to resumption -- but ONLY while fresh candidates are actually competing for
    -- that same lane (fresh_waiting_lane > 0 in the loop). With no fresh demand the cap
    -- does not bite and idle bays are never held empty on principle.
    --   GREATEST(1, ...) is load-bearing: the defect being fixed is bay recovery of ZERO,
    --   so resumption must never be budgeted down to nothing.
    --   share 0.5 => at most half a lane's free bays (rounded up) per tick. With the
    --   depot's 3 wash / 2 service bays that is 1-2 per lane per tick, and the loop runs
    --   every tick, so five interrupted vehicles clear in a handful of ticks.
    v_res_share := LEAST(GREATEST(COALESCE(ottoq_policy_get(p_sim_run_id,'bay_resume_share_max',0.5),0.5), 0), 1);
    v_wash_res_cap := GREATEST(1, CEIL(COALESCE(v_wash_open,0) * v_res_share))::int;
    v_svc_res_cap  := GREATEST(1, CEIL(COALESCE(v_svc_open,0)  * v_res_share))::int;

    IF COALESCE(v_wash_open,0) + COALESCE(v_svc_open,0) > 0 THEN
      FOR v_need IN
        WITH card AS (
          SELECT c.vehicle_id, c.overall_urgency, c.must_do_now, c.minutes_to_deploy,
                 c.fits_window, c.open_must_do_min,
                 -- 0003: the ledger detector and the energy grade, read straight off the card.
                 c.owed_bay_svcs, c.rebook_owed, c.energy_urgency, c.soc_deficit_to_target
            FROM public.ottoq_vehicle_needs_card c
           WHERE c.depot_id = v_depot
             -- CHARGE FIRST (full-service visit doctrine, anchor leg): if energy is still a
             -- must-do, this vehicle belongs to section (3), not to a bay.
             --
             -- ══════════════ 0003: ONE NARROW EXCEPTION, AND WHY ══════════════
             -- MEASURED (run 093c20f4, vehicle 0ea2ccfe): its end-of-run card read
             -- must_do_now = {charge, interior_deep_clean, software_update}. The detail bay
             -- it had been pulled out of was still owed AND still must-do, and this single
             -- predicate excluded it anyway -- for the whole rest of the run.
             -- The exception is deliberately the narrowest one that fixes that case:
             --   (a) the vehicle OWES interrupted bay work (ledger, not cadence);
             --   (b) energy is not 'critical' -- a vehicle that will miss its SLA on charge
             --       is still section (3)'s, always;
             --   (c) there is NO free, available, unreserved charger at this depot RIGHT NOW.
             -- (c) is the load-bearing one. Section (3) has already run this tick with the
             -- very same availability predicate; if a plug existed this vehicle would be on
             -- it. So the bay costs the depot no charging whatsoever -- it is time the car
             -- would otherwise spend parked in staging waiting for a plug that does not exist.
             -- The moment a charger frees, the exception stops applying to new vehicles, and
             -- a car already in a bay is finishing an atomic leg, not being held off energy.
             AND ( NOT ('charge' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
                        OR COALESCE(c.soc_pct, 0) < public.ottoq_effective_target_soc_at(c.vehicle_id, v_clock) - 1)   /* 0543: the one charge rule (G244); the card's deficit is to 100 and left a car at 99% to neither */
                   OR ( (COALESCE(c.rebook_owed, false) OR v_open_shop)   /* 0782 (G502): any car, with bay_open_shop */
                        AND COALESCE(c.energy_urgency, 'ok') <> 'critical'
                        AND NOT EXISTS (
                              SELECT 1 FROM stalls s3
                                JOIN ottoq_ocpp_chargers c3 ON c3.charger_id = s3.ocpp_charger_id
                               WHERE s3.depot_id = v_depot
                                 AND s3.stall_type::text IN ('dcfc','l2')
                                 AND s3.current_vehicle_id IS NULL
                                 AND c3.station_state = 'Available'
                                 AND (s3.reserved_by IS NULL OR s3.reserved_by = c.vehicle_id
                                      OR s3.reservation_expires_at <= v_clock)) ) )
        ), spaced AS (
          SELECT k.vehicle_id, k.overall_urgency, k.minutes_to_deploy, k.fits_window,
                 k.open_must_do_min, x.svc, p.lane, p.sequence_order,
                 -- 0003: is THIS pick a resumption of work the depot already took away?
                 COALESCE(x.svc = ANY (COALESCE(k.owed_bay_svcs, '{}'::text[])), false) AS is_resume,
                 -- 0003: EFFECTIVE urgency. A job that was booked, started and then
                 -- interrupted was must-do when it was booked, so it is at least 'due' --
                 -- even if the twin has since reset its cadence clock by crediting a
                 -- 0.46-minute service as finished (run 093c20f4, vehicle 5cee8fb3). Floor
                 -- it at 'due' (rank 3) and no higher: fresh 'overdue'/'critical' work still
                 -- wins outright, so this can never starve a genuinely urgent new arrival.
                 -- overall_urgency itself is NOT touched -- too many readers depend on it.
                 GREATEST(public.ottoq_urgency_rank(k.overall_urgency),
                          CASE WHEN x.svc = ANY (COALESCE(k.owed_bay_svcs, '{}'::text[]))
                               THEN public.ottoq_urgency_rank('due') ELSE 0 END) AS eff_rank,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash_bay'
                             WHEN 'detail'      THEN 'wash_bay'
                             WHEN 'service_bay' THEN 'service_bay' END AS stall_type,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash'
                             WHEN 'detail'      THEN 'detail'
                             WHEN 'service_bay' THEN 'service' END AS purpose,
                 CASE p.lane WHEN 'wash_bay'    THEN 'in_wash_bay'
                             WHEN 'detail'      THEN 'in_detail_bay'
                             WHEN 'service_bay' THEN 'in_service_bay' END AS new_state,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash_time'
                             WHEN 'detail'      THEN 'detail_time'
                             WHEN 'service_bay' THEN 'maintenance_time' END AS time_key,
                 CASE p.lane WHEN 'wash_bay'    THEN 9
                             WHEN 'detail'      THEN 25
                             ELSE public.ottoq_service_bay_seat_base_min(p_sim_run_id, k.vehicle_id, x.svc, 40) END AS base_min   -- 0842
            FROM card k
            -- 0543 (CLAUDE.md rule 9): the card's must-do list and every wash or detail service still open on the car's
            -- visit. Every service OTTO-Q finds a car to need is required, and a staged car has no other door to those
            -- bays: the service flow's wash lane takes only cars coming off a charger.
            CROSS JOIN LATERAL (SELECT DISTINCT u.svc
                                  FROM unnest(COALESCE(k.must_do_now, '{}'::text[])
                                              || ARRAY(SELECT a->>'svc'
                                                         FROM ottoq_visit_needs vn
                                                         CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
                                                         JOIN public.service_cadence_policy cp
                                                           ON cp.svc = a->>'svc' AND cp.is_active
                                                          AND cp.lane IN ('wash_bay','detail')
                                                        WHERE vn.vehicle_id = k.vehicle_id AND vn.sim_run_id = p_sim_run_id
                                                          AND vn.status IN ('open','in_progress')
                                                          AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))) AS u(svc)) AS x(svc)
            JOIN public.service_cadence_policy p ON p.svc = x.svc AND p.is_active
           WHERE p.lane IN ('wash_bay','detail','service_bay')
             -- 0862 (rule 9): a car whose tire replacement is due and whose wheel set is not in a wall is not sent to a
             -- service bay. It goes once, when its set is there, and all its service-bay work is done in that seat.
             AND NOT (p.lane = 'service_bay' AND public.ottoq_wheel_set_waits(k.vehicle_id))
             -- 0891: with service_bay_before_charge on, a car is not sent to a wash while a service bay it needs stands empty
             AND NOT (v_bay_first AND p.lane IN ('wash_bay', 'detail')
                      AND public.ottoq_service_bay_open_for(p_sim_run_id, v_depot, k.vehicle_id))
             -- 0816: a deep clean that waits for the car's post is not routed to a bay
             AND NOT (x.svc = 'interior_deep_clean'
                      AND public.ottoq_deep_clean_waits_for_post(p_sim_run_id, k.vehicle_id))
        ), pick AS (
          -- SEQUENCE inside the visit: the catalogue's own order -- except that 0003 puts
          -- UNFINISHED work first. If a vehicle both owes an interrupted job and has fresh
          -- cadence work due, finish what the depot already started. That is the atomic
          -- full-service visit read literally.
          SELECT DISTINCT ON (s.vehicle_id) s.*
            FROM spaced s
           ORDER BY s.vehicle_id, s.is_resume DESC, s.sequence_order, s.svc
        ), ranked AS (
          SELECT pk.vehicle_id, pk.svc, pk.lane, pk.stall_type, pk.purpose, pk.new_state,
                 pk.time_key, pk.base_min, pk.overall_urgency, pk.minutes_to_deploy,
                 pk.fits_window, pk.open_must_do_min, pk.sequence_order, pk.is_resume,
                 pk.eff_rank, v.fleet_operator_id,
                 -- 0747 (G461): the uptime-first key, NULL with bay_order_uptime_first off (then NULLs tie, and the
                 -- order below is the order before 0747)
                 public.ottoq_bay_uptime_order_key(p_sim_run_id, pk.vehicle_id, pk.svc, pk.is_resume, v_clock) AS upf_key
            FROM pick pk
            JOIN vehicles v ON v.id = pk.vehicle_id
           WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
             AND v.current_state = 'staged_awaiting_service'
             AND (COALESCE(public.ottoq_approach_zone(pk.vehicle_id, p_sim_run_id),'B') <> 'C'
                  OR public.ottoq_waits_only_for_the_sign_off(p_sim_run_id, pk.vehicle_id))   -- 0890
             -- 0817: nor a car this tick's cabin-stop step sent to a post, or marked for one
             AND NOT (public.ottoq_wash_bay_exterior_only(p_sim_run_id)
                      AND (EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc
                                    WHERE vc.vehicle_id = pk.vehicle_id AND vc.sim_run_id = p_sim_run_id
                                      AND vc.issued_at = v_clock AND vc.status = 'issued' AND vc.payload ? 'stall_id')
                           OR EXISTS (SELECT 1 FROM ottoq_visit_needs cn, jsonb_array_elements(cn.atoms) ca
                                       WHERE cn.vehicle_id = pk.vehicle_id AND cn.sim_run_id = p_sim_run_id
                                         AND cn.status IN ('open','in_progress') AND ca ? 'cabin_stop_stall_id')))
             -- 0761 (G479): a car its stall's cleaning arm is at work in, or an unfinished data transfer holds on its
             -- uplink stall, is passed over, as section (4) passes it over (0695, 0758). The twin stages a robotic
             -- charger's car in the tick its charge stops, still on the charger. False for every car while no dial
             -- raises such work.
             AND NOT ottoq.ottoq_uplink_transfer_holds(pk.vehicle_id, p_sim_run_id)
             -- 0761 (G472): and with bay_walkin_waits_for_the_arm, a car the charge arm still holds (the interlock's
             -- own test), as section (4) passes it over (0011-TETHER). Asked to move it, the interlock refuses and the
             -- refusal is filed as an exception; the car is read again next tick, once the arm lets go.
             AND NOT (public.ottoq_policy_get(p_sim_run_id, 'bay_walkin_waits_for_the_arm', 0) >= 0.5
                      AND public.ottoq_vehicle_is_tethered(pk.vehicle_id, v_clock))
        )
        SELECT rk.*,
               -- 0003: how many FRESH candidates are competing for this same lane this tick.
               -- Window functions are evaluated over the whole qualifying set BEFORE the
               -- LIMIT, so this is the true competing demand, not just what fits in 20 rows.
               -- The resumption budget below only bites when this is > 0.
               count(*) FILTER (WHERE NOT rk.is_resume) OVER (PARTITION BY rk.stall_type)
                 AS fresh_waiting_lane
               -- 0169: rank over the WHOLE qualifying set so the loop can see the
               -- candidates the tick budget excludes, instead of dropping them
               -- before they are ever named. Same ordering as the LIMIT it replaces.
               , row_number() OVER (ORDER BY rk.upf_key ASC NULLS LAST,   -- 0747
                                             rk.eff_rank DESC,
                                             rk.is_resume DESC,
                                             rk.minutes_to_deploy ASC NULLS LAST,
                                             rk.open_must_do_min ASC NULLS LAST,
                                             rk.vehicle_id) AS seat_rank
               , count(*) OVER () AS seat_qualified
          FROM ranked rk
         ORDER BY rk.upf_key ASC NULLS LAST,   -- 0747
                  rk.eff_rank DESC,
                  rk.is_resume DESC,
                  rk.minutes_to_deploy ASC NULLS LAST,
                  rk.open_must_do_min ASC NULLS LAST,
                  rk.vehicle_id
      LOOP
        -- 0169: the tick budget, recorded rather than silent. A vehicle past the
        -- budget was never considered; noop_no_candidate would be a lie about it.
        IF v_need.seat_rank > public.ottoq_policy_get(p_sim_run_id, 'decide_seat_batch', 20) THEN
          INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
          VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','vehicle',v_need.vehicle_id,
                  jsonb_build_object('seat_rank',v_need.seat_rank,'seat_qualified',v_need.seat_qualified,
                                     'seat_batch',public.ottoq_policy_get(p_sim_run_id,'decide_seat_batch',20),
                                     'stall_type',v_need.stall_type,'lane',v_need.lane),
                  '{}'::jsonb,'{}'::jsonb,'deferred_tick_budget',0,0);
          CONTINUE;
        END IF;
        IF v_need.stall_type = 'wash_bay'    AND COALESCE(v_wash_open,0) <= 0 THEN CONTINUE; END IF;
        IF v_need.stall_type = 'service_bay' AND COALESCE(v_svc_open,0)  <= 0 THEN CONTINUE; END IF;
        -- 0003 ANTI-STARVATION: hold resumption to its per-lane share of THIS tick's
        -- admissions, and only while fresh work is actually queued for the same lane.
        -- Skipping here is a pure CONTINUE: the vehicle keeps its place in the next tick's
        -- cursor with its 'due' floor intact, so nothing is dropped, only sequenced.
        IF COALESCE(v_need.is_resume,false) AND COALESCE(v_need.fresh_waiting_lane,0) > 0 THEN
          IF v_need.stall_type = 'wash_bay'    AND v_wash_res_used >= COALESCE(v_wash_res_cap,1) THEN CONTINUE; END IF;
          IF v_need.stall_type = 'service_bay' AND v_svc_res_used  >= COALESCE(v_svc_res_cap,1)  THEN CONTINUE; END IF;
        END IF;

        v_built := v_built + 1; v_t0 := clock_timestamp();
        v_over := false; v_safe := false; v_block_codes := '{}'; v_rule_rows := NULL;
        v_ctx := ottoq_build_decision_context('task_start','vehicle',v_need.vehicle_id,v_depot,v_clock)
                 || jsonb_build_object('need', v_need.svc, 'lane', v_need.lane,
                      'stall_type', v_need.stall_type, 'purpose', v_need.purpose,
                      'overall_urgency', v_need.overall_urgency,
                      'minutes_to_deploy', v_need.minutes_to_deploy,
                      'fits_window', v_need.fits_window,
                      'open_must_do_min', v_need.open_must_do_min,
                      'sequence_order', v_need.sequence_order,
                      -- 0003: make bay RECOVERY countable straight off the decision row.
                      'is_resume', COALESCE(v_need.is_resume,false),
                      'eff_urgency_rank', v_need.eff_rank,
                      'fresh_waiting_lane', v_need.fresh_waiting_lane,
                      'resume_cap_lane', CASE WHEN v_need.stall_type = 'wash_bay'
                                              THEN v_wash_res_cap ELSE v_svc_res_cap END,
                      'requires_charging','false','service', v_need.purpose)
                 || CASE WHEN v_need.upf_key IS NULL THEN '{}'::jsonb
                         ELSE jsonb_build_object('uptime_key', to_jsonb(v_need.upf_key)) END   -- 0747
                 || CASE WHEN v_open_shop AND ottoq.ottoq_vehicle_owes_charge_now(v_need.vehicle_id, v_clock)
                         THEN jsonb_build_object('bay_before_charge', true) ELSE '{}'::jsonb END;   -- 0782 (G502)
        v_proposal := jsonb_build_object('abstain', false, 'verb','assign_stall',
                        'resolved_action_context','stall_assignment', 'source','needs_card',
                        'vehicle_id', v_need.vehicle_id, 'stall_type', v_need.stall_type,
                        'purpose', v_need.purpose, 'need', v_need.svc, 'requested_kw', 0,
                        -- 0003: recorded on the PROPOSAL, not on the booking. p_source of
                        -- ottoq.ottoq_enact_space_assignment is deliberately left at the
                        -- existing literal 'needs_card' -- inventing a new vocabulary value
                        -- for a downstream writer is exactly the 2026-08-01 leg_type trap.
                        'is_resume', COALESCE(v_need.is_resume,false));
        v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;

        v_t0 := clock_timestamp();
        SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
               jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
          INTO v_blocks, v_block_codes, v_rule_rows
          FROM ottoq_shield_probe('task_start','vehicle',v_need.vehicle_id,v_ctx,v_need.fleet_operator_id,v_depot);
        v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;

        v_t0 := clock_timestamp();
        IF COALESCE(v_blocks,0) > 0 THEN
          -- SHIELD BLOCKS => take NO space. The vehicle stays in staging and section (5)
          -- handles it exactly as today. Bays are ADDITIVE, so a refusal here can only ever
          -- return the engine to its pre-P1 behaviour - never worse.
          v_action := jsonb_build_object('verb','hold_no_space','reason','shield_block');
          v_safe := true; v_over := true; v_outcome := 'overridden_to_default'; v_overc := v_overc + 1;
        ELSE
          -- TIMING BELONGS TO THE TWIN. ottoq_sim_service_minutes is the exact function
          -- twin STEP 2 uses for its own admissions, so routing a car here cannot invent a
          -- new dwell regime. The planner's timed leg is preferred whenever one exists.
          -- 0549 (G278): the leg's length from now, not its planned end. A car seated now is
          -- served now; asking for the bay until a leg planned hours later held the bay until then.
          SELECT l.leg_id, v_clock + (l.planned_end_sim - l.planned_start_sim) INTO v_bay_leg_id, v_bay_until
            FROM public.ottoq_itinerary_legs l
           WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_need.vehicle_id
             AND l.status = 'planned' AND l.to_stall_id IS NULL
             AND l.leg_type = public.ottoq_svc_to_leg_type(v_need.svc)
             AND l.planned_end_sim IS NOT NULL AND l.planned_end_sim > v_clock
           ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
          v_bay_until := GREATEST(
            COALESCE(v_bay_until,
                     v_clock + make_interval(mins => GREATEST(
                       ottoq_sim_service_minutes(p_sim_run_id, v_need.time_key, v_need.base_min)::int, 1))),
            v_clock + interval '1 minute');

          v_space := ottoq.ottoq_enact_space_assignment(
                       p_sim_run_id, v_depot, v_need.vehicle_id, v_need.stall_type,
                       v_need.purpose, v_clock, v_bay_until, v_bay_leg_id, 'needs_card');
          -- 0553 (G283): a bay held for a car that cannot be here before this one would finish gives way to it.
          -- ottoq_yield_bay_holds moves those holds to their car's ETA; then the assignment is tried once more.
          IF NOT COALESCE((v_space->>'assigned')::boolean, false)
             AND COALESCE(v_space->>'reason', '') = 'no_free_space' THEN
            IF ottoq.ottoq_yield_bay_holds(p_sim_run_id, v_depot, v_need.stall_type, v_clock, v_bay_until,
                                           v_need.vehicle_id) > 0 THEN
              v_space := ottoq.ottoq_enact_space_assignment(
                           p_sim_run_id, v_depot, v_need.vehicle_id, v_need.stall_type,
                           v_need.purpose, v_clock, v_bay_until, v_bay_leg_id, 'needs_card')
                         || jsonb_build_object('yielded_holds', true);
            END IF;
          END IF;

          IF COALESCE((v_space->>'assigned')::boolean, false) THEN
               -- 0039: bay entry handled by twin on command confirmation below
            -- 0846: the seat names the work it is for. ottoq_booking_why reads the need from the car's open visit; a car
            -- on the depot when its run began has none, so a service seat read "need 'service_due'
            -- (inferred_from_purpose)" while this block had chosen it for one service. Record that service, and why.
            IF v_need.purpose = 'service' AND (v_space->>'booking_id') IS NOT NULL THEN
              UPDATE public.ottoq_stall_bookings b
                 SET need_atom = v_need.svc,
                     why = replace(b.why, 'need ''service_due'' (inferred_from_purpose)',
                                   format('need %L (needs card: %s)', v_need.svc,
                                          COALESCE(public.ottoq_service_reason(v_need.vehicle_id, v_need.svc, v_clock),
                                                   'must-do now')))
               WHERE b.booking_id = (v_space->>'booking_id')::uuid AND b.need_atom IS NULL;
            END IF;
            IF v_need.stall_type = 'wash_bay' THEN
              v_wash_open := v_wash_open - 1;
              IF COALESCE(v_need.is_resume,false) THEN v_wash_res_used := v_wash_res_used + 1; END IF;
            ELSE
              v_svc_open := v_svc_open - 1;
              IF COALESCE(v_need.is_resume,false) THEN v_svc_res_used := v_svc_res_used + 1; END IF;
            END IF;
            v_action := v_proposal || v_space
                        || jsonb_build_object('verb','assign_stall',
                             'stall_id', v_space->>'stall_id',
                             'bay_booked', (v_space->>'booking_id') IS NOT NULL,
                             -- 0003: THE P0 NUMERATOR. A true here is one unit of
                             -- "cut-short bay work re-booked into a space it holds".
                             'resumed_bay_work', COALESCE(v_need.is_resume,false),
                             'resumed_need', CASE WHEN COALESCE(v_need.is_resume,false)
                                                  THEN v_need.svc ELSE NULL END);
            v_outcome := 'enacted'; v_enacted := v_enacted + 1;
            -- 0081: a bay assignment must SEAT the vehicle. proceed_to_stall only moves
            -- current_stall_id and leaves current_state unchanged, so the wash/service never
            -- started, section (5) yanked the still-staged vehicle back out, and the booking
            -- died 'bay_exit_before_planned_end' -- measured 28x in one run. enter_wash /
            -- enter_service carry the state transition (in_wash_bay / in_detail_bay /
            -- in_service_bay) exactly like sections (4) and (5) already emit for their bays.
            PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_need.vehicle_id,
              CASE WHEN v_need.stall_type = 'service_bay' THEN 'enter_service' ELSE 'enter_wash' END,
              jsonb_build_object('stall_id',   v_space->>'stall_id',
                                 'booking_id', v_space->>'booking_id',
                                 'leg_id',     v_bay_leg_id,
                                 'purpose',    v_need.purpose,
                                 'reason',     'needs_card_' || v_need.purpose,
                                 'need',       v_need.svc), v_clock);
          ELSE
            v_action := v_proposal || COALESCE(v_space,'{}'::jsonb)
                        || jsonb_build_object('verb','hold_no_space',
                             'resumed_bay_work', COALESCE(v_need.is_resume,false));
            v_outcome := 'noop_no_candidate'; v_deferred := v_deferred + 1;
          END IF;
        END IF;
        v_enact_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
        -- action_context 'task_start' matches the probe context used by (4) and (5) for bay
        -- admissions; resolved_action_context 'stall_assignment' is the HONEST classification
        -- because a space really was claimed AND booked - which is also what makes bays
        -- finally countable in the enacted_stall_by_space_type metric that read 51/51 charging.
        INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
        VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','stall_assignment','vehicle',v_need.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
      END LOOP;
    END IF;
  END IF;

  -- (5) SERVICE SEQUENCING
  -- 0081: SERVICE SEQUENCING must not promote a vehicle that still owes must-do WASH or
  -- DETAIL work. That work belongs to (4b), which routes it to the wash lane. Before this guard,
  -- ottoq_l2_propose_service saw no service_bay atom on a wash-due vehicle, returned
  -- 'promote_ready', and emitted stage(ready:true) in the SAME tick (4b) routed it to the wash
  -- bay -- the vehicle oscillated and the wash never ran. Skip wash/detail-must-do vehicles here;
  -- (4b) seats them, and this loop re-sees them on a later tick once the wash is done.
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.fleet_operator_id, v.config->>'svc_step' AS svc_step
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='staged_awaiting_service'
       -- 0761 (G479, G472): passed over while the cleaning arm or a data transfer holds the car, and with
       -- bay_walkin_waits_for_the_arm while the charge arm does, as in (4b) above.
       AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
       AND NOT (public.ottoq_policy_get(p_sim_run_id, 'bay_walkin_waits_for_the_arm', 0) >= 0.5
                AND public.ottoq_vehicle_is_tethered(v.id, v_clock))
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
                        WHERE n.vehicle_id = v.id AND n.status IN ('open','in_progress') AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                          AND a->>'svc' IN ('exterior_wash','interior_deep_clean')
                          -- 0878: with service_bay_stay_by_work on, a wash still open keeps no car out of a service bay it needs
                          AND CASE WHEN v_stay_by_work
                                   THEN COALESCE(public.ottoq_service_bay_work_min(p_sim_run_id, v.id, false), 0) = 0 ELSE true END
                          AND COALESCE(a->>'must_do','false') = 'true'
                          AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))
       -- 0844: nor a car this tick has already sent to a stall ((4b) above). Admitting it again released (4b)'s booking
       -- to its first second, and the car was seated for a minute (run 0dc17f83). It is seen again next tick.
       AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_commands vc
                        WHERE vc.vehicle_id = v.id AND vc.sim_run_id = p_sim_run_id
                          AND vc.issued_at = v_clock AND vc.status = 'issued' AND vc.payload ? 'stall_id')
       -- 0845: nor a car that owes a tire job its visit does not carry (it is on the needs card alone: a car on the depot
       -- when its run began has no visit). (4b) above seats it and names the job. Admitted here, its command named no
       -- job the visit carries, and the bay exit would have credited nothing. It is seen again once the job is done.
       AND NOT public.ottoq_wheel_set_waits(v.id)   -- 0862: nor a car that waits for its wheel set (see (4b))
       AND NOT (public.ottoq_tire_job_owed(v.id, v_clock)
                AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n2, jsonb_array_elements(n2.atoms) a2
                                 WHERE n2.vehicle_id = v.id AND n2.status IN ('open','in_progress')
                                   AND COALESCE(n2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                     = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                   AND a2->>'svc' IN ('tire_replacement','tire_rotation')
                                   AND COALESCE(a2->>'status','pending') NOT IN ('done','cancelled','skipped')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT v_step_batch   /* 0892: 40 */
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('task_start','vehicle',v_req.vehicle_id,v_depot,v_clock) || jsonb_build_object('svc_step', v_req.svc_step, 'requires_charging','false','service','service');
    -- A1: cuOpt/Nemotron may propose the service order; heuristic is the fallback.
    -- 0848 (G558): an outside admit_service is taken only when this block's own heuristic would admit the car now. A
    -- proposal outlives its reason (ottoq_l2_external_proposal keeps it at least 35 real minutes, 4.7 sim-hours at 8x):
    -- made while a car's cabin clean ran at its charger post, it seated the car in a service bay for 45 minutes after the
    -- clean was done, with no service-bay work and its step need_deploy (run 02fca960, twice in 95 sim-minutes). Any other
    -- outside verb, and an outside admit the heuristic agrees with, is taken as before.
    v_proposal := ottoq_l2_external_proposal(p_sim_run_id, 'service_sequencing', 'vehicle', v_req.vehicle_id);
    IF v_proposal IS NULL
       OR (v_proposal->>'verb' = 'admit_service'
           AND (ottoq_l2_propose_service(v_req.vehicle_id, v_depot, v_ctx))->>'verb' IS DISTINCT FROM 'admit_service') THEN
      v_proposal := ottoq_l2_propose_service(v_req.vehicle_id, v_depot, v_ctx);
    END IF;
    v_prop_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('task_start','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_service(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      IF v_action->>'verb'='admit_service' THEN
        -- BAY ENTRY MOVED BELOW THE HELPER (Phase 3) -- same defect and same fix as (4).
        -- CALENDAR (service bay). CHOOSE + RECORD ONLY, never gating - same contract as (4).
        SELECT l.leg_id, (l.planned_end_sim - l.planned_start_sim)
          INTO v_bay_leg_id, v_bay_dur
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
           AND l.status = 'planned' AND l.to_stall_id IS NULL
           AND l.leg_type IN ('service','mechanical_pm','fault_repair','sensor_calibration','cosmetic_repair')
         ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
        IF v_bay_leg_id IS NULL THEN
          -- FALLBACK: adopt the leg the forward planner already booked (see section (4)).
          SELECT l.leg_id, (l.planned_end_sim - l.planned_start_sim)
            INTO v_bay_leg_id, v_bay_dur
            FROM public.ottoq_itinerary_legs l
           WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
             AND l.status IN ('planned','active')
             AND l.leg_type IN ('service','mechanical_pm','fault_repair','sensor_calibration','cosmetic_repair')
           ORDER BY (l.status = 'active') DESC, l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
        END IF;
        -- TOTAL allow-list: all five of those leg types collapse to the single legal
        -- purpose 'service'. The leg_type itself is NEVER passed through.
        v_bay_until := v_clock + GREATEST(
          COALESCE(v_bay_dur,
                   make_interval(mins => public.ottoq_service_bay_seat_base_min(p_sim_run_id, v_req.vehicle_id, NULL,
                                              ottoq_policy_get(p_sim_run_id,'service_bay_default_min',45))::int)),   -- 0842
          interval '1 minute');
        v_space := ottoq.ottoq_enact_space_assignment(p_sim_run_id, v_depot, v_req.vehicle_id,
                       'service_bay', 'service', v_clock, v_bay_until,
                       v_bay_leg_id, 'service_sequencing');
        v_bay_bkg := NULLIF(v_space->>'booking_id','')::uuid;
        IF v_bay_bkg IS NOT NULL AND v_bay_leg_id IS NOT NULL THEN
          UPDATE public.ottoq_itinerary_legs
             SET to_stall_id = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                                 WHERE b.booking_id = v_bay_bkg)
           WHERE leg_id = v_bay_leg_id;
        END IF;
        IF COALESCE((v_space->>'assigned')::boolean, false) THEN
      -- 0039: vehicle state update handled by twin on 'enter_service' command confirmation
          PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'enter_service',
                  jsonb_build_object('stall_id',   v_space->>'stall_id',
                                     'booking_id', v_space->>'booking_id',
                                     'leg_id',     v_bay_leg_id,
                                     'purpose',    'service'), v_clock);
          v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                      || jsonb_build_object('bay_booked', v_bay_bkg IS NOT NULL,
                                            'bay_purpose', 'service',
                                            'bay_stall_type', 'service_bay',
                                            'stall_id', v_space->>'stall_id',
                                            'booking_id', v_space->>'booking_id',
                                            'leg_id', v_bay_leg_id);
        ELSE
          -- NO BAY -> DO NOT ENTER ONE. Identical in effect to this proposer's own
          -- 'hold_in_queue': the vehicle stays in staged_awaiting_service and is retried.
          v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                      || jsonb_build_object('verb','hold_no_bay', 'bay_booked', false,
                                            'bay_purpose', 'service',
                                            'bay_stall_type', 'service_bay');
          v_outcome := 'noop_no_candidate'; v_enacted := v_enacted - 1; v_deferred := v_deferred + 1;
        END IF;
      ELSIF v_action->>'verb' = 'hold_in_queue' THEN
        -- SERVICE-NEED HOLD: must-do bay work outstanding and no free bay (or the
        -- shield blocked). Leave the vehicle in staged_awaiting_service - no state
        -- write at all - so the service queue keeps it instead of redeploying a
        -- vehicle with mandatory work open. The proposer bounds this with a
        -- patience threshold, so a hold can never strand a vehicle.
        NULL;
      ELSE
      -- 0469 (G200): no command. This emitted stage {ready: true} every tick for every ready car (7,686 on
        -- 317d4331) and the door maps stage to no transition; the release happens in the service flow's
        -- readiness gate, which reads the car's step. The decision row below still records the verdict.
        NULL;
      END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- A3: close the external-proposal lifecycle for this tick — consumed
  -- (entity got an enacted decision) → 'enacted'; past-freshness → 'expired'.
  UPDATE ottoq_external_proposals p
     SET status='enacted', disposition_reason='enacted_by_kernel',
         disposed_at=clock_timestamp(), disposed_tick=v_tick
   WHERE p.sim_run_id=p_sim_run_id AND p.status='pending'
     AND EXISTS (SELECT 1 FROM ottoq_decisions d
                  WHERE d.sim_run_id=p_sim_run_id AND d.tick_seq=v_tick
                    AND d.entity_id=p.entity_id AND d.outcome_status='enacted'
                    AND d.enacted_action->>'source' = p.source);
  -- honest pre-emption: the entity was decided this tick, but NOT by this proposal
  UPDATE ottoq_external_proposals p
     SET status='superseded', disposition_reason='entity_decided_by_other_proposal',
         disposed_at=clock_timestamp(), disposed_tick=v_tick
   WHERE p.sim_run_id=p_sim_run_id AND p.status='pending'
     AND EXISTS (SELECT 1 FROM ottoq_decisions d
                  WHERE d.sim_run_id=p_sim_run_id AND d.tick_seq=v_tick
                    AND d.entity_id=p.entity_id AND d.outcome_status='enacted');
  PERFORM public.ottoq_dispose_external_proposals(p_sim_run_id, v_tick, v_clock, false);

  -- ══════════════════ BUILD 3: THE INSPECT SEAM (ADDITIVE) ══════════════════
  -- 177 inspect legs ended the prior run still 'planned' across 110 arriving vehicles
  -- while 14 inspection stalls per depot sat idle, because (1) the needs card never
  -- emits 'interior_inspection', (2) this tick's bay loop filters to lanes
  -- wash_bay/detail/service_bay and inspection is lane 'cabin', and (3) inspection
  -- stalls are stall_type='staging' so no caller could address them.
  -- Placed HERE, last, on purpose: charging (3), the bay loop and service sequencing
  -- (5) have all already run, so the seam can only take vehicles nothing else claimed.
  -- It never raises (see the handler inside) -- the 2026-08-01 leg_type lesson.
  v_enacted := v_enacted + COALESCE(
    ottoq.ottoq_enact_inspection_seam(p_sim_run_id, v_depot, v_tick, v_snapshot_id, v_clock), 0);

  PERFORM ottoq.ottoq_link_bookings_to_decisions(p_sim_run_id, v_tick);

  RETURN ROW(v_tick, v_clock, v_built, v_enacted, v_overc, v_deferred, v_errored, v_disn,
             (SELECT COALESCE(SUM(total_latency_ms),0) FROM ottoq_decisions WHERE sim_run_id=p_sim_run_id AND tick_seq=v_tick))::ottoq_decide_tick_result;
END;
$function$

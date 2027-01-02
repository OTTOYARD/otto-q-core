-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (bcbd3f7a7fe357f493c63a5db1180174)
-- md5 at capture: bcbd3f7a7fe357f493c63a5db1180174
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_l2_optimize_assignments'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_l2_optimize_assignments(p_sim_run_id uuid, p_depot_id uuid, p_sim_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_n int := 0; v_veh RECORD; v_stall_id uuid; v_stall_type text; v_conn_max numeric;
  v_used uuid[] := ARRAY[]::uuid[];
  v_batch_order int;   /* 0570 (G297) */
BEGIN
  /* 0570 (G297, research wing): the order this batch hands chargers out in. 0, the default, is by battery alone, as it
     always was; 1 is the order the charge cursor serves cars. Read once per call; a run-scoped value is set only by a
     paired test. */
  v_batch_order := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_batch_order', 0), 0)::int;
  -- fresh start each tick: clear this run's prior local proposals (avoid stale accumulation)
  DELETE FROM ottoq_external_proposals
   WHERE sim_run_id = p_sim_run_id AND source = 'greedy_constrained' AND action_context = 'stall_assignment';

  FOR v_veh IN
    SELECT v.id, v.current_soc, v.target_soc, v.inlet_type, v.inlet_max_kw, v.fleet_operator_id
      FROM vehicles v
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state = 'arrived_at_gate' AND v.current_soc < COALESCE(v.target_soc, public.ottoq_default_target_soc()) - 0.5
       -- FR-3: yield to a fresh cuOpt proposal for this vehicle (cuOpt owns it this tick)
       AND NOT EXISTS (
         SELECT 1 FROM ottoq_external_proposals p
          WHERE p.sim_run_id = p_sim_run_id AND p.action_context = 'stall_assignment'
            AND p.entity_type = 'vehicle' AND p.entity_id = v.id
            -- 0259: yield to every source that DECLARES greedy_yields, not to one
            -- name. Seed: cuopt only, so this is FR-3 unchanged until a row says otherwise.
            AND p.source IN (SELECT pp.source FROM public.ottoq_proposer_precedence pp
                              WHERE pp.greedy_yields)
            AND p.status = 'pending'
            AND COALESCE(p.expires_at, p.created_at + interval '35 minutes') >= now())
     ORDER BY
       /* 0570 (G297): at charge_batch_order = 1, the cursor's own first key (ottoq_decide_tick's charge cursor, verbatim)
          and then the least slack, so the batch saves the fast chargers for the cars the cursor will serve first. At 0
          both keys are NULL for every car and sort nothing, and CASE does not run their subqueries. */
       CASE WHEN v_batch_order = 1 THEN
         COALESCE((SELECT vn.urgency = 'immediate_dispatch' FROM ottoq_visit_needs vn
                    WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress')
                      AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                        = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                    ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), false) END DESC NULLS LAST,
       CASE WHEN v_batch_order = 1 THEN public.ottoq_charge_slack_min(v.id, p_sim_run_id, p_sim_clock) END ASC NULLS LAST,
       v.current_soc ASC, v.id              -- urgency: most depleted vehicle picks first
  LOOP
    SELECT s.id, s.stall_type, s.connector_max_kw
      INTO v_stall_id, v_stall_type, v_conn_max
      FROM stalls s
      JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
     WHERE s.depot_id = p_depot_id AND s.stall_type IN ('dcfc','l2')
       AND s.current_vehicle_id IS NULL
       AND NOT (s.id = ANY(v_used))
       /* 0067: SIM domain. reservation_expires_at is stamped by ottoq_reserve_stall
          from the sim clock at every call site; comparing it to the REAL clock only worked while
          the cert's sim clock equalled the arming minute. Since 0065 pinned that clock the
          two domains sit up to ~22h apart and an expired sim reservation read as live
          forever, suppressing capacity (conservative direction -- it never stole a stall). */
       AND (s.reserved_by IS NULL OR s.reservation_expires_at <= p_sim_clock)
       AND c.station_state = 'Available'
       AND c.last_heartbeat_at >= p_sim_clock - INTERVAL '90 seconds'
       /* 0495 (G226): the calendar is a gate here too. This pick read the pointer and the charger only, so a
          charger promised to an arriving car looked free, and the charge step honoured the proposal and was refused
          at the emission gate (every refusal of its begin_charge on the canon under 0494). A candidate is now a
          charger the gate accepts for this car at this clock, as 0494 made the per-car proposer ask. */
       AND COALESCE((ottoq.ottoq_validate_assignment(v_veh.id, s.id, 'begin_charge', p_sim_clock, p_sim_run_id)->>'ok')::boolean, false)
       AND ( v_veh.inlet_type IS NULL
          OR s.connector_type = v_veh.inlet_type
          OR (s.connector_type = 'Multi' AND v_veh.inlet_type = ANY(COALESCE(s.supported_inlet_types, ARRAY[]::text[])))
          OR (s.connector_type = 'NACS'  AND v_veh.inlet_type IN ('NACS','Tesla_Proprietary')) )
     ORDER BY
       -- DCFC FIRST, L2 OVERFLOW. Lower score wins. The fast plug scores 0 for
       -- every vehicle; L2 carries a penalty large enough that no amount of
       -- distance advantage can outbid a free fast plug. L2 is therefore only
       -- ever chosen when no DCFC stall survives the filters above.
       ( CASE WHEN s.stall_type = 'dcfc' THEN 0
              ELSE ottoq_policy_get(p_sim_run_id, 'l2_overflow_penalty', 100) END )
       + COALESCE(s.distance_from_entrance, 50) * 0.1
     ASC,
       /* 0067: RUN-STABLE TIEBREAK. The score above is byte-identical for two stalls of the
          same type at the same distance, so LIMIT 1 returned heap order. Measured in re-cert
          #19 at tick 10: stalls NASH-L2-STALL-03 and NASH-L2-STALL-29 (both l2, Multi,
          distance 176) were handed to the same two vehicles in OPPOSITE order across two
          same-seed arms, and by tick 18 fifty vehicles had diverged. This depot has four such
          (type, distance) pairs, all l2 and none dcfc -- which is why #19's DCFC session count
          matched exactly (18/18) while the residue lived entirely in the L2 path. The score
          still dominates, so DCFC-first and the L2 overflow penalty are unaffected: this only
          decides among stalls that were already indistinguishable. stall_code is the idiom
          ottoq.ottoq_stall_free_between already uses; s.id closes the order absolutely. */
       s.distance_from_entrance ASC, s.stall_code ASC, s.id ASC
     LIMIT 1;

    IF v_stall_id IS NULL THEN CONTINUE; END IF;
    v_used := array_append(v_used, v_stall_id);

    INSERT INTO ottoq_external_proposals
      (sim_run_id, depot_id, action_context, entity_type, entity_id, proposal, source, status, created_at, expires_at)
    VALUES (p_sim_run_id, p_depot_id, 'stall_assignment', 'vehicle', v_veh.id,
      jsonb_build_object('abstain', false, 'resolved_action_context', 'stall_assignment', 'verb', 'assign_stall',
        'vehicle_id', v_veh.id, 'stall_id', v_stall_id, 'stall_type', v_stall_type,
        'requested_kw', ROUND((LEAST(COALESCE(v_conn_max,50), COALESCE(v_veh.inlet_max_kw,250))
            * CASE WHEN COALESCE(v_conn_max,50) <= 50 THEN 1.0
                   WHEN v_veh.current_soc < 55 THEN 0.85 WHEN v_veh.current_soc < 75 THEN 0.55 ELSE 0.30 END)::numeric, 1),
        'l2_engine', 'greedy_constrained',
        'rationale', jsonb_build_object('soc', v_veh.current_soc, 'optimizer', 'greedy_constrained', 'inlet', v_veh.inlet_type)),
      'greedy_constrained', 'pending', now(), now() + INTERVAL '120 seconds');
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END;
$function$

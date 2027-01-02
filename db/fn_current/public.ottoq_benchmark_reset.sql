-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (17986725fa7566b0c6670c58af5f3d8f)
-- md5 at capture: 17986725fa7566b0c6670c58af5f3d8f
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_benchmark_reset'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_benchmark_reset(p_depot uuid, p_arrival_soc numeric DEFAULT 30, p_target_soc numeric DEFAULT 80)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
BEGIN
  IF p_depot NOT IN (SELECT id FROM depots WHERE slug LIKE 'benchmark%') THEN
    RAISE EXCEPTION 'ottoq_benchmark_reset refuses non-benchmark depot %', p_depot;  -- safety: never reset production
  END IF;
  -- self-heal zombie runs (worker death between scoring and abort)
  UPDATE ottoq_sim_runs SET status='aborted', ended_at=now(),
         notes = COALESCE(notes,'') || ' | auto-aborted by benchmark_reset (zombie heal)'
   WHERE depot_id=p_depot AND status='running';
  UPDATE stalls SET status='available', current_vehicle_id=NULL, reserved_by=NULL, reserved_at=NULL, reservation_expires_at=NULL WHERE depot_id=p_depot;
  UPDATE ottoq_ocpp_chargers SET station_state='Available', last_heartbeat_at=now(), last_fault_code=NULL WHERE depot_id=p_depot;
  UPDATE ocpp_sessions o
     SET status='cancelled',
         -- 0233 / G36: the session's OWN run's clock, floored at its own start.
         ended_at = GREATEST(o.started_at,
                      COALESCE((SELECT r.sim_clock_current FROM public.ottoq_sim_runs r
                                 WHERE r.sim_run_id = o.sim_run_id), o.started_at)),
         stopped_reason='benchmark_reset',
         updated_at=now()
   WHERE o.depot_id=p_depot AND o.status='active';
  UPDATE vehicles SET current_state='arrived_at_gate', current_soc=p_arrival_soc, target_soc=p_target_soc,
         current_stall_id=NULL, last_state_change=now(),
         -- 0234 / G37: the tether is run-written residue too. 0053 stripped the
         -- arm residue it could see inside `config` and missed the four columns
         -- sitting beside it. Cleared in the SAME statement that moves the
         -- vehicle, which is exactly the case ottoq_arm_interlock_guard is
         -- written to permit: "including the case where this very statement is
         -- what lets go". With these NULL, sync_stall_occupancy also vacates the
         -- old stall instead of leaking it -- so both triggers agree, and neither
         -- needs a clock.
         robotic_tether_until=NULL, robotic_tether_stall_id=NULL,
         robotic_tether_direction=NULL, robotic_tether_phase=NULL,
         config=((COALESCE(config,'{}'::jsonb)-'svc_step')-'service_manifest')-'service_manifest_meta' - 'battery_soh_pct' - 'consumption_scalar' - 'charge_curve_scalar' - 'soil_rate' - 'pm_interval_km' - 'calib_interval_h' - 'service_speed_scalar' - 'wash_cadence_cycles' - 'cycles_since_wash' - 'condition_drawn_run' - 'charge_plan' - 'deploy_gate' - 'arm_fault_at' - 'arm_fault_reason' - 'arm_fault_awaiting_disposition'   -- 0053: run-written residue must not leak into the next cert arm
   WHERE home_depot_id=p_depot AND category='autonomous';
  UPDATE ottoq_visit_needs SET status='superseded'
   WHERE depot_id=p_depot AND status IN ('open','in_progress');
  UPDATE ottoq_ops_approvals SET status='expired'
   WHERE depot_id=p_depot AND status='pending';
END $function$

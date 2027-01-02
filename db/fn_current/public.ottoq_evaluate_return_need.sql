-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (be857150023d81da4f8f4e67123bf59c)
-- md5 at capture: be857150023d81da4f8f4e67123bf59c
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_evaluate_return_need'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_evaluate_return_need(p_vehicle_id uuid, p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_horizon_min numeric DEFAULT 30, p_soc_pct numeric DEFAULT NULL::numeric)
 RETURNS TABLE(should_return boolean, return_trigger text, urgency text, rung smallint, is_deferrable boolean, lead_ticks smallint, projected_eta_min numeric, evidence jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_impl_id int; v_impl record; v_row record; v_depot uuid; v_src text; v_hash text;
BEGIN
  IF p_sim_run_id IS NULL THEN
    RAISE EXCEPTION 'ottoq_evaluate_return_need requires a run scope';
  END IF;
  v_impl_id := ottoq_policy_get(p_sim_run_id, 'recall_implementation_id', 1)::int;
  SELECT i.* INTO v_impl FROM public.ottoq_recall_implementations i WHERE i.impl_id = v_impl_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ottoq_evaluate_return_need: no recall implementation with impl_id % (policy recall_implementation_id)', v_impl_id;
  END IF;

  -- 0542 (CLAUDE.md rule 9): a retired implementation decides no recall, in any run.
  IF v_impl.status = 'retired' THEN
    RAISE EXCEPTION USING ERRCODE = 'OQ211',
      MESSAGE = format('ottoq_evaluate_return_need: recall implementation %L is retired and decides no recall in any run', v_impl.implementation),
      HINT = 'Set recall_implementation_id to an active implementation.';
  END IF;

  IF v_impl.status IS DISTINCT FROM 'active'
     AND EXISTS (SELECT 1 FROM public.ottoq_sim_runs r
                  WHERE r.sim_run_id = p_sim_run_id AND r.run_by = 'production_live') THEN
    RAISE EXCEPTION USING ERRCODE = 'OQ210',
      MESSAGE = format('ottoq_evaluate_return_need: recall implementation %L is registered %L, not active; a production run does not recall real assets on it', v_impl.implementation, v_impl.status),
      HINT = 'Set recall_implementation_id to an active implementation, or mark this one active in ottoq_recall_implementations.';
  END IF;

  EXECUTE format('SELECT * FROM public.%I($1, $2, $3, $4, $5)', v_impl.evaluator_function)
     INTO v_row USING p_vehicle_id, p_sim_run_id, p_sim_clock_now, p_horizon_min, p_soc_pct;

  IF current_setting('ottoq.dryrun', true) IS DISTINCT FROM 'on' THEN
    SELECT v.home_depot_id INTO v_depot FROM public.vehicles v WHERE v.id = p_vehicle_id;
    SELECT CASE WHEN r.run_by = 'production_live' THEN 'production' ELSE 'twin' END INTO v_src
      FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
    v_hash := md5(p_vehicle_id::text
              || '|' || to_char(p_sim_clock_now AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS.US')
              || '|' || v_impl.implementation
              || '|' || COALESCE(v_row.should_return::text, '-')
              || '|' || COALESCE(v_row.return_trigger, '-')
              || '|' || COALESCE(v_row.urgency, '-')
              || '|' || COALESCE(v_row.rung::text, '-')
              || '|' || COALESCE(v_row.is_deferrable::text, '-')
              || '|' || COALESCE(v_row.lead_ticks::text, '-')
              || '|' || COALESCE(v_row.projected_eta_min::text, '-')
              || '|' || COALESCE(p_horizon_min::text, '-')
              || '|' || COALESCE(p_soc_pct::text, '-')
              || '|' || COALESCE(v_row.evidence::text, '-'));
    INSERT INTO public.ottoq_recall_decisions
      (sim_run_id, vehicle_id, depot_id, decided_at_sim, implementation, should_return, return_trigger, urgency, rung,
       is_deferrable, lead_ticks, projected_eta_min, horizon_min, soc_override, inputs, content_hash, data_source)
    VALUES
      (p_sim_run_id, p_vehicle_id, v_depot, p_sim_clock_now, v_impl.implementation, COALESCE(v_row.should_return, false),
       v_row.return_trigger, v_row.urgency, v_row.rung, v_row.is_deferrable, v_row.lead_ticks, v_row.projected_eta_min,
       p_horizon_min, p_soc_pct, COALESCE(v_row.evidence, '{}'::jsonb), v_hash, COALESCE(v_src, 'twin'));
  END IF;

  RETURN QUERY SELECT v_row.should_return, v_row.return_trigger, v_row.urgency, v_row.rung,
                      v_row.is_deferrable, v_row.lead_ticks, v_row.projected_eta_min, v_row.evidence;
END;
$function$

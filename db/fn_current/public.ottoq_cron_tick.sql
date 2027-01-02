-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (212cffadcfd27b0c1b87435bed435eeb)
-- md5 at capture: 212cffadcfd27b0c1b87435bed435eeb
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_cron_tick'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_cron_tick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE k text; base text := 'https://gxdrcyphqjzjsuhxuqtg.supabase.co/functions/v1';
        v_prun uuid;   -- 0240: the run the cuOpt gate is read off
        v_req  bigint; -- 0240: pg_net request id, so the row names its dispatch
BEGIN
  -- GATE: no started run, no work. Nothing below costs a cent while idle.
  IF NOT EXISTS (SELECT 1 FROM ottoq_sim_runs WHERE status = 'running' AND COALESCE(run_by,'') <> 'cert_harness') THEN  -- 0106: cert arms do not wake the production brain
    RETURN;
  END IF;

  -- (0) advance the WORLD (twin physics) FIRST so the brain reads FRESH state.
  BEGIN PERFORM ottoq_world_advance(); EXCEPTION WHEN OTHERS THEN RAISE WARNING 'cron world_advance: %', SQLERRM; END;

  -- (0b) hygiene: pending external proposals whose run is no longer running
  BEGIN
    UPDATE ottoq_external_proposals p SET status='expired'
     WHERE p.status='pending'
       AND NOT EXISTS (SELECT 1 FROM ottoq_sim_runs r WHERE r.sim_run_id=p.sim_run_id AND r.status='running');
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'cron proposal sweep: %', SQLERRM; END;

  SELECT decrypted_secret INTO k FROM vault.decrypted_secrets WHERE name = 'ottoq_anon_key' LIMIT 1;
  IF k IS NULL THEN RAISE WARNING 'ottoq_cron_tick: anon key missing from vault'; RETURN; END IF;

  -- (1) depot-wide re-optimize (~7s w/ cuOpt -> needs >5s pg_net default timeout)
  -- 0113: this edge function calls cuOpt DIRECTLY; a deterministic-only session gates it off.
  -- 0240 / G40 / db/checks/0158: resolved ONCE, so the gate, the ledger row
  -- and any future reader all name the same run.
  SELECT r.sim_run_id INTO v_prun FROM ottoq_sim_runs r
   WHERE r.status='running' AND COALESCE(r.run_by,'') <> 'cert_harness'
   ORDER BY r.started_at DESC LIMIT 1;
  IF ottoq_policy_get(v_prun, 'cuopt_propose_enabled', 1) > 0
     AND ottoq_policy_get(v_prun, 'agent_solver_chain_enabled', 0) < 1 THEN
  SELECT net.http_post(
    url := base || '/ottoq-orchestrate-tick',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||k,'apikey',k),
    body := jsonb_build_object('depot_id','11111111-1111-1111-1111-111111111111','submit',true,'shadow',false),
    timeout_milliseconds := 25000) INTO v_req;
  -- 0240: the DISPATCH is the database's to record. net.http_post is
  -- fire-and-forget, so every way the request can die before the function
  -- runs looks exactly like the gate never opening. This row is the
  -- difference. Whether NVIDIA was actually called is the EDGE row's to
  -- say (orchestrate-tick v9+); the two together are the full record.
  BEGIN
    INSERT INTO public.cuopt_invocation_log
      (sim_run_id, stage, tick_seq, called_at, source_note, detail)
    SELECT v_prun, 'sql_gate', r.tick_count, now(), 'cron_tick:orchestrate_dispatch',
           jsonb_build_object('request_id', v_req, 'fn', 'ottoq-orchestrate-tick',
                              'gate', 'open', 'ledgered_by', 'G40/0158')
      FROM ottoq_sim_runs r WHERE r.sim_run_id = v_prun;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING '0240 dispatch ledger failed (non-fatal): % %', SQLSTATE, SQLERRM;
  END;
  ELSIF v_prun IS NOT NULL
     AND ottoq_policy_get(v_prun, 'cuopt_propose_enabled', 1) > 0
     AND ottoq_policy_get(v_prun, 'agent_solver_chain_enabled', 0) >= 1 THEN
    v_req := public.ottoq_cuopt_refresh(v_prun);
  ELSIF v_prun IS NOT NULL THEN
  -- 0240: a CLOSED gate is a fact too. cuopt_propose_enabled defaults to 1,
  -- so a run has to opt out, and "a run was live and chose not to call cuOpt"
  -- is a different sentence from "no run was live". 0158 had to reconstruct
  -- that difference from cron durations nine days after the fact.
  BEGIN
    INSERT INTO public.cuopt_invocation_log
      (sim_run_id, stage, tick_seq, called_at, abstained_reason, source_note, detail)
    SELECT v_prun, 'sql_gate', r.tick_count, now(), 'policy_disabled',
           'cron_tick:orchestrate_dispatch',
           jsonb_build_object('fn', 'ottoq-orchestrate-tick', 'gate', 'closed',
                              'ledgered_by', 'G40/0158')
      FROM ottoq_sim_runs r WHERE r.sim_run_id = v_prun;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING '0240 gate-closed ledger failed (non-fatal): % %', SQLSTATE, SQLERRM;
  END;
  END IF;

  -- N4: OTTO-Q Prime (central orchestrator agent) — board review every ~10 min
  IF EXTRACT(MINUTE FROM now())::int % 10 < 2
     AND ottoq_policy_get(v_prun, 'agent_solver_chain_enabled', 0) < 1
     -- 0112: the agent is a policy, not a reflex. Read it off the run it would act on.
     AND ottoq_policy_get((SELECT r.sim_run_id FROM ottoq_sim_runs r
                            WHERE r.status='running' AND COALESCE(r.run_by,'') <> 'cert_harness'
                            ORDER BY r.started_at DESC LIMIT 1),
                          'orchestrator_agent_enabled', 1) > 0 THEN
    PERFORM net.http_post(
      url := base || '/ottoq-orchestrator-agent',
      headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||k,'apikey',k),
      body := jsonb_build_object('depot_id','11111111-1111-1111-1111-111111111111'),
      timeout_milliseconds := 25000);
  END IF;

  -- (2) ingress / wave-admission policy (auto day/night)
  -- 0488 (G223): ONLY WHILE A production_live RUN IS RUNNING. On a demo or validation run the metronome
  -- ticks the world and its decide path owns the gate. This call flipped cars from the gate to staged with no stall,
  -- booking, step or command, on the wall clock, and its vehicles update deadlocked the metronome's world tick.
  IF EXISTS (SELECT 1 FROM ottoq_sim_runs WHERE status = 'running' AND run_by = 'production_live') THEN
  PERFORM net.http_post(
    url := base || '/ottoq-wave-admit',
    headers := jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||k,'apikey',k),
    body := jsonb_build_object('depot_id','11111111-1111-1111-1111-111111111111','commit',true),
    timeout_milliseconds := 12000);
  END IF;
END $function$

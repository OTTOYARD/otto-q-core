-- Many cars at once, now. LAB ONLY; run by continue_day.py --surge N on a copy of a day that has been stopped at the minute of the surge.
--
-- The question (Chase, 2026-12-29): "if for some reason there's a high percentage of vehicles that need charging in a given moment,
-- what does that wait time look like?" The N emptiest cars that are out on the road at this minute are all called home in the next
-- tick: a storm, an event that ends, an outage. They are the cars that would have come home next, so each needs a real charge.
-- Every other rule of the day goes on as it was: the planner sees the called cars on their way and puts its own calls off until there is
-- a post again. The evidence of those trips carries surge = true; surge_read.py reads the result.
-- This replaces surge_return.sql, which chose the cars over again on every tick for five minutes: right on a 5-minute clock only.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE TABLE lab.surge (dispatch_id uuid PRIMARY KEY, vehicle_id uuid, soc numeric, at timestamptz);
INSERT INTO lab.surge
SELECT d.dispatch_id, v.id, v.current_soc, r.sim_clock_current
  FROM public.ottoq_sim_runs r JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.status = 'active'
  JOIN public.vehicles v ON v.id = d.vehicle_id
 WHERE r.run_by = 'ab_harness' AND r.status = 'running' AND v.category = 'autonomous'
 ORDER BY v.current_soc, v.id LIMIT current_setting('lab.surge_cars')::int;
SELECT lab.swap(lab.fn('public', 'ottoq_recall_naive_threshold_v1'),
  '  -- ===== 0018: RIDER-FLAGGED CLEANING RECALL =====',
  '  -- LAB (surge_now.sql)
  IF EXISTS (SELECT 1 FROM lab.surge s WHERE s.dispatch_id = v_v.dispatch_id) THEN
    RETURN QUERY SELECT true,''low_soc_reserve'',''urgent'',3::smallint,false,1::smallint,v_eta_min,
                        v_ev || jsonb_build_object(''surge'', true, ''why'', ''Lab surge test: these cars are all called home in the same minute.''); RETURN;
  END IF;

  -- ===== 0018: RIDER-FLAGGED CLEANING RECALL =====');
-- the planner turns down a call for the battery until a post will be open (p4_appointments.sql). This call is not its to turn down
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  'ELSIF v_should_return AND v_ret_trigger IN (''low_soc_reserve'', ''overnight_prestage'', ''wash_cadence'') THEN',
  'ELSIF v_should_return AND v_ret_trigger IN (''low_soc_reserve'', ''overnight_prestage'', ''wash_cadence'') AND v_ret_ev->>''surge'' IS DISTINCT FROM ''true'' THEN');

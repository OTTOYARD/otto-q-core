-- What if OTTO-Q called cars home as it does today? LAB ONLY; run last (run_p4.sh --rule checkin --what-if todays_calls). Never applied to production.
--
-- The second control for the planner: the engine's own calls in place of lab.appointments, with the lab's inputs. A car is called at a fixed 10%
-- battery (the founder's line; the live depot's is far higher), at night in the engine's waves as riders need fewer cars, on its wash night,
-- when a service is due, and a day after its last trip out should have ended. No call asks when a post will be open, except the night
-- wave's, which books a free post or a parking stall. A wash belongs to one night in three. run_p4.sh turns the engine's night wave back on and
-- sets its timer back to 24 hours. All else is the same as in every other day: the cars, the riders, the posts, the robots, the upkeep, the two service
-- bays, and the limit on how many cars the depot holds.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION lab.appointments(p_run uuid, p_clock timestamptz, p_tick numeric) RETURNS jsonb LANGUAGE sql STABLE AS $f$ SELECT '{}'::jsonb $f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  'ELSIF v_should_return AND v_ret_trigger IN (''low_soc_reserve'', ''overnight_prestage'', ''wash_cadence'') THEN',
  'ELSIF false THEN');
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '  IF (COALESCE(v_wash_ratio, 1) >= 0.83 AND lab.wash_line(p_sim_run_id) < 9)',
  '  IF (v_is_night
       AND COALESCE((SELECT (config->>''wash_group'')::int FROM public.vehicles WHERE id = p_vehicle_id),
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3)) = (v_sim_day % 3))');

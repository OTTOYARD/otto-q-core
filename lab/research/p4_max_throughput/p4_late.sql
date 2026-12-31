-- P4, cars that come home late. LAB ONLY; run after p4_road.sql, p4_appointments.sql and p4_racks.sql. Never applied to production.
--
-- What was missing: no car was ever late. The twin deals each trip a delay card (public.ottoq_twin_deal_eta_card): 18 trips in 100 meet one, more in
-- rain and cold, 65% of them a jam of 5 to 20 minutes, 25% heavy traffic of 20 to 45, 10% an accident of 45 to 90. It strikes while the car is out
-- at work, where it moves nothing but the trip's planned return. When OTTO-Q calls the car, its drive home is timed anew, and nothing delays that
-- drive. So every car reached the gate at the very minute its charger was planned for, in the twin's own engine as well as in this lab.
--
-- What this does: the trip's card strikes on the drive home too, at the point of the drive it names (30 to 90% of the way). The car stands in the
-- traffic for the card's minutes, its computer and cabin on. It reports its new time when it strikes, as the twin's card does out at work, and
-- OTTO-Q plans with the new time from the next minute on. Until then the plan has the old one, and the charger it counted on may stand open or go to
-- another car. On two finished days (runs 2a3253e2 and 00867e5e) 218 of 1,344 and 195 of 1,130 trips met a delay, 23 minutes on average.
-- The chance and the minutes are the twin's own assumption. Nobody has measured them for a drive home of about 20 minutes, where 18 in 100 is a lot.
-- lab_late_cars 0 turns it off: the days before rules 6.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES
  ('lab_late_cars', 'LAB: 1 = the delay card of a trip also strikes on the drive home (p4_late.sql); 0 = no car is late, as in the twin.', 1, 0, 1, 'lab.late_home')
ON CONFLICT (param_key) DO NOTHING;

-- one row for each drive home. minutes 0: on time
CREATE TABLE IF NOT EXISTS lab.late (sim_run_id uuid NOT NULL, dispatch_id uuid NOT NULL, vehicle_id uuid NOT NULL, strikes_at timestamptz NOT NULL, minutes int NOT NULL,
  cause text, told boolean NOT NULL DEFAULT false, PRIMARY KEY (sim_run_id, dispatch_id));

-- add_min: minutes the drive has just grown by. stands: the car is in it now
CREATE OR REPLACE FUNCTION lab.late_home(p_run uuid, p_dispatch uuid, p_car uuid, p_owner uuid, p_from timestamptz, p_eta numeric, p_clock timestamptz, OUT add_min int, OUT stands boolean) LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE v_card jsonb; r lab.late;
BEGIN
  add_min := 0; stands := false;
  IF ottoq_policy_get(p_run, 'lab_late_cars', 1) < 1 OR p_from IS NULL OR p_eta IS NULL THEN RETURN; END IF;
  SELECT * INTO r FROM lab.late l WHERE l.sim_run_id = p_run AND l.dispatch_id = p_dispatch;
  IF NOT FOUND THEN
    v_card := ottoq_twin_deal_eta_card(p_run, p_dispatch, (p_clock::date - DATE '2020-01-01')::int);
    INSERT INTO lab.late (sim_run_id, dispatch_id, vehicle_id, strikes_at, minutes, cause)
    VALUES (p_run, p_dispatch, p_car, p_from + make_interval(secs => round(p_eta * 60 * COALESCE((v_card->>'trigger_progress')::numeric, 0.6))),
            CASE WHEN (v_card->>'will_delay')::boolean THEN (v_card->>'delay_min')::int ELSE 0 END, v_card->>'cause')
    RETURNING * INTO r;
  END IF;
  IF r.minutes <= 0 OR p_clock < r.strikes_at THEN RETURN; END IF;
  IF NOT r.told THEN
    add_min := r.minutes;
    UPDATE lab.late SET told = true WHERE sim_run_id = p_run AND dispatch_id = p_dispatch;
    UPDATE ottoq_vehicle_dispatches
       SET return_eta_minutes = COALESCE(return_eta_minutes, 30) + r.minutes, scheduled_return_at = scheduled_return_at + make_interval(mins => r.minutes),
           eta_refreshed_at = p_clock, eta_source = 'twin_eta_delay_card:' || COALESCE(r.cause, 'unknown')
     WHERE dispatch_id = p_dispatch;
    BEGIN
      PERFORM ottoq_record_event(p_actor_type := 'av_vehicle', p_actor_id := p_car::text, p_event_type := 'fleet.arrival_delayed', p_entity_type := 'vehicle', p_entity_id := p_car,
        p_fleet_operator_id := p_owner, p_payload := jsonb_build_object('cause', r.cause, 'delay_min', r.minutes, 'on_the_way_home', true), p_severity := 'warning',
        p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_run);
    EXCEPTION WHEN OTHERS THEN NULL; END;
  END IF;
  stands := p_clock < r.strikes_at + make_interval(mins => r.minutes);
END $f$;

SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '  v_lab_working boolean;
',
  '  v_lab_working boolean;
  v_lab_late record;
');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '    IF NOT v_lab_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;',
  '    IF NOT v_lab_working THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    IF v_dispatch.status = ''returning'' THEN
      SELECT * INTO v_lab_late FROM lab.late_home(p_sim_run_id, v_dispatch.dispatch_id, v_dispatch.vehicle_id, v_dispatch.v_fleet_op, v_dispatch.returning_started_at, v_dispatch.return_eta_minutes, p_sim_clock_now);
      v_dispatch.return_eta_minutes := v_dispatch.return_eta_minutes + v_lab_late.add_min;
      IF v_lab_late.stands THEN v_avg_speed := 0; v_active_frac := 0; END IF;
    END IF;');

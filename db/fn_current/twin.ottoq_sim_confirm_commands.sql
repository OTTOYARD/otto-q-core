-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (0d08f8ed911804fcca5a56f5ffe48472)
-- md5 at capture: 0d08f8ed911804fcca5a56f5ffe48472
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('twin.ottoq_sim_confirm_commands'::regproc);
CREATE OR REPLACE FUNCTION twin.ottoq_sim_confirm_commands(p_sim_run_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_rec RECORD;
  v_executed int := 0;
  v_refused  int := 0;
  v_skipped  int := 0;
  v_now      timestamptz := COALESCE(p_clock, now());
  v_stall_ok  boolean;
  v_vehicle_ok boolean;
  v_new_state text;      -- 0039 completion: the state this command puts the vehicle in
  v_door      boolean;      -- 0861: the command's post has its charging-hall door stuck shut
  v_bay_end   timestamptz;  -- 0458 (G191): when this bay seat's contract says it ends
  -- 0652: the commands a directive payload handed in (public.ottoq_api_twin_apply_directives). Unset, as it is in
  -- every tick, this is NULL and each filter below reads TRUE, so the walk is the walk it was.
  v_only      uuid[] := CASE WHEN current_setting('ottoq.apply_only', true) ~ '^\{[0-9a-f,-]*\}$'
                             THEN current_setting('ottoq.apply_only', true)::uuid[] END;
BEGIN
  -- ═══════ ONE STALL-BEARING COMMAND PER VEHICLE PER PASS ═══════
  -- A vehicle can accumulate several conflicting stall commands before any of them is
  -- confirmed. MEASURED on run ba4470f9, vehicle d5dd0338: FOUR issued at once — two
  -- begin_charge to one stall and two proceed_to_stall to a different stall. Executing
  -- them in sequence made the car occupy a charger (which flipped it to charging_l2,
  -- i.e. mid-service) and then immediately try to leave for another stall, which the
  -- in-depot gate correctly refuses — and the refusal surfaced as a 23505 on
  -- idx_stalls_one_vehicle_per_stall that aborted the entire world tick.
  -- Only the NEWEST stall-bearing command expresses current intent; the older ones are
  -- retired as 'superseded' (a reason_code the schema already defines) rather than
  -- executed one after another.
  -- A REPEAT IS NOT A CONFLICT. See a_reissued_command_does_not_supersede_itself.
  -- cur_type/cur_stall are the NEWEST stall command's intent for this vehicle.
  -- dup_rn ranks identical (type, stall) commands OLDEST FIRST, so the one the
  -- vehicle is already acting on survives and its later echoes are retired.
  WITH stall_cmds AS (
    SELECT c.command_id,
           c.command_type,
           c.payload->>'stall_id' AS stall_id,
           first_value(c.command_type) OVER w          AS cur_type,
           first_value(c.payload->>'stall_id') OVER w  AS cur_stall,
           row_number() OVER (PARTITION BY c.vehicle_id, c.command_type, c.payload->>'stall_id'
                              ORDER BY c.issued_at ASC, c.command_seq ASC   /* 0207: issuance order; payload::text carried per-run ids */
                              /* 0060: content before the random command_id, so
                                 duplicates differing in payload retire stably */) AS dup_rn
      FROM ottoq_vehicle_commands c
     WHERE c.sim_run_id = p_sim_run_id AND c.status = 'issued' AND c.payload ? 'stall_id' AND (v_only IS NULL OR c.command_id = ANY (v_only))  /* 0652 */
    WINDOW w AS (PARTITION BY c.vehicle_id ORDER BY c.issued_at DESC, c.command_type DESC, (c.payload->>'stall_id') DESC, c.command_seq DESC   /* 0207 */
                 /* 0060: command_id is gen_random_uuid(), so on an issued_at tie a
                    per-run-random value decided which command counted as CURRENT
                    intent and which were retired as superseded. Content keys. */
                 ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
  ),
  /* 0654: a handed directive (ottoq.apply_only) is reported to the twin's log instead: the operator's ack through the
     v2 door writes the engine's row. Unset, as in every tick, this inserts nothing and the UPDATE below is as it was. */
  reported AS (
    INSERT INTO twin.ottoq_twin_operator_log (sim_run_id, command_id, outcome, reason_code, refusal_reason, walked_at, walks)
    SELECT p_sim_run_id, sc.command_id, 'refused', 'superseded',
           CASE WHEN (sc.command_type, sc.stall_id) IS DISTINCT FROM (sc.cur_type, sc.cur_stall)
                THEN 'superseded_by_newer_stall_command' ELSE 'duplicate_reissue_of_in_flight_command' END, v_now, 1
      FROM stall_cmds sc
     WHERE v_only IS NOT NULL
       AND ( (sc.command_type, sc.stall_id) IS DISTINCT FROM (sc.cur_type, sc.cur_stall) OR sc.dup_rn > 1 )
    ON CONFLICT (sim_run_id, command_id) DO UPDATE
      SET outcome = EXCLUDED.outcome, reason_code = EXCLUDED.reason_code, refusal_reason = EXCLUDED.refusal_reason,
          walked_at = EXCLUDED.walked_at, walks = twin.ottoq_twin_operator_log.walks + 1
  )
  UPDATE ottoq_vehicle_commands c
     SET status = 'refused', reason_code = 'superseded',
         confirmed_at = v_now, confirmed_by = 'otto_q_preflight_supersede',
         payload = c.payload || jsonb_build_object(
                     'refusal_reason',
                       CASE WHEN (sc.command_type, sc.stall_id)
                                 IS DISTINCT FROM (sc.cur_type, sc.cur_stall)
                            THEN 'superseded_by_newer_stall_command'
                            ELSE 'duplicate_reissue_of_in_flight_command' END,
                     'refused_at_clock', v_now)
    FROM stall_cmds sc
   WHERE c.command_id = sc.command_id AND v_only IS NULL   /* 0654 */
     AND ( (sc.command_type, sc.stall_id) IS DISTINCT FROM (sc.cur_type, sc.cur_stall)
           OR sc.dup_rn > 1 );

  -- 0086: a command whose vehicle row is GONE must be refused, not skipped.
  -- The loop below INNER JOINs vehicles, so such a command was invisible to it and
  -- stayed 'issued' forever with nothing anywhere reporting the absence.
  UPDATE ottoq_vehicle_commands c
     SET status = 'refused', reason_code = 'target_unknown',
         confirmed_at = v_now, confirmed_by = 'otto_q_missing_vehicle',
         payload = c.payload || jsonb_build_object('refusal_reason','vehicle_row_missing','refused_at_clock',v_now)
   WHERE c.sim_run_id = p_sim_run_id AND c.status = 'issued'
     AND NOT EXISTS (SELECT 1 FROM vehicles v WHERE v.id = c.vehicle_id)
     AND v_only IS NULL;   -- 0654: a handed directive is reported just below instead
  INSERT INTO twin.ottoq_twin_operator_log (sim_run_id, command_id, outcome, reason_code, refusal_reason, walked_at, walks)
  SELECT p_sim_run_id, c.command_id, 'refused', 'target_unknown', 'vehicle_row_missing', v_now, 1
    FROM ottoq_vehicle_commands c
   WHERE v_only IS NOT NULL AND c.sim_run_id = p_sim_run_id AND c.status = 'issued' AND c.command_id = ANY (v_only)
     AND NOT EXISTS (SELECT 1 FROM vehicles v WHERE v.id = c.vehicle_id)
  ON CONFLICT (sim_run_id, command_id) DO UPDATE
    SET outcome = EXCLUDED.outcome, reason_code = EXCLUDED.reason_code, refusal_reason = EXCLUDED.refusal_reason,
        walked_at = EXCLUDED.walked_at, walks = twin.ottoq_twin_operator_log.walks + 1;   -- 0654

  FOR v_rec IN
    SELECT c.command_id AS command_id, c.vehicle_id, c.command_type, c.payload, c.sim_run_id, c.issued_at,
           v.current_state, v.current_stall_id, v.current_soc
      FROM ottoq_vehicle_commands c
      JOIN vehicles v ON v.id = c.vehicle_id
     WHERE c.sim_run_id = p_sim_run_id
       AND c.status = 'issued'
       AND (v_only IS NULL OR c.command_id = ANY (v_only))   -- 0652
       AND (v_only IS NULL OR NOT EXISTS (SELECT 1 FROM twin.ottoq_twin_operator_log o
                                           WHERE o.sim_run_id = p_sim_run_id AND o.command_id = c.command_id
                                             AND o.outcome IS NOT NULL))   -- 0654: reported above in this pass
     /* ═════════ 0060: THE CONFIRM WALK IS THE SHARPEST CAPACITY GATE ═════════
        issued_at is the per-tick sim-clock batch stamp shared by every command
        in the tick, so ORDER BY it alone is heap order — and this loop does not
        merely observe: it checks stall availability and then OCCUPIES the stall
        (UPDATE stalls SET current_vehicle_id ...), so whoever is confirmed first
        takes it and every later command for that stall is refused
        'stall_unavailable'. Measured (re-cert #14, arms 1a505390/eea3a256, first
        command-stream divergence sim-min 300): arm A seated ba70312c in stall
        45014fff while arm B seated 5dfd9db9 in the same stall; the refusal sets,
        the reactor's pending queue, and every downstream reservation diverged
        from there. Same class and same shape of fix as 0059, one layer earlier
        in the pipeline. Semantics unchanged — only the order is now a function
        of the run instead of physical row order. */
     ORDER BY c.issued_at, c.vehicle_id, c.command_type, COALESCE(c.payload->>'stall_id',''), c.command_seq   /* 0207 */
  LOOP
   -- ═══════ ONE BAD COMMAND MUST NEVER TAKE DOWN THE WORLD ═══════
   -- This seam has aborted ottoq_sim_advance_tick_world three times now (42703 on a
   -- column that does not exist, 22P02 on a non-enum label, 23505 on seat exclusivity),
   -- and every time the metronome swallowed it as a RAISE WARNING while cron reported
   -- success, so the depot sat frozen and looked healthy. Each command is now its own
   -- subtransaction: a command that cannot be executed is REFUSED and the tick carries
   -- on. Refusal is already a first-class outcome here, so this adds no new vocabulary.
   BEGIN
    -- 0505 (G237): no due time. This stamped confirmed_at and executed_at at issue + 30 sim-minutes while the
    -- command executed here, now: 281 of 281 on b0fdc92b read exactly 1,800 seconds. The real acknowledgement path
    -- stamps the moment it executes, and so does this.
    
    -- Pre-execution validation
    v_stall_ok := true;
    v_vehicle_ok := true;
    v_door := false;   -- 0861
    
    -- Check stall availability for stall-specific commands
    IF v_rec.payload ? 'stall_id' THEN
      SELECT EXISTS (
        SELECT 1 FROM stalls s
        WHERE s.id = (v_rec.payload->>'stall_id')::uuid
          -- 0039 completion: a stall already holding THIS vehicle is not unavailable
          -- to it. Without this the engine re-issued begin_charge every tick for a car
          -- it had already seated and refused itself: 303 self-refusals in one run.
          AND (s.current_vehicle_id IS NULL OR s.current_vehicle_id = v_rec.vehicle_id)
          AND (s.reserved_by IS NULL OR s.reserved_by = v_rec.vehicle_id
               OR s.reservation_expires_at <= v_now)
          -- 0861: nor a charging-hall post whose door is stuck shut (0859), for any car but the one already in it. A
          -- command issued before the door stuck is refused here, and the next decide tick plans the car again.
          AND (s.current_vehicle_id IS NOT DISTINCT FROM v_rec.vehicle_id
               OR NOT COALESCE(public.ottoq_hall_door_stuck(s.id), false))
      ) INTO v_stall_ok;
      v_door := NOT v_stall_ok
                AND COALESCE(public.ottoq_hall_door_stuck((v_rec.payload->>'stall_id')::uuid), false);   -- 0861
    END IF;
    
    -- Check vehicle state compatibility
    CASE v_rec.command_type
      WHEN 'proceed_to_stall', 'begin_charge', 'enter_wash', 'enter_service' THEN
        -- Vehicle must not already be in a terminal state
        -- PRE-EXISTING DEFECT, FIXED HERE: current_state is the 17-label vehicle_state
        -- ENUM, and 'completed'/'dead' are not among its labels. Postgres therefore tried
        -- to cast the literal and raised 22P02, aborting the whole world tick -- the same
        -- failure shape as the leg_type abort: one unmapped word taking down every tick
        -- while cron reported success. Comparing as ::text makes this seam TOTAL: an
        -- unknown word can now only fail to match, never raise. Intent is unchanged.
        v_vehicle_ok := v_rec.current_state::text NOT IN ('deployed','en_route_to_depot','completed','dead');
      WHEN 'deploy', 'proceed_to_gate' THEN
        -- Vehicle must be ready to deploy
        v_vehicle_ok := v_rec.current_state::text IN ('staged_for_departure','staged_awaiting_service');
      ELSE
        v_vehicle_ok := true; -- fallback: allow unknown verbs
    END CASE;
    
    IF v_stall_ok AND v_vehicle_ok THEN
      -- Execute: null out old stall, occupy new one
      IF v_rec.payload ? 'stall_id' THEN
        UPDATE stalls SET current_vehicle_id = NULL, status = 'available'
         WHERE current_vehicle_id = v_rec.vehicle_id
           AND id <> (v_rec.payload->>'stall_id')::uuid;
        
        -- PRE-EXISTING DEFECT, FIXED HERE: this read `WHERE command_id = ...`, copied from
        -- the two `UPDATE ottoq_vehicle_commands ... WHERE command_id = v_rec.command_id`
        -- statements below. public.stalls has no command_id column, so EVERY execution of
        -- this branch raised 42703 -- which aborted ottoq_sim_advance_tick_world, which the
        -- metronome swallows as a RAISE WARNING while cron still reports success. Observed
        -- live: run 1a1b43d9 sat at tick_count = 1 for 45 minutes with next_tick_due_at
        -- still advancing. The sibling UPDATE directly above keys the same value on `id`.
        UPDATE stalls SET current_vehicle_id = v_rec.vehicle_id, status = 'occupied'
         WHERE id = (v_rec.payload->>'stall_id')::uuid;
      END IF;

      -- ═══════════ 0039 COMPLETION: A CONFIRMED COMMAND CHANGES THE VEHICLE ═══════════
      -- Migration 0039 moved the state write out of ottoq_decide_tick and into "the twin
      -- on command confirmation" -- and this function never implemented that half. It had
      -- no UPDATE vehicles at all. So a confirmed begin_charge seated the car in the stall
      -- but never made it charging_dcfc, and twin.ottoq_sim_reconcile_charge_sessions only
      -- opens a session for a vehicle ALREADY in charging_dcfc/charging_l2. The chain was
      -- cut in the middle: measured 135 begin_charge executed, 0 ocpp_sessions.
      -- It stayed invisible because this function raised 42703 on every stall-bearing
      -- command, so the tick died before anyone could observe the omission.
      --
      -- The contract is not inferred -- ottoq_decide_tick writes the target state INTO the
      -- payload as 'new_state' (charging_dcfc / charging_l2). Where an older emitter omits
      -- it, it is derived with that same expression rather than invented.
      v_new_state := NULLIF(v_rec.payload->>'new_state','');
      IF v_new_state IS NULL THEN
        v_new_state := CASE v_rec.command_type
          WHEN 'begin_charge'  THEN CASE WHEN COALESCE(v_rec.payload->>'stall_type','') = 'dcfc'
                                         THEN 'charging_dcfc' ELSE 'charging_l2' END
          WHEN 'enter_wash'    THEN CASE WHEN COALESCE(v_rec.payload->>'purpose','wash') = 'detail'
                                         THEN 'in_detail_bay' ELSE 'in_wash_bay' END
          WHEN 'enter_service' THEN 'in_service_bay'
          ELSE NULL          -- stage / hold / dispatch / proceed_to_stall carry no transition
        END;
      END IF;

      -- TOTAL FUNCTION. vehicle_state is a closed 17-label enum; an unlisted word must be
      -- unable to reach a cast. This is the same failure that took the tick down once
      -- already ('completed'/'dead' raising 22P02), so an unknown state is checked against
      -- pg_enum and simply skipped rather than risked.
      IF v_new_state IS NOT NULL
         AND EXISTS (SELECT 1 FROM pg_enum e JOIN pg_type t ON t.oid = e.enumtypid
                      WHERE t.typname = 'vehicle_state' AND e.enumlabel = v_new_state) THEN
        -- Deliberately AFTER the two stalls updates above: those release the old stall
        -- while the vehicle is still in a holding state, so trg_reassignment_guard sees
        -- nothing in progress and lets it go. Flipping the state first would make the
        -- guard treat the departure from the OLD stall as interrupting work.
        -- ══════ 0458 (G191): A SEAT IN A BAY CARRIES THE BAY CONTRACT ══════
        -- This door wrote the state and nothing else, and the service flow's STEP 1 completes an
        -- in-bay car with a null timer on its next pass -- the seam 0016 closed for
        -- ottoq_activate_due_bay_reservations and never here. Every needs-card seat on 736406cf
        -- lasted 0.95 min of 9. Same keys as 0016 and the twin's own admission: svc_step, and
        -- service_ends_at pinned to the booking's end (else the lane's own duration), floored one
        -- minute ahead. bay_need records what the seat is FOR, bound to this timer, so the exit can
        -- credit it (0458 (b)) and a stale one from an earlier seat never can.
        v_bay_end := NULL;
        IF v_new_state IN ('in_wash_bay','in_detail_bay','in_service_bay') THEN
          SELECT upper(b.during) INTO v_bay_end
            FROM ottoq_stall_bookings b
           WHERE b.booking_id = NULLIF(v_rec.payload->>'booking_id','')::uuid;
          v_bay_end := GREATEST(
                         COALESCE(v_bay_end,
                                  v_now + make_interval(secs => 60 * CASE v_new_state
                                    WHEN 'in_wash_bay'   THEN ottoq_sim_service_minutes(p_sim_run_id, 'wash_time', 9)
                                    WHEN 'in_detail_bay' THEN ottoq_sim_service_minutes(p_sim_run_id, 'detail_time', 25)
                                    ELSE ottoq_sim_service_minutes(p_sim_run_id, 'maintenance_time', 40) END)),
                         v_now + interval '1 minute');
        END IF;
        UPDATE vehicles
           SET current_state     = v_new_state::vehicle_state,
               last_state_change = v_now,
               current_stall_id  = CASE WHEN v_rec.payload ? 'stall_id'
                                        THEN (v_rec.payload->>'stall_id')::uuid
                                        ELSE current_stall_id END,
               config            = CASE WHEN v_bay_end IS NULL THEN
                                          -- 0465 (G197): a command's svc_step is applied like its new_state.
                                          -- The gate intake stages a car with `svc_step` in the payload and
                                          -- this door dropped it, so the car had no step and nothing read it.
                                          CASE WHEN NULLIF(v_rec.payload->>'svc_step', '') IS NULL THEN config
                                               ELSE jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}',
                                                              to_jsonb(v_rec.payload->>'svc_step')) END
                                        ELSE (COALESCE(config, '{}'::jsonb) - 'bay_need')
                                             || jsonb_strip_nulls(jsonb_build_object(
                                                  'svc_step', CASE WHEN v_new_state = 'in_service_bay'
                                                                   THEN 'servicing' ELSE 'washing' END,
                                                  'service_ends_at', v_bay_end::text,
                                                  'bay_need', CASE WHEN NULLIF(v_rec.payload->>'need','') IS NULL THEN NULL
                                                                   ELSE jsonb_build_object('svc', v_rec.payload->>'need',
                                                                                           'ends_at', v_bay_end::text) END)) END
         WHERE id = v_rec.vehicle_id;
        -- The reservation is now a real occupancy, exactly as 0016 stamps it: held -> active, so
        -- the calendar sweep closes it done on time and interrupted only when it is cut short.
        IF v_bay_end IS NOT NULL THEN
          UPDATE ottoq_stall_bookings
             SET state = 'active', booked_by = 'otto_q_enacted'
           WHERE booking_id = NULLIF(v_rec.payload->>'booking_id','')::uuid
             AND state = 'held';
        END IF;
      ELSIF v_rec.payload ? 'stall_id'
            AND v_rec.command_type IN ('proceed_to_stall','enter_wash','enter_service','begin_charge') THEN
        -- No mapped transition, but the car was told to stand somewhere. Keep the pointer
        -- truthful so the stall and the vehicle cannot disagree about where it is.
        UPDATE vehicles SET current_stall_id = (v_rec.payload->>'stall_id')::uuid
         WHERE id = v_rec.vehicle_id;
      END IF;
      
      IF v_only IS NOT NULL THEN   -- 0654: reported to the twin's log; the operator's ack writes the engine's row
        PERFORM twin.ottoq_twin_walk_report(p_sim_run_id, v_rec.command_id, 'executed', NULL, NULL, v_now);
      ELSE
      UPDATE ottoq_vehicle_commands
         SET status = 'executed',
             confirmed_at = v_now,
             confirmed_by = CASE WHEN COALESCE((v_rec.payload->>'apply_required')::boolean, false)
                                 THEN 'twin_auto_tech' ELSE 'otto_q_preflight' END,
             executed_at = v_now
       WHERE command_id = v_rec.command_id;
      END IF;   -- 0654
      
      v_executed := v_executed + 1;
    ELSE
      -- Refuse: command cannot be executed
      IF v_only IS NOT NULL THEN   -- 0654: reported to the twin's log; the operator's ack writes the engine's row
        PERFORM twin.ottoq_twin_walk_report(p_sim_run_id, v_rec.command_id, 'refused',
          CASE WHEN NOT v_stall_ok AND v_door THEN 'resource_faulted' WHEN NOT v_stall_ok THEN 'target_occupied' WHEN NOT v_vehicle_ok THEN 'vehicle_state_incompatible'
               ELSE 'command_malformed' END,
          CASE WHEN NOT v_stall_ok AND v_door THEN 'hall_door_stuck' WHEN NOT v_stall_ok THEN 'stall_unavailable'
               WHEN NOT v_vehicle_ok THEN format('vehicle_state_incompatible: %s', v_rec.current_state)
               ELSE 'validation_failed' END,
          v_now);
      ELSE
      UPDATE ottoq_vehicle_commands
         SET status = 'refused',
             confirmed_at = v_now,
             confirmed_by = 'otto_q_preflight_refusal',
             reason_code = CASE
               WHEN NOT v_stall_ok AND v_door THEN 'resource_faulted'   -- 0861
               WHEN NOT v_stall_ok THEN 'target_occupied'
               WHEN NOT v_vehicle_ok THEN 'vehicle_state_incompatible'
               ELSE 'command_malformed'
             END,
             payload = v_rec.payload || jsonb_build_object(
               'refusal_reason', CASE
                 WHEN NOT v_stall_ok AND v_door THEN 'hall_door_stuck'   -- 0861
                 WHEN NOT v_stall_ok THEN 'stall_unavailable'
                 WHEN NOT v_vehicle_ok THEN format('vehicle_state_incompatible: %s', v_rec.current_state)
                 ELSE 'validation_failed'
               END,
               'refused_at_clock', v_now
             )
       WHERE command_id = v_rec.command_id;
      END IF;   -- 0654
      
      v_refused := v_refused + 1;
    END IF;
   EXCEPTION WHEN OTHERS THEN
     -- Refuse THIS command, keep the world turning, and record what actually happened so
     -- the failure is visible instead of silent.
     BEGIN
       IF v_only IS NOT NULL THEN   -- 0654: reported to the twin's log; the operator's ack writes the engine's row
         PERFORM twin.ottoq_twin_walk_report(p_sim_run_id, v_rec.command_id, 'refused', 'command_malformed',
                                             left('execution_error: ' || SQLSTATE || ' ' || SQLERRM, 500), v_now);
       ELSE
       UPDATE ottoq_vehicle_commands
          SET status = 'refused',
              confirmed_at = v_now,
              confirmed_by = 'otto_q_preflight_error',
              reason_code = 'command_malformed',
              payload = payload || jsonb_build_object(
                          'refusal_reason', 'execution_error',
                          'sqlstate', SQLSTATE, 'sqlerrm', SQLERRM,
                          'refused_at_clock', v_now)
        WHERE command_id = v_rec.command_id;
       END IF;   -- 0654
     EXCEPTION WHEN OTHERS THEN NULL;
     END;
     v_refused := v_refused + 1;
     RAISE WARNING 'confirm_commands: refused % for vehicle % — % %',
       v_rec.command_type, v_rec.vehicle_id, SQLSTATE, SQLERRM;
   END;
  END LOOP;
  
  RETURN v_executed + v_refused;
END;
$function$

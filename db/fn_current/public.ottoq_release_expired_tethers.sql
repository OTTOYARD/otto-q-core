-- VERIFIED AGAINST THE LIVE CATALOG 2027-01-02: body md5 == live md5 (75cbd0a5694cb4ce38f76b64d84bd87c)
-- md5 at capture: 75cbd0a5694cb4ce38f76b64d84bd87c
-- captured 2027-01-02 after migration 0898. Live reads move on: SELECT pg_get_functiondef('public.ottoq_release_expired_tethers'::regproc);
CREATE OR REPLACE FUNCTION public.ottoq_release_expired_tethers(p_now timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
DECLARE
  v_now timestamptz;
  v_n   integer := 0;
BEGIN
  v_now := COALESCE(p_now, now());

  WITH due AS (
    -- plain SELECT: captures robotic_tether_stall_id BEFORE anything nulls it
    SELECT v.id AS vehicle_id, v.robotic_tether_stall_id AS stall_id,
           COALESCE(v.robotic_tether_direction, 'demate') AS direction
      FROM public.vehicles v
     WHERE v.robotic_tether_until IS NOT NULL
       AND v.robotic_tether_until <= v_now
       -- 0760 (G479): a demate tether is not released while the stall it held has its cleaning arm at work in the car
       -- (0758's performer, in progress on that stall). The car stays on the stall, so 0758's hold keeps the movers off
       -- it, and the first sweep after the arm's work is done releases it as before. Only 0758's dial-on starter writes
       -- the performer, so at stall_cabin_robot 0 nothing here is ever true. A visit whose atoms are not an array is
       -- read as empty: this sweep swallows its own errors, so one malformed row must not stop every release.
       AND NOT (COALESCE(v.robotic_tether_direction, 'demate') = 'demate'
                AND EXISTS (SELECT 1
                              FROM public.ottoq_visit_needs vn
                              CROSS JOIN LATERAL jsonb_array_elements(
                                CASE WHEN jsonb_typeof(vn.atoms) = 'array' THEN vn.atoms ELSE '[]'::jsonb END) a
                             WHERE vn.vehicle_id = v.id
                               AND vn.status IN ('open', 'in_progress')
                               AND a->>'performed_by' = 'stall_cabin_robot'
                               AND a->>'status' = 'in_progress'
                               AND a->>'robot_stall_id' = v.robotic_tether_stall_id::text)
                -- 0792 (G506): ...and only while the stall's charger is not Faulted. 0760's hold is for a charge that
                -- ENDED, its car at target and waiting for the arm. A charger that faulted has ended nothing: its car
                -- is re-queued to finish (rule 9), so it is released when the demate window ends, and the car's next
                -- post cleans the cabin (0764 cancels the routine, 0767 begins it again; a needed tidy goes back to
                -- pending). A stall with no charger, or a charger in any other state, holds the car as 0760 did.
                AND NOT EXISTS (SELECT 1
                                  FROM public.stalls fs
                                  JOIN public.ottoq_ocpp_chargers fc ON fc.charger_id = fs.ocpp_charger_id
                                 WHERE fs.id = v.robotic_tether_stall_id
                                   AND fc.station_state = 'Faulted'))
       -- 0859: nor while the stall's charging-hall door is stuck shut. The car has finished its charge and waits
       -- inside until the door is freed (public.ottoq_hall_doors_tick frees it at its repair). Demate only: a car
       -- still being plugged in is in its stall and charges there.
       AND NOT (COALESCE(v.robotic_tether_direction, 'demate') = 'demate'
                AND public.ottoq_hall_door_stuck(v.robotic_tether_stall_id))
       -- 0828: nor, for at most 4 minutes past the tether's end, a car cleaned AFTER its charge (0827) whose arm
       -- decision the starter has not yet taken. The starter runs once a tick; without this the sweep could free the
       -- car first, and the arm's clean was then never started (run 7a08f52a: about 4 in 10). Bounded, so a car the
       -- starter never reaches is still released.
       AND NOT (v.robotic_tether_until > v_now - interval '4 minutes'
                AND public.ottoq_awaits_arm_after_charge(v.id))
  ), cleared AS (
    UPDATE public.vehicles v
       SET robotic_tether_until = NULL,
           robotic_tether_stall_id = NULL,
           robotic_tether_direction = NULL,
           robotic_tether_phase = NULL,
           -- DEMATE ONLY, and only if the car is still pointing at the stall the
           -- arm was holding it in. An inbound tether ending means the car is
           -- arriving at that stall and must keep pointing at it.
           current_stall_id = CASE
             WHEN d.direction = 'demate'
              AND v.current_stall_id IS NOT DISTINCT FROM d.stall_id
             THEN NULL ELSE v.current_stall_id END
      FROM due d
     WHERE v.id = d.vehicle_id
    RETURNING v.id
  ), freed AS (
    -- DEMATE ONLY. An outbound tether ending means the car has left the plug and
    -- the stall is genuinely free. An inbound or charging tether ending means the
    -- car is still sitting in that stall — freeing it there would advertise an
    -- occupied stall as available and invite a second vehicle into it.
    -- COALESCE above treats a legacy NULL direction as 'demate', which is what
    -- every row written before this migration was.
    UPDATE public.stalls s
       SET current_vehicle_id = NULL,
           status = CASE WHEN s.status = 'occupied' THEN 'available' ELSE s.status END
      FROM due d
     WHERE s.id = d.stall_id
       AND d.direction = 'demate'
       AND s.current_vehicle_id = d.vehicle_id
    RETURNING s.id
  )
  SELECT count(*) INTO v_n FROM cleared;

  RETURN COALESCE(v_n, 0);
EXCEPTION WHEN OTHERS THEN
  RETURN 0;
END;
$function$

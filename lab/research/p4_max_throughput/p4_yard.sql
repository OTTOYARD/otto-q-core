-- P4, a depot that never holds more cars than it has places. LAB ONLY; run after p4_appointments.sql (its dial).
--
-- What was missing: the lab let any number of cars stand inside with no stall: 270 of 300 cars at 3 AM. The depot has 101
-- parking stalls, 30 posts and 5 bays. (It has 12 inspection spaces more, and those are kept for arriving cars: the engine's
-- own rule, "parking may not take inspection capacity". The 10 retired stalls are not used.) A car that is ready rests in a
-- parking stall, never on a post and never in a bay, because the posts and bays are for work. So two things must hold:
--   cars that rest or wait                              <= 95, six under the 101 parking stalls: a car leaving a post needs a free
--                                                          stall before the next car takes the post (at 101, five to eight cars
--                                                          stood nowhere through the night)
--   the same, plus cars on posts, plus cars driving in  <= 131
-- and a car in a bay stands in the bay. When either is passed, a finished car no rider needs goes back out and stands near
-- where riders will be. It drives nowhere while it waits (p4_road.sql). Where such cars rest is a real cost and a real
-- question, by night (a fleet of N needs about 0.9 N places at 3 AM) and, from about 400 cars, by day too.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('lab_yard_rest', 'LAB: cars that may rest or wait in the 101 parking stalls; the others are room to swap a post.', 95, 1, 5000, 'lab.yard_excess')
ON CONFLICT (param_key) DO NOTHING;
CREATE OR REPLACE FUNCTION lab.yard_excess(p_run uuid) RETURNS int LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  WITH c AS (
    SELECT count(*) FILTER (WHERE v.current_state::text = 'en_route_to_depot') AS home,
           count(*) FILTER (WHERE v.current_state::text <> 'en_route_to_depot' AND s.stall_type::text = 'dcfc') AS on_posts,
           count(*) FILTER (WHERE v.current_state::text <> 'en_route_to_depot' AND COALESCE(s.stall_type::text, '') NOT IN ('dcfc', 'wash_bay', 'service_bay')) AS resting
      FROM ottoq_sim_runs r JOIN vehicles v ON v.home_depot_id = r.depot_id AND v.category = 'autonomous' LEFT JOIN stalls s ON s.id = v.current_stall_id
     WHERE r.sim_run_id = p_run AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment') AND NOT (v.current_state::text = 'offline' AND v.current_stall_id IS NULL)
  )
  SELECT GREATEST(0, resting - ottoq_policy_get(p_run, 'lab_yard_rest', 95), home + on_posts + resting - ottoq_policy_get(p_run, 'lab_yard_places', 131))::int FROM c
$f$;
DO $do$
BEGIN
  IF pg_get_functiondef(lab.fn('twin', 'ottoq_sim_auto_dispatch_tick')) NOT LIKE '%lab.yard_excess%' THEN
    PERFORM lab.swap(lab.fn('twin', 'ottoq_sim_auto_dispatch_tick'),
      'v_to_dispatch := GREATEST(0, v_desired_deployed - v_currently_deployed);',
      'v_to_dispatch := GREATEST(0, v_desired_deployed - v_currently_deployed, lab.yard_excess(p_sim_run_id));');
  END IF;
END $do$;

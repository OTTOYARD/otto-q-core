-- Same answers, less work. LAB ONLY; run last, after every file that changes a function.
--
-- With 650 cars a simulated minute takes the engine about five seconds, and some of that is planning. PostgreSQL plans the body of an SQL function
-- again in each statement that calls it, and once more for each car when it stands inside another SQL function. The checks "may this car leave" and
-- "how full does it charge" are such functions, read hundreds of times a tick. The same text inside a PL/pgSQL function keeps its plan for the
-- session. Nothing about an answer changes: README.md, "The engine", has the test (the same minutes played with and without this file, car by car).
CREATE OR REPLACE FUNCTION lab.keep_plan(p_fn regprocedure) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE d text := pg_get_functiondef(p_fn); b text; l text;
BEGIN
  SELECT p.prosrc, g.lanname INTO b, l FROM pg_proc p JOIN pg_language g ON g.oid = p.prolang WHERE p.oid = p_fn AND NOT p.proretset;
  IF l IS DISTINCT FROM 'sql' OR position(b IN d) = 0 THEN RAISE EXCEPTION 'keep_plan: % is not an SQL function with one answer', p_fn; END IF;
  d := replace(d, b, E'\n#variable_conflict use_column\nBEGIN\n  RETURN (\n' || rtrim(b, E' \n\t;') || E'\n  );\nEND\n');
  EXECUTE regexp_replace(d, '\n LANGUAGE sql\n', E'\n LANGUAGE plpgsql\n');
END $f$;
SELECT lab.keep_plan(f::regprocedure) FROM unnest(ARRAY[
  'public.ottoq_effective_target_soc_at(uuid, timestamptz)', 'public.ottoq_default_target_soc()', 'public.ottoq_card_work_owed(uuid, uuid, timestamptz)',
  'public.ottoq_tire_job_owed(uuid, timestamptz)', 'public.ottoq_owner_departure_blocked(uuid, uuid, timestamptz)',
  'public.ottoq_departure_clear(uuid, uuid, timestamptz, boolean)']) f;
-- a dial is read about 12,000 times a tick: the tables are named in full, so the function need not set and restore the search path each time
DO $$
DECLARE d text := pg_get_functiondef('public.ottoq_policy_get(uuid, text, numeric)'::regprocedure);
BEGIN
  IF to_regclass('twin.ottoq_policy_params') IS NOT NULL OR to_regclass('ottoq.ottoq_policy_params') IS NOT NULL
     OR to_regclass('twin.ottoq_sim_runs') IS NOT NULL OR to_regclass('ottoq.ottoq_sim_runs') IS NOT NULL THEN RAISE EXCEPTION 'another table of that name comes first'; END IF;
  IF (length(d) - length(replace(d, ' FROM ottoq_', ''))) / 12 <> 4 THEN RAISE EXCEPTION 'ottoq_policy_get is not the function this file knows'; END IF;
  EXECUTE replace(d, ' FROM ottoq_', ' FROM public.ottoq_');
END $$;
ALTER FUNCTION public.ottoq_policy_get(uuid, text, numeric) RESET ALL;
-- the needs card is worked out for every car of the fleet each time it is read, four or five times a tick, and each of its readers in a tick wants
-- only cars that stand in the depot (staged_awaiting_service, arrived_at_gate, charging_dcfc). Out of 650 cars about 130 do
DO $$
DECLARE d text; f regprocedure; t text; v_mark text := E'\n        ), owed AS (';
BEGIN
  PERFORM set_config('search_path', '', true);
  d := pg_get_viewdef('public.ottoq_vehicle_needs_card'::regclass, true);
  IF (length(d) - length(replace(d, v_mark, ''))) / length(v_mark) <> 1 THEN RAISE EXCEPTION 'the needs card is not the view this file knows'; END IF;
  EXECUTE 'CREATE VIEW lab.needs_card_here AS ' || replace(d, v_mark,
    E'\n          WHERE v.current_state::text <> ALL (ARRAY[''deployed'', ''en_route_to_deployment'', ''en_route_to_depot'', ''offline'', ''tow_requested''])' || v_mark);
  FOREACH f IN ARRAY ARRAY['public.ottoq_cabin_post_stops'::regproc::regprocedure, 'public.ottoq_decide_tick'::regproc::regprocedure,
                           'twin.ottoq_sim_advance_service_flow'::regproc::regprocedure, 'ottoq.ottoq_enact_inspection_seam'::regproc::regprocedure] LOOP
    t := pg_get_functiondef(f);
    IF t !~ '(FROM|JOIN) (public\.)?ottoq_vehicle_needs_card c' THEN RAISE EXCEPTION '% does not read the needs card', f; END IF;
    EXECUTE regexp_replace(t, '(FROM|JOIN) (public\.)?ottoq_vehicle_needs_card c', '\1 lab.needs_card_here c', 'g');
  END LOOP;
  PERFORM set_config('search_path', 'public, extensions', true);
END $$;

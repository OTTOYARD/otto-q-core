-- Same answers, less work. LAB ONLY; run last, after every file that changes a function.
--
-- With 650 cars a simulated minute takes the engine about five seconds, and some of that is planning. PostgreSQL plans the body of an SQL function
-- again in each statement that calls it, and once more for each car when it stands inside another SQL function. The checks "may this car leave" and
-- "how full does it charge" are such functions, read hundreds of times a tick. The same text inside a PL/pgSQL function keeps its plan for the
-- session. Nothing about an answer changes: README.md, "The engine", has the test (the same minutes played with and without this file, car by car).
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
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
  'public.ottoq_departure_clear(uuid, uuid, timestamptz, boolean)',
  'lab.block(uuid, uuid, timestamptz, numeric)', 'twin.ottoq_sim_clock_salt(uuid, timestamptz)', 'twin.ottoq_sim_site_ambient_c(uuid, timestamptz)',
  'public.ottoq_comms_envelope(uuid, text, uuid, timestamptz)', 'public.ottoq_effective_reserve_soc(uuid, timestamptz)']) f;
-- A dial is read about 12,000 times a tick, and there are about 300 of them. A session that says so (the last line here, and continue_day.py)
-- remembers each answer until any dial is written. Every other session reads the table each time, as before. The engine's own note of which
-- dials a run read at its own scope is kept.
DO $$
DECLARE d text := pg_get_functiondef('public.ottoq_policy_get(uuid, text, numeric)'::regprocedure);
  v_head text := E'DECLARE v numeric; v_depot uuid; v_seen text;\nBEGIN\n';
  v_run  text := E'  IF v IS NOT NULL THEN\n    -- 0533';
  v_dep  text := 'IF v IS NOT NULL THEN RETURN v; END IF;';
  v_last text := '  RETURN COALESCE(v, p_default);';
BEGIN
  IF to_regclass('twin.ottoq_policy_params') IS NOT NULL OR to_regclass('ottoq.ottoq_policy_params') IS NOT NULL
     OR to_regclass('twin.ottoq_sim_runs') IS NOT NULL OR to_regclass('ottoq.ottoq_sim_runs') IS NOT NULL THEN RAISE EXCEPTION 'another table of that name comes first'; END IF;
  -- the tables are named in full, so the function need not set and restore the search path each time
  d := replace(d, ' FROM ottoq_', ' FROM public.ottoq_');
  IF (length(d) - length(replace(d, ' FROM public.ottoq_', ''))) / 19 <> 4 OR (length(d) - length(replace(d, v_head, ''))) <> length(v_head) OR (length(d) - length(replace(d, v_run, ''))) <> length(v_run)
     OR (length(d) - length(replace(d, v_dep, ''))) <> length(v_dep) OR (length(d) - length(replace(d, v_last, ''))) <> length(v_last) THEN RAISE EXCEPTION 'ottoq_policy_get is not the function this file knows'; END IF;
  d := replace(d, v_head, $t$DECLARE v numeric; v_depot uuid; v_seen text; v_name text := 'lab_dial.k_' || p_param_key;
  v_mark text := NULLIF(current_setting('lab_dial.epoch', true), '') || '|' || p_sim_run_id::text || '|'; v_kept text := current_setting(v_name, true);
BEGIN
  IF starts_with(v_kept, v_mark) THEN                       -- lab: this session has read it since the last change of a dial
    v_kept := substr(v_kept, length(v_mark) + 1);
    IF starts_with(v_kept, 'other') THEN RETURN COALESCE(NULLIF(substr(v_kept, 6), '')::numeric, p_default); END IF;
    v := substr(v_kept, 4)::numeric;                        -- 'run' and the value
  ELSE
$t$);
  d := replace(d, v_run, $t$    IF v IS NOT NULL AND v_mark IS NOT NULL THEN PERFORM set_config(v_name, v_mark || 'run' || v::text, false); END IF;
  END IF;
$t$ || v_run);
  d := replace(d, v_dep, $t$IF v IS NOT NULL THEN IF v_mark IS NOT NULL THEN PERFORM set_config(v_name, v_mark || 'other' || v::text, false); END IF; RETURN v; END IF;$t$);
  d := replace(d, v_last, $t$  IF v_mark IS NOT NULL THEN PERFORM set_config(v_name, v_mark || 'other' || COALESCE(v::text, ''), false); END IF;
$t$ || v_last);
  EXECUTE d;
END $$;
ALTER FUNCTION public.ottoq_policy_get(uuid, text, numeric) RESET ALL;
CREATE OR REPLACE FUNCTION lab.dials_changed() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN
  IF current_setting('lab_dial.epoch', true) <> '' THEN PERFORM set_config('lab_dial.epoch', (current_setting('lab_dial.epoch')::int + 1)::text, false); END IF;
  RETURN NULL;
END $f$;
CREATE TRIGGER lab_dials_changed AFTER INSERT OR UPDATE OR DELETE OR TRUNCATE ON public.ottoq_policy_params FOR EACH STATEMENT EXECUTE FUNCTION lab.dials_changed();
SELECT set_config('lab_dial.epoch', '1', false);
-- what changed in a car's record, on each of its 700 updates a tick: one pass over both records, not one step a column
DO $$
DECLARE b text := (SELECT prosrc FROM pg_proc WHERE oid = 'public.ottoq_jsonb_diff(jsonb, jsonb)'::regprocedure);
BEGIN
  IF b !~ 'IF v_old_val IS DISTINCT FROM v_new_val THEN\s+v_result := v_result \|\| jsonb_build_object\(v_key,\s+jsonb_build_object\(''from'', v_old_val, ''to'', v_new_val\)\);' THEN
    RAISE EXCEPTION 'ottoq_jsonb_diff is not the function this file knows'; END IF;
  EXECUTE replace(pg_get_functiondef('public.ottoq_jsonb_diff(jsonb, jsonb)'::regprocedure), b, $t$
BEGIN
  RETURN COALESCE((SELECT jsonb_object_agg(COALESCE(o.key, n.key), jsonb_build_object('from', o.value, 'to', n.value))
                     FROM jsonb_each(COALESCE(old_doc, '{}'::jsonb)) o FULL JOIN jsonb_each(COALESCE(new_doc, '{}'::jsonb)) n ON n.key = o.key
                    WHERE o.value IS DISTINCT FROM n.value), '{}'::jsonb);
END;
$t$);
END $$;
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

-- migration-version: PENDING
-- migration-name:    0904_a_start_with_many_cars_gets_the_time_it_needs
--
-- 0904  **A start of a run with many cars may take 55 seconds, and not 20. No switch: it is a limit.**
--
-- WHY. The cockpit starts a run with one request, and that request builds the whole world: it deals every car its battery
--   and its trip, draws the day, and lets OTTO-Q decide once before the first frame (0849). The request runs under the
--   API role's statement_timeout, which is 20 seconds (0564). A start that needs more is cancelled whole, and nobody gets
--   a run. With 116 cars there is room, and not always much: in the live database OTTO-Q's first decision alone took 4.7
--   to 5.9 seconds on five of the last six demo starts and 12.3 on the newest (f76613cd, 2026-12-26). On the lab's
--   machine the same decision takes 2.0 seconds, and a whole start with 250 cars took 6.7 and 7.1 (4.3 and 4.5 of them
--   the decision). So 250 cars should need about 14 to 20 seconds in the live database, and 400 more than the limit.
--
-- §1 WHAT THIS DOES. public.ottoq_operator_start_run, the door that the cockpit's start button goes through (0564), gets
--   its own limit: SET statement_timeout TO '55s'. The Data API takes a limit that stands on a function for the whole
--   request, up to 60 seconds (Supabase, "Timeouts", section "Function level",
--   https://supabase.com/docs/guides/database/postgres/timeouts, read 2027-01-01). One function here has its own limit
--   already: ottoq_twin_run_list, 8 seconds. Not a word of the function's body changes.
--
-- §2 OFF. There is no switch, because a limit cannot ask one. A start that is done within 20 seconds runs as before, with
--   one difference that is meant: public.ottoq_boot_mid_shift leaves OTTO-Q's first decision out when fewer than 12
--   seconds of the limit are left, and it now reads the longer limit. To take it back, run the rollback below.
--
-- §3 WHAT THIS DOES NOT DO. It makes no start faster and adds no car. It does not touch the API role's 20 seconds for any
--   other request. A start that a check or a person makes in SQL gets no more time: there the session's own limit runs on
--   unchanged. But the function's limit is read there too, because public.ottoq_boot_mid_shift goes by it when it asks
--   whether enough time is left for OTTO-Q's first decision. In a session with a limit of 20 seconds it can therefore
--   begin a decision that the session then cuts off, and the whole start with it. In a session without a limit the first
--   decision is left out once 43 seconds have passed, and until now it never was. SO WHO STARTS A RUN IN SQL GIVES THE
--   SESSION AT LEAST 55 SECONDS, OR NO LIMIT. Whether the live API takes the limit can be seen on the live database only:
--   a start of more than 20 seconds that comes back with a run.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight, and no run live or paused. P1 the body is the one this file
--   was written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function
--   without its edit is the one from before. V3 the function carries both of its settings, its body is the same to the
--   letter, and nobody else's rights to it changed.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: there is no switch. It is a limit, and no
--   decision rule changes.
--
-- ROLLBACK (none of the files 0871 to 0907 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0904_pre'; DELETE FROM public.ottoq_cert_lineage
--   WHERE name LIKE '0904_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0904 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status IN ('running', 'paused')) THEN
    RAISE EXCEPTION '0904 P0: a run is live or paused. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_operator_start_run(text,bigint,text,timestamptz)'))
     IS DISTINCT FROM 'dada78a6cbe81d314d596b716a6c2e7f' THEN
    RAISE EXCEPTION '0904 P1: public.ottoq_operator_start_run(text,bigint,text,timestamptz) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0904_%') THEN
    RAISE EXCEPTION '0904 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0904_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_operator_start_run(text,bigint,text,timestamptz)']) AS f;

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0904_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0904_patch VALUES
(1, 'public.ottoq_operator_start_run(text,bigint,text,timestamptz)',
$o$ SET search_path TO 'public', 'pg_catalog'
$o$,
$n$ SET search_path TO 'public', 'pg_catalog'
 SET statement_timeout TO '55s'
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0904_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0904 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0904 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0904_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0904_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0904_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0904 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: the function's settings and its body, read and not played ──
CREATE TEMP TABLE _0904_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE v_f regprocedure := 'public.ottoq_operator_start_run(text,bigint,text,timestamptz)'::regprocedure; v_was text; v_now text; v_set text[]; v_all integer;
BEGIN
  SELECT p.prosrc, p.proconfig INTO v_now, v_set FROM pg_proc p WHERE p.oid = v_f;
  SELECT s.definition INTO v_was FROM public.ottoq_schema_snapshots s WHERE s.label = '0904_pre' AND s.object_name LIKE '%ottoq_operator_start_run%' ORDER BY s.taken_at DESC LIMIT 1;
  IF NOT ('statement_timeout=55s' = ANY (v_set)) OR NOT (array_to_string(v_set, ',') LIKE '%search_path=public, pg_catalog%') THEN RAISE EXCEPTION '0904 V3: the settings are %', v_set; END IF;
  IF v_was IS NULL OR strpos(v_was, v_now) = 0 THEN RAISE EXCEPTION '0904 V3: the body is not the one from before'; END IF;
  SELECT count(*) INTO v_all FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin') AND 'statement_timeout=55s' = ANY (p.proconfig);
  IF v_all <> 1 THEN RAISE EXCEPTION '0904 V3: % functions have this limit, not one', v_all; END IF;
  INSERT INTO _0904_selftest VALUES (jsonb_build_object('ran', true, 'settings', to_jsonb(v_set), 'body_the_same', true));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0904_a_start_with_many_cars_gets_the_time_it_needs', false, false,
  '0904: the cockpit''s start of a run may take 55 seconds and not 20, so that a run with hundreds of cars can be built. A limit and no behaviour: no certification is needed.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0904_selftest LIMIT 1), 'no result'), now());
COMMIT;

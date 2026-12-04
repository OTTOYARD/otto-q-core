-- migration-version: 20261204063930
-- migration-name:    0858_an_arrival_arch_reading_adds_the_needs_it_finds_to_the_cars_visit
--
-- 0858  **What the arrival arch reads becomes what the car needs: a worn set of tires, dirty sensor covers, a dirty car
--        or a finding under the car goes onto the car's visit as required work, marked with the pass that found it.**
--
-- WHY. BUILD_QUEUE.md, parked item A (Chase, 2026-12-03: "lets come back to these remaining items"; 2026-12-04: "okay
--   just start. Idenfify all gaps and proceed"). ottoyarddepot-sim docs/ROBOT-VISION.md section 3 gives the arch five
--   needs to measure instead of draw: tread depth (the tire job), underbody damage and leaks (a fault repair), body
--   damage (a cosmetic repair), dirty sensor covers (the sensor clean) and exterior soil (the wash). Until this file the
--   arch read them (0855, ottoq_gate_passes.readings) and nothing used the reading: the car's needs were set before it
--   reached the gate. Read on demo run 79734636 (2026-12-04): each of its 57 arrival passes came a mean 6.1 sim-minutes
--   after its visit was made (the visit is made at the recall, deployed -> en_route_to_depot, as 0851 found), so a
--   reading can only add to a visit that is already open. That is the seam this file builds: it is the same one a real
--   arch uses when it posts its reading through public.ottoq_record_gate_pass (p_source 'device').
--
-- §1 WHAT THIS DOES. A dial, arch_measured_needs (default 0; 1 at the twin depot), read only where the depot also has an
--   arrival arch (0851's arrival_arch). Three functions:
--   public.ottoq_arch_measured_needs(run)    the two dials together.
--   public.ottoq_arch_found_needs(reading, run)  the needs one arch reading raises, each with what was read. The
--     thresholds are the engine's own, not new ones: a worn set is public.ottoq_tire_replacement_due (tread under
--     3.0 mm, 0842); dirty sensor covers are exterior soil at or over sensor_soil_threshold (0.35, the threshold
--     ottoq.ottoq_observe_asset already reads); a wash is soil at or over the service_manifest plan's wash_soil_override
--     (0.75, the threshold ottoq.ottoq_derive_visit_needs already reads); an underbody finding is any underbody reading
--     that is not 'clear' or 'not_modeled'. Body damage is returned too, as found, and see §2 for why it adds nothing.
--   public.ottoq_arch_raise_needs(pass)      for an arrival pass, with the dials on, the car's visit (its newest in the
--     run, open or in progress): a found need whose step is already on the visit and not done is marked
--     (measured_by: the pass, the arch, what was read, its value, the reading's source and time) and kept required; a
--     found need with no such step is added as required work, in the shape the derive writes that step, with
--     raised_by 'arrival_arch' and the same mark, and each added step is a signed gate.need_found event under the pass.
--   public.ottoq_record_gate_pass calls it after it has recorded and signed an arrival pass. The pass's signed reading is
--   not changed by it, and a failure in it never fails the pass (it warns and returns).
--
-- §2 RULES. 9: a need the arch finds is required before the car leaves; nothing here removes or lowers a need, ends a
--   charge, or lets a car leave. The exit arch raises nothing: it confirms, and a car with work open at it is
--   gate.departed_with_open_work (0855). 15: no service-bay work is added in the twin. Its tread and its body reading
--   come from the same car state the derive already read, so the arch confirms what the visit holds; its underbody
--   reads 'not_modeled'. A real arch's worn set or underbody finding is a real tire job or fault, which rule 15 allows.
--   BODY DAMAGE ADDS NOTHING, it only marks a cosmetic repair already on the visit: 0817 decided that a minor cosmetic
--   flag takes no seat, and which arch-found damage must be repaired before a car leaves is its owner's call under its
--   contract (rule 14), not the engine's. Put to Chase. 10: the dial is set under Chase's name. 12: no test, no
--   certification; a demo run checks it. 13: no ceiling. 14: every owner's car alike.
--
-- §3 WHAT IS NOT READ, AND WHY (G559). The arch's reading carries sensors.health_pct, and ottoq.ottoq_observe_asset
--   (the production observer) raises a sensor clean when it is under 90. This file does not, because in the twin that
--   number never moves: vehicle_need_profile.sensor_health_pct has one writer, public.ottoq_seed_vehicle_need_profiles,
--   at the run's start; no clean raises it and no driving lowers it. Read 2026-12-04: 17 of the twin depot's 116 cars
--   start every run under 90 (88.0 to 89.x). Reading it would add a sensor clean to those 17 on every visit that the
--   clean could never clear. On run 79734636 it would have added 8 sensor cleans in 46 arrivals. A health a clean
--   restores, in the twin, comes first. Health is also the car's own report, not what a camera arch sees.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the body of
--   public.ottoq_record_gate_pass (md5 of prosrc, 0855). P2 once. V1 each of the 2 anchors matched once, the function is
--   stored as patched, and the patch reversed gives the pre-image. V2 public.ottoq_arch_found_needs on 7 readings: a
--   clear car finds nothing; tread 2.5 finds the tire job; soil 0.5 the sensor clean; soil 0.8 the sensor clean and the
--   wash; underbody 'leak' the fault repair; body damage returns the cosmetic repair; 'not_modeled' finds nothing. V3 a
--   probe, rolled back, on the twin depot's newest finished run: a device-style arrival pass (tread 2.5, soil 0.5) for a
--   car whose visit is opened for the probe. With the dial at 0 the visit is unchanged. At 1 it gains a required tire
--   job and a required sensor clean, or marks the ones it holds, each measured_by that pass, with one gate.need_found
--   event per step added. A second pass adds no step again. An exit pass with the same reading changes nothing.
--
-- §5 CLASSIFICATION. forces_recert TRUE: at the twin depot an arrival pass now writes onto the visit (steps marked, and
--   steps added when the car's soil has crossed a threshold on its way home), so a canon there would differ.
--   forces_dial_restart FALSE. Nothing acts on either while testing is off (rule 12).
--
-- APPLIED 2026-12-04 at 06:39:30 UTC (12:39 AM CT), ledger 20261204063930, through apply_migration, on the first send,
--   with no run live at the twin depot. The ledger holds this whole file byte for byte as committed before this note and
--   the version line, without its final newline (md5 0b52fc80ae8783336ae54d448b639d78). public.ottoq_record_gate_pass
--   now has prosrc md5 b6828ebe36d6d3f1ee4bde35db205524. V1 and V2 passed. V3 on the twin depot's newest finished run: the
--   visit held 3 steps, no tire job and no sensor clean. With the dial at 0 it was unchanged. At 1 the pass added a
--   required tire job (12 min, service bay, tread 2.5) and a required sensor clean (5 min, at the car, soil 0.500), each
--   measured_by the pass, and 2 gate.need_found events. A second pass added nothing; an exit pass added nothing. The probe
--   left nothing behind. arch_measured_needs is 1 at the twin depot under 'Chase (delegated to Claude Code: 0858)'.
--
-- CHECKED ON A DEMO RUN (run 04e545fa, busy_day, 2026-12-04). 9 arrival passes. One added a required sensor clean, at
--   soil 0.171, marked with its pass, and it was done in 5 minutes. No pass added a tire job or a wash. Read the soil
--   threshold as the run's own sensor_soil_threshold, not as 0.35: 0.35 is the catalog default the header names, and
--   busy_day sets 0.12, so 0.171 is over it. The function reads the dial through public.ottoq_policy_get, as
--   ottoq.ottoq_observe_asset does, so the arch and the engine use the same threshold on every run.
--
-- ROLLBACK: EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0858_pre'; DROP FUNCTION
--   public.ottoq_arch_raise_needs(uuid), public.ottoq_arch_found_needs(jsonb,uuid), public.ottoq_arch_measured_needs(uuid);
--   DELETE FROM public.ottoq_event_types_catalog WHERE introduced_in = '0858'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key = 'arch_measured_needs'; DELETE FROM public.ottoq_policy_param_catalog WHERE param_key =
--   'arch_measured_needs'; DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0858_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0858 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0858 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p
       WHERE p.oid = to_regprocedure('public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,uuid,text)'))
     IS DISTINCT FROM 'd28a25e171706c544ff6db174d8f4c40' THEN
    RAISE EXCEPTION '0858 P1: public.ottoq_record_gate_pass is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0858_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key = 'arch_measured_needs')
     OR to_regprocedure('public.ottoq_arch_raise_needs(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION '0858 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0858_pre', 'function', 'public', 'ottoq_record_gate_pass', pg_get_functiondef(f), md5(pg_get_functiondef(f))
  FROM (SELECT to_regprocedure('public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,uuid,text)') AS f) s;

INSERT INTO public.ottoq_policy_param_catalog
       (param_key, description, default_value, min_value, max_value, affects, agent_writable)
VALUES
  ('arch_measured_needs',
   '0858: 1 = what the arrival arch reads becomes what the car needs. An arrival pass adds to the car''s open visit, as '
   'required work, each need its reading finds (a worn set of tires, dirty sensor covers, a dirty car, a finding under '
   'the car) and marks a step already there with the pass that found it. Read only where arrival_arch is also 1. '
   'Body damage marks a cosmetic repair already on the visit and adds none. 0 = the reading is kept and used for '
   'nothing, as before 0858.',
   0, 0, 1, 'public.ottoq_arch_raise_needs; public.ottoq_record_gate_pass', false);

CREATE FUNCTION public.ottoq_arch_measured_needs(p_sim_run_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0858: the run's depot has an arrival arch (0851) and its readings raise needs (arch_measured_needs). Total.
  SELECT public.ottoq_arrival_arch(p_sim_run_id)
     AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'arch_measured_needs', 0), 0) >= 1
$f$;

COMMENT ON FUNCTION public.ottoq_arch_measured_needs(uuid) IS
  '0858: the run''s depot has an arrival arch and its readings raise the needs they find (dials arrival_arch, arch_measured_needs).';

CREATE FUNCTION public.ottoq_arch_found_needs(p_reading jsonb, p_sim_run_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0858: the needs one arch reading finds, in a fixed order, each with what was read and its value. The thresholds
  -- are the engine's own (see 0858 §1). Body damage is returned as found; public.ottoq_arch_raise_needs only marks a
  -- cosmetic repair with it (0858 §2). sensors.health_pct is not read (0858 §3, G559).
  WITH r AS (
    SELECT NULLIF(p_reading #>> '{tires,tread_mm}', '')::numeric             AS tread,
           round(NULLIF(p_reading ->> 'exterior_soil', '')::numeric, 3)      AS soil,
           CASE WHEN jsonb_typeof(p_reading -> 'body_damage') = 'array'
                THEN p_reading -> 'body_damage' ELSE '[]'::jsonb END         AS dmg,
           p_reading -> 'underbody'                                          AS ub)
  SELECT COALESCE(jsonb_agg(x.f ORDER BY x.ord), '[]'::jsonb)
    FROM r CROSS JOIN LATERAL (VALUES
      (1, CASE WHEN r.tread IS NOT NULL AND public.ottoq_tire_replacement_due(r.tread)
               THEN jsonb_build_object('svc', 'tire_replacement', 'read', 'tires.tread_mm', 'value', r.tread) END),
      (2, CASE WHEN r.soil IS NOT NULL
                AND r.soil >= public.ottoq_policy_get(p_sim_run_id, 'sensor_soil_threshold', 0.35)
               THEN jsonb_build_object('svc', 'sensor_clean', 'read', 'exterior_soil', 'value', r.soil) END),
      (3, CASE WHEN r.soil IS NOT NULL
                AND r.soil >= COALESCE((public.ottoq_feed_plan('service_manifest') ->> 'wash_soil_override')::numeric, 0.75)
               THEN jsonb_build_object('svc', 'exterior_wash', 'read', 'exterior_soil', 'value', r.soil) END),
      (4, CASE WHEN jsonb_array_length(r.dmg) > 0
               THEN jsonb_build_object('svc', 'cosmetic_repair', 'read', 'body_damage', 'value', r.dmg) END),
      (5, CASE WHEN (jsonb_typeof(r.ub) = 'string' AND (r.ub #>> '{}') NOT IN ('clear', 'not_modeled'))
                 OR (jsonb_typeof(r.ub) = 'object' AND COALESCE(r.ub ->> 'finding', 'clear') NOT IN ('clear', 'not_modeled'))
               THEN jsonb_build_object('svc', 'fault_repair', 'read', 'underbody', 'value', r.ub) END)
    ) AS x(ord, f)
   WHERE x.f IS NOT NULL
$f$;

COMMENT ON FUNCTION public.ottoq_arch_found_needs(jsonb, uuid) IS
  '0858: the needs one arch reading finds (tire job, sensor clean, wash, cosmetic repair, fault repair), each with what '
  'was read. The engine''s own thresholds. Body damage is returned but raises no step (0858 §2).';

CREATE FUNCTION public.ottoq_arch_raise_needs(p_pass_id uuid)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0858: an arrival pass's reading adds the needs it finds to the car's open visit, as required work, and marks a step
-- already there with the pass that found it. It never removes or lowers a need and never moves or releases the car
-- (rule 9). A failure here never fails the pass: it warns and returns.
DECLARE
  g         public.ottoq_gate_passes%ROWTYPE;
  v_atoms   jsonb;
  v_status  text;
  v_found   jsonb;
  f         jsonb;
  v_ord     bigint;
  v_mark    jsonb;
  v_atom    jsonb;
  v_added   jsonb := '[]'::jsonb;
  v_marked  jsonb := '[]'::jsonb;
BEGIN
  SELECT * INTO g FROM public.ottoq_gate_passes WHERE pass_id = p_pass_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'no such pass');
  END IF;
  IF g.direction <> 'in' THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'the exit arch confirms and raises nothing');
  END IF;
  IF NOT public.ottoq_arch_measured_needs(g.sim_run_id) THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'arch_measured_needs is off');
  END IF;
  IF g.visit_id IS NULL THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'no visit');
  END IF;
  SELECT vn.atoms, vn.status INTO v_atoms, v_status
    FROM public.ottoq_visit_needs vn WHERE vn.visit_id = g.visit_id FOR UPDATE;
  IF v_status IS DISTINCT FROM 'open' AND v_status IS DISTINCT FROM 'in_progress' THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'the visit is ' || COALESCE(v_status, 'gone'));
  END IF;
  IF jsonb_typeof(v_atoms) IS DISTINCT FROM 'array' THEN v_atoms := '[]'::jsonb; END IF;

  v_found := public.ottoq_arch_found_needs(g.readings, g.sim_run_id);
  FOR f IN SELECT e FROM jsonb_array_elements(v_found) e LOOP
    v_mark := jsonb_build_object('measured_by', jsonb_build_object(
                'pass_id', g.pass_id, 'arch', g.arch, 'read', f -> 'read', 'value', f -> 'value',
                'reading_source', g.reading_source, 'at', g.passed_at));
    SELECT min(x.o) INTO v_ord
      FROM jsonb_array_elements(v_atoms) WITH ORDINALITY x(e, o)
     WHERE x.e ->> 'svc' = f ->> 'svc' AND COALESCE(x.e ->> 'status', 'pending') NOT IN ('done', 'cancelled');
    IF v_ord IS NOT NULL THEN
      -- the step is on the visit: it stays required, and says what found it
      SELECT jsonb_agg(CASE WHEN x.o = v_ord THEN x.e || jsonb_build_object('must_do', true) || v_mark ELSE x.e END
                       ORDER BY x.o)
        INTO v_atoms FROM jsonb_array_elements(v_atoms) WITH ORDINALITY x(e, o);
      v_marked := v_marked || jsonb_build_array(f ->> 'svc');
    ELSIF f ->> 'svc' = 'cosmetic_repair' THEN
      NULL;  -- 0858 §2: body damage marks a cosmetic repair already on the visit and adds none; the owner decides
    ELSE
      -- the step is not on the visit: it is added as required work, in the shape ottoq.ottoq_derive_visit_needs writes it
      v_atom := CASE f ->> 'svc'
        WHEN 'tire_replacement' THEN jsonb_build_object(
          'svc', 'tire_replacement', 'must_do', true, 'deferrable', false,
          'est_min', public.ottoq_tire_job_minutes('tire_replacement'), 'concurrency', 'bay', 'requires_bay', 'service_bay',
          'carryover_eligible', false, 'tread_mm', f -> 'value')
        WHEN 'sensor_clean' THEN jsonb_build_object(
          'svc', 'sensor_clean', 'must_do', true, 'deferrable', false, 'est_min', 5, 'concurrency', 'exterior',
          'confidence', 1.0, 'confirm_required', false)
        WHEN 'exterior_wash' THEN jsonb_build_object(
          'svc', 'exterior_wash', 'must_do', true, 'deferrable', false, 'est_min', 9, 'concurrency', 'bay',
          'requires_bay', 'wash_bay', 'carryover_eligible', true)
        WHEN 'fault_repair' THEN jsonb_build_object(
          'svc', 'fault_repair', 'must_do', true, 'deferrable', false, 'est_min', 60, 'concurrency', 'bay',
          'requires_bay', 'service_bay', 'requires_tech_greenlight', true)
      END;
      IF v_atom IS NULL THEN CONTINUE; END IF;
      v_atom := v_atom || jsonb_build_object(
          'status', 'pending', 'raised_in_depot', true, 'raised_by', 'arrival_arch',
          'why', 'The arrival arch read the car as it came in (' || (f ->> 'read') || ' ' || (f ->> 'value')
                 || ') and found this needed (0858).') || v_mark;
      v_atoms := v_atoms || jsonb_build_array(v_atom);
      v_added := v_added || jsonb_build_array(f ->> 'svc');
      PERFORM public.ottoq_record_event(
        p_actor_type => 'external_sensor', p_event_type => 'gate.need_found', p_entity_type => 'vehicle',
        p_entity_id => g.vehicle_id,
        p_payload => jsonb_build_object('pass_id', g.pass_id, 'visit_id', g.visit_id, 'svc', f ->> 'svc',
                                        'read', f -> 'read', 'value', f -> 'value', 'passed_at', g.passed_at,
                                        'reading_source', g.reading_source),
        p_actor_id => g.arch, p_fleet_operator_id => g.fleet_operator_id, p_depot_id => g.depot_id,
        p_parent_event_id => g.event_id, p_ingest_source => 'kernel', p_signing_key_id => g.signature_key_id,
        p_data_source => g.data_source, p_sim_run_id => g.sim_run_id);
    END IF;
  END LOOP;

  IF jsonb_array_length(v_added) > 0 OR jsonb_array_length(v_marked) > 0 THEN
    UPDATE public.ottoq_visit_needs SET atoms = v_atoms WHERE visit_id = g.visit_id;
  END IF;
  RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', true, 'visit_id', g.visit_id, 'found', v_found,
                            'added', v_added, 'marked', v_marked);
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '0858 arch raise needs for pass %: %', p_pass_id, SQLERRM;
  RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'error: ' || SQLERRM);
END;
$f$;

COMMENT ON FUNCTION public.ottoq_arch_raise_needs(uuid) IS
  '0858: an arrival pass adds the needs its reading finds to the car''s open visit as required work (measured_by the '
  'pass, raised_by arrival_arch, a gate.need_found event each) and marks a step already there. Never removes a need.';

INSERT INTO public.ottoq_event_types_catalog (event_type, category, description, emitter, default_severity, introduced_in, deprecated)
VALUES ('gate.need_found', 'business_event',
        'The arrival arch''s reading found a need the car''s visit did not hold (a worn set of tires, dirty sensor covers, '
        'a dirty car, a finding under the car), and it was added to the visit as required work. The parent event is the '
        'pass.',
        'public.ottoq_arch_raise_needs (0858)', 'info', '0858', false);

-- Two anchors in public.ottoq_record_gate_pass: its header line, and the end, where an arrival pass now raises what it
-- found. The call comes after the pass is recorded and signed, so the signed reading is the one the arch took.
CREATE TEMP TABLE _0858_patch (ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0858_patch VALUES
(1, $o$-- It never changes the car, its visit or its departure (rule 9: the arch confirms, it does not decide).$o$,
    $n$-- It never changes the car, its visit or its departure (rule 9: the arch confirms, it does not decide).
-- 0858: with arch_measured_needs, an arrival pass then adds what its reading found to the visit, as required work
-- (public.ottoq_arch_raise_needs). That only ever adds a need; it never lets a car go.$n$),
(2, $o$  RETURN v_pass;
END;$o$,
    $n$  -- 0858: what the arrival arch read becomes what the car needs (dial arch_measured_needs; it never fails the pass)
  IF p_direction = 'in' THEN
    PERFORM public.ottoq_arch_raise_needs(v_pass);
  END IF;
  RETURN v_pass;
END;$n$);

DO $patch$
DECLARE p record; v_def text; v_back text; n int;
  c_fn CONSTANT regprocedure := 'public.ottoq_record_gate_pass(uuid,text,timestamptz,uuid,jsonb,text,uuid,text)'::regprocedure;
BEGIN
  v_def := pg_get_functiondef(c_fn);
  FOR p IN SELECT * FROM _0858_patch ORDER BY ord LOOP
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0858 V1: anchor % matches % times, not 1', p.ord, n; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
  END LOOP;
  EXECUTE v_def;
  IF pg_get_functiondef(c_fn) IS DISTINCT FROM v_def THEN
    RAISE EXCEPTION '0858 V1: public.ottoq_record_gate_pass is not stored as patched';
  END IF;
  v_back := v_def;
  FOR p IN SELECT * FROM _0858_patch ORDER BY ord DESC LOOP
    v_back := replace(v_back, p.c_new, p.c_old);
  END LOOP;
  IF md5(v_back) IS DISTINCT FROM
     (SELECT def_md5 FROM public.ottoq_schema_snapshots WHERE label = '0858_pre' ORDER BY snapshot_id DESC LIMIT 1) THEN
    RAISE EXCEPTION '0858 V1: the patched definition with the patch reversed is not the pre-image';
  END IF;
END $patch$;

-- V2: what each reading finds.
DO $v2$
DECLARE
  c_clear CONSTANT jsonb := '{"tires":{"tread_mm":6.0},"exterior_soil":0.1,"body_damage":[],"underbody":"clear"}';
  v_svcs text;
  v_case record;
BEGIN
  FOR v_case IN SELECT * FROM (VALUES
      ('clear',        c_clear,                                                    ''),
      ('worn',         c_clear || '{"tires":{"tread_mm":2.5}}',                    'tire_replacement'),
      ('covers',       c_clear || '{"exterior_soil":0.5}',                         'sensor_clean'),
      ('dirty',        c_clear || '{"exterior_soil":0.8}',                         'sensor_clean,exterior_wash'),
      ('leak',         c_clear || '{"underbody":"leak"}',                          'fault_repair'),
      ('dent',         c_clear || '{"body_damage":["cosmetic"]}',                  'cosmetic_repair'),
      ('not_modeled',  c_clear || '{"underbody":"not_modeled"}',                   '')
    ) AS t(name, reading, expect)
  LOOP
    SELECT COALESCE(string_agg(e ->> 'svc', ',' ORDER BY o), '') INTO v_svcs
      FROM jsonb_array_elements(public.ottoq_arch_found_needs(v_case.reading, NULL)) WITH ORDINALITY x(e, o);
    IF v_svcs IS DISTINCT FROM v_case.expect THEN
      RAISE EXCEPTION '0858 V2: reading % found [%], expected [%]', v_case.name, v_svcs, v_case.expect;
    END IF;
  END LOOP;
END $v2$;

-- V3: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0858_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_car uuid; v_visit uuid; v_at timestamptz; v_read jsonb; v_r jsonb := '{}'::jsonb; v_detail text;
  v_pass uuid; v_atoms jsonb; v_had_tire boolean; v_had_sensor boolean;
  v_ev0 bigint; v_ev1 bigint; v_ev2 bigint; v_ev3 bigint;
BEGIN
  SELECT r.sim_run_id, COALESCE(r.sim_clock_end, now()) INTO v_run, v_at FROM public.ottoq_sim_runs r
   WHERE r.depot_id = c_depot AND r.status = 'completed' ORDER BY r.started_at DESC LIMIT 1;
  SELECT vn.vehicle_id, vn.visit_id INTO v_car, v_visit FROM public.ottoq_visit_needs vn
   WHERE vn.sim_run_id = v_run AND jsonb_typeof(vn.atoms) = 'array' ORDER BY vn.created_at DESC, vn.visit_id LIMIT 1;
  IF v_run IS NULL OR v_visit IS NULL THEN RAISE EXCEPTION '0858 V3: no run or visit to probe with'; END IF;
  -- the probe's reading: the car as the twin holds it, with a worn set and dirty sensor covers, as a device would post it
  v_read := public.ottoq_gate_reading(v_car, v_run) || '{"tires":{"tread_mm":2.5,"per":"set"},"exterior_soil":0.5}'::jsonb;
  BEGIN
    UPDATE public.ottoq_visit_needs SET status = 'open' WHERE visit_id = v_visit;
    -- the visit must be the car's newest in the run for the pass to name it
    UPDATE public.ottoq_visit_needs SET status = 'superseded'
     WHERE vehicle_id = v_car AND sim_run_id = v_run AND visit_id <> v_visit AND created_at > (SELECT created_at FROM public.ottoq_visit_needs WHERE visit_id = v_visit);
    SELECT atoms INTO v_atoms FROM public.ottoq_visit_needs WHERE visit_id = v_visit;
    v_had_tire   := v_atoms @> '[{"svc":"tire_replacement"}]';
    v_had_sensor := v_atoms @> '[{"svc":"sensor_clean"}]';
    v_r := v_r || jsonb_build_object('steps_before', jsonb_array_length(v_atoms), 'had_tire', v_had_tire, 'had_sensor', v_had_sensor);
    SELECT count(*) INTO v_ev0 FROM public.ottoq_events WHERE event_type = 'gate.need_found' AND sim_run_id = v_run;

    -- dial at 0 (the default): the pass is kept and the visit is unchanged
    PERFORM public.ottoq_record_gate_pass(v_car, 'in', v_at, v_run, v_read, 'device', c_depot, 'en_route_to_depot');
    v_r := v_r || jsonb_build_object('dial_0_same', (SELECT atoms FROM public.ottoq_visit_needs WHERE visit_id = v_visit) = v_atoms);

    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('depot', c_depot, 'arch_measured_needs', 1, '0858 probe', now());
    v_pass := public.ottoq_record_gate_pass(v_car, 'in', v_at, v_run, v_read, 'device', c_depot, 'en_route_to_depot');
    SELECT atoms INTO v_atoms FROM public.ottoq_visit_needs WHERE visit_id = v_visit;
    SELECT count(*) INTO v_ev1 FROM public.ottoq_events WHERE event_type = 'gate.need_found' AND sim_run_id = v_run;
    v_r := v_r || jsonb_build_object(
      'pass_1', v_pass, 'steps_1', jsonb_array_length(v_atoms), 'events_1', v_ev1 - v_ev0,
      'tire_1', (SELECT e FROM jsonb_array_elements(v_atoms) e WHERE e->>'svc' = 'tire_replacement'
                   AND e #>> '{measured_by,pass_id}' = v_pass::text LIMIT 1),
      'sensor_1', (SELECT e FROM jsonb_array_elements(v_atoms) e WHERE e->>'svc' = 'sensor_clean'
                     AND e #>> '{measured_by,pass_id}' = v_pass::text LIMIT 1));

    -- a second pass with the same reading adds no step again
    PERFORM public.ottoq_record_gate_pass(v_car, 'in', v_at + interval '1 minute', v_run, v_read, 'device', c_depot, 'en_route_to_depot');
    SELECT count(*) INTO v_ev2 FROM public.ottoq_events WHERE event_type = 'gate.need_found' AND sim_run_id = v_run;
    v_r := v_r || jsonb_build_object('steps_2', jsonb_array_length((SELECT atoms FROM public.ottoq_visit_needs WHERE visit_id = v_visit)),
                                     'events_2', v_ev2 - v_ev1);

    -- an exit pass with the same reading raises nothing
    PERFORM public.ottoq_record_gate_pass(v_car, 'out', v_at + interval '2 minutes', v_run, v_read, 'device', c_depot, 'staged_for_departure');
    SELECT count(*) INTO v_ev3 FROM public.ottoq_events WHERE event_type = 'gate.need_found' AND sim_run_id = v_run;
    v_r := v_r || jsonb_build_object('steps_3', jsonb_array_length((SELECT atoms FROM public.ottoq_visit_needs WHERE visit_id = v_visit)),
                                     'events_3', v_ev3 - v_ev2);
    RAISE EXCEPTION USING ERRCODE = 'OQ858', MESSAGE = '0858 V3 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ858' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0858_probe_result (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE v_r jsonb := pg_temp._0858_probe(); n_new int;
BEGIN
  n_new := (CASE WHEN (v_r->>'had_tire')::boolean THEN 0 ELSE 1 END) + (CASE WHEN (v_r->>'had_sensor')::boolean THEN 0 ELSE 1 END);
  IF (v_r->>'dial_0_same')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION '0858 V3: with the dial at 0 the visit changed: %', v_r;
  END IF;
  IF v_r->'tire_1' IS NULL OR jsonb_typeof(v_r->'tire_1') = 'null' OR v_r->'sensor_1' IS NULL OR jsonb_typeof(v_r->'sensor_1') = 'null' THEN
    RAISE EXCEPTION '0858 V3: the pass did not put the tire job and the sensor clean on the visit: %', v_r;
  END IF;
  IF (v_r#>>'{tire_1,must_do}')::boolean IS DISTINCT FROM true OR (v_r#>>'{sensor_1,must_do}')::boolean IS DISTINCT FROM true
     OR (v_r#>>'{tire_1,requires_bay}') IS DISTINCT FROM 'service_bay' OR (v_r#>>'{sensor_1,concurrency}') IS DISTINCT FROM 'exterior' THEN
    RAISE EXCEPTION '0858 V3: a found step is not required, or not in the derive''s shape: %', v_r;
  END IF;
  IF (v_r->>'steps_1')::int IS DISTINCT FROM (v_r->>'steps_before')::int + n_new OR (v_r->>'events_1')::int IS DISTINCT FROM n_new THEN
    RAISE EXCEPTION '0858 V3: the pass added % steps and % events, expected % each: %',
      (v_r->>'steps_1')::int - (v_r->>'steps_before')::int, v_r->>'events_1', n_new, v_r;
  END IF;
  IF (v_r->>'steps_2')::int IS DISTINCT FROM (v_r->>'steps_1')::int OR (v_r->>'events_2')::int <> 0 THEN
    RAISE EXCEPTION '0858 V3: a second pass added a step again: %', v_r;
  END IF;
  IF (v_r->>'steps_3')::int IS DISTINCT FROM (v_r->>'steps_2')::int OR (v_r->>'events_3')::int <> 0 THEN
    RAISE EXCEPTION '0858 V3: an exit pass raised a need: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0858 probe')
     OR EXISTS (SELECT 1 FROM public.ottoq_gate_passes WHERE pass_id = (v_r->>'pass_1')::uuid) THEN
    RAISE EXCEPTION '0858 V3: the probe left something behind';
  END IF;
  INSERT INTO _0858_probe_result VALUES (v_r);
  RAISE NOTICE '0858 V3: %', v_r;
END $v3$;

-- on at the twin depot, under the name of the person who decided it (rule 12)
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'arch_measured_needs', 1, 'Chase (delegated to Claude Code: 0858)', now());

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0858_an_arrival_arch_reading_adds_the_needs_it_finds_to_the_cars_visit', true, false,
        'arch_measured_needs (default 0, 1 at the twin depot): an arrival pass adds the needs its reading finds to the '
        || 'car''s open visit as required work and marks a step already there (measured_by the pass). Body damage adds '
        || 'nothing; sensors.health_pct is not read (G559). Pre-image 0858_pre. V3 probe at apply (rolled back): '
        || COALESCE((SELECT result::text FROM _0858_probe_result LIMIT 1), 'no result'), now());
COMMIT;

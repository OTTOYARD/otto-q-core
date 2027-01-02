-- migration-version: 20270102055550
-- migration-name:    0898_a_run_opens_on_a_fleet_that_has_been_at_work
--
-- 0898  **A run of the twin opens on a fleet that has been at work: batteries from full down to the level of the call
--       home, and no car already driving home for no reason. Behind a switch, which is off.**
--
-- WHY. Chase, 2026-12-28: "Vehicles should probably arrive between 10 to 20%", and "they would theoretically be randomly
--   out and servicing riders back-and-forth, and then only return based on their parameter"; since 2026-12-31 the
--   parameter is 15 to 20% (CLAUDE.md rule 9, 0897). A run of the twin does not open on such a fleet.
--   twin.ottoq_sim_seed_fleet gives every car that goes out 86 to 99% of battery, and twin.ottoq_sim_prime_deployment
--   starts 30 in 100 of them (prime_inbound_fraction) as already driving home, with that full battery and no reason. So a
--   demo from 8 AM shows cars that come home at 90% in its first half hour. Then, with the call at 15 to 20%, it shows no
--   charge for hours, and after that most of the fleet at once, because all began full together. That bunch belongs to
--   the start and to no day of a depot. On a copy of the live twin's 116 cars, a day that began this way had 42 of 299
--   waits for a charger over 30 minutes, all of them in the first evening; the next day of the same cars had none of 294
--   (lab/research/p4_max_throughput/TO_PRODUCTION.md).
--
-- §1 WHAT THIS DOES. With the switch boot_working_fleet at 1, twin.ottoq_sim_prime_deployment does five things more. (a)
--   No car starts on its way home: prime_inbound_fraction counts as 0. A car whose battery is due is called by OTTO-Q
--   itself, in the first minutes, with its reason. (b) Each car on the road has used a part of its battery that fits how
--   far it is through its turn. The turns are spread evenly over the cars by the draw that is there already (the car's
--   place in the order of the draw), so the batteries lie evenly between what the car left with and the level at which
--   OTTO-Q may first call it home: the upper end of the car's window (0897), or its reserve and the margin where the
--   window is off. (c) The trip agrees with the battery: the energy and the miles that the car has used so far stand on
--   it, and it began as many minutes ago as the twin's own usage takes for that energy in the air of the start. (d) A car
--   that starts at the gate comes with the battery of a car that was called at that level and drove home. (e) Each car on
--   the road has just been heard: its last message, with that battery, stands at the start. Without it a car whose first
--   message of the run is lost (3 in 100 are) counts as silent since it left, hours ago, and is called home as lost in
--   the first minute. The run keeps a line on it (payload, boot_working_fleet): how many cars, and the lowest, the
--   average and the highest battery.
--
-- Evenly is what a fleet settles into when cars leave full and use their batteries at the same pace around the clock. On
--   the second day of the 116 cars, at 8 AM, the cars on the road had 18 to 91%, 62 on average.
--
-- §2 OFF. With the switch at 0 the share of cars that start on their way home is what it was, and nothing else is run.
--
-- §3 WHAT THIS DOES NOT DO. It calls no car and holds none: it sets how a simulated day begins, and OTTO-Q decides from
--   the first minute as before. It changes no rule about a car. How many cars are out at the start, who they are, and
--   what each car is due for (wash, upkeep, sensors, codes) stay as they are drawn today. It does not run at a real
--   depot: no real car is primed. RULE 9: no need is dropped, no charge is cut short, and no car leaves with a need open.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: every car of the depot is made ready, and the
--   start is played with the switch at 0 and at 1. At 0 the share is on its way home, every car on the road has its full
--   battery, no trip has used anything and no car has been heard. At 1 no car is on its way home, the batteries reach
--   from the level of the call up to full, each quarter of the cars lies in its quarter of that range, each trip's energy
--   agrees with its battery to half a point, no trip began after the start, and each car's last message stands at the
--   start with its battery. The same with the window of 15 to 20% (0897): the lowest car stands at 20%, or at its own
--   reserve where that is higher.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK (none of the files 0871 to 0898 has to be undone before it; a newer one may, see db/migrations/README.md):
--   EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0898_pre'; DELETE FROM public.ottoq_policy_params
--   WHERE param_key IN ('boot_working_fleet'); DELETE FROM public.ottoq_policy_param_catalog WHERE param_key IN
--   ('boot_working_fleet'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0898_%'.
--
-- APPLIED 2027-01-02 at 05:55:50 UTC (11:55 PM CT on 2027-01-01), ledger 20270102055550, through apply_migration, on the first send.
--   The database fetched the text itself from commit 2490c35 (sha256 2fd9f28f22ebcfb6182c30d155e9bbcb0c9c62040fdba09ce68f0bed254a8858,
--   21923 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 64da9e95-b9a4-4fc5-af41-79bc8ddc8c15 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0898 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0898 P0: a run is live. Apply this between runs';
  END IF;
  IF to_regprocedure('public.ottoq_return_windows(uuid,uuid,timestamptz,uuid)') IS NULL THEN RAISE EXCEPTION '0898 P1: public.ottoq_return_windows(uuid,uuid,timestamptz,uuid) does not exist: apply 0897 first'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)'))
     IS DISTINCT FROM '662fdd2d8946dcf255600d2dd9185311' THEN
    RAISE EXCEPTION '0898 P1: twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0898_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('boot_working_fleet')) THEN
    RAISE EXCEPTION '0898 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0898_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('boot_working_fleet', '0898 (CLAUDE.md rule 9): at 1 a run of the twin opens on a fleet that has been at work: the batteries of the cars on the road lie evenly between full and the level at which OTTO-Q may first call each car home, and no car is already driving home. At 0 every car on the road starts at 86 to 99% and prime_inbound_fraction of them are driving home, as before. Twin only; it acts at the start of a run.', 0, 0, 1, 'ottoq_sim_prime_deployment', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0898_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0898_patch VALUES
(1, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$  v_fp_src TEXT := ''; v_fp TEXT; v_off NUMERIC;
$o$,
$n$  v_fp_src TEXT := ''; v_fp TEXT; v_off NUMERIC;
  v_work BOOLEAN; v_low NUMERIC; v_now NUMERIC; v_cap NUMERIC; v_used NUMERIC; v_kw NUMERIC; v_busy NUMERIC; v_drain NUMERIC;   -- 0898: a fleet that has been at work
$n$),
(2, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$  v_k            := LEAST(v_limit, FLOOR(v_limit * v_inbound_frac)::int);
$o$,
$n$  v_k            := LEAST(v_limit, FLOOR(v_limit * v_inbound_frac)::int);
  -- 0898: at boot_working_fleet 1 no car starts on its way home, and each car on the road has used the share of its battery that fits its place in its turn
  v_work := COALESCE(ottoq_policy_get(p_sim_run_id, 'boot_working_fleet', 0), 0) >= 1;
  IF v_work THEN
    v_inbound_frac := 0; v_k := 0;
    v_busy  := LEAST(1.0, 0.625 * COALESCE(ottoq_profile_rate_mult(p_sim_run_id, 'idle_fraction'), 1));     -- the middle of the twin's draw for a car on the road (ottoq_sim_advance_deployed_telemetry)
    v_drain := GREATEST(0, -COALESCE((SELECT (vp.knobs #>> '{soc_on_arrival,shift}')::numeric FROM ottoq_variability_profiles vp WHERE vp.sim_run_id = p_sim_run_id), 0))
               + GREATEST(0, COALESCE(ottoq_twin_arrival_soc_drain(p_sim_run_id, p_sim_clock_now), 0));       -- points an hour beyond the driving, as the same function counts them
  END IF;
$n$),
(3, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$    v_did := gen_random_uuid();
$o$,
$n$    v_did := gen_random_uuid();
    IF v_work THEN   -- 0898
      SELECT v.battery_capacity_kwh,
             LEAST(v_vehicle.current_soc, COALESCE((SELECT w.earliest_pct FROM public.ottoq_return_windows(p_sim_run_id, v_run.depot_id, p_sim_clock_now, v.id) w),
                                                   public.ottoq_effective_reserve_soc(v.id, p_sim_clock_now) + ottoq_policy_get(p_sim_run_id, 'reserve_margin_pct', 15))),
             GREATEST(1, ottoq_sim_compute_discharge_rate(55, COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22), v.battery_capacity_kwh, v_busy, NULL, v_seed, 'pw:' || v.id::text)
                         * COALESCE((v.config->>'consumption_scalar')::numeric, 1.0) + v_drain / 100.0 * COALESCE(v.battery_capacity_kwh, 0))
        INTO v_cap, v_low, v_kw FROM vehicles v WHERE v.id = v_vehicle.id;
      v_now     := v_vehicle.current_soc - (v_vehicle.current_soc - v_low) * v_frac;
      v_used    := round((v_vehicle.current_soc - v_now) / 100.0 * COALESCE(v_cap, 0), 3);
      v_elapsed := GREATEST(1, 60.0 * v_used / v_kw);
    END IF;
$n$),
(4, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$    -- SEED-DETERMINISM FINGERPRINT: relative minute offsets only, never wall clock.
$o$,
$n$    IF v_work THEN   -- 0898: the battery now, and the trip that explains it (55 km an hour is the middle of the twin's draw of speeds)
      UPDATE ottoq_vehicle_dispatches SET energy_consumed_kwh = v_used, miles_driven = round(55 * v_busy * v_elapsed / 60.0 * 0.621371, 3) WHERE dispatch_id = v_did;
      UPDATE vehicles SET current_soc = ROUND(v_now)::int, current_soc_updated_at = p_sim_clock_now WHERE id = v_vehicle.id;
      -- its last message before the start (the battery's warmth is the middle of the same function's draw). It has been on the road for hours and has been heard
      PERFORM twin.ottoq_sim_emit_telemetry(v_vehicle.id, p_sim_run_id, p_sim_clock_now, v_now, COALESCE(twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now), 22) + 6 + v_busy * 6, 55, v_kw, 'deployed', NULL, 'full');
    END IF;

    -- SEED-DETERMINISM FINGERPRINT: relative minute offsets only, never wall clock.
$n$),
(5, 'twin.ottoq_sim_prime_deployment(uuid,timestamptz,numeric)',
$o$  v_fp := md5(v_fp_src);
$o$,
$n$  v_fp := md5(v_fp_src);
  IF v_work THEN   -- 0898: a car that starts at the gate was called at its level and has driven home (up to 3 points)
    UPDATE vehicles v SET current_soc = GREATEST(1, ROUND(x.low - 3 * ottoq_sim_seeded_random(v_seed, 'pg:' || v.id::text)))::int, current_soc_updated_at = p_sim_clock_now
      FROM (SELECT g.id, COALESCE((SELECT w.earliest_pct FROM public.ottoq_return_windows(p_sim_run_id, v_run.depot_id, p_sim_clock_now, g.id) w),
                                  public.ottoq_effective_reserve_soc(g.id, p_sim_clock_now) + ottoq_policy_get(p_sim_run_id, 'reserve_margin_pct', 15)) AS low
              FROM vehicles g WHERE g.home_depot_id = v_run.depot_id AND g.category = 'autonomous' AND g.current_state = 'arrived_at_gate') x
     WHERE v.id = x.id;
    UPDATE ottoq_sim_runs r SET payload = COALESCE(r.payload, '{}'::jsonb) || jsonb_build_object('boot_working_fleet',
             (SELECT jsonb_build_object('ok', true, 'cars_out', count(*), 'battery_lowest', min(v.current_soc), 'battery_average', round(avg(v.current_soc), 1), 'battery_highest', max(v.current_soc))
                FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id WHERE d.sim_run_id = p_sim_run_id AND d.status = 'active'))
     WHERE r.sim_run_id = p_sim_run_id;
  END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0898_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0898 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0898 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0898_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0898_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0898_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0898 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0898_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'boot_working_fleet'; v_run uuid; v_depot uuid; v_clock timestamptz; v_share numeric; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.sim_clock_start INTO v_run, v_depot, v_clock FROM public.ottoq_sim_runs r
   WHERE r.status <> 'running' AND (SELECT count(DISTINCT d.vehicle_id) FROM public.ottoq_vehicle_dispatches d WHERE d.sim_run_id = r.sim_run_id) >= 40
     AND (SELECT count(*) FROM public.vehicles v WHERE v.home_depot_id = r.depot_id AND v.category::text = 'autonomous') >= 40 ORDER BY r.started_at DESC LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0898_selftest VALUES ('{"ran": false, "why": "no finished run with the trips of forty cars in it"}'); RETURN; END IF;
  FOR v_on IN 0..2 LOOP   -- 0 off, 1 on with the call at the reserve and the margin, 2 on with the window of 15 to 20%
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'prime_inbound_fraction', 'return_latest_pct', 'return_earliest_pct');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, LEAST(v_on, 1), '0898 self-test'), ('run', v_run, 'prime_inbound_fraction', 0.30, '0898 self-test'),
        ('run', v_run, 'return_latest_pct', CASE v_on WHEN 2 THEN 15 ELSE 0 END, '0898 self-test'), ('run', v_run, 'return_earliest_pct', CASE v_on WHEN 2 THEN 20 ELSE 0 END, '0898 self-test');
      -- the start of a day, as twin.ottoq_sim_seed_fleet leaves it: every car ready but three at the gate, no trip of this run under way
      UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL, robotic_tether_phase = NULL WHERE home_depot_id = v_depot AND robotic_tether_until IS NOT NULL;
      UPDATE public.ottoq_vehicle_dispatches SET status = 'aborted' WHERE sim_run_id = v_run AND status IN ('active', 'returning');
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE sim_run_id = v_run AND status IN ('open', 'in_progress');
      UPDATE public.vehicles v SET current_state = 'staged_for_departure', current_soc = 90 + (q.n % 10)::int, current_stall_id = NULL, config = v.config - 'exception'
        FROM (SELECT id, row_number() OVER (ORDER BY id) AS n FROM public.vehicles WHERE home_depot_id = v_depot AND category::text = 'autonomous') q WHERE v.id = q.id;
      UPDATE public.vehicles SET current_state = 'arrived_at_gate', current_soc = 40 WHERE id IN (SELECT id FROM public.vehicles WHERE home_depot_id = v_depot AND category::text = 'autonomous' ORDER BY id LIMIT 3);
      PERFORM twin.ottoq_sim_prime_deployment(v_run, v_clock, 1.0);
      WITH t AS (SELECT d.status, d.soc_at_dispatch_pct AS full_pct, v.current_soc AS now_pct, d.energy_consumed_kwh AS kwh, d.miles_driven AS miles, d.dispatched_at, v.battery_capacity_kwh AS cap,
                        (SELECT count(*) FROM public.ottoq_telemetry_packets m WHERE m.sim_run_id = v_run AND m.vehicle_id = v.id AND m.sim_clock_at = v_clock AND m.packet_integrity = 'full' AND abs(m.soc_pct - v.current_soc) <= 0.51) AS heard,
                        COALESCE((SELECT w.earliest_pct FROM public.ottoq_return_windows(v_run, v_depot, v_clock, v.id) w), public.ottoq_effective_reserve_soc(v.id, v_clock) + public.ottoq_policy_get(v_run, 'reserve_margin_pct', 15)) AS low
                   FROM public.ottoq_vehicle_dispatches d JOIN public.vehicles v ON v.id = d.vehicle_id WHERE d.sim_run_id = v_run AND d.status IN ('active', 'returning')),
           s AS (SELECT t.*, (t.now_pct - t.low) / NULLIF(t.full_pct - t.low, 0) AS place, ntile(4) OVER (ORDER BY (t.now_pct - t.low) / NULLIF(t.full_pct - t.low, 0)) AS quarter FROM t)
      SELECT jsonb_build_object('cars', count(*), 'driving_home', count(*) FILTER (WHERE status = 'returning'), 'lowest', min(now_pct), 'highest', max(now_pct),
               'full', count(*) FILTER (WHERE now_pct = full_pct), 'used_something', count(*) FILTER (WHERE kwh IS NOT NULL OR miles IS NOT NULL),
               'under_the_call', count(*) FILTER (WHERE now_pct < low - 0.51),
               'out_of_its_quarter', count(*) FILTER (WHERE place < (quarter - 1) / 4.0 - 0.05 OR place > quarter / 4.0 + 0.05),
               'energy_disagrees', count(*) FILTER (WHERE kwh IS NOT NULL AND abs(full_pct - kwh / cap * 100.0 - now_pct) > 0.51), 'began_after_the_start', count(*) FILTER (WHERE dispatched_at >= v_clock), 'heard', count(*) FILTER (WHERE heard = 1),
               'at_the_gate', (SELECT jsonb_agg(g.current_soc ORDER BY g.id) FROM public.vehicles g WHERE g.home_depot_id = v_depot AND g.current_state = 'arrived_at_gate'))
        INTO v FROM s;
      RAISE EXCEPTION USING ERRCODE = 'P0898', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0898' THEN v_res := v_res || jsonb_build_object((ARRAY['off', 'on', 'window'])[v_on + 1], SQLERRM::jsonb);
    END;
  END LOOP;
  IF (v_res#>>'{off,cars}')::integer < 30 OR v_res#>'{on,cars}' IS DISTINCT FROM v_res#>'{off,cars}' OR (v_res#>>'{off,driving_home}')::integer <> floor((v_res#>>'{off,cars}')::integer * 0.30)::integer
     OR v_res#>'{off,full}' IS DISTINCT FROM v_res#>'{off,cars}' OR (v_res#>>'{off,used_something}')::integer <> 0 OR (v_res#>>'{off,heard}')::integer <> 0 OR v_res#>'{on,heard}' IS DISTINCT FROM v_res#>'{on,cars}' OR v_res#>'{window,heard}' IS DISTINCT FROM v_res#>'{window,cars}' OR v_res#>'{off,at_the_gate}' IS DISTINCT FROM '[40, 40, 40]'::jsonb
     OR (v_res#>>'{on,driving_home}')::integer <> 0 OR v_res#>'{on,used_something}' IS DISTINCT FROM v_res#>'{on,cars}' OR (v_res#>>'{on,under_the_call}')::integer <> 0
     OR (v_res#>>'{on,out_of_its_quarter}')::integer <> 0 OR (v_res#>>'{on,energy_disagrees}')::integer <> 0 OR (v_res#>>'{on,began_after_the_start}')::integer <> 0
     OR v_res#>'{on,at_the_gate}' IS NOT DISTINCT FROM v_res#>'{off,at_the_gate}'
     OR v_res#>'{window,cars}' IS DISTINCT FROM v_res#>'{off,cars}' OR v_res#>'{window,used_something}' IS DISTINCT FROM v_res#>'{window,cars}'
     OR (v_res#>>'{window,driving_home}')::integer + (v_res#>>'{window,under_the_call}')::integer + (v_res#>>'{window,out_of_its_quarter}')::integer + (v_res#>>'{window,energy_disagrees}')::integer
        + (v_res#>>'{window,began_after_the_start}')::integer <> 0
     OR (v_res#>>'{window,lowest}')::numeric NOT BETWEEN 19.5 AND LEAST(30, (v_res#>>'{on,lowest}')::numeric - 1) OR (v_res#>>'{window,highest}')::integer < 88
     OR EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_res#>'{window,at_the_gate}') g(pct) WHERE g.pct::numeric NOT BETWEEN 16 AND 30) THEN
    RAISE EXCEPTION '0898 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0898 V3: the self-test left something behind'; END IF;
  INSERT INTO _0898_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0898_a_run_opens_on_a_fleet_that_has_been_at_work', false, false,
  '0898: a run of the twin opens on a fleet that has been at work (batteries evenly between full and the level of the call home, no car already driving home), behind the switch boot_working_fleet, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0898_selftest LIMIT 1), 'no result'), now());
COMMIT;

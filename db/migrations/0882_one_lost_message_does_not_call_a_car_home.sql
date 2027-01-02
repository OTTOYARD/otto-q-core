-- migration-version: 20270102053828
-- migration-name:    0882_one_lost_message_does_not_call_a_car_home
--
-- 0882  **A car that has just left is not called home as silent because its last message is from before it left. Behind a
--       switch, which is off.**
--
-- WHY. A car that has sent nothing for comms_stale_ticks messages (3 at the twin depot) is called home (CLAUDE.md, rule
--   9, the table of needs: "Lost contact"). The silence is counted from the car's last message. A car in the depot sends
--   none, so for a car that has just left, that message can be hours old. If its first message on the road is lost, the
--   car counts as silent since the morning and is called back in its first minutes out. One lost message is not a lost
--   car.
--
-- §1 WHAT THIS DOES. With the switch lost_message_is_no_call at 1 the silence is counted from the latest of three
--   moments: the car's last message, its departure, the run's start. The new silence is never longer than the old one, so
--   no car is called that was not called before. A car that is truly silent is called as before.
--
-- RULE 9: no need is dropped. The rule for a silent car stays, and stays urgent.
--
-- §2 OFF. The switch is read only where today's rule has already said yes. At 0 that answer stands, with the same
--   evidence.
--
-- §3 WHAT THIS DOES NOT DO. comms_stale_ticks counts ticks, not minutes. At the twin's half-minute ticks three are a
--   minute and a half; the lab played its days with 15 minutes. Which silence calls a car home is a question for Chase.
--   The retired rule public.ottoq_recall_interval_scheduled_v1 has the same two lines and keeps them.
--
-- §4 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run. P1 the body is the one this file was
--   written against. P2 once. V2 the old text stands once, and the function is stored as edited. V1 the function without
--   its edit is the one from before. V3 on a finished run, rolled back: a car that left one tick ago and whose last
--   message is two hours old is called with the switch at 0 and not with it at 1. A car that left two hours ago and has
--   been silent since is called both times.
--
-- §5 CLASSIFICATION. forces_recert FALSE and forces_dial_restart FALSE: at 0 every new branch is the old one. Who sets
--   the switch certifies with it.
--
-- ROLLBACK, the newest file first: 0898, 0897, 0894, 0889, 0886, 0885 must be undone before this one, in that order
--   (those of them that are applied). They change the same functions or use what this file makes, and a snapshot holds a
--   whole function: put back too early it takes their changes out without a word, and their own rollback then brings this
--   file's half back. Then EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0882_pre'; DELETE FROM
--   public.ottoq_policy_params WHERE param_key IN ('lost_message_is_no_call'); DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('lost_message_is_no_call'); DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0882_%'.
--
-- APPLIED 2027-01-02 at 05:38:28 UTC (11:38 PM CT on 2027-01-01), ledger 20270102053828, through apply_migration, on the first send.
--   The database fetched the text itself from commit 61e210c (sha256 79aec9df858d853ae674a5589048d1d34d3b4265307b82638280a024c8cf760f,
--   12823 bytes) and ran it whole, less its own BEGIN and COMMIT, because the call is the transaction
--   (scripts/load_committed.py). The ledger row holds that call. Only the version above and this note came afterwards.
--   The self-test passed on run 50ff39ea-1851-487d-a9a3-cac9cb7912a2 and was rolled back.
--   Every switch of the step was off until 05:57 UTC, when the twelve of the first step were set at the twin depot.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0882 P0: a pair, the recert runner, a dial pair or a sweep is running right now'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE status = 'running') THEN
    RAISE EXCEPTION '0882 P0: a run is live. Apply this between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)'))
     IS DISTINCT FROM '0b48ce70708fa72e82bf10f6599f1a4c' THEN
    RAISE EXCEPTION '0882 P1: public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric) is not the body this file was written against';
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0882_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key IN ('lost_message_is_no_call')) THEN
    RAISE EXCEPTION '0882 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0882_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)']) AS f;

-- ── the switches: rows of the catalogue only. No row of ottoq_policy_params: this file switches nothing on ──
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects, agent_writable) VALUES
  ('lost_message_is_no_call', '0882: at 1 a car''s silence is counted from its last message, its departure or the run''s start, whichever is latest, so one lost message after a departure calls nobody home. At 0 from the last message alone, also one from before the car left, as before. comms_stale_ticks says how long a silence calls a car.', 0, 0, 1, 'ottoq_recall_naive_threshold_v1', false);

-- ── the edits: each old text stands once in the function it changes, and the function without its edits is the one from before ──
CREATE TEMP TABLE _0882_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0882_patch VALUES
(1, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$  v_rf RECORD;   -- 0018
$o$,
$n$  v_rf RECORD;   -- 0018
  v_quiet_min numeric;
$n$),
(2, 'public.ottoq_recall_naive_threshold_v1(uuid,uuid,timestamptz,numeric,numeric)',
$o$     OR (v_pkt_age_min IS NOT NULL AND v_pkt_age_min >= v_comms_stale * p_horizon_min) THEN
    RETURN QUERY SELECT true,'comms_stale','urgent',8::smallint,false,0::smallint,v_eta_min,
                        v_ev || jsonb_build_object('pkt_age_min', v_pkt_age_min); RETURN;
  END IF;
$o$,
$n$     OR (v_pkt_age_min IS NOT NULL AND v_pkt_age_min >= v_comms_stale * p_horizon_min) THEN
    -- the silence is counted from the car's last word, its departure or the run's start, whichever is latest
    IF ottoq_policy_get(p_sim_run_id, 'lost_message_is_no_call', 0) >= 1 THEN
      v_quiet_min := EXTRACT(EPOCH FROM (p_sim_clock_now - GREATEST(v_pkt.sim_clock_at, v_v.dispatched_at,
                       (SELECT lr.sim_clock_start FROM public.ottoq_sim_runs lr WHERE lr.sim_run_id = p_sim_run_id))))/60.0;
    END IF;
    IF v_quiet_min IS NULL OR v_quiet_min >= v_comms_stale * p_horizon_min THEN
      RETURN QUERY SELECT true,'comms_stale','urgent',8::smallint,false,0::smallint,v_eta_min,
                          v_ev || jsonb_build_object('pkt_age_min', CASE WHEN v_pkt_age_min IS NULL THEN v_pkt_age_min
                                                                         ELSE COALESCE(v_quiet_min, v_pkt_age_min) END); RETURN;
    END IF;
  END IF;
$n$);

DO $patch$
DECLARE p record; f record; v_def text; n int;
BEGIN
  FOR p IN SELECT * FROM _0882_patch ORDER BY seq LOOP
    v_def := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0882 V2: the old text of edit % stands % times in %, not once', p.seq, n, p.fn; END IF;
    v_def := replace(v_def, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN RAISE EXCEPTION '0882 V2: % is not stored as edited (edit %)', p.fn, p.seq; END IF;
  END LOOP;
  FOR f IN SELECT DISTINCT e.fn FROM _0882_patch e ORDER BY 1 LOOP
    v_def := pg_get_functiondef(to_regprocedure(f.fn));
    FOR p IN SELECT * FROM _0882_patch e WHERE e.fn = f.fn ORDER BY e.seq DESC LOOP v_def := replace(v_def, p.c_new, p.c_old); END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s WHERE s.label = '0882_pre' AND s.object_name = f.fn ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0882 V1: % without its edits is not the function from before', f.fn;
    END IF;
  END LOOP;
END $patch$;

-- ── V3: a self-test on a finished run, rolled back ──
CREATE TEMP TABLE _0882_selftest (result jsonb) ON COMMIT DROP;
DO $v3$
DECLARE k constant text := 'lost_message_is_no_call'; v_run uuid; v_car uuid; v_trip uuid; v_clock timestamptz; v_on integer; v jsonb; v_res jsonb := '{}'::jsonb;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current, d.vehicle_id, d.dispatch_id INTO v_run, v_clock, v_car, v_trip
    FROM public.ottoq_sim_runs r JOIN public.ottoq_vehicle_dispatches d ON d.sim_run_id = r.sim_run_id AND d.dispatched_at <= r.sim_clock_current
    JOIN public.ottoq_vehicle_wear w ON w.sim_run_id = r.sim_run_id AND w.vehicle_id = d.vehicle_id JOIN public.vehicle_need_profile p ON p.vehicle_id = d.vehicle_id
   WHERE r.status <> 'running' AND r.sim_clock_start < r.sim_clock_current - interval '2 hours'
     AND EXISTS (SELECT 1 FROM public.ottoq_telemetry_packets t WHERE t.vehicle_id = d.vehicle_id AND t.sim_run_id = r.sim_run_id AND t.sim_clock_at <= r.sim_clock_current)
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_rider_cleaning_flags f WHERE f.sim_run_id = r.sim_run_id AND f.vehicle_id = d.vehicle_id)
   ORDER BY r.started_at DESC, d.dispatched_at DESC, d.dispatch_id LIMIT 1;
  IF NOT FOUND THEN INSERT INTO _0882_selftest VALUES ('{"ran": false, "why": "no finished run of two hours with a trip and a message in it"}'); RETURN; END IF;
  FOR v_on IN 0..1 LOOP
    BEGIN
      DELETE FROM public.ottoq_policy_params WHERE scope_type = 'run' AND scope_id = v_run AND param_key IN (k, 'comms_stale_ticks', 'timer_backstop_min');
      INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', v_run, k, v_on, '0882 self-test'), ('run', v_run, 'comms_stale_ticks', 3, '0882 self-test'),
        ('run', v_run, 'timer_backstop_min', 1000000, '0882 self-test');
      UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99, last_wash_at = v_clock WHERE vehicle_id = v_car;
      UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE vehicle_id = v_car AND status IN ('open', 'in_progress');
      UPDATE public.ottoq_vehicle_wear SET soil_index = 0, km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total, open_dtc_count = 0, worst_open_dtc_rank = 99 WHERE vehicle_id = v_car AND sim_run_id = v_run;
      -- its last message is two hours old
      DELETE FROM public.ottoq_telemetry_packets t WHERE t.vehicle_id = v_car AND t.sim_run_id = v_run
        AND t.packet_id <> (SELECT u.packet_id FROM public.ottoq_telemetry_packets u WHERE u.vehicle_id = v_car AND u.sim_run_id = v_run ORDER BY u.sim_clock_at DESC, u.packet_id DESC LIMIT 1);
      UPDATE public.ottoq_telemetry_packets SET sim_clock_at = v_clock - interval '2 hours' WHERE vehicle_id = v_car AND sim_run_id = v_run;
      UPDATE public.ottoq_vehicle_dispatches SET status = 'active', dispatched_at = v_clock - interval '1 minute' WHERE dispatch_id = v_trip;
      SELECT jsonb_build_object('just_left', q.return_trigger) INTO v FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 1, 100) q;
      UPDATE public.ottoq_vehicle_dispatches SET dispatched_at = v_clock - interval '2 hours' WHERE dispatch_id = v_trip;
      v := v || (SELECT jsonb_build_object('silent_for_two_hours', q.return_trigger) FROM public.ottoq_recall_naive_threshold_v1(v_car, v_run, v_clock, 1, 100) q);
      RAISE EXCEPTION USING ERRCODE = 'P0882', MESSAGE = v::text;
    EXCEPTION WHEN SQLSTATE 'P0882' THEN v_res := v_res || jsonb_build_object(CASE v_on WHEN 1 THEN 'on' ELSE 'off' END, SQLERRM::jsonb);
    END;
  END LOOP;
  IF v_res->'off' IS DISTINCT FROM '{"just_left": "comms_stale", "silent_for_two_hours": "comms_stale"}'::jsonb OR v_res->'on' IS DISTINCT FROM '{"just_left": null, "silent_for_two_hours": "comms_stale"}'::jsonb THEN
    RAISE EXCEPTION '0882 V3: %', v_res;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE param_key = k) THEN RAISE EXCEPTION '0882 V3: the self-test left something behind'; END IF;
  INSERT INTO _0882_selftest VALUES (v_res || jsonb_build_object('ran', true, 'run', v_run));
END $v3$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at) VALUES
('0882_one_lost_message_does_not_call_a_car_home', false, false,
  '0882: a car''s silence is counted from its last message, its departure or the run''s start, whichever is latest, behind the switch lost_message_is_no_call, which is 0, so nothing changes and no certification is needed. Who sets it certifies with it.'
  || ' V3, at the apply (rolled back): ' || COALESCE((SELECT result::text FROM _0882_selftest LIMIT 1), 'no result'), now());
COMMIT;

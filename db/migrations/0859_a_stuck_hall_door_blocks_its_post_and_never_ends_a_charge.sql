-- migration-version: 20261204074309
-- migration-name:    0859_a_stuck_hall_door_blocks_its_post_and_never_ends_a_charge
--
-- 0859  **A charging hall's stall door can stick shut. While it is stuck, no car is seated at that post, a car on its
--        way there goes to another post, and a car already inside finishes its charge and waits to leave until the door
--        is freed.**
--
-- WHY. BUILD_QUEUE.md, parked item B (Chase, 2026-12-03: "lets come back to these remaining items"; 2026-12-04: "okay
--   just start. Idenfify all gaps and proceed"). The item reads: "decide with Chase whether a door's time belongs in the
--   visit at all (4-5 s against minutes of charge), then model a stuck door as its stall's way in and out being blocked:
--   no car is seated there while it is stuck, and a car already inside finishes its charge and waits to leave."
--   0850 built the doors (hall_doors, 1 at the twin depot) and says whether they work or stand open from the weather;
--   until this file a door could not fail, so the twin never saw what a closed post costs.
--
-- §0 THE DOOR'S TIME IS NOT A VISIT STEP (decided under the delegation, 2026-12-04; Chase can reverse it). A door opens
--   in about 4 s and closes in about 5 s (0850, ottoyarddepot-sim src/engine/motion/hallDoorGate.ts), against a fast
--   charge of 20 to 45 minutes (CLAUDE.md 2.4), and it moves while the car itself is moving in or out. Adding it to a
--   visit would add about 0.3% to the shortest charge and change no decision. So nothing here touches a visit's steps or
--   times. What a door CAN cost is a post, when it fails shut: that is what this file builds.
--
-- §1 WHAT THIS DOES. Three dials (agent_writable false):
--   hall_door_faults (default 0; 1 at the twin depot): a hall's stall door can stick shut. Read only where hall_doors
--     is 1 (0850).
--   hall_door_stuck_per_1000_door_h (default 0.05): while public.ottoq_hall_doors says the doors are 'working' (cold
--     or wet air; in mild dry air they stand open and cannot stick shut), each fast-charger post's door sticks shut at
--     this rate per 1,000 working door-hours, drawn per tick from the run's seed. ASSUMPTION, pending R-24.
--   hall_door_repair_min (default 30): how long a technician takes to free a stuck door. ASSUMPTION, pending R-24.
--   A table, public.ottoq_hall_door_faults: one row per stuck door (run-scoped, class engine), with when it stuck, when
--   it is planned to be freed and was freed, the car inside, the cars sent elsewhere, and what was taken out of service
--   so that freeing it puts back only that.
--   public.ottoq_hall_door_stuck(stall)    true while the stall's door is stuck (an open fault of a running run, or of
--                                          production). Total; it never raises.
--   public.ottoq_hall_door_stick(run, stall, repair_min, source, at)  the door sticks shut. With a car inside, the car
--     stays and its charge goes on; with none, the stall leaves the pool ('maintenance') and its charger says
--     'Unavailable' (the OCPP state for a connector that may not start a session; see §3). A car reserved to the post
--     and not in it is sent elsewhere by the charger-fault replan (ottoq.ottoq_replan_after_charger_fault: another free
--     fast charger, else a temporary space). Other cars' held bookings on the post inside the repair window are
--     released ('hall_door_stuck'). A signed hall_door.stuck event. Callable as the scenario injector (C7) and by an
--     operator; the twin's draw calls it with source 'twin'.
--   public.ottoq_hall_door_clear(fault, by, at)  the door is freed: it puts back only what the stick took out of
--     service, and a signed hall_door.cleared event.
--   public.ottoq_hall_doors_tick(run, from, to)  each tick: frees doors whose repair is due, closes faults of runs that
--     ended, draws new stuck doors, and keeps a stuck door's post out of service when its car leaves (an emptied post
--     leaves the pool, and a car reserved to it after the stick is sent elsewhere).
--   public.ottoq_hall_doors(run)  the same answer as 0850 plus `stuck`: each stuck door's stall, since when, until when,
--     and the car inside. The twin's snapshot already carries this object as `hall_doors` (0850).
--   PATCHES, each to a stored pre-image, reversed in V1 to that pre-image:
--   ottoq.ottoq_book_stall (the one writer of the stall calendar): no booking on a stuck post for any car but the one
--     already in it.
--   ottoq.ottoq_stall_free_between (the shared candidate source): a stuck post is offered to no one.
--   public.ottoq_release_expired_tethers (the single releaser of a car from a post): a car whose demate tether has ended
--     is not released while its post's door is stuck. It waits inside, as 0760 holds a car for its cabin arm.
--   public.ottoq_sim_advance_tick_world and twin.ottoq_world_advance: the doors tick runs each tick, before the tether
--     release, so a door freed this tick lets its car leave this tick.
--
-- §2 RULES. 9: nothing here ends, shortens or skips a charge or a service. A car inside charges to its target; a car
--   sent elsewhere keeps every need and is queued for another post; a car waits inside a stuck post only because it
--   physically cannot leave, and leaves the tick the door is freed. A charger is taken out of service only while its
--   post is empty, so a car inside whose session has not started yet still starts it (HW.002 admits only 'Available').
--   13: no ceiling; the rate and repair time are the world's, not limits. 14: every owner's car alike; the replan is the
--   kernel's neutral one. 15: no service-bay work. 10, 12: the dial goes on at the twin depot under Chase's name; no
--   test or certification; a demo run checks it.
--
-- §3 SOURCES (web search, 2026-12-04). OCPP's ChangeAvailability with type Inoperative makes a connector report
--   'Unavailable', and a connector in that state accepts no new transaction:
--   https://home-assistant-ocpp.readthedocs.io/en/latest/user-guide.html . In OCPP 2.0.1 a ChangeAvailability sent
--   during a transaction answers 'Scheduled' and takes effect when the transaction ends (G03.FR.03/G04.FR.04, as cited by
--   https://github.com/EVerest/libocpp/pull/213). ASSUMPTION: that this is exactly the 2.0.1 rule; the PR cites the
--   requirement codes and this file did not read the specification text. It is why a post with a car charging keeps its
--   charger 'Occupied' and goes 'Unavailable' only once the post is empty. Door ratings: a high-speed roll-up door is
--   rated by its maker for up to 1,000,000 cycles a year and a 12-year life
--   (https://efaflex.com/product-detail/high-speed-roll-up-door-efa-srt-ms-performance/), and self-repairing curtains
--   re-enter their guides on the next cycle after a minor impact (https://www.rytecdoors.com/sites/default/files/documents/Turbo-Seal%20SR%20LIT100719.pdf),
--   so a knock is not a stuck door. No published rate of a door sticking shut, or time to free one, was found: both
--   dials are ASSUMPTIONS, filed as docs/research/requests/R-24-hall-door-fault-rate-and-repair-time.md. At 0.05 per
--   1,000 working door-hours, 30 doors working around the clock stick about once a month in all.
--
-- §4 WHAT IS NOT MODELED. A car on a cabin stop (0817: on a post, not plugged in, no tether) whose post's door sticks is
--   not held: its stop ends by its own path. The run that checked 0822 (cce21ff2) had no cabin stops, and 0822 put most
--   cleans at the charge. A door stuck OPEN (the hall loses heat, nothing is blocked) is not a fault here. Production
--   faults (sim_run_id NULL) are read by every gate here, but nothing yet writes one from a real door controller.
--
-- §5 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the bodies of the
--   six functions this file replaces or patches (md5 of prosrc). P2 once. V1 every anchor matched once, each function
--   stored as patched, and each patch reversed gives its pre-image; the run-scope registry check names nothing here.
--   V2 a probe, rolled back, on the twin depot's newest finished run, set running for the probe: an empty post with a
--   car reserved to it and another car's held booking sticks; the charger goes 'Unavailable', the stall 'maintenance',
--   the reserved car is replanned elsewhere, the booking is released, the calendar refuses a new car and the candidate
--   source omits the post. A post with a car inside whose demate tether has ended sticks; the car is not released.
--   The tick 31 minutes on frees both doors, puts back only what was taken, and the car is then released, and the
--   calendar takes a booking again. With the dial at 0 a stick is refused. With the doors working and the rate set
--   high, the tick sticks every free post; with the doors standing open it sticks none.
--
-- §6 CLASSIFICATION. forces_recert TRUE: at the twin depot a tick now draws stuck doors and the calendar, the candidate
--   source and the tether release read them, so a canon there would differ. forces_dial_restart FALSE. Nothing acts on
--   either while testing is off (rule 12).
--
-- APPLIED 2026-12-04 at 07:43:09 UTC (1:43 AM CT), ledger 20261204074309, through apply_migration, on the second send,
--   with no run live at the twin depot. The first send failed in the patch loop (a PL/pgSQL variable named `fn` was
--   ambiguous with the patch table's column) and rolled back whole; the variable is `v_fn` now. The ledger holds this
--   whole file byte for byte as committed before this note and the version line, without its final newline (md5
--   8195b15f0d6e7fe0ede50c86f374c5ed). V1 passed for all five patched functions. V2 on the twin depot's newest finished
--   run, rolled back: STALL-01, empty with a car reserved to it, stuck; its charger went 'Unavailable', the stall
--   'maintenance', the reserved car was requeued to another fast-charger post ('requeued_same_class'), and another car's
--   held booking was released ('hall_door_stuck'); the calendar refused a new car there and the candidate source left it
--   out. STALL-02, with a car inside whose demate tether had ended, stuck; its charger stayed 'Available' and the car was
--   not released. The tick 31 minutes on freed both doors, put STALL-01 back to 'available' with its charger 'Available',
--   released the car in STALL-02, and the calendar took a new booking on STALL-01. With the dial at 0 a stick was refused
--   ('hall_door_faults_off'). With the doors working and the rate at 1,000,000, the tick stuck 30 of 30 posts; with the
--   doors standing open it stuck none and freed all 30 at their repair. Two hall_door.stuck and two hall_door.cleared
--   events. The probe left nothing behind. hall_door_faults is 1 at the twin depot under 'Chase (delegated to Claude
--   Code: 0859)'.
--
-- ROLLBACK: EXECUTE each `definition` in ottoq_schema_snapshots WHERE label = '0859_pre'; DROP FUNCTION
--   public.ottoq_hall_doors_tick(uuid,timestamptz,timestamptz), public.ottoq_hall_door_clear(uuid,text,timestamptz),
--   public.ottoq_hall_door_stick(uuid,uuid,numeric,text,timestamptz), public.ottoq_hall_door_stuck(uuid),
--   public.ottoq_hall_door_faults_on(uuid); DELETE FROM public.ottoq_run_scope_registry WHERE table_name =
--   'ottoq_hall_door_faults'; DROP TABLE public.ottoq_hall_door_faults; DELETE FROM public.ottoq_event_types_catalog
--   WHERE introduced_in = '0859'; DELETE FROM public.ottoq_policy_params WHERE param_key LIKE 'hall_door\_%'; DELETE FROM
--   public.ottoq_policy_param_catalog WHERE param_key IN ('hall_door_faults','hall_door_stuck_per_1000_door_h',
--   'hall_door_repair_min'); DELETE FROM public.ottoq_cert_lineage WHERE name LIKE '0859_%'. Restore any charger left
--   'Unavailable' or stall left 'maintenance' by an open fault first (public.ottoq_hall_door_clear on each).

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
DECLARE r record;
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0859 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0859 P0: a run is live at the twin depot; apply between runs';
  END IF;
  FOR r IN SELECT * FROM (VALUES
      ('public.ottoq_hall_doors(uuid)',                                                     'aa18c81a5ed23b3daedc0dd9f5f9217f'),
      ('public.ottoq_release_expired_tethers(timestamptz)',                                 '1037f381572a240a4548f75bf0b222b1'),
      ('public.ottoq_sim_advance_tick_world(uuid)',                                         '68e1972bde201f7dfc64ffbac9e1e16d'),
      ('twin.ottoq_world_advance()',                                                        '4a078b5996e24f7fa5d314880219a660'),
      ('ottoq.ottoq_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,uuid,uuid,text)', '53a26f0f1867e030644855fbd5d2a115'),
      ('ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])',
                                                                                            'f2b9a20e40d09c85e20927366aa1e82f')
    ) AS t(fn, src_md5)
  LOOP
    IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure(r.fn)) IS DISTINCT FROM r.src_md5 THEN
      RAISE EXCEPTION '0859 P1: % is not the body this file was written against', r.fn;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0859_%')
     OR EXISTS (SELECT 1 FROM public.ottoq_policy_param_catalog WHERE param_key = 'hall_door_faults')
     OR to_regclass('public.ottoq_hall_door_faults') IS NOT NULL THEN
    RAISE EXCEPTION '0859 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0859_pre', 'function', n.nspname, p.proname, pg_get_functiondef(p.oid), md5(pg_get_functiondef(p.oid))
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
 WHERE p.oid IN (to_regprocedure('public.ottoq_hall_doors(uuid)'),
                 to_regprocedure('public.ottoq_release_expired_tethers(timestamptz)'),
                 to_regprocedure('public.ottoq_sim_advance_tick_world(uuid)'),
                 to_regprocedure('twin.ottoq_world_advance()'),
                 to_regprocedure('ottoq.ottoq_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,uuid,uuid,text)'),
                 to_regprocedure('ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])'));

INSERT INTO public.ottoq_policy_param_catalog
       (param_key, description, default_value, min_value, max_value, affects, agent_writable)
VALUES
  ('hall_door_faults',
   '0859: 1 = a charging hall''s stall door can stick shut. While it is stuck no car is seated at its post, a car on its '
   'way there goes to another post, and a car already inside finishes its charge and waits to leave until the door is '
   'freed. Read only where hall_doors is also 1. 0 = the doors never fail, as before 0859.',
   0, 0, 1, 'public.ottoq_hall_doors_tick; public.ottoq_hall_door_stick', false),
  ('hall_door_stuck_per_1000_door_h',
   '0859: how often a fast-charger post''s door sticks shut, per 1,000 door-hours while the doors are working (cold or '
   'wet air). In mild dry air the doors stand open and cannot stick. ASSUMPTION pending R-24: no published rate was found.',
   0.05, 0, 1000000, 'public.ottoq_hall_doors_tick', false),
  ('hall_door_repair_min',
   '0859: minutes a technician takes to free a stuck hall door. ASSUMPTION pending R-24.',
   30, 1, 480, 'public.ottoq_hall_door_stick', false);

-- ──────────────────────────────────────────────────────────────────────────────────────── the table
CREATE TABLE public.ottoq_hall_door_faults (
  fault_id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sim_run_id        uuid REFERENCES public.ottoq_sim_runs(sim_run_id),
  data_source       text NOT NULL CHECK (data_source IN ('production', 'twin', 'replay', 'shadow')),
  depot_id          uuid NOT NULL,
  stall_id          uuid NOT NULL REFERENCES public.stalls(id) ON DELETE CASCADE,
  charger_id        uuid,
  source            text NOT NULL CHECK (source IN ('twin', 'scenario', 'operator')),
  stuck_at          timestamptz NOT NULL,
  clears_at         timestamptz NOT NULL,
  cleared_at        timestamptz,
  cleared_by        text,
  car_inside        uuid REFERENCES public.vehicles(id) ON DELETE SET NULL,
  cars_moved        jsonb NOT NULL DEFAULT '[]'::jsonb,
  bookings_released integer NOT NULL DEFAULT 0,
  made_unavailable  boolean NOT NULL DEFAULT false,
  made_maintenance  boolean NOT NULL DEFAULT false,
  event_id          uuid,
  created_at        timestamptz NOT NULL DEFAULT now(),
  CHECK (clears_at > stuck_at),
  CHECK (cleared_at IS NULL OR cleared_at >= stuck_at),
  CHECK ((cleared_at IS NULL) = (cleared_by IS NULL))
);
CREATE UNIQUE INDEX ottoq_hall_door_faults_one_open
  ON public.ottoq_hall_door_faults (stall_id, COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid))
  WHERE cleared_at IS NULL;
CREATE INDEX ottoq_hall_door_faults_run_idx ON public.ottoq_hall_door_faults (sim_run_id, stuck_at);
COMMENT ON TABLE public.ottoq_hall_door_faults IS
  '0859: one row per charging-hall stall door stuck shut: when, until when, the car inside, the cars sent elsewhere, and '
  'what was taken out of service (so freeing the door puts back only that). Written only by public.ottoq_hall_door_stick '
  'and public.ottoq_hall_door_clear. Run-scoped (class engine); production faults (NULL) are permanent.';
ALTER TABLE public.ottoq_hall_door_faults ENABLE ROW LEVEL SECURITY;

INSERT INTO public.ottoq_run_scope_registry (table_schema, table_name, column_name, class, note)
VALUES ('public', 'ottoq_hall_door_faults', 'sim_run_id', 'engine',
        '0859: a sim run''s stuck hall doors die with the run, as its bookings do; production faults (NULL) are permanent.');

-- ──────────────────────────────────────────────────────────────────────────────────────── the functions
CREATE FUNCTION public.ottoq_hall_door_faults_on(p_sim_run_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0859: the run's depot has hall doors (0850) and they can stick shut (hall_door_faults). Total.
  SELECT COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_doors', 0), 0) >= 1
     AND COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_door_faults', 0), 0) >= 1
$f$;

CREATE FUNCTION public.ottoq_hall_door_stuck(p_stall_id uuid)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0859: the stall's hall door is stuck shut now: an open fault of a running run, or of production (NULL run). Total:
  -- public.ottoq_release_expired_tethers swallows its own errors, so a raise here would stop every release.
  SELECT p_stall_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.ottoq_hall_door_faults f
      LEFT JOIN public.ottoq_sim_runs r ON r.sim_run_id = f.sim_run_id
     WHERE f.stall_id = p_stall_id AND f.cleared_at IS NULL
       AND (f.sim_run_id IS NULL OR r.status = 'running'))
$f$;

COMMENT ON FUNCTION public.ottoq_hall_door_stuck(uuid) IS
  '0859: true while the stall''s charging-hall door is stuck shut (an open fault of a running run, or of production).';

CREATE FUNCTION public.ottoq_hall_door_stick(p_sim_run_id uuid, p_stall_id uuid, p_repair_min numeric DEFAULT NULL,
                                             p_source text DEFAULT 'scenario', p_at timestamptz DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $f$
-- 0859: a charging hall's stall door sticks shut. The car inside stays and its charge goes on (rule 9); an empty post
-- leaves the pool and its charger says 'Unavailable'; a car reserved to the post and not in it is sent elsewhere by the
-- charger-fault replan; other cars' held bookings inside the repair window are released. Never ends a charge.
DECLARE
  v_run record; v_stall record; v_clock timestamptz; v_repair numeric; v_fault uuid; v_inside uuid; v_bound uuid;
  v_unavail boolean := false; v_maint boolean := false; v_rel integer := 0; v_moved jsonb := '[]'::jsonb;
  v_plan jsonb; v_ev uuid;
BEGIN
  -- 0552 (G285): the run's row first, FOR UPDATE, as the tick takes it, before the stall and the charger.
  SELECT r.sim_run_id, r.depot_id, r.status, r.sim_clock_current INTO v_run
    FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id FOR UPDATE;
  IF v_run.sim_run_id IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'run_not_found'); END IF;
  IF v_run.status <> 'running' THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'run_not_running', 'status', v_run.status);
  END IF;
  IF NOT public.ottoq_hall_door_faults_on(p_sim_run_id) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'hall_door_faults_off');
  END IF;
  IF p_source IS NULL OR p_source NOT IN ('twin', 'scenario', 'operator') THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'bad_source', 'source', p_source);
  END IF;
  SELECT s.id, s.depot_id, s.stall_code, s.stall_type::text AS stype, s.status, s.current_vehicle_id, s.reserved_by,
         s.ocpp_charger_id
    INTO v_stall FROM public.stalls s WHERE s.id = p_stall_id FOR UPDATE;
  IF v_stall.id IS NULL OR v_stall.depot_id IS DISTINCT FROM v_run.depot_id THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'stall_not_at_the_runs_depot');
  END IF;
  -- the halls (0850) hold the fast-charger posts; no other stall has a hall door
  IF v_stall.stype <> 'dcfc' THEN RETURN jsonb_build_object('ok', false, 'reason', 'no_hall_door', 'stall_type', v_stall.stype); END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults f
              WHERE f.stall_id = p_stall_id AND f.sim_run_id = p_sim_run_id AND f.cleared_at IS NULL) THEN
    RETURN jsonb_build_object('ok', false, 'reason', 'already_stuck');
  END IF;

  v_clock  := COALESCE(p_at, v_run.sim_clock_current, now());
  v_repair := LEAST(GREATEST(COALESCE(p_repair_min, public.ottoq_policy_get(p_sim_run_id, 'hall_door_repair_min', 30), 30), 1), 480);
  v_inside := v_stall.current_vehicle_id;
  IF v_stall.reserved_by IS NOT NULL AND v_stall.reserved_by IS DISTINCT FROM v_inside THEN
    v_bound := v_stall.reserved_by;
  END IF;

  -- the fault first, so every gate (the calendar, the candidate source, the replan's search) already reads it
  INSERT INTO public.ottoq_hall_door_faults (sim_run_id, data_source, depot_id, stall_id, charger_id, source, stuck_at,
                                             clears_at, car_inside)
  VALUES (p_sim_run_id, 'twin', v_run.depot_id, p_stall_id, v_stall.ocpp_charger_id, p_source, v_clock,
          v_clock + make_interval(secs => v_repair * 60), v_inside)
  RETURNING fault_id INTO v_fault;

  -- an empty post: out of the pool, and its charger offers no new session. A post with a car in it keeps its charger
  -- as it is, so the car's session starts or goes on (§2, §3).
  IF v_inside IS NULL THEN
    IF v_stall.ocpp_charger_id IS NOT NULL THEN
      UPDATE public.ottoq_ocpp_chargers SET station_state = 'Unavailable', station_state_changed_at = v_clock
       WHERE charger_id = v_stall.ocpp_charger_id AND station_state = 'Available';
      v_unavail := FOUND;
    END IF;
    UPDATE public.stalls SET status = 'maintenance' WHERE id = p_stall_id AND status = 'available';
    v_maint := FOUND;
  END IF;

  -- other cars' held bookings on the post inside the repair window
  WITH r AS (
    UPDATE public.ottoq_stall_bookings b
       SET state = 'released', released_at = GREATEST(v_clock, b.booked_at_sim), release_reason = 'hall_door_stuck'
     WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = p_stall_id AND b.state = 'held'
       AND b.vehicle_id IS DISTINCT FROM v_inside
       AND b.during && tstzrange(v_clock, v_clock + make_interval(secs => v_repair * 60), '[)')
    RETURNING b.booking_id)
  SELECT count(*) INTO v_rel FROM r;

  -- a car on its way to the post goes elsewhere (the charger-fault replan; it reads the fault through the candidate source)
  IF v_bound IS NOT NULL THEN
    UPDATE public.stalls SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
     WHERE id = p_stall_id AND reserved_by = v_bound;
    BEGIN
      v_plan := ottoq.ottoq_replan_after_charger_fault(v_bound, p_sim_run_id, v_run.depot_id, 'dcfc',
                                                       v_stall.ocpp_charger_id, 'HALL_DOOR_STUCK', v_clock);
    EXCEPTION WHEN OTHERS THEN
      v_plan := jsonb_build_object('vehicle_id', v_bound, 'disposition', 'replan_failed', 'error', SQLERRM);
    END;
    v_moved := v_moved || jsonb_build_array(v_plan);
  END IF;

  BEGIN
    v_ev := public.ottoq_record_event(
      p_actor_type => CASE WHEN p_source = 'operator' THEN 'depot_tech' ELSE 'external_sensor' END,
      p_event_type => 'hall_door.stuck', p_entity_type => 'stall', p_entity_id => p_stall_id,
      p_payload => jsonb_build_object('fault_id', v_fault, 'stall_code', v_stall.stall_code, 'stuck_at', v_clock,
                                      'clears_at', v_clock + make_interval(secs => v_repair * 60), 'source', p_source,
                                      'car_inside', v_inside, 'cars_moved', v_moved, 'bookings_released', v_rel,
                                      'charger_unavailable', v_unavail, 'stall_out_of_pool', v_maint),
      p_actor_id => 'hall_door', p_depot_id => v_run.depot_id, p_severity => 'warning',
      p_ingest_source => 'kernel', p_data_source => 'twin', p_sim_run_id => p_sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING '0859 hall_door.stuck event: %', SQLERRM;
  END;

  UPDATE public.ottoq_hall_door_faults
     SET cars_moved = v_moved, bookings_released = v_rel, made_unavailable = v_unavail, made_maintenance = v_maint,
         event_id = v_ev
   WHERE fault_id = v_fault;

  RETURN jsonb_build_object('ok', true, 'fault_id', v_fault, 'stall_id', p_stall_id, 'stall_code', v_stall.stall_code,
                            'stuck_at', v_clock, 'clears_at', v_clock + make_interval(secs => v_repair * 60),
                            'car_inside', v_inside, 'cars_moved', v_moved, 'bookings_released', v_rel,
                            'made_unavailable', v_unavail, 'made_maintenance', v_maint);
END;
$f$;

COMMENT ON FUNCTION public.ottoq_hall_door_stick(uuid,uuid,numeric,text,timestamptz) IS
  '0859: a charging hall''s stall door sticks shut (the scenario injector, an operator''s report, or the twin''s draw). '
  'The car inside stays and charges on; an empty post leaves the pool; a car on its way is replanned. Never ends a charge.';

CREATE FUNCTION public.ottoq_hall_door_clear(p_fault_id uuid, p_by text DEFAULT 'depot_tech', p_at timestamptz DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $f$
-- 0859: a stuck hall door is freed. Puts back only what the stick took out of service: the charger from 'Unavailable'
-- to 'Available', and the stall from 'maintenance' to 'available' if it is still empty and its charger is not Faulted
-- (a charger fault keeps it out, and twin.ottoq_sim_recover_chargers returns it when the charger is repaired, 0550).
DECLARE v_f public.ottoq_hall_door_faults%ROWTYPE; v_clock timestamptz; v_ch boolean := false; v_st boolean := false;
BEGIN
  SELECT * INTO v_f FROM public.ottoq_hall_door_faults WHERE fault_id = p_fault_id FOR UPDATE;
  IF v_f.fault_id IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'fault_not_found'); END IF;
  IF v_f.cleared_at IS NOT NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'already_cleared'); END IF;
  v_clock := GREATEST(v_f.stuck_at,
                      COALESCE(p_at, (SELECT r.sim_clock_current FROM public.ottoq_sim_runs r WHERE r.sim_run_id = v_f.sim_run_id), now()));
  UPDATE public.ottoq_hall_door_faults SET cleared_at = v_clock, cleared_by = COALESCE(p_by, 'depot_tech')
   WHERE fault_id = p_fault_id;
  IF v_f.made_unavailable AND v_f.charger_id IS NOT NULL THEN
    UPDATE public.ottoq_ocpp_chargers SET station_state = 'Available', station_state_changed_at = v_clock
     WHERE charger_id = v_f.charger_id AND station_state = 'Unavailable';
    v_ch := FOUND;
  END IF;
  IF v_f.made_maintenance THEN
    UPDATE public.stalls s SET status = 'available'
     WHERE s.id = v_f.stall_id AND s.status = 'maintenance' AND s.current_vehicle_id IS NULL
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_ocpp_chargers c
                        WHERE c.charger_id = s.ocpp_charger_id AND c.station_state = 'Faulted');
    v_st := FOUND;
  END IF;
  BEGIN
    PERFORM public.ottoq_record_event(
      p_actor_type => CASE WHEN COALESCE(p_by, 'depot_tech') = 'run_ended' THEN 'system' ELSE 'depot_tech' END,
      p_event_type => 'hall_door.cleared', p_entity_type => 'stall', p_entity_id => v_f.stall_id,
      p_payload => jsonb_build_object('fault_id', v_f.fault_id, 'stuck_at', v_f.stuck_at, 'cleared_at', v_clock,
                                      'minutes_stuck', round(extract(epoch FROM v_clock - v_f.stuck_at) / 60.0, 2),
                                      'by', COALESCE(p_by, 'depot_tech'), 'charger_back', v_ch, 'stall_back', v_st),
      p_actor_id => COALESCE(p_by, 'depot_tech'), p_depot_id => v_f.depot_id, p_severity => 'info',
      p_parent_event_id => v_f.event_id, p_ingest_source => 'kernel', p_data_source => v_f.data_source,
      p_sim_run_id => v_f.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING '0859 hall_door.cleared event: %', SQLERRM;
  END;
  RETURN jsonb_build_object('ok', true, 'fault_id', p_fault_id, 'cleared_at', v_clock, 'charger_back', v_ch, 'stall_back', v_st);
END;
$f$;

COMMENT ON FUNCTION public.ottoq_hall_door_clear(uuid,text,timestamptz) IS
  '0859: a stuck hall door is freed; puts back only what the stick took out of service.';

CREATE FUNCTION public.ottoq_hall_doors_tick(p_sim_run_id uuid, p_from timestamptz, p_to timestamptz)
RETURNS jsonb
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $f$
-- 0859: once a tick. (1) frees doors whose repair is due; (2) closes open faults of this depot's runs that are no
-- longer running (the next run's seed puts the chargers and stalls back); (3) with the doors working, draws new stuck
-- doors from the run's seed; (4) keeps a stuck post out of service: an emptied post leaves the pool, and a car reserved
-- to it since the stick is sent elsewhere. Never ends a charge.
DECLARE
  v_run record; f record; s record; v_mode text; v_rate numeric; v_p numeric := 0; v_r jsonb; v_plan jsonb;
  v_cleared integer := 0; v_ended integer := 0; v_stuck integer := 0; v_moved integer := 0;
BEGIN
  SELECT r.sim_run_id, r.depot_id, r.status, r.sim_clock_start, r.random_seed INTO v_run
    FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
  IF v_run.sim_run_id IS NULL OR p_to IS NULL THEN RETURN jsonb_build_object('ok', false, 'reason', 'no_run'); END IF;

  -- (1) the repair
  FOR f IN SELECT h.fault_id, h.clears_at FROM public.ottoq_hall_door_faults h
            WHERE h.sim_run_id = p_sim_run_id AND h.cleared_at IS NULL AND h.clears_at <= p_to
            ORDER BY h.clears_at, h.fault_id LOOP
    PERFORM public.ottoq_hall_door_clear(f.fault_id, 'depot_tech', f.clears_at);
    v_cleared := v_cleared + 1;
  END LOOP;

  -- (2) a run that ended with a door stuck
  FOR f IN SELECT h.fault_id, GREATEST(h.stuck_at, r.sim_clock_current) AS at
             FROM public.ottoq_hall_door_faults h JOIN public.ottoq_sim_runs r ON r.sim_run_id = h.sim_run_id
            WHERE h.depot_id = v_run.depot_id AND h.sim_run_id <> p_sim_run_id AND h.cleared_at IS NULL
              AND r.status <> 'running'
            ORDER BY h.stuck_at, h.fault_id LOOP
    UPDATE public.ottoq_hall_door_faults SET cleared_at = f.at, cleared_by = 'run_ended' WHERE fault_id = f.fault_id;
    v_ended := v_ended + 1;
  END LOOP;

  IF v_run.status <> 'running' OR NOT public.ottoq_hall_door_faults_on(p_sim_run_id) THEN
    RETURN jsonb_build_object('ok', true, 'on', false, 'cleared', v_cleared, 'ended', v_ended);
  END IF;

  -- (3) the draw: only while the doors work (in mild dry air they stand open and cannot stick shut)
  v_mode := public.ottoq_hall_doors(p_sim_run_id) ->> 'mode';
  IF v_mode = 'working' AND p_from IS NOT NULL AND p_to > p_from THEN
    v_rate := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_door_stuck_per_1000_door_h', 0.05), 0.05), 0);
    v_p := 1 - exp(-(v_rate / 1000.0) * (extract(epoch FROM p_to - p_from) / 3600.0));
    IF v_p > 0 THEN
      FOR s IN SELECT st.id FROM public.stalls st
                WHERE st.depot_id = v_run.depot_id AND st.stall_type::text = 'dcfc'
                  AND NOT EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults h
                                   WHERE h.stall_id = st.id AND h.sim_run_id = p_sim_run_id AND h.cleared_at IS NULL)
                ORDER BY st.id LOOP
        IF twin.ottoq_sim_seeded_random(COALESCE(v_run.random_seed, 0),
             'hall_door_stuck:' || s.id::text || ':' ||
             floor(extract(epoch FROM p_to - COALESCE(v_run.sim_clock_start, p_from)))::bigint::text) < v_p THEN
          v_r := public.ottoq_hall_door_stick(p_sim_run_id, s.id, NULL, 'twin', p_to);
          IF COALESCE((v_r ->> 'ok')::boolean, false) THEN v_stuck := v_stuck + 1; END IF;
        END IF;
      END LOOP;
    END IF;
  END IF;

  -- (4) what a stuck door keeps holding
  WITH u AS (
    UPDATE public.ottoq_ocpp_chargers c SET station_state = 'Unavailable', station_state_changed_at = p_to
      FROM public.ottoq_hall_door_faults h JOIN public.stalls st ON st.id = h.stall_id
     WHERE h.sim_run_id = p_sim_run_id AND h.cleared_at IS NULL
       AND c.charger_id = st.ocpp_charger_id AND st.current_vehicle_id IS NULL AND c.station_state = 'Available'
    RETURNING h.fault_id)
  UPDATE public.ottoq_hall_door_faults h SET made_unavailable = true FROM u WHERE h.fault_id = u.fault_id;
  WITH u AS (
    UPDATE public.stalls st SET status = 'maintenance'
      FROM public.ottoq_hall_door_faults h
     WHERE h.stall_id = st.id AND h.sim_run_id = p_sim_run_id AND h.cleared_at IS NULL
       AND st.current_vehicle_id IS NULL AND st.status = 'available'
    RETURNING h.fault_id)
  UPDATE public.ottoq_hall_door_faults h SET made_maintenance = true FROM u WHERE h.fault_id = u.fault_id;
  FOR f IN SELECT h.fault_id, st.id AS stall_id, st.reserved_by, st.ocpp_charger_id
             FROM public.ottoq_hall_door_faults h JOIN public.stalls st ON st.id = h.stall_id
            WHERE h.sim_run_id = p_sim_run_id AND h.cleared_at IS NULL
              AND st.reserved_by IS NOT NULL AND st.reserved_by IS DISTINCT FROM st.current_vehicle_id
            ORDER BY st.id LOOP
    UPDATE public.stalls SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
     WHERE id = f.stall_id AND reserved_by = f.reserved_by;
    BEGIN
      v_plan := ottoq.ottoq_replan_after_charger_fault(f.reserved_by, p_sim_run_id, v_run.depot_id, 'dcfc',
                                                       f.ocpp_charger_id, 'HALL_DOOR_STUCK', p_to);
    EXCEPTION WHEN OTHERS THEN
      v_plan := jsonb_build_object('vehicle_id', f.reserved_by, 'disposition', 'replan_failed', 'error', SQLERRM);
    END;
    UPDATE public.ottoq_hall_door_faults SET cars_moved = cars_moved || jsonb_build_array(v_plan) WHERE fault_id = f.fault_id;
    v_moved := v_moved + 1;
  END LOOP;

  RETURN jsonb_build_object('ok', true, 'on', true, 'mode', v_mode, 'p', v_p, 'cleared', v_cleared, 'ended', v_ended,
                            'stuck', v_stuck, 'moved_after', v_moved);
END;
$f$;

COMMENT ON FUNCTION public.ottoq_hall_doors_tick(uuid,timestamptz,timestamptz) IS
  '0859: once a tick: frees stuck hall doors whose repair is due, draws new ones while the doors work (dial '
  'hall_door_faults), and keeps a stuck post out of service. Never ends a charge.';

CREATE OR REPLACE FUNCTION public.ottoq_hall_doors(p_sim_run_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0850: whether the charging halls' stall doors work or stand open in this run, from the run's newest weather.
  -- Read-only and total: nothing here raises. 0859: public.ottoq_hall_doors_tick reads `mode` (a door that stands open
  -- cannot stick shut), and `stuck` lists the doors stuck shut now, each with the car inside its post.
  WITH d AS (
    SELECT COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_doors', 0), 0) >= 1                AS built,
           COALESCE(public.ottoq_policy_get(p_sim_run_id, 'hall_doors_work_below_c', 10), 10)     AS below_c
  ), w AS (
    SELECT w.ambient_temp_c AS temp_c, w.precip_state::text AS precip
      FROM public.ottoq_weather_snapshots w
     WHERE w.sim_run_id = p_sim_run_id
     ORDER BY w.sim_clock_at DESC, w.snapshot_id DESC LIMIT 1
  ), a AS (
    SELECT d.built, d.below_c, w.temp_c, w.precip,
           CASE WHEN NOT d.built THEN 'none'
                WHEN w.precip IS NOT NULL AND w.precip <> 'dry' THEN 'working'
                WHEN w.temp_c IS NOT NULL AND w.temp_c < d.below_c THEN 'working'
                ELSE 'held_open' END AS mode,
           CASE WHEN NOT d.built THEN 'not_built'
                WHEN w.precip IS NOT NULL AND w.precip <> 'dry' THEN 'precipitation'
                WHEN w.temp_c IS NOT NULL AND w.temp_c < d.below_c THEN 'cold'
                WHEN w.temp_c IS NULL AND w.precip IS NULL THEN 'no_weather'
                ELSE 'mild_and_dry' END AS reason
      FROM d LEFT JOIN w ON true
  ), st AS (
    SELECT COALESCE(jsonb_agg(jsonb_build_object('fault_id', f.fault_id, 'stall_id', f.stall_id,
                                                 'stall_code', s.stall_code, 'since', f.stuck_at,
                                                 'clears_at', f.clears_at, 'car_inside', s.current_vehicle_id,
                                                 'source', f.source)
                              ORDER BY s.stall_code, f.fault_id), '[]'::jsonb) AS stuck
      FROM public.ottoq_hall_door_faults f JOIN public.stalls s ON s.id = f.stall_id
     WHERE f.sim_run_id = p_sim_run_id AND f.cleared_at IS NULL
  )
  SELECT jsonb_build_object('mode', a.mode, 'reason', a.reason, 'temp_c', a.temp_c, 'precip', a.precip,
                            'work_below_c', a.below_c, 'stuck', st.stuck)
    FROM a CROSS JOIN st
$function$;

INSERT INTO public.ottoq_event_types_catalog (event_type, category, description, emitter, default_severity, introduced_in, deprecated)
VALUES
  ('hall_door.stuck', 'system_event',
   'A charging hall''s stall door stuck shut. No car is seated at its post until it is freed; a car reserved to the post '
   'is sent elsewhere; a car inside finishes its charge and waits to leave.',
   'public.ottoq_hall_door_stick (0859)', 'warning', '0859', false),
  ('hall_door.cleared', 'system_event',
   'A stuck charging-hall door was freed, and what it took out of service was put back. The parent event is the stuck '
   'event.',
   'public.ottoq_hall_door_clear (0859)', 'info', '0859', false);

-- ──────────────────────────────────────────────────────────────────────────────────────── the patches
CREATE TEMP TABLE _0859_patch (fn text, ord int, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0859_patch VALUES
-- the calendar's one writer: no booking on a stuck post for any car but the one already in it
('ottoq.ottoq_book_stall(uuid,uuid,uuid,text,timestamptz,timestamptz,uuid,uuid,text)', 1,
 $o$  INSERT INTO public.ottoq_stall_bookings
    (sim_run_id, stall_id, vehicle_id, visit_id, leg_id, purpose, during, booked_by)$o$,
 $n$  -- 0859: a stall whose charging-hall door is stuck shut takes no car but the one already in it. A NULL return is
  -- this function's refusal, and the caller tries its next candidate.
  IF EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults hf
              WHERE hf.stall_id = p_stall_id AND hf.cleared_at IS NULL
                AND hf.sim_run_id IS NOT DISTINCT FROM p_sim_run_id)
     AND NOT EXISTS (SELECT 1 FROM public.stalls hs WHERE hs.id = p_stall_id AND hs.current_vehicle_id = p_vehicle_id)
  THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.ottoq_stall_bookings
    (sim_run_id, stall_id, vehicle_id, visit_id, leg_id, purpose, during, booked_by)$n$),
-- the shared candidate source: a stuck post is offered to no one
('ottoq.ottoq_stall_free_between(uuid,uuid,timestamptz,timestamptz,text,text,integer,text[])', 1,
 $o$    -- ══════════════════ CALENDAR READ — MUST MATCH THE CONSTRAINT ══════════════════$o$,
 $n$    -- 0859: a stall whose charging-hall door is stuck shut is offered to no one until the door is freed.
    AND NOT EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults hf
                     WHERE hf.stall_id = s.id AND hf.cleared_at IS NULL
                       AND hf.sim_run_id IS NOT DISTINCT FROM p_sim_run_id)
    -- ══════════════════ CALENDAR READ — MUST MATCH THE CONSTRAINT ══════════════════$n$),
-- the single releaser: a car waits inside a stuck post
('public.ottoq_release_expired_tethers(timestamptz)', 1,
 $o$       -- 0828: nor, for at most 4 minutes past the tether's end,$o$,
 $n$       -- 0859: nor while the stall's charging-hall door is stuck shut. The car has finished its charge and waits
       -- inside until the door is freed (public.ottoq_hall_doors_tick frees it at its repair). Demate only: a car
       -- still being plugged in is in its stall and charges there.
       AND NOT (COALESCE(v.robotic_tether_direction, 'demate') = 'demate'
                AND public.ottoq_hall_door_stuck(v.robotic_tether_stall_id))
       -- 0828: nor, for at most 4 minutes past the tether's end,$n$),
-- the demo tick: the doors before the tether release
('public.ottoq_sim_advance_tick_world(uuid)', 1,
 $o$  -- ═══════════ 0011-TETHER: THE ROBOT HAS FINISHED DEMATING ═══════════$o$,
 $n$  -- 0859: the charging halls' stall doors (dial hall_door_faults): a stuck door's repair, the twin's draw, and what a
  -- stuck door holds. Before the tether release, so a door freed this tick lets its car leave this tick. v_run is the
  -- row read at the tick's start, so its clock is the tick's old clock.
  BEGIN PERFORM public.ottoq_hall_doors_tick(p_sim_run_id, v_run.sim_clock_current, v_new_sim_clock);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'hall doors: %', SQLERRM; END;
  -- ═══════════ 0011-TETHER: THE ROBOT HAS FINISHED DEMATING ═══════════$n$),
-- the cron tick: the same
('twin.ottoq_world_advance()', 1,
 $o$  -- 0718 (G436): the single releaser of a fast charger's demate tether.$o$,
 $n$  -- 0859: the charging halls' stall doors (dial hall_door_faults), before the tether release, as in the demo tick.
  BEGIN PERFORM public.ottoq_hall_doors_tick(v_run.sim_run_id, v_run.sim_clock_current, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance hall doors: %', SQLERRM; END;
  -- 0718 (G436): the single releaser of a fast charger's demate tether.$n$);

DO $patch$
DECLARE p record; v_fn text; v_def text; v_back text; n int; c_fn regprocedure;
BEGIN
  FOR v_fn IN SELECT DISTINCT t.fn FROM _0859_patch t ORDER BY 1 LOOP
    c_fn := v_fn::regprocedure;
    v_def := pg_get_functiondef(c_fn);
    FOR p IN SELECT * FROM _0859_patch t WHERE t.fn = v_fn ORDER BY ord LOOP
      n := (length(v_def) - length(replace(v_def, p.c_old, ''))) / length(p.c_old);
      IF n <> 1 THEN RAISE EXCEPTION '0859 V1: % anchor % matches % times, not 1', v_fn, p.ord, n; END IF;
      v_def := replace(v_def, p.c_old, p.c_new);
    END LOOP;
    EXECUTE v_def;
    IF pg_get_functiondef(c_fn) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0859 V1: % is not stored as patched', v_fn;
    END IF;
    v_back := v_def;
    FOR p IN SELECT * FROM _0859_patch t WHERE t.fn = v_fn ORDER BY ord DESC LOOP
      v_back := replace(v_back, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_back) IS DISTINCT FROM
       (SELECT s.def_md5 FROM public.ottoq_schema_snapshots s
         WHERE s.label = '0859_pre' AND s.object_name = (SELECT pr.proname FROM pg_proc pr WHERE pr.oid = c_fn)
         ORDER BY s.snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0859 V1: % with the patch reversed is not the pre-image', v_fn;
    END IF;
  END LOOP;
END $patch$;

DO $v1$
DECLARE v_n integer;
BEGIN
  SELECT count(*) INTO v_n FROM public.ottoq_check_run_scope_registry() f WHERE f.table_name = 'ottoq_hall_door_faults';
  IF v_n > 0 THEN RAISE EXCEPTION '0859 V1: the run-scope registry check names ottoq_hall_door_faults (% findings)', v_n; END IF;
END $v1$;

-- ──────────────────────────────────────────────────────── V2: the probe. It raises to roll its writes back.
CREATE FUNCTION pg_temp._0859_probe() RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_r jsonb := '{}'::jsonb; v_detail text; x jsonb; t jsonb;
  s1 uuid; s2 uuid; ch1 uuid; ch2 uuid; ca uuid; cb uuid; cc uuid; cd uuid; v_bk uuid; v_bk2 uuid;
  v_ev0 bigint; v_n integer; v_dcfc integer;
BEGIN
  SELECT r.sim_run_id, r.sim_clock_current INTO v_run, v_clock FROM public.ottoq_sim_runs r
   WHERE r.depot_id = c_depot AND r.status <> 'running' AND r.sim_clock_current IS NOT NULL
   ORDER BY r.started_at DESC LIMIT 1;
  IF v_run IS NULL THEN RAISE EXCEPTION '0859 V2: no finished run at the twin depot to probe with'; END IF;
  SELECT count(*) INTO v_dcfc FROM public.stalls WHERE depot_id = c_depot AND stall_type::text = 'dcfc';
  -- two posts with chargers, and four cars with no open visit anywhere (so 0760 and 0828 cannot hold them)
  SELECT st.id, st.ocpp_charger_id INTO s1, ch1 FROM public.stalls st
   WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' AND st.ocpp_charger_id IS NOT NULL ORDER BY st.stall_code LIMIT 1;
  SELECT st.id, st.ocpp_charger_id INTO s2, ch2 FROM public.stalls st
   WHERE st.depot_id = c_depot AND st.stall_type::text = 'dcfc' AND st.ocpp_charger_id IS NOT NULL ORDER BY st.stall_code OFFSET 1 LIMIT 1;
  WITH c AS (SELECT v.id FROM public.vehicles v
              WHERE v.home_depot_id = c_depot AND v.category = 'autonomous'
                AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress'))
              ORDER BY v.id LIMIT 4)
  SELECT (array_agg(id))[1], (array_agg(id))[2], (array_agg(id))[3], (array_agg(id))[4] INTO ca, cb, cc, cd FROM c;
  IF s1 IS NULL OR s2 IS NULL OR cd IS NULL THEN RAISE EXCEPTION '0859 V2: not enough posts or cars to probe with'; END IF;
  BEGIN
    UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = v_run;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('depot', c_depot, 'hall_door_faults', 1, '0859 probe', now()),
           ('depot', c_depot, 'hall_door_stuck_per_1000_door_h', 0, '0859 probe', now());
    -- the world for the probe: every other car off both posts; S1 empty with car A reserved to it and car C's held
    -- booking inside the repair window; S2 with car B inside, its charge over and its demate tether ended a minute ago
    UPDATE public.vehicles SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL, robotic_tether_direction = NULL,
                               robotic_tether_phase = NULL
     WHERE robotic_tether_stall_id IN (s1, s2);
    UPDATE public.ottoq_stall_bookings SET state = 'released', released_at = GREATEST(v_clock, booked_at_sim), release_reason = 'run_stopped'
     WHERE sim_run_id = v_run AND stall_id IN (s1, s2) AND state IN ('held','active')
       AND during && tstzrange(v_clock - interval '1 day', v_clock + interval '1 day', '[)');
    UPDATE public.ottoq_ocpp_chargers SET station_state = 'Available' WHERE charger_id IN (ch1, ch2);
    UPDATE public.stalls SET current_vehicle_id = NULL, reserved_by = ca, reserved_at = v_clock,
                             reservation_expires_at = v_clock + interval '1 hour', status = 'available'
     WHERE id = s1;
    UPDATE public.stalls SET current_vehicle_id = cb, reserved_by = cb, status = 'occupied' WHERE id = s2;
    UPDATE public.vehicles SET current_stall_id = s2, robotic_tether_stall_id = s2, robotic_tether_direction = 'demate',
                               robotic_tether_until = v_clock - interval '1 minute'
     WHERE id = cb;
    INSERT INTO public.ottoq_stall_bookings (sim_run_id, stall_id, vehicle_id, purpose, during, booked_by, state, booked_at_sim)
    VALUES (v_run, s1, cc, 'charge_dcfc', tstzrange(v_clock + interval '10 minutes', v_clock + interval '40 minutes', '[)'),
            '0859 probe', 'held', v_clock)
    RETURNING booking_id INTO v_bk;
    SELECT count(*) INTO v_ev0 FROM public.ottoq_events WHERE sim_run_id = v_run AND event_type LIKE 'hall_door.%';

    -- (a) the empty post sticks
    x := public.ottoq_hall_door_stick(v_run, s1, 30, 'scenario', v_clock);
    v_r := v_r || jsonb_build_object('s1', x,
      's1_charger', (SELECT station_state FROM public.ottoq_ocpp_chargers WHERE charger_id = ch1),
      's1_status', (SELECT status FROM public.stalls WHERE id = s1),
      's1_reserved_by_a', (SELECT reserved_by = ca FROM public.stalls WHERE id = s1),
      'c_booking', (SELECT jsonb_build_object('state', state, 'reason', release_reason) FROM public.ottoq_stall_bookings WHERE booking_id = v_bk),
      's1_book_d', ottoq.ottoq_book_stall(v_run, s1, cd, 'charge_dcfc', v_clock + interval '5 minutes', v_clock + interval '35 minutes', NULL, NULL, '0859 probe'),
      's1_offered', EXISTS (SELECT 1 FROM ottoq.ottoq_stall_free_between(v_run, c_depot, v_clock, v_clock + interval '1 hour', 'dcfc', NULL, 10000, NULL) fb
                             WHERE fb.stall_id = s1),
      'stuck_listed', (SELECT jsonb_array_length(public.ottoq_hall_doors(v_run) -> 'stuck')));

    -- (b) the post with a car inside sticks; the car is not released
    x := public.ottoq_hall_door_stick(v_run, s2, 30, 'scenario', v_clock);
    PERFORM public.ottoq_release_expired_tethers(v_clock);
    v_r := v_r || jsonb_build_object('s2', x,
      's2_charger', (SELECT station_state FROM public.ottoq_ocpp_chargers WHERE charger_id = ch2),
      'b_held', (SELECT v.robotic_tether_until IS NOT NULL AND st.current_vehicle_id = cb
                   FROM public.vehicles v, public.stalls st WHERE v.id = cb AND st.id = s2),
      'stuck_listed_2', (SELECT jsonb_array_length(public.ottoq_hall_doors(v_run) -> 'stuck')),
      'events_stuck', (SELECT count(*) FROM public.ottoq_events WHERE sim_run_id = v_run AND event_type = 'hall_door.stuck'));

    -- (c) 31 minutes on, the tick frees both doors and the car leaves
    t := public.ottoq_hall_doors_tick(v_run, v_clock, v_clock + interval '31 minutes');
    PERFORM public.ottoq_release_expired_tethers(v_clock + interval '31 minutes');
    v_r := v_r || jsonb_build_object('tick_c', t,
      'open_after', (SELECT count(*) FROM public.ottoq_hall_door_faults WHERE sim_run_id = v_run AND cleared_at IS NULL),
      's1_charger_after', (SELECT station_state FROM public.ottoq_ocpp_chargers WHERE charger_id = ch1),
      's1_status_after', (SELECT status FROM public.stalls WHERE id = s1),
      's2_charger_after', (SELECT station_state FROM public.ottoq_ocpp_chargers WHERE charger_id = ch2),
      'b_released', (SELECT v.robotic_tether_until IS NULL AND st.current_vehicle_id IS DISTINCT FROM cb
                       FROM public.vehicles v, public.stalls st WHERE v.id = cb AND st.id = s2),
      'events_cleared', (SELECT count(*) FROM public.ottoq_events WHERE sim_run_id = v_run AND event_type = 'hall_door.cleared'),
      's1_book_d_after', ottoq.ottoq_book_stall(v_run, s1, cd, 'charge_dcfc', v_clock + interval '41 minutes', v_clock + interval '71 minutes', NULL, NULL, '0859 probe'));

    -- (d) with the dial at 0 a stick is refused
    UPDATE public.ottoq_policy_params SET param_value = 0 WHERE updated_by = '0859 probe' AND param_key = 'hall_door_faults';
    v_r := v_r || jsonb_build_object('dial_0', public.ottoq_hall_door_stick(v_run, s1, 30, 'scenario', v_clock + interval '32 minutes'));

    -- (e) the draw: doors working and the rate high, every free post sticks; then doors standing open, none does
    UPDATE public.ottoq_policy_params SET param_value = 1 WHERE updated_by = '0859 probe' AND param_key = 'hall_door_faults';
    UPDATE public.ottoq_policy_params SET param_value = 1000000 WHERE updated_by = '0859 probe' AND param_key = 'hall_door_stuck_per_1000_door_h';
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
    VALUES ('run', v_run, 'hall_doors_work_below_c', 60, '0859 probe', now());
    t := public.ottoq_hall_doors_tick(v_run, v_clock + interval '32 minutes', v_clock + interval '62 minutes');
    v_r := v_r || jsonb_build_object('tick_e_working', t, 'dcfc_posts', v_dcfc);
    UPDATE public.ottoq_policy_params SET param_value = -40 WHERE updated_by = '0859 probe' AND param_key = 'hall_doors_work_below_c';
    v_r := v_r || jsonb_build_object('mode_cold_off', public.ottoq_hall_doors(v_run) ->> 'mode');
    t := public.ottoq_hall_doors_tick(v_run, v_clock + interval '62 minutes', v_clock + interval '122 minutes');
    v_r := v_r || jsonb_build_object('tick_e_open', t);
    RAISE EXCEPTION USING ERRCODE = 'OQ859', MESSAGE = '0859 V2 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ859' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0859_probe_result (result jsonb) ON COMMIT DROP;
DO $v2$
DECLARE v_r jsonb := pg_temp._0859_probe();
BEGIN
  IF (v_r #>> '{s1,ok}')::boolean IS DISTINCT FROM true OR (v_r #>> '{s1,made_unavailable}')::boolean IS DISTINCT FROM true
     OR (v_r #>> '{s1,made_maintenance}')::boolean IS DISTINCT FROM true OR (v_r #>> '{s1,bookings_released}')::int IS DISTINCT FROM 1
     OR jsonb_array_length(v_r #> '{s1,cars_moved}') IS DISTINCT FROM 1
     OR COALESCE(v_r #>> '{s1,cars_moved,0,disposition}', '') NOT IN ('requeued_same_class', 'temp_parked_awaiting_charger',
                                                                       'no_space_escalated') THEN
    RAISE EXCEPTION '0859 V2: the empty post''s stick did not do what §1 says: %', v_r;
  END IF;
  IF v_r ->> 's1_charger' IS DISTINCT FROM 'Unavailable' OR v_r ->> 's1_status' IS DISTINCT FROM 'maintenance'
     OR (v_r ->> 's1_reserved_by_a')::boolean IS NOT DISTINCT FROM true
     OR v_r #>> '{c_booking,state}' IS DISTINCT FROM 'released' OR v_r #>> '{c_booking,reason}' IS DISTINCT FROM 'hall_door_stuck' THEN
    RAISE EXCEPTION '0859 V2: the empty post is not out of service, or its car and booking were not moved: %', v_r;
  END IF;
  IF jsonb_typeof(v_r -> 's1_book_d') IS DISTINCT FROM 'null' OR (v_r ->> 's1_offered')::boolean IS DISTINCT FROM false
     OR (v_r ->> 'stuck_listed')::int IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION '0859 V2: the calendar or the candidate source still offers a stuck post: %', v_r;
  END IF;
  IF (v_r #>> '{s2,ok}')::boolean IS DISTINCT FROM true OR (v_r #>> '{s2,made_unavailable}')::boolean IS DISTINCT FROM false
     OR (v_r #>> '{s2,made_maintenance}')::boolean IS DISTINCT FROM false OR v_r ->> 's2_charger' IS DISTINCT FROM 'Available'
     OR (v_r ->> 'b_held')::boolean IS DISTINCT FROM true OR (v_r ->> 'stuck_listed_2')::int IS DISTINCT FROM 2
     OR (v_r ->> 'events_stuck')::int IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION '0859 V2: the post with a car inside was not stuck as §1 says, or its car left: %', v_r;
  END IF;
  IF (v_r #>> '{tick_c,cleared}')::int IS DISTINCT FROM 2 OR (v_r ->> 'open_after')::int IS DISTINCT FROM 0
     OR v_r ->> 's1_charger_after' IS DISTINCT FROM 'Available' OR v_r ->> 's1_status_after' IS DISTINCT FROM 'available'
     OR v_r ->> 's2_charger_after' IS DISTINCT FROM 'Available' OR (v_r ->> 'b_released')::boolean IS DISTINCT FROM true
     OR (v_r ->> 'events_cleared')::int IS DISTINCT FROM 2 OR jsonb_typeof(v_r -> 's1_book_d_after') IS DISTINCT FROM 'string' THEN
    RAISE EXCEPTION '0859 V2: the repair did not free both doors and put back what they took, or the car stayed: %', v_r;
  END IF;
  IF (v_r #>> '{dial_0,ok}')::boolean IS DISTINCT FROM false OR v_r #>> '{dial_0,reason}' IS DISTINCT FROM 'hall_door_faults_off' THEN
    RAISE EXCEPTION '0859 V2: with the dial at 0 a stick was not refused: %', v_r;
  END IF;
  IF v_r #>> '{tick_e_working,mode}' IS DISTINCT FROM 'working'
     OR (v_r #>> '{tick_e_working,stuck}')::int IS DISTINCT FROM (v_r ->> 'dcfc_posts')::int THEN
    RAISE EXCEPTION '0859 V2: with the doors working and the rate high, the draw did not stick every free post: %', v_r;
  END IF;
  IF v_r ->> 'mode_cold_off' = 'held_open' AND ((v_r #>> '{tick_e_open,stuck}')::int IS DISTINCT FROM 0
                                                OR (v_r #>> '{tick_e_open,cleared}')::int IS DISTINCT FROM (v_r ->> 'dcfc_posts')::int) THEN
    RAISE EXCEPTION '0859 V2: with the doors standing open, the draw stuck a door or the repairs did not run: %', v_r;
  END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_policy_params WHERE updated_by = '0859 probe')
     OR EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults)
     OR EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0859 V2: the probe left something behind';
  END IF;
  INSERT INTO _0859_probe_result VALUES (v_r);
  RAISE NOTICE '0859 V2: %', v_r;
END $v2$;

-- on at the twin depot, under the name of the person who decided it (rule 12)
INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by, updated_at)
VALUES ('depot', '11111111-1111-1111-1111-111111111111', 'hall_door_faults', 1, 'Chase (delegated to Claude Code: 0859)', now());

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0859_a_stuck_hall_door_blocks_its_post_and_never_ends_a_charge', true, false,
        'hall_door_faults (default 0, 1 at the twin depot): a charging hall''s stall door can stick shut (rate and repair '
        || 'time are ASSUMPTIONS pending R-24). No car is seated at a stuck post; a car reserved to it is replanned; a car '
        || 'inside finishes its charge and waits to leave. The door''s time is not a visit step (0859 §0). Pre-image '
        || '0859_pre. V2 probe at apply (rolled back): '
        || COALESCE((SELECT result::text FROM _0859_probe_result LIMIT 1), 'no result'), now());
COMMIT;

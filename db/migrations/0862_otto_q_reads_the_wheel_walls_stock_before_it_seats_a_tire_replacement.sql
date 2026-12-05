-- migration-version: 20261204221916
-- migration-name:    0862_otto_q_reads_the_wheel_walls_stock_before_it_seats_a_tire_replacement
--
-- 0862  **OTTO-Q keeps a record of the wheel sets in each service bay's wheel wall, and reads it before it sends a car
--        to a service bay for a tire replacement: the car's own set must be in a wall, and the car is seated in the bay
--        whose wall holds it. A car whose set is not on site waits in parking and does not leave.**
--
-- WHY. Chase, 2026-12-03, on OTTO-TIRE: no rack with tires for the arms to select, no storage for used and new tires.
--   The machine was redesigned in the twin (ottoyarddepot-sim PR 186, docs/OTTO-TIRE-V2-DESIGN.md): 2 robot arms and a
--   wheel wall at each side of each service bay. Its section 12.4 item 4 left this for the engine: "the wall's stock as
--   a fact OTTO-Q reads before it seats a replacement, and the bay's record on the service". Chase, 2026-12-04: "Go
--   build the next phase: the wall's stock in the engine".
--
-- §1 WHAT WAS SO (read 2026-12-04, production).
--   (a) Nothing in OTTO-Q knew what wheels a depot holds. 0842 seats a car for tire_replacement when its tread is due
--       (public.ottoq_tire_replacement_due) and a service bay is free. The bay exit fits 8.0 mm from nowhere.
--   (b) The twin depot's two service bays, NASH-SVC-01 and NASH-SVC-02, each have their own walls. An arm reaches only
--       the walls of its own bay (the design doc, 3.5), so a set in one bay's wall cannot go on a car in the other bay.
--   (c) vehicle_need_profile is one row a car, drawn again for each run (drawn_for_run). Tread is written by the seeder
--       and by public.ottoq_wear_mark_serviced only: it does not wear inside a run. At the read, 1 of the twin depot's
--       116 cars was due (under 3.0 mm) and 10 were under 3.5 mm.
--   (d) Three doors send a car to a service bay, and each books it through ottoq.ottoq_enact_space_assignment: the needs
--       card's seat (section (4b) of public.ottoq_decide_tick), the service proposer's admission (section (5)), and a
--       forward reservation the planner made.
--
-- §2 WHAT THIS DOES.
--   THE WALLS. public.ottoq_wheel_walls: one row for each service bay that has wheel walls, with how many sets of 4
--     its upper tier holds (new) and its floor tier holds (worn). The twin depot's two bays: 3 and 3. From the twin's
--     machine facts (public/cad/robot-facts.json: "7 columns by 2 tiers of cradles: 14 wheels a side, 28 in the bay.
--     The floor tier takes the wheels that come off"); the upper tier keeps one column a side free as the waiting cell
--     of a rotation, so 12 new wheels are 3 sets. This is what is installed, not a limit set on the cars (rule 13). A
--     depot with no row here is not gated at all: every function below answers as before for it.
--   THE SETS. public.ottoq_wheel_sets: one row for each set of 4 wheels, for a NAMED car and its owner (rule 14: a
--     wheel is its owner's). A new set is ordered, then on site, then in a wall, then fitted. The 4 wheels that come
--     off are a worn set in the same bay's floor tier until a person collects them. Like vehicle_need_profile it is the
--     depot's state for the world a run draws (drawn_for_run), replaced at the next draw; it is not evidence.
--   ORDER FROM THE TREAD. A trigger on vehicle_need_profile keeps the sets with the tread:
--     - a draw (a run's start) gives a car that is due its set on site, loaded into a wall, and a car under the order
--       line (3.5 mm) a set that is ordered. The design's rule is that a set is ordered for a named car from its
--       measured wear and arrives before the car is due, so a car that starts a run due has its set.
--     - a tread reading inside a world that falls under the order line orders a set. If the car is already due, it
--       waits for that set.
--     - a tread that goes from due to not due is a set fitted: the car's set leaves the wall, and its old wheels are
--       a worn set in that bay's floor tier.
--     ASSUMPTION: the 3.5 mm order line (0.5 mm above the due line). Tread does not wear inside a run, so today the
--     line only decides which cars have a set on order. A wear rate and a supplier's lead time would set it; neither is
--     modeled.
--   THE GATE. public.ottoq_wheel_set_waits(car): the car's replacement is due, its depot has wheel walls, and no set of
--     its own is in a wall. Such a car is not sent to a service bay, by the needs card's seat or by the service
--     proposer, for any service-bay work: it goes once, when its set is there, and all its service-bay work is done in
--     that one seat (the rule Chase gave for the charging posts on 2026-11-12: avoid a second trip to the same kind of
--     stall). It stays owed its tire job, so public.ottoq_departure_clear (0845) holds it: rule 9, it waits in parking.
--   THE BAY. public.ottoq_wheel_wall_admits(car, stall): false only for a service bay whose wall does not hold the
--     due car's set while another bay's does. ottoq.ottoq_enact_space_assignment asks it for each service bay it would
--     choose, and for a forward reservation it would honour.
--   THE RECORD. The set's row says which wall it came from, when it was fitted and which bay the car stood in
--     (fitted_in_stall_id; a difference from the wall's bay is on the row, not hidden). A replacement credited with no
--     set in a wall leaves a row that says so.
--   A PERSON'S DOORS. public.ottoq_wheel_set_received (a set arrives), public.ottoq_wheel_sets_collect_worn (the worn
--     sets leave a bay). The floor tier is not a gate: when it is full at a fitting, the oldest worn set is recorded as
--     collected before the job. Who collects, and when, is not modeled.
--   THE TWIN. public.ottoq_twin_wheel_set_not_delivered(car): the research wing's injector, sim depots only. It puts a
--     car's set back to 'ordered', so a run can show the car waiting.
--   READS. public.ottoq_wheel_wall_board (each wall and what it holds) and public.ottoq_wheel_sets_waiting (each car
--     that waits for its set, and why).
--   Rules. 9: no car leaves with a tire under the limit; a car with no set waits, it is never released and its
--   replacement is never skipped. 10: no setting OTTO-Q changes; the injector is the research wing's. 12: on at the twin
--   depot from the apply (its walls' rows are the switch); checked on one demo run, no pairs. 13: the walls' sizes are
--   the hardware; no car is refused for them (a set with no free cell is on site and is loaded when a cell is free).
--   14: a set is for one car; no owner's set goes on another owner's car, and no car's place in the line changes.
--   15: adds no service-bay visit; a waiting car makes one visit, not two.
--
-- NOT DONE HERE. The twin snapshot does not carry the walls yet, so the yard still draws a stand-in stock. A supplier's
--   lead time, a wear rate and the collection of worn sets are not modeled. The rotation needs no stock and is not
--   gated.
--
-- §3 PRECONDITIONS AND CHECKS. P0 no certification in flight and no live run at the twin depot. P1 the two patched
--   functions are the bodies this file was written against (md5). P2 once.
--   V1 each patched function is stored as its snapshot with exactly this file's substitutions, each matched once.
--   V2 the twin depot has 2 walls; every car there that is due has its set in a wall; no wall holds more than its cells.
--   V3 probes on the twin depot's newest finished run, each rolled back, one car staged with a due tread and nothing
--      else, both service bays clear. Before the patch: the tick seats it for tire_replacement with no set in a wall.
--      After: with its set only ordered, the tick does not send it, it waits and is not departure-clear; with its set
--      in NASH-SVC-01's wall it is booked NASH-SVC-01, and in NASH-SVC-02's wall NASH-SVC-02; the bay exit's wear reset
--      then marks the set fitted and leaves a worn set in that wall.
--
-- §4 CLASSIFICATION. forces_recert TRUE: the bay a due car is seated in follows its set, and a car with no set is not
--   seated. forces_dial_restart FALSE.
--
-- APPLIED 2026-12-04 at 22:19:16 UTC (4:19 PM CT), ledger 20261204221916, through apply_migration, on the first send,
--   after one dry run of the same statements that ended in a raised exception (so nothing was kept). The ledger's stored
--   statement is this file as it was committed with `migration-version: PENDING` (md5 9ba00633c5cc12da98ff18abb4d928ad).
--   V3 at the apply, on run 755d4db2 at sim 11:31:42: before the patch the tick seated the due car in NASH-SVC-02 with
--   its set only ordered; after, it sent nothing and the car was not departure-clear; with the set in NASH-SVC-01's wall
--   it booked NASH-SVC-01, and in NASH-SVC-02's wall NASH-SVC-02; each time the wear reset marked the set fitted and left
--   a worn set in that wall. The twin depot then held 10 sets: 1 in NASH-SVC-01's wall, 9 ordered.
--
-- ROLLBACK: for each function, EXECUTE the `definition` in ottoq_schema_snapshots WHERE label = '0862_pre'. DROP the two
--   triggers on vehicle_need_profile, the two views, the functions this file creates and the two tables. DELETE FROM
--   public.ottoq_cert_lineage WHERE name LIKE '0862_%'.

BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF public.ottoq_certification_in_flight(true) > 0 THEN RAISE EXCEPTION '0862 P0: a certification is in flight'; END IF;
  IF EXISTS (SELECT 1 FROM public.ottoq_sim_runs WHERE depot_id = '11111111-1111-1111-1111-111111111111' AND status = 'running') THEN
    RAISE EXCEPTION '0862 P0: a run is live at the twin depot; apply between runs';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid = to_regprocedure('public.ottoq_decide_tick(uuid)'))
     IS DISTINCT FROM '66a66fa24c6a1abc01d10fe7a5e6d99f' THEN
    RAISE EXCEPTION '0862 P1: public.ottoq_decide_tick is not the body this file was written against';
  END IF;
  IF (SELECT md5(p.prosrc) FROM pg_proc p
       WHERE p.oid = to_regprocedure('ottoq.ottoq_enact_space_assignment(uuid,uuid,uuid,text,text,timestamptz,timestamptz,uuid,text)'))
     IS DISTINCT FROM '4878a537bef59464f9fd56479b108dd0' THEN
    RAISE EXCEPTION '0862 P1: ottoq.ottoq_enact_space_assignment is not the body this file was written against';
  END IF;
  IF to_regclass('public.ottoq_wheel_sets') IS NOT NULL
     OR EXISTS (SELECT 1 FROM public.ottoq_cert_lineage WHERE name LIKE '0862_%') THEN
    RAISE EXCEPTION '0862 P2: already applied';
  END IF;
END $pre$;

INSERT INTO public.ottoq_schema_snapshots (label, object_kind, schema_name, object_name, definition, def_md5)
SELECT '0862_pre', 'function', split_part(f, '.', 1), f, pg_get_functiondef(to_regprocedure(f)), md5(pg_get_functiondef(to_regprocedure(f)))
  FROM unnest(ARRAY['public.ottoq_decide_tick(uuid)',
                    'ottoq.ottoq_enact_space_assignment(uuid,uuid,uuid,text,text,timestamptz,timestamptz,uuid,text)']) AS f;

-- §A the walls and the sets
CREATE TABLE public.ottoq_wheel_walls (
  stall_id        uuid PRIMARY KEY REFERENCES public.stalls(id),
  depot_id        uuid NOT NULL REFERENCES public.depots(id),
  new_set_cells   integer NOT NULL CHECK (new_set_cells > 0),
  worn_set_cells  integer NOT NULL CHECK (worn_set_cells > 0),
  note            text,
  created_at      timestamptz NOT NULL DEFAULT now()
);
COMMENT ON TABLE public.ottoq_wheel_walls IS
  '0862: the wheel walls of a service bay (OTTO-TIRE): how many sets of 4 wheels its upper tier (new) and floor tier '
  '(worn) hold. What is installed. A depot with no row here is not gated on wheel stock.';

CREATE TABLE public.ottoq_wheel_sets (
  set_id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  depot_id            uuid NOT NULL REFERENCES public.depots(id),
  vehicle_id          uuid NOT NULL REFERENCES public.vehicles(id),
  fleet_operator_id   uuid,
  drawn_for_run       uuid,
  kind                text NOT NULL CHECK (kind IN ('new', 'worn')),
  state               text NOT NULL CHECK (state IN ('ordered', 'on_site', 'in_wall', 'fitted', 'collected')),
  wall_stall_id       uuid REFERENCES public.stalls(id),
  tread_mm_at_order   numeric,
  ordered_at          timestamptz,
  on_site_at          timestamptz,
  loaded_at           timestamptz,
  fitted_at           timestamptz,
  fitted_in_stall_id  uuid REFERENCES public.stalls(id),
  collected_at        timestamptz,
  note                text,
  created_at          timestamptz NOT NULL DEFAULT now(),
  CHECK ((kind = 'new' AND state IN ('ordered', 'on_site', 'in_wall', 'fitted'))
      OR (kind = 'worn' AND state IN ('in_wall', 'collected'))),
  CHECK (state <> 'in_wall' OR wall_stall_id IS NOT NULL)
);
CREATE UNIQUE INDEX ottoq_wheel_sets_one_open_new_set_a_car
  ON public.ottoq_wheel_sets (vehicle_id) WHERE kind = 'new' AND state IN ('ordered', 'on_site', 'in_wall');
CREATE INDEX ottoq_wheel_sets_wall ON public.ottoq_wheel_sets (wall_stall_id) WHERE state = 'in_wall';
COMMENT ON TABLE public.ottoq_wheel_sets IS
  '0862: a set of 4 wheels for a named car and its owner. kind new: ordered, on_site, in_wall, fitted. kind worn (the '
  'wheels that came off): in_wall, collected. The depot''s state for the world a run draws (drawn_for_run, as '
  'vehicle_need_profile), replaced at the next draw. Its times are the run''s sim clock in the twin.';

ALTER TABLE public.ottoq_wheel_walls ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ottoq_wheel_sets  ENABLE ROW LEVEL SECURITY;
CREATE POLICY ottoq_wheel_walls_read ON public.ottoq_wheel_walls FOR SELECT TO authenticated USING (true);
CREATE POLICY ottoq_wheel_sets_read  ON public.ottoq_wheel_sets  FOR SELECT TO authenticated USING (true);
REVOKE ALL ON public.ottoq_wheel_walls, public.ottoq_wheel_sets FROM anon, authenticated;
GRANT SELECT ON public.ottoq_wheel_walls, public.ottoq_wheel_sets TO authenticated, service_role;

-- §B the rules
CREATE FUNCTION public.ottoq_wheel_set_order_line_mm() RETURNS numeric
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, public AS $f$
  -- 0862 ASSUMPTION: a set is ordered for a car when its tread is under 3.5 mm, 0.5 mm above the due line (3.0 mm).
  SELECT 3.5::numeric
$f$;

CREATE FUNCTION public.ottoq_wheel_set_waits(p_vehicle_id uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0862 (rule 9): the car's tire replacement is due, its depot has wheel walls, and no set of its own is in a wall.
  -- Such a car is not sent to a service bay; it waits for its set, and it is not departure-clear (0845).
  SELECT COALESCE((
    SELECT public.ottoq_tire_replacement_due(p.tire_tread_mm)
       AND EXISTS (SELECT 1 FROM public.ottoq_wheel_walls w WHERE w.depot_id = v.home_depot_id)
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_sets s
                        WHERE s.vehicle_id = p.vehicle_id AND s.kind = 'new' AND s.state = 'in_wall')
      FROM public.vehicle_need_profile p JOIN public.vehicles v ON v.id = p.vehicle_id
     WHERE p.vehicle_id = p_vehicle_id), false)
$f$;
COMMENT ON FUNCTION public.ottoq_wheel_set_waits(uuid) IS
  '0862: the car''s tire replacement is due and its own wheel set is not in a wall at its depot. Read by the decide '
  'tick''s two doors to the service bay. False for a depot with no wheel walls.';

CREATE FUNCTION public.ottoq_wheel_wall_admits(p_vehicle_id uuid, p_stall_id uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $f$
  -- 0862: false only for a bay whose wall does not hold the due car's set while another bay's wall does. An arm
  -- reaches only its own bay's walls.
  SELECT NOT EXISTS (
    SELECT 1 FROM public.ottoq_wheel_sets s JOIN public.vehicle_need_profile p ON p.vehicle_id = s.vehicle_id
     WHERE s.vehicle_id = p_vehicle_id AND s.kind = 'new' AND s.state = 'in_wall'
       AND s.wall_stall_id IS DISTINCT FROM p_stall_id
       AND public.ottoq_tire_replacement_due(p.tire_tread_mm))
$f$;
COMMENT ON FUNCTION public.ottoq_wheel_wall_admits(uuid, uuid) IS
  '0862: a service bay may take this car: its due wheel set is in this bay''s wall, or the car has no set in any '
  'wall. Read by ottoq.ottoq_enact_space_assignment.';

CREATE FUNCTION public.ottoq_wheel_wall_load(p_depot_id uuid, p_clock timestamptz) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: sets on site go into a wall with a free cell: the most worn car's first, into the wall with the most free
-- cells (then by stall code). The order does not depend on the order rows were written in.
DECLARE s record; v_stall uuid; n integer := 0;
BEGIN
  FOR s IN SELECT ws.set_id, ws.depot_id FROM public.ottoq_wheel_sets ws
            WHERE ws.kind = 'new' AND ws.state = 'on_site' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)
            ORDER BY ws.tread_mm_at_order NULLS LAST, ws.vehicle_id
  LOOP
    SELECT w.stall_id INTO v_stall
      FROM public.ottoq_wheel_walls w JOIN public.stalls st ON st.id = w.stall_id
      CROSS JOIN LATERAL (SELECT count(*)::int AS held FROM public.ottoq_wheel_sets x
                           WHERE x.wall_stall_id = w.stall_id AND x.kind = 'new' AND x.state = 'in_wall') c
     WHERE w.depot_id = s.depot_id AND c.held < w.new_set_cells
     ORDER BY (w.new_set_cells - c.held) DESC, st.stall_code LIMIT 1;
    CONTINUE WHEN v_stall IS NULL;
    UPDATE public.ottoq_wheel_sets SET state = 'in_wall', wall_stall_id = v_stall, loaded_at = COALESCE(p_clock, on_site_at, now())
     WHERE set_id = s.set_id;
    n := n + 1;
  END LOOP;
  RETURN n;
END $f$;

CREATE FUNCTION public.ottoq_wheel_set_fitted(p_vehicle_id uuid, p_clock timestamptz) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: a replacement was done on this car. Its set leaves the wall; its old wheels are a worn set in that bay's
-- floor tier. A replacement with no set in a wall leaves a row that says so.
DECLARE s public.ottoq_wheel_sets; v_depot uuid; v_owner uuid; v_run uuid; v_car_stall uuid; v_wall uuid; v_cells integer;
BEGIN
  SELECT v.home_depot_id, v.fleet_operator_id INTO v_depot, v_owner FROM public.vehicles v WHERE v.id = p_vehicle_id;
  IF NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_walls w WHERE w.depot_id = v_depot) THEN RETURN; END IF;
  SELECT p.drawn_for_run INTO v_run FROM public.vehicle_need_profile p WHERE p.vehicle_id = p_vehicle_id;
  SELECT v.current_stall_id INTO v_car_stall
    FROM public.vehicles v JOIN public.ottoq_wheel_walls w ON w.stall_id = v.current_stall_id WHERE v.id = p_vehicle_id;
  SELECT * INTO s FROM public.ottoq_wheel_sets x
   WHERE x.vehicle_id = p_vehicle_id AND x.kind = 'new' AND x.state = 'in_wall' FOR UPDATE;
  IF FOUND THEN
    UPDATE public.ottoq_wheel_sets SET state = 'fitted', fitted_at = p_clock, fitted_in_stall_id = v_car_stall
     WHERE set_id = s.set_id;
    v_wall := s.wall_stall_id;
  ELSE
    INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state,
                                         fitted_at, fitted_in_stall_id, note)
    VALUES (v_depot, p_vehicle_id, v_owner, v_run, 'new', 'fitted', p_clock, v_car_stall,
            'a replacement was credited with no set of this car in a wall');
    v_wall := v_car_stall;
  END IF;
  IF v_wall IS NOT NULL THEN
    SELECT w.worn_set_cells INTO v_cells FROM public.ottoq_wheel_walls w WHERE w.stall_id = v_wall;
    -- the floor tier is not a gate: a full tier's oldest worn set is recorded as collected before this job
    UPDATE public.ottoq_wheel_sets o SET state = 'collected', collected_at = p_clock,
           note = 'collected to free the floor tier before a job; who collects and when is not modeled'
     WHERE o.set_id IN (SELECT x.set_id FROM public.ottoq_wheel_sets x
                         WHERE x.wall_stall_id = v_wall AND x.kind = 'worn' AND x.state = 'in_wall'
                         ORDER BY x.loaded_at, x.set_id
                         LIMIT GREATEST(0, (SELECT count(*) FROM public.ottoq_wheel_sets y
                                             WHERE y.wall_stall_id = v_wall AND y.kind = 'worn' AND y.state = 'in_wall')
                                            - COALESCE(v_cells, 1) + 1));
    INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state,
                                         wall_stall_id, loaded_at, note)
    VALUES (v_depot, p_vehicle_id, v_owner, v_run, 'worn', 'in_wall', v_wall, p_clock, 'the wheels that came off');
  END IF;
  PERFORM public.ottoq_wheel_wall_load(v_depot, p_clock);
END $f$;

CREATE FUNCTION public.ottoq_wheel_sets_follow_profile() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: the car's wheel set follows its tread. Never fails the write it follows.
DECLARE v_depot uuid; v_owner uuid; v_redraw boolean; v_due boolean; v_clock timestamptz;
BEGIN
  v_redraw := TG_OP = 'INSERT' OR NEW.drawn_for_run IS DISTINCT FROM OLD.drawn_for_run;
  IF NOT v_redraw AND NEW.tire_tread_mm IS NOT DISTINCT FROM OLD.tire_tread_mm THEN RETURN NULL; END IF;
  SELECT v.home_depot_id, v.fleet_operator_id INTO v_depot, v_owner FROM public.vehicles v WHERE v.id = NEW.vehicle_id;
  IF v_depot IS NULL OR NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_walls w WHERE w.depot_id = v_depot) THEN RETURN NULL; END IF;
  v_due := COALESCE(public.ottoq_tire_replacement_due(NEW.tire_tread_mm), false);
  IF v_redraw THEN
    -- a new world: the sets of the last one are gone with it
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id = NEW.vehicle_id;
    v_clock := COALESCE(NEW.drawn_at_sim_clock, now());
  ELSE
    IF COALESCE(public.ottoq_tire_replacement_due(OLD.tire_tread_mm), false) AND NOT v_due THEN
      PERFORM public.ottoq_wheel_set_fitted(NEW.vehicle_id, COALESCE(NEW.last_tire_rotation_at, now()));
      RETURN NULL;
    END IF;
    v_clock := COALESCE((SELECT COALESCE(r.sim_clock_current, r.sim_clock_start) FROM public.ottoq_sim_runs r
                          WHERE r.sim_run_id = NEW.drawn_for_run), now());
  END IF;
  IF NEW.tire_tread_mm IS NOT NULL AND NEW.tire_tread_mm < public.ottoq_wheel_set_order_line_mm()
     AND NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_sets s WHERE s.vehicle_id = NEW.vehicle_id AND s.kind = 'new'
                        AND s.state IN ('ordered', 'on_site', 'in_wall')) THEN
    -- a car that starts a world due has its set on site (ordered from its wear before it was due); a reading inside
    -- a world orders one
    INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state,
                                         tread_mm_at_order, ordered_at, on_site_at)
    VALUES (v_depot, NEW.vehicle_id, v_owner, NEW.drawn_for_run, 'new',
            CASE WHEN v_redraw AND v_due THEN 'on_site' ELSE 'ordered' END,
            NEW.tire_tread_mm, v_clock, CASE WHEN v_redraw AND v_due THEN v_clock END);
  END IF;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '0862 wheel set for vehicle %: % %', NEW.vehicle_id, SQLSTATE, SQLERRM;
  RETURN NULL;
END $f$;

CREATE FUNCTION public.ottoq_wheel_sets_load_after_profiles() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
BEGIN
  IF EXISTS (SELECT 1 FROM public.ottoq_wheel_sets s WHERE s.kind = 'new' AND s.state = 'on_site') THEN
    PERFORM public.ottoq_wheel_wall_load(NULL, NULL);
  END IF;
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '0862 wheel wall load: % %', SQLSTATE, SQLERRM;
  RETURN NULL;
END $f$;

CREATE TRIGGER ottoq_wheel_sets_follow_profile AFTER INSERT OR UPDATE ON public.vehicle_need_profile
  FOR EACH ROW EXECUTE FUNCTION public.ottoq_wheel_sets_follow_profile();
CREATE TRIGGER ottoq_wheel_sets_load_after_profiles AFTER INSERT OR UPDATE ON public.vehicle_need_profile
  FOR EACH STATEMENT EXECUTE FUNCTION public.ottoq_wheel_sets_load_after_profiles();

-- §C a person's doors, and the research wing's injector
CREATE FUNCTION public.ottoq_wheel_set_received(p_set_id uuid, p_clock timestamptz, p_actor text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: an ordered set has arrived at the depot. It goes into a wall if a cell is free.
DECLARE s public.ottoq_wheel_sets;
BEGIN
  IF COALESCE(btrim(p_actor), '') = '' THEN RAISE EXCEPTION 'ottoq_wheel_set_received: name who received it'; END IF;
  UPDATE public.ottoq_wheel_sets SET state = 'on_site', on_site_at = COALESCE(p_clock, now()),
         note = concat_ws('; ', note, 'received by ' || p_actor)
   WHERE set_id = p_set_id AND kind = 'new' AND state = 'ordered' RETURNING * INTO s;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'reason', 'no ordered set with this id'); END IF;
  PERFORM public.ottoq_wheel_wall_load(s.depot_id, COALESCE(p_clock, now()));
  SELECT * INTO s FROM public.ottoq_wheel_sets WHERE set_id = p_set_id;
  RETURN jsonb_build_object('ok', true, 'state', s.state, 'wall_stall_id', s.wall_stall_id);
END $f$;

CREATE FUNCTION public.ottoq_wheel_sets_collect_worn(p_stall_id uuid, p_clock timestamptz, p_actor text) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: a person took the worn sets out of this bay's floor tier.
DECLARE n integer;
BEGIN
  IF COALESCE(btrim(p_actor), '') = '' THEN RAISE EXCEPTION 'ottoq_wheel_sets_collect_worn: name who collected them'; END IF;
  UPDATE public.ottoq_wheel_sets SET state = 'collected', collected_at = COALESCE(p_clock, now()),
         note = concat_ws('; ', note, 'collected by ' || p_actor)
   WHERE wall_stall_id = p_stall_id AND kind = 'worn' AND state = 'in_wall';
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $f$;

CREATE FUNCTION public.ottoq_twin_wheel_set_not_delivered(p_vehicle_id uuid, p_reason text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
-- 0862: the research wing's injector (rule 10), sim depots only: this car's set has not arrived. The set goes back to
-- 'ordered', so OTTO-Q holds the car until public.ottoq_wheel_set_received.
DECLARE s public.ottoq_wheel_sets;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.vehicles v JOIN public.depots d ON d.id = v.home_depot_id
                  WHERE v.id = p_vehicle_id AND d.feed_mode = 'sim') THEN
    RAISE EXCEPTION 'ottoq_twin_wheel_set_not_delivered: only at a sim depot';
  END IF;
  UPDATE public.ottoq_wheel_sets SET state = 'ordered', wall_stall_id = NULL, on_site_at = NULL, loaded_at = NULL,
         note = concat_ws('; ', note, 'twin: not delivered (' || COALESCE(p_reason, 'no reason given') || ')')
   WHERE vehicle_id = p_vehicle_id AND kind = 'new' AND state IN ('on_site', 'in_wall') RETURNING * INTO s;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'reason', 'this car has no set on site'); END IF;
  RETURN jsonb_build_object('ok', true, 'set_id', s.set_id);
END $f$;

REVOKE ALL ON FUNCTION public.ottoq_wheel_wall_load(uuid, timestamptz), public.ottoq_wheel_set_fitted(uuid, timestamptz),
  public.ottoq_wheel_set_received(uuid, timestamptz, text), public.ottoq_wheel_sets_collect_worn(uuid, timestamptz, text),
  public.ottoq_twin_wheel_set_not_delivered(uuid, text), public.ottoq_wheel_sets_follow_profile(),
  public.ottoq_wheel_sets_load_after_profiles() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_wall_load(uuid, timestamptz), public.ottoq_wheel_set_fitted(uuid, timestamptz),
  public.ottoq_wheel_set_received(uuid, timestamptz, text), public.ottoq_wheel_sets_collect_worn(uuid, timestamptz, text),
  public.ottoq_twin_wheel_set_not_delivered(uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.ottoq_wheel_set_waits(uuid), public.ottoq_wheel_wall_admits(uuid, uuid),
  public.ottoq_wheel_set_order_line_mm() TO authenticated, service_role;

-- §D the reads
CREATE VIEW public.ottoq_wheel_wall_board WITH (security_invoker = true) AS
SELECT w.depot_id, w.stall_id, st.stall_code, w.new_set_cells, w.worn_set_cells,
       (SELECT count(*)::int FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.kind = 'new' AND s.state = 'in_wall') AS new_sets,
       (SELECT count(*)::int FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.kind = 'worn' AND s.state = 'in_wall') AS worn_sets,
       COALESCE((SELECT jsonb_agg(jsonb_build_object('set_id', s.set_id, 'kind', s.kind, 'vehicle_id', s.vehicle_id,
                                    'fleet_operator_id', s.fleet_operator_id, 'loaded_at', s.loaded_at)
                                  ORDER BY s.kind, s.loaded_at, s.vehicle_id)
                   FROM public.ottoq_wheel_sets s WHERE s.wall_stall_id = w.stall_id AND s.state = 'in_wall'), '[]'::jsonb) AS sets
  FROM public.ottoq_wheel_walls w JOIN public.stalls st ON st.id = w.stall_id;
COMMENT ON VIEW public.ottoq_wheel_wall_board IS '0862: each wheel wall, its cells and the sets in it, each with its car and owner.';

CREATE VIEW public.ottoq_wheel_sets_waiting WITH (security_invoker = true) AS
SELECT v.home_depot_id AS depot_id, p.vehicle_id, v.fleet_operator_id, p.tire_tread_mm, s.set_id, s.state AS set_state,
       s.ordered_at,
       CASE WHEN s.set_id IS NULL THEN 'No wheel set is on order for this car.'
            WHEN s.state = 'ordered' THEN 'This car''s wheel set is ordered and has not arrived.'
            ELSE 'This car''s wheel set is on site and waits for a free cell in a wheel wall.' END AS why
  FROM public.vehicle_need_profile p
  JOIN public.vehicles v ON v.id = p.vehicle_id
  LEFT JOIN public.ottoq_wheel_sets s ON s.vehicle_id = p.vehicle_id AND s.kind = 'new' AND s.state IN ('ordered', 'on_site')
 WHERE public.ottoq_wheel_set_waits(p.vehicle_id);
COMMENT ON VIEW public.ottoq_wheel_sets_waiting IS
  '0862: each car whose tire replacement is due and whose wheel set is not in a wall, and why. OTTO-Q holds such a car.';
GRANT SELECT ON public.ottoq_wheel_wall_board, public.ottoq_wheel_sets_waiting TO authenticated, service_role;

-- §E the twin depot's walls, and the sets of the world its cars are in now
INSERT INTO public.ottoq_wheel_walls (stall_id, depot_id, new_set_cells, worn_set_cells, note)
SELECT s.id, s.depot_id, 3, 3,
       'OTTO-TIRE, 2 walls of 7 columns by 2 tiers: 12 new wheels in the upper tier (one column a side is the waiting '
       || 'cell of a rotation), and the floor tier for the wheels that come off. ottoyarddepot-sim robot-facts.json, 2026-12-04.'
  FROM public.stalls s
 WHERE s.depot_id = '11111111-1111-1111-1111-111111111111' AND s.stall_type::text = 'service_bay';

INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, fleet_operator_id, drawn_for_run, kind, state,
                                     tread_mm_at_order, ordered_at, on_site_at)
SELECT v.home_depot_id, p.vehicle_id, v.fleet_operator_id, p.drawn_for_run, 'new',
       CASE WHEN public.ottoq_tire_replacement_due(p.tire_tread_mm) THEN 'on_site' ELSE 'ordered' END,
       p.tire_tread_mm, COALESCE(p.drawn_at_sim_clock, now()),
       CASE WHEN public.ottoq_tire_replacement_due(p.tire_tread_mm) THEN COALESCE(p.drawn_at_sim_clock, now()) END
  FROM public.vehicle_need_profile p JOIN public.vehicles v ON v.id = p.vehicle_id
 WHERE v.home_depot_id = '11111111-1111-1111-1111-111111111111'
   AND p.tire_tread_mm < public.ottoq_wheel_set_order_line_mm();
SELECT public.ottoq_wheel_wall_load('11111111-1111-1111-1111-111111111111', NULL);

-- §F the two patched functions
CREATE TEMP TABLE _0862_patch (seq int, fn text, c_old text, c_new text) ON COMMIT DROP;
INSERT INTO _0862_patch VALUES
(1, 'public.ottoq_decide_tick(uuid)',
$o$WHERE p.lane IN ('wash_bay','detail','service_bay')$o$,
$n$WHERE p.lane IN ('wash_bay','detail','service_bay')
             -- 0862 (rule 9): a car whose tire replacement is due and whose wheel set is not in a wall is not sent to a
             -- service bay. It goes once, when its set is there, and all its service-bay work is done in that seat.
             AND NOT (p.lane = 'service_bay' AND public.ottoq_wheel_set_waits(k.vehicle_id))$n$),
(2, 'public.ottoq_decide_tick(uuid)',
$o$AND NOT (public.ottoq_tire_job_owed(v.id, v_clock)$o$,
$n$AND NOT public.ottoq_wheel_set_waits(v.id)   -- 0862: nor a car that waits for its wheel set (see (4b))
       AND NOT (public.ottoq_tire_job_owed(v.id, v_clock)$n$),
(3, 'ottoq.ottoq_enact_space_assignment(uuid,uuid,uuid,text,text,timestamptz,timestamptz,uuid,text)',
$o$AND s.status NOT IN ('maintenance','closed')$o$,
$n$AND s.status NOT IN ('maintenance','closed')
       -- 0862: a service bay is taken for a due tire replacement only if its wheel wall holds the car's set
       AND (p_stall_type <> 'service_bay' OR public.ottoq_wheel_wall_admits(p_vehicle_id, s.id))$n$),
(4, 'ottoq.ottoq_enact_space_assignment(uuid,uuid,uuid,text,text,timestamptz,timestamptz,uuid,text)',
$o$p_sim_run_id, p_depot_id, p_clock, v_until, p_stall_type, NULL, 10, v_zones) f$o$,
$n$p_sim_run_id, p_depot_id, p_clock, v_until, p_stall_type, NULL, 10, v_zones) f
       -- 0862: as above, for the bay this function chooses
       WHERE p_stall_type <> 'service_bay' OR public.ottoq_wheel_wall_admits(p_vehicle_id, f.stall_id)$n$);

-- V3: the probe. It raises to roll its writes back; the answer comes back as the exception's detail.
CREATE FUNCTION pg_temp._0862_probe(p_mode text) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE
  c_depot CONSTANT uuid := '11111111-1111-1111-1111-111111111111';
  v_run uuid; v_clock timestamptz; v_a uuid; v_r jsonb := '{}'::jsonb; v_detail text; v_wall uuid;
BEGIN
  SELECT r.sim_run_id, COALESCE(r.sim_clock_current, r.sim_clock_start) INTO v_run, v_clock
    FROM public.ottoq_sim_runs r WHERE r.depot_id = c_depot AND r.status IN ('completed', 'stopped')
   ORDER BY r.started_at DESC LIMIT 1;
  SELECT v.id INTO v_a FROM public.vehicles v
   WHERE v.home_depot_id = c_depot AND v.category = 'autonomous' AND v.is_active ORDER BY v.id LIMIT 1;
  IF v_run IS NULL OR v_a IS NULL THEN RAISE EXCEPTION '0862 V3: no run or car to probe with'; END IF;
  BEGIN
    -- the car: a due tread and nothing else owed, charged, no visit, no booking; both service bays clear
    UPDATE public.vehicle_need_profile
       SET tire_tread_mm = 6.0, last_tire_rotation_at = v_clock - interval '10 days',
           km_at_last_pm = odometer_km, brake_wear_pct = 10, last_calibration_at = v_clock, sensor_health_pct = 99,
           worst_fault_severity = 99, open_fault_codes = '{}'::text[], exterior_soil_level = 0, cabin_condition = 'clean',
           last_wash_at = v_clock, last_deep_clean_at = v_clock, software_version = sw_target_version,
           item_retrieval_pending = false
     WHERE vehicle_id = v_a;
    DELETE FROM public.ottoq_wheel_sets WHERE vehicle_id = v_a;
    UPDATE public.vehicle_need_profile SET tire_tread_mm = 2.6 WHERE vehicle_id = v_a;   -- a reading: orders a set
    UPDATE public.ottoq_vehicle_wear SET km_at_last_pm = drive_km_total, hours_at_last_calibration = drive_hours_total
     WHERE vehicle_id = v_a AND sim_run_id = v_run;
    UPDATE public.ottoq_visit_needs SET status = 'complete' WHERE vehicle_id = v_a AND status IN ('open', 'in_progress');
    UPDATE public.ottoq_stall_bookings SET state = 'released'
     WHERE vehicle_id = v_a AND sim_run_id = v_run AND state IN ('held', 'active', 'interrupted');
    UPDATE public.stalls SET current_vehicle_id = NULL, reserved_by = NULL, status = 'available'
     WHERE depot_id = c_depot AND stall_type::text = 'service_bay';
    UPDATE public.ottoq_stall_bookings b SET state = 'released'
      FROM public.stalls s WHERE s.id = b.stall_id AND s.depot_id = c_depot AND s.stall_type::text = 'service_bay'
       AND b.state IN ('held', 'active') AND b.during && tstzrange(v_clock - interval '2 hours', v_clock + interval '4 hours');
    UPDATE public.vehicles
       SET current_soc = 100, current_state = 'staged_awaiting_service', last_state_change = v_clock - interval '5 minutes',
           config = (COALESCE(config, '{}'::jsonb) - 'exception' - 'deploy_gate' - 'departure_hold' - 'flagged_issue'
                     - 'flagged_issue_type' - 'bay_need' - 'service_ends_at') || '{"svc_step": "need_service"}'::jsonb
     WHERE id = v_a;
    v_r := jsonb_build_object('set_after_reading', (SELECT s.state FROM public.ottoq_wheel_sets s
                                                     WHERE s.vehicle_id = v_a AND s.kind = 'new'));
    IF p_mode IN ('NASH-SVC-01', 'NASH-SVC-02') THEN
      SELECT s.id INTO v_wall FROM public.stalls s WHERE s.depot_id = c_depot AND s.stall_code = p_mode;
      -- make room in that wall, then the set arrives and is put in it
      UPDATE public.ottoq_wheel_sets SET state = 'ordered', wall_stall_id = NULL
       WHERE kind = 'new' AND state = 'in_wall' AND vehicle_id <> v_a;
      UPDATE public.ottoq_wheel_sets SET state = 'in_wall', wall_stall_id = v_wall, on_site_at = v_clock, loaded_at = v_clock
       WHERE vehicle_id = v_a AND kind = 'new';
    END IF;
    v_r := v_r || jsonb_build_object(
      'waits', public.ottoq_wheel_set_waits(v_a),
      'waiting_view', (SELECT count(*) FROM public.ottoq_wheel_sets_waiting w WHERE w.vehicle_id = v_a),
      'tick', (SELECT to_jsonb(t) FROM public.ottoq_decide_tick(v_run) t));
    v_r := v_r || jsonb_build_object(
      'sent', (SELECT COALESCE(jsonb_agg(c.payload ->> 'need'), '[]'::jsonb) FROM public.ottoq_vehicle_commands c
                WHERE c.vehicle_id = v_a AND c.sim_run_id = v_run AND c.issued_at = v_clock AND c.payload ? 'stall_id'),
      'booked', (SELECT s.stall_code FROM public.ottoq_stall_bookings b JOIN public.stalls s ON s.id = b.stall_id
                  WHERE b.vehicle_id = v_a AND b.sim_run_id = v_run AND s.stall_type::text = 'service_bay'
                    AND lower(b.during) = v_clock AND b.state IN ('held', 'active')
                  ORDER BY b.booked_at DESC NULLS LAST LIMIT 1),
      'state', (SELECT current_state::text FROM public.vehicles WHERE id = v_a),
      'clear', public.ottoq_departure_clear(v_a, v_run, v_clock, true));
    IF p_mode IN ('NASH-SVC-01', 'NASH-SVC-02') THEN
      -- the bay exit's wear reset: the set is fitted, the old wheels are in that wall
      UPDATE public.vehicles SET current_stall_id = v_wall WHERE id = v_a;
      PERFORM public.ottoq_wear_mark_serviced(v_a, v_run, 'tire_replacement', v_clock + interval '12 minutes');
      v_r := v_r || jsonb_build_object(
        'fitted', (SELECT jsonb_build_object('state', s.state, 'from_wall', w.stall_code, 'in_bay', f.stall_code)
                     FROM public.ottoq_wheel_sets s LEFT JOIN public.stalls w ON w.id = s.wall_stall_id
                     LEFT JOIN public.stalls f ON f.id = s.fitted_in_stall_id
                    WHERE s.vehicle_id = v_a AND s.kind = 'new'),
        'worn', (SELECT jsonb_build_object('state', s.state, 'wall', w.stall_code)
                   FROM public.ottoq_wheel_sets s JOIN public.stalls w ON w.id = s.wall_stall_id
                  WHERE s.vehicle_id = v_a AND s.kind = 'worn'),
        'waits_after', public.ottoq_wheel_set_waits(v_a),
        'tread_after', (SELECT tire_tread_mm FROM public.vehicle_need_profile WHERE vehicle_id = v_a));
    END IF;
    RAISE EXCEPTION USING ERRCODE = 'OQ862', MESSAGE = '0862 V3 probe', DETAIL = v_r::text;
  EXCEPTION WHEN SQLSTATE 'OQ862' THEN
    GET STACKED DIAGNOSTICS v_detail = PG_EXCEPTION_DETAIL;
    RETURN v_detail::jsonb;
  END;
END $f$;

CREATE TEMP TABLE _0862_out (phase text, r jsonb) ON COMMIT DROP;

DO $v3a$
DECLARE v_r jsonb := pg_temp._0862_probe('ordered');
BEGIN
  INSERT INTO _0862_out VALUES ('before', v_r);
  IF COALESCE((v_r #>> '{tick,errored}')::int, -1) <> 0 OR (v_r -> 'sent') IS DISTINCT FROM '["tire_replacement"]'::jsonb
     OR (v_r ->> 'set_after_reading') IS DISTINCT FROM 'ordered' THEN
    RAISE EXCEPTION '0862 V3a: before the patch the tick did not seat the due car with its set only ordered: %', v_r;
  END IF;
END $v3a$;

DO $patch$
DECLARE p record; v_def text; v_old text; n int; f text;
BEGIN
  FOR p IN SELECT * FROM _0862_patch ORDER BY seq LOOP
    v_old := pg_get_functiondef(to_regprocedure(p.fn));
    n := (length(v_old) - length(replace(v_old, p.c_old, ''))) / length(p.c_old);
    IF n <> 1 THEN RAISE EXCEPTION '0862 V1: anchor % in % matches % times, not 1', p.seq, p.fn, n; END IF;
    v_def := replace(v_old, p.c_old, p.c_new);
    EXECUTE v_def;
    IF pg_get_functiondef(to_regprocedure(p.fn)) IS DISTINCT FROM v_def THEN
      RAISE EXCEPTION '0862 V1: % is not stored as patched', p.fn;
    END IF;
  END LOOP;
  -- each function with its patches reversed, last first, is its snapshot
  FOR f IN SELECT DISTINCT fn FROM _0862_patch LOOP
    v_def := pg_get_functiondef(to_regprocedure(f));
    FOR p IN SELECT * FROM _0862_patch WHERE fn = f ORDER BY seq DESC LOOP
      v_def := replace(v_def, p.c_new, p.c_old);
    END LOOP;
    IF md5(v_def) IS DISTINCT FROM (SELECT def_md5 FROM public.ottoq_schema_snapshots
                                     WHERE label = '0862_pre' AND object_name = f ORDER BY snapshot_id DESC LIMIT 1) THEN
      RAISE EXCEPTION '0862 V1: % with its patches reversed is not its snapshot', f;
    END IF;
  END LOOP;
END $patch$;

DO $v2$
DECLARE v_bad int;
BEGIN
  IF (SELECT count(*) FROM public.ottoq_wheel_walls WHERE depot_id = '11111111-1111-1111-1111-111111111111') <> 2 THEN
    RAISE EXCEPTION '0862 V2: the twin depot does not have 2 wheel walls';
  END IF;
  SELECT count(*) INTO v_bad FROM public.ottoq_wheel_wall_board b WHERE b.new_sets > b.new_set_cells OR b.worn_sets > b.worn_set_cells;
  IF v_bad > 0 THEN RAISE EXCEPTION '0862 V2: a wall holds more sets than it has cells'; END IF;
  SELECT count(*) INTO v_bad FROM public.ottoq_wheel_sets_waiting w WHERE w.depot_id = '11111111-1111-1111-1111-111111111111';
  IF v_bad > 0 THEN RAISE EXCEPTION '0862 V2: % due car(s) at the twin depot have no set in a wall after the load', v_bad; END IF;
END $v2$;

DO $v3b$
DECLARE v_r jsonb; m text;
BEGIN
  v_r := pg_temp._0862_probe('ordered');
  INSERT INTO _0862_out VALUES ('after ordered', v_r);
  IF COALESCE((v_r #>> '{tick,errored}')::int, -1) <> 0 OR (v_r -> 'sent') IS DISTINCT FROM '[]'::jsonb
     OR (v_r ->> 'booked') IS NOT NULL OR (v_r ->> 'waits') IS DISTINCT FROM 'true'
     OR (v_r ->> 'waiting_view') IS DISTINCT FROM '1' OR (v_r ->> 'clear') IS DISTINCT FROM 'false'
     OR (v_r ->> 'state') IS DISTINCT FROM 'staged_awaiting_service' THEN
    RAISE EXCEPTION '0862 V3b: a due car whose set is only ordered was not held as it should be: %', v_r;
  END IF;
  FOREACH m IN ARRAY ARRAY['NASH-SVC-01', 'NASH-SVC-02'] LOOP
    v_r := pg_temp._0862_probe(m);
    INSERT INTO _0862_out VALUES ('after ' || m, v_r);
    IF COALESCE((v_r #>> '{tick,errored}')::int, -1) <> 0 OR (v_r -> 'sent') IS DISTINCT FROM '["tire_replacement"]'::jsonb
       OR (v_r ->> 'booked') IS DISTINCT FROM m OR (v_r ->> 'waits') IS DISTINCT FROM 'false'
       OR (v_r #>> '{fitted,state}') IS DISTINCT FROM 'fitted' OR (v_r #>> '{fitted,from_wall}') IS DISTINCT FROM m
       OR (v_r #>> '{fitted,in_bay}') IS DISTINCT FROM m OR (v_r #>> '{worn,wall}') IS DISTINCT FROM m
       OR (v_r ->> 'waits_after') IS DISTINCT FROM 'false' OR (v_r ->> 'tread_after')::numeric <> 8.0 THEN
      RAISE EXCEPTION '0862 V3b: with its set in the wall of % the car was not seated there and fitted: %', m, v_r;
    END IF;
  END LOOP;
END $v3b$;

INSERT INTO public.ottoq_cert_lineage (name, forces_recert, forces_dial_restart, note, classified_at)
VALUES ('0862_otto_q_reads_the_wheel_walls_stock_before_it_seats_a_tire_replacement', true, false,
        'Wheel walls and wheel sets (ottoq_wheel_walls, ottoq_wheel_sets). A car whose tire replacement is due is sent '
        || 'to a service bay only when its own set is in a wall, and to the bay whose wall holds it; otherwise it waits '
        || 'and is not departure-clear. The decide tick''s two doors and ottoq_enact_space_assignment read it. '
        || 'Pre-image 0862_pre.', now());
COMMIT;

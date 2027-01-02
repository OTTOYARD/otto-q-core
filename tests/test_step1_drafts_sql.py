"""db/migrations/0871-0898, EXECUTED in order on the live texts of the functions they change.

WHY THIS EXISTS. The 28 files carry the rules that the capacity lab played (lab/research/p4_max_throughput) and the rules of
2026-12-30 and 2026-12-31 (CLAUDE.md, rule 9: no car works or leaves with an open fault, a scheduled wash waits, a car known to be
dirty comes home, a car comes home for a charge between 15 and 20% battery) into the engine, each behind a switch that is off. They change 40 live functions, some of them in several files, so an edit in
one file can break the file after it, and a switch that is not off would change the live twin at the apply. Their own self-tests
need a played run and run at the apply. What can be checked without one is checked here, on a scratch PostgreSQL with
tests/fixtures/step1_live_engine.sql (stand-in tables with the real columns, and the live bodies, whose md5 the files check):
  - the files apply in order, and a second apply of each is refused by its own check;
  - every switch is 0 and every number has the default that the code names, no agent may write one, and no file leaves a row in
    ottoq_policy_params (even a 0 there changes every run's configuration hash);
  - the snapshots of the files, put back from the last to the first, give the live bodies back; each file's ROLLBACK paragraph says which
    files must be undone before it, and the paragraphs, carried out from the last file to the first, leave nothing behind. After that all 28 go in again;
  - a new table has row security, gives an anonymous caller nothing and is registered with the runs it belongs to; no new function can
    be called by an anonymous caller;
  - the small new functions do what their headers say: which codes are faults and which need a service bay, how long the work in a bay
    takes, how many cars the yard has too many and how many more fit, when only a signature is missing, how long a charge takes between
    two levels;
  - what two independent readers found on 2026-12-31 stays mended: a camera's walkaround closes no code that asks for a technician, the
    retired way to decide a call home is refused while old runs keep their row, the service step never looks at fewer than 40 cars;
  - 0895, the proposal of the same day: with its switch and that of 0872 on, a car with an open battery or power fault, from the road or from before the run, or
    with a code that nobody has sorted, carries a mark that the engine's test for a broken-down car knows. The mark goes in the step that ends the repair, whatever
    the switches say. The draft rule HW.007 reads the faults and not the mark, and refuses such a car a charging post and nothing else;
  - 0896, Chase's rule of 2026-12-30 in the register: the draft rule HW.008 refuses to send out a car with an open fault, lets a plain message pass, says
    nothing while the switch of 0872 is off, and reads that switch from the depot's own row when no run is live;
  - 0897, Chase's return percentage of 2026-12-31: which battery calls a car home (its owner's exactly, else the standing rule, and never under the car's own reserve),
    which percentages an owner may not name, that nothing answers while it is off, and how many chargers stand open for one more car;
  - the two copies of the rule that calls a car home, the engine's (SQL) and the kernel's (recall/recall_decision.py), give the same answer on the same few thousand
    cases, with the rules of 2026-12-30 and 31 off and on;
  - 0898, the start of a simulated day: at 0 today's (every battery full, 30 cars in 100 already driving home), at 1 a fleet that has been at work: batteries from full down
    to the level of the call home, no car driving home, and each car's trip and last message in agreement with its battery.
It SKIPS where no scratch PostgreSQL is reachable.
"""
import glob
import json
import math
import os
import random
import re
import subprocess
import sys
import uuid

import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_agent_charge_order_sql as base  # noqa: E402  (the connection and the Db helper, shared on purpose)

ROOT = base.ROOT
sys.path.insert(0, os.path.join(ROOT, "recall"))
from recall_decision import STANDING_RULES, AssetState, NaiveThresholdRecall, SiteForecast, WorkSideSignals  # noqa: E402

STUB = os.path.join(ROOT, "tests", "fixtures", "step1_live_engine.sql")
FILES = [f for f in sorted(glob.glob(os.path.join(ROOT, "db", "migrations", "08[789][0-9]_*.sql"))) if 871 <= int(os.path.basename(f)[:4]) <= 898]
SWITCHES = """waits_timed_from_the_gate no_car_works_with_an_open_fault collision_gets_its_repair scheduled_wash_waits_for_a_visit twin_no_random_urgency
 dispatch_counts_only_cars_out service_bay_stay_by_work rider_flag_own_work arch_sensor_clean_is_certain parking_matches_the_yard lost_message_is_no_call
 yard_holds_only_its_places sensor_clean_every_visit recall_sensor_due_at_once wash_by_car_clock triage_no_calibration_by_draw upkeep_by_timetable
 work_goes_on_before_the_sign_off service_bay_before_charge wheel_racks_hold_present_cars charge_line_first_come repair_before_charge boot_working_fleet""".split()
NUMBERS = {"camera_flag_daily_pct": 0, "service_bay_changeover_min": 3, "yard_swap_stalls": 6, "call_plan_soc_pct": 8.5, "call_plan_floor_pct": 5, "call_plan_delay_min": 90, "call_plan_early_min": 15,
           "call_plan_change_before_min": 2, "call_plan_change_after_min": 3, "call_plan_burn_kw": 6.5, "call_plan_speed_kmh": 16.8, "call_plan_standby_kw": 0.5, "call_plan_ahead_h": 0,
           "call_plan_ahead_spare_posts": 3, "call_plan_ahead_slack_min": 60, "call_plan_ahead_max_pct": 20, "call_plan_sensor_from": 0, "wash_by_car_clock_ratio": 0.83, "wash_by_car_clock_line_max": 9,
           "service_step_batch": 40, "wheel_set_roll_min": 10, "return_latest_pct": 0, "return_earliest_pct": 0}
DEPOT, RUN, CAR, CAR2, OLD_RUN = (str(uuid.uuid5(uuid.NAMESPACE_DNS, f"0871-{n}")) for n in ("depot", "run", "car", "car 2", "old run"))
BODIES = """SELECT p.oid::regprocedure::text AS k, md5(p.prosrc) AS m FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')"""
# all that a file can leave behind: functions with their rights, tables with their columns, constraints, triggers, and the rows of the four tables that describe the engine
WHOLE = """SELECT jsonb_object_agg(k, m) FROM (
  SELECT 'function ' || p.oid::regprocedure::text AS k, md5(pg_get_functiondef(p.oid)) || COALESCE(p.proacl::text, '') AS m FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')
  UNION ALL SELECT 'column ' || c.oid::regclass::text || '.' || a.attname, format_type(a.atttypid, a.atttypmod) || a.attnotnull FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace JOIN pg_attribute a ON a.attrelid = c.oid
             WHERE n.nspname IN ('public', 'ottoq', 'twin') AND c.relkind IN ('r', 'v') AND a.attnum > 0 AND NOT a.attisdropped
  UNION ALL SELECT 'constraint ' || x.conrelid::regclass::text || '.' || x.conname, pg_get_constraintdef(x.oid) FROM pg_constraint x JOIN pg_namespace n ON n.oid = x.connamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')
  UNION ALL SELECT 'trigger ' || g.tgrelid::regclass::text || '.' || g.tgname, pg_get_triggerdef(g.oid) FROM pg_trigger g WHERE NOT g.tgisinternal
  UNION ALL SELECT 'dial ' || c.param_key, to_jsonb(c)::text FROM public.ottoq_policy_param_catalog c
  UNION ALL SELECT 'dial set ' || q.scope_type || q.scope_id || q.param_key, q.param_value::text FROM public.ottoq_policy_params q
  UNION ALL SELECT 'recall ' || i.impl_id, to_jsonb(i)::text FROM public.ottoq_recall_implementations i
  UNION ALL SELECT 'registry ' || g.table_schema || '.' || g.table_name, to_jsonb(g)::text FROM public.ottoq_run_scope_registry g
  UNION ALL SELECT 'rule ' || u.rule_code || ' ' || u.version, u.status FROM public.ottoq_rules u
  UNION ALL SELECT 'lineage ' || l.name, l.note FROM public.ottoq_cert_lineage l) x"""
T = "2027-01-16 04:00:00+00"

pytestmark = pytest.mark.skipif(not base._server_up(), reason="no scratch PostgreSQL reachable (PGHOST or /var/tmp:55432)")


def _admin(sql):
    subprocess.run(["psql", *base._conn_args(), "-d", "postgres", "-q", "-v", "ON_ERROR_STOP=1", "-c", sql], check=True, capture_output=True)


def _apply(d, path):
    """The stand-in engine holds only a part of the tables, so the bodies of SQL functions are not checked when they are stored."""
    p = subprocess.run(["psql", "-X", *base._conn_args(), "-d", d.name, "-q", "-v", "ON_ERROR_STOP=1", "-f", path], capture_output=True, text=True,
                       env=dict(os.environ, PGOPTIONS="-c check_function_bodies=off"))
    return p.returncode, p.stderr


@pytest.fixture(scope="module")
def built():
    """The stand-in engine with the 28 files on it; what each apply and each second apply said; the bodies before."""
    name = f"ottoq_s1t_{os.getpid()}_{uuid.uuid4().hex[:6]}"
    _admin(f"CREATE DATABASE {name} TEMPLATE template0")
    d = base.Db(name)
    try:
        rc, err = d.file(STUB)
        assert rc == 0, f"step1_live_engine.sql did not load: {err}"
        d.val(f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) VALUES ('run', '{OLD_RUN}', 'recall_implementation_id', 3)")
        before = d.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
        whole = d.json(WHOLE)
        said = {}
        for f in FILES:
            first = _apply(d, f)
            said[os.path.basename(f)[:4]] = (first, _apply(d, f) if first[0] == 0 else None)
            if first[0]:
                break
        yield d, before, said, whole
    finally:
        _admin(f"DROP DATABASE IF EXISTS {name} WITH (FORCE)")


@pytest.fixture()
def db(built):
    """A copy of it for a test that plants rows."""
    name = f"{built[0].name}_{uuid.uuid4().hex[:6]}"
    _admin(f"CREATE DATABASE {name} TEMPLATE {built[0].name}")
    d = base.Db(name)
    try:
        d.val(f"""INSERT INTO public.depots (id) VALUES ('{DEPOT}');
                  INSERT INTO public.ottoq_sim_runs (sim_run_id, depot_id, status, started_at, sim_clock_current) VALUES ('{RUN}', '{DEPOT}', 'running', '{T}', '{T}');
                  INSERT INTO public.vehicles (id, home_depot_id, category, current_state) VALUES ('{CAR}', '{DEPOT}', 'autonomous', 'staged_awaiting_service'), ('{CAR2}', '{DEPOT}', 'autonomous', 'deployed');
                  INSERT INTO public.vehicle_need_profile (vehicle_id, tire_tread_mm, brake_wear_pct) VALUES ('{CAR}', 8, 10), ('{CAR2}', 8, 10)""")
        yield d
    finally:
        _admin(f"DROP DATABASE IF EXISTS {name} WITH (FORCE)")


def _dial(d, key, value):
    d.val(f"""INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('run', '{RUN}', '{key}', {value}, 'test')
              ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value""")


def test_the_files_apply_in_order_and_a_second_apply_is_refused(built):
    said = built[2]
    assert len(FILES) == 28
    for f in FILES:
        num = os.path.basename(f)[:4]
        assert num in said, f"{num} was not reached"
        first, second = said[num]
        assert first[0] == 0, f"{num} does not apply on the files before it: {first[1]}"
        assert second[0] != 0 and re.search(rf"{num} P[12]:", second[1]), f"a second apply of {num} was not refused by its own check: {second[1]}"


def test_every_switch_is_off_and_no_row_sets_one(built):
    d = built[0]
    rows = d.json("SELECT jsonb_object_agg(param_key, jsonb_build_array(default_value, agent_writable, min_value, max_value)) FROM public.ottoq_policy_param_catalog WHERE param_key <> 'recall_implementation_id'")
    assert set(rows) == set(SWITCHES) | set(NUMBERS)
    for k in SWITCHES:
        assert rows[k] == [0, False, 0, 1], f"{k}: {rows[k]}"
    for k, v in NUMBERS.items():
        assert rows[k][0] == v and rows[k][1] is False, f"{k}: {rows[k]}"
    # the planner is a registered way to decide a call home, chosen by a number that stays 1, and a production run refuses it until a person activates it
    assert d.json("SELECT jsonb_build_array(default_value, max_value) FROM public.ottoq_policy_param_catalog WHERE param_key = 'recall_implementation_id'") == [1, 4]
    assert d.val("SELECT status FROM public.ottoq_recall_implementations WHERE evaluator_function = 'ottoq_recall_by_appointment_v1'") == "parked"
    assert d.val("SELECT count(*) FROM public.ottoq_policy_params") == "1", "only the old run's row that was there before"
    assert rows["service_step_batch"][2] == 40, "the service step may look at more cars than today, never at fewer"


def test_the_retired_way_to_decide_a_call_is_refused_and_old_runs_keep_their_row(built, db):
    # production holds rows with the retired number 3 on runs that ended long ago: the file applies over them (it did, in the fixture) and they stay
    assert db.val(f"SELECT param_value FROM public.ottoq_policy_params WHERE scope_id = '{OLD_RUN}'") == "3"
    for value, taken in ((1, True), (2, True), (4, True), (3, False), (5, False)):
        q = f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) VALUES ('run', gen_random_uuid(), 'recall_implementation_id', {value})"
        if taken:
            db.val(q)
        else:
            with pytest.raises(Exception, match="ottoq_policy_params_recall_implementation_known"):
                db.val(q)


def test_the_default_in_the_code_is_the_catalogues(built):
    d = built[0]
    cat = d.json("SELECT jsonb_object_agg(param_key, default_value) FROM public.ottoq_policy_param_catalog")
    seen = {}
    for name, src in d.json("""SELECT jsonb_agg(jsonb_build_array(p.proname, p.prosrc)) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')"""):
        for key, default in re.findall(r"ottoq_policy_get\([^,()]+, '([a-z0-9_]+)', (-?[\d.]+)\)", src):
            if key in cat:
                seen[key] = seen.get(key, 0) + 1
                assert float(default) == float(cat[key]), f"{name} reads {key} with {default}, the catalogue says {cat[key]}"
    # camera_flag_daily_pct is read by the start draw as a depot's row, all others through ottoq_policy_get
    assert set(SWITCHES) | set(NUMBERS) <= set(seen) | {"camera_flag_daily_pct"}, sorted((set(SWITCHES) | set(NUMBERS)) - set(seen))


def test_the_snapshots_give_the_live_bodies_back(built, db):
    before = built[1]
    now = db.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
    changed = [k for k in before if now[k] != before[k]]
    assert len(changed) == 40, sorted(changed)
    db.val("""SET check_function_bodies = off;
              DO $x$ DECLARE r record; BEGIN
                FOR r IN SELECT definition FROM public.ottoq_schema_snapshots WHERE label ~ '^08(7[1-9]|8[0-9]|9[0-578])_pre$' AND object_kind = 'function' ORDER BY label DESC LOOP EXECUTE r.definition; END LOOP;
              END $x$""")
    back = db.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
    assert {k: back[k] for k in before} == before


def _rollback(path):
    """The ROLLBACK paragraph of a file's header: (the files to undo first, in its order; its steps)."""
    head = open(path).read()
    lines = []
    head = re.split(r"^-- APPLIED \d{4}-\d\d-\d\d", head, maxsplit=1, flags=re.M)[0].rstrip("-\n ")      # the note of the apply comes after it
    for line in head[head.index("-- ROLLBACK"):].split("\n"):
        if not line.startswith("--"):
            break
        lines.append(line[2:].strip())
    text = " ".join(lines)
    m = re.match(r"ROLLBACK, the newest file first: ([\d, ]+) must be undone before this one.*? half back\. Then (.*)\.$", text)
    if m:
        return m.group(1).split(", "), m.group(2).split("; ")
    m = re.match(r"ROLLBACK \(none of the files 0871 to 0898 has to be undone before it.*?\): (.*)\.$", text)
    assert m, f"{os.path.basename(path)}: no ROLLBACK paragraph that can be read: {text[:200]}"
    return [], m.group(1).split("; ")


def test_a_file_names_the_files_that_must_be_undone_before_it(built):
    d = built[0]
    same = d.json("""SELECT jsonb_agg(DISTINCT jsonb_build_array(left(a.label, 4), left(b.label, 4)))
                       FROM public.ottoq_schema_snapshots a JOIN public.ottoq_schema_snapshots b ON b.object_name = a.object_name AND b.object_kind = 'function' AND b.label > a.label""")
    assert len(same) >= 20
    first = {os.path.basename(f)[:4]: _rollback(f)[0] for f in FILES}
    for older, newer in same:
        assert newer in first[older], f"{older} and {newer} change the same function, and {older} does not say that {newer} must be undone first"
    # what must be undone before a later file must be undone before this one too, and the newest comes first
    for n, on in first.items():
        assert on == sorted(set(on), reverse=True) and all(k > n for k in on), (n, on)
        assert all(set(first[k]) <= set(on) for k in on), (n, on)
    # a function, a table or a dial that a file makes and a later file names
    made = {n: re.findall(r"^CREATE (?:FUNCTION|TABLE) \w+\.(\w+)", open(f).read(), re.M) + re.findall(r"^  \('([a-z_]+)', '\d{4}", open(f).read(), re.M) for n, f in zip(first, FILES)}
    for n, names in made.items():
        for later, f in zip(first, FILES):
            body = open(f).read().split("\nBEGIN;", 1)[1]                      # without comments, the self-test and the words that describe a dial
            body = "\n".join(line for line in body.split("DO $v3$")[0].split("\n") if not line.lstrip().startswith("--") and not re.match(r"  \('[a-z_]+', '\d{4}", line))
            if later > n and any(re.search(rf"\b{w}\b", body) for w in names):
                assert later in first[n], f"{later} uses what {n} makes, and {n} does not say that {later} must be undone first"


def test_the_rollback_paragraphs_leave_nothing_behind(built, db):
    whole = built[3]
    for t in ("ottoq_sim_runs", "vehicles", "vehicle_need_profile", "depots"):      # what the fixture planted
        db.val(f"DELETE FROM public.{t}")
    for f in reversed(FILES):
        num = os.path.basename(f)[:4]
        for step in _rollback(f)[1]:
            if step.startswith("EXECUTE each `definition`"):
                assert f"label = '{num}_pre'" in step
                db.val(f"""SET check_function_bodies = off;
                          DO $x$ DECLARE r record; BEGIN FOR r IN SELECT definition FROM public.ottoq_schema_snapshots WHERE label = '{num}_pre' LOOP EXECUTE r.definition; END LOOP; END $x$""")
            else:
                db.val(re.sub(r" \((?:after|the dial's|set it) [^()]*\)$", "", step))
    left = db.json(WHOLE)
    assert {k: v for k, v in left.items() if whole.get(k) != v} == {}, "changed or left behind"
    assert set(whole) == set(left)
    # and all of them go in again: a file that was undone must not be refused by the snapshots of its first time
    for f in FILES:
        rc, err = _apply(db, f)
        assert rc == 0, f"{os.path.basename(f)} cannot be applied again after its ROLLBACK: {err}"
    def no_times(state):
        return {k: re.sub(r'"\d{4}-\d\d-\d\dT[^"]*"', '"a time"', v) for k, v in state.items()}
    assert no_times(db.json(WHOLE)) == no_times(built[0].json(WHOLE))


def test_new_tables_and_functions_are_closed_to_an_anonymous_caller(built):
    d, before = built[:2]
    new = [t for f in FILES for t in re.findall(r"^CREATE TABLE public\.(\w+)", open(f).read(), re.M)]
    assert sorted(new) == sorted(["ottoq_dtc_response", "ottoq_open_codes", "ottoq_charge_curves", "ottoq_charge_air_slowdown", "ottoq_call_plans", "ottoq_call_plan_calls", "ottoq_call_line_waits",
                                  "ottoq_upkeep_turns", "ottoq_wheel_set_moves"])
    for t in new:
        r = d.json(f"""SELECT jsonb_build_object('rls', c.relrowsecurity, 'anon', has_table_privilege('anon', c.oid, 'SELECT,INSERT,UPDATE,DELETE'), 'writes', has_table_privilege('authenticated', c.oid, 'INSERT,UPDATE,DELETE'),
                         'runs', EXISTS (SELECT 1 FROM pg_attribute a WHERE a.attrelid = c.oid AND a.attname = 'sim_run_id' AND NOT a.attisdropped),
                         'class', (SELECT g.class FROM public.ottoq_run_scope_registry g WHERE g.table_schema = 'public' AND g.table_name = c.relname),
                         'fk', (SELECT x.confdeltype FROM pg_constraint x WHERE x.conrelid = c.oid AND x.contype = 'f' AND x.confrelid = 'public.ottoq_sim_runs'::regclass)) FROM pg_class c WHERE c.oid = 'public.{t}'::regclass""")
        assert r["rls"] and not r["anon"] and not r["writes"], (t, r)
        assert (r["class"], r["fk"]) == (("engine", "a") if r["runs"] else (None, None)), (t, r)
    fresh = d.json("""SELECT jsonb_object_agg(p.oid::regprocedure::text, jsonb_build_array(has_function_privilege('anon', p.oid, 'EXECUTE'), has_function_privilege('service_role', p.oid, 'EXECUTE')))
                        FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')""")
    fresh = {k: v for k, v in fresh.items() if k not in before}
    assert len(fresh) >= 35
    assert not [k for k, v in fresh.items() if v[0]], "an anonymous caller may run these"


def test_which_codes_are_faults_and_which_need_a_service_bay(db):
    def faults():
        return db.json(f"SELECT to_jsonb(f) FROM public.ottoq_open_faults('{RUN}', '{CAR}') f")
    def code(c):
        db.val(f"""INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
                   SELECT '{RUN}', '{CAR}', r.dtc_code, '{T}', r.is_fault, 2, r.service FROM public.ottoq_dtc_response r WHERE r.dtc_code = '{c}'""")
    assert faults() == {"faults": 0, "needs_a_bay": False, "codes": []}
    code("AV-W0010")                              # the road is slick: a message
    assert faults()["faults"] == 0
    code("AV-PL010")                              # the route planner timed out: a restart at the post
    assert faults() == {"faults": 1, "needs_a_bay": False, "codes": ["AV-PL010"]}
    code("AV-H0010")                              # worn brake pads: a service bay
    f = faults()
    assert (f["faults"], f["needs_a_bay"]) == (2, True) and set(f["codes"]) == {"AV-PL010", "AV-H0010"}
    assert db.val(f"SELECT public.ottoq_codes_need_a_bay('{RUN}', '{CAR}')") == "f", "with the switch at 0 no list of codes sends a car to a bay"
    _dial(db, "no_car_works_with_an_open_fault", 1)
    assert db.val(f"SELECT public.ottoq_codes_need_a_bay('{RUN}', '{CAR}')") == "t"
    # every code of the catalogue has an answer, and a fault has work that ends it
    assert db.val("SELECT count(*) FROM public.ottoq_dtc_catalog c WHERE NOT EXISTS (SELECT 1 FROM public.ottoq_dtc_response r WHERE r.dtc_code = c.dtc_code)") == "0"
    assert db.val("SELECT count(*) FROM public.ottoq_dtc_response WHERE is_fault AND service IS NULL") == "0"


def test_a_camera_does_not_close_a_code_that_asks_for_a_technician(db):
    # at night the arch's cameras do the walkaround at the gate in 30 seconds (0851). They fill no tire
    db.val(f"UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id = '{CAR}'")
    db.val(f"""INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
               SELECT '{RUN}', '{CAR}', r.dtc_code, '{T}', r.is_fault, 2, r.service FROM public.ottoq_dtc_response r WHERE r.dtc_code IN ('AV-SN001', 'AV-P0001')""")
    _dial(db, "no_car_works_with_an_open_fault", 1)
    def done(by, status="in_progress", service="perimeter_walkaround"):
        atom = dict(svc="perimeter_walkaround", status=status, **({"performed_by": by} if by else {}))
        db.val(f"DELETE FROM public.ottoq_visit_needs; INSERT INTO public.ottoq_visit_needs (visit_id, visit_key, vehicle_id, sim_run_id, status, created_at, atoms) VALUES (gen_random_uuid(), 'k', '{CAR}', '{RUN}', 'open', '{T}', '{json.dumps([atom])}')")
        db.val(f"SELECT public.ottoq_codes_done('{RUN}', '{CAR}', '{service}', '{T}')")
        return db.json(f"SELECT COALESCE(jsonb_agg(code ORDER BY code), '[]') FROM public.ottoq_open_codes WHERE vehicle_id = '{CAR}' AND closed_at IS NULL")
    assert done("arrival_arch") == ["AV-P0001", "AV-SN001"], "the low tire waits for a technician"
    assert done("arrival_arch", service="sensor_clean") == ["AV-SN001"], "the clean beside it closes its own code"
    assert done("arrival_arch", status="done") == [], "a technician's look after the cameras' one closes it"


def _road_code(d, code, car=CAR):
    """A code from the road, as the twin would open it: a code that nobody has sorted counts as a fault for the service bay."""
    d.val(f"""INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
              SELECT '{RUN}', '{car}', '{code}', '{T}', COALESCE(max(r.is_fault::int), 1) = 1, 2, COALESCE(max(r.service), 'fault_repair') FROM public.ottoq_dtc_response r WHERE r.dtc_code = '{code}'""")


def test_a_car_with_a_battery_or_power_code_is_marked_until_its_repair(db):
    def mark():
        n = int(db.val(f"SELECT public.ottoq_mark_repair_before_charge('{RUN}', '{DEPOT}')"))
        return n, db.json(f"SELECT COALESCE(config->'repair_before_charge', 'null') FROM public.vehicles WHERE id = '{CAR}'"), db.val(f"SELECT public.ottoq_vehicle_fault_open(config) FROM public.vehicles WHERE id = '{CAR}'")
    def marked():
        return db.val(f"SELECT config ? 'repair_before_charge' FROM public.vehicles WHERE id = '{CAR}'") == "t"
    assert db.json("SELECT jsonb_agg(dtc_code ORDER BY dtc_code) FROM public.ottoq_dtc_response WHERE no_charge_before_repair") == ["AV-PT001", "AV-PT010", "AV-SN010"]
    _dial(db, "no_car_works_with_an_open_fault", 1)
    _road_code(db, "AV-PT001")
    assert mark() == (0, None, "f"), "with the switch at 0 nobody is marked"
    db.val(f"""UPDATE public.vehicles SET config = COALESCE(config, '{{}}') || '{{"repair_before_charge": {{"codes": ["AV-PT001"]}}}}' WHERE id = '{CAR}'""")
    assert mark() == (1, None, "f"), "and a mark that is left over goes"
    _dial(db, "repair_before_charge", 1)
    _road_code(db, "AV-H0010")                    # worn brake pads: a repair, but one that a charge does not make worse
    assert mark() == (1, {"codes": ["AV-PT001"], "since": "2027-01-16T04:00:00Z"}, "t")
    assert mark()[0] == 0, "a mark that is right is not written again"
    # without the switch of 0872 nobody closes a code by name, so a car with a mark would be repaired again and again and never charged
    _dial(db, "no_car_works_with_an_open_fault", 0)
    assert mark() == (1, None, "f"), "both switches are needed"
    _dial(db, "no_car_works_with_an_open_fault", 1)
    assert mark()[0] == 1
    # a clean closes no battery code; the repair closes it, and the mark goes in the same step: the routing of broken-down cars runs before the next marks
    db.val(f"SELECT public.ottoq_codes_done('{RUN}', '{CAR}', 'sensor_clean', '{T}')")
    assert marked()
    db.val(f"SELECT public.ottoq_codes_done('{RUN}', '{CAR}', 'fault_repair', '{T}')")
    assert not marked() and mark()[0] == 0
    # whatever the switches say
    for a, b in ((0, 1), (1, 0), (0, 0)):
        _dial(db, "no_car_works_with_an_open_fault", a), _dial(db, "repair_before_charge", b)
        db.val(f"""UPDATE public.vehicles SET config = config || '{{"repair_before_charge": {{"codes": ["AV-PT001"]}}}}' WHERE id = '{CAR}'""")
        db.val(f"SELECT public.ottoq_codes_done('{RUN}', '{CAR}', 'fault_repair', '{T}')")
        assert not marked(), (a, b)


def test_a_battery_fault_from_before_the_run_and_a_code_that_nobody_sorted_go_before_the_charge_too(db):
    _dial(db, "no_car_works_with_an_open_fault", 1), _dial(db, "repair_before_charge", 1)
    def codes():
        db.val(f"SELECT public.ottoq_mark_repair_before_charge('{RUN}', '{DEPOT}')")
        return db.json(f"SELECT jsonb_object_agg(CASE id WHEN '{CAR}' THEN 'car' ELSE 'car 2' END, config#>'{{repair_before_charge,codes}}') FROM public.vehicles")
    def record(faults, worst=1):
        db.val(f"UPDATE public.vehicle_need_profile SET open_fault_codes = '{faults}', worst_fault_severity = {worst} WHERE vehicle_id = '{CAR}'")
    record("{}", 99)
    assert codes() == {"car": None, "car 2": None}
    record("{P0AA6,U0100}")                       # what the start of a run gives 2 cars in 1,000 (0847): lost insulation in the high-voltage battery, and a silent control unit
    assert codes() == {"car": ["P0AA6", "U0100"], "car 2": None}
    record("{AV-H0010,AV-W0010}")                 # sorted, and not one of the three
    assert codes()["car"] is None
    record("{AV-W0010,AV-SN010}")
    assert codes()["car"] == ["AV-SN010"]
    record("{}", 2)                               # the record says how bad it is and not what it is
    assert codes()["car"] == ["not listed"]
    record("{}", 99)
    _road_code(db, "XX-NEW01")
    assert codes()["car"] == ["XX-NEW01"], "a code from the road that is in no list"
    db.val("DELETE FROM public.ottoq_open_codes")
    db.val(f"INSERT INTO public.ottoq_vehicle_wear (sim_run_id, vehicle_id, open_dtc_count) VALUES ('{RUN}', '{CAR}', 1)")
    assert codes()["car"] == ["not listed"], "the ledger counts a fault that nobody listed"
    _road_code(db, "AV-S0010")                    # a restart at the charging post closes it
    assert codes()["car"] is None, "the fault that the ledger counts is listed now, and no repair in the bay goes with it"


def test_a_new_run_starts_without_the_mark(built):
    # the function needs a whole depot to run; the self-test of 0895 plays it. Here: both of its branches take the mark off with the record of a breakdown
    body = built[0].json("SELECT to_jsonb(prosrc) FROM pg_proc WHERE oid = 'twin.ottoq_sim_seed_fleet(uuid,bigint,integer,timestamptz)'::regprocedure")
    assert body.count("- 'exception' - 'repair_before_charge' - 'draining_item'") == 2 and body.count("- 'exception'") == 2


def test_the_draft_rule_refuses_a_car_with_a_battery_fault_a_charging_post_and_nothing_else(db):
    post, bay = (str(uuid.uuid5(uuid.NAMESPACE_DNS, n)) for n in ("post", "bay"))
    db.val(f"INSERT INTO public.stalls (id, depot_id, stall_code, stall_type) VALUES ('{post}', '{DEPOT}', 'C1', 'dcfc'), ('{bay}', '{DEPOT}', 'S1', 'service_bay')")
    db.val("UPDATE public.vehicles SET config = '{}'")
    db.val("UPDATE public.vehicle_need_profile SET open_fault_codes = '{}', worst_fault_severity = 99")
    _dial(db, "no_car_works_with_an_open_fault", 1), _dial(db, "repair_before_charge", 1)
    _road_code(db, "AV-PT010")                    # no mark is set: the rule reads the faults themselves
    def says(kind, entity, stall=None):
        ctx = json.dumps({"stall_id": stall} if stall else {})
        return db.json(f"SELECT to_jsonb(r) FROM public.ottoq_eval_hw_007_repair_before_charge('{kind}', '{entity}', '{ctx}', '{{}}') r")
    no = says("vehicle", CAR, post)
    assert (no["passed"], no["severity_override"], no["suggested_action"]) == (False, "safety_critical", "send_it_to_the_service_bay") and no["payload"]["codes"] == ["AV-PT010"], no
    assert says("vehicle", CAR, bay)["passed"], "it may go to the service bay"
    assert says("vehicle", CAR)["passed"], "a step without a stall is not this rule's"
    assert says("vehicle", CAR2, post)["passed"], "another car may have the post"
    # when power begins the question names the stall and not the car: the car that stands on it is meant
    assert says("stall", post, post)["passed"], "nobody stands there"
    db.val(f"UPDATE public.stalls SET current_vehicle_id = '{CAR}' WHERE id = '{post}'")
    assert not says("stall", post, post)["passed"]
    for k in ("no_car_works_with_an_open_fault", "repair_before_charge"):
        _dial(db, k, 0)
        assert says("stall", post, post)["passed"], f"with {k} at 0 it charges as before"
        _dial(db, k, 1)
    # no run is live: the switches come from the depot's own rows, and the fault from the car's record
    db.val(f"UPDATE public.ottoq_sim_runs SET status = 'completed' WHERE sim_run_id = '{RUN}'; DELETE FROM public.ottoq_policy_params WHERE scope_id = '{RUN}'")
    db.val(f"UPDATE public.vehicle_need_profile SET open_fault_codes = '{{P0AA6}}', worst_fault_severity = 1 WHERE vehicle_id = '{CAR}'")
    assert says("stall", post, post)["passed"], "no row, no switch"
    db.val(f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) SELECT 'depot', '{DEPOT}', k, 1 FROM unnest(ARRAY['no_car_works_with_an_open_fault', 'repair_before_charge']) k")
    assert says("stall", post, post)["payload"]["codes"] == ["P0AA6"]
    # a car that broke down is meant too, whatever the switches say (0557)
    db.val(f"DELETE FROM public.ottoq_policy_params WHERE scope_id = '{DEPOT}'")
    db.val(f"""UPDATE public.vehicles SET config = '{{"exception": {{"fault_class": "steering"}}}}' WHERE id = '{CAR}'""")
    no = says("stall", post, post)
    assert not no["passed"] and no["payload"]["broke_down"] == "steering" and "codes" not in no["payload"], no
    r = db.json("SELECT jsonb_build_object('status', status, 'enforcement', enforcement, 'severity', severity, 'asks', evaluator_function, 'at', applies_to_actions) FROM public.ottoq_rules WHERE rule_code = 'HW.007.repair_before_charge'")
    assert r == {"status": "draft", "enforcement": "block", "severity": "safety_critical", "asks": "ottoq_eval_hw_007_repair_before_charge", "at": ["stall_assignment", "charge_session_start"]}


def test_the_draft_rule_lets_no_car_with_an_open_fault_out(db):
    db.val("UPDATE public.vehicles SET config = '{}'")
    def says(car, ctx=None):
        return db.json(f"SELECT to_jsonb(r) FROM public.ottoq_eval_hw_008_no_open_fault_on_the_road('vehicle', '{car}', '{json.dumps(ctx or {})}', '{{}}') r")
    def code(name, fault, closed="NULL"):
        db.val(f"DELETE FROM public.ottoq_open_codes; INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, closed_at) VALUES ('{RUN}', '{CAR}', '{name}', '{T}', {fault}, 3, {closed})")
    code("AV-P0001", True)
    assert says(CAR)["passed"], "with the switch of 0872 at 0 the engine keeps no fault by name, so the rule has nothing to say"
    _dial(db, "no_car_works_with_an_open_fault", 1)
    no = says(CAR)
    assert (no["passed"], no["severity_override"], no["suggested_action"]) == (False, "safety_critical", "repair_or_clear_it_first") and no["payload"]["codes"] == ["AV-P0001"], no
    assert says(CAR2)["passed"], "another car may go"
    assert not says(CAR2, {"vehicle_id": CAR})["passed"], "the car that the question names is meant"
    code("AV-W0001", False)
    assert says(CAR)["passed"], "a message is not a fault"
    code("AV-P0001", True, f"'{T}'")
    assert says(CAR)["passed"], "a fault that is closed holds nobody"
    db.val(f"UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['AV-H0001'] WHERE vehicle_id = '{CAR}'")
    assert says(CAR)["payload"]["codes"] == ["AV-H0001"], "a fault from before the run, or one that the maker reports"
    db.val(f"UPDATE public.vehicle_need_profile SET open_fault_codes = NULL WHERE vehicle_id = '{CAR}'")
    # a car with the mark of 0895 did not break down: the answer names its code
    code("AV-PT001", True)
    db.val(f"""UPDATE public.vehicles SET config = '{{"repair_before_charge": {{"codes": ["AV-PT001"]}}}}' WHERE id = '{CAR}'""")
    no = says(CAR)
    assert not no["passed"] and no["payload"]["codes"] == ["AV-PT001"] and "broke down" not in no["reason"], no
    # no run is live: the switch comes from the depot's own row, else from the global one, and the fault from the car's record
    db.val(f"UPDATE public.ottoq_sim_runs SET status = 'completed' WHERE sim_run_id = '{RUN}'; UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['AV-H0001'] WHERE vehicle_id = '{CAR}'")
    assert says(CAR)["passed"], "the run's row is not the depot's"
    for scope, sid in (("global", "00000000-0000-0000-0000-000000000000"), ("depot", DEPOT)):
        db.val(f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) VALUES ('{scope}', '{sid}', 'no_car_works_with_an_open_fault', {1 if scope == 'global' else 0})")
        assert says(CAR)["passed"] == (scope == "depot"), "the depot's own row goes before the global one"
    db.val(f"DELETE FROM public.ottoq_policy_params WHERE scope_type = 'depot'; UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = '{RUN}'")
    _dial(db, "no_car_works_with_an_open_fault", 0)
    db.val(f"""UPDATE public.vehicles SET config = '{{"exception": {{"fault_class": "steering"}}}}' WHERE id = '{CAR}'""")
    assert not says(CAR)["passed"], "a car that broke down does not go out, whatever the switch says (0555)"
    r = db.json("SELECT jsonb_build_object('status', status, 'enforcement', enforcement, 'severity', severity, 'asks', evaluator_function, 'at', applies_to_actions, 'override', override_allowed) FROM public.ottoq_rules WHERE rule_code = 'HW.008.no_open_fault_on_the_road'")
    assert r == {"status": "draft", "enforcement": "block", "severity": "safety_critical", "asks": "ottoq_eval_hw_008_no_open_fault_on_the_road", "at": ["redeployment"], "override": False}


def test_a_fault_the_car_had_before_the_run_counts(db):
    db.val(f"UPDATE public.vehicle_need_profile SET open_fault_codes = ARRAY['AV-H0001', 'AV-W0010'] WHERE vehicle_id = '{CAR}'")
    f = db.json(f"SELECT to_jsonb(f) FROM public.ottoq_open_faults('{RUN}', '{CAR}') f")
    assert f == {"faults": 1, "needs_a_bay": True, "codes": ["AV-H0001"]}, "the fault counts, the message does not"


def test_a_technician_signs_for_a_repair_that_came_onto_the_visit_at_the_depot(db):
    # the door waits for a signature when the job on the visit asks for one (0753). Two functions put such a job on a visit that is already open: one for a
    # code from the road or the needs card, one for a car that broke down. Until 2026-12-31 neither asked, and on a practice day a car left without one
    db.val(f"""UPDATE public.vehicles SET config = '{{"exception": {{"fault_class": "test", "severity": "major"}}}}' WHERE id = '{CAR}'""")
    # what the card owes is answered here by a stand-in: the real one reads parts of the card that this small engine does not hold
    db.val("CREATE OR REPLACE FUNCTION public.ottoq_card_work_owed(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamptz) RETURNS text[] LANGUAGE sql AS $f$ SELECT ARRAY['fault_repair'] $f$")
    def asks(call, on):
        _dial(db, "no_car_works_with_an_open_fault", on)
        db.val(f"DELETE FROM public.ottoq_visit_needs; INSERT INTO public.ottoq_visit_needs (visit_id, visit_key, vehicle_id, sim_run_id, status, created_at, atoms) VALUES (gen_random_uuid(), 'k', '{CAR}', '{RUN}', 'open', '{T}', '[]')")
        db.val(f"SELECT {call}")
        return db.json(f"SELECT jsonb_agg(a->'requires_tech_greenlight') FROM public.ottoq_visit_needs n, jsonb_array_elements(n.atoms) a WHERE n.vehicle_id = '{CAR}' AND a->>'svc' = 'fault_repair'")
    for call in (f"ottoq.ottoq_add_fault_repair('{RUN}', '{DEPOT}', '{CAR}', '{T}')", f"public.ottoq_card_work_mark('{RUN}', '{DEPOT}', '{CAR}', '{T}', true)"):
        assert asks(call, 1) == [True], f"{call}: one repair, and a technician signs for it"
        assert asks(call, 0) == [None], f"{call}: with the switch off the job is today's"


def test_how_long_the_work_in_a_service_bay_takes(db):
    def minutes(*atoms):
        db.val(f"DELETE FROM public.ottoq_visit_needs; INSERT INTO public.ottoq_visit_needs (visit_id, visit_key, vehicle_id, sim_run_id, status, created_at, atoms) VALUES (gen_random_uuid(), 'k', '{CAR}', '{RUN}', 'open', '{T}', "
               f"'{json.dumps([dict(svc=s, est_min=m, status=st) for s, m, st in atoms])}')")
        v = db.val(f"SELECT COALESCE(public.ottoq_service_bay_work_min('{RUN}', '{CAR}', false), 0)")
        return float(v)
    assert minutes(("charge", 40, "pending"), ("exterior_wash", 10, "pending")) == 0, "no work for a service bay"
    assert minutes(("fault_repair", 76, "pending")) == 79, "76 minutes and three to change cars"
    assert minutes(("fault_repair", 76, "pending"), ("mechanical_pm", 40, "pending"), ("sensor_calibration", 60, "done")) == 119, "what is done does not count"
    assert minutes(("tire_replacement", 12, "pending"), ("mechanical_pm", 40, "pending")) == 43, "the tire robot works beside the technician"
    assert minutes(("tire_replacement", 12, "pending")) == 15
    db.val(f"""INSERT INTO public.stalls (id, depot_id, stall_code, stall_type) VALUES (gen_random_uuid(), '{DEPOT}', 'S1', 'service_bay'), (gen_random_uuid(), '{DEPOT}', 'S2', 'service_bay');
               INSERT INTO public.ottoq_wheel_sets (depot_id, vehicle_id, kind, state, wall_stall_id) SELECT '{DEPOT}', '{CAR}', 'new', 'in_wall', s.id FROM public.stalls s WHERE s.stall_code = 'S2';
               INSERT INTO public.ottoq_wheel_set_moves (sim_run_id, depot_id, set_id, vehicle_id, from_stall_id, to_stall_id, moved_at)
               SELECT '{RUN}', '{DEPOT}', w.set_id, '{CAR}', a.id, b.id, '{T}' FROM public.ottoq_wheel_sets w, public.stalls a, public.stalls b WHERE a.stall_code = 'S1' AND b.stall_code = 'S2'""")
    assert minutes(("tire_replacement", 12, "pending")) == 25, "its wheels were rolled over from the other bay: ten minutes more"
    assert minutes(("mechanical_pm", 40, "pending")) == 43, "the ten minutes belong to the tire job alone"


def test_how_many_cars_the_yard_has_too_many(db):
    # 4 parking stalls and 2 posts; two stalls are kept free to change places
    db.val(f"""INSERT INTO public.stalls (id, depot_id, stall_code, stall_type, stall_kind, status)
               SELECT gen_random_uuid(), '{DEPOT}'::uuid, 'P' || g, 'staging', 'staging', 'available' FROM generate_series(1, 4) g
               UNION ALL SELECT gen_random_uuid(), '{DEPOT}'::uuid, 'C' || g, 'dcfc', 'charging', 'available' FROM generate_series(1, 2) g
               UNION ALL SELECT gen_random_uuid(), '{DEPOT}'::uuid, 'X', 'staging', 'staging', 'closed'""")
    assert db.val(f"SELECT public.ottoq_depot_places('{DEPOT}')") == "6", "a closed stall is no place"
    db.val(f"INSERT INTO public.vehicles (id, home_depot_id, category, current_state) SELECT gen_random_uuid(), '{DEPOT}', 'autonomous', 'staged_awaiting_service' FROM generate_series(1, 4)")
    _dial(db, "yard_swap_stalls", 2)
    room = lambda: db.val(f"SELECT COALESCE(public.ottoq_yard_room('{RUN}')::text, 'no limit')")
    assert db.val(f"SELECT public.ottoq_yard_excess('{RUN}')") == "0" and room() == "no limit", "off: nobody is sent, and the night call takes the number it had"
    _dial(db, "yard_holds_only_its_places", 1)
    assert db.val(f"SELECT public.ottoq_yard_excess('{RUN}')") == "3" and room() == "0", "five cars rest on four stalls, of which two stay free"
    db.val(f"UPDATE public.vehicles SET current_state = 'deployed' WHERE id IN (SELECT id FROM public.vehicles WHERE current_state = 'staged_awaiting_service' AND id <> '{CAR}' LIMIT 4)")
    assert db.val(f"SELECT public.ottoq_yard_excess('{RUN}')") == "0" and room() == "1", "one car rests: one more may be called home"
    db.val("UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE id = (SELECT id FROM public.vehicles WHERE current_state = 'deployed' ORDER BY id LIMIT 1)")
    assert room() == "0", "it is on its way"
    db.val(f"UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id <> '{CAR2}'; UPDATE public.vehicles SET current_state = 'deployed' WHERE id = '{CAR2}'")
    db.val("UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE current_state = 'deployed'")
    db.val(f"INSERT INTO public.vehicles (id, home_depot_id, category, current_state) SELECT gen_random_uuid(), '{DEPOT}', 'autonomous', 'en_route_to_depot' FROM generate_series(1, 4)")
    assert db.val(f"SELECT public.ottoq_yard_excess('{RUN}')") == "4", "five more are on their way home: ten cars for six places"


def test_only_the_signature_is_missing(db):
    db.val(f"""INSERT INTO public.ottoq_ops_approvals (approval_id, approval_type, vehicle_id, sim_run_id, status) VALUES (gen_random_uuid(), 'tech_greenlight', '{CAR}', '{RUN}', 'pending');
               INSERT INTO public.ottoq_approach_band (vehicle_id, sim_run_id, current_state, zone_c_hardware) VALUES ('{CAR}', '{RUN}', 'staged_awaiting_service', false)""")
    q = f"SELECT public.ottoq_waits_only_for_the_sign_off('{RUN}', '{CAR}')"
    assert db.val(q) == "f", "off"
    _dial(db, "work_goes_on_before_the_sign_off", 1)
    assert db.val(q) == "t"
    db.val("UPDATE public.ottoq_approach_band SET zone_c_hardware = true")
    assert db.val(q) == "f", "a fault is still open on the car: no other work"
    db.val(f"UPDATE public.ottoq_approach_band SET zone_c_hardware = false; INSERT INTO public.ottoq_ops_approvals (approval_id, approval_type, vehicle_id, sim_run_id, status) VALUES (gen_random_uuid(), 'indepot_reassign', '{CAR}', '{RUN}', 'pending')")
    assert db.val(q) == "f", "somebody also asked to move it"


def test_minutes_on_a_post_between_two_battery_levels(db):
    curve = "ARRAY(SELECT CASE WHEN g <= 50 THEN g * 0.5 ELSE 25 + (g - 50) * 1.0 END FROM generate_series(0, 100) g)::float8[]"      # half a minute a point, a whole one from half full
    m = lambda a, b: float(db.val(f"SELECT public.ottoq_curve_minutes({curve}, {a}, {b})"))
    assert m(10, 50) == 20 and m(50, 100) == 50 and m(10, 100) == 70
    assert m(49.5, 50.5) == pytest.approx(0.75) and m(80, 20) == 0 and m(-5, 120) == 75


def test_the_words_of_a_report_name_who_saw_it(db):
    w = lambda who, kind: db.val(f"SELECT public.ottoq_flag_in_words({who}, '{kind}')")
    assert w("NULL", "odor") == "Rider-reported odor cleanliness issue"
    assert w("'camera'", "interior") == "The cabin camera showed a mess" and "technician" in w("'technician'", "interior")


def test_the_battery_that_calls_a_car_home_for_a_charge(db):
    """0897, Chase's return percentage of 2026-12-31: the owner's own, else the standing rule, and never under the reserve that the car keeps."""
    owner = str(uuid.uuid5(uuid.NAMESPACE_DNS, "0871-owner"))
    db.val(f"UPDATE public.vehicles SET min_soc_threshold = 10, fleet_operator_id = CASE id WHEN '{CAR}' THEN '{owner}'::uuid END")
    def window(car=CAR, run=f"'{RUN}'", depot=f"'{DEPOT}'"):
        return db.json(f"SELECT COALESCE((SELECT jsonb_build_array(w.latest_pct, w.earliest_pct, w.set_by) FROM public.ottoq_return_windows({run}, {depot}, '{T}', '{car}') w), 'null')")
    def contract(own, version=1, status="active", ends=None, starts="2026-01-01", early=None):
        db.val(f"""INSERT INTO public.ottoq_fleet_operator_slas (fleet_operator_id, version, status, effective_from, effective_until, return_battery_pct, return_early_battery_pct)
                   VALUES ('{owner}', {version}, '{status}', '{starts}', {f"'{ends}'" if ends else 'NULL'}, {'NULL' if own is None else own}, {'NULL' if early is None else early})""")
    assert window() is None, "off"
    _dial(db, "return_earliest_pct", 20)
    assert window() is None, "the earliest battery alone switches nothing on"
    _dial(db, "return_latest_pct", 15)
    assert window() == window(CAR2) == [15, 20, "standing rule"]
    # the owner names a percentage of its own, over or under the standing rule: that battery and no other, unless the owner also names one from which a car may come early
    contract(None)
    assert window() == [15, 20, "standing rule"], "a contract that says nothing"
    contract(30, version=2)
    assert window() == [30, 30, "owner"] and window(CAR2) == [15, 20, "standing rule"], "the newest version, for the cars of this owner alone"
    contract(10, version=3, early=30)
    assert window() == [10, 30, "owner"]
    contract(30, version=4, early=30)
    assert window() == [30, 30, "owner"]
    contract(10, version=5)
    assert window() == [10, 10, "owner"], "under the standing rule, and not early either"
    contract(50, version=6, status="draft"), contract(60, version=7, ends="2027-01-01"), contract(70, version=8, starts="2028-01-01")
    assert window() == [10, 10, "owner"], "a draft, a contract that ended and one that has not begun do not count"
    for bad, early in ((4, None), (71, None), (30, 29), (30, 76), (None, 30)):
        with pytest.raises(Exception, match="return_battery_pct_check"):
            contract(bad, version=9, early=early)
    # no car is called later than at the reserve that it keeps for the drive
    db.val(f"UPDATE public.vehicles SET min_soc_threshold = 12 WHERE id = '{CAR}'")
    assert window() == [12, 12, "car reserve"]
    db.val(f"UPDATE public.vehicles SET min_soc_threshold = 20 WHERE id = '{CAR}'")
    assert window() == [20, 20, "car reserve"]
    _dial(db, "return_earliest_pct", 0)
    assert window(CAR2) == [15, 15, "standing rule"], "never early"
    # all cars of the depot at once, and no car with a driver
    db.val(f"INSERT INTO public.vehicles (id, home_depot_id, category, current_state) VALUES (gen_random_uuid(), '{DEPOT}', 'human_driven', 'deployed')")
    assert db.val(f"SELECT count(*) FROM public.ottoq_return_windows('{RUN}', '{DEPOT}', '{T}')") == "2"
    # outside a run the depot's own row counts, and the car's home depot is the depot
    assert window(CAR2, run="NULL") is None, "the run's row is not the depot's"
    db.val(f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) VALUES ('depot', '{DEPOT}', 'return_latest_pct', 15), ('depot', '{DEPOT}', 'return_earliest_pct', 20)")
    assert window(CAR2, run="NULL") == window(CAR2, run="NULL", depot="NULL") == [15, 20, "standing rule"]
    # what else names that battery says the same: the forecast of the charging line, for the ladder and for the planner
    _dial(db, "reserve_margin_pct", 25)
    said = lambda: [db.json(f"SELECT COALESCE(to_jsonb(public.ottoq_recall_threshold_soc('{CAR2}', '{RUN}', '{T}')), 'null')") for i in (1, 2, 4) if _dial(db, "recall_implementation_id", i) is None]
    assert said() == [15, None, 15]
    _dial(db, "return_latest_pct", 0)
    assert said() == [35, None, None], "off: the reserve and the margin, and no answer for the planner"
    pages = db.json("SELECT jsonb_agg(p.prosrc) FROM pg_proc p WHERE p.oid IN ('public.ottoq_hw_vehicle_status(uuid)'::regprocedure, 'public.ottoq_hw_set_return_threshold(uuid,integer,text)'::regprocedure)")
    assert len(pages) == 2 and all(src.count("public.ottoq_return_windows(NULL, NULL, now(), p_vehicle_id)") == 1 for src in pages)


def test_a_charger_that_stands_open_for_one_more_car(db):
    """0897: the ladder calls a car early for a charger that works, is empty and is not needed by a car that comes before it."""
    spare = lambda: int(db.val(f"SELECT public.ottoq_chargers_to_spare('{RUN}', '{DEPOT}')"))
    db.val("UPDATE public.vehicles SET current_state = 'deployed'")
    assert spare() == 0, "no charger"
    db.val(f"""INSERT INTO public.ottoq_ocpp_chargers (charger_id, station_state) SELECT md5('post ' || g)::uuid, 'Available' FROM generate_series(1, 3) g;
               INSERT INTO public.stalls (id, depot_id, stall_code, stall_type, stall_kind, status, ocpp_charger_id) SELECT gen_random_uuid(), '{DEPOT}'::uuid, 'C' || g, 'dcfc', 'charging', 'available', md5('post ' || g)::uuid FROM generate_series(1, 3) g
               UNION ALL SELECT gen_random_uuid(), '{DEPOT}'::uuid, 'P1', 'staging', 'staging', 'available', NULL""")
    assert spare() == 3, "a parking stall is no charger"
    for state in ("Faulted", "Unavailable", "Maintenance"):
        db.val(f"UPDATE public.ottoq_ocpp_chargers SET station_state = '{state}' WHERE charger_id = md5('post 1')::uuid")
        assert spare() == 2, state
    db.val("UPDATE public.stalls SET status = 'occupied' WHERE stall_code = 'C2'")
    assert spare() == 1
    # a car on a charger that its stall does not show, and one that is kept for a car: that car is counted for itself
    for state, n in (("Occupied", 0), ("Reserved", 1), ("Available", 1)):
        db.val(f"UPDATE public.ottoq_ocpp_chargers SET station_state = '{state}' WHERE charger_id = md5('post 3')::uuid")
        assert spare() == n, state
    for state in ("en_route_to_depot", "arrived_at_gate"):
        db.val(f"UPDATE public.vehicles SET current_state = '{state}' WHERE id = '{CAR}'")
        assert spare() == 0, f"a car that is {state} takes it"
    # a car that waits inside takes it while its charge is still to do
    db.val(f"UPDATE public.vehicles SET current_state = 'staged_awaiting_service' WHERE id = '{CAR}'")
    assert spare() == 1, "it has no charge to do"
    def visit(status):
        db.val(f"""DELETE FROM public.ottoq_visit_needs; INSERT INTO public.ottoq_visit_needs (visit_id, visit_key, vehicle_id, sim_run_id, status, created_at, atoms)
                   VALUES (gen_random_uuid(), 'k', '{CAR}', '{RUN}', 'open', '{T}', '[{{"svc": "charge", "status": "{status}"}}, {{"svc": "exterior_wash", "status": "pending"}}]')""")
        return spare()
    assert (visit("pending"), visit("in_progress"), visit("done"), visit("cancelled")) == (0, 0, 1, 1)
    visit("pending")
    # a car that cannot come to a charger takes none, and one in a service bay takes it when its work there is done
    for state, n in (("out_of_service", 1), ("tow_requested", 1), ("offline", 1), ("in_service_bay", 0), ("in_wash_bay", 0), ("staged_awaiting_service", 0)):
        db.val(f"UPDATE public.vehicles SET current_state = '{state}' WHERE id = '{CAR}'")
        assert spare() == n, f"a car that is {state} with a charge to do"
    db.val(f"UPDATE public.vehicles SET current_state = 'en_route_to_depot' WHERE id = '{CAR2}'")
    assert spare() == -1, "two cars for one charger"
    # a car on a charging post has its place: it takes no second one
    db.val(f"UPDATE public.vehicles SET current_stall_id = (SELECT id FROM public.stalls WHERE stall_code = 'C2') WHERE id = '{CAR}'")
    assert spare() == 0


PARITY = """
CREATE FUNCTION public.ottoq_return_eta_minutes(uuid, uuid, uuid) RETURNS numeric LANGUAGE sql AS 'SELECT 3::numeric';
CREATE FUNCTION public.ottoq_measured_burn_pct_per_min(uuid, uuid, timestamptz) RETURNS numeric LANGUAGE sql AS 'SELECT NULL::numeric';
CREATE FUNCTION public.ottoq_effective_deploy_floor_at(uuid, timestamptz) RETURNS numeric LANGUAGE sql AS 'SELECT 80::numeric';
CREATE FUNCTION public.ottoq_is_overnight_holdout(uuid, uuid, timestamptz, integer) RETURNS boolean LANGUAGE sql AS 'SELECT false';
CREATE TABLE public.parity (n integer PRIMARY KEY, c jsonb, said jsonb);
INSERT INTO public.parity (n, c) SELECT x.n, x.e FROM jsonb_array_elements($json$@CASES@$json$::jsonb) WITH ORDINALITY AS x(e, n);
INSERT INTO public.vehicles (id, home_depot_id, category, current_state, config) SELECT md5('on the way ' || g)::uuid, '@DEPOT@', 'autonomous', 'staged_for_departure', jsonb_build_object('n', g) FROM generate_series(1, 4) g;
CREATE PROCEDURE public.parity_play(a integer, b integer) LANGUAGE plpgsql AS $do$
DECLARE k record; c jsonb; t timestamptz := '@T@'; says record;
BEGIN
  -- not the car's wash day, which the kernel does not know
  UPDATE public.vehicles SET min_soc_threshold = 10, config = jsonb_build_object('wash_group', ((t::date - DATE '2020-01-01') % 3 + 1) % 3) WHERE id IN ('@CAR@', '@CAR2@');
  UPDATE public.vehicles SET fleet_operator_id = md5('owner')::uuid, current_state = 'deployed' WHERE id = '@CAR@';
  FOR k IN SELECT * FROM public.parity WHERE n BETWEEN a AND b ORDER BY n LOOP
    c := k.c;
    DELETE FROM public.ottoq_policy_params WHERE scope_id = '@RUN@'; DELETE FROM public.ottoq_fleet_operator_slas; DELETE FROM public.ottoq_vehicle_dispatches; DELETE FROM public.ottoq_telemetry_packets;
    DELETE FROM public.ottoq_vehicle_wear; DELETE FROM public.ottoq_open_codes; DELETE FROM public.ottoq_rider_cleaning_flags; DELETE FROM public.stalls; DELETE FROM public.ottoq_ocpp_chargers;
    INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) SELECT 'run', '@RUN@', d.key, d.value::numeric FROM jsonb_each_text(c -> 'dials') d;
    UPDATE public.vehicles SET current_soc = round((c ->> 'soc')::numeric), min_soc_threshold = (c ->> 'reserve')::integer WHERE id = '@CAR@';
    UPDATE public.vehicles SET current_soc = COALESCE((c ->> 'other')::integer, 80), current_state = CASE WHEN c ->> 'other' IS NULL THEN 'staged_for_departure' ELSE 'deployed' END WHERE id = '@CAR2@';
    UPDATE public.vehicles SET current_state = CASE WHEN (config ->> 'n')::integer <= (c ->> 'inbound')::integer THEN 'en_route_to_depot' ELSE 'staged_for_departure' END WHERE config ? 'n';
    INSERT INTO public.ottoq_fleet_operator_slas (fleet_operator_id, version, status, effective_from, return_battery_pct, return_early_battery_pct)
      SELECT md5('owner')::uuid, 1, 'active', '2026-01-01', (c ->> 'own')::numeric, (c ->> 'early')::numeric WHERE c ->> 'own' IS NOT NULL;
    INSERT INTO public.ottoq_vehicle_dispatches (vehicle_id, sim_run_id, status, dispatched_at) SELECT v.id, '@RUN@', 'active', t - interval '20 minutes' FROM public.vehicles v WHERE v.current_state = 'deployed';
    INSERT INTO public.ottoq_telemetry_packets (vehicle_id, sim_run_id, sim_clock_at, soc_pct) VALUES ('@CAR@', '@RUN@', t - make_interval(mins => (c ->> 'silent')::integer), (c ->> 'soc')::numeric);
    INSERT INTO public.ottoq_vehicle_wear (vehicle_id, sim_run_id, open_dtc_count, worst_open_dtc_rank, soil_index, drive_km_total, drive_hours_total)
      VALUES ('@CAR@', '@RUN@', (c ->> 'faults')::integer, (c ->> 'rank')::integer, (c ->> 'soil')::numeric, (c ->> 'km')::numeric, (c ->> 'hours')::numeric);
    INSERT INTO public.ottoq_open_codes (sim_run_id, vehicle_id, code, since, is_fault, severity_rank, service)
      SELECT '@RUN@', '@CAR@', 'code ' || g, t, true, (c ->> 'rank')::integer, CASE WHEN g = 1 AND (c ->> 'bay')::boolean THEN 'fault_repair' ELSE 'sensor_clean' END FROM generate_series(1, (c ->> 'faults')::integer) g;
    INSERT INTO public.ottoq_rider_cleaning_flags (sim_run_id, vehicle_id, depot_id, flag_kind, status, raised_at_sim_clock) SELECT '@RUN@', '@CAR@', '@DEPOT@', 'interior', 'pending', t - interval '1 minute' WHERE (c ->> 'flag')::boolean;
    INSERT INTO public.ottoq_ocpp_chargers (charger_id, station_state) SELECT md5('post ' || g)::uuid, 'Available' FROM generate_series(1, (c ->> 'posts')::integer) g;
    INSERT INTO public.stalls (id, depot_id, stall_code, stall_type, stall_kind, status, ocpp_charger_id) SELECT md5('stall ' || g)::uuid, '@DEPOT@', 'C' || g, 'dcfc', 'charging', 'available', md5('post ' || g)::uuid FROM generate_series(1, (c ->> 'posts')::integer) g;
    SELECT r.* INTO says FROM public.ottoq_recall_naive_threshold_v1('@CAR@', '@RUN@', t, (c ->> 'horizon')::numeric, (c ->> 'soc')::numeric) r;
    UPDATE public.parity SET said = jsonb_build_array(says.should_return, says.return_trigger, says.urgency, says.is_deferrable,
      (SELECT jsonb_build_array(w.latest_pct, w.earliest_pct) FROM public.ottoq_return_windows('@RUN@', '@DEPOT@', t, '@CAR@') w)) WHERE n = k.n;
  END LOOP;
END $do$;
"""


def test_the_kernels_copy_of_the_rule_says_what_the_engine_says(db, tmp_path):
    """recall/recall_decision.py and public.ottoq_recall_naive_threshold_v1 on the same cases: does the car come home, why, how urgently, may the work side say no, and between
    which two batteries it comes home for a charge."""
    rnd, cases = random.Random(20270102), []
    quiet = dict(soc=60, reserve=10, rank=99, faults=0, bay=True, flag=False, soil=0, km=0, hours=0, silent=0, posts=3, inbound=0, other=None, own=None, early=None, horizon=0.5, sensor_at=0.35)
    values = dict(soc=[9, 10.6, 12, 14.9, 15, 15.2, 15.6, 16, 17, 18, 18.4, 19, 20, 20.3, 21, 24, 29, 30, 31, 34, 35, 36, 45, 60, 90], reserve=[5, 10, 12, 20], flag=[False, True], soil=[0, 0.3, 0.35, 0.6],
                  km=[0, 7999, 8000], hours=[0, 249, 250], silent=[0, 1, 2, 89, 90], posts=[0, 1, 2, 3], inbound=[0, 1, 3], other=[None, 12, 16, 18, 19, 25], own=[None, 10, 30], horizon=[0.5, 30], sensor_at=[0.35, 0.9])
    faults = [dict(rank=99, faults=0), dict(rank=2, faults=1, bay=False), dict(rank=2, faults=1), dict(rank=2, faults=2), dict(rank=2, faults=3, bay=False), dict(rank=1, faults=1), dict(rank=0, faults=1)]
    for on in (False, True):
        for key, several in values.items():                         # one thing at a time, at every battery
            cases += [dict(quiet, on=on, **{key: v, "soc": soc}) for v in several for soc in (values["soc"] if key != "soc" else [v])]
        cases += [dict(quiet, on=on, soc=soc, **f) for f in faults for soc in (9, 16, 60)]
        cases += [dict(quiet, on=on, soc=soc, own=own, early=early, posts=posts) for soc in values["soc"] for own, early in ((10, 30), (30, 30), (15, 20)) for posts in (0, 1)]
        for _ in range(900):                                        # and everything at once
            c = dict(quiet, on=on, **{k: rnd.choice(v if rnd.random() < 0.5 else v[:1] if k != "soc" else v) for k, v in values.items()}, **(rnd.choice(faults) if rnd.random() < 0.3 else {}))
            cases.append(dict(c, early=rnd.choice([None, c["own"] + 5]) if c["own"] else None))
    asks = []
    for c in cases:
        dials = {"p99_burn_pct_per_min": 0.2, "reserve_margin_pct": 25, "dtc_debt_threshold": 3, "sensor_soil_threshold": c["sensor_at"], "wash_soil_threshold": 0.5}
        asks.append(dict(c, dials=dict(dials, comms_stale_ticks=3, **(dict(STANDING_RULES, scheduled_wash_waits_for_a_visit=1) if c["on"] else {}))))
        kernel = NaiveThresholdRecall(dict(dials, horizon_min=c["horizon"], comms_stale_min=3 * c["horizon"], **(STANDING_RULES if c["on"] else {})))
        asset = AssetState(CAR, soc_pct=c["soc"], reserve_soc_pct=c["reserve"], deploy_floor_pct=80, worst_fault_rank=c["rank"], open_fault_count=c["faults"], km_since_pm=c["km"], hours_since_calibration=c["hours"],
                           soil_index=c["soil"], comms_age_min=c["silent"], home_site="depot", faults_need_a_bay=c["bay"], user_flag_due=c["flag"], recall_soc_pct=c["own"], recall_early_soc_pct=c["early"])
        # what the engine counts for itself: the wait for a charger in rounds of half an hour, and the chargers that no car before this one needs
        rounds = 0 if c["posts"] >= c["inbound"] + 1 else math.ceil((c["inbound"] + 1 - c["posts"]) / max(c["posts"], 1))
        latest = max(15 if c["own"] is None else c["own"], c["reserve"])
        before = c["other"] is not None and c["other"] <= 20 and (c["other"] - 15, CAR2) < (math.floor(c["soc"] + 0.5) - latest, CAR)
        site = SiteForecast(sim_min_now=600, eta_min=3, free_capable_points=c["posts"], inbound_assets=c["inbound"], congestion_wait_min=min(30 * rounds, 120), spare_charge_points=c["posts"] - c["inbound"] - before)
        said = kernel.decide(asset, WorkSideSignals(mission_active=True), site)
        window = kernel.battery_window(asset)
        c["kernel"] = [said.recall, said.trigger, said.urgency, said.deferrable, window and list(window)]
    path = tmp_path / "parity.sql"
    sql = PARITY.replace("@CASES@", json.dumps(asks))
    for name, value in (("DEPOT", DEPOT), ("RUN", RUN), ("CAR", CAR), ("CAR2", CAR2), ("T", T)):
        sql = sql.replace(f"@{name}@", value)
    # in short rounds: the rows that a round replaced would slow down the next one
    path.write_text(sql + "".join(f"CALL public.parity_play({a + 1}, {a + 150});\nVACUUM;\n" for a in range(0, len(cases), 150)))
    rc, err = db.file(str(path))
    assert rc == 0, err
    engine = db.json("SELECT jsonb_agg(said ORDER BY n) FROM public.parity")
    assert len(engine) == len(cases) > 3000
    wrong = [(c, e) for c, e in zip(cases, engine) if c["kernel"] != e]
    assert wrong == [], f"{len(wrong)} of {len(cases)} cases differ, the first: {wrong[0]}"
    # the cases reach every rung that both know, so a rung that one of them lost would show
    both = {"critical_reserve", "fault_safety_critical", "fault_major", "low_soc_reserve", "rider_flag_cleaning", "comms_stale", "service_interval_due", "sensor_soil", "wash_cadence", None}
    assert {c["kernel"][1] for c in cases if not c["on"]} == both and {c["kernel"][1] for c in cases if c["on"]} == both | {"fault_at_post"}


def test_a_run_opens_on_a_fleet_that_has_been_at_work(db):
    """0898: off, a simulated day starts as today; on, on batteries that lie evenly between full and the level of the call home. The twin's draws and its writers of messages and events are stand-ins here."""
    db.val("""CREATE DOMAIN public.vehicle_state AS text;
              CREATE TABLE public.ottoq_variability_profiles (sim_run_id uuid, knobs jsonb);
              CREATE TABLE public.heard (vehicle_id uuid, at timestamptz, battery numeric);
              CREATE FUNCTION twin.ottoq_sim_seeded_random(p_seed bigint, p_key text) RETURNS numeric LANGUAGE sql AS $f$ SELECT ('x' || substr(md5(p_seed || p_key), 1, 7))::bit(28)::int / 268435456.0 $f$;
              CREATE FUNCTION public.ottoq_sample_calibrated(a text, b text, c bigint, d text) RETURNS numeric LANGUAGE sql AS 'SELECT 30.0';
              CREATE FUNCTION public.ottoq_profile_rate_mult(a uuid, b text) RETURNS numeric LANGUAGE sql AS 'SELECT 1.0';
              CREATE FUNCTION public.ottoq_twin_arrival_soc_drain(a uuid, b timestamptz) RETURNS numeric LANGUAGE sql AS 'SELECT 0.0';
              CREATE FUNCTION twin.ottoq_sim_site_ambient_c(a uuid, b timestamptz) RETURNS numeric LANGUAGE sql AS 'SELECT 20.0';
              CREATE FUNCTION twin.ottoq_sim_compute_discharge_rate(a numeric, b numeric, c numeric, d numeric, e text, f bigint, g text) RETURNS numeric LANGUAGE sql AS 'SELECT 9.0';
              CREATE FUNCTION twin.ottoq_sim_emit_telemetry(a uuid, b uuid, c timestamptz, d numeric, e numeric, f numeric, g numeric, h text, i text[], j text) RETURNS uuid LANGUAGE sql AS 'INSERT INTO public.heard VALUES (a, c, d) RETURNING a';
              CREATE FUNCTION public.ottoq_record_event(p_actor_type text, p_actor_id text, p_event_type text, p_entity_type text, p_payload jsonb, p_severity text, p_ingest_source text, p_data_source text, p_sim_run_id uuid) RETURNS void LANGUAGE sql AS '';
              DELETE FROM public.vehicles""")
    db.val(f"""INSERT INTO public.vehicles (id, home_depot_id, category, min_soc_threshold, battery_capacity_kwh) SELECT md5('car ' || g)::uuid, '{DEPOT}', 'autonomous', 10, 90 FROM generate_series(1, 44) g""")

    def start():
        """40 full cars that are ready to go and 4 at the gate with 60%: what the start makes of them."""
        db.val(f"""TRUNCATE public.ottoq_vehicle_dispatches, public.heard; UPDATE public.ottoq_sim_runs SET payload = NULL, random_seed = 7;
                   UPDATE public.vehicles v SET current_soc = CASE WHEN x.gate THEN 60 ELSE 96 END, current_state = CASE WHEN x.gate THEN 'arrived_at_gate' ELSE 'staged_for_departure' END
                     FROM (SELECT md5('car ' || g)::uuid AS id, g > 40 AS gate FROM generate_series(1, 44) g) x WHERE v.id = x.id""")
        assert db.val(f"SELECT twin.ottoq_sim_prime_deployment('{RUN}', '{T}', 1)") == "40"
        cars = db.json(f"""SELECT jsonb_agg(jsonb_build_object('state', v.current_state, 'battery', v.current_soc, 'trip', d.status, 'left_with', d.soc_at_dispatch_pct, 'used', d.energy_consumed_kwh, 'miles', d.miles_driven,
                                              'out_h', extract(epoch FROM '{T}'::timestamptz - d.dispatched_at) / 3600, 'heard', (SELECT h.battery FROM public.heard h WHERE h.vehicle_id = v.id AND h.at = '{T}')) ORDER BY v.current_soc DESC)
                             FROM public.vehicles v LEFT JOIN public.ottoq_vehicle_dispatches d ON d.vehicle_id = v.id""")
        return [c for c in cars if c["trip"]], [c for c in cars if not c["trip"]], db.json("SELECT COALESCE(payload->'boot_working_fleet', 'null') FROM public.ottoq_sim_runs")

    out, gate, note = start()
    assert sum(c["trip"] == "returning" for c in out) == 12, "30 in 100 are driving home, as today"
    assert all(c["battery"] == 96 and c["used"] is None and c["heard"] is None for c in out) and [c["battery"] for c in gate] == [60] * 4 and note is None

    def at_work(low, kw=9):
        out, gate, note = start()
        assert all(c["trip"] == "active" and c["state"] == "deployed" and c["left_with"] == 96 for c in out), "no car starts on its way home"
        step = (96 - low) / 40
        for i, c in enumerate(out):                                                   # one car in each fortieth of the way from full down to the call
            assert 96 - step * (i + 1) - 0.51 <= c["battery"] <= 96 - step * i + 0.51, (i, c)
            assert abs(96 - c["used"] / 0.9 - c["battery"]) < 0.51 and abs(c["heard"] - c["battery"]) < 0.51, c
            assert c["out_h"] >= 1 / 60 - 1e-6 and abs(c["out_h"] - max(1 / 60, c["used"] / kw)) < 0.01 and c["miles"] > 0, c
        assert all(low - 3.5 <= c["battery"] <= low + 0.5 for c in gate), gate
        assert note["cars_out"] == 40 and note["battery_lowest"] == out[-1]["battery"] and note["battery_highest"] == out[0]["battery"]
        return out

    _dial(db, "boot_working_fleet", 1)
    _dial(db, "reserve_margin_pct", 25)
    at_work(35)                                                                       # the reserve of 10 and the margin: the level of today's rule
    _dial(db, "return_earliest_pct", 20), _dial(db, "return_latest_pct", 15)
    slow = at_work(20)                                                                # the return percentage of 0897
    db.val(f"INSERT INTO public.ottoq_variability_profiles VALUES ('{RUN}', '{{\"soc_on_arrival\": {{\"shift\": -30}}}}')")
    fast = at_work(20, kw=36)                                                 # a scenario that takes 30 points an hour more: the same batteries, after less time on the road
    assert [c["battery"] for c in slow] == [c["battery"] for c in fast] and fast[-1]["out_h"] < slow[-1]["out_h"] / 3
    db.val("UPDATE public.vehicles SET min_soc_threshold = 30")
    at_work(30, kw=36)                                                                # a car that keeps more for the drive is never under it
    _dial(db, "boot_working_fleet", 0)
    out, gate, note = start()
    assert sum(c["trip"] == "returning" for c in out) == 12 and all(c["battery"] == 96 for c in out) and note is None, "off again"

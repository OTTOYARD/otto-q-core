"""db/migrations/0899-0907, EXECUTED in order on top of 0871-0898 and on the live texts of the functions they change.

WHY THIS EXISTS. 0871-0898 are in the live engine since 2027-01-02. The nine files here are drafts for what comes after them (lab/research/p4_max_throughput/TO_PRODUCTION.md,
parts 2 and 3): cars that drive like measured robotaxis, a start that has time for hundreds of cars and opens on a depot at work, one call that adds simulated cars, and a
technician's signature for each repair. Their own self-tests need a played run and run at the apply. What can be checked without one is checked here, on a scratch PostgreSQL with the stand-in engine of
test_step1_drafts_sql.py, its 28 files, and tests/fixtures/step2_live_engine.sql (the live texts of the functions that only these nine change, whose md5 the files check):
  - the files apply in order, and a second apply of each is refused by its own check;
  - every switch is 0, every number has the default that the code names, no agent may write one, and no file leaves a row in ottoq_policy_params;
  - the snapshots, put back from the last to the first, give the texts before back; each ROLLBACK paragraph names the files that must be undone before it, and the paragraphs, carried
    out from the last file to the first, leave nothing behind. After that all nine go in again;
  - a new table has row security and gives an anonymous caller nothing, and no new function can be called by one;
  - the small new functions do what their headers say, and a run of the real depot (run_by production_live) keeps its own road, riders and clock whatever the switch says;
  - 0905 adds cars that are copies of the depot's own, brings the same cars back, puts the newest away with their wheels, and refuses what it has to refuse;
  - 0906 asks a technician about each repair, a no undoes only that one, and an open question keeps the car; with the switch of 0872 at 0 one question serves the visit, as before;
  - 0907 opens a run with no more cars in the depot than it has places and no more of them with something to do than it has open fast chargers, and off it deals every car as before.
It SKIPS where no scratch PostgreSQL is reachable.
"""
import glob
import os
import re
import sys
import uuid

import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_step1_drafts_sql as step1  # noqa: E402  (the stand-in engine, its files and the helpers, shared on purpose)

base, _admin, _apply, BODIES, WHOLE = step1.base, step1._admin, step1._apply, step1.BODIES, step1.WHOLE
STUB2 = os.path.join(step1.ROOT, "tests", "fixtures", "step2_live_engine.sql")
FILES = [f for f in sorted(glob.glob(os.path.join(step1.ROOT, "db", "migrations", "0[89][09][0-9]_*.sql"))) if 899 <= int(os.path.basename(f)[:4]) <= 907]
DIALS = {"riders_by_weekday": (0, 1), "road_work_kmh": (0, 80), "road_computer_kw": (1.0, 5), "road_standby_kw": (0.5, 5), "road_home_radius_km": (5, 60), "road_rider_aboard_share": (0.52, 1),
         "road_finish_ride_max_min": (17, 60), "battery_cooled_on_the_post": (0, 1), "charge_starts_after_min": (0, 15), "late_on_the_way_home": (0, 1), "boot_working_depot": (0, 1)}
TWIN, GARAGE = "11111111-1111-1111-1111-111111111111", "d3000000-0000-4000-8000-0000000000d3"
RUN, REAL, CAR, VISIT = (str(uuid.uuid5(uuid.NAMESPACE_DNS, f"0899-{n}")) for n in ("run", "real run", "car", "visit"))
T = "2026-05-12 13:00:00+00"                          # a Tuesday, 8 AM in Nashville
SUNDAY = "2026-05-17 13:00:00+00"

pytestmark = pytest.mark.skipif(not base._server_up(), reason="no scratch PostgreSQL reachable (PGHOST or /var/tmp:55432)")


@pytest.fixture(scope="module")
def built():
    """The stand-in engine with the 28 files and then the nine on it; what each apply and each second apply said; what stood there before the nine."""
    name = f"ottoq_s2t_{os.getpid()}_{uuid.uuid4().hex[:6]}"
    _admin(f"CREATE DATABASE {name} TEMPLATE template0")
    d = base.Db(name)
    try:
        for f in (step1.STUB, *step1.FILES, STUB2):
            rc, err = _apply(d, f)
            assert rc == 0, f"{os.path.basename(f)} did not load: {err}"
        before, whole, said = d.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x"), d.json(WHOLE), {}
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
    """A copy of it with the twin depot, a run of the twin and a finished run of the real depot, for a test that plants rows."""
    name = f"{built[0].name}_{uuid.uuid4().hex[:6]}"
    _admin(f"CREATE DATABASE {name} TEMPLATE {built[0].name}")
    d = base.Db(name)
    try:
        d.val(f"""INSERT INTO public.depots (id, name, feed_mode) VALUES ('{TWIN}', 'the twin depot', 'sim');
                  INSERT INTO public.ottoq_sim_runs (sim_run_id, depot_id, status, run_by, random_seed, started_at, sim_clock_start, sim_clock_current) VALUES
                    ('{RUN}', '{TWIN}', 'completed', 'operator_demo', 577215, '{T}', '{T}', '{T}'), ('{REAL}', '{TWIN}', 'completed', 'production_live', 577215, '{T}', '{T}', '{T}')""")
        yield d
    finally:
        _admin(f"DROP DATABASE IF EXISTS {name} WITH (FORCE)")


def _dial(d, key, value):
    """At the depot, where a run of the real depot reads it too."""
    d.val(f"""INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by) VALUES ('depot', '{TWIN}', '{key}', {value}, 'test')
              ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value""")


def _num(text):
    return None if text in ("", None) else float(text)


def test_the_files_apply_in_order_and_a_second_apply_is_refused(built):
    assert [os.path.basename(f)[:4] for f in FILES] == [f"0{n}" for n in range(899, 908)]
    for f in FILES:
        num = os.path.basename(f)[:4]
        assert num in built[2], f"{num} was not reached"
        first, second = built[2][num]
        assert first[0] == 0, f"{num} does not apply on the files before it: {first[1]}"
        assert second[0] != 0 and re.search(rf"{num} P[12]:", second[1]), f"a second apply of {num} was not refused by its own check: {second[1]}"


def test_every_switch_is_off_and_no_row_sets_one(built):
    d, before = built[0], built[3]
    rows = d.json("SELECT jsonb_object_agg(param_key, jsonb_build_array(default_value, max_value, agent_writable)) FROM public.ottoq_policy_param_catalog")
    assert {k: v for k, v in rows.items() if f"dial {k}" not in before} == {k: [*v, False] for k, v in DIALS.items()}
    assert {k for k in d.json(WHOLE) if k.startswith("dial set ")} == {k for k in before if k.startswith("dial set ")}


def test_the_default_in_the_code_is_the_catalogues(built):
    seen = set()
    for name, src in built[0].json("SELECT jsonb_agg(jsonb_build_array(p.proname, p.prosrc)) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')"):
        for key, default in re.findall(r"ottoq_policy_get\([^,()]+, '([a-z0-9_]+)', (-?[\d.]+)\)", src):
            if key in DIALS:
                seen.add(key)
                assert float(default) == DIALS[key][0], f"{name} reads {key} with {default}, the catalogue says {DIALS[key][0]}"
    assert seen == set(DIALS), sorted(set(DIALS) - seen)


def test_the_snapshots_give_the_texts_before_back(built, db):
    before = built[1]
    now = db.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
    # 0904 gives a function a second setting and leaves its body alone
    assert len([k for k in before if now[k] != before[k]]) == len({r for r in db.json("SELECT jsonb_agg(DISTINCT object_name) FROM public.ottoq_schema_snapshots WHERE label ~ '^(0899|090[0-7])_pre$' AND object_kind = 'function'")}) - 1
    db.val("""SET check_function_bodies = off;
              DO $x$ DECLARE r record; BEGIN
                FOR r IN SELECT definition FROM public.ottoq_schema_snapshots WHERE label ~ '^(0899|090[0-7])_pre$' AND object_kind = 'function' ORDER BY label DESC LOOP EXECUTE r.definition; END LOOP;
              END $x$""")
    back = db.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
    assert {k: back[k] for k in before} == before


def _rollback(path):
    """The ROLLBACK paragraph of a file's header: (the files to undo first, in its order; its steps)."""
    head, lines = open(path).read(), []
    head = re.split(r"^-- APPLIED \d{4}-\d\d-\d\d", head, maxsplit=1, flags=re.M)[0].rstrip("-\n ")
    for line in head[head.index("-- ROLLBACK"):].split("\n"):
        if not line.startswith("--"):
            break
        lines.append(line[2:].strip())
    text = " ".join(lines)
    m = re.match(r"ROLLBACK, the newest file first: ([\d, ]+) must be undone before this one.*? half back\. Then (.*)\.$", text)
    if m:
        return m.group(1).split(", "), m.group(2).split("; ")
    m = re.match(r"ROLLBACK \(none of the files 0871 to 0907 has to be undone before it.*?\): (.*)\.$", text)
    assert m, f"{os.path.basename(path)}: no ROLLBACK paragraph that can be read: {text[:200]}"
    return [], m.group(1).split("; ")


def test_a_file_names_the_files_that_must_be_undone_before_it(built):
    same = built[0].json("""SELECT jsonb_agg(DISTINCT jsonb_build_array(left(a.label, 4), left(b.label, 4)))
                              FROM public.ottoq_schema_snapshots a JOIN public.ottoq_schema_snapshots b ON b.object_name = a.object_name AND b.object_kind = 'function' AND b.label > a.label
                             WHERE a.label >= '0899'""")
    first = {os.path.basename(f)[:4]: _rollback(f)[0] for f in FILES}
    assert len(same) >= 3
    for older, newer in same:
        assert newer in first[older], f"{older} and {newer} change the same function, and {older} does not say that {newer} must be undone first"
    for n, on in first.items():
        assert on == sorted(set(on), reverse=True) and all(k > n for k in on), (n, on)
        assert all(set(first[k]) <= set(on) for k in on), (n, on)
    made = {n: re.findall(r"^CREATE (?:FUNCTION|TABLE) \w+\.(\w+)", open(f).read(), re.M) + re.findall(r"^  \('([a-z_]+)', '\d{4}", open(f).read(), re.M) for n, f in zip(first, FILES)}
    for n, names in made.items():
        for later, f in zip(first, FILES):
            body = re.sub(r"DO \$pre\$.*?END \$pre\$;", "", open(f).read().split("\nBEGIN;", 1)[1].split("DO $v3$")[0], flags=re.S)      # a check that asks for the file before is no use of it
            body = "\n".join(line for line in body.split("\n") if not line.lstrip().startswith("--") and not re.match(r"  \('[a-z_]+', '\d{4}", line))
            if later > n and any(re.search(rf"\b{w}\b", body) for w in names):
                assert later in first[n], f"{later} uses what {n} makes, and {n} does not say that {later} must be undone first"


def test_the_rollback_paragraphs_leave_nothing_behind(built, db):
    for t in ("ottoq_sim_runs", "depots"):                                # what the fixture planted, and the garage that 0905 opens: its paragraph lets it go when no car has it as its home
        db.val(f"DELETE FROM public.{t}")
    for f in reversed(FILES):
        num = os.path.basename(f)[:4]
        for step in _rollback(f)[1]:
            if step.startswith("EXECUTE each `definition`"):
                assert f"label = '{num}_pre'" in step
                db.val(f"""SET check_function_bodies = off;
                          DO $x$ DECLARE r record; BEGIN FOR r IN SELECT definition FROM public.ottoq_schema_snapshots WHERE label = '{num}_pre' LOOP EXECUTE r.definition; END LOOP; END $x$""")
            elif re.match(r"(DROP|ALTER TABLE|DELETE FROM) ", step):
                db.val(re.sub(r" \((?:after|the dial's|set it) [^()]*\)$", "", step))
            else:
                assert num == "0905" and step.startswith("first put all simulated cars away: "), f"{num}: a step that nobody can carry out: {step}"
    left, whole = db.json(WHOLE), built[3]
    assert {k: v for k, v in left.items() if whole.get(k) != v} == {}, "changed or left behind"
    assert set(whole) == set(left)
    for f in FILES:
        rc, err = _apply(db, f)
        assert rc == 0, f"{os.path.basename(f)} cannot be applied again after its ROLLBACK: {err}"
    def no_times(state):
        return {k: re.sub(r'"\d{4}-\d\d-\d\dT[^"]*"', '"a time"', v) for k, v in state.items()}
    assert no_times(db.json(WHOLE)) == no_times(built[0].json(WHOLE))


def test_new_tables_and_functions_are_closed_to_an_anonymous_caller(built):
    d, before = built[:2]
    new = [t for f in FILES for t in re.findall(r"^CREATE TABLE public\.(\w+)", open(f).read(), re.M)]
    assert sorted(new) == ["ottoq_demo_cars", "ottoq_riders_week"]
    for t in new:
        assert d.json(f"SELECT jsonb_build_array(c.relrowsecurity, has_table_privilege('anon', c.oid, 'SELECT,INSERT,UPDATE,DELETE'), has_table_privilege('authenticated', c.oid, 'INSERT,UPDATE,DELETE')) "
                      f"FROM pg_class c WHERE c.oid = 'public.{t}'::regclass") == [True, False, False], t
    fresh = d.json("SELECT jsonb_object_agg(p.oid::regprocedure::text, has_function_privilege('anon', p.oid, 'EXECUTE')) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname IN ('public', 'ottoq', 'twin')")
    fresh = {k: v for k, v in fresh.items() if k not in before}
    # the two exceptions: public.ottoq_departure_clear runs with the rights of its caller, every role may call it, and since 0906 it asks these two, which only read what it reads itself
    assert len(fresh) >= 17 and sorted(k for k, v in fresh.items() if v) == ["ottoq_signed_after(uuid,timestamp with time zone,text)", "ottoq_unsigned_repairs(uuid,uuid)"]


def test_riders_ask_by_the_hour_and_the_day(db):
    """0899: the share of each of the 168 hours, never more than the scenario's peak, and nothing in a run of the real depot."""
    def share(at, run=RUN, peak=0.9):
        return _num(db.val(f"SELECT public.ottoq_riders_share('{run}', '{at}', {peak})"))
    assert db.json("SELECT jsonb_build_array(count(*), count(DISTINCT (dow, hour)), count(*) FILTER (WHERE share <= 0)) FROM public.ottoq_riders_week") == [168, 168, 0]
    assert share(T) is None, "off: the hand-set curve stays"
    _dial(db, "riders_by_weekday", 1)
    assert share(T) == pytest.approx(0.9 * 0.872, abs=1e-6) and share(SUNDAY) == pytest.approx(0.9 * 0.488, abs=1e-6)
    assert share("2026-05-15 23:00:00+00") == 0.9, "a Friday at 6 PM passes the busiest hour of the week's middle: the peak is the most"
    assert share("2026-01-13 14:00:00+00") == share(T), "8 AM in Nashville is 14:00 UTC in January and 13:00 in May"
    assert share(T, run=REAL) is None and share(T, run=str(uuid.uuid4())) is None


def test_the_roads_pace_and_who_has_a_rider(db):
    """0900: one function reads the pace. A working car stays at work for a while, and a called car finishes its ride first."""
    def one(call):
        return _num(db.val(f"SELECT twin.{call}"))
    old = db.json("SELECT to_jsonb(definition) FROM public.ottoq_schema_snapshots WHERE label = '0900_pre' AND object_name LIKE 'twin.ottoq_sim_compute_discharge_rate(%'")
    db.val(old.replace("twin.ottoq_sim_compute_discharge_rate(", "twin.the_rate_before(", 1))
    grid = "generate_series(0, 120, 15) AS v(kmh), generate_series(-15, 45, 10) AS a(air), generate_series(0, 4) AS s(part)"
    assert db.val(f"""SELECT count(*) || ' ' || count(*) FILTER (WHERE twin.the_rate_before(kmh, air, 75, part / 4.0, 'bev', 7, 'x') IS DISTINCT FROM
                                                                       twin.ottoq_sim_compute_discharge_rate(kmh, air, 75, part / 4.0, 'bev', 7, 'x')) FROM {grid}""") == "315 0", "the formula is the one from before"
    assert (one(f"ottoq_road_kmh('{RUN}')"), one(f"ottoq_road_computer_kw('{RUN}')")) == (0, 0.3)
    _dial(db, "road_work_kmh", 16.8)
    assert (one(f"ottoq_road_kmh('{RUN}')"), one(f"ottoq_road_computer_kw('{RUN}')")) == (16.8, 1.0)
    assert (one(f"ottoq_road_kmh('{REAL}')"), one(f"ottoq_road_computer_kw('{REAL}')")) == (0, 0.3), "a real car is where it says it is"
    cars = "(SELECT md5('car' || i)::uuid AS car FROM generate_series(1, 1000) i) c"
    for part, least, most in ((0, 0, 0), (0.5, 440, 560), (1, 1000, 1000)):
        assert least <= int(db.val(f"SELECT count(*) FILTER (WHERE twin.ottoq_road_at_work('{RUN}', car, '{T}', {part})) FROM {cars}")) <= most, part
    same = int(db.val(f"SELECT count(*) FILTER (WHERE twin.ottoq_road_at_work('{RUN}', car, '{T}', 0.5) = twin.ottoq_road_at_work('{RUN}', car, '{T}'::timestamptz + interval '5 minutes', 0.5)) FROM {cars}"))
    assert 900 <= same < 1000, "the draw holds for 45 minutes, and each car begins its 45 at a minute of its own"
    ride = f"SELECT twin.ottoq_road_finish_ride_min('{RUN}', car, '{T}', %s) AS m FROM {cars}"
    aboard, longest = db.json(f"SELECT jsonb_build_array(count(*) FILTER (WHERE m > 0), max(m)) FROM ({ride % 'true'}) x")
    assert 440 <= aboard <= 590 and 15 < longest <= 17
    assert db.val(f"SELECT max(m) FROM ({ride % 'false'}) x") == "0", "a car without a rider drives at once"


def test_a_battery_on_a_post_is_cooled(db):
    """0901: on, a battery on a charging post is at most 35 degrees, more only in air over 30. Cold changes nothing."""
    def on_post(battery, air):
        return _num(db.val(f"SELECT public.ottoq_battery_on_post_c('{RUN}', {battery}, {air})"))
    assert (on_post(61, 36), on_post(3, -7)) == (61, 3)
    db.val("SELECT public.ottoq_charge_air_slowdown_fill()")
    slow = {a: (float(s), float(c)) for a, s, c in db.json("SELECT jsonb_agg(jsonb_build_array(air_c, slow, slow_cooled)) FROM public.ottoq_charge_air_slowdown")}
    assert len(slow) == 86 and all(c <= s for s, c in slow.values()) and all(s == c for a, (s, c) in slow.items() if a <= 5)
    def reads(air):
        return _num(db.val(f"SELECT public.ottoq_charge_slowdown_in('{RUN}', {air})"))
    assert reads(40) == slow[40][0]
    _dial(db, "battery_cooled_on_the_post", 1)
    assert (on_post(61, 36), on_post(61, 20), on_post(61, 44), on_post(3, -7), on_post(20, 36)) == (36.5, 35, 41.7, 3, 20)
    assert reads(40) == slow[40][1] < slow[40][0] and reads(-7) == slow[-7][0] and reads(99) == slow[50][1]


def test_the_power_starts_when_the_car_is_connected(db):
    """0902: the minutes between the seating and the first energy, in the twin alone."""
    def since(minutes, run=RUN):
        return db.val(f"SELECT EXTRACT(EPOCH FROM public.ottoq_power_since('{run}', '{T}', '{T}'::timestamptz + interval '{minutes} minutes') - '{T}')::integer")
    assert [since(m) for m in (-1, 0, 1, 2, 30)] == ["0"] * 5
    _dial(db, "charge_starts_after_min", 2)
    assert [since(m) for m in (-1, 0, 1, 2, 30)] == ["0", "0", "60", "120", "120"], "no minute of power before the two are over"
    assert [since(m, REAL) for m in (0, 1, 30)] == ["0"] * 3
    assert db.val(f"SELECT public.ottoq_power_since('{RUN}', NULL, '{T}') IS NULL") == "t"


def test_a_start_gets_55_seconds_and_nothing_else_changes(built):
    """0904: Supabase reads a function's own statement_timeout before it calls it, up to 60 seconds."""
    d = built[0]
    assert d.json("SELECT to_jsonb(proconfig) FROM pg_proc WHERE oid = 'public.ottoq_operator_start_run(text,bigint,text,timestamptz)'::regprocedure") == ["search_path=public, pg_catalog", "statement_timeout=55s"]
    now = d.json("SELECT jsonb_object_agg(k, m) FROM (" + BODIES + ") x")
    key = next(k for k in now if k.startswith("ottoq_operator_start_run("))
    assert now[key] == built[1][key]


def test_simulated_cars_come_and_go_by_one_call(db):
    """0905: more cars, each a copy of one of the depot's own, the same cars back, the newest away first and nothing of theirs left at the depot, and what it refuses."""
    db.val(f"""INSERT INTO public.fleet_operators (id, name) VALUES (md5('a')::uuid, 'Owner A'), (md5('b')::uuid, 'Owner B');
               INSERT INTO public.vehicles (id, fleet_operator_id, home_depot_id, category, display_name, vin, battery_capacity_kwh, min_soc_threshold, current_soc, current_state, vehicle_class_code, av_api_vehicle_id)
               SELECT md5('own' || i)::uuid, md5(CASE WHEN i <= 3 THEN 'a' ELSE 'b' END)::uuid, '{TWIN}', 'autonomous', 'Car-' || i, 'VIN' || i, 70 + i, 10, 80, 'offline', CASE WHEN i <= 3 THEN 'K1' ELSE 'K2' END, 'twin-sim-' || i FROM generate_series(1, 4) i;
               INSERT INTO public.vehicle_need_profile (vehicle_id, tire_tread_mm, brake_wear_pct) SELECT md5('own' || i)::uuid, 8, 10 FROM generate_series(1, 4) i""")
    def ask(cars, by="test", depot=TWIN):
        return db.json(f"SELECT public.ottoq_demo_fleet_set('{depot}', {cars}, '{by}')")
    def simulated():
        return db.json(f"SELECT COALESCE(jsonb_agg(v.id ORDER BY c.number), '[]') FROM public.ottoq_demo_cars c JOIN public.vehicles v ON v.id = c.vehicle_id WHERE v.home_depot_id = '{TWIN}'")
    own = db.val(f"SELECT md5(string_agg(v::text, '' ORDER BY id)) FROM public.vehicles v WHERE home_depot_id = '{TWIN}'")
    r = ask(12)
    assert (r["own"], r["simulated"], r["cars"], r["made"], r["brought_back"], r["put_away"]) == (4, 8, 12, 8, 0, 0) and r["by_owner"] == {"Owner A": 9, "Owner B": 3}
    eight = simulated()
    assert ask(12)["made"] == 0 and simulated() == eight
    assert db.val("SELECT count(*) FROM public.vehicles v JOIN public.ottoq_demo_cars c ON c.vehicle_id = v.id JOIN public.vehicles o ON o.id = c.copy_of WHERE v.battery_capacity_kwh = o.battery_capacity_kwh AND v.fleet_operator_id = o.fleet_operator_id "
                  "AND v.vin LIKE 'DEMO%' AND v.av_api_vehicle_id IS NULL AND v.display_name LIKE o.display_name || '-_'") == "8"
    db.val("""UPDATE public.vehicles SET min_soc_threshold = 12 WHERE id = md5('own1')::uuid; UPDATE public.vehicles SET config = config || '{"battery_chemistry": "lfp"}' WHERE id = md5('own2')::uuid""")
    db.val("INSERT INTO public.ottoq_wheel_sets (set_id, depot_id, vehicle_id, kind, state) VALUES " + ", ".join(f"(gen_random_uuid(), '{TWIN}', '{car}', 'new', 'ordered')" for car in (eight[0], eight[7])))
    r = ask(7)
    assert (r["put_away"], r["in_the_garage"]) == (5, 5) and simulated() == eight[:3], "the newest go first"
    assert db.val("SELECT count(*) FROM public.vehicles v JOIN public.ottoq_demo_cars c ON c.vehicle_id = v.id WHERE c.put_away_at IS NULL AND (c.copy_of = md5('own1')::uuid AND v.min_soc_threshold = 12 OR c.copy_of = md5('own2')::uuid AND v.config->>'battery_chemistry' = 'lfp')") == "2", "a copy is what its original is now"
    assert db.val(f"SELECT string_agg(DISTINCT is_active::text, ' ') FROM public.vehicles WHERE home_depot_id = '{GARAGE}'") == "false" and db.json("SELECT jsonb_agg(vehicle_id) FROM public.ottoq_wheel_sets") == [eight[0]], "a car in the garage is no active car, and its wheels have left the racks"
    db.val("UPDATE public.vehicles SET min_soc_threshold = 10 WHERE id = md5('own1')::uuid; UPDATE public.vehicles SET config = config - 'battery_chemistry' WHERE id = md5('own2')::uuid")
    db.val(f"UPDATE public.depots SET feed_mode = 'external' WHERE id = '{TWIN}'")
    with pytest.raises(Exception, match="on a real feed"):
        ask(13)
    assert ask(5)["put_away"] == 2, "on a real feed the simulated cars can still be put away"
    db.val(f"UPDATE public.depots SET feed_mode = 'sim' WHERE id = '{TWIN}'")
    r = ask(13)
    assert (r["made"], r["brought_back"]) == (1, 7) and simulated()[:8] == eight, "the cars that were put away come back before a new one is made"
    assert db.val(f"SELECT count(*) FROM public.vehicles WHERE home_depot_id = '{TWIN}' AND is_active AND NOT config ? 'battery_chemistry'") == "13"
    for cars, by, depot, why in ((12, " ", TWIN, "whose decision"), (3, "test", TWIN, "of its own"), (601, "test", TWIN, "up to 600"), (12, "test", GARAGE, "twin depot only")):
        with pytest.raises(Exception, match=why):
            ask(cars, by, depot)
    db.val(f"UPDATE public.ottoq_sim_runs SET status = 'paused' WHERE sim_run_id = '{RUN}'")
    with pytest.raises(Exception, match="a run is live"):
        ask(4)
    db.val(f"UPDATE public.ottoq_sim_runs SET status = 'completed' WHERE sim_run_id = '{RUN}'; INSERT INTO public.ottoq_visit_needs (visit_id, vehicle_id, sim_run_id, depot_id, status) VALUES ('{VISIT}', '{eight[7]}', '{RUN}', '{TWIN}', 'open')")
    with pytest.raises(Exception, match="1 of the cars to put away still"):
        ask(4)
    db.val(f"UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE visit_id = '{VISIT}'")
    assert ask(4)["cars"] == 4 and simulated() == []
    assert db.val(f"SELECT md5(string_agg(v::text, '' ORDER BY id)) FROM public.vehicles v WHERE home_depot_id = '{TWIN}'") == own, "the depot's own cars are as they were"
    # the way back once there are simulated cars: the function goes alone, and its paragraph of the file brings it back
    text = open(next(f for f in FILES if os.path.basename(f).startswith("0905"))).read()
    again = text[text.index("CREATE FUNCTION public.ottoq_demo_fleet_set("):]
    again = again[:again.index(";", again.index("GRANT EXECUTE ON FUNCTION public.ottoq_demo_fleet_set(")) + 1]
    db.val("DROP FUNCTION public.ottoq_demo_fleet_set(uuid, integer, text)")
    db.val(again)
    assert ask(6)["brought_back"] == 2 and simulated() == eight[:2]


@pytest.mark.parametrize("on", [0, 1])
def test_each_repair_gets_its_own_signature(db, on):
    """0906: with the switch of 0872 on, a technician is asked about each repair, a no undoes only the repair it is about, and a question that is open keeps the car, also when another visit was written meanwhile.
    Off, one question serves the visit, a no undoes all its repairs, and nobody asks for more, as before."""
    _dial(db, "no_car_works_with_an_open_fault", on)
    _dial(db, "repair_needs_its_green_light", 1)
    later = str(uuid.uuid5(uuid.NAMESPACE_DNS, "0899-a later visit"))
    def atoms(**done):
        return "'[" + ", ".join('{"svc": "%s", "status": "%s", "requires_tech_greenlight": true%s}' % (s, "done" if at else "pending", f', "done_at": "2026-05-12T{at}:00+00:00"' if at else "") for s, at in done.items()) + "]'::jsonb"
    def write(**done):
        db.val(f"UPDATE public.ottoq_visit_needs SET atoms = {atoms(**done)} WHERE visit_id = '{VISIT}'")
    def asked():
        return db.json("SELECT COALESCE(jsonb_agg(jsonb_build_array(payload->>'svc', status, to_char(requested_at AT TIME ZONE 'UTC', 'HH24:MI')) ORDER BY requested_at), '[]') FROM public.ottoq_ops_approvals")
    def answer(at, says):
        db.val(f"UPDATE public.ottoq_ops_approvals SET status = '{says}', decided_by = 'test' WHERE status = 'pending' AND requested_at = '2026-05-12 {at}+00'")
    def stands(visit=VISIT):
        return db.json(f"SELECT COALESCE(jsonb_object_agg(a->>'svc', a->>'status'), '{{}}') FROM public.ottoq_visit_needs n, jsonb_array_elements(n.atoms) a WHERE n.visit_id = '{visit}'")
    def waits():
        return db.json(f"SELECT COALESCE(jsonb_agg(svc ORDER BY svc), '[]') FROM public.ottoq_unsigned_repairs('{RUN}', '{CAR}')")
    db.val(f"""CREATE TRIGGER asks AFTER UPDATE OF atoms ON public.ottoq_visit_needs FOR EACH ROW EXECUTE FUNCTION public.ottoq_ask_repair_green_light();
               CREATE TRIGGER no AFTER UPDATE OF status ON public.ottoq_ops_approvals FOR EACH ROW WHEN (NEW.status = 'declined' AND OLD.status = 'pending') EXECUTE FUNCTION public.ottoq_reopen_declined_repair();
               INSERT INTO public.ottoq_visit_needs (visit_id, vehicle_id, sim_run_id, depot_id, visit_key, status, arrived_at, created_at, atoms)
               VALUES ('{VISIT}', '{CAR}', '{RUN}', '{TWIN}', 'first', 'open', '{T}', now() - interval '1 minute', {atoms(brakes=None, fault=None)})""")
    write(brakes="13:20", fault=None)
    assert asked() == [["brakes", "pending", "13:20"]] and waits() == (["brakes"] if on else [])
    write(brakes="13:20", fault="14:05")
    if not on:
        assert asked() == [["brakes", "pending", "13:20"]] and waits() == [], "one question serves the visit"
        answer("13:20", "declined")
        assert stands() == {"brakes": "pending", "fault": "pending"}, "and a no undoes all its repairs"
        return
    assert asked() == [["brakes", "pending", "13:20"], ["fault", "pending", "14:05"]] and waits() == ["brakes", "fault"]
    answer("13:20", "approved")
    assert waits() == ["fault"]
    answer("14:05", "declined")
    assert stands() == {"brakes": "done", "fault": "pending"} and waits() == [], "what was signed for stays done"
    write(brakes="13:20", fault="15:00")
    db.val(f"""UPDATE public.ottoq_visit_needs SET status = 'superseded' WHERE visit_id = '{VISIT}';
               INSERT INTO public.ottoq_visit_needs (visit_id, vehicle_id, sim_run_id, depot_id, visit_key, status, arrived_at, created_at, atoms) VALUES ('{later}', '{CAR}', '{RUN}', '{TWIN}', 'second', 'open', '{T}', now(), '[]')""")
    assert waits() == ["fault"], "the question is open, whichever visit it was asked on"
    answer("15:00", "declined")
    assert stands(later) == {"fault": "pending"} and waits() == [], "and a no to it puts the repair on the visit that is open now"
    about = "SELECT public.ottoq_question_is_about(approval_id, '2026-05-12T%s:00+00:00') FROM public.ottoq_ops_approvals WHERE requested_at = '2026-05-12 %s+00'"
    assert [db.val(about % x) for x in (("13:20", "13:20"), ("13:20", "15:00"), ("14:05", "13:20"), ("15:00", "15:00"))] == ["t", "f", "f", "t"]


def test_a_run_opens_on_a_depot_that_has_been_at_work(db):
    """0907: forty cars, twelve fast chargers of which two are closed, twenty parking stalls. Six places stay free so that a car can leave its post, so 24 cars are in the depot and ten of them have something to do."""
    db.val(f"""CREATE DOMAIN public.vehicle_state AS text; CREATE DOMAIN public.ocpp_session_status AS text;
               CREATE FUNCTION public.ottoq_effective_target_soc_at(uuid, timestamptz) RETURNS numeric LANGUAGE sql AS 'SELECT 91.0';
               INSERT INTO public.vehicles (id, home_depot_id, category, current_state, current_soc, config) SELECT md5('car' || i)::uuid, '{TWIN}', 'autonomous', 'offline', 50, '{{}}' FROM generate_series(1, 40) i;
               INSERT INTO public.stalls (id, depot_id, stall_code, stall_type, stall_kind, status)
               SELECT md5('stall' || i)::uuid, '{TWIN}', 'S' || i, CASE WHEN i <= 12 THEN 'dcfc' ELSE 'staging' END, CASE WHEN i <= 12 THEN 'charging' WHEN i <= 32 THEN 'staging' ELSE 'inspection' END, 'available' FROM generate_series(1, 36) i""")
    def close_two():
        db.val("UPDATE public.stalls SET status = 'closed' WHERE stall_code IN ('S1', 'S2')")
    def says(share, run=RUN):
        return db.json(f"SELECT jsonb_build_array(public.ottoq_opening_share('{run}', '{TWIN}', {share}), public.ottoq_opening_jobs('{run}', '{TWIN}'))")
    def deal(on):
        _dial(db, "boot_working_depot", on)
        close_two()                                                       # a seed opens every stall again
        db.val(f"SELECT twin.ottoq_sim_seed_fleet('{TWIN}', 5, 3, '{T}')")
        return db.json("SELECT jsonb_object_agg(id, jsonb_build_array(current_state, current_soc, config ? 'svc_step')) FROM public.vehicles")
    close_two()
    assert says(0.1) == [0.1, None], "off: the share that was given, and no limit"
    _dial(db, "boot_working_depot", 1)
    assert says(0.1) == [0.4, 10] and says(0.9) == [0.9, 10], "sixteen cars are out at least, and as many as riders ask for"
    assert says(0.1, REAL) == [0.1, None], "a real depot's cars are where they are"
    _dial(db, "yard_swap_stalls", 0)
    assert says(0.1) == [0.25, 10]
    _dial(db, "yard_swap_stalls", 6)
    db.val(f"UPDATE public.ottoq_sim_runs SET status = 'running' WHERE sim_run_id = '{RUN}'")
    off, on = deal(0), deal(1)
    assert [v[0] for v in off.values()].count("staged_for_departure") == 0, "at 3 AM riders ask for no car, and the whole fleet is in the depot"
    done = [c for c, v in on.items() if v == ["charge_complete_holding", 91, False]]
    leaves = [c for c, v in on.items() if v[0] == "staged_for_departure"]
    dealt = [c for c in on if c not in done and c not in leaves]
    assert (len(leaves), len(done), len(dealt)) == (16, 14, 10)
    assert all(on[c] == off[c] for c in dealt) and min(on[c][1] for c in dealt) < 50, "the ten are dealt as before, low batteries too"
    assert deal(0) == off

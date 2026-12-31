"""scripts/load_committed.py: the database runs a fetched file only when it is the committed one to the byte, and then it does what psql does with the file.

WHY THIS EXISTS. The loader is how 28 draft files can go into the live database without being retyped. If its test for "whole" let a changed text through, or if leaving
out the file's BEGIN and COMMIT changed anything else, the live engine would not be the one that was checked. The network is a table here: net._http_response, filled by the test.
The parts that need a database SKIP where no scratch PostgreSQL is reachable.
"""
import os
import re
import sys
import uuid

import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_step1_drafts_sql as step1  # noqa: E402  (the stand-in engine and the drafts)

sys.path.insert(0, os.path.join(step1.ROOT, "scripts"))
import load_committed as load  # noqa: E402

COMMIT = "0" * 40
built = step1.built


def _file(path):
    with open(path, "rb") as h:
        return h.read()


def test_every_draft_can_be_loaded_and_the_text_to_send_is_short():
    files = [load.described("db/migrations/" + os.path.basename(f), _file(f)) for f in step1.FILES]
    assert [d["name"][:4] for d in files] == [d["n"] for d in files] and len(files) == len(step1.FILES)
    assert max(len(load.load_sql(d, COMMIT)) for d in files) < 1000
    for d in files:
        assert d["rel"] in load.fetch_sql(files, COMMIT) and d["sha"] in load.arrived_sql(files)


@pytest.mark.parametrize("bad", [b"-- migration-name: x\nBEGIN;\nSELECT 1;\n", b"-- migration-name: x\nBEGIN;\nBEGIN;\nCOMMIT;\n", b"-- migration-name: x\nBEGIN;\r\nCOMMIT;\nBEGIN;\nCOMMIT;\n",
                                 b"-- migration-name: x\nBEGIN;\n\\echo hi\nCOMMIT;\n", b"-- migration-name: x\nBEGIN;\nDO $load$ BEGIN END $load$;\nCOMMIT;\n"])
def test_a_file_that_the_loader_could_not_run_as_it_stands_is_refused(bad):
    with pytest.raises(ValueError):
        load.described("db/migrations/9999_x.sql", bad)


def _times_apart(state):
    return {k: re.sub(r'"\d{4}-\d\d-\d\dT[^"]*"', '"a time"', v) for k, v in state.items()}


@pytest.mark.skipif(not step1.base._server_up(), reason="no scratch PostgreSQL reachable (PGHOST or /var/tmp:55432)")
def test_the_database_runs_the_committed_files_and_nothing_else(built, tmp_path):
    name = f"ottoq_load_{os.getpid()}_{uuid.uuid4().hex[:6]}"
    step1._admin(f"CREATE DATABASE {name} TEMPLATE template0")
    d = step1.base.Db(name)
    try:
        rc, err = d.file(step1.STUB)
        assert rc == 0, err
        d.val(f"INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value) VALUES ('run', '{step1.OLD_RUN}', 'recall_implementation_id', 3)")     # as in the fixture it is compared with
        d.val("CREATE SCHEMA net; CREATE TABLE net._http_response (id bigserial PRIMARY KEY, status_code integer, content text)")
        files = [(load.described("db/migrations/" + os.path.basename(f), _file(f)), _file(f).decode("utf-8")) for f in step1.FILES]

        def arrives(text, status=200):
            path = tmp_path / "arrives.sql"
            path.write_text(f"INSERT INTO net._http_response (status_code, content) VALUES ({status}, $arrived${text}$arrived$);", encoding="utf-8")
            rc, err = d.file(str(path))
            assert rc == 0, err

        def run(described):
            path = tmp_path / "load.sql"
            path.write_text(load.load_sql(described, COMMIT), encoding="utf-8")
            return step1._apply(d, str(path))

        # nothing has arrived; then a text cut short, one with a letter more, one of the same size with a letter changed, and the whole one as the body of an error page
        first, text = files[0]
        before = d.json(step1.WHOLE)
        assert "has not arrived whole" in run(first)[1]
        for wrong, status in ((text[:-1], 200), (text + " ", 200), (text.replace("BEGIN;", "BEGIN:", 1), 200), (text, 404)):
            arrives(wrong, status)
            rc, err = run(first)
            assert rc != 0 and "has not arrived whole" in err
        assert d.json(step1.WHOLE) == before, "a refused file ran nothing"
        # every file as it is committed: the same engine as with psql
        for described, text in files:
            arrives(text)
            rc, err = run(described)
            assert rc == 0, f"{described['n']}: {err}"
        assert _times_apart(d.json(step1.WHOLE)) == _times_apart(built[0].json(step1.WHOLE))
        rows = d.json("SELECT jsonb_agg(x.whole) FROM (" + load.arrived_sql([f for f, _ in files]).rstrip().rstrip(";") + ") x")
        assert rows == [True] * len(files)
    finally:
        step1._admin(f"DROP DATABASE IF EXISTS {name} WITH (FORCE)")

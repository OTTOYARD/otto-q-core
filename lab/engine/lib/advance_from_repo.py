#!/usr/bin/env python3
"""Bring a lab database built from a production export up to the engine the repository records as applied.

A production export (lib/export_prod.py) needs a Management API token. A session without one still has the committed
export and every migration file production applied after it. This applies those files, and only those:

  WHICH. Every db/migrations/NNNN_*.sql whose `-- migration-version:` is a ledger timestamp that the lab's own
         supabase_migrations.schema_migrations does not hold. PENDING files are never applied. A file marked
         APPLIED-NO-LEDGER-ROW has no timestamp to compare, so it is assumed to be inside the export and is listed,
         not applied.
  ORDER. By ledger version, the order production applied them in (file numbers and versions disagree in places).
  HOW.   `psql -X -1 -v ON_ERROR_STOP=1 -f FILE`, one transaction a file, the file's own text. A file that applies
         gets its ledger row (statements = the file's text), so running this twice applies nothing the second time.
         A file that fails is reported with its first error and the run STOPS there unless --keep-going, because a
         later file may read what the failed one made.
  CHECKS THAT NEED PRODUCTION'S RUN DATA. A migration file carries its own checks, and some replay a past run to show
         the defect and then the fix ("V3: the probe"). The lab holds no run data, so such a check has nothing to read
         and raises, and the whole file rolls back with it. With --set-aside-checks a file whose FIRST error is its own
         verification raise is run again statement by statement in one transaction: a DO block that raises the file's
         own V message ("0841 V3: ..."), or any DO block its author tagged a verification ($v2$, $v3a$), is rolled back
         to a savepoint and recorded with its message, and everything else must succeed. Only V checks are set aside,
         and every one is listed in the result: read them, because a V check can also fail for a real difference. A precondition (P label), a
         patch's own anchor, or any other error still fails the file: those say the lab's engine is not the engine the
         file was written against. The result is `ok_checks_set_aside`, each set-aside check named with its message.

What this is not: a faithful copy. The export is production's catalog; these files are the repository's record of what
changed since, and anything applied to production without a file is absent. Check the result against production
(the ledger's newest version, a routine count, a function's md5) before quoting a number from it, and say which build a
number came from.

Usage:
  /var/tmp/ottoq_lab_venv/bin/python -I lab/engine/lib/advance_from_repo.py --db ottoq_lab [--skip 0701] [--keep-going]
Nothing here touches production.
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import re
import subprocess
import sys
import time

import psycopg

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sqlsplit import split  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
TS = re.compile(r"^\d{14}$")


def header(path: str) -> tuple[str | None, str | None]:
    v = n = None
    with open(path, encoding="utf-8", errors="replace") as fh:
        for i, line in enumerate(fh):
            m = re.match(r"--\s*migration-version:\s*(\S+)", line)
            if m and v is None:
                v = m.group(1)
            m = re.match(r"--\s*migration-name:\s*(\S+)", line)
            if m and n is None:
                n = m.group(1)
            if (v and n) or i > 80:
                break
    return v, n


def own_check(num: str, message: str) -> bool:
    """A migration's own verification raise: '<its number> V<n>...'. Preconditions (P) and patches are not."""
    return re.match(rf"^\s*{num}[a-z]?\s+V\d", message or "") is not None


def run_setting_checks_aside(dsn: dict, path: str, num: str) -> tuple[bool, list[dict], str | None]:
    """One transaction, statement by statement; a DO block raising the file's own V check is rolled back and recorded."""
    aside: list[dict] = []
    text = open(path, encoding="utf-8", errors="replace").read()
    with psycopg.connect(**dsn, autocommit=False) as c:
        try:
            for stmt, line in split(text):
                bare = re.sub(r"(--[^\n]*\n|\s)+", " ", stmt + "\n").strip().rstrip(";").upper()
                if bare in ("BEGIN", "COMMIT", "START TRANSACTION", "END"):
                    continue
                if stmt.lstrip().startswith("\\"):
                    return False, aside, f"line {line}: a psql meta-command; this file needs psql"
                c.execute("SAVEPOINT s")
                try:
                    c.execute(stmt.encode())
                    c.execute("RELEASE SAVEPOINT s")
                except psycopg.Error as e:
                    msg = (e.diag.message_primary or str(e)) if e.diag else str(e)
                    do = re.match(r"^(?:--[^\n]*\n|\s)*DO\s+\$([A-Za-z0-9_]*)\$", stmt, re.I)
                    # the file's own V raise, or any raise inside a block its author tagged a verification ($v2$)
                    if do is not None and (own_check(num, msg) or re.match(r"^v\d", do.group(1), re.I)):
                        c.execute("ROLLBACK TO SAVEPOINT s")
                        aside.append({"line": line, "message": msg[:400]})
                        continue
                    c.rollback()
                    return False, aside, f"line {line}: {msg[:500]}"
            c.commit()
        except psycopg.Error as e:   # the commit itself
            c.rollback()
            return False, aside, str(e)[:500]
    return True, aside, None


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default=os.environ.get("LAB_DB", "ottoq_lab"))
    ap.add_argument("--host", default=os.environ.get("LAB_HOST", "/var/tmp"))
    ap.add_argument("--port", type=int, default=int(os.environ.get("LAB_PORT", "55433")))
    ap.add_argument("--skip", action="append", default=[], help="a file number to leave out (e.g. 0701), with --why")
    ap.add_argument("--set-aside-checks", action="store_true",
                    help="a file failing on its own V-labelled verification is run again with that check set aside")
    ap.add_argument("--keep-going", action="store_true", help="carry on past a file that fails")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--out", help="write the per-file result here as JSON")
    a = ap.parse_args()
    if not re.match(r"^ottoq_(lab|cap|cur)", a.db):
        raise SystemExit(f"refusing: {a.db} is not a lab database (ottoq_lab*, ottoq_cap_*, ottoq_cur*)")

    conn = psycopg.connect(host=a.host, port=a.port, user="postgres", dbname=a.db, autocommit=True)
    have = {r[0] for r in conn.execute("SELECT version FROM supabase_migrations.schema_migrations")}
    todo, no_row, pending = [], [], []
    for path in sorted(glob.glob(os.path.join(ROOT, "db", "migrations", "[0-9][0-9][0-9][0-9]*_*.sql"))):
        base = os.path.basename(path)
        if "EXAMPLE" in base:
            continue
        v, n = header(path)
        if v and TS.match(v):
            if v not in have:
                todo.append((v, base, path, n))
        elif v == "PENDING":
            pending.append(base[:4])
        else:
            no_row.append(base[:4])
    todo.sort()
    print(f"{a.db}: ledger holds {len(have)} versions; {len(todo)} applied files it lacks; "
          f"{len(pending)} PENDING files left out; {len(no_row)} files with no ledger row assumed inside the export")
    results, stopped = [], False
    for v, base, path, name in todo:
        num = base[:4]
        if num in a.skip:
            results.append({"file": base, "version": v, "result": "skipped"})
            print(f"  skip   {num} {v}")
            continue
        if a.dry_run or stopped:
            results.append({"file": base, "version": v, "result": "not_run"})
            continue
        t0 = time.time()
        p = subprocess.run(["psql", "-X", "-q", "-1", "-v", "ON_ERROR_STOP=1", "-h", a.host, "-p", str(a.port),
                            "-U", "postgres", "-d", a.db, "-f", path], capture_output=True, text=True)
        dt = round(time.time() - t0, 1)
        first = next((ln for ln in p.stderr.splitlines() if "ERROR" in ln or "FATAL" in ln), "")
        aside = None
        if p.returncode != 0 and a.set_aside_checks:
            ok2, aside, err2 = run_setting_checks_aside(
                {"host": a.host, "port": a.port, "user": "postgres", "dbname": a.db}, path, num)
            dt = round(time.time() - t0, 1)
            if not ok2:
                first = f"with its checks set aside: {err2}"
                aside = None
        if p.returncode == 0 or aside is not None:
            conn.execute("INSERT INTO supabase_migrations.schema_migrations (version, name, statements, created_by) "
                         "VALUES (%s, %s, %s, 'lab: advance_from_repo') ON CONFLICT (version) DO NOTHING",
                         (v, name or base[5:-4], [open(path, encoding="utf-8", errors="replace").read()]))
            results.append({"file": base, "version": v, "result": "ok_checks_set_aside" if aside else "ok", "s": dt,
                            **({"set_aside": aside, "first_error": first[:400]} if aside else {})})
            print(f"  ok     {num} {v} {dt}s" + (f"  ({len(aside)} of its own checks set aside: "
                                                 f"{'; '.join(x['message'][:90] for x in aside)})" if aside else ""))
        else:
            err = first or p.stderr[:300]
            results.append({"file": base, "version": v, "result": "failed", "error": err[:600], "s": dt})
            print(f"  FAILED {num} {v}: {err[:300]}")
            stopped = not a.keep_going
    ok = sum(1 for r in results if r["result"].startswith("ok"))
    failed = [r["file"][:4] for r in results if r["result"] == "failed"]
    newest = conn.execute("SELECT max(version) FROM supabase_migrations.schema_migrations").fetchone()[0]
    summary = {"db": a.db, "applied": ok, "failed": failed,
               "checks_set_aside": {r["file"][:4]: [x["message"] for x in r["set_aside"]]
                                    for r in results if r["result"] == "ok_checks_set_aside"}, "skipped": a.skip,
               "not_run": [r["file"][:4] for r in results if r["result"] == "not_run"],
               "pending_left_out": pending, "ledger_newest": newest,
               "routines": conn.execute("SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace "
                                        "WHERE n.nspname IN ('public', 'twin', 'ottoq')").fetchone()[0]}
    print(json.dumps(summary))
    if a.out:
        with open(a.out, "w") as f:
            json.dump({"summary": summary, "files": results}, f, indent=1)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()

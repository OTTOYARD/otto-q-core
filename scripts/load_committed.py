#!/usr/bin/env python3
"""Load committed migration files into the live database byte for byte, without anybody typing or pasting them.

WHY THIS EXISTS. "The SQL that runs must be the SQL in the committed file, unedited" (scripts/APPLYING.md). A set of large files
(0871 to 0898 are 28 files and about 700 kilobytes) is too much to send through a tool call or an editor by hand: a text that is
copied that often gets shortened or changed somewhere. So the database fetches each file itself from this public repository, pinned
to one commit, and runs it only when its size and its sha256 are those of the committed file.

    python3 scripts/load_committed.py COMMIT FIRST LAST OUT_DIR

writes into OUT_DIR
  fetch.sql     asks the database to fetch every file (pg_net: one request a file)
  arrived.sql   says for each file whether it has arrived whole. Run it until every row says true
  NNNN.sql      the text for apply_migration, one a file, under 1,000 characters: it takes the text that arrived, refuses when size or
                sha256 differ, and runs it. Only the file's own BEGIN and COMMIT lines are left out, because the call is the transaction
  names.txt     the name for each apply_migration call (the file's migration-name header)

Commit and push first. The ledger then holds the loader's text, which names the file, the commit and the sha256: say so in the file's
APPLIED footer. Nothing here touches a database.
"""
import glob
import hashlib
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = "https://raw.githubusercontent.com/OTTOYARD/otto-q-core"


def described(rel: str, raw: bytes) -> dict:
    """What the loader must know about a file. It refuses one that it could not run as it stands."""
    text, n = raw.decode("utf-8"), os.path.basename(rel)[:4]
    if len(re.findall(r"^BEGIN;$", text, re.M)) != 1 or len(re.findall(r"^COMMIT;$", text, re.M)) != 1:
        raise ValueError(f"{n}: not exactly one BEGIN; line and one COMMIT; line")
    if "\r" in text or "$load$" in text or re.search(r"^\\", text, re.M):
        raise ValueError(f"{n}: a carriage return, the loader's own quote or a psql command stands in it")
    return dict(n=n, rel=rel, name=re.search(r"^-- migration-name:\s+(\S+)", text, re.M).group(1), sha=hashlib.sha256(raw).hexdigest(), size=len(raw))


def load_sql(d: dict, commit: str) -> str:
    return f"""-- {d['rel']} of commit {commit}, whole and unedited: sha256 {d['sha']}, {d['size']} bytes. Fetched by the database itself; only its own BEGIN and COMMIT are left out, because this call is the transaction.
DO $load$
DECLARE t text;
BEGIN
  SELECT r.content INTO t FROM net._http_response r WHERE r.status_code = 200 AND octet_length(r.content) = {d['size']} AND encode(sha256(convert_to(r.content, 'UTF8')), 'hex') = '{d['sha']}' ORDER BY r.id DESC LIMIT 1;
  IF t IS NULL THEN RAISE EXCEPTION '{d['n']}: the committed file has not arrived whole. Nothing was run'; END IF;
  EXECUTE regexp_replace(regexp_replace(t, '^BEGIN;$', '', 'n'), '^COMMIT;$', '', 'n');
END $load$;
"""


def fetch_sql(files: list, commit: str) -> str:
    rows = ",\n ".join(f"('{d['n']}', '{d['rel']}')" for d in files)
    return f"SELECT f.n, net.http_get(url := '{RAW}/{commit}/' || f.file, timeout_milliseconds := 30000) AS request\n  FROM (VALUES\n {rows}) f(n, file) ORDER BY f.n;\n"


def arrived_sql(files: list) -> str:
    rows = ",\n ".join(f"('{d['n']}', {d['size']}, '{d['sha']}')" for d in files)
    return ("SELECT w.n, EXISTS (SELECT 1 FROM net._http_response r WHERE r.status_code = 200 AND octet_length(r.content) = w.bytes AND encode(sha256(convert_to(r.content, 'UTF8')), 'hex') = w.sha) AS whole\n"
            f"  FROM (VALUES\n {rows}) w(n, bytes, sha) ORDER BY w.n;\n")


def main() -> None:
    commit, first, last, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        sys.exit("name the commit by its full 40 characters")
    files = []
    for path in sorted(glob.glob(os.path.join(ROOT, "db", "migrations", "[0-9][0-9][0-9][0-9]_*.sql"))):
        if first <= int(os.path.basename(path)[:4]) <= last:
            rel = "db/migrations/" + os.path.basename(path)
            raw = subprocess.run(["git", "-C", ROOT, "show", f"{commit}:{rel}"], capture_output=True, check=True).stdout
            with open(path, "rb") as h:
                if h.read() != raw:
                    sys.exit(f"{rel} is not what the commit holds")
            files.append(described(rel, raw))
    if not files:
        sys.exit("no file in that range")
    os.makedirs(out, exist_ok=True)
    texts = {"fetch.sql": fetch_sql(files, commit), "arrived.sql": arrived_sql(files), "names.txt": "".join(f"{d['n']} {d['name']}\n" for d in files)}
    texts.update({f"{d['n']}.sql": load_sql(d, commit) for d in files})
    for name, text in texts.items():
        with open(os.path.join(out, name), "w") as h:
            h.write(text)
    print(f"{len(files)} files, {sum(d['size'] for d in files)} bytes; the longest text to send has {max(len(load_sql(d, commit)) for d in files)} characters")


if __name__ == "__main__":
    main()

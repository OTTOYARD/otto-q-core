#!/usr/bin/env python3
"""Write ../findings/P4.sql, the finding the cockpit's Research feed and its Capacity tab read, from capacity.json. No figure is typed by hand.

The cockpit reads the finding with slug p4-capacity-curve and draws metrics.capacity as it is. This only writes the file. Applying it to
production is a person's step.

Usage: python3 -I capacity_finding.py [--in capacity.json] [--out ../findings/P4.sql]
"""
import argparse
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))


def text(s: str) -> str:
    return "'" + s.replace("'", "''") + "'"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", default=os.path.join(HERE, "capacity.json"))
    ap.add_argument("--out", default=os.path.join(HERE, "..", "findings", "P4.sql"))
    a = ap.parse_args()
    d = json.load(open(a.src))
    held = [k for k in d["days"] if k["largest"]]
    if not held:
        raise SystemExit("no kind of day has a size that passes")
    first = next((k for k in held if k["kind"] == "mild weekday"), held[0])
    at = {z["fleet"]: z for z in first["sizes"]}[first["largest"]]
    site, n = d["site"], first["largest"]
    others = "; ".join(f"{k['kind']} {k['largest']}" + ("" if k["first_that_fails"] else " (the largest size tested)") for k in held if k is not first)
    q = next((x for x in first["chance"] if x["fleet"] == n), None)
    week = d.get("week", {}).get("largest")
    most = max((x["fleet"] for x in d.get("year", {}).get("sizes", []) if x["days_pct"] >= d["pass_pct"]), default=None)      # the size for nearly every day of a year
    title = f"In the twin, the standard depot looks after {n} cars on a {first['kind']}" + (f", and {week} on every day of a mild week" if week else "") + f", with nearly every charge started within {d['standard_min']} minutes"
    summary = (
        f"Simulated days in the lab: production's engine with the lab's planner, minute by minute, and a fast model of the same depot for many days of each size. The depot has {site['posts']} fast chargers, {site['wash_bays']} wash bays and {site['service_bays']} service bays. "
        f"A size passes when at least {d['pass_pct']:g} of 100 charges and washes start within {d['standard_min']} minutes, on at least {d['pass_pct']:g} of 100 days, and no car leaves with work open. "
        f"On a {first['kind']}, {n} cars{'' if first['first_that_fails'] else ' (the largest size tested)'} pass: " + (f"{q['days_pass']} of {q['days']} days in the fast model, and " if q else "")
        + f"{at['days']} day{'s' if at['days'] > 1 else ''} in the full twin with {at['charge_within']:g}% of charges within {d['standard_min']} minutes, {at['avg']:g} minutes on average, {at['max']:g} at most. "
        + (f"One fleet for every day of a mild week: {week} cars. " if week else "")
        + (f"Fewer than one car a day waits longer than {d['standard_min']} minutes up to {first['few']} cars. " if first["few"] else "")
        + (f"Largest size by kind of day: {others}. " if others else "")
        + (f"On at least {d['pass_pct']:g}% of the days of a Nashville year: {most} cars. " if most else "")
        + (f"The two service bays reach their limit at about {d['bays']['largest']} cars, by a calculation of {d['bays']['days']:,} days. " if d.get("bays") and d["bays"].get("largest") else "")
        + "The live depot does not have this planner yet, so it holds fewer cars today. No figure is from a real depot.")
    runs = sorted({x["run"] for k in d["days"] for x in k["levels"]} | {s["run"] for s in d["surge"]})
    body = json.dumps({"capacity": d}, indent=1, ensure_ascii=False)
    if len(title) > 200 or len(summary) > 2000:                                         # the table's own limits
        raise SystemExit(f"title {len(title)} of 200 characters, summary {len(summary)} of 2,000")
    with open(a.out, "w") as f:
        f.write("-- lab/research/findings/P4.sql -- what the research wing would publish to public.ottoq_research_findings (0793) for Phase 4: how many cars the\n"
                "-- standard depot looks after in a day. Written by lab/research/p4_max_throughput/capacity_finding.py from capacity.json. Idempotent: re-running it\n"
                "-- updates the finding in place (keyed by depot and slug). Twin depot only (rule 8). NOT APPLIED: applying it to production is a person's step.\n"
                "INSERT INTO public.ottoq_research_findings\n  (slug, phase, item, kind, status, title, summary, metrics, evidence, run_ids, measured_at)\nVALUES\n"
                f"  ('p4-capacity-curve', 'P4', 'P4.1', 'measurement', 'measured',\n   {text(title)},\n   {text(summary)},\n   {text(body)}::jsonb,\n"
                f"   {text('otto-q-core lab/research/p4_max_throughput: capacity.md, scores.jsonl, surge.jsonl, sweeps/chance.json, sweeps/year.json, sweeps/bays_alone.txt; run_p4.sh plays one day')},\n"
                f"   ARRAY[{', '.join(text(r) for r in runs)}]::text[], {text(d['read_at'])})\n"
                "ON CONFLICT (depot_id, slug) DO UPDATE SET\n  phase = EXCLUDED.phase, item = EXCLUDED.item, kind = EXCLUDED.kind, status = EXCLUDED.status,\n"
                "  title = EXCLUDED.title, summary = EXCLUDED.summary, metrics = EXCLUDED.metrics, evidence = EXCLUDED.evidence,\n"
                "  run_ids = EXCLUDED.run_ids, measured_at = EXCLUDED.measured_at, updated_at = now();\n")
    print(title + "\n" + summary)


if __name__ == "__main__":
    main()

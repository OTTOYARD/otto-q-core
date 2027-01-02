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


def near_the_mark(d: dict, n: int) -> str:
    """How near the mark the size stands, on every mild week that was drawn to judge it."""
    w = d["all_weeks"]
    rows = sorted(w["rows"], key=lambda x: x["fleet"])
    at, under = next(x for x in rows if x["fleet"] == n), [x for x in rows if x["fleet"] < n]
    back = next((x for x in (d.get("easy") or {}).get("rows", []) if x["what"].startswith("a car drives to the riders first")), None)
    over = next((x for x in rows if x["fleet"] > n), None)
    return (f"Over all {w['weeks']} weeks played for it {n} cars hold on {at['held_pct']:g} of 100 {w['day'].capitalize()}s, the hardest day" + (f", and {under[-1]['fleet']} on {under[-1]['held_pct']:g}" if under and not over else "")
            + (f". {over['fleet']} hold on {over['held_pct']:g}: too near the mark to count" if over and over["held_pct"] >= d["pass_pct"] else "") + ". "
            + (f"With the minutes of the drive back to the riders counted, the most is {back['largest']}. " if back and back["largest"] else ""))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", default=os.path.join(HERE, "capacity.json"))
    ap.add_argument("--out", default=os.path.join(HERE, "..", "findings", "P4.sql"))
    a = ap.parse_args()
    d = json.load(open(a.src))
    by = {k["kind"]: k for k in d["days"]}
    mild = by["mild week"]
    n = mild["largest"]
    if not n:
        raise SystemExit("no fleet has passed a mild week in both instruments")
    site, least, minutes = d["site"], f"{d['pass_pct']:g}", d["standard_min"]
    at = {z["fleet"]: z for z in mild["sizes"]}[n]
    q = next(x for x in mild["chance"] if x["fleet"] == n)

    names = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
    played = lambda k: sorted({x["day"] for x in k["levels"] if not x["arm"] and x["fleet"] == k["largest"]}, key=names.index)
    week = "all 7 weekdays, full twin" if len(played(mild)) == 7 else "weekends in the full twin" if played(mild) == list(names[4:]) else f"{at['days']} days in the full twin"

    def season(kind: str, words: str) -> str:
        k = by.get(kind)
        size = k and (k["largest"] or k["holds_in_the_fast_model"])
        return f"{words}: {size} cars in the fast model" + (f", and a {', a '.join(played(k))} in the full twin. " if k["largest"] else ". ") if size else ""
    year = next((x for x in d["year"]["sizes"] if x["fleet"] == n), None)
    never = next((x for x in d.get("planning", {}).get("steps", []) if x["what"].startswith("Each car comes home at 15% battery")), None)
    off, early = d.get("range"), d.get("early_calls")
    promise, plan, margin = d.get("promise") or {}, d.get("plan_with") or {}, (d.get("margin") or {}).get("fleet")
    if not promise.get("fleet") or not plan.get("fleet") or not margin:
        raise SystemExit("no size to promise in capacity.json: play sweep.py range, cases, edge and wear first")
    low = [x for x in d["margin"]["checks"] if x["largest"] < n and "both" not in x["if"]]      # the small errors that are enough to lower it
    if not d.get("all_weeks"):
        raise SystemExit("no word on how near the mark the size stands: play sweep.py all_weeks first")
    y = d.get("all_year") or {}
    if not y.get("size"):
        raise SystemExit("no size for the whole year in capacity.json: play sweep.py year, year_plan and year_sure first")
    whole_year = next(x for x in y["rows"] if x["fleet"] == y["size"])
    title = f"In simulation, one standard depot looks after {y['size']} robotaxis all year round, and up to {n} in a mild week ({week}): {least} in 100 charges start within {minutes} minutes"
    summary = (
        f"Simulated days: production's engine with its planner on (the full twin), and a fast model for whole weeks. {site['posts']} fast chargers, {site['wash_bays']} wash bays, {site['service_bays']} service bays. "
        f"A day holds when at least {least} of 100 charges and washes start within {minutes} minutes of when the car is at the depot and free for them (the drive home comes before that; a wash that falls due on the road waits for the next visit), riders get at least 97% of the car-hours they ask for (up to 90% of the fleet; in the cold, 97% of what the same cars would give with a charger each), and no car runs flat. A fleet holds when each day of the week does so {least} times in 100. "
        f"One fleet for the whole year, as a contract needs it: {y['size']} cars miss on {whole_year['as_it_is']['missed']:.0f} days a year as the rules are, and on {whole_year['with_plan']['missed']:.0f} with a plan for freezing days, proposed and not agreed ({y['years']} years, fast model). "
        f"In a mild week {n} cars hold: {q['days_pass']:,} of {q['days']:,} days in the fast model, and {at['days']} day{'s' if at['days'] > 1 else ''} in the full twin with {at['charge_within']:g}% of charges within {minutes} minutes, {at['avg']:g} minutes on average, {at['max']:g} at most. "
        + (f"{mild['first_that_fails']} cars do not. " if mild["first_that_fails"] else "")
        + near_the_mark(d, n) + ("It is " + ", and ".join(f"{k} too if " + " or ".join(x["if"] for x in low if x["largest"] == k) for k in sorted({x["largest"] for x in low}, reverse=True)) + ". " if low else "")
        + f"With {len(off['inputs'])} unmeasured inputs off at once in mild weather, {plan['fleet']} cars hold in {plan['cases']} of {plan['of']} cases, and {promise['fleet']} in {'all ' if promise['cases'] == promise['of'] else ''}{promise['cases']}. "
        + season("July week", "A week in July") + season("January week", "A week in January")
        + (f"Kept all year, {n} cars would hold on {year['days_pct']:g}% of the days. " if year else "")
        + "A car that only needs a charge comes home between 15 and 20% battery" + (f": {round(early['week_pct'] / 10)} in 10 of them early, before a rush, the others at 15%" if early else "") + ". "
        + (f"With calls at 15% only it is {never['largest']} cars. " if never and never["largest"] else "")
        + (f"The two service bays reach their limit at about {d['bays']['largest']} cars, on a Saturday alone at {d['bays']['saturday']['largest']} (calculated). " if d.get("bays") and d["bays"].get("largest") else "")
        + "The live twin has had this planner since 2027-01-02, switched off, and would not reach this number today. OTTO-Q has never run a real depot.")
    runs = sorted({x["run"] for k in d["days"] for x in k["levels"]} | {s["run"] for s in d["surge"]} | {o["run"] for o in d["outage"]} | {x["run"] for x in d.get("other_air", [])})
    body = json.dumps({"capacity": d}, indent=1, ensure_ascii=False)
    if len(title) > 200 or len(summary) > 2000:                                         # the table's own limits
        raise SystemExit(f"title {len(title)} of 200 characters, summary {len(summary)} of 2,000")
    with open(a.out, "w") as f:
        f.write("-- lab/research/findings/P4.sql -- what the research wing would publish to public.ottoq_research_findings (0793) for Phase 4: how many cars the\n"
                "-- standard depot looks after. Written by lab/research/p4_max_throughput/capacity_finding.py from capacity.json. Idempotent: re-running it\n"
                "-- updates the finding in place (keyed by depot and slug). Twin depot only (rule 8). NOT APPLIED: applying it to production is a person's step.\n"
                "INSERT INTO public.ottoq_research_findings\n  (slug, phase, item, kind, status, title, summary, metrics, evidence, run_ids, measured_at)\nVALUES\n"
                f"  ('p4-capacity-curve', 'P4', 'P4.1', 'measurement', 'measured',\n   {text(title)},\n   {text(summary)},\n   {text(body)}::jsonb,\n"
                f"   {text('otto-q-core lab/research/p4_max_throughput: capacity.md, scores.jsonl, surge.jsonl, outage.jsonl, both.json and, in sweeps/, weeks, limit, all_weeks, returns, year, edge, wear, cases, kind, policy, inputs (.json) and bays_alone.txt; run_p4.sh plays one day or one weekend')},\n"
                f"   ARRAY[{', '.join(text(r) for r in runs)}]::text[], {text(d['read_at'])})\n"
                "ON CONFLICT (depot_id, slug) DO UPDATE SET\n  phase = EXCLUDED.phase, item = EXCLUDED.item, kind = EXCLUDED.kind, status = EXCLUDED.status,\n"
                "  title = EXCLUDED.title, summary = EXCLUDED.summary, metrics = EXCLUDED.metrics, evidence = EXCLUDED.evidence,\n"
                "  run_ids = EXCLUDED.run_ids, measured_at = EXCLUDED.measured_at, updated_at = now();\n")
    print(title + "\n" + summary)


if __name__ == "__main__":
    main()

"""C9 tests — the ladder, the swap proof, the event contract, the refusal path.

    python3 recall/test_recall.py
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
#: the repo root, for the db/fn_current capture check below
ROOT = Path(__file__).resolve().parents[1]
from recall_decision import (STANDING_RULES, AssetState, FixedWindowRecall,
                             NaiveThresholdRecall, RecallEventLog, SiteForecast,
                             WorkSideSignals, make_recall, run_recall_cycle)

SITE = SiteForecast(sim_min_now=600, eta_min=12, free_capable_points=4,
                    inbound_assets=2)
WORK = WorkSideSignals(mission_active=True)
BASE = dict(asset_id="V-01", soc_pct=80, reserve_soc_pct=10,
            deploy_floor_pct=35, home_site="site_alpha")


def A(**kw):
    return AssetState(**{**BASE, **kw})


def test_ladder():
    n = NaiveThresholdRecall()
    # rung 0: reserve + burn guard (0.25 * (12+30) = 10.5 -> threshold 20.5)
    assert n.decide(A(soc_pct=20), WORK, SITE).trigger == "critical_reserve"
    # rung order: a safety fault on a low-SoC asset still reports the reserve
    # rung first (top-down, first hit wins — as live)
    assert n.decide(A(soc_pct=20, worst_fault_rank=0), WORK, SITE).trigger == "critical_reserve"
    assert n.decide(A(worst_fault_rank=0), WORK, SITE).trigger == "fault_safety_critical"
    assert n.decide(A(worst_fault_rank=1), WORK, SITE).trigger == "fault_major"
    assert n.decide(A(open_fault_count=3), WORK, SITE).trigger == "fault_major"
    assert n.decide(A(soc_pct=24), WORK, SITE).trigger == "low_soc_reserve"
    assert n.decide(A(comms_age_min=95), WORK, SITE).trigger == "comms_stale"
    assert n.decide(A(km_since_pm=8001), WORK, SITE).trigger == "service_interval_due"
    got = n.decide(A(hours_since_calibration=260), WORK, SITE)
    assert got.trigger == "service_interval_due" and "adas_calibration" in got.service_bundle
    assert n.decide(A(soil_index=0.4), WORK, SITE).trigger == "sensor_soil"
    assert not n.decide(A(), WORK, SITE).recall
    # routine rungs sit behind the contention gate; urgent rungs do not
    congested = SiteForecast(sim_min_now=600, eta_min=12, free_capable_points=0,
                             inbound_assets=9, congestion_wait_min=60)
    assert not n.decide(A(km_since_pm=8001), WORK, congested).recall
    assert n.decide(A(soc_pct=24), WORK, congested).trigger == "low_soc_reserve"
    # every issued recall names a target site, a bundle, and a ready time
    r = n.decide(A(soc_pct=24), WORK, SITE)
    assert r.target_site == "site_alpha" and r.service_bundle and r.target_ready_time
    assert r.service_bundle == ("dc_fast_charge",)   # <55 -> DCFC
    print("ladder: OK")


def test_the_rules_of_december():
    """CLAUDE.md rule 9, 2026-12-30 and 31. That the engine's ladder gives the same
    answers is asked in tests/test_step1_drafts_sql.py, which has a database."""
    off, on = NaiveThresholdRecall(), NaiveThresholdRecall(STANDING_RULES)
    busy = SiteForecast(sim_min_now=600, eta_min=2, free_capable_points=0, inbound_assets=9, congestion_wait_min=60)
    near = SiteForecast(sim_min_now=600, eta_min=2, free_capable_points=1, inbound_assets=0, spare_charge_points=1)
    off.cfg["horizon_min"] = on.cfg["horizon_min"] = 1.0            # a short beat: the guard of rung 0 is 0.75 of a point
    said = lambda impl, site=busy, **kw: impl.decide(A(**kw), WORK, site).trigger
    # one open fault calls, however small and however busy the site is, and nobody may refuse
    assert said(off, open_fault_count=1, worst_fault_rank=2) is None
    assert said(on, open_fault_count=1, worst_fault_rank=2) == "fault_major"
    assert said(on, open_fault_count=1, worst_fault_rank=2, faults_need_a_bay=False) == "fault_at_post"
    assert on.decide(A(open_fault_count=1), WORK, busy).deferrable is False
    # the battery: at 15 at once, from 20 down while a charge point stands open for it, above 20 never for a charge alone
    assert [said(on, soc_pct=s) for s in (15, 15.1, 20)] == ["low_soc_reserve", None, None]
    assert [said(on, near, soc_pct=s) for s in (15, 15.1, 20, 20.1, 24)] == ["low_soc_reserve"] * 3 + [None, None]
    assert said(off, soc_pct=24) == "low_soc_reserve", "before: the reserve of 10 and its margin of 15"
    # the owner's own level is that level and no other, unless the owner names an early one too. Never under the reserve
    assert [said(on, near, soc_pct=s, recall_soc_pct=30) for s in (30, 31)] == ["low_soc_reserve", None]
    assert [said(on, near, soc_pct=s, recall_soc_pct=12) for s in (12, 13, 20)] == ["low_soc_reserve", None, None]
    assert [said(on, near, soc_pct=s, recall_soc_pct=12, recall_early_soc_pct=40) for s in (40, 41)] == ["low_soc_reserve", None]
    assert on.battery_window(A(reserve_soc_pct=25)) == (25, 25) and off.battery_window(A()) is None
    # a confirmed mess and sensors that are due call at once, a busy site or not
    assert said(off, user_flag_due=True) == said(on, user_flag_due=True) == "rider_flag_cleaning"
    assert (said(off, soil_index=0.35), said(on, soil_index=0.35), said(on, soil_index=0.34)) == (None, "sensor_soil", None)
    print("rules of 2026-12-30 and 31: OK")


def test_swap_zero_call_site_changes():
    # THE call site, written once; only the config differs between runs.
    def cycle(config, asset):
        impl = make_recall(config)
        log = RecallEventLog(sim_run_id="test-run")
        out = run_recall_cycle(impl, log, asset, WORK, SITE,
                               work_side_accepts=lambda o: True,
                               resolve=lambda *_: None)
        return impl.name, out, log

    name1, out1, log1 = cycle({"implementation": "naive_threshold_v1"}, A(soc_pct=24))
    name2, out2, log2 = cycle({"implementation": "fixed_window_dummy",
                               "from_min": 500, "to_min": 700}, A(soc_pct=24))
    assert (name1, out1.trigger) == ("naive_threshold_v1", "low_soc_reserve")
    assert (name2, out2.trigger) == ("fixed_window_dummy", "fixed_window")
    assert log1.records[0]["payload"]["implementation"] == "naive_threshold_v1"
    assert log2.records[0]["payload"]["implementation"] == "fixed_window_dummy"
    print("swap proof: OK (identical call site, config-only switch)")


def test_event_contract():
    impl = NaiveThresholdRecall()
    log = RecallEventLog(sim_run_id="test-run")
    run_recall_cycle(impl, log, A(soc_pct=24), WORK, SITE,
                     work_side_accepts=lambda o: True, resolve=lambda *_: None)
    assert len(log.records) == 1
    rec = log.records[0]
    assert rec["event_type"] == "recall_issued"          # 0045 §4 vocabulary
    assert rec["payload"]["implementation"] == "naive_threshold_v1"
    assert rec["payload"]["inputs"]["asset"]["soc_pct"] == 24   # inputs snapshot
    assert rec["payload"]["decision"]["trigger"] == "low_soc_reserve"
    assert rec["content_hash"]
    # a no-recall decision emits nothing (stay-deployed is not an event)
    run_recall_cycle(impl, log, A(), WORK, SITE,
                     work_side_accepts=lambda o: True, resolve=lambda *_: None)
    assert len(log.records) == 1
    print("event contract: OK")


def test_refusal_is_first_class():
    impl = NaiveThresholdRecall()
    log = RecallEventLog(sim_run_id="test-run")
    resolves = []
    out = run_recall_cycle(
        impl, log, A(km_since_pm=8001),
        WorkSideSignals(mission_active=True, mission_min_remaining=90), SITE,
        work_side_accepts=lambda o: o.urgency in ("critical", "urgent"),
        resolve=lambda kind, ctx: resolves.append((kind, ctx)))
    assert not out.recall and out.trigger == "work_side_refusal"
    assert log.records[0]["event_type"] == "recall_refused"
    assert resolves == [("recall_refused",
                         {"asset_id": "V-01", "retry_after_min": 90})]
    # …but a critical recall is never refusable by this work side
    out2 = run_recall_cycle(
        impl, log, A(soc_pct=20),
        WorkSideSignals(mission_active=True, mission_min_remaining=90), SITE,
        work_side_accepts=lambda o: o.urgency in ("critical", "urgent"),
        resolve=lambda *_: None)
    assert out2.recall and log.records[-1]["event_type"] == "recall_issued"
    print("refusal path: OK (first-class event + re-solve hook, never an error)")


def test_the_captured_evaluator_matches_the_hash_its_header_pins():
    """A capture whose header hash no longer describes its body is a lie with a
    checksum on it, which is worse than no capture at all.

    `db/fn_current/*.sql` files are `pg_get_functiondef` output with a two-line
    provenance header. The header pins the md5 the body had at capture; the md5
    is over the BODY only — every `--` line stripped, the rest rstripped with one
    trailing newline, which is exactly what the catalog returns. Edit the body
    (or paste a newer definition under the old header) and the two diverge.

    This guard exists because the prose around this capture had already drifted
    once: migration 0206 copied the rung ladder out to
    `ottoq_recall_naive_threshold_v1` and left a dispatcher at
    `ottoq_evaluate_return_need`, and `recall_decision.py` went on calling the
    capture "the live public.ottoq_evaluate_return_need" for two migrations. The
    BODY never moved, so nothing mechanical could have caught it. Since 2027-01-02
    each of the two live functions has a capture of its own, and the body from
    before 0206 is kept as history under `….before_0206.sql`. This test makes sure
    that no header can drift from the body it describes.

    The kernel reads no database (doctrine 7), so this is a file-vs-file check.
    The body-vs-catalog half is the migration protocol's job, and 0206 did it:
    its md5 pin table records `0c463ada -> 53018872`.
    """
    import hashlib
    fn_dir = ROOT / "db" / "fn_current"
    captures = sorted(fn_dir.glob("*.sql"))
    assert captures, f"no captures under {fn_dir} — this guard would pass vacuously"
    bad = []
    for path in captures:
        text = path.read_text()
        pinned = [l.split(":", 1)[1].strip() for l in text.split("\n")
                  if l.startswith("-- md5 at capture:")]
        if len(pinned) != 1:
            bad.append(f"{path.name}: {len(pinned)} '-- md5 at capture:' lines, want exactly 1")
            continue
        #: strip ONLY the leading header block. An earlier version of this guard
        #: dropped every `--` line in the file and reported two captures as
        #: drifted; both were fine, and their function BODIES contain SQL
        #: comments — which pg_get_functiondef returns and the md5 covers.
        lines = text.split("\n")
        i = 0
        while i < len(lines) and lines[i].startswith("--"):
            i += 1
        body = "\n".join(lines[i:]).rstrip("\n") + "\n"
        actual = hashlib.md5(body.encode()).hexdigest()
        if actual != pinned[0]:
            bad.append(f"{path.name}: header pins {pinned[0]}, body is {actual}")
    assert not bad, bad
    print(f"captures: OK ({len(captures)} pinned, each header hash matches its body)")


if __name__ == "__main__":
    test_ladder()
    test_the_rules_of_december()
    test_swap_zero_call_site_changes()
    test_event_contract()
    test_refusal_is_first_class()
    test_the_captured_evaluator_matches_the_hash_its_header_pins()
    print("all recall tests passed")

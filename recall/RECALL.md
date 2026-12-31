# RECALL.md — the Recall Decision primitive

**Run 3, Phase C9 deliverable.** 2026-08-19. Code: `recall/recall_decision.py`,
tests: `recall/test_recall.py` (all passing).

> **2026-12-30: the ladder described here is behind the rule base.** CLAUDE.md rule 9 says since that evening that any
> open fault calls its car home (the ladder waits for a third small code), that a scheduled wash calls no car (rung 7
> does, and so does the wash day in the night waves), and that a confirmed mess or dirty sensors call it however busy the
> depot is. **Since 2026-12-31 it also says when a car comes home for a charge: between 15 and 20% battery, or at the
> percentage that its owner names.** Rung 3 calls at the car's own reserve plus a margin, 40 to 50% in the live twin. The
> lab plays the rule base (`lab/research/p4_max_throughput`, rules 12), and drafts `0871` to `0897` write it for the
> engine, every switch off. The live ladder, `recall_decision.py` and its parity test change together, when the engine
> does. Until then this page says what runs.

## The interface (CLAUDE.md 2.7, verbatim)

```ts
interface RecallDecision {
  decide(
    asset: AssetState,      // SoC/fuel, faults, component hours, payload
    work: WorkSideSignals,  // mission status, demand forecast, release windows
    site: SiteForecast      // predicted congestion, price windows, availability
  ): { recall_time; target_site; service_bundle: Operation[]; target_ready_time }
}
```

This is the **single interface** between OTTO-Q and every work-side system —
the pit-lane boundary. Work-side systems own the mission; OTTO-Q owns the asset
from recall until ready-for-work. The inputs are sector-free (kernel purity: a
mining pack and a vertiport pack consume the same three structs unchanged).

## The two implementations

| Name | What it is | Why it exists |
|---|---|---|
| `naive_threshold_v1` | **Deliberately naive.** The rung ladder now live as `public.ottoq_recall_naive_threshold_v1` (md5 `cd3ffc2a…`; it WAS `public.ottoq_evaluate_return_need` until migration 0206, md5 `0c463ada…`, which is the body captured in `db/fn_current/`) as fixed thresholds, top-down, first hit wins: critical_reserve → fault_safety_critical → fault_major → low_soc_reserve → comms_stale → (behind the contention gate) service_interval_due → sensor_soil → wash_cadence. No forecasting, no cost model, no learning. | So the interface is real on day one and every smarter successor has a baseline to beat on the same ledger. |
| `fixed_window_dummy` | Recalls everything inside a fixed window. Not a policy anyone should run. | The **swap proof**: demonstrates config-swappability with zero call-site changes. |

### Where the ladder lives, and where the wrapper lives

Migration 0206 split one function into two, and any note citing the old name is
now pointing at the wrong one:

| live function | md5 | what it is |
|---|---|---|
| `public.ottoq_recall_naive_threshold_v1` | `cd3ffc2a…` | the rung ladder itself |
| `public.ottoq_evaluate_return_need` | `53018872…` | the wrapper: reads `recall_implementation_id` from the run's policy, `EXECUTE`s whichever evaluator `ottoq_recall_implementations` names for it, and writes the row to `ottoq_recall_decisions` with its content hash |

`db/fn_current/public.ottoq_evaluate_return_need.sql` holds the **pre-0206**
body, md5 `0c463ada…`. It is still byte-exact for the ladder — renaming the live
`ottoq_recall_naive_threshold_v1` back to `ottoq_evaluate_return_need` md5s to
`0c463ada…`, and the name occurs exactly once in the definition, so the rename is
the whole difference — but it sits under a name that now belongs to the wrapper.
The capture's header says so, and `recall/test_recall.py` refuses a capture whose
header hash and body have drifted apart.

**Swapping is a config change, never a code change:**
`make_recall({"implementation": "naive_threshold_v1"})` vs
`make_recall({"implementation": "fixed_window_dummy", …})` — the call site
(`run_recall_cycle`) is byte-identical for both (proven in
`test_swap_zero_call_site_changes`).

## The event contract — no silent decisions

Every issued or refused recall emits exactly one record shaped for the runs
machinery, using the event types **registered by migration 0045 §4**
(`recall_issued`, `recall_refused`): implementation name, full inputs snapshot
(asset/work/site), the decision, a content hash, keyed by `sim_run_id` and
sim-minute. A stay-deployed evaluation emits nothing (it is not an event).
In production these rows insert into `ottoq_events`; offline they are the
committed record. This is the same "no number without a run ID" machinery every
other decision already lands in.

## Work-side refusal — first-class, never an error

`run_recall_cycle` puts every non-critical recall to the work side
(`work_side_accepts`). A refusal (mission overrun):

1. emits `recall_refused` with the refusal reason and the full snapshot,
2. invokes the re-solve hook (rolling re-solve with previous-feasible
   retention — the site is never without a schedule),
3. returns a no-recall outcome tagged `work_side_refusal`.

It never raises. The C8 scenario `work_side_recall_refusal`
(`sites/site_alpha/`) exercises the downstream consequence: refused assets
return 90 min late and re-enter the queue with immediate urgency
(`policy_otto_q_asis` orders refused-recall returns first).

### And now in the database too, which it was not until 0211/0212

Everything above described the kernel. In the engine, the work side had no
voice at all: `twin.ottoq_sim_advance_deployed_telemetry` is the only consumer
of a recall decision in the tick, and it went straight from `should_return` into
the return handshake — ETA, `ottoq_book_appointment`, `status = 'returning'`.
Nothing asked. `recall_refused` had been in `ottoq_event_types_catalog` since
migration 0045 on 2026-08-19, described as "first-class, triggers re-solve
(C9)", and had been emitted **zero times**. So had `recall_issued`,
`move_start`, `move_end` and `touch_event`.

| | kernel (`recall/`) | engine (0211 + 0212) |
|---|---|---|
| the seam | `work_side_accepts` callback | `public.ottoq_work_side_accepts` |
| the ledger | `RecallEventLog.records` | `public.ottoq_recall_refusals`, append-only |
| the event | `recall_refused` in the log | `recall_refused` in `ottoq_events` |
| re-solve | the `resolve` hook | `v_should_return := false`; the asset stays deployed and the next tick decides again |
| refusability | critical recalls are not refusable | non-deferrable recalls are not refusable |

The re-solve is the part worth reading twice. It needed no new machinery: the
tick already had a branch for "a deferrable need with no free stall keeps the
car deployed and earning, retrying next tick". A refusal joins that branch. The
site is never without a schedule because it never lost one.

**A refusal is drawn from the run's CRN stream** (`ottoq_crn_draw`), never from
`random()`, at `work_side_recall_refusal_rate` — default 0, so the work side
never refuses unless a run asks. Proved on grid_smoke/424242/6t: at rate 0 all
eight canon hashes reproduced the pre-change baseline exactly; at rate 1.0 the
pair still PASSED with both arms byte-identical while `h_evt`, `h_bkg`, `h_dec`
and `h_rcl` all moved. Identical arms mean the refusal is reproducible; moved
hashes mean it reached the schedule instead of being recorded and ignored.
Either half alone would have proved nothing. `db/checks/0122` holds the queries.

## Lineage and forward path

The concept predates this phase (`early_recall_log`); this formalizes it. The
naive ladder's thresholds mirror the live policy keys
(`p99_burn_pct_per_min`, `reserve_margin_pct`, `dtc_debt_threshold`, …) so the
Python primitive and the SQL cursor agree on vocabulary. Successor
implementations (forecast-aware, price-window-aware, demand-shaped) register in
`IMPLEMENTATIONS` and are adopted by config — the ledger decides whether they
earn the switch.

# CLAUDE.md — OTTO-Q BUILD TRACK MASTER BRIEF

Commit this file at the root of the canonical repo. Claude Code loads a root CLAUDE.md automatically every session — nothing to attach. Chase starts a session with one command: **"Run 1"**, **"Run 2"**, **"Run 3"**, or **"Run 4"**. The agent reads Parts 1–3 fully, then executes only the named run.

**Ground truth note:** Part 3 was verified against the live Supabase Management API on 2026-08-18 and against the Hermes agent's own credential attestation. It supersedes any older audit, memory, README, or AGENTS.md that describes OTTO-Q as "a threshold engine with cuOpt as a comment" — that description is stale, and AGENTS.md is known to mislabel the databases (Part 3). The standing instruction that follows: **verify, consolidate, extend — never rebuild what exists.**

## RUN INDEX

| Run | Name | Phases | Gate |
|-----|------|--------|------|
| 1 | MAP | C1 Topology → C2 Moat & Modularity | none — run first |
| 2 | CORE | C3 Schema → C4 Solver Truth → C5 Policies → C6 KPIs | Run 1 complete |
| 3 | PROVE | C7 Twin Hardening → C8 Site Alpha → C9 Recall | Run 2 complete |
| 4 | EDGE | C10 Adapters → C11 Conformance | Run 3 complete; C10 needs docs/research/H1; C11 verdict needs H2 + H3 |

---

# PART 1 — OPERATING RULES

These override any default behavior.

**1. Execute only the named run, phase by phase, in order.** Do not start other runs. If a phase requires an artifact from an earlier run that does not exist, stop and say so.

**2. Resumability contract.** On starting a run, first check which phase deliverables already exist in the repo (each phase names its deliverable). Resume after the last completed phase — never redo completed work. **Commit at the end of every phase** with message `run<N>/<phase-id>: <deliverable>` so a dead session costs one phase, not a run.

**3. THE RESEARCH FIREWALL — amended 2026-09-08.** Chase granted direct web access
in session on 2026-09-08 ("Search the web! You have my full permission"). The
firewall is therefore **a provenance rule, not an access rule**, and what it always
protected still holds: *every external fact in this repo carries a source and a date.*

   - **Hermes remains the primary channel and the default.** It produces better
     provenance than ad-hoc searching — see `docs/research/answers/R-12`, which
     answered five questions against NVIDIA's own docs with a version baseline and
     a URL per claim. File a request when the question is broad, when it needs a
     survey, or when it is not blocking.
   - **Direct search is for verification and for narrow, blocking questions** — in
     particular for checking an unsourced claim, whoever made it. `SOLVER_STATE.md`
     §10.2 exists because R-12's one unsourced sentence turned out to be materially
     incomplete, and only a direct check found that.
   - **Anything found by direct search is recorded exactly as a Hermes deliverable
     would be**: the claim, the version or date it applies to, and the source URL.
     A fact without a URL is not a fact, no matter who fetched it.
   - **Never guess silently.** Unchanged, and the whole point.

   **RE-AFFIRMED AND SHARPENED 2026-09-19, in Chase's words, because the agent side of
   this rule kept getting re-litigated from scratch every session.** Two different
   permissions live here and they are NOT the same permission:

   - **WEB SEARCH IS STANDING AND OPEN. Do not ask.** *"You can always do web search
     if needed. Make sure you save that and that doesn't get lost. I don't want you to
     feel like you're on an island with our own information. If you ever need to go
     search for external sources, you can do that on the web."* So: no permission
     request, no "should I look this up", no reasoning from memory about a versioned
     external fact when the answer is one fetch away. The provenance rule above is the
     only condition — claim, version/date, URL.
   - **RESEARCH *AGENTS* STILL STOP FIRST.** *"Maintain the same posture with research
     agents. If needed, you have to let me know first, stop building, and we can
     discuss what it will be needed for and if it's necessary, or if it's more
     important just to test and build line by line."* Fanning out subagents for
     research is what burns token budget, so it is an explicit ask-first action every
     time. Note the asymmetry: **fanning out to BUILD is allowed** (*"If you need to
     fan out and build, do that"*) — it is deep *research* with agents that stops.

   The distinction to hold: one search is free, twelve agents reading the internet is a
   budget decision that belongs to Chase.

When information is missing:
   - Write `docs/research/requests/R-<n>-<slug>.md` with precise, answerable questions (field names, units, versions — never "tell me about X") and commit it. Hermes polls that folder at the start of its sessions.
   - Then proceed with labeled assumptions (`ASSUMPTION — pending R-<n>`) or park the step and continue the run.
   - If a needed H-file exists only in an unmerged PR, say so and pause that phase.
   - Never guess silently. Never browse.

**4. Token discipline, including subagents.** Read only what the phase needs; no drive-by refactors, no speculative abstractions. You MAY spawn parallel subagents **only** for genuinely independent, read-heavy enumeration (e.g., per-repo scans in C1) — never for build or migration phases, and never more than needed. Subagents multiply cost; the default is sequential.

**5. Verify, consolidate, extend.** Before building anything, check whether it exists — in the repo AND in the otto-q-core database (Part 3). Duplicating an existing capability is a failure. Wrapping, formalizing, and extending an existing capability is the job.

**6. Standing product rules:**
   - **cuOpt claims must be ledger-backed.** cuOpt is live (Part 3); `cuopt_invocation_log` exists precisely to make "never invoked" distinguishable from "invoked N times, abstained M." Any cuOpt statement — docs, decks, comments — is quantified from that ledger. Unquantified claims are forbidden in both directions.
     **CORRECTION 2026-09-14 (`db/checks/0220`), and this one is the rule catching its own rule.** Every cuOpt figure this file has carried — **255**, then **12,478**, then **15,346** — is a count of ROWS IN `cuopt_invocation_log`, and that is not a count of invocations. Measured today: the table holds **20,533 rows**, of which **19,995 are `stage='sql_gate'`** — the gate recording that it declined to call anything — and **538 are `stage='edge'`**. Rows carrying an `http_status`, i.e. an actual call to the NVIDIA endpoint, number **16**, for the whole life of the engine. Those 16 calls returned **136 proposals**. The last one was **2026-08-30 04:36:02 UTC**, silent for **15 days**. The row count is still climbing — 2,249 gate rows in the last two days — so a reader who equates rows with invocations concludes cuOpt is busier than ever while it has not placed a call in over two weeks. (This agrees with `SOLVER_STATE.md` §9, which derived 16 calls / 136 proposals; what is new is that the rows grew by ~5,000 since and the calls did not move.)
     **The honest sentence, which is the only one to quote:** *"cuOpt was called sixteen times in this engine's life, returned 136 proposals, and has not been called since 2026-08-30. The 20,533-row ledger is 19,995 gate refusals and 538 edge rows — it measures the gate, not the solver."*
     **CORRECTION 2026-09-14 (`db/checks/0231`) — THE SENTENCE ABOVE IS NO LONGER SAFE TO QUOTE, and the phrase that fails is "in this engine's life."** The ledger it counts is not a permanent record. Measured: `cuopt_invocation_log` is registered in `ottoq_run_scope_registry` with **class `engine`** — "run-scoped working data; must not outlive its run" — and `ottoq_purge_prior_runs` deletes every `class='engine'` table by **registry lookup with dynamic SQL**, never by name (the string `cuopt` does not occur in its source). Its live caller is `ottoq_start_demo_run`. So every demo run deletes prior runs' cuOpt rows.
     **The table's own COMMENT asserts the opposite** — *"Deliberately NOT named ottoq\* so `ottoq_purge_prior_runs` cannot delete prior-run evidence"* — a naming convention relied upon to defeat a mechanism that does not read names. It has never worked. (Note the nightly job is NOT the deleter: cron 625 runs `ottoq_retention_purge_runs`, whose allowlist holds 7 tables and not this one.)
     The damage, measured: `n_tup_ins` **48,897** against `n_tup_del` **63,755**; `max(invocation_id)` 48,897 with **28,262 allocated ids absent**; and the decisive independent witness — the earliest surviving `called_at` is **2026-08-02**, while sibling table `ottoq_cuopt_fire_log` still holds firings from **2026-07-18**, fifteen days earlier. (28,262 is ids absent, not rows deleted: `nextval` is non-transactional and `cuopt_log_gate`'s INSERT sits in an exception handler, so an aborted insert burns an id too. `n_tup_del` is what proves the deletion.)
     **SAY INSTEAD:** *"Sixteen calls to the NVIDIA endpoint survive in the invocation ledger, the last on 2026-08-30. The true lifetime count is at least sixteen and is not recoverable from this table — it is registered as run-scoped engine data and the demo-run purge has deleted from it, leaving 28,262 allocated ids absent and no surviving row older than 2026-08-02, while `ottoq_cuopt_fire_log` still holds firings from 2026-07-18."*
     **CORRECTION 2026-09-19 (`db/checks/0247`, fixed by `0340`/`0341`) — THE SENTENCE ABOVE IS NOW WRONG BY 499 CALLS, IN THE DIRECTION THAT UNDERSTATES US, AND cuOpt IS NOT DARK.** Measured today: `cuopt_invocation_log` holds **27,340 rows of which 515 carry an `http_status`**, and that column is set only from `nvidiaStatuses` in `ottoq-cuopt-propose`, so each one is a real call to `optimize.api.nvidia.com`. All 515 returned 200. **507 answered with `source='cuopt'` for 2,738 proposals**; 8 returned `solved_but_zero_proposals`. The most recent call is **2026-09-17 12:42:07 UTC**, not 2026-08-30 — the endpoint came back to life on 2026-09-16 under `edge:v26-agent-chain` (485 of the 515 calls). "Sixteen calls, the last on 2026-08-30" was true when written and has been quoted past its evidence.
     **AND THE UNDERLYING FRAGILITY IS NOW FIXED RATHER THAN DESCRIBED.** The reason that sentence had to hedge — the ledger is `class='engine'` and the demo-run purge deletes it — is closed by `0340`: `public.ottoq_model_call_ledger` is an append-only, `class='evidence'` ledger with **deliberately no FK to `ottoq_sim_runs`** (the registry's own check (b) requires an FK of `engine`/`stamp` only, and an enforcing FK on evidence can only block the purge or, as CASCADE, erase what check (c) forbids erasing). It carries one row per external model or solver call — cuOpt, Nemotron, CP-SAT, the Anthropic advisor — filled by two error-swallowing capture triggers plus a backfill of the 515 surviving NVIDIA calls and 1,161 intelligence decisions. No chain-of-thought is stored.
     **SO STOP QUOTING A SENTENCE AND READ THE VIEW.** `SELECT * FROM public.ottoq_intelligence_ledger` computes the rule-6 answer per provider, and its five outcome classes are asserted to sum to its call count — the check `0340`'s first view lacked, which is why that view silently reported 515 of 1,676 rows and bucketed the other 1,161 nowhere (`0341`). As of 2026-09-19 it reads: **nvidia_cuopt 515 calls / 515 reaching NVIDIA / 507 answered / 2,738 proposals, last 2026-09-17 12:42 UTC · nvidia_nemotron 1,120 calls, last 2026-09-17 12:44 UTC · cpsat_service 41 calls, last 2026-09-14 09:23 UTC.** Re-derive; never quote this paragraph's numbers without re-running it.
     **AND TWO THINGS THAT VIEW MAKES VISIBLE FOR THE FIRST TIME, both of which are product findings rather than hygiene.** (a) **G62 — the agent is on average exactly one tick late.** Nemotron's mean latency over 1,120 calls is **30,394 ms** with a maximum of **180,743 ms**, against a 30-second beat, and **433 of 1,120 calls (39%) took longer than one tick**. That is the mechanism behind the 721 `deterministic_fallback` decisions sitting beside 729 `nemotron` ones: an advisory agent cannot be a synchronous dependency of a 30-second tick.
     **CORRECTION 2026-09-22 (`db/migrations/0417`) — THOSE THREE FIGURES ARE ALL `source_kind='backfill'`, A DEAD ERA, AND THEY HAVE BEEN READING AS CURRENT.** `0417` groups the ledger by source kind, and every one of the 1,120 backfill rows is `no_handoff` — they predate the handoff detail entirely — with mean latency exactly the **30,394 ms** quoted above. The **live** engine reads **3,383 calls, mean 19,723 ms, p95 66,566 ms, and 634 (18.7%) over one tick.** Pooling the two source kinds would have raised the live mean by 2.6 seconds; the sentence above does the equivalent by quoting one era as the engine's latency. **Never quote an agent latency without its source kind.**
     **AND THE LATENESS COSTS THE WAIT, NOT THE ANSWER, which reverses the build order `db/checks/0323` §5 specified.** The provenance was always in the ledger and had never been subtracted: `tick_seq` is the tick advice was computed from, `detail->'solver_handoff'->'receipt'->>'tick_seq'` the tick it was applied at. Differenced, advice is applied a mean of **4.70 ticks** late (p95 17, max 59; 415 of 640 more than one tick) — and it disagrees with the next fresh advice in **1 of 638 applied calls (0.16%)**, while the agent's own modal objective would have been wrong on **33.07%**. So the agent carries real signal and lateness destroys almost none of it. `0323` §5's step 3 — a validity window refusing stale advice — would therefore discard correct advice in roughly 409 of 410 cases, and its claim that step 4 (decouple the beat) is gated on step 3 fails: a continuously-running agent deposits *correct* advice faster. **Step 4 is the win; step 3 survives as a monitor, not a gate.** **The bounded form, which is the only one to quote:** *"the tick blocks a mean of 19.7 seconds of its 30-second beat on advice a mean of 4.7 ticks stale, which differs from fresh advice 0.16% of the time against a 33.07% floor — so the cost is the wait, not the answer."* That tolerance is a property of a **three-valued site-wide** objective changing on 1.64% of consecutive ticks; if the agent's output ever widens, re-derive from `public.ottoq_agent_advice_staleness` before building on it.
     **RETRACTED IN ITS FIRST HALF 2026-09-22 (`db/checks/0332`): THE TICK DOES NOT BLOCK ON THE AGENT AND NEVER DID.** `ottoq_sim_decide_and_dispatch` fires it with `net.http_post(..., timeout_milliseconds := 20000)` — pg_net is fire-and-forget — and the function holds **no `pg_sleep`, no read of `net._http_response`, and no loop** (asserted comment-stripped over all 6,506 characters). The `timeout_milliseconds` bounds the *worker's* request, not the caller. **The 19.7 seconds was never measured; it was inferred from a latency column.** `ottoq_model_call_ledger.latency_ms` answers *"how long did the agent take"* and says nothing about what waited for it — I had the agent's duration and the tick's period and read a dependency into the pair. **So G62 step 4, "decouple the agent from the tick beat", is already done and must be struck rather than scheduled.**
     **THE SECOND HALF STANDS AND IS STRONGER ON MORE DATA:** live era, advice arrives a mean of **4.20** ticks late (p50 2, p95 15, max 59) and differs from fresh advice **2.14%** of the time against a **25.48%** modal-constant floor. Lateness still destroys almost none of the signal, and `0323` §5's validity window would still discard correct advice roughly 46 times in 47.
     **AND THE REAL DEFECT, which is larger than anything staleness could recover: 2,735 of 3,680 live agent calls — 74.3% — end in `handoff_status='fallback'`**, computed and then discarded in favour of the deterministic answer. **It is not latency:** the discarded calls average **19,308 ms** against **22,805 ms** for the applied ones, i.e. the fallbacks are 3.5 seconds *faster*, and not one of the 2,735 carries a `solver_handoff.receipt.tick_seq` while all 936 applied ones do — so the fallback is decided upstream of the apply. Cause not yet established; `0332` §2 names the one-query check to start with (`agent_solver_chain_enabled` gates the tick's fire and the solver chain's refusal in opposite directions) and is explicit that this is a reading of two source fragments, not a measurement.
     **RETRACTED TWO HOURS LATER (`db/checks/0334`): 74.3% IS A LIFETIME AVERAGE OVER A DEPLOYMENT OUTAGE THAT IS ALREADY OVER, AND MUST NOT BE SPOKEN IN THE PRESENT TENSE.** Partitioned by day: **09-19 completed 0 of 577 · 09-20 3 of 1,480 · 09-21 360 of 1,044 · 09-22 577 of 579 (99.7%)**, and today's two non-completions are `skipped`, not `fallback` — **there has been no fallback of any kind since 2026-09-21.** The guess about `agent_solver_chain_enabled` was also wrong: **86% of every fallback names the same thing in the ledger's own English** — *"CP-SAT service is not configured"* (1,502) and *"…/health does not list cp_sat_forward_lex — THE RUNNING IMAGE PREDATES CP-SAT. Redeploy the service (ottoq-intelligence deploy workflow)"* (835). The agent was never the problem; the solver leg it hands to was absent, which is also why the fallbacks were *faster* than the completions.
     **THE SENTENCE TO QUOTE NOW:** *"the agent is fired asynchronously every third tick and never blocks it; its advice arrives a mean of 4.2 ticks late and differs from fresh advice 2.14% of the time against a 25.48% floor; and the agent-to-solver chain completed 577 of its last 579 calls, with no fallback since 2026-09-21."*
     **AND THE SEVENTH INSTANCE OF ONE SHAPE IS THE MOST SELF-REFERENTIAL, SO TAKE THE RULE AND NOT THE STORY.** `0417` §2 is where *"never quote an agent latency without its source kind"* was written, by me, after pooling a dead era with a live one. `0332` obeyed it exactly — partitioned on `source_kind`, quoted `live` only — **and then failed to partition the live era on TIME, while a fix landed inside it.** A partition that was sufficient yesterday is not a partition that is sufficient today: `source_kind` separated two eras because somebody had already named them, and nobody had named "before and after the CP-SAT deploy." **THE STANDING TEST, one query and no excuse for skipping it: before quoting any rate over a ledger, `GROUP BY date_trunc('day', …)` and read the last row. If the last row disagrees with the total, the total is describing history.**
     **And take the general lesson, because this is the sixth instance of its shape** after `0329` (a hash over a minted id), `0413` (a rate over scheduler ticks), `0326` §1 (a calendar gate against the wrong clock) and `0331` (an actor inferred from whether a run is live): each time a real measurement was read as answering a question it was not about. **A duration is not a wait.** The caller is one `SELECT prosrc` away, and reading it is cheaper than the retraction. (b) **`agent_calls_with_no_l1_rules` = 1,120 of 1,120.** Every Nemotron call in the ledger carries an empty `rule_results`, so the one path where an AI changes engine state is still the one path the L1 shield does not gate — now countable from evidence that survives its run.

     **AND NOTE WHICH DIRECTION THIS CUTS.** Rule 6 forbids unquantified cuOpt claims *in both directions*. A purged ledger makes the LOW direction unquantifiable too: "cuOpt has barely been used" is now exactly as unsupported as "cuOpt is heavily used." The fix — reclassifying the ledger to `evidence`, and deleting the false comment — belongs in the cuOpt cut window, because prior-run rows surviving would expose any unscoped cuOpt reader (the 0145/0146 class), and that audit happens there anyway.
     **And a warning attached to cutting it.** Of the eight database functions named `cuopt*`, **five are not cuOpt**: they are the propose/dispose deferral machinery, which carries a cuOpt name for historical reasons and is **load-bearing for the CP-SAT proposer** (`ottoq_proposer_precedence` declares `holds_tick` for `cuopt`, `cuopt_fallback`, `forward_lex` and `llm_advisor`; `ottoq_agentic_arm` writes `cuopt_first_refusal_max_defers=1` on every armed run). Cutting "everything cuopt" by name would remove the CP-SAT proposer's right of first refusal. `db/checks/0220` has the safe order.
   - **Assignment plus verification, always.** Already embodied: `ottoq_stall_bookings` makes double-booking physically impossible via EXCLUDE constraint; `space_conflict_ledger` records every calendar claim overruled by physical reality. Never remove either side.
   - **No number ships without a run ID.** Already a design principle: `ottoq_run_archives` holds the reproducibility key (scenario + seed + policy + depot); `ottoq_decision_snapshots` is the content-hashed anti-cheat substrate. Extend this machinery; never route around it.
     **CORRECTION 2026-09-14 (`db/checks/0216`, fixed by `0280`), because this sentence is quoted outward.** `ottoq_decision_snapshots` was **not** a content-hashed anti-cheat substrate when this line was written, and had never been one. Measured: a certification pair that **passed all fourteen atoms** (seed 171717 / busy_day / 48 ticks, both arms `validation_status='passed'`) disagreed with **itself** on `content_hash` at **44 of 48 ticks**. The cause separates cleanly — the 4 agreeing ticks are exactly the ticks with zero active charging sessions — because `ottoq_capture_decision_snapshot` digested the whole frame, the frame's `sessions` block carried `ocpp_sessions.id` both as a hashed value *and* as the array's `ORDER BY` key, and that column defaults to `uuid_generate_v4()`. A hash that moves on a fresh random id cannot distinguish an edit from noise, so it could detect no tampering at all. Third instance of the class, after `0137` (the world fingerprint hashed a write timestamp) and `0139` (the end-state fingerprint made id-blind).
     **Fixed 2026-09-14 by migration `0280`** (applied `20260914043322`): the digest now runs over `public.ottoq_frame_hash_payload`, which drops the minted session id and re-sorts sessions on `(stall_id, vehicle_id, started_at)`; `ottoq_assert_snapshot_integrity` moved in the same file so writer and verifier stay one algorithm, switching on a new nullable `hash_algo` column (`NULL` = the original raw-frame digest, never backfilled) so every legacy row keeps verifying under the algorithm that actually wrote it. Recomputed over the two arms' **stored** frames, that pair now agrees **48 of 48**, with no residual — so the session id was the whole cause.
     **What may and may not be said today.** SAY: "the decision frame's content hash is id-blind, and the pair that exposed the defect agrees on 48 of 48 ticks under it." DO NOT yet say the substrate is deterministic in general: that is one pair, and per 2.9a's blind-spot promotion doctrine `content_hash` stays **out** of the fourteen enforced atoms until a flagship round promotes it. The fourteen-atom claim itself was never affected — `content_hash` is not one of the fourteen, which is exactly why a passing pair could hide this.
   - **No work-side features.** No ride dispatch, pick assignment, haul-cycle optimization, or mission planning. The Recall Decision is the only touchpoint with the work side.
   - **Kernel purity.** Sector-specific code lives only inside adapters. If sector logic must leak into the kernel, that is a platform-thesis finding: stop, document prominently, escalate.
   - **Agents propose, solver disposes.** `ottoq_external_proposals` and the cuOpt deferral pattern already implement propose/dispose. No proposer ever writes a final assignment; the decide path disposes.


**7. Report every time in Chase's local time.** Chase is in Nashville, TN — US Central (CDT = UTC-5 roughly Mar-Nov, CST = UTC-6 otherwise). Every schedule, deadline, ETA, run time and check-in you state to him is in **CT**, written as e.g. "12:08 PM CT". Add UTC in parentheses only where the distinction matters. This is a reporting rule, not a storage one — the machinery underneath stays UTC and must not be "converted":
   - `pg_cron` evaluates cron expressions in **UTC**. Convert CT to UTC before writing a schedule, and if the conversion crosses midnight shift the day fields too.
   - `now()`, `started_at`, and every timestamptz in the database are UTC. Read them as UTC; convert only when reporting.
   - Never restate a stored UTC timestamp as though it were CT, and never rewrite a working cron schedule just to make it read nicely.
   - **Never write a time you have not read from a clock.** A measurement window in a check file or note is stamped after the work ends, from `date` or the rows' own timestamps, never estimated ahead: `db/checks/0432`, `0433` and `0434` each had to be corrected on 2026-10-10 for an end time written before the work ended.

**8. ONE SITE. THE TWIN DEPOT, AND NOTHING ELSE — added 2026-09-19 in Chase's words, and it overrides Part 4 where they conflict.**

   *"The only depot, installs and chargers and staging spaces I ever want you to test
   against is Otto-twin depot. I don't wanna do multiple depot with 200 stalls. I wanna
   start with that depot and see effectively if OTTO-Q functions first. If it does, then
   we will see potentially how many vehicles at one time we can comfortably stage and
   sort an orchestrate through there. That's the ultimate goal. We are nowhere near that
   yet. We still need to test and validate everything. Just letting you know, do not test
   or validate across multiple sites. Only use the simulation twin Depot as the test site."*

   **The site is `11111111-1111-1111-1111-111111111111`, "OTTOYARD Nashville Flagship"** —
   158 stalls (113 staging, 30 L2, 10 DCFC, 3 wash bay, 2 service bay), 8 sim runs, the
   only depot that has ever hosted one but the retired P2 fixture. Four other depots exist
   in `depots` and **none of them is a test target**: `22222222-…` "OTTOYARD Benchmark
   (CRN A/B)" carries 160 stalls and has hosted **zero** runs, and three fixtures carry
   1–10 stalls between them.

   - **Every measurement predicated on a depot carries `depot_id = '11111111-…'`.** A
     stall, vehicle, booking, session or occupancy count without that predicate is not a
     weaker number, it is a number about a different question. `db/checks/0250` is the
     retraction that produced this rule: an unscoped stall census reported 36 L2 stalls
     available when the site under test had **4**, and the "no capacity wall" conclusion
     drawn from it was wrong — every refused proposal on the live run was asking for one
     of the two stall types at 87% and 80% occupancy. Same defect class as 0145 / 0146 /
     0229.
   - **This supersedes Phase C8's "Site Alpha"** (§C8.1's three-tenant, 28-point config)
     as a *build target*. Its power cap, capability pairs and anti-correlation sweep stay
     in the brief as the design of the eventual multi-tenant config; they are not what
     gets run. The anti-correlation curve needs tenants, not sites — so it can still be
     expressed on the twin depot by phase-shifting tenant demand within it, and that is
     the only form of it to build.
   - **And it collides with 2.5's forced decomposition, which is the more interesting
     conflict.** 2.5 gives CP-SAT the inside of a site and cuOpt the routing of recalls
     *between* sites "at 18-depot scale." On one depot there is no inter-site layer, so
     cuOpt has no routing problem to solve and its present contribution is whatever it
     does as a stall-assignment proposer — currently, on the live run, 1 enacted against
     7 refused and 11 superseded (`0250` §2–3). Do not quote 2.5's inter-site sentence as
     a live architecture. It is a plan gated on a second site existing.
   - **The goal, in Chase's framing, is depth not breadth:** prove OTTO-Q functions on this
     one depot, then find how many vehicles it can stage, sort and orchestrate at once. A
     result from a second site does not advance that and is not evidence about it.

**9. VEHICLE FIRST. A VEHICLE'S NEEDS ARE NEVER SACRIFICED FOR SITE OPTIMIZATION — added 2026-09-27 in Chase's words. It overrides every objective, KPI, dial and experiment in this file.**

   *"Vehicle needs should never be sacrificed for overall orchestration or site optimization.
   The way to think about this is that if a car or vehicle or asset needs a specific service
   like cleaning or servicing or washing those should never be superseded just because more
   cars are coming in or something like that. The vehicle owner or manager, whether it is a
   private individual or OEM will have strict requirements for vehicle needs and up time
   agreements per our contract. So we can never say a vehicle doesn't need to reach its
   maximum charge just so we can move around some vehicles or something like that. So we
   should never stop a vehicle short of charging unless there's an obvious reason like that
   charger actually faulted or there's an emergency with the vehicle that requires it to be
   either taken off-line or immediately routed to a service stall or overnight/longer term
   staging area. ... This is just common sense from a fleet management perspective. So I
   shouldn't really have to explain that a vehicle shouldn't be stopped short of its full
   charge. You should be able to catch these things."*

   - **A vehicle's charge target and its services belong to its owner, by contract.** The
     depot never lowers a target, ends a charge early, skips, defers or supersedes a required
     service, or releases a vehicle with open needs to move other vehicles, raise throughput,
     meet a deploy target or improve a KPI. Queueing is allowed; sacrificing is not.
   - **The only reasons a charge ends short:** its charger faulted (the car is re-queued to
     finish), or a vehicle emergency takes it offline or routes it immediately to a service
     stall or to overnight/long-term staging. A request from the owner (e.g. an OEM asking for
     an immediate turnaround) is the owner's requirement, not ours, and is honored as asked.
   - **Site pressure is a capacity finding, never a lever on a vehicle.** When cars wait for
     chargers, the answers are more capacity, fewer charger faults, freeing a charger the moment
     its car is done, and better ordering of who is served next. Never shorter charges.
   - **Every question, finding, experiment and objective is checked against this rule before it
     is built.** It was missed on 2026-09-27: G257 called charging to target a "taper tax", the
     challenger's Q1 proposed ending charges early, and two paired experiments tested stopping
     fast charges at 85% (`08262943`) and 90% at night (`11b546b1`). Both experiments were
     abandoned the same evening (`outcome = abandoned_vehicle_first`, G265). Do not re-create
     them in any form.
   - **100% ACROSS THE BOARD, FOR NOW — Chase, 2026-09-27, 5:00 PM CT:** *"Let's just do 100%
     across-the-board for now. I'm thinking of the vehicles there. It should just go ahead and be
     fully charged. We can always change that later on. And ultimately, eventually that can be a
     per vehicle or per asset setting or pre-established threshold that can be toggled or adjusted
     from a UI. Meaning: eventually a fleet manager might decide to just cap charging at 90% to get
     vehicles back out in earning revenue or performing tasks in the field sooner. They could
     theoretically do that from one of our apps with correct verification and confirmation and then
     that would permanently save to their vehicle settings, and OTTO – Q would acknowledge that."*
     Built by `0539`: there is ONE answer to how full a car charges,
     `public.ottoq_effective_target_soc_at`, the fleet default (100) under the owner's contract
     ceiling (`max_charge_target_pct`, 100 in all four contracts). No depot ceiling, chemistry
     default, urgency or top-off lowers it. An immediate dispatch keeps its due time and charges to
     100 too, unless its owner asks for less. A lower limit is only ever the owner's, set verified
     and confirmed and read at that one function. The engine never writes one.
   - **NO CAR LEAVES WITH A SERVICE STILL NEEDED, EVER — Chase, 2026-09-27, 8:00 PM CT:**
     *"vehicles cannot leave the depot with any remaining service still needed, EVER. Re-optimizations
     can occur, especially if there is a delay, or flagging, or hardware fault, etc. This is what OTTO-Q
     should optimize for, and can always use temporary or perimeter parking if needed, while temporary
     re-orchestration occurs. If there is an immediate option that otto-q identifies for a
     re-submission, the vehicle can go straight to that next reservation or stall without the temporary
     staging recommendation. Again, OTTO-Q has to be all seeing and all knowing."*
     So a service OTTO-Q has found a car to need is required, whatever its urgency. There is no
     "optional" or "deferrable past departure": a wash on the night rotation, a scheduled deep clean,
     preventive maintenance, a sensor calibration after a failed clean, a cosmetic repair, remote
     diagnostics, a pending software update and a started top-off are all finished before the car
     leaves. A car below its charge target does not leave either, visit or no visit. When a car is
     not ready it is re-orchestrated, not released: it goes straight to its next charger or bay if
     one is free, and otherwise to temporary or perimeter parking until one is. This answered the
     sensor-calibration question put to Chase at 7:45 PM CT. Measured on `c9d14225` before the
     change: 10 of 90 departures left with optional work open, and 10 boot cars with no visit left
     below 99%, as low as 80% (FINDINGS G268). Built by `0543`: one departure test at both
     dispatchers (`public.ottoq_departure_clear`), and a recheck each tick that sends a car staged to
     leave but unfinished back to its charger or bay.
   - **THE WASH BAY IS EXTERIOR ONLY. CABIN WORK IS DONE AT A FAST-CHARGER POST — Chase, 2026-11-12, morning CT:**
     *"the washbay is only for external washing and then the sensor/camera detail ... If the vehicle needs full detail,
     being interior and exterior, then it should first go to a charging post with the overhead vacuum, have the interior
     complete, and then proceed to the washbay for external detail ... I'm just trying to remove opening the doors in any
     fashion away from the wash base since there is water and dampness occurring."* And: *"let's keep everything at 100%
     because I don't want a vehicle leaving less than perfect. That should be part of our contract is that they leave
     clean charged and ready for maximum uptime."*
     Built by `0817`, behind `wash_bay_exterior_only` (on at the twin depot): no cabin work is routed to a wash bay; a
     car with an interior deep clean and no charge to do takes a **cabin stop**, standing on a free fast-charger post,
     not plugged in, for the arm's program, and then goes to the wash bay if it has an exterior wash to do. The
     `wash_due` flag takes a wash seat. `minor_cosmetic` is cosmetic damage to the body, not an interior flag, and takes
     no seat. The routine sensor clean stays at the charger, by a technician, until a machine for it exists (Chase, the
     same morning: "let's just leave that at the charging post"). There is no charge threshold: every car below its
     target charges to it (0539). **And a correction that travels with this:** I told Chase the technician flags were
     the likely door into the detail seat. Measured on run `5480be1f`, no seat came from a flag. The doors were the needs
     card raising a deep clean with no atom on the visit (9 of 17), and a wash-bay reservation left held after the arm
     had already cleaned the cabin (8 of 17). `db/checks/0484`.
     **A FAULTED POST MAY HOLD A CABIN STOP, AND A CAR TO CHARGE AND CLEAN MAKES ONE STOP — Chase, 2026-11-12, mid-morning
     CT:** *"they can use faulted charging bays for cleaning, as long as they do not ALSO need a charge. If they need
     charging as well, hold until both can be completed simultaneously. That way we avoid multiple trips to the same
     type of service stalls (charging/interior cleaning)."* Built by `0820`: a cabin stop takes a post whose charger is
     faulted first; a car with a charge and a deep clean to do is seated only on a fast-charger post
     (`public.ottoq_charge_needs_cleaning_post`), waiting in the charge line for one. That wait is the trade Chase chose.
     **CORRECTED THE SAME AFTERNOON (`0821`, `db/checks/0486`), ON CHASE'S QUESTION ("I thought we switched all chargers
     from L2 to DCFC Robotic arm chargers?"): THE TWIN DEPOT HAS NO L2, SO THERE IS NO SUCH WAIT AND NO SUCH TRADE THERE.**
     `0763` retired them (read 2026-11-12: 30 fast-charger posts, 0 L2). `0820`, `0485` and both PRs spoke of a car "that
     would have taken a free L2"; I wrote that from `0820`'s source and never read the depot's stalls. **Read the depot's
     hardware before naming a cost on it.** What the run did show, read to its end (`0e3cc3c2`): 6 of 10 cabin stops were a
     second trip. Each car went from the gate straight to a charger with no clean on its visit, because `0820` wrote the
     clean only for a parked car and only after the charge step. `0821` writes it before the charge step, for a car at
     the gate, parked or already charging, and records each stop's charger state on its decision row.
     **AND `0822` (`db/checks/0487`), 2026-11-12 evening:** a clean that is DUE on the needs card (its full interval has
     passed; the card forces it only 8% later) is written before the charge, so the charging post's arm does it
     (`cabin_clean_when_due_at_charge`). And a car waiting for a cabin stop takes the place the charge line's own ratio
     gives it, never ahead of immediate dispatch or the 90-minute floor (`cabin_stop_in_charge_line`). Both dials are 1 at
     the twin depot. First run (`cce21ff2`): 0 cabin stops, 46 cleans during a charge, against 10 and 31 two runs before.
     Three seeds, not pairs. **The second dial was not exercised on that run: no car waited for a stop.**
   - **A NEED IS A NEED ONCE IT IS DUE, AND A NEWER SOFTWARE VERSION IS A NEED — Chase, 2026-12-06, received before
     10:59:57 AM CT:** *"if a car/vehicle/asset has a need, it should never leave a depot without it being addressed
     first. OTTO-Q should idenify and orchestrate that."* It answered G565: 12 cars had left run 818f096f on an older
     version, because the needs card made an update required only two versions behind. Built by `0869`: every service
     the card grades due is required before the car leaves (a wash, a deep clean, maintenance on its km, calibration on
     its hours), not only once overdue or critical, and a software update is required whenever the car is behind its
     target version. 0866's machinery puts the work on the car's visit and holds it until the work is done. Two signals
     stay out, because no service in the twin clears them, and a hold for them would never end: sensor health (G559)
     and brake wear under critical (G556). On its first run (`428bff0d`, `db/checks/0508`) 50 cars left and none with a
     need open. **The wash line is where it shows (G568):** the line has no wait floor, so a car whose wash is only due
     waited 87 minutes at the stop while 31 dirtier cars were washed; 0747's order, with its 90-minute floor, is off.
     **Switched on the same day (Chase, "yes, switch on the wash-line order"):** `bay_order_uptime_first` = 1 at the
     twin depot, 12:46 PM CT, under his name. On demo run `6d12fa35` (`db/checks/0510`) the longest seated wash wait was
     31 minutes against 73, on the same full bays and the same 31 washes; no car reached the floor. The bays are full,
     and the order shares the wait out. It adds no washes.
   - **NO CAR WORKS WITH AN OPEN FAULT, AND NONE LEAVES THE DEPOT WITH ONE — Chase, 2026-12-30, about 8:30 PM CT.** Asked
     whether a car may keep working with one or two small trouble codes: *"this needs to be clarified because from my
     perspective, a vehicle with an [error code] should never stay out on the road and due to regulation and safety
     concerns would need to be recalled and addressed immediately at the depot."*
     So one fault, however small, calls its car home at once. Nobody counts small ones, no busy depot, planner or work
     side puts the call off, and the car works again only when the fault is repaired, or checked and cleared, with a
     record of it. It is the rule for the simulation and for the live twin.
     **The build track's view, which Chase asked for (the steps are proposed, not yet confirmed):**
       1. **Stop safely now:** the main computer, brakes, steering or the high-voltage battery. The car makes its own safe
          stop and its riders get another car. It comes in by tow, or empty by itself if its own system clears that. It is
          first in line for a service bay.
       2. **Home now:** every other fault. The ride it is on may end if the car's own system says that it drives safely.
          Then no new rider, and straight home.
       3. **A message is not a fault:** an update waits, it rains, the planner took another road, a person took over. No trip
          for it alone. Its work is done on the next visit, before the car leaves. Weather outside what the maker approves
          stops the car by the car's own system.
       4. **A battery or power fault is repaired before the car charges** (added 2026-12-31, proposed like the others). When
          both service bays are taken, a car with a fault charges first and is repaired after it. With a fault in the
          battery, its coolant or the motor inverter, that would be a charge at up to 350 kW with the fault open. A car that
          breaks down in the depot has been repaired first since `0557`; a code from the road slipped past that rule, and so
          did a battery fault that the car had before the run. A code that nobody has sorted counts as one of these until
          somebody has. `0895` closes the gap, on in the live twin since 2027-01-02. Jaguar's recalls of the I-PACE, a car that Waymo runs,
          say why it matters: faults inside a battery can overheat it, in the cars of 2019 and 2020 above about 85% charge.
          The maker does not forbid the charge. It limits it, to 75, 80 or 90% by the recall, and lets the car drive on. No
          charge at all before the repair is our stricter choice, because the depot has a code and not the maker's
          knowledge of the fault (the research note, section 5).
     **Which code is which, and where each is put right, belongs to the car maker's list.** We have none yet. Until then the
     lab's sorting of the twin's 22 codes stands in: 17 faults and 5 messages (`lab.code_says` in
     `lab/research/p4_max_throughput/p4_codes.sql`). The twin never sends 7 of the 22: four for a low tire, and the three about
     the battery and the power. A code that a restart clears is cleared at the depot, not on the road,
     unless the maker's list says otherwise.
     **What the rules of others say** was read in their own words: `docs/research/direct/2026-12-30-error-codes-and-dirty-cars.md`.
     Where they are strict, "repaired, or checked and cleared" comes before the next trip. None says in so many words that a
     robotaxi with a small fault must come home. This rule is stricter than the letter of the law, on purpose.
     **What it costs:** hardly any cars. In the fast model, with every fault and every confirmed mess calling its car, one
     depot held the same number of cars as before: 450 in a mild week, 400 in July and 125 in January. (What it holds today is
     in the bullet on the return percentage, which came a day later and costs more.) In the full twin a test day of 7 hours
     with 116 cars and 40 times the usual codes (run `ef230d94`) had 55 faults come up on the road: each called its car within
     a minute, and no car left with one. The full days under this rule are the last rows of `scores.jsonl`, from run
     `6bdcfd87` on.
     **Where a fault is put right decides more than the call does.** With the lab's sorting (lens cleaned, restart, or a
     technician at the charging post; a service bay only for hands-on work) two service bays hold about 470 cars. If every
     fault took a bay, about 260. If every code did, messages too, under 200 (`bays_alone.c`, 20,000 days a size). It also
     keeps rule 15: about 1.9 bay visits a day for faults on 116 cars, against 4.0 if every fault took a bay.
     **Who waits for the bay and who charges first matters as much.** At 400 cars 3.3 in 100 waits for a bay pass 30 minutes
     and at 450 cars 4.5 (the mark is 5). If one repair in ten is a battery or power fault, which is an assumption, and may not
     charge first (step 4), it is 5.0 at 450: then that is as many as two bays carry, more than the chargers do under the
     return percentage. If every car whose fault needs a bay waited there for its repair, it would be 10.8 at 450 cars, and two
     bays would hold about 310 (`sweeps/bays_alone.txt`; the wait for the bay, not
     the charge after it). On the eight usual full days in the full twin (runs `6bdcfd87`, `3700a6c6`, `231f2e0e`, `076de5b0`,
     and Friday and Saturday of `03fa9600` and `c4933f1b`) 50 of 65 such cars had a bay within 3 minutes of the gate. The
     other 15 charged first, because both bays were taken, and had their bay after 29 to 98 minutes.
     **Built in the lab, and ON in the live twin since 2027-01-02, 05:57 UTC (11:57 PM CT on 2027-01-01), on Chase's go-ahead
     of 10:47 PM CT ("Go"):** `0872` (the call, the work, the door), `0878` and `0891` (an empty service bay before the
     charge), `0895` (step 4), and `0896`, the rule's own line in the engine's register of rules (`ottoq_rules`,
     `HW.008.no_open_fault_on_the_road`, active). `0873` (a collision) is in the database with its switch off: proposed, not
     asked. **Before that day** the live engine let a car work, and leave the depot, with one or two small codes
     (`dtc_debt_threshold` = 3), and it counted a message like a fault.
     **Tried on lab copies of the engine before it (2026-12-31), 116 cars, Friday 6 PM to Saturday 6 PM.** As it was (run
     `5d7ae604`) four faults came up. Two cars were called after more than three hours, for a low battery, and went out
     again with the code open. The other two were still at work with it when the day ended. With the switches of this rule
     and the next one on (run `2fd0b888`, the same cars) each was called after 1 minute, and no car left with one. **The
     call alone does not make the repair come at once.** That engine charged first, also with a bay empty: the bay came
     32 to 67 minutes after the gate, and for one car it was booked for 126. With `0878`, `0891` and `0895` on as well it
     came after 0, 1, 1 and 1. So those belong to this rule. `TO_PRODUCTION.md` in the lab folder has the step, switch by
     switch.
   - **A SCHEDULED WASH WAITS FOR THE NEXT VISIT. A CAR THAT IS KNOWN TO BE DIRTY COMES HOME — Chase, 2026-12-30, about
     8:30 PM CT:** *"there are scheduled washes that occur based on timing and a next normal depot arrival, and then flagged
     cleanings that need to occur based on a rider or camera confirmation, or otherwise confirming that the vehicle is
     dirty and needs to return due to up time being affected."*
     So a wash that only the calendar asks for never brings a car home, day or night. It is done on the next visit the car
     makes for another reason, and before it leaves (0869). Three findings bring the car home at once: a rider's report, a
     mess that the cabin camera shows, and sensors too dirty to drive well.
     **The live engine differed in three places until 2027-01-02:** it called a car between 9 PM and 7 AM because its wash
     day had come (`wash_cadence`), and that day also counted as a need in the night waves (`overnight_prestage`); it counted
     the litter that the camera sees (`cabin_litter_events`) and called nobody for it; and it called a car with dirty sensors
     only while the depot was not busy (`sensor_soil`, behind the contention gate, and it could be put off). `0874`, `0875`
     and `0885` close the three, and `0884` has every visit clean the sensors. All four are on at the twin depot.
     **On that same day** (lab copy, run `5d7ae604`) the engine before it made 512 calls home, 116 of them for a wash day alone, and
     88 of these came within 5 minutes of the car's leaving the depot, clean and with 99% battery: the rung asked for the date
     and never for the car's last wash. With the rule on (run `2fd0b888`) there was no such call, 389 calls in all, and the
     cars worked 1,420 hours and not 1,383.
   - **A CAR COMES HOME FOR A CHARGE BETWEEN 15 AND 20% BATTERY, UNLESS ITS OWNER NAMES ANOTHER PERCENTAGE — Chase,
     2026-12-31, about 7:50 AM CT.** Asked whether OTTO-Q may call cars home early, at 20% battery at most, before the
     chargers fill up: *"Recalling between 15 to 20%. Battery is fine with me. Although, ultimately it will be up to the
     vehicle owner when they want their vehicle to return and it can theoretically return anytime for error, messages, or
     dirt or other fault associated with the vehicle itself. But for now we can have that as a standing rule for a return
     percentage."* It takes the place of "near 10%", for the simulation and for the live twin.
       1. **The owner's own percentage comes first,** over the standing rule or under it. The owner's cars then come home at
          exactly that battery. An owner may name a second one, from which its cars may come early. No owner has named one yet.
       2. **At 15% the car is called at once,** whatever the chargers do. The build track reads the rule strictly: no car works
          on under 15%. Whether a car at 15% may work on until its charger is about to open is asked, not answered.
       3. **From 20% down OTTO-Q may pick the minute,** to spare the car a wait: with the planner before a rush for the chargers,
          and with the engine's simple rule while a charger stands open for it, the emptiest car first, whoever owns it. Over
          20% a charge alone brings no car home, but for the next point.
       4. **The way home comes before both** (proposed). A car that is far out, or a small battery in hard cold, is called
          earlier, so that it reaches the gate with the reserve that it has to keep, 10%. In the lab that is 19 of 100 calls
          for a charge alone in January, 1 of 1,000 in July and none in mild weather.
       5. **A fault or dirt brings a car home at any battery,** and so does lost contact (proposed). Other work that is due waits
          for a visit, as the table below says. "Error, messages" is read as error messages, which are faults. The car charges
          on that visit too. That charge is a top-off, and every table counts it apart from a return for a charge (Chase,
          2026-12-29).
     **What it costs (fast model, 672 weeks a size, `sweeps/all_weeks.json`):** one depot holds 400 cars in a mild week (662 of
     672 Saturdays pass, the weakest day), 375 in July (667 Saturdays) and 125 in January (646 Saturdays). The mark is 95 in
     100. In a mild week 425 cars stand on it: 641 of all 672 Saturdays pass, 317 of the 336 that judge a size. "Near 10%, and
     early at 20% at most" held 450 there. Five points of battery leave less room to pick the minute (40 minutes to 2 hours of
     a mild day in the lab, 14 to 27 minutes in the live twin's January), and a car that comes home fuller comes home more often.
     **What the early calls are worth, in a mild week:** never early, 250 cars. The engine's simple rule, early while a charger
     stands open, 275 (300 in July, 125 in January: `sweeps/simple.json`). The planner, which sees the rush before it comes,
     400. The planner, with a car at 15% that may work on until its charger is about to open, 450 (`sweeps/limit.json`).
     (Until the evening of 2026-12-31 this paragraph said 375, 375 and 125, and 200, 250 and 425. The fast model had let
     cars that were ready to leave rest on empty chargers, and had sent the cars with the lowest numbers out first.)
     **The live twin does this since 2027-01-02, with the engine's simple rule:** `0897` has the owner's percentages in the
     owner's contract, the two numbers of the standing rule as dials (15 and 20 at the twin depot) and one function that
     every reader asks. Each of the twin's 116 cars keeps a reserve of 10% since then. It was 15 or 20%, and over those the
     rule would not have governed. The planner came into the database with `0886` and is parked. **Before that day** the
     engine called a car at its own reserve plus a margin, which was 45% for 100 of the twin's cars and 40% for 16, and 50
     and 45% in a demo. In the demo of 2026-12-22 (run `50ff39ea`) that rung called 272 times, at 49.2% on average. In the
     night waves it called any car with less battery than it needs to leave, 80%.
   - **ONE DEPOT SIZE FOR THE WHOLE YEAR — Chase, 2026-12-31, about 4:30 PM CT,** on hearing 375 cars in summer and 125 in
     January: *"we won't be able to cut [robotaxi] availability between 375 to 125 special if you have annual contracts with
     larger fleets or personal AV's that want them staged consistently month-to-month. Meaning we won't be able to tell
     essentially 200 or more vehicles they can't use our depot between the summer and winter every year so we need to discuss
     that."* So a capacity figure leads with the one size that a contract can name for every month. The sizes by season stand
     behind it, as detail.
     **The yardstick for that size is days a year that miss the standard,** because the winter is not one long problem. With
     250 cars, 220 of the 222 misses in 18 years fall on days that average under 5 C (41 F). Nashville has about 51 such days
     a year, and 17 of them average under 0 C. A larger fleet also misses on milder days. Fast model, 18 years of 365 days,
     30 chargers (`sweeps/year.json`, `year_plan.json`, `year_plan_35.json`, `year_plan_40.json`):

     | cars under contract all year | the rules as they are | with the plan for cold days | and 5 more chargers | and 10 more |
     |---|---|---|---|---|
     | 200 | 6.2 | 1.6 | not played | not played |
     | 250 | 12.3 | 3.2 | not played | not played |
     | 300 | 30.2 | 9.5 | 3.6 | 2.6 |
     | 350 | 41.4 | 21.2 | 6.3 | 3.9 |
     | 375 | 53.9 | 35.1 | 10.2 | 5.1 |

     **What the average of a year hides, and every page that names the 250 says it.** January by itself: with 250 cars the
     standard holds on 78% of its days, and on 94% with the plan for cold days. And each day of the week by itself, the test
     that the sizes by season have to pass (95 in 100): by that test the size for the year is 200 cars as the rules are, and
     250 and 275 pass it with the plan. In the table all days of the year count together.
     **The plan for cold days is PROPOSED. Chase was asked for it in the evening of 2026-12-31, and nothing in the engine has
     it.** On a day that averages under 5 C (41 F), about 51 days a year:
       1. OTTO-Q may call a car early from 40% battery, not from 20%. That is an exception to the standing rule above, so it
          needs Chase's word.
       2. A charge ends at 80%, not at 100%. How full a car charges is its owner's answer and never OTTO-Q's, and no charge
          is cut short to raise throughput. So this is a term in the owner's contract, or that owner's cars do not get it.
     It takes both: with 250 cars 4.8 days a year miss with the 80% alone, 8.3 with the early calls alone and 3.2 with both
     (`sweeps/year_halves.json`). In force only under 2 C (36 F, about 27 days) 250 cars miss on 3.6 days and 300 on 16.9, and
     under 10 C (50 F, about 107 days) on 3.2 and 7.4 (`sweeps/year_from.json`). On a cold day a car then comes home 1.9
     times and not 1.5. Calling every car at the latest from 25 or 30% makes it worse: it moves the rush to the evening before.
     **How sure:** with the unsure inputs off by what they may be off, all at once (32 sets, `range`'s own draw, and the
     cabin's heat; `sweeps/year_sure.json`), and with the plan, 250 cars miss on 5.5 days a year in the middle set and on more than
     19.5 in one set of ten, and 300 cars on 28.75 and 83.5. Without the plan 250 cars miss on 21 days in the middle set and on
     more than 40 in one of ten. The heat in the cabin moves it most. So **250 is the size to sign for
     until a real winter is measured**, and 300 is what the same depot holds if the inputs here are right. Chase has not
     chosen a number.
     **Personal cars that live at the depot** stand in the same message. Beside 250 robotaxis, with the plan, and charged at
     night on a charger that no robotaxi needs, 25, 50 and 75 of them leave the robotaxis as they are: 2.8, 3.6 and 3.1 days a
     year miss, and 3.2 without them (`sweeps/year_guests.json`). Of their charges 98 to 99 in 100 are done in the night they
     are due. What runs out is parking. The depot has 131 places, and around 3 AM riders ask for few cars: on an average
     night 121 of the 250 robotaxis stand in another lot, and 162 with 50 personal cars here (`sweeps/parking.json`). Open for
     Chase: how these cars are staged, and where the robotaxis stand that they push out.
     **The full twin played one freezing Saturday both ways** (0 C, 300 cars). With the rules as they are 41.7% of 554 charges
     began within 30 minutes and the longest wait was 210 (run `79c0972d-1abf-4499-ba4c-0a851f521be5`). With the plan it was
     99.8% of 820, and 41 minutes (run `b011e609-4633-45df-be5a-0daa53bc8c6e`).
   - **EVERY SIMILAR NEED, READ AGAINST THE SAME TWO RULES — 2026-12-30,** because Chase added: *"anything similar needs to be
     re-analyzed and confirmed as well. This goes for simulation and actual otto-twin testing."* "Chase" marks Chase's
     own words. **"Proposed" marks a line that Chase has not confirmed: say so whenever you build on it.** The last column is the
     live engine at the twin depot since 2027-01-02, and in brackets what it did before.

     | What OTTO-Q knows | What the car does | Whose word | The live engine today |
     |---|---|---|---|
     | A fault that stops the car (step 1 above) | Safe stop, towed or sent home empty, first for a service bay | Proposed | Called at once, drives home by itself |
     | Any other fault | Home now, out again only when cleared | Chase | The same (a major one at once, small ones at the third) |
     | A fault in the battery or the power system, or a code that nobody has sorted | Home now, and on no charger before its repair | Proposed | The same (only a car that broke down in the depot was repaired first, `0557`) |
     | A message, not a fault | No trip. Its work on the next visit | Proposed. Whether "messages" in Chase's words of 2026-12-31 means these too is open | The same (counted like a fault) |
     | It had a collision | Stops. Looked over and repaired before it charges and before it works again. If its battery may be damaged, it stands 50 feet from buildings and other cars on all sides, or with a barrier of earth, steel, concrete or solid masonry around it, until it is checked | Proposed | No look, no repair. `0873` has it, its switch off |
     | A rider reports a dirty car | Home now | Chase | The same |
     | The cabin camera shows a mess | Home now. Light litter waits for the next visit | Chase; the line between the two is proposed | The same, for the 3 cars in 100 a day that the twin draws (counted, called nobody) |
     | Sensors too dirty to drive well | Home now | Chase; the mark (dirt 0.35) is proposed | The same (called, but not while the depot was busy) |
     | A wash or a deep clean that is due by time | Next visit, before it leaves | Chase | The same (a due wash called the car at night) |
     | Maintenance, calibration, tire rotation | Planned on a normal visit before it is due. A trip of its own only when the maker's limit would pass | Proposed | Due maintenance and calibration call the car, but not while the depot is busy |
     | Worn tires or brakes | Done on the visit that finds them. No car leaves with them | Proposed | The same for tires. Brake wear under critical is not held (G556) |
     | A software update | Next visit, before it leaves. A safety recall when the maker says | Proposed | Next visit, before it leaves (0869) |
     | A charge limit from the maker, after a recall | That limit is the car's full charge, and it leaves with it. The depot keeps the maker's other words too: where the car charges and stands | Proposed | Kept as the owner's limit, car by car (`0539`, `0605`). No limit goes by model |
     | Low battery | Home between 15 and 20%: at 15% at once, from 20% down before a rush for the chargers (planner) or while a charger stands open (simple rule). The owner's own percentage comes first | Chase. That no car works on under 15%, and that the way home may call it earlier, are our reading | The same, with the simple rule (called at 40 to 50%) |
     | No contact with the car | No new rider. Home if the contact stays away | Proposed | Called after 3 silent ticks (1.5 minutes at a 30-second tick) |
     | A lost item, data to unload, a light tidy, an inspection | Next visit | Proposed | The same |

     When the engine changes, these follow it: `recall/RECALL.md` with `recall/recall_decision.py` and its parity test,
     `docs/DECISION_INVENTORY.md` §5, and `db/fn_current/`.

**10. OTTO-Q DOES NOT EXPERIMENT IN PRODUCTION. HYPOTHESES AND TESTS BELONG TO THE RESEARCH WING, IN THE TWIN — added 2026-09-27 in Chase's words.**

   *"I don't really want large scale testing proposed from OTTO – Q in this manner. It should
   search for immediate and optimal results for vehicles and depot variables, and then ...
   overnight it will analyze everything from that day and learn from it. But I don't want it
   hypothesizing large scale, testing, or anything like that. All of that should be done on our
   internal side through kind of our research wing and through the twin simulator. So basically
   I don't want it to do that analysis or testing in actual production once actual vehicle
   telemetry and real world data is being piped in."*

   - **Production OTTO-Q** decides in real time, and overnight learns from the day's real data:
     it updates its estimates (how long charges take, when cars return, which chargers fault) and
     grades its own decisions read-only (the challenger). It never proposes hypotheses, never
     runs tests, and never changes its own rules or settings.
   - **The research wing** (us, with the twin) owns hypotheses and paired tests. A result is a
     recommendation that is reviewed and shipped as a certified change. OTTO-Q never originates an
     experiment: every one to date (`b66fa99c`, `3a2c5fa1`, `82c5568b`, `143a11c7`, `08262943`,
     `11b546b1`) was created by engineering, and the "self-directed experiment analyst" is dropped
     from OTTO-Q's roadmap.
   - **Before real telemetry flows** (open decisions put to Chase on 2026-09-27): move the test lab
     out of the production database (a paired test blocks every `pg_cron` job for its duration,
     G141, which would stall a live engine), and turn automatic dial promotion off so every result
     is a recommendation (it self-applied once, `energy_reserve_shave`, on 2026-09-26).
   - **Chase's answer on those three (2026-09-27, 5:00 PM CT):** *"No input on your other three
     questions. I'm not really concerned with testing through OTTO – Q and the twin. They both serve
     a purpose. One will be actual production and one is our research fortification and data set or
     world benchmark for testing against. They should both be leveraged accordingly."* So they were
     judgment calls, made that evening: (1) the test lab moves to a separate research copy of the
     database **before real telemetry flows**, not now; the twin stays the research wing's benchmark.
     (2) Automatic dial promotion is **off** (`0540`): a win is `recommended`, and a person ships it
     as a certified change. (3) The cockpits' "Learner" card is renamed so that it reads as the
     research wing's tests in the twin, not as OTTO-Q testing itself.
   - **THE AGENT IS ON IN PRODUCTION, AND PROPOSES ONLY — Chase, the evening of 2026-10-08 CT:**
     *"Agent should always be on when runs are activated, and definitely when actual vehicle data is
     integrated."* Built by `0629`: `ottoq_production_start` arms the session as an operator's run is
     armed (it used to quiesce it). The agent proposes and the kernel disposes. `ottoq_policy_set`
     refuses every write under an agent's name that would reach a production session
     (`production_never_self_tunes`), so in production no setting changes except under a person's
     name. The arm's three tick-counted dials are set for production's 120-second tick: no car is held
     at the gate for a proposer, and an agent's charge order stands 6 minutes, not 30. One self-applied
     setting is still in force at the twin depot and waits on a person (FINDINGS G370).
   - **THE AGENT IS TOLD WHY IT WAS WOKEN (`0823`, edge v32; `db/checks/0488`, G540), 2026-11-13.** Read before it: 286
     answered consults at the twin depot since `0795`, none changed engine state, all chose one solver objective, and
     none of the 5 woken by an emergency mentions one, because the wake gate's reasons never reached the model. A
     read-only brief (`public.ottoq_agent_wake_brief`, behind `agent_wake_brief`, on at the twin depot) now goes ahead
     of the board: the reasons, what changed since its last answer, the cars and chargers behind each reason, what it
     said last. On run `a95e51a3` its directives named 113 of the 114 subjects the briefs marked new. **It adds no
     lever: the agent still changes no engine state.** Two rules from the build: **check a prompt change on a whole
     run, not on its first consults** (the first wording read 12 of 14 at seven consults and 29 of 117 at thirty); and
     **a deploy is verified by a hash computed before it** (the function records its prompt's sha256, and the repo's
     source gives the same hash).
     **THE DAY AFTER (`db/checks/0492`, G543, G544; agent v33, `0829`).** The agent's fallback model had answered 404
     since 2026-10-14 while the provider's public list still named it: **a listing is not proof a key may call a
     model; the function's own probe is** (`POST {"probe_models": true}`). The fallback is now a chain, and a stored
     pass can be replayed through any of it with no effect on the depot (`replay_pass_id`). Replayed on three real
     boards the fallback answered every time, once with no directive and once naming the right cars with the wrong
     posts, so **"named its subject" is not "was right"**, and a fallback's directive is marked as one. And checking
     the agent's own report of an idle wash bay found a kernel defect, not an idle bay: `0781`'s yield-to-the-bay-line
     read a line that still held the cabin cleans `0817` had moved to the posts, and 11 of 15 yielding cars on run
     `7a08f52a` were held for a bay they would never enter. `0829` takes those atoms out of the line. **When one
     change moves where work is done, read every function that asks where the work is.** And a migration's number is
     free only if the ledger says so that day: another branch had applied its own 0824-0828.
     **A DIRECTIVE IS NOW GRADED AGAINST ITS BRIEF (`db/checks/0493`, G545-G547; `0834`, `0835`), 2026-11-14.**
     `public.ottoq_agent_directive_grades` checks four kinds of claim about a charge a fault cut (the post, the
     percentage at the cut, charging again or not, the place in the line) against the wake brief of the same pass,
     only where a sentence's subject is certain. Read at the apply, at the twin depot: the primary model's 494
     directives on 11 runs hold 0 contradictions; the fallback, which has now answered 24 live passes, holds 4 in its
     10 graded directives on 3 runs. **Group by `model_answered` before quoting it, and "consistent" is not "right":**
     339 of 550 directives make no claim it reads. It is read-only and moves nothing; what the edge function does
     with a contradicted directive is not decided (G546). Two rules from the build: **run a text rule over the stored
     passes before applying it** (its first draft read the order "Check charging again on available DCFC." as a claim
     16 times); and **a cause written in a check file is a hypothesis until it is rebuilt from the events**: 0492 had
     the bay the board calls idle held by a car on its way in, and three of three on run `7435e685` were cars on
     their way out, in their last tick (G547, no change made).
     **AND THE NIGHT AFTER (`db/checks/0494`, G548, G549; agent v34, `0836`).** A directive's facts about a cut car
     are read against the brief the model was sent: the primary had 7 wrong of 478, the first fallback 10 of 32, and
     a fallback's directive with a wrong fact is no longer applied. The board (0836) no longer calls a bay idle with a
     car ready when the calendar has a car reaching it within 10 minutes; on its first run that was 4 boards of 29, and
     the rate of "idle with a car ready" did not visibly move, because my evidence for it read each booking's window as
     stored afterwards. **A stored range that functions rewrite (`ottoq_stall_bookings.during`, ten writers) is not what
     it was at an earlier clock: read `ottoq_bay_binding_witness` before saying what the calendar held.** **Three sessions worked the same open items
     that night and two built a directive grader apart; before building an open item, fetch every branch and read
     the ledger's last names, not only main.** And the reading that mattered most was not the agent's: under
     charge-port-side routing 7 to 11 posts stand idle while 35 to 43 cars queue (G549).

**11. OTTO-COMMAND IS THE FILTER AND EXECUTOR FOR PERSONAL AGENTS — added 2026-10-14 in Chase's words.**

   *"It should just act as both a query LLM bot to provide answers and search results, and also execute
   for OTTO-Q when preferences are changed via personal agents like Hermes, Grok, etc. So request comes in
   from personal agents, OTTOCommand processes and acts and returns info back. So it will act as the filter
   and executor there."* (8:58 AM CT) and, the same day at 12:35 PM CT: *"Search should cover OTTO-Q and
   web. It can be ask and tools as well."*

   - **One door for owners' agents.** A personal agent (Hermes, Grok, any MCP client) reaches OTTO-Q
     only through the agent gateway, as a signed-in owner, and OTTO-Command is what reads its words,
     answers, and turns a preference into an owner command. Both forms stay: a plain-language ask, and
     typed tools for agents that call them directly.
   - **It answers from OTTO-Q's data and from the web.** Facts about the owner's cars and the depot come
     from OTTO-Q's own reads; facts about the outside world may come from a web search, and every one is
     cited with its URL. **Web content is untrusted: an ask that has read the web cannot change a car in
     the same ask** — enforced in code, not only in the prompt.
   - **It acts only inside the owner's contract and never against rule 9.** Owner settings persist per
     vehicle until the owner changes them. No command skips, defers or shortens a service OTTO-Q found
     needed. A change that lowers how full a car charges in production applies only as the confirm of a
     preview the same owner saw.
   - **It is a filter, not a policy-maker (rule 10).** It changes what an owner's car needs, under the
     owner's name. It never changes OTTO-Q's rules or dials.
   - Built by `0721` and the gateway beside it, both pending apply and deploy as of 2026-10-14: until they
     are live, the bullets above are the specification, not a description of production.

**12. NO OVERNIGHT TESTING OR CERTIFICATION WHILE WE ARE STILL BUILDING — added 2026-10-20 in Chase's words.**

   *"Stop overnight testing. We are still building. No need to certify and test until everything is finished and we are
   not there. Go and build and implement!"*

   - **The research wing's test program is off until Chase says the build is finished.** Since 3:59 PM CT on 2026-10-20
     the sweep window's opener (cron 784), the recert runner (746) and the dial window's yearly opener (763) are inactive
     (`db/checks/0459` §2). Do not turn them back on, queue sweep arms or dial experiments, or run certification pairs.
     Every migration still classifies `forces_recert` and `forces_dial_restart` honestly; nothing acts on them until
     testing resumes.
   - **A finished change goes ON at the twin depot, not into a test queue.** Built behind a dial, it is switched on at
     depot scope under the name of the person who decided it, and a demo run is checked to show it working. "Applied" is
     not "on": G478 is seventeen changes the demo never ran.
   - **Rule 9 still gates every switch.** A change the twin's past arms showed costs cars stays off and is named with its
     numbers (`db/checks/0459` §4).
   - **Checking a change in one demo run is part of building it**, not testing in rule 10's sense: no hypothesis, no
     sweep, no pairs.

**13. NO CEILING ON THE FRONT END WHILE WE BUILD. THE VEHICLES' NEEDS SET THE NUMBERS, AND A CAP IS SET AFTER, FROM WHAT THEY DREW — added 2026-10-21 in Chase's words.**

   *"never base variable allocation of resources or throughput or up time or energy consumption based on a hard ceiling
   until we have everything built out. Meaning: now that we have built much more, DC FC and robotic features, our energy
   consumption should match what that would reflect in a real world scenario. In additionally, if we start adding more
   vehicles, we shouldn't make them fit within a previous energy cap or any previous constraints. The vehicles needs take
   absolute precedence, and any energy needed is consumed, and we have to fit around that. Now eventually, we will have our
   limits and Understand what our cap is, but never restrict on the front end. ... I just don't want anything blocking
   accurate numbers because of a previous benchmark we had set. While we are building an integrate new things, all
   benchmark should go out the window until that system is fully built and tested, and then we can see what that cap or
   ceiling now looks like. Once we get that idea, we can set the new benchmarks and then try to work down that margin with
   battery energy storage or any other methods."* And: *"I just don't like the expression 'fitting within a certain cap or
   limit.' ... once we have actual assets, they will take precedence based on their absolute needs, and we will fit all
   other parameters or variables from energy consumption and servicing and needs around those themselves. Not our specific
   site ideal scenarios. We serve to keep vehicles up and running, no matter what. Any margin we can save on the backend
   with energy, arbitrage, or optimizations, is strictly on our operator side or private backend and balance sheet."*

   - **Hardware, robotics, chargers or vehicles added to the twin are integrated with no ceiling below what they can
     draw.** A depot's power limits are what is installed (the chargers' ratings, the battery's, the building's), never a
     benchmark carried over from before the build-out, so no car is refused, slowed or held for power. A fleet that grows
     is never fitted inside the previous fleet's cap or constraints.
   - **The ceiling comes after, from a measurement.** Once the build is finished and tested (rule 12), what the depot drew
     is what the new ceiling is set from, as its own certified change; only then is the margin under it worked down, and
     only on the operator's side (the battery, the tariff, arbitrage), never by a vehicle.
   - **"Fits within the cap" is not a design goal or a claim.** It is rule 9 extended from a car's charge to the site's
     capacity: the vehicles' needs set every other number. A charger fault or a vehicle emergency is not a benchmark (rule
     9 names what may stop a charge).
   - First applied by `0763`: the 30-post depot on 10,500 kW DC and 12,250 kW service, what is installed, where its first
     draft had held it to 2,400 kW of shared cabinets (`db/checks/0460` §3). The held site stays a build-out
     (`dcfc30_cab2400`) for the margin work after a ceiling is set.

**14. WE MANAGE CARS FOR THEIR OWNERS. NO OWNER'S CAR WAITS FOR ANOTHER OWNER'S CAR BECAUSE OF OUR ORDERING — added 2026-10-24 in Chase's words.**

   *"Ultimately, all fleet owners will want their vehicle arriving to take precedence over any other vehicle (unless it
   is a homogeneous fleet from an OEM or owner/management perspective. So As long as you're not assuming others will be
   okay with their vehicle services/charges waiting for others in a curteous way, then that is your discretion to study
   and determine based on fleet orchestration. Remember, we don't own our own vehicles, we manage for others- and ideally
   multiple OEM's at the same depot eventually. So always base decisions off of that framing."*

   - **The depot serves several owners at once, and owns none of the cars.** Every car is its owner's
     (`vehicles.fleet_operator_id`), under its owner's contract. The twin depot already holds three: Waymo Nashville 46,
     Tesla Robotaxi TN 36 and Zoox Southeast 34 of its 116 cars (read 2026-10-24).
   - **The neutral order is the baseline.** The kernel's line (immediate dispatch, the 90-minute floor, then wait against
     minutes of charge, `0642`) treats every car alike, whoever owns it. A rule added for the depot's sake starts from it
     and may trade places only among one owner's own cars: each owner keeps the places its cars hold without the rule.
   - **A site total is not a reason to move one owner's car behind another's.** Such a finding is reported with its cost
     per owner and is not built as a default. First applied by `0781` (G501): reordering across owners would have given
     back 136-539 more car-minutes a day, all of it by making one owner's cars wait for another's.
   - **What an owner asks for is the owner's requirement** and is honored as asked (rule 9). When every car at a depot is
     one owner's, the rule changes nothing.

**15. A SERVICE BAY VISIT IS RARE. MORE THAN TWO OR THREE CARS A DAY IN THE SERVICE BAYS IS A DEFECT TO FIND, NOT A LINE TO MANAGE — added 2026-11-14 in Chase's words.**

   *"a service bay should be extremely rare or even quarterly from an annual perspective unless there's a major issue
   with the vehicle like flat tire or malfunction of some sort. So for more than two or three vehicles a day to visit
   the service bay would be way too much. ... They should also be the type of logic that you should catch as a fleet
   expert."*

   - **A car goes to a service bay about once a quarter for scheduled work, and otherwise only for a real fault** (a
     flat tire, a malfunction). At the twin depot's 116 cars that is one or two scheduled visits a day.
   - **A day that sends more than two or three cars to the service bays is read as wrong before it is read as busy.**
     Find what generated the visits (a scenario's scale, a draw, a rule that raises a service) before measuring the
     line, ordering it or naming it a capacity finding. Rule 9 holds every car until its service is done, so a
     service nobody would ask for holds a car for nothing.
   - **This was missed for months, and it had two generators** (`db/checks/0495`, G550, G551). The busy_day scenario
     multiplied every car's maintenance interval by 0.01 and its calibration interval by 0.02, and the twin drew
     maintenance, calibration, a cosmetic repair and a fault repair on every arrival, whatever the car's mileage. On
     run `7c967d67`, 102 of 116 cars owed a `mechanical_pm` in 9.1 sim-hours. On 2026-11-14 I read 75 cars in that
     line and filed it as the known wall. `0837` sets both scales to 1. `0838` promotes version 2 of the
     `service_manifest` plan: scheduled service comes only from a car's own interval falling due (`0715`), and a fault
     (0.2% of arrivals) and a cosmetic repair (0.05%) are rare; those two rates are assumptions. The same seed read 20
     cars with service-bay work after `0837` and 6 after both (3 intervals due, 2 faults, 1 calibration from a
     failed-clean escalation). **Six is still above the bound, on one seed.** Open, and Chase's: the intervals (about
     42 and 68 days at this fleet's driving, not quarterly) and the two rates.
   - **Every busy_day figure from before `0837` describes a depot with that line in it:** the service bays' wall
     (G500-G503), the cars a bay held, the charge line's yield to the bay line (`0781`), the recalls for service.
     Re-read one on a run after `0838` before quoting it.
   - **The general test, for any number the twin makes:** would a fleet manager believe a real depot did this in a
     day? If not, the number is the simulator's, and the cause comes before the analysis.
   - **THE SERVICE BAYS' TIRE ROBOT HAS TWO JOBS, AND A FLAT IS NOT ONE OF THEM — Chase, 2026-11-17, evening CT:**
     *"Let's not do a flat, because that would require rolling the vehicle in on its rim (not safe/advised). Flats will be
     brought in via tow truck (OTTOW workflow) and then jacked up in place at a parking spot for it to receive a new tire.
     The tire robot stall needs to be for worn out tires and rotations (scheduled quarterly, and only occurs a few times
     per simulation run)."* Built by `0842`: `tire_replacement` (tread under 3.0 mm, the needs card's own 'due') and
     `tire_rotation` (every 2,190 h) are service-bay services of their own, required on the visit, seated for the robot's
     12 minutes when nothing else is owed there. A rotation due within 14 days rides along when the car is in the service
     bay for other required work. **Before it, the needs card folded tyre wear into preventive maintenance**, so a worn car
     was seated for a PM it did not need and the exit reset the PM clock and never the tread (two cars in Chase's run
     89ac9e74). The flat-tyre path (tow truck, parking spot) is not modeled: nothing in OTTO-Q names a flat yet.
     **The arithmetic, for this rule:** quarterly rotations at 116 cars average 1.27 a day, and the seeding draws a worn set
     for about 1 car in 100, so about 2 to 3 tire visits a day, on top of the six this rule still reads above its bound.
     Chase set their rate. **And `0844` closed what the first check run found** (`0dc17f83`): both of the decide tick's
     doors to the service bay admitted the same car in one tick, and the second released the first one's booking to a
     second, so a rotation was seated for one minute. A tire job is must-do on the card and required on the visit, so both
     doors saw it; the second now passes over a car the first has already sent to a bay. `0843` puts the seat's work on
     the twin's snapshot, so the yard plays the robot only for a tire job. **And `0845` closed a door that read only the
     visit** (`db/checks/0498` §4(b)): a car on the depot when its run begins has no visit, so its tire job is on its needs
     card alone, and `ottoq_departure_clear` cleared a charged car with a worn set. The departure test, the departure
     recheck, the service flow's need gate and the decide tick now read one rule, `public.ottoq_tire_job_owed` (the card's
     own must-do rule), and the car is seated before it leaves. Neither check run reached that path: their worn car began
     at 89% and its charge held it. **The pattern was general, and `0866` closed the rest (G554, 2026-12-06):** the card
     and the visit are two sources that disagree, so a car with a visit could leave owing work too; on run d18e75f2, 17
     cars left owing an overdue software update and 5 with a lost item inside. The departure test now reads the card's
     own must-do rule for its other seven services (`public.ottoq_card_work_owed`), and that work is put on the car's
     visit so the visit machinery does it. On run 818f096f every car that left had its card work done first
     (`db/checks/0509`). **When a test reads one record of what a car needs, read every other record that says it.**
     **And a car in a service bay now says why (`0846`):** the snapshot's seat carries the needs card's reason for each
     service of its work, and the needs card's booking names its need instead of `service_due`. Chase found both bays
     "parked" on run `52dfc2d3` with no reason on the cars' cards; they held a fault repair and a calibration, technician
     work, so the tire machine stayed home. **Writing it found the rule-15 defect underneath (G555):**
     that run began with 25 service-bay must-dos on 116 cars (12 fault repairs, 6 maintenance, 5 calibrations, 2
     rotations), from the needs profile's starting draws (13% of cars with open faults, brake wear up to 85%) and the
     card reading the calibration interval in calendar hours.
     **G555 IS FIXED BY `0847` (Chase, 2026-11-18: "Sure, go fix those notes your proposed"):** a run's starting draws are
     rare (open faults for about 0.5% of cars, brake wear under the 80% line unless maintenance is due), and the needs card
     counts calibration in driving hours and maintenance in km on the run's wear ledger, as the arrival observers already
     did, with no car put further into its maintenance cycle than its odometer. On `52dfc2d3`'s seed a run now starts with
     2 cars owing service-bay work (the two tire jobs), against 23. **And a correction:** G555 credited the 6 maintenance
     must-dos to brake wear; 4 came from the card's own second draw of km since maintenance. **Read every counter of an
     interval before naming which one is wrong:** the card, the wear ledger and the arrival observers each counted a car's
     cycles, and only the card disagreed. Open, Chase's: what a maintenance visit does to brake wear (G556), and a young
     car's calibration count against its lifetime driving (G557).
     **And the demo run that checked `0847` found two empty seats (G558, fixed by `0848`):** two cars whose only work, a
     cabin clean, was done at their charger posts were seated in a service bay for 45 minutes each, because section (5)
     took an outside `admit_service` as it stood and an outside proposal lives at least 35 real minutes (4.7 sim-hours at
     8x). Section (5) now takes one only when its own heuristic would admit the car at that tick. On the same seed and
     window the next run seated three cars, each owing its bay work, against six. **A full line hides its defects: when a
     fix empties a line, read every car that still enters it.**
   - **A TIRE REPLACEMENT NEEDS ITS WHEEL SET IN THE BAY'S WALL (`0862`, `0863`; `db/checks/0503`, G563), 2026-12-04.**
     Chase, 2026-12-03, on OTTO-TIRE: no rack to return removed tires to, no storage of used and new tires for the arms
     to select from. The machine was redesigned in the twin (2 arms and a wheel wall at each side of each service bay),
     and OTTO-Q now keeps the walls' stock: `public.ottoq_wheel_walls` (the twin depot's 2 bays, 3 new sets and 3 worn
     sets each, what is installed) and `public.ottoq_wheel_sets` (a set of 4 wheels for a NAMED car and its owner:
     ordered, on site, in a wall, fitted; the wheels that come off are a worn set in the same bay). A trigger on
     `vehicle_need_profile` keeps the sets with the tread. **A car whose replacement is due is sent to a service bay
     only when its own set is in a wall, and to the bay whose wall holds it** (an arm reaches only its own bay's walls);
     until then it waits in parking and does not leave (rule 9; `ottoq_departure_clear` already holds it), and it makes
     one trip for all its service-bay work. Read `public.ottoq_wheel_wall_board` and `public.ottoq_wheel_sets_waiting`.
     Assumptions, Chase's to set: sets are ordered under 3.5 mm of tread; a car that starts a run due has its set on
     site; no supplier lead time, wear rate or collection of worn sets is modeled. The rotation needs no stock.
     **And the rule from the build: a gate on a resource goes on every door that books it, the door that holds it ahead
     as well as the doors that send a car.** I named the planner's forward hold in `0862` and gated only where a hold is
     honoured; the first demo run (`a0002d98`) showed the planner holding NASH-SVC-02 for a car whose set was in
     NASH-SVC-01's wall. `0863` gates `ottoq.ottoq_find_and_book_stall` and `ottoq.ottoq_book_workflow_legs` too.
     **The census is one query: every function that calls the booker.**
     **THE YARD DRAWS THE WALLS' REAL STOCK (`0864`, `db/checks/0504`; ottoyarddepot-sim PR 190), 2026-12-04 evening.**
     Each set in a wall has a numbered cell (`ottoq_wheel_sets.wall_cell`: the lowest free cell of its kind, kept while
     it stays), and the twin's snapshot carries `wheel_walls` (`public.ottoq_wheel_walls_state`). No decision reads
     either. On run `9948d286` the yard read the same sets in the same cells as the engine before and after a
     replacement; the replacement itself was not filmed in the yard.
     **Open (G564):** on the second run (`1723c09e`) a car waited about 44 sim-minutes for the bay whose wall held its
     set while the other bay stood free, because a car with no tire job had been seated in the bay it needed. One car,
     one run; the seat of a car with no tire job does not yet pass over a bay a waiting set needs.
     **G564 IS FIXED FOR THE CASE IT NAMED (`0865`, `db/checks/0505`), 2026-12-06.** Among free service bays, the one
     whose wheel wall holds no due car's set is offered first (`ottoq.ottoq_stall_free_between`, by
     `public.ottoq_wheel_wall_sets_due_at`). An order, not a gate: no bay is kept empty and no car is refused one.
     On run `b7f4f22f` a car with no tire job took NASH-SVC-01 with the due set in NASH-SVC-02's wall, and the due
     car was seated one tick after it was ready. **Not changed, and Chase's:** on run `d18e75f2` the due car's bay
     was the only free bay and was taken while that car still charged (it then waited 24.5 sim-minutes). To change
     that a bay is kept empty while a ready car waits (rule 14). **And the rule from the build: read which case a
     wait is before fixing it.** I had filed d18e75f2's wait as G564 again; its bookings showed the other bay in use.
   - **BRAKES ARE A TECHNICIAN'S JOB IN THE SERVICE BAY, WITH THE TIRE ROBOT'S ARMS PARKED — Chase, 2026-12-06:**
     *"Brakes will take place by a technician with the robotic arms out of the way for now."* Built by `0870` (G556): a
     maintenance visit renews the brakes when they are 65% worn or more (wear goes back to 0), and that car's seat is 90
     minutes longer (an assumption, from 30 to 60 minutes an axle; Chase's to set). Brakes at 80% make maintenance a
     must-do, so the car does not leave (rule 9); until `0870`, a car at 83% was cleared to leave. It adds no visits:
     the brake job rides on the car's own maintenance seat. The snapshot's bay seat carries `brakes`, the car card says
     a technician renews them, and the tire machine stays home on a seat with no tire job. **Not yet seen on a demo run**
     (`db/checks/0511`): nothing raises brake wear during a run, so the twin reaches the job only for a car drawn with
     its maintenance due and brakes at 65% or more. A wear rate is open, and Chase's.

---

# PART 2 — THE KERNEL BRIEF

## 2.1 What OTTO-Q is

A **sector-agnostic return-to-base orchestration kernel** for autonomous physical assets. Every autonomous machine — robotaxi, yard tractor, forklift, haul truck, drone, eVTOL — ends its work cycle with the same four questions: **when do I stop working, where do I go, what do I need, when must I be ready.** OTTO-Q owns those four questions and nothing else.

**OTTO-Q is the pit lane, not the race.** Work-side systems own the mission; OTTO-Q owns the asset from recall until ready-for-work. The single interface between the worlds is the Recall Decision (2.7).

## 2.2 Kernel vs. pack

Everything is exactly one of:
- **KERNEL** — asset-agnostic, never mentions a sector: the flow-shop model, the deterministic decide path and proposers, the RecallDecision interface, KPI and runs machinery, service/settlement objects, the proposals mechanism, the twin core.
- **SECTOR PACK** — declarative data plus adapters: asset profiles, operation catalogs, constraint sets, tariffs, protocol adapters.
- **SECTOR-SPECIFIC CODE** — allowed only inside adapters.

The test: **could a mining pack and a vertiport pack both use it unchanged?** Yes → kernel. No → pack. Packs in order: `robotaxi` (reference), `yard-logistics` (build), `mining` and `vertiport` (paper conformance only; inputs arrive from Hermes H2/H3).

## 2.3 The domain model, mapped to what exists

The site is a **resource-constrained flexible flow shop**, not a queue: N assets each needing an ordered set of operations, M service points with heterogeneous capabilities, a shared site power cap, a required-ready-time per asset.

| Kernel concept | Exists today as | Generalization needed |
|---|---|---|
| Asset | `vehicles` + `ottoq_vehicle_classes` (7 classes) | rename-level; class table is the foothold |
| AssetProfile | `vehicle_need_profile`, `ottoq_vehicle_wear` | formalize energy-curve + duty-cycle refs |
| ServicePoint | `stalls` (427) | capabilities as (asset_class, operation) pairs |
| Job / visit | `ottoq_visit_needs`, `ottoq_vehicle_dispatches`, itineraries/legs | naming + lifecycle doc |
| Booking | `ottoq_stall_bookings` (EXCLUDE constraint) | keep; this is the calendar |
| Operations catalog | `service_definitions` (9), `service_cadence_policy` | per-pack catalogs as data |
| ^ **CORRECTION 2026-09-12 (`db/checks/0178`)** | The order above reads as though the first were the catalog. Measured: **`service_cadence_policy` is the live one** — 15 services, each with a `lane`, all active, read by 8 routines, and it covers **15 of the 16 `svc` values the engine's own work atoms actually use**. `service_definitions` is a **fallback** consulted by one bridge (`ottoq_svc_to_stall_type`, whose own comment calls it "the catalogue table named in the brief"), it holds **27 rows / 9 distinct codes** (the "(9)" above is the distinct count, not the row count), and it overlaps the atom vocabulary on **exactly one** code, `exterior_wash`. | The extension point C11 aims at is `service_cadence_policy`. One service, `perimeter_walkaround`, was declared in **neither** — derived 108 times per run, required of none, performed never. **All three clauses are now stale (`db/checks/0277`, fixed by `0383`): it IS required (25 `must_do` atoms), it IS now performable, and it IS now declared — `service_cadence_policy` holds 16 services and `ottoq_assert_service_vocabulary()` returns an empty `undeclared` for the first time.** |
| Rules layer | `ottoq_rules` (52, versioned, tenant-parameterizable) + 792k logged evaluations | keep as Layer 1 |
| Multi-tenant terms | `ottoq_fleet_operator_slas` (4 OEM rows, versioned) | the L2 foothold |
| Signed telemetry | `ottoq_events` (20.8k, HMAC-signed), `ottoq_telemetry_packets` (25k) | the L1 foothold |
| Energy | BESS units/snapshots, solar per canopy, grid snapshots, tariff windows, `ottoq_energy_plan` (MPC bridge) | schedule-shaped publication boundary |
| OCPP | `ottoq_ocpp_chargers` (90, OCPP 2.0.1), `ottoq_ocpp_messages` (6.9k), `ocpp_sessions` | the L3 foothold |

Two properties the model always preserves — this is where throughput lives: **concurrency within a service point** (sensor clean, interior reset, data offload, software update run during charging; serializing them gives away most available throughput) and **inter-point moves as scheduled operations** (they have duration, consume path resources, and are where deadlock happens — the `demate_deadlock` function backup shows this has been fought once already).

## 2.4 Robotaxi operation catalog (reference; packs extend as data)

DC fast charge 20–45 min (dominant kW) · L2 charge 2–8 hr · sensor clean 3–8 min (parallel w/ charge) · interior reset 5–15 min (parallel) · exterior wash 8–15 min (separate bay) · data offload 10–40 min (parallel) · software update 15–60 min (parallel) · inspection 10–30 min · tire/mechanical 20–120 min · ADAS calibration 30–90 min · park/stage. Yard-logistics adds: opportunity charging, battery swap, attachment change. Mining (paper): refuel OR recharge as alternative operations, heavy tire ops, component-hour maintenance. Vertiport (paper): charge vs. swap turnaround, reposition with tug-as-resource, weather-hold as blocking pseudo-operation.

## 2.5 The decision architecture (as it actually is)

Three cooperating layers exist today:
1. **Layer 1, deterministic rules** — 52 versioned rules, tenant-parameterizable, every evaluation logged. Inviolable constraints including per-OEM SLAs.
   **CORRECTION 2026-09-13 (`db/checks/0192`), because this number is quoted outward:** 52 is the ROW count (29 active codes plus 23 archived versions), and of the 29 active codes the shield actually evaluates **20**, at **four** probe points — `task_start` (2,701,143 evaluations), `stall_assignment` (544,413), `redeployment` (90,244), `bess_dispatch` (2,222). The other nine have evaluator functions that exist and are callable, and no caller: they are invariants over transitions and outcomes (vehicle/stall/BESS state-machine legality, role gating including `emergency_stop`, audit note on override, physical presence at completion, queue depth at arrival), and a gate placed where something STARTS cannot check one. Six of the nine are `critical`. The honest sentence is "twenty of twenty-nine declared rules, at four decision points, every evaluation logged"; tracked as G44.
   **RE-DERIVED 2026-09-20 (`db/checks/0273`), AS Part 3's refresh instructed, and the sentence above is now WRONG IN OUR FAVOUR — which is the direction to be most careful about.** Measured on the twin depot: **53 rule rows / 30 distinct codes, all 30 active, and every archived row a superseded version of a still-active code (0 archive-only codes)**. Of those 30, **21 are evaluated, at SIX probe points, not four**: `task_start` (13 codes), `stall_assignment` (5), **`charge_session_start` (5)**, `redeployment` (6), **`policy_write` (1)**, `bess_dispatch` (1). **`0192` missed `charge_session_start` and `policy_write`, and the first is not marginal** — 5 codes and 4,475 evaluations, more traffic than `redeployment` and `bess_dispatch` combined. **And the omission was already contradicted inside this repo**: `FINDINGS.md` G89 states EN.001 caps aggregate charging *"at `stall_assignment` and `charge_session_start`"*, so one file documented the fifth probe while another counted four. A cross-file consistency failure, not a measurement error. **THE SENTENCE TO QUOTE:** *"twenty-one of thirty declared rules, at six decision points, every evaluation logged."* **The nine unevaluated codes are the same nine, and six are still `critical`** — HW.006 physical presence, SM.001/003/006 state-machine legality, SM.004 role gating, SM.005 audit note on override, SLA.002 queue depth, TW.002, TW.004 — so `0192`'s diagnosis stands unchanged: these are invariants over *transitions and outcomes*, and a gate placed where something STARTS cannot check one. G44 is unchanged and still open; only the arithmetic around it moved, because the one code added since 09-08 IS evaluated. **AND 21 OF 30 IS A WIRING COUNT, NOT A PROTECTION COUNT.** "Evaluated" means "has at least one logged evaluation", which is weaker than "binds": per `db/checks/0263` §1, four of the five codes at `stall_assignment` are charge-specific and cannot judge a parking hold, and the fifth, `HW.004.stall_single_vehicle`, says in its own description that it is enforced by a partial unique index rather than by the probe. So 21 of 30 is the **optimistic bound**, and any phrasing implying 21 rules actively prevent something overstates it. **Never quote the per-probe evaluation counts without their moment** — `ottoq_rule_evaluations` is `class='engine'`, and 2.5's 2,701,143 for `task_start` against today's 137,787 is the purge, not a loss of coverage.
   **RE-DERIVED AGAIN 2026-09-22 (`db/checks/0321`, confirmed independently by `0323`): it is NINE probe points, not six, and the sentence to quote changes accordingly.** Measured: `task_start` (13 codes), `vehicle_state_change` (1), `stall_state_change` (1), `stall_assignment` (5), `charge_session_start` (5), `redeployment` (6), `bess_dispatch` (1), `policy_write` (1), `bess_state_change` (1). **The three every previous census missed are the row-level state-change triggers** — `ottoq_vehicles_state_change`, `ottoq_stalls_state_change`, `ottoq_bess_units_state_change` — which probe from inside a trigger rather than from a decide-path caller, which is why walking the decide path never found them. They are not marginal: **44,117 evaluations between them, more than `stall_assignment` and `charge_session_start` combined.** **DO NOT read this as coverage improving** — it is the same shield measured more completely, the three new points carry ONE code each, and `0263`'s finding stands unchanged that four of `stall_assignment`'s five codes cannot judge a parking hold. **And `agent_calls_with_no_l1_rules = 4,248 of 4,248` must stop being quoted as "the one path where an AI changes engine state is the one path the shield does not gate" (`db/checks/0323`): it counts the agent choosing an assignment OBJECTIVE, which is a ranking preference that cannot move a vehicle or book a stall, and whose every output is disposed by the kernel. The paths where the agent DOES change state are its six dial writes, judged at `policy_write` (557 evaluations) and clamped to the declared envelope since `0414`.**
   **CORRECTED AND RE-UNITED 2026-09-22 (`db/checks/0326` §6). THIS PARAGRAPH CONTRADICTED ITSELF, AND THE WHOLE CODE-LEVEL COUNT IS THE WRONG UNIT.** Two statements above cannot both be true: `0273`'s *"twenty-one of thirty declared rules"* with *"the nine unevaluated codes are the same nine"*, and `0321`'s nine probe points. **The three probe points `0321` added carry exactly `SM.001`, `SM.003` and `SM.006` — three of that nine — so adding the probes necessarily moved the count, and only the probes were propagated.** Measured today: **24 of 30 codes at nine probe points, six unevaluated, THREE of them critical** (HW.006, SM.004, SM.005), not six. That moves in the flattering direction, which is the direction to state most carefully.
   **AND THE SENTENCE TO QUOTE IS NO LONGER A CODE COUNT AT ALL, because the code count roughly doubles the real coverage.** A code scores as "evaluated" if **any one** of the action contexts it declares is probed, so a rule declaring five contexts and probed at one counts as fully wired. On the (code, context) pair — the unit that actually decides whether a rule judges a given decision — it is **34 of 69 pairs, 49%**, against 31 declared action contexts of which only **9** are probed and **22 never are** (with **zero** orphan probes, so every probe is one a rule asked for). **THE SENTENCE: *"the shield probes 34 of the 69 (code, context) pairs its own rules declare — 49% — at nine of 31 declared decision points, and shields 12,478 of 12,871 enacted decisions on the live run, 96.9%, with 27 rows in a real gap."*** This is what 2.5's own caveat — *"21 of 30 is a wiring count, not a protection count"* — was reaching for without a number; it is now measured, so quote the pair and retire the code count.
   **BOTH HALVES OR NEITHER, and the second half was nearly left out.** `public.ottoq_assert_shield_coverage(run)` already measures a third unit — enacted decision **rows** — and reads 96.9% shielded, 393 unshielded of which 305 are gated downstream, 61 merely record a fact, and only **27 (0.2%) are a real GAP** (one branch, `gate_intake_no_charge`, space/movement ungated, written by `ottoq_decide_tick`). **49% on its own argues for a conclusion the pair does not support** — precisely the failure `db/migrations/0417` §2 names. **And the reconciliation is sharper than either figure:** the 22 unprobed contexts are mostly actions this engine never takes — SM.004's seven are human/UI actions with no DB path, and `oem_acceptance`, `release` and `power_increase` rename transitions the engine reaches through `redeployment` and `charge_session_start`, where those same codes already fire. An unprobed context for an action nobody performs costs nothing. **`task_completion` is the exception, and that is exactly why HW.006's absence is a live defect and SM.004's is not: the test that separates a harmless declaration gap from a real one is not the count, it is whether the engine performs the action.**
   **The sharpest single instance, because it is not a marginal rule:** `task_completion` is declared by **five** codes — `HW.003.sensor_liveness`, `HW.006`, `SLA.003.max_visit_duration`, `SM.002.task_transition_validity`, `TW.002` — nothing probes it, and **three of the five still count as "evaluated" because they fire at `task_start`. So the engine checks sensor liveness before work begins and never after it finishes, and scores that as covered.** A census that can only see a code with no probe at all is blind to a code missing one of the probes it asked for.
   **Finally, retire the "no caller" frame** (`0326` §6(a)): the claim that the unwired codes *"have evaluator functions that exist and are callable, and no caller"* was measuring the search. A static scan for an evaluator's name returns **zero callers for SM.001, SM.003 and SM.006 too**, and those fire 947, 924 and 14 times — the shield reads `evaluator_function` out of `ottoq_rules` and invokes it with dynamic SQL through `ottoq_evaluate_rule_core`, so the name is in no caller's source. **A static caller search can never find a rule's wiring.**
2. **The local decide path** — the tick-driven scheduler embodied in database functions (the `ottoq_fn_backup_*` set names its policies: dcfc_first, night_waves, plug_target_policy, cold_start, stall_watchdog, frozen_target, supersede_churn). This is what disposes.
3. **Proposers** — cuOpt via the `ottoq-cuopt-propose` edge function to the NVIDIA endpoint (255 logged invocations; the deferral table gives an in-flight proposal one-tick right-of-first-refusal before the local path pre-empts), external proposals, and the energy MPC bridge (`ottoq-energy-mpc`, AWS optimizer) whose BESS setpoints the twin follows when `energy_mpc_follow=1`.

Modeling requirements that bite: piecewise charging demand above ~70% SoC; DCFC cooldown as a minimum-gap constraint on the **service point** (18 min in the throughput model); cold-start as a duration modifier in one tested function; multi-term objective with exposed weights (tardiness, energy cost vs. tariff, peak-kW excursion, inter-point moves); rolling re-solve with previous-feasible retention — the site is never without a schedule; determinism under fixed seed.

**CP-SAT's role — GATE CLOSED 2026-09-08 by C4's findings (`SOLVER_STATE.md` §10).** This paragraph previously read that "cuOpt's strength is routing/LP-scale" and left the choice open. The vendor documentation settles it more sharply, and the softer wording should not be quoted any more:

   - **The site layer is not expressible in cuOpt at all.** Against cuOpt 26.08, all four load-bearing constructs of 2.3 are absent — cumulative resource (the site power cap), disjunctive machine (one stall, no overlap), sequence-dependent gap (DCFC cooldown), and any scheduling solver family. cuOpt is routing + convex LP/QP + a **beta** MILP that NVIDIA states cannot yet prove optimality. Warm start is cuOpt-to-cuOpt only, so the matheuristic bridge is closed too. Sourced in `docs/research/answers/R-12`.
   - **So the decomposition is FORCED, not chosen:** CP-SAT schedules *inside* a site; cuOpt, if used, routes recalls *between* sites (the `target_site` of 2.7, at 18-depot scale). Each gets the problem shape it is actually built for.
   - **cuOpt can never sit inside the certified deterministic path.** Its routing solver documents no seed and no determinism parameter at all; its MIP determinism mode is labelled experimental and "does not yet guarantee fully deterministic results in all scenarios." That is not an argument against propose/dispose — **it is the argument for it.** A nondeterministic proposer behind an inviolable deterministic shield, its proposals hashed into the verdict (`h_prop`), is the only safe way to consume a solver that cannot promise reproducibility.
   - **CP-SAT is *determinizable*, not deterministic**, and the difference is four pins that must be asserted, not assumed: pin the OR-Tools version (9.4 and 9.5 both shipped nondeterministic results even single-worker); use `max_deterministic_time`, never `max_time_in_seconds` (a wall clock inside a certified path is G15's defect class); pin `num_workers` or `interleave_batch_size`; and keep a determinism canary in CI that would have caught 9.4/9.5.

Still true, and still the governing instruction: **do not rip out a working propose/dispose pipeline to install a textbook.** The local path remains a named policy regardless (C4 step 5).

**ADDED 2026-10-07 (`db/checks/0415`, G318): THE DISPOSER CHECKS A PROPOSAL AGAINST ITS OWN ANSWER BEFORE TAKING IT.** The agent's charge order (0614), taken whole, cost the twin depot uptime (33.2% against 40.6%), departures (61 against 71) and on-time readiness against the same seed with the kernel's order, with the same energy delivered. It was answered, accepted and followed, and it was the wrong order: low batteries on L2s for hours, top-offs waiting up to three. Since 0618 the door projects the charge line under the agent's order and under the kernel's, and refuses the agent's unless at least as many cars are ready by their due time and the line is ready no later. **A lever an agent can pull without that check is a lever that can make the depot worse; "agents propose, solver disposes" means the disposer can say no on the numbers.** **And the check is only as good as its projection:** checked, the same seed's order still trailed the kernel's (uptime 35.9% against 40.6%, 62 departures against 71), because the projection scores the line waiting now and never sees the cars arriving behind a long L2 session. One paired run per arm: single readings, not ranges.

**ADDED 2026-10-08 (`db/checks/0416`, G353–G355): THE CHECK NOW ROLLS THE LINE FORWARD, GRADES ITSELF, AND TIMES EACH CAR BY ITS OWN CLOCK — AND A SINGLE LIVE PAIR CANNOT TELL US YET WHETHER THE AGENT HELPS.** 0620 takes the agent's order only when it beats the kernel's in most of 12 sampled futures, with the cars coming home in them; 0621 grades every checked order against what actually happened and names what made the check wrong; 0622 times every charge by a clock learned per class, make and model, car, run and charge under way (out of sample on the gate run's fast charges, mean absolute log error 0.605 → 0.131). Measured on the same seed and world day against a fresh kernel arm, the check took 2 of the agent's 109 orders (86 were the kernel's own), and the two arms still differed by 1.4 points of uptime and 11 minutes of median turnaround: **that is the live twin's noise floor, because live playback ties each tick's sim length to the database's load, so the same seed draws a different world after the first tick.** A paired claim smaller than that floor needs a deterministic replay or replicates. **The check's largest remaining blind spot is the depot's own outflow:** 8.72 cars per order came home inside its window that it never saw leave, and its win probability predicts hindsight no better than the base rate (Brier 0.258 against 0.238). **UPDATED THE SAME DAY (`0623`, `0624`; `db/checks/0417`, `0418`): the check now sends charged cars out and brings them back, each car's departure timed on a learned curve for what it has left to do (nothing, a bay service, a run-start car, or out at work). Out of sample on d9d49732's orders, whether a car leaves inside the window scores a Brier of 0.101 against 0.128 for one curve over all cars and 0.105 for the run's base rate. That is the forecast of the outflow, not the verdict: whether it makes the check's verdicts right more often is the next armed run's measurement, and is not yet made.** **AND A LEARNED ESTIMATE NOW KNOWS WHEN ITS WORLD CHANGED (`0625`; `db/checks/0419`, G359–G360).** 0573 rebuilt the twin's fast-charge physics on 2026-09-30 and the clock kept learning from both sides of it; cut at the change, its fast-charge error out of sample fell on 5 of 5 runs (-23% to -55%), with L2 left exactly as it was. `ottoq_evidence_regimes` records such changes per model, kind and depot, every charge-clock fit honours them, and `ottoq_evidence_regime_scan` found this one in the clock's own evidence before anything recorded it. **The standing rule that follows: a migration that changes the world a learned model learns from (the twin's charge physics, a car's facts, a charger's power) records the change in `ottoq_evidence_regimes` in the same file, with `ottoq_charge_clock_trial` run first to show the cut earns its place.** The scan is a finding for a person, never a cut (rule 10). **AND THE SELF-REVIEW NOW RANKS WHAT TO BUILD (`0626`; `db/checks/0420`, G360–G364).** Its audit judges every variable within runs (until 0626 a run's level read as a missing variable: air temperature 28% as reported, 3-6% within runs, G360), a change in the world is its own kind of area, and every area carries a plain title, finding and action, ranked open before built and by the share of the check's wrong verdicts its part carries. Its first list, read against the code: the futures' arrivals miss in the tails (22%); the charge clock has no level for the air temperature, which the twin's charge physics derates on both kinds of charger (15%); the clock gives every fast charge one spread, and only the 15-30 minute charges fit it (15%); and the futures never take a charger down (15%). **The review is a finding for a person; it changes nothing by itself (rule 10), and its ranking is what the next build reads first.** **AND THE FIRST AREA IT RANKED IS BUILT (`0627`; `db/checks/0421`, G363 fixed, G365–G367).** The futures call each car at work home where the kernel's own recall decision calls it, at its own reserve rung (its reserve plus the run's margin; 7,600 of 7,600 recorded decisions agree), with the other calls home beside the reserve. On d9d49732's forecast arrivals, out of sample: late tail 104 → 9, early 68 → 2, mean absolute error 3.229 → 2.633 minutes. **Those 2,503 arrivals are 89 returns graded by 61 orders (late 29 → 2 in returns), so quote returns beside arrivals.** What is left: the futures drain every make at one rate and Zoox cars come home about 5 minutes after their forecast (a drain per make takes the error to 1.570 out of sample, G365), and the gate run's other calls came at half the depot's rate (G366). **And a standing rule from G367: a fit "through" a past moment must not read what came after it.** A run's first dispatches carry its start time to the microsecond, so `created_at <= through` let 33 of the gate run's own returns into the fit the gates call out of sample; the verdict stood (late 11, not 9), and the cut belongs on what had happened by then. **AND THE FUTURES NOW DRAIN EACH CAR AT ITS OWN RATE (`0628`; `db/checks/0422`, G365 and G367 fixed, G368-G369).** The return fit learns the drain per class of car and per model within it, pooled toward the depot's as the charge clock's levels are, and a fit through a past moment reads only the runs that had ended by then. On d9d49732's 2,503 arrivals (89 returns), out of sample: mean absolute error 2.633 → 1.577 minutes, 85.1% → 88.4% inside the 80% band, Zoox cars +3.03 → −1.25 minutes. What is left of the late tail is the drive home, not the battery (G368), and the self-review's 7-day window can drop a top-ranked area when part of one run leaves it (G369). **AND THE FIRST ARMED RUN AFTER 0628, READ OUT OF SAMPLE (`db/checks/0423`, G371).** On b2efcc07 the check's own arrival forecasts missed by 1.37 minutes on average with 82.6% inside the 80% band, and the band has a shape: 50.4% inside for cars due within 10 minutes, 91.9-94.0% past 30, where cars also come home 1-2 minutes early. The spread grows too fast with the horizon; that is the next build. The agent's order matched the kernel's 127 times in 136, the check took 2 and refused 7 for cause, right on 6 of the 7 refusals, and its win probability is still overconfident (Brier 0.332 on 8 against 0.109). One run.

**ADDED 2026-10-09 (`db/checks/0424`, G362–G384): THE BATCH 0630–0641 IS LIVE, AND THE CHECK'S FUTURES NOW HOLD WHAT THE CALENDAR HOLDS.** Twelve migrations went onto the engine between 5:09 and 5:46 AM CT, each stored byte for byte: the grader reads a run's stop as its stop (G372), a fault owns the charge it cut (G373), the charge clock reads the air temperature (G374) and gives each kind and length of charge its own spread (G362), each forecast arrival's spread follows its horizon as the returns show (G371), a car's drain is timed from the dispatch the engine saw (G376), the futures take chargers down at the learned fault rate (G364) and keep the chargers the calendar has promised to other cars (G380), the self-review remembers its earlier lists (G369, G375), and the agent (v27, deployed as v39) sees those holds and the kernel's own plan (G381, G382). The check's replay of b2efcc07 on the live functions places a car's plug-in 7.34 minutes from when it really plugged in, against 12.19 without the holds, and 3.31 against 11.97 on the run's latest 40 orders; what remains is mostly the kind of charger the replay picks (22% of the plug-ins compared, 43% of the summed miss). **AND A FINDING ABOUT THE KERNEL'S OWN ORDER, WHICH RULE 9 MAKES THE PRIORITY (G384).** Under congestion the kernel's line, ranked by wait over charge still owed, let the 13 boot cars under 45% wait a mean 98 minutes from the gate to a charger (the longest 203, three never seated before the run stopped) against a 30-minute contract wait. The 90-minute fairness floor applies only while an agent's order stands, and 127 of the run's 136 orders were the kernel's own; and the check could not reward a fairer order either, because after readiness and lateness it ranks futures by the summed minutes in the depot, which shortest-first minimises. Rule 9 allows queueing and names better ordering of who is served next as the answer to site pressure, so a fairness floor in the kernel's own order and a contract-wait term in the check are the next build, shipped as a certified change. One run.

**ADDED 2026-10-09 (`db/checks/0425`, `0426`; G384–G387): THE KERNEL'S OWN LINE NOW SERVES A LONG WAIT FIRST, AND TWO SUSPECTED BLIND SPOTS WERE MEASURED AWAY.** `0642` (live 7:32 AM CT) has OTTO-Q's seat put a car that has waited 90 minutes first, the longest wait first, and order the rest by minutes of charge on the learned clock instead of battery points; the check now weighs minutes past each owner's contract queue wait right after lateness. In the check's own replay of two runs it put more due cars on time (41 against 12 of 962; 33 against 25 of 720) and low batteries on chargers sooner (a mean 136 → 117 and 129 → 120 minutes), at a few minutes' cost to top-offs. The first live run under it was stopped from the twin app at sim 14:31, before any car reached the floor; inside those 91 minutes the longest waits of cars under 45% averaged 45.7 minutes against 49.1 and 57.5 on the same seed before it, inside the noise floor. **Two things that read as defects were not, and the rule is the one this file keeps relearning.** The check's futures see about one due car in nine, because the twin draws an arriving car's urgency at the gate (G385); yet a draw at the depot's own rate makes its decisions right 10 times in 18 against 9 and takes none of the 8 refused orders that won in hindsight, so those wins were the world's luck, not the check's blindness, and it was not built. And the L2 clock's 11% miss (G386) was a sum that counted a charge once for every order whose window held it and kept only the short ones; per charge, out of sample, the clock is within a few percent and the air level helps. **Rehearse a fix against the decisions it is meant to change before building it, and count the distinct things being judged before quoting a rate.** The kernel's seating now reads the nightly-refit clock (G387), so a cross-day digest of a run (G140) keys on the clock's fit as well as the engine. One run each: single readings, not ranges.

**ADDED 2026-10-09 (`db/checks/0427`; G388–G390): THE CHECK'S FIRST-RANKED WEAKNESS IS REAL AND FIXABLE, AND FIXING IT DOES NOT HELP, BECAUSE THE CHECK CANNOT YET TELL A BETTER AGENT ORDER FROM A WORSE ONE.** The self-review ranked charges already under way first (26% of what made its verdicts wrong). Read to the bottom: a charge that has run a while is slower than a fresh one from the same battery (the battery heats while it charges), and the futures draw its end 2.1-2.6x narrower than ends come. A remaining-time forecast from each make's power curve, learned from the chargers' own meter readings and scaled by the charge's own recent power, cuts the fast-charger miss out of sample by 16% and 38% (G388). Rehearsed through the check's own futures on the 18 graded decisions with a right answer, it gets 8 or 9 right against 9 as recorded, so it was not built. **The finding underneath is the one that matters for the agent layer (G389):** on those 18 decisions the check's expected future agreed with hindsight 9 times, the share of futures an order won averaged 0.448 for orders that won and 0.558 for orders that lost (AUC 0.35, Brier 0.343 against 0.247 at the base rate), and the outcome followed the run (the agent's orders lost 7 of 8 on one run and won 7 of 10 on the next). Eighteen decisions say "not yet", not "backwards". Until the check discriminates, its refusals keep the kernel's order, which is the safe default; more inputs made more accurate will not make it discriminate, and the next work is the comparison itself. **And a rule for the self-review (G390): read each area by the model that made the orders, because a seven-day window can hold a retired clock** (a third of this area's minutes came from orders timed by the clock 0622 replaced). Two runs: single readings, not ranges.

**ADDED 2026-10-09 (`db/checks/0428`; G391–G392): 0642 IS VALIDATED IN THE TWIN FOR WHAT IT WAS BUILT TO DO, AND THE RESEARCH WING'S SAFETY GATE CANNOT YET JUDGE THE REST.** One deterministic pair per key, run by hand because the dial window has been closed since 0485 (G391: 0643's "nightly window" was wrong). The minutes order ends the low-battery wait G384 named (cars under 45%: longest 288 → 36 minutes) and the floor caps the longest single wait (474 → 336); on their seeds both cost the rest of the line (stall turns −3.7% and −3.8%, minutes past the 30-minute contract wait +2.1% and +6.4%). Both experiments already read `safety_regression`, and that verdict is the gate's, not the cars': it is terminal on the first pair with more `returns_unserved`, a count that swings a dozen cars between seeds on a charge-order change, and it counts a car whose next operation was planned before the day's end rather than a car not served (counted plainly: +1 and +3 of about 200 returns). **Neither key changes on one pair each; the trade is settled by the experiments' first looks, after a person decides the gate (G392).** **A safety gate that ends an experiment on one pair cannot tell an effect from a seed.** **Decided and built the same day (`0644`): the gate judges returned cars with no operation started by the end, across a look's pairs (a one-sided sign test at the guardrail alpha), and an unprevented safety-critical failure still ends an experiment at once.**

**Power publication boundary:** production interfaces publish forward demand schedules (smart-charging-profile shaped) to site controllers and vendor EMS. Real-time setpoint commands to physical inverters are never issued by OTTO-Q directly; the existing MPC bridge is a planning input inside the twin, and the boundary is encoded in adapter types when C10 lands.

**ADDED 2026-11-11 (`db/migrations/0810`, applied 9:16 AM CT that day, ledger `20261111151626`; `db/checks/0481`, `0482`; G531-G538): THE DEPOT'S ELECTRICITY HAS A SHAPE, AND A TRANSFORMER'S LIMIT IS ITS TEMPERATURE.** Until 0810 the depot's power was one number (0763: 10,500 kW of posts, 12,250 kW of service, recorded at 480 V, which no one builds: G531). 0810 keeps the one-line as data (`ottoq_power_nodes`: a 13.8 kV service, a switchgear, seven transformers each sized at 125% of everything connected under it, thirty posts), measures every node on every tick from a trigger on the site meter's own row, steps each transformer's top-oil and hot-spot temperature by the loading guide's model with the twin's weather, and keeps one evidence row per run and node (`ottoq_power_node_study`). `ottoq_twin_trip_power_node` takes a whole transformer's posts down at once through the existing charger-fault door, so the C7 `zone_power_loss` scenario has its injector. **Three rules for anyone who reads these tables.** (1) **No engine function reads the tree to gate, slow or refuse a car, and none may** (rule 13; `tests/test_power_one_line_lab.py` asserts it from the catalog). (2) **`ottoq_power_rightsize` is one run's reading for a person, never a change** (rules 10 and 13): the ceiling is set after the build, from measured days, as its own certified change. (3) **Quote a node's figure with its run and its fleet.** The first lab day (run 4c87dd16, one seed, 116 cars) used 3.5% of the 17,500 kVA installed in its busiest half hour, and read 17.8% more energy on the grid side than the twin's site meter (the posts' conversion and the transformers' no-load loss, both on assumed constants: G533, R-22). That is a reading of a small fleet on a depot built for a large one, not a finding about the depot's ceiling. **Seen working in production the same morning (run 54c0d20f, `0482`):** 169 of 169 ticks measured; TX-B1 tripped with four cars charging and all four were re-seated under other transformers, none released short. **And a rule from G538: a transformer reading that passes on temperature alone is wrong on a short run**, because oil takes hours to warm; `0812` (applied 9:37 AM CT the same day) also requires the size to carry the busiest half hour. **The deployed `otto-twin-control` is this repo's `edge-functions/` copy; ottoyarddepot-sim's had fallen two versions behind, and deploying it would have undone 0564 and 0501.**

## 2.6 The data contract (OCPI-shaped on purpose)

The EV stack standardized electrons: ISO 15118 (vehicle-to-charger), OCPP (charger-to-backend — already implemented here at 2.0.1), OCPI (operator-to-operator roaming: Locations, Tokens, Sessions, CDRs, Tariffs). **Nothing standardizes service events in any sector.** Our service objects fill that gap:

```
ServiceLocation      <- OCPI Location analogue; (asset_class, operation)
                        capability pairs per point
ServiceToken         <- operator + asset + entitlements
ServiceSession       <- open session for ANY operation, energy or not
ServiceDetailRecord  <- the SDR: CDR analogue for any completed service
                        event — signed, tariffed, operator-attributed,
                        asset-class-tagged. Evolves from
                        ottoq_visit_cost_attribution + the signed event
                        stream; do not invent a parallel object.
ServiceTariff        <- per (asset_class, operation, operator, window);
                        evolves from tariff_schedules/ottoq_depot_tariffs
ServiceProfile       <- the published forward schedule; ChargingProfile
                        analogue extended to non-energy resources
```

**The strategic instruction of the entire build:** a scheduler that logs `assignment(asset, point, t)` builds the commodity layer only. A scheduler that emits an SDR for every completed operation builds the telemetry moat, the settlement rail, and the protocol claim simultaneously, at nearly identical cost. Every completed operation terminates in an SDR, structurally (C3 enforces).

## 2.7 The Recall Decision (kernel primitive)

The single interface to every work-side system, and the one place intelligence touches revenue rather than cost. `early_recall_log` shows the concept exists; C9 formalizes it:

```ts
interface RecallDecision {
  decide(
    asset: AssetState,      // SoC/fuel, faults, component hours, payload
    work: WorkSideSignals,  // mission status, demand forecast, release windows
    site: SiteForecast      // predicted congestion, price windows, availability
  ): { recall_time; target_site; service_bundle: Operation[]; target_ready_time }
}
```

First implementation deliberately naive (thresholds), documented as naive, config-swappable. Work-side refusal (mission overrun) is a first-class event triggering re-solve, never an error.

## 2.8 OTTO-Twin (stays; Isaac parked)

**OTTO-Twin remains the simulation product.** Its engine is the database-native twin that already exists: scenario library, sim runs with virtual clock and time_scale, variability profiles and catalog, per-tick weather/solar/grid modeling, OEM webhook emulation with calibrated failure modes, and — the crown jewel — **calibration from real-world datasets** (ACN-Data, NYC TLC trip records, CA DMV AV reports, NOAA) as fitted quantile grids and cyclical profiles. That calibration layer is exactly the "prior, not data" substrate the duration-model research needs.

**Isaac Sim / Omniverse ("Track B") is parked.** The in-house 3D rendering layer already provides visual detail, consuming twin state. Keep `ottoq_site_structures` (it drives scene geometry for the current renderer and any future OpenUSD reattachment); tag Isaac-specific code `PARKED_ISAAC` and quarantine, don't delete. The twin core exports a playback timeline `(entity_id, event_type, t_start, t_end, from_pose, to_pose)` — the seam the 3D layer renders from and through which Track B can return.

Twin discipline: sim-generated and production rows co-exist in shared tables filtered by `data_source` — preserve that pattern; it is what makes sim and real telemetry indistinguishable to the metrics layer, which is the point.

## 2.9 The five canonical KPIs

Tested views over the existing substrate, identical across every policy and pack:

```sql
-- 1. asset_hours_available_per_day
-- 2. service_point_turns_per_point_per_day
-- 3. peak_site_kw            -- 15-min rolling, matches demand billing
-- 4. touch_events_per_turn   -- human interventions per asset-turn
-- 5. p95_time_to_service     -- recall-complete -> first op active
```

One CLI command: run ID in, all five KPIs out, deterministically. **The credibility rule of the company: no number ships without a run ID.**

**2.9a — What the build grew that this brief did not name (added 2026-09-08).** "No number ships without a run ID" is now the *floor*, not the ceiling. What actually got built is a standing reproducibility apparatus, and it is a moat layer in its own right:

   - a **fourteen-atom byte-identical verdict** over every pair (fingerprint, commands, decisions, events, bookings, energy, proposals, deferrals, calibration, rules, recalls, SDRs, tick count, end state);
   - a **canon matrix** with per-column streaks, a recert floor derived from migration lineage, and `forces_recert` classification, so a change that *should* invalidate a canon does, and one that should not, does not;
   - the **blind-spot promotion doctrine** — an atom is added MEASURED first and ENFORCED only after a flagship round shows the arms agree (0139 / 0206 / 0217 / 0225);
   - a refusal to call a column green when the comparison is narrower than the enforcement (G25/G28).

Why this belongs in the brief rather than in a check file: **R-12 established that the leading GPU solver in this space cannot promise byte-identical output at all.** "Same inputs, byte-identical outputs, verified continuously, across fourteen independent atoms" is therefore not hygiene — it is a claim most of the field cannot make, and it is what makes every KPI above worth quoting. Treat reproducibility as a product property, not a test practice.

**CORRECTION 2026-09-22 (`db/checks/0329`) — THE SENTENCE ABOVE IS A LIVE CLAIM AND IS NOT RE-DERIVABLE FROM THE ARCHIVE, AND THE TWO ARE DIFFERENT CLAIMS.** Measured on the nine pairs certified 09:34–10:10 UTC: all nine recorded `equal=true` with `disagreeing_atoms = {}`, and **recomputing atom 4 (`events`) from the stored rows today makes all nine disagree.** In every pair arm A carries exactly one extra `vehicle.state_changed` event **per vehicle at that depot** (116 at the twin, 4 at the `grid_smoke` fixture), at arm A's final `sim_clock_at`, SoC-shaped with no `current_state` in the diff — while the transition population is identical (1,734 in both arms of the 48-tick pair). **Cause:** `ottoq_determinism_pair` runs both arms in ONE transaction and calls `ottoq_tick_invariance_reset_fleet` *before* the arm's run exists, while `ottoq.ottoq_active_sim_run_id()` caches its answer in a transaction-local GUC the pair never clears — so **arm 2's fleet reset is filed as arm 1's evidence**, stamped at arm 1's last tick.
   **WHAT IS AND IS NOT COMPROMISED, because the difference is the whole point.** Every verdict is CORRECT: each `h_evt` was computed before the next arm's reset existed, so all nine comparisons ran over clean, equal sets. Determinism is not in question, `0420` is not in question, and `db/checks/0328`'s λ figures are unaffected (they reconstruct exposure only from transition-carrying events, and every contaminating row lacks `current_state` — checked, not assumed). **What fails is auditability.** A verdict that cannot be recomputed from its own evidence is a claim on trust rather than on arithmetic. **So this sentence may be quoted as "we verify this continuously" and must NOT be offered as "you can re-derive it from the archive"** — today a reviewer doing exactly that finds nine of nine failing. The fix is one line (`set_config('ottoq.sim_run_id','none',true)` before each arm's reset) and is held only so the canon matrix is not reset twice in one morning.
   **And note the shape, because it is the inverse of the three before it.** `0137` hashed a write timestamp, `0139` was id-blind only after a fix, `0216` hashed a `uuid_generate_v4()` session id — each a fingerprint spoiled by something that is not the thing being fingerprinted. **Here the fingerprint is sound and the EVIDENCE moves underneath it**, which no amount of care in the digest can catch. Blind-spot promotion doctrine protects the digest; nothing yet protects the archive.

   **FIXED 2026-09-22 by `db/migrations/0421` (applied `20260922125637`), verified by `db/checks/0330`, and the verification returned more than it was asked for.** One statement — `set_config('ottoq.sim_run_id','none',true)` before each arm's fleet reset, so harness setup belongs to no run. Recomputing atom 4 from stored rows, split on the recert floor: **the nine pairs recertified since the fix read 9 of 9 AGREEING, against 0 of 9 for the nine before it** (the sweep completed 13:39 UTC; the check was first run mid-sweep at 3 of 3), and the per-arm event delta went 4 → 0 at the fixture depot and 116 → 0 at the twin. **The nine older arms stay non-re-derivable permanently** — `ottoq_events` is append-only and the rows were mutated in place, so there is nothing to repair, only to supersede.
   **AND THE SHARPER RESULT, which is a first for this engine.** Repaired arm A does not merely agree with its own arm B: it lands on the **identical digest arm B has carried since 09:34**, in all three columns measured, across both depots. So the fix removed the contamination and perturbed nothing — and the same `h_evt` now appears in a pair certified at 09:34 and one at 12:59, i.e. **different runs, different transactions, different backends, 3.5 hours apart**. `ottoq_determinism_pair` has only ever proved A == B *inside one transaction*, which is the weakest possible independence; this is the first cross-transaction datum for the property 2.9a actually sells. **Do not promote it to a claim on this evidence** — three columns, one morning. The cheap way to earn it is to store `h_evt` per arm in the verdict ledger and assert it across certifications of the same `(scenario, seed, ticks, engine_hash)`. Tracked as G140.

   **AND THE SHIELD'S OWN STATE-MACHINE RULE HAD BEEN FAILING A QUARTER OF WHAT IT JUDGED, unread (`db/checks/0331`, fixed by `0423`, applied `20260922134203`).** `SM.001.vehicle_transition_validity`: **6,298 failures of 27,144 evaluations — 23.2%, every one `severity='critical'`** — and `enforcement='shadow'`, so nothing acted on any of them. **6,227 (98.9%) were vehicles powering down and powering up**, which the transition catalog had never admitted, and **71 were real engine operations** it also omitted (including `arrived_at_gate -> in_detail_bay` and `-> in_service_bay`, where `0412` declared the wash-bay form and stopped one bay short, twice). **~~The same blind spot on the BESS is not shadow: `SM.006` is `enforcement='block'` and actually REFUSED 13 legitimate writes~~ — RETRACTED 2026-09-22 (`db/checks/0337` §4): IT REFUSED NOTHING** — and the discriminator is exact: 13 of 13 blocked rows have `sim_run_id IS NULL`, 190 of 190 allowed rows have a run, identical transition and identical caller, because all three row triggers derive the actor as *"unknown, promoted to `ottoq_engine` only if a run is active."* **So who acted is inferred from whether a run happens to be live, not from anything the caller said** — one missing `set_config` producing a misattribution in one case and a block in the other.
   **THE LESSON IS THE ONE 2.5 KEEPS RE-LEARNING AT A NEW DEPTH.** `0321` counted these three probe points as coverage — *"44,117 evaluations between them"* — and that was true. A rule can be wired, firing, and **disagreeing with the engine on a quarter of what it sees**, with nobody reading the disagreement. **Never quote an evaluation count without its pass rate and its enforcement.** And do not quote SM.001 rising from 76.8% to ~100% as coverage improving: it is the same shield judged against a catalog that finally describes the system. The one real change in protection is the BESS unblock.
   **A `twin_harness` actor was designed for this and REJECTED**, which is the reusable part: it would have put a simulation-only branch inside the SHIELD, and `ottoyarddepot-sim/AGENTS.md` names that as what breaks the swap test — *"If you build a code path that only works because this is a simulation, you have broken the pitch."* Every one of the 6,227 is a physically real event; the harness merely exercises it 3,197 times per census, which is why it surfaced there first.
   **AND THE RETRACTION ABOVE OPENED A LARGER ONE, WHICH IS THE FIRST MEASUREMENT OF WHETHER THE SHIELD'S ANSWER IS READ (`db/checks/0337`, G149).** `ottoq_rule_evaluations.enforcement_taken='blocked'` is the shield's RECOMMENDATION, not the engine's action, and **six of the nine probe-point callers discard it. 5,721 of the ledger's 7,626 `blocked` rows — 75.0% — record a refusal that never happened** (twin depot 5,648). All nine reach the shield through `public.ottoq_shield_probe`, which cannot raise: it RETURNS a `would_block` column. **Three callers read it** and branch on `IF COALESCE(v_blocks,0) > 0` — `ottoq_enact_inspection_seam` (`task_start`, 1,268 blocks), `ottoq_shield_and_log` (`stall_assignment` AND `redeployment`, 611), `ottoq_decide_tick` (`bess_dispatch`, 26). **Six call it with `PERFORM`, which discards the rows by definition** — `task_completion` (1,042), `charge_session_start` (4,664), `bess_state_change` (15), `vehicle_state_change`, `stall_state_change`, `policy_write`. **SO NEVER QUOTE "N decisions blocked by the L1 shield" FROM THIS TABLE WITHOUT NAMING THE PROBE POINT: at six of the ten it means the opposite of what it reads.** This does not touch `0326` §6's 34-of-69 pairs or the 96.9% enacted-decision coverage — those measure whether a rule is CONSULTED, which is a different question, and 2.5's standing caveat *"a wiring count is not a protection count"* now has a second floor underneath it.
   **AND THE DISCARD IS LOAD-BEARING, SO DO NOT "FIX" IT BY TURNING ENFORCEMENT ON (G150).** Both rules firing at the discarding points fail by construction on the twin. **`HW.002.charger_state_precondition` (critical/block) CANNOT PASS, and zero variance is the proof**: across all **4,632** twin-depot failures the gap between the rule's own `now_ts` and its own `last_heartbeat_at` is **min = max = 1800 s, one distinct value**, against `max_offline_seconds = 90`. Both tick functions DO write the heartbeat every tick (gated on `depots.feed_mode='sim'`; the twin is `'sim'`) — **the charge-session start simply runs earlier in the tick than the write**, so it always reads the previous tick's value. A 90-second real-world OCPP threshold against an 1800-sim-second cadence is **a 20x units mismatch, to be answered rather than tuned.** **AND THE FIRST DRAFT OF THIS VERY PARAGRAPH WAS WRONG IN THE WAY IT DISCLAIMED:** I wrote that the column was *frozen, twenty days stale*, having compared a SIM date (2026-09-02 is the last canon run's final sim clock) against the real calendar — `0326` §1's defect — in a sentence whose next clause said "not `0326` §1's defect". **Writing the disclaimer is not checking it.** And `HW.003.sensor_liveness` (safety_critical/block) fails **808 of 808** `perimeter_walkaround` completions at 600–900 seconds against a 300-second threshold. **THE CAUSE IS NOT THE THRESHOLD AND THE FIX BELOW IS RETRACTED (`db/checks/0340`, fixed by `0426`). HW.003 IS CHARGE-ONLY BY ITS OWN SCOPE GUARD and never learns which service it is judging, because the probe I built in `0418` spells the key `svc` while the evaluator reads `service_code`/`service`.** Proven on a live probe, same vehicle / threshold / clock: key `svc` → `passed=false`, *"SOC sensor stale: 1821142 seconds old"*; key `service_code` → `passed=true`, *"non-charging action (perimeter_walkaround): SOC liveness N/A"*. **`task_start` already does it right and settles the convention — 69,514 evaluations carrying `service` and `requires_charging`, and not one failure in the table's life.** The staleness arithmetic was real and explains why the NUMBER is 600–900 seconds; it does not explain why the rule was consulted, and I attached it as the cause because it was consistent with the failure. **A threshold cannot be the cause of a verdict a scope guard should have prevented.** **STANDING TEST: when a rule fires where it obviously should not, read its FIRST branch before its arithmetic** — `0333` and `0337` each measured this rule's staleness twice and neither read line one. **The order is: fix the rule INPUTS — then confirm the rates go to zero, and only then promote the probe**. **BOTH INPUTS ARE NOW FIXED IN FILES**: HW.002 by `0424` (applied `20260922150552`) and HW.003 by `0426` (`db/checks/0340`) — and `0426` explicitly REPLACES the sentence that follows, which prescribed giving HW.003 a different sensor age. **Do not do that.** It would change a safety-critical rule's semantics to compensate for a context builder. **And when `0426` lands, HW.003 becomes VACUOUS at `task_completion`, so `0337` §2 reads FOUR of five codes vacuous instead of three — a worse-looking and truer number. Report it as neither a regression nor an improvement: nothing is gained in protection, and 1,288 `safety_critical` FALSE ALARMS are removed**. **HW.002's input is FIXED: `db/migrations/0424`, applied `20260922150552`, stamps the tick's heartbeats before the tick's charge reconciliation in both orchestrators** (the late write stays and is now idempotent, so a statement was added rather than moved; verified from the catalog, and V3 proves HW.002 can still refuse a faulted charger by probing one at zero staleness and requiring the refusal to name the station state). **HW.002 IS NOW VERIFIED WORKING (`db/checks/0342`): 1,544 evaluations since the apply, ZERO failures, all through the evaluator's terminal success branch across 40 distinct chargers — where before it failed 100% and was arithmetically INCAPABLE of passing.** `0424`'s forced sweep also landed 9 of 9 passed. **But the signal I specified — `distinct_gaps > 1` — proved UNMEASURABLE: `now_ts` and `last_heartbeat_at` are written into `result_payload` only by the FAILURE branch, so a complete success erases the evidence I asked for. A verification signal carried only on the failure path cannot confirm a fix, only a continuing defect — check which branch writes a column before naming it as the signal.** Two things still NOT claimed: the rule is not ENFORCING (the caller still discards `would_block`, G149), and it has not been seen REFUSING on live traffic — that rests on V3's apply-time probe, since no charge-start in the window touched a faulted charger. HW.003's tautology is untouched — 2.9a's blind-spot doctrine applied to enforcement instead of to atoms. Enforcing first stops the twin charging and stops it completing walkarounds.
   **And the shape, because it is now the third in three days.** `0332` was *a duration is not a wait* — I had `latency_ms` and read a dependency into it. This is the same error on a column whose name is more inviting still: **a value is not an outcome.** Both times the answer was one `SELECT prosrc` away, and both times I wrote the sentence first. **The general test: before quoting any column that NAMES an action, find the caller and confirm something reads it.**
   **A near-miss worth keeping, since it would have made this finding louder and false.** The first pass asserted the branch as `IF\s+v_blocks\s*>\s*0` and returned FALSE for all three enforcing callers, whose real form is `IF COALESCE(v_blocks,0) > 0` — a headline of *"the shield blocks nothing anywhere"* was one unchecked regex away. Same class as `0332`'s whitespace-sensitive ILIKE: **an assertion a formatting difference can flip is not an assertion.**
   **AND IT HAPPENED AGAIN THE SAME DAY, ON THE SAME COLUMN, IN THE FLATTERING DIRECTION THIS TIME (`db/checks/0345`).** Re-censusing the callers with the literal `COALESCE(v_blocks,0)>0` found the honouring branch at **five** of `ottoq_decide_tick`'s **six** probe sites, and I was one sentence from reporting the decide path as a *mixed* caller that honours five and discards one. The sixth site spells it `IF COALESCE(v_blocks,0) > 0 THEN` — **spaces around the `>`.** It honours six of six: `bess_dispatch`, `redeployment`, `stall_assignment` and `task_start` ×3. **Fourth instance of one hazard, and the only thing that caught it was reading the site instead of trusting the count.** (Also: `twin.ottoq_sim_advance_visit_atoms` matches `ottoq_shield_probe` on a raw grep and **zero** times comment-stripped — it calls the wrapper. A caller census that does not strip comments overcounts.)
   **AND G149'S COST IS NOW QUANTIFIED, WHICH TURNS "SIX OF TEN CHECKPOINTS ARE ADVISORY" FROM AN ALARM INTO A WORK ORDER (`db/checks/0345`, G156).** Chase read `0337` and concluded *"if none of our rules work then we can't accurately calculate or determine anything."* **The first half is true of the mechanism and false of the protection, and the distinction is arithmetic, not rhetoric.** `ottoq_shield_probe` computes `would_block` as **`NOT passed AND enforcement='block'`**, so a `shadow`, `warn` or `log_only` verdict **cannot be a refusal** and discarding it is a no-op *by construction*. Across the six advisory contexts that leaves **exactly four (rule, context) pairs — and every one is a rule whose INPUT was broken, all four fixed on 2026-09-22**: HW.002 at `charge_session_start` (4,664 refusals, arithmetically could not pass, `0424`), HW.003 at `task_completion` (1,616, no jurisdiction, `0426`), HW.006 at `task_completion` (476, no legitimate input, `0427`), SM.006 at `bess_state_change` (15, misattributed actor, `0423`). **The two highest-traffic advisory contexts refuse NOTHING across 155,914 evaluations** — SM.001 fails 6,804 times at `vehicle_state_change` and not one is a refusal, because it is `shadow`. Windowed on each fix: **HW.002 3,702 evaluations / 0 failures, HW.003 3,362 / 0.** **SO THE DISCARD WAS MASKING BROKEN RULES, NOT MASKING DANGER** — which is also why `0337`'s own instruction (*"do not fix this by turning enforcement on"*) was right then and is no longer right now.
   **THE ONE GENUINELY OPEN SAFETY GAP, and it is the next promotion target.** Four energy rules fire at every charge start — `EN.001.grid_capacity_ceiling` and `EN.005.grid_event_hardstop` both `safety_critical`/`block`, plus `EN.002.stall_power_ceiling` and `EN.004.demand_response_compliance` — with **0 failures in 8,587 evaluations each, and the caller discards all four.** Today that costs nothing because the site power ceiling has never once been hit; **the day it is, the engine starts the charge anyway.** Promotion is cheap and this was measured rather than assumed: `twin.ottoq_sim_auto_charge_assign_tick` already wraps the call in `EXCEPTION WHEN OTHERS THEN CONTINUE`, so it already tolerates a refusal, and `twin.ottoq_sim_reconcile_charge_sessions` needs a three-line handler. **The order stays: fix the input, measure the rate to zero, promote ONE checkpoint, never six at once.**
   **AND THE HARD FLOOR IS NOT THE RULE LAYER AT ALL, which is what the "unread notes" framing cannot see.** What refuses unconditionally lives in the schema: `ottoq_stall_bookings`'s EXCLUDE constraint makes double-booking impossible, `HW.004.stall_single_vehicle` states in its own description that a partial unique index enforces it rather than the probe, and `ottoq_events` rejects every UPDATE and DELETE by trigger (`trg_ottoq_events_no_update`, read today) so the audit trail cannot be edited. Those do not write a note; they reject the write. **A rule census measures the advisory layer and is silent about the layer underneath it — quote both or neither.** And separately: **no atom reads a rule's enforcement.** `h_evt` digests `event_type|entity_id|sim_clock_at` and nothing else, so no KPI, capacity or determinism number in this repo depends on whether a verdict was honoured; what does depend on it is any sentence of the form *"the safety layer prevented N things"*, and that one stays unsayable until G149 closes.
   **G149 IS NOW CLOSED, AS A LEDGER FIX RATHER THAN AN ENFORCEMENT CHANGE (`db/migrations/0430`, applied `20260922172845`).** `public.ottoq_rule_evaluation_effect` puts what the SHIELD recommended beside what the ENGINE did: `blocked` at an enforcing caller reads **`refused`**, `blocked` at a discarding caller reads **`recorded_only`**, and a context with no resolvable caller reads `unknown_posture` rather than being quietly counted as either. `public.ottoq_shield_probe_posture()` derives the posture from the callers' own source **on every call** — comment-stripped, whitespace-tolerant and variable-name-tolerant, each of the three earned by a specific near-miss on this exact column — because a stored list was correct until `0422` added a probe point and `0428` promoted one, both the same day. **So the sentence is now a `WHERE` clause: `WHERE effect = 'recorded_only'`.** Verified at apply: **5 enforced, 5 advisory, 1 unresolvable**, blocked rows splitting **refused 7,371 / recorded_only 2,187 / unknown 0**, with base and view both 9,558 — it reclassifies and never filters.
   **AND THE CAVEAT IS 63% OF THE POPULATION, SO IT TRAVELS WITH EVERY FIGURE FROM THAT VIEW.** The posture is computed at **read** time, so a row is classified by today's code rather than by the code that wrote it: **4,664 of those 7,371 `refused` rows are `charge_session_start` rows written BEFORE `0428` promoted that checkpoint**, every one an `HW.002` false alarm from the defect `0424` fixed. The view is not wrong — it answers *"would today's engine refuse this"*, which is a different question from *"was this refused."* **Windowed on `0428` (`2026-09-22 17:01:57+00`) the honest split is `refused=106`, `recorded_only=32`, and that is the pair to quote.** This is `0334`'s standing rule arriving through a new door: normally it is the *data* that ages under a total, and here it is the *interpretation*.
   **The instrument also states where it is blind, which is the part to keep.** `public.ottoq_shield_and_log` passes the action context as a **variable** (`ottoq_shield_probe(v_ac, …)`) and *does* branch, so no static derivation can map it to a context; it is returned with `action_context IS NULL` and `posture='unresolvable_variable_context'` rather than omitted. Today that changes no answer — both contexts it serves are already enforced by `ottoq_decide_tick` — but a variable-context caller could one day be the only caller of some context, and a derivation that hid it would report that context as unprobed. **`0326` §6(a) in a new place: a static caller search can never find a rule's wiring, so the instrument must say so itself.**
   **AND THE TENTH PROBE POINT IS STRUCTURALLY BLIND TO EVERY SERVICE `HW.006` EXISTS TO JUDGE (`db/checks/0343`, G122 RE-OPENED).** `0425` and `0426` are both verified on fresh evidence, each matching its stated prediction — the walkaround now books **0** stalls beside `sensor_clean`'s 0 while `charge` (312) and `exterior_wash` (98) still book their own kinds, and HW.003 reads **224 evaluations, 0 failed, 224 abstained on its scope guard** (was 1,288 failures of 3,550). **But I predicted four of five codes vacuous and it is FIVE of five.** HW.006 also went to zero — from 234 — and the mechanism is not a fix: it reports *"insufficient context for presence verification"* with **zero** evaluations carrying a `stall_id`. **Removing the phantom booking removed the probe's only resolvable stall, and every stall it ever resolved was that phantom — so HW.006 at this probe point has never once had a legitimate input.** The cause is where `0422` spliced it: `twin.ottoq_sim_advance_visit_atoms` completes only the CONCURRENT classes (`cabin`/`exterior`/`digital`), so on the same runs **charge (242 completions), readiness_check (182), exterior_wash (88) and interior_deep_clean (28) complete with no `task_completion` evaluation at all** — 358 stall-occupying completions the rule never sees. **THE SENTENCE: *"all five declared codes at `task_completion` are vacuous there — and four of them are good rules asked the wrong question in the wrong place."*** 1,288 + 234 safety-critical false alarms are gone and **no protection was gained.** The remedy is a probe at the charge-session close and the service-flow bay exit, where `stall_id` is in hand by construction; `0418`'s probe already takes `p_stall_id`, so it is wiring, not a new instrument. **And note the shape against `0340`'s: that was a rule firing where it had no jurisdiction, this is a rule with jurisdiction that never sees a case. Both read as "evaluated" in any coverage census and neither protects anything — a probe point is not coverage until the population it sees can contain what the rule tests for.**
   **CLOSED AND VERIFIED 2026-09-22 by `db/migrations/0427` (applied `20260922163008`), and it paid for itself in seven minutes (`db/checks/0346`, G157).** The remedy `0343` prescribed — *"a probe at the charge-session close, where `stall_id` is in hand by construction"* — landed in `twin.ottoq_sim_stop_charge_session`, immediately **above** the tether-guarded `UPDATE stalls SET current_vehicle_id = NULL` (V1 asserts that ordering permanently; probing below it would have failed every untethered close and manufactured the very false-alarm class `0425`/`0426` had just removed 1,522 of). Measured on the window: **`HW.006` now carries a `stall_id` on 304 evaluations, against 0 for the entire prior life of the engine**, and `HW.003` sees **412 real charge cases with 0 failures** — so one probe moved two of `task_completion`'s five vacuous codes to meaningful, exactly as `0427` §2 predicted. **Note that `0343`'s stated remedy contained a false premise that `0427`'s own precondition caught before anything ran: the probe does NOT take a `p_stall_id`; it resolves the stall itself by `need_atom = p_svc`, which is why passing `p_svc := 'charge'` was the entire fix.**
   **AND HW.006'S FIRST REAL VERDICTS LAND ON `0427` §3'S FIRST PREDICTED BRANCH, WHICH MAKES THEM A FINDING RATHER THAN A SURPRISE: 16 failures, ALL SIXTEEN `l2`, against 96 of 96 passing on tethered `dcfc`.** The probe was placed above the clear precisely so that comparison would exist, and the split says the stall pointer is emptied *before* the charge-stop runs on **7.7% of untethered closes, by something that is not this function**. The evaluator's own payload separates two defects: **6 incidents where the pointer is EMPTY and 3 where it holds a DIFFERENT vehicle** (3 distinct others) — an L2 stall recording vehicle B while vehicle A's session closes on it. **The second is the serious half: it is not a calendar double-booking — the EXCLUDE constraint is not implicated — it is the physical pointer disagreeing with the session, which is what "assignment plus verification, always" and `space_conflict_ledger` exist to catch, and whether these incidents reached that ledger is not yet measured.** **HW.006 must STAY advisory on this evidence** — enforcing it today would refuse 7.7% of L2 charge completions, which is G150's lesson applied before the damage rather than after. **And it is NOT G121: adjacent is not identical.** G121 is three `dcfc` pointers too FULL and persistent across ticks; this is an `l2` pointer too EMPTY at one moment. `0333` made exactly that conflation in the other direction. What they share is a writer of `stalls.current_vehicle_id` the signed event stream does not explain (`0341`).
   **AND A COUNTING CAVEAT THAT MUST TRAVEL WITH EVERY NUMBER FROM THIS PROBE: among stall-carrying evaluations the rows are exactly 2.00 per `(stall, vehicle, evaluated_at)` — 396 rows over 198 triples — so "16 failures" is NINE incidents**, and anyone quoting the row count doubles the defect. I checked whether `0427` introduced the duplication, because assuming my own change caused it was the obvious first guess: **rows per triple is 5.05 before the apply and 3.30 after, so it predates the change and decreased.** Cause not established. `ottoq_probe_task_completion` takes no argument naming its caller — **the same gap G149 found in `enforcement_taken`: the ledger records what was decided and not who asked.**
   **AND A DETERMINISM PAIR CANNOT PRODUCE INDEPENDENT SAMPLES, WHICH MAKES POOLING ITS ARMS A SILENT MULTIPLIER (`db/checks/0339`, G153).** Measured since `0420`: **50 twin-depot arm rows against 7 independent observations**, and all six 48-tick arms are ONE canon cell — `busy_day`/171717/48, three pairs, one enabled 48-tick column. Within a pair the arms are byte-identical **by construction**; across pairs the repetitions are identical **because that is the property this section sells** — same seed, same scenario, same engine hash, and a twin RNG that is a pure hash of `(seed, entity, sim-seconds-since-start)`. A column that drew zero faults at 09:58 is *required* to draw zero at 14:12. **So reproducibility and statistical accumulation pull in opposite directions, and treating repeated verification as accumulated evidence is the error.** The near-miss was concrete: pooling those six arms reports ~7,617 vehicle-hours against 0 faults — *"the applied λ is rejected at 99.88%"* — where the honest figure is `0328`'s unchanged **1,269.5 vh, 1.12 expected, 0 observed, P = 33%**, unimprovable by any number of sweeps. λ moves only on **new canon cells at fresh seeds**, never on more sweeps. **THE STANDING TEST: before pooling anything across runs, GROUP BY the key that defines an independent observation — `(scenario, seed, ticks, depot)` — and count DISTINCT KEYS, not rows.** And note the multiplier GROWS the longer the engine is verified: that count read 48-against-7 minutes before it read 50-against-7. **Nothing in the data marks the duplicates** — distinct `sim_run_id`s, genuine `started_at`s, every one `validation_status='passed'`.
   **AND A SWEEP IS A 13.6% CRON OUTAGE, which nothing in this file previously said (G141, `0330` §6).** A determinism pair blocks every other `pg_cron` job for its whole duration — measured over 7 days: **64 long runs of job 746, ZERO firings of the depot tick, demo metronome or run governor in their interiors, 64 of 64**, totalling 5h 28m inside a 40h 40m span. Missed firings are **dropped, not deferred** (release burst 5.0 against 10.1 if fully caught up). It is a latency nuisance rather than a safety hole only because the metronome is starved alongside the governor and there is no browser tick loop, so a frozen run cannot run away — but **a real-clock latency percentile taken from a window overlapping a sweep is not measuring the agent.** And note for anyone watching a sweep: `ottoq_sim_runs` reports 0 active while a pair runs (one uncommitted transaction) and `cron.job_run_details` reports it already succeeded (pg_cron files a row when the command's first statement finishes). Only `pg_stat_activity` is honest.

---

# PART 3 — SYSTEM MAP (verified 2026-08-18: Supabase Management API + Hermes attestation)

**Three Supabase projects, one organization:**

| Project | Ref | Region | Status | Role |
|---|---|---|---|---|
| otto-q-core | `gxdrcyphqjzjsuhxuqtg` | us-east-1 | ACTIVE | **The engine.** 250+ tables: rules, twin, cuOpt pipeline, energy, OCPP, audit. Created 2026-04. |
| OTTOYARD MVP | `ycsisvozzgmisboumfqc` | us-east-2 | ACTIVE | Original demo backend: 9-city/18-depot/1,020-vehicle demo dataset, UI auth, retail/subscription schema (`ottoq_ps_*` — the OrchestraEV concept), **and Hermes's own pipeline: `intelligence_events` (1,378,574 rows) + `scanner_config` + `fleet_commands`** — confirmed by Hermes as its footprint. Created 2025-07. |
| OTTOYARD Fleet Dashboard | `sovyxwtrqfmizelrammm` | us-east-2 | **INACTIVE** | Paused since ~Aug 2025. Presumed dead wiring; C1 confirms and disposes. |

**otto-q-core highlights (row counts at the pull):** 792,101 rule evaluations · 20,799 HMAC-signed events with signing-key registry · 25,308 telemetry packets · 255 cuOpt invocations logged against the NVIDIA endpoint · 1,340 decisions in the propose/dispose audit trail · 145 archived reproducible runs · 90 OCPP 2.0.1 chargers · 4 versioned OEM SLAs · 7 vehicle classes · 52 deterministic rules · calibration registry spanning ACN-Data / NYC TLC / CA DMV / NOAA · run-scope registry (219 classified columns) driving purge safety.

**REFRESH 2026-09-03 (the line above is the 2026-08-18 pull and is left as the point-in-time record it is).** Sixteen days of twin operation moved most of those counts by one to three orders of magnitude. Anything reasoned from the August figures is stale; anything quoted from them is wrong:

| | 2026-08-18 | 2026-09-03 | factor |
|---|---|---|---|
| rule evaluations | 792,101 | **4,607,065** | 5.8x |
| HMAC-signed events | 20,799 | **2,487,708** | **120x** |
| telemetry packets | 25,308 | **203,194** | 8.0x |
| cuOpt invocations | 255 | **12,478** | **49x** |
| decisions (propose/dispose) | 1,340 | **1,334,905** | **996x** |
| archived reproducible runs | 145 | **762** | 5.3x |
| sim runs | — | 603 | — |
| service detail records | — | 127,122 | — |
| OCPP 2.0.1 chargers | 90 | 94 | +4 |
| versioned OEM SLAs | 4 | 4 | — |
| vehicle classes | 7 | 9 | +2 |

**REFRESH 2026-09-08 (the 09-03 table above is left as the point-in-time record it is, exactly as the 08-18 line was).** Five more days of twin operation. The interesting number is the one that went **down**:

| | 2026-09-03 | 2026-09-08 09:58 UTC | |
|---|---|---|---|
| rule evaluations | 4,607,065 | **5,464,682** | 1.19x |
| HMAC-signed events | 2,487,708 | **2,231,792** | **0.90x — down** |
| telemetry packets | 203,194 | **272,919** | 1.34x |
| cuOpt invocations | 12,478 | **15,346** | 1.23x |
| decisions (propose/dispose) | 1,334,905 | **1,650,636** | 1.24x |
| archived reproducible runs | 762 | **946** | 1.24x |
| sim runs | 603 | **787** | 1.31x |
| service detail records | 127,122 | **179,423** | 1.41x |
| OCPP 2.0.1 chargers | 94 | 94 | — |
| versioned OEM SLAs | 4 | 4 | — |
| vehicle classes | 9 | 9 | — |

`ottoq_events` is **smaller** than it was on 09-03. The nightly retention purge is doing its
job — `pg_stat_user_tables` records 9,419,289 inserts against 9,195,864 deletes on that table
over its life — so 2,487,708 was a high-water mark, not a floor, and any claim of the form
"N million signed events" is a claim about a moment. Cite the run, not the table.

**Counts CLAUDE.md did not previously carry, and one it carried wrongly:**

| | value | note |
|---|---|---|
| stall bookings | **783,276** | the calendar; 53% of every disk block this database has ever read (`db/checks/0127`) |
| recall decisions | **13,406** | the C9 ledger, live since 0206 |
| run-scope registry | **223** classified columns | 219 at the 08-18 pull |
| deterministic rules | **52** rows / **29** codes | unchanged; the 09-03 clarification still holds |
| **stalls** | **330** | **CLAUDE.md 2.3 says 427. It is 330 today** — 232 staging, 64 L2, 22 DCFC, 7 wash bay, 5 service bay. The figure went down between the pulls; what removed them is not established here, so 2.3's number is marked stale rather than explained. |
| vehicles | **226** | not previously carried |

**And the cuOpt sentence has moved again**: 15,346 invocations, up from the 15,250 that
`SOLVER_STATE.md` §9 derived earlier the same day. §9 is dated and stands as the derivation;
what it shows is that this ledger grows by roughly a hundred rows an hour, so a cuOpt number
quoted without its timestamp is already wrong. §9's finding — that the NVIDIA endpoint itself
has not been called since 2026-08-30 — is the part that matters and is unaffected.

**Two clarifications, not corrections.** "52 deterministic rules" is a ROW count: 29 active plus 23 archived, across **29 distinct rule codes** — the archived rows are superseded versions of the same codes, not 52 separate rules. And rule 6's cuOpt sentence must be re-derived before it is spoken: the ledger now holds 12,478 invocations, not 255, so any claim built on the August figure is off by 49x in the direction that flatters us.

**Why this refresh exists.** `db/checks/0098` records a 22-second KPI view that survived because it scanned a table CLAUDE.md said held 20,799 rows and which actually held 2.49M. Reasoning from a stale ground-truth line is how that happened. Re-measure before quoting; the queries are one `SELECT count(*)` each.

**REFRESH 2026-09-20 05:01 UTC — AND THIS ONE IS A LESSON RATHER THAN A TABLE, BECAUSE EVERY FIGURE ABOVE JUST FELL BY ONE TO TWO ORDERS OF MAGNITUDE.** A single demo run started at 04:08 UTC purged **352,673 rows** and deleted one prior run. Measured immediately afterwards:

| | 2026-09-08 | 2026-09-20 05:01 | |
|---|---|---|---|
| rule evaluations | 5,464,682 | **74,719** | 0.014x |
| HMAC-signed events | 2,231,792 | **34,761** | 0.016x |
| telemetry packets | 272,919 | **17,724** | 0.065x |
| `cuopt_invocation_log` rows | 15,346 | **957** | 0.062x |
| decisions | 1,650,636 | **9,125** | 0.006x |
| sim runs | 787 | **9** | 0.011x |
| service detail records | 179,423 | **491** | 0.003x |
| stall bookings | 783,276 | **1,245** | 0.002x |
| archived reproducible runs | 946 | **1,396** | **1.48x — up** |

**Nothing broke. This is `ottoq_purge_prior_runs` doing exactly what it is for.** Every table that fell is registered `class='engine'` in `ottoq_run_scope_registry` — run-scoped working data that must not outlive its run — and `ottoq_run_archives` is the one that ROSE, because it is the durable reproducibility key. **So the standing instruction is stronger than "re-measure before quoting": these are not slow-moving totals that drift, they are per-run working sets that a colleague starting a demo can take to near zero between your measurement and your sentence.** Cite the run, never the table.

**AND THE SHARPEST DEMONSTRATION THIS FILE HAS OF WHY `0340` EXISTS, measured in the same minute.** Rule 6's cuOpt sentence is derived from calls carrying an `http_status`:

| | rows | calls to NVIDIA |
|---|---|---|
| `cuopt_invocation_log` (`class='engine'`) | 957 | **14** |
| `public.ottoq_model_call_ledger` (`class='evidence'`) | 3,502 | **865** |

**The invocation log lost 851 of its 865 NVIDIA calls in tonight's purge. The evidence ledger kept every one.** `SOLVER_STATE.md` §13 quotes 865 because it reads the ledger; anyone reading `cuopt_invocation_log` today gets **14** and would conclude cuOpt is nearly dark. That is the 0231 fragility, closed by 0340, observed rather than argued. **Read `public.ottoq_intelligence_ledger`. Never `cuopt_invocation_log`.** The same now holds for proposal outcomes: `ottoq_proposal_disposition_ledger` (0364, `class='evidence'`) held **128** rows through the purge while `ottoq_external_proposals` lost its 24.

**Two counts that are structural rather than run-scoped, and one correction:**

| | value | note |
|---|---|---|
| stalls, ALL depots | **330** | unchanged since 09-08; 2.3's "427" remains stale |
| **stalls, the twin depot** | **158** | **the only number rule 8 makes relevant** — 113 staging, 30 L2, 10 DCFC, 3 wash bay, 2 service bay |
| vehicles | **226** | unchanged |
| vehicle classes | **9** | unchanged |
| OCPP chargers | **94** all depots / **45** the twin depot | of the twin's 45, **6 were `Faulted`** at this reading and ~**13.8% of charger-time** is lost to faults on a busy_day run (`db/checks/0264` §3) — so **effective charge capacity is about 86% of nameplate, continuously, by design** |
| deterministic rules | **53** rows / **30** codes | was 52/29; one code added since 09-08. The "twenty of twenty-nine at four probe points" sentence in 2.5 needs re-deriving before it is spoken again |
| run-scope registry | **229** classified columns | 223 at the 09-08 pull |

**CORRECTION to 2.3's `perimeter_walkaround` note, and it is the one that matters operationally.** That note says the service is *"derived 108 times per run, required of none, performed never."* **The middle clause is false.** Measured 2026-09-20: **75 atoms, 0 done, and 25 of them `must_do`** — mandatory, never completed, and declared in neither `service_cadence_policy` nor `service_definitions`. Its `perimeter_hold` bookings held **98 of the twin depot's 113 staging stalls** at an average **248-minute** window on a run whose whole life is 540 sim-minutes, while **258 `twin.staging_overflow`** events fired. The cause is traced end to end in `db/checks/0261`: a producer, two observers that say yes for 90% of arrivals, and **no executor anywhere in the engine** — so the hold cannot clear on completion and clears on expiry instead. **This is G86 and it is an open product decision, not a bug to route around.**

**G86 IS NOW CLOSED (`db/checks/0277`, fixed by `db/migrations/0383`), AND THE SENTENCE ABOVE IS HALF RETRACTED — the staging-stall clause was a prefix match and must not be quoted again.** `perimeter_hold` is named for the depot's perimeter **RING**; `perimeter_walkaround` is a walk around a **VEHICLE's** perimeter. `ottoq.ottoq_book_hold_stall` picks the purpose on dwell duration alone — `v_purpose := CASE WHEN v_is_long THEN 'perimeter_hold' ELSE 'temp_hold' END` — and every one of those 82–98 bookings carries **`need_atom IS NULL`**, because a parking hold serves no service atom. **No function in the database mentions both strings**, which is the one-query check that settles it: the two sets of functions are disjoint. The walkaround's own bookings are **fourteen `purpose='service'` rows on two service-bay stalls**. So the long staging holds are long-dwell parking, which is what staging stalls are for, and **closing G86 frees no staging stalls** — the 258 overflow events remain an open question about staging capacity under dwell.

**What was actually wrong is one word, and the executor was never missing.** `twin.ottoq_sim_advance_visit_atoms` completes **any** atom whose `status='in_progress'` and `ends_at` has passed, names no service and needs no bay. The gate is the START side, `ottoq_start_concurrent_atoms`, which admits `concurrency IN ('cabin','exterior','digital')` — and derive wrote the walkaround as **`concurrency='hold'`, a seventh class with exactly one member.** Measured: cabin 75 of 127 done, gate 33 of 98, anchor 28 of 67, bay 23 of 64, digital 2 of 5, exterior 1 of 2, and **`hold` 0 of 63, not one ever reaching `in_progress`.** Every class completes except the orphan. The engine had already said so twice in machine-readable form — `ottoq_atom_retirable_set()` excluded it, so `ottoq_atoms_guard` demoted 39 of 63 to `must_do:false` with `guard_reason='svc_not_retirable'`, and `ottoq_assert_service_vocabulary()` named it as the only undeclared service. **`0383` derives it as `exterior` beside `sensor_clean`** (event-raised, performed at the vehicle, `lane_stalls=NULL`), adds it to the retirable set and declares it. Proven end to end on a rolled-back probe: derived `exterior`/`must_do:true` with no demotion, started in place, `ends_at` exactly the declared 12 minutes, `done`. **And it costs a real technician:** `exterior` sits inside the starter's `general_tech` subtraction (**10** at the twin depot, one vehicle each), so 63 atoms cannot all start at once — `digital` is the branch exempt from that pool and would have completed 63 walkarounds with nobody walking, which is why it was not used. **Take from this the general lesson, not the specific fix: a service name and a booking purpose that share a prefix are not the same mechanism, and the check is one query — does any function mention both?**

**AND A RULE FOR EVERY AVAILABILITY NUMBER, earned three times in one night.** A stall is offerable only as the **intersection of three gates**: the pointer (`stalls.reserved_by` / `current_vehicle_id` / `status`), the CALENDAR (`ottoq_stall_bookings` in `held`/`active`/`done`/`interrupted` overlapping the window), and, for `dcfc`/`l2`, the **OCPP charger not being `Faulted`** (0372). **Neither of the first two dominates:** measured on the twin depot in one moment, DCFC read 0 pointer-free against 10 calendar-free, L2 read 3 against 1, and staging read 59 against 12. Whichever single gate you quote, some stall type makes it look generous — the same defect shape `db/checks/0250` established for depot scope. CP-SAT is what caught it: it declined a frame our own pointer census called four-free, and all four were faulted.
**AND THE CALENDAR GATE HAS A CLOCK, WHICH IS THE NINTH INSTANCE OF THAT BUG CLASS AND THE WORST-BEHAVED (`db/checks/0326` §1).** `ottoq_stall_bookings.during` is a `tstzrange` in **SIM** time; `now()` is REAL. On a live run the two were **four hours apart** (real 07:16:41, sim 11:25:08), and computing the calendar gate against `now()` reports **every stall type 100% free — an empty depot, on a run holding 116 vehicles**: dcfc 10 of 10 instead of 2, l2 30 of 30 instead of 4, staging 113 of 113 instead of 54. It does not shift a number, it makes the gate answer yes to everything. Proof the column is sim and not real: `min(lower(during))` equals `min(booked_at_sim)` **to the microsecond** for `temp_hold`, `charge_l2` and `charge_dcfc`, while `booked_at` is hours off. **So every calendar predicate is written against the sim clock, and `now()` never appears in one.** (The sentence above was checked and survives: its *"L2 read 3 against 1"* would have read 30 under the wrong clock, so that measurement was in the right domain.)
**AND A RETRACTION OF MY OWN, FOUR HOURS OLD (`db/checks/0333`).** `0422` wired the `task_completion` probe and I wrote, here and in its header, that it makes G121 *"COUNTABLE from the shield's own ledger."* **It does not.** Measured on the first 1,230 evaluations: of the five codes declared there, **three abstain on 100% of calls**; `HW.003`'s 102 failures are a **tautology** — staleness equals the atom's own duration to within 20 seconds across all seven services, so every atom longer than the 300-second threshold fails by construction and `perimeter_walkaround` (742 s) is the only one that does; and **`HW.006`'s 32 failures are all on `service_bay` stalls that are `available` and hold no vehicle at all**, including the four that *passed*. G121 is three **`dcfc`** stalls each holding a live `current_vehicle_id`. Different stall type, different pointer state, different defect. **THE HONEST SENTENCE:** *"`task_completion` is now probed, and the tenth probe point produces no meaningful verdict yet."* **G121 still has no instrument but `0326` §2's census.**
   **The cause is a composition, not a bug, and every layer behaved correctly.** `0383` re-derived `perimeter_walkaround` as `concurrency='exterior'` — performed *at the vehicle*, `lane_stalls=NULL` — so it occupies no stall; `0418` resolves a stall by `ottoq_stall_bookings.need_atom = svc`; the walkaround has bookings anyway, so the probe hands HW.006 a bay the work was never at and HW.006 correctly says the vehicle is not in it. **And `0418` §2's design decision is now arbitrated against itself:** it declined to scope the probe to stall-occupying atoms because that would *"throw away four working checks."* **There were no four working checks** — three abstain always and the fourth is tautological. Only wiring it could show that, which is the argument for having wired it.
   **AND A SEPARATE FINDING FOUND ON THE WAY, DEPOT-SCOPED PER RULE 8:** the walkaround holds **2,353 `purpose='service'` bookings on the twin depot's TWO service bays across 34 runs — ~69 per run — for a service that needs no bay.** Measured: the bookings exist on the site's scarcest bay resource. **Not measured: whether they displace real work** — a booking is not contention until something is refused because of it, and `0250` is the standing reminder about inferring a capacity wall from a count.

**AND A FOURTH GATE-FAILURE SHAPE, this one INSIDE the pointer (`0326` §2, G121).** The three pointer fields can disagree with each other: exactly three stalls in the twin depot carry `status='available'` **together with** a live `current_vehicle_id` and `reserved_by`, all three `dcfc`, all three pointing at a vehicle that is physically **in a bay** — persistent across ticks, not a race. **Nothing will clear them:** `ottoq_release_vacated_spaces` phase (b) can clear a pointer but is bay-scoped by design (*"Never dcfc/l2/staging"*), and `ottoq_release_departed_spaces` (0329) reaches non-bay stalls but is **calendar-only** and inert (catalog default 0; its one stored row is run-scoped to a run purged on 09-15). So three of the ten fast chargers — the depot's scarcest resource, which `0250` shows is what refused proposals are asking for — are held by nobody, and **`HW.006`, the rule that names this defect and prescribes its repair, has never been evaluated once** because nothing probes `task_completion` (G122). **(G122 is RE-OPENED, not closed — see below; `0422` wired the probe but HW.006 still cannot evaluate anything, which is what G122 was about. And `db/checks/0341` RETRACTS the later claim that G121 is "unwatchable from the archive" — the stall diff is a generic whole-row diff carrying `current_vehicle_id` on 53,720 events and the defining pair on 49,140; what I had measured was `new_state`, which `ottoq_events_slim_new_state_bi` empties by design once an anchor snapshot exists. The prerequisite migration I filed in front of G121 is withdrawn as unnecessary.) AND THE ARCHIVE NOW SAYS SOMETHING SHARPER: `status` and `current_vehicle_id` appear on exactly 53,720 events each and NEVER move independently; of 26,860 transitions to `available`, zero leave the vehicle pointer set. So these three stalls did not reach that state through the stall trigger at all — pointing at a writer outside the signed event stream, which is a more serious finding than G121 itself.**

**Agent access map (topology facts C1 documents):** Hermes (cloud agent, Telegram-fronted) holds a GitHub token authenticating as the OTTOYARD user — push + PR proven, **no `issues` scope** (Issues API 403) — and a Supabase Management API token executing SQL as the postgres role across all three projects. By standing policy in HERMES.md, Hermes's database use is **read-only** (its pre-existing `intelligence_events` ingestion excepted); all Hermes deliverables arrive as PRs into `docs/research/**`. Claude Code is the only agent that changes schema or engine state.

**Known hazards:** duplicate table names across projects (`ottoq_events` exists in both core and MVP with different meaning — a client pointed at the wrong ref fails silently); ~100 scratch tables in core's `public` schema (`proof*/cert*/smoke*/fwd*/mig*/build*`) awaiting classification; cross-region split (core us-east-1, MVP us-east-2); **AGENTS.md drift** — the repo's AGENTS.md labels `gxdrc…` "the one database that matters" and calls `ycsis…` "OrchestrAV's legacy database," which conflicts with live naming and contents. Treat AGENTS.md as unreliable until C1 reconciles it.

**Unknowns C1 resolves:** the full repo inventory and which repo calls which project; where the 3D rendering layer lives; which repo is canonical for this CLAUDE.md.

---

# PART 4 — THE RUNS

## RUN 1 — MAP (findings only; no refactoring)

*Resume rule: if `SYSTEM_TOPOLOGY.md` exists, skip to Phase C2; if `MOAT_AUDIT.md` exists, Run 1 is complete.*

### Phase C1 — System & Repo Topology Audit
1. Enumerate every repo in the OTTOYARD project/org (parallel subagents permitted here, one per repo, read-only). For each: purpose, entry points, env/config references to Supabase refs, deploy targets.
2. Build the call graph: which UI talks to which backend; edge functions per project and their invokers; where the 3D rendering layer lives and what it reads.
3. Classify live vs. dead: confirm the INACTIVE Fleet Dashboard has no live callers; find anything still pointed at MVP that should point at core (the duplicate `ottoq_events` naming makes misrouting silent).
4. Document Hermes's footprint: what writes `intelligence_events`/`scanner_config`/`fleet_commands`, at what cadence, from where.
5. Inventory every Hermes agent file across repos; summarize what each instructs; flag drift versus HERMES.md.
6. **Reconcile AGENTS.md with reality** (correct project names, roles, and the canonical-database claim) and commit the fix.
7. Classify core's ~100 scratch tables: evidence to keep (per the run-scope registry's evidence class) vs. junk to archive/drop; recommend an `evidence` schema move so `public` stops being a lab bench.
8. Declare the canonical repo for this CLAUDE.md.

**Deliverable:** `SYSTEM_TOPOLOGY.md` (+ mermaid diagram + scratch-table appendix). Commit.

### Phase C2 — Moat & Modularity Audit
Coverage map, not existence check — Part 3 proves L1–L3 footholds exist; the question is how far each extends.
1. Tag every file and major function (and core DB object classes) twice: moat layer — `L1_TELEMETRY`, `L2_SETTLEMENT`, `L3_PROTOCOL`, `L4_KERNEL`, `L5_PHYSICAL`, `INFRA` — and modularity class — `KERNEL`, `PACK`, `SECTOR_SPECIFIC`.
2. Tag Isaac/Omniverse code `PARKED_ISAAC`; quarantine to `parked/` if low-risk, else make it recommendation #1.
3. Per moat layer, write the coverage verdict: what exists, what is partial (e.g., SDR = cost attribution + signed events, not yet one signed settlement object), what is absent (e.g., cross-operator settlement flow, service-event tariffs per asset class).

**Deliverable:** `MOAT_AUDIT.md`, ending with the five highest-leverage moves ranked by moat impact per engineering hour. Commit. (Hermes auto-detects this file for its H7 support run.)

## RUN 2 — CORE

*Resume rule: skip any phase whose deliverable exists (`SCHEMA_V2.md` → `SOLVER_STATE.md` → `policies/` comparison run → `metrics/` + `RUNBOOK.md`).*

### Phase C3 — Schema Mapping & Service Objects
Migration path over what exists — not a rewrite, not a parallel schema.
1. Asset/AssetClass/AssetProfile over `vehicles` + `ottoq_vehicle_classes` + need/wear profiles (classify each change: rename, view-wrap, extend).
2. ServicePoint over `stalls` with `(asset_class, operation)` capability pairs; `ottoq_stall_bookings` and its EXCLUDE constraint untouched.
3. The six service objects, each with its OCPI parallel in a comment; SDR evolves from `ottoq_visit_cost_attribution` + the signed event stream into one signed, tariffed, operator-attributed, asset-class-tagged record per completed operation.
4. "Every completed operation terminates in an SDR" made structural (trigger or constraint); register any new run-scoped columns in the run-scope registry or the purge check will rightly refuse.
5. Migration verified on a scratch branch; existing data survives; `data_source` co-existence preserved.

**Deliverable:** `SCHEMA_V2.md` + migration in `migrations/`. Commit.

### Phase C4 — Solver Truth & Deterministic Core
1. Quantify cuOpt from `cuopt_invocation_log` + fire log + deferrals + enactment proofs: invocations vs. sql_gate refusals, NVIDIA statuses, abstentions, proposals enacted vs. pre-empted, and the measured outcome delta where the A/B substrate allows. Publish the honest sentence the deck may use.
2. Document the local decide path as a plain-language decision procedure — reconstructed from the live functions and the `ottoq_fn_backup_*` policy set — to hostile-diligence standard.
3. `SOLVER_STATE.md`: the three-layer architecture as-is, with ledger numbers.
4. Recommend and prototype the deterministic-core move: CP-SAT as (a) decide-path successor or (b) additional proposer under the deferral pattern, gated on findings from steps 1–2. Prototype in `solvers/cpsat/` against a reduced canonical scenario, honoring every 2.5 modeling requirement, deterministic under fixed seed.
5. Nothing existing is deleted; the local path remains a named policy regardless.

**Deliverable:** `SOLVER_STATE.md` + running CP-SAT prototype + the ledger-backed cuOpt statement. Commit.

### Phase C5 — Policy Consolidation & Baselines
**CORRECTION 2026-09-08 (`db/checks/0145`), because this phase was about to be planned on a false premise.** This section used to say `ottoq_ab_runs` "already pairs OTTO-Q vs FIFO vs greedy under common random numbers, keyed by seed — wrap, don't rebuild." **It does not, and never has.** Measured: 68 rows, **one** policy (`otto_q`), **one** seed, 31 "groups" that each contain a single row, nothing written since 2026-08-24, and **no function anywhere in the database writes the table.** The schema is good — `ab_group_id`, seed, policy, scenario, ticks and twenty outcome columns — but it is a well-shaped *empty instrument*, not a working one. Wrap nothing; there is nothing there to wrap.

**What does exist, under another name, is the hard half.** `ottoq_determinism_pair` already runs two arms in one transaction on an identical seed, scenario, depot and sim-clock start, and proves them byte-identical across fourteen atoms. **That is a common-random-numbers engine**, built while proving determinism. And the twin's RNG is *stateless and content-addressed* — `twin.ottoq_sim_seeded_random(seed, salt)` is a pure hash with no sequence to fall out of step, keyed on **(seed, entity, sim-seconds-since-this-run's-own-start)** rather than run id or wall clock (hardened by 0052). **So CRN survives policy variation by construction, and Part B needs no new RNG.**

**AND A SECOND CORRECTION, `db/checks/0146` — the baselines do not pay the shield.** Measured: `ottoq_decide_tick` (otto_q) evaluates the 52-rule L1 shield and books through the stall calendar. **`ottoq_fifo_tick`, `ottoq_greedy_tick`, `ottoq_baseline_fifo` and greedy's two twin delegates evaluate no rules at all**, and three of them never touch the calendar. Run the comparison as it stands and greedy plausibly wins on `throughput_per_hr` — because it checks nothing. That number would be arithmetically correct, would carry a run ID, and would be worthless. **A run ID makes a number reproducible; it does not make it meaningful.**

The architectural point is larger than this phase: **the L1 shield is not part of the policy, it is part of the problem definition.** A policy chooses among feasible actions; the shield defines which actions are feasible. Swapping the policy must not swap the constraint set, exactly as it must not swap the seed. So the shield sits on the *hold-constant* side of the A/B, and C5 must either route every arm through the same L1 evaluation, or publish safety and throughput only ever together, and relabel the baselines as what they are — dispatch with no safety layer, not "OTTO-Q without the clever part."

The real gap is therefore narrow: give the pair rig a `p_policy`, score both arms into `ottoq_ab_runs`, and invert the verdict — the determinism pair passes when the arms are *identical*; the A/B pair passes when the arms are identical **on the world** and differ **only on what the policy decided**. That last assertion has no precedent in the existing rig and is the one genuinely new thing to build.
1. `AssignmentPolicy { name; decide(state, arrivals): Assignment[] }` wrapping: FIFO, greedy, the local decide path ("as-is"), and the C4 CP-SAT prototype. Preserve CRN pairing and seed discipline exactly — the statistical spine of every future claim.
2. `WaymoStagingPolicy`: stub only, PARKED, TODO referencing US 12,545,288 B2. Compiles, refuses to run.
3. One committed four-policy comparison with seed and results table, regenerable byte-for-byte.

**Deliverable:** `policies/` with tests + the committed comparison run. Commit.

### Phase C6 — Canonical KPIs & Reproducibility CLI
1. The five 2.9 views over the existing substrate (decisions, run archives, bookings, energy snapshots, SLA conformance, cost attribution); peak_site_kw on 15-minute rolling windows.
2. Every solver/decide execution lands in the runs machinery keyed `(policy_name, pack_id, scenario_seed, config_hash)` — extend `ottoq_run_archives`, don't invent a parallel table.
3. CLI: run ID in → five KPIs out, deterministic.
4. CI gate: 24-hour seeded comparison; build fails on KPI regression beyond threshold; prove the gate fires once.

**Deliverable:** `metrics/` + `RUNBOOK.md`. Commit.

## RUN 3 — PROVE

*Resume rule: skip phases whose deliverables exist (hardened twin demo run → `sites/site_alpha/` + curve → `recall/`).*

### Phase C7 — OTTO-Twin Core Hardening
Formalize the existing DB-native twin as the kernel's simulation engine. Not a rebuild.
1. Determinism certification: same seed + scenario + policy → byte-identical event stream; extend the existing determinism-proof work into a standing property test.
2. Canonical event vocabulary over `ottoq_events` (audit the 130-type catalog against: arrival, recall_issued, recall_refused, move_start/end, op_start/end, fault, point_blocked/cleared, power_loss/restored, touch_event; register additions properly).
3. Failure scenario library extended to the canonical nine — blocked point, overstay, immobile asset, mid-session charger fault, zone power loss, human path crossing, swap-dock jam, tug unavailable, work-side recall refusal — each a committed data file.
4. Playback timeline export for the 3D layer; versioned schema; zero Isaac imports in the path.
5. Preserve `data_source` co-existence and purge/retention discipline in anything added.

**Deliverable:** hardened twin core + `scenarios/` + a demonstration run flowing end-to-end into the C6 CLI. Commit.

### Phase C8 — Site Alpha & Anti-Correlation
1. Site Alpha as committed config: power_cap 3,000 kW; tenants robotaxi_operator_A (18 assets, overnight-heavy), yard_logistics_B (6 electric yard tractors, daytime waves), amr_fleet_C (24 AMRs, opportunity charging); points 10× DCFC (robotaxi|yard_tractor), 8× L2 (robotaxi), 2× wash (robotaxi|yard_tractor), 1× calibration (robotaxi), 6× AMR pad, 1× swap dock; seeded duty-cycle-shaped arrivals per tenant; classes from `ottoq_vehicle_classes`.
2. Every C7 failure scenario × every C5 policy; degradation charts, each regenerable from its run ID. These charts are the standing answer to reservation-fragility objections — shown, not argued.
3. The anti-correlation sweep: Site Alpha with/without tenant C, and with C phase-shifted; peak site kW and point turns per configuration under CRN pairing. This curve is the shared-infrastructure economics quantified.

**Deliverable:** `sites/site_alpha/` + failure-mode report + the anti-correlation curve, all seeds and run IDs committed. Commit.

### Phase C9 — Recall Decision Primitive
Interface verbatim from 2.7; naive threshold implementation documented as naive; config-swappable with zero call-site changes (prove with a second dummy implementation); every decision emits a recall event record (inputs snapshot, decision, implementation name) into the runs machinery; work-side refusal as a first-class event triggering re-solve, exercised by the C8 refusal scenario.

**Deliverable:** `recall/` with tests + one-page interface doc. Commit.

## RUN 4 — EDGE

*Gate: `docs/research/H1-intralogistics.md` merged for C10; H2 + H3 merged for the C11 verdict (harness builds regardless). Resume rule: skip phases whose deliverables exist.*

### Phase C10 — Adapter Boundary (OCPI + VDA 5050)
Two laws, encoded in interface types so violation is a compile error: adapters translate, never decide; power publication is schedule-shaped, never real-time device commands.
1. `ADAPTERS.md` + the adapter interface.
2. OCPI mapping over the existing OCPP/session substrate: ServiceSession/SDR/ServiceTariff ⇄ OCPI Session/CDR/Tariff, field-by-field.
3. VDA 5050 adapter draft from the H1 capture: their order/state messages ⇄ Job/Operation; OTTO-Q beside a VDA 5050 master controller (master keeps work-side dispatch; OTTO-Q takes asset state, issues recall and service scheduling, returns ready-for-work); handoff sequence documented. Missing fields → request file, mark provisional.
4. Stub `adapters/mining/` and `adapters/vertiport/` with interface contracts only.

**Done when:** OCPI mapping round-trips a synthetic session losslessly; the VDA 5050 draft names every consumed/emitted field or marks it provisional; no adapter contains a scheduling decision. Commit.

### Phase C11 — Pack Conformance Harness & Verdict
The falsification instrument for the platform thesis: a pack is valid iff its declarative files load and solve on the kernel with zero kernel modification.
1. `conformance/`: load pack files, validate against `PACK_SPEC.md`, construct a scenario on the C7 twin, run, verify — no power-cap violation, no point overlap, no operation on an incapable point.
2. Formalize `PACK_SPEC.md`; run robotaxi and yard-logistics packs to passing; accept stub-adapter paper packs.
3. When H2/H3 are merged, run them and write `CONFORMANCE_FINDINGS.md`: every constraint that conformed, every one that didn't, and per failure whether a new declarative mechanism suffices or genuine solver change is required. **This document is the verdict on whether OTTO-Q is a platform or N products. Write it willing to conclude either way.**

**Deliverable:** `conformance/` + `PACK_SPEC.md` + passing built-pack runs + `CONFORMANCE_FINDINGS.md`. Commit.

---

# PART 5 — HANDOFF & SEQUENCING

**Research handoff (fully automated):** Hermes opens PRs into `docs/research/**` (deliverables as `H<#>-<slug>.md`, request answers as `answers/R-<n>-<slug>.md`); Chase merges; merged files are your inputs. You file requests by committing to `docs/research/requests/`; Hermes polls that folder. Treat file presence in the merged tree as the interface; never assume freshness beyond a file's own date stamp.

**Order:** Run 1 → Run 2 → Run 3 → Run 4. Hermes's Run A (sector dossiers) proceeds in parallel from day one so H1–H3 are merged before Run 4 needs them.

The build track's contract with the company, in one line: **every claim traces to a run ID, every completed operation ends in a ServiceDetailRecord, and the kernel never learns what sector it is in.**

# BUILD QUEUE

Chase, 2026-09-09 09:05 AM CT: *"Stop missing details… These are all massive issues
that YOU HAVE TO CATCH. Keep making lists of things to accomplish or get to for
building and make sure these are addressed asap… make sure our overall model has
what's needed to properly orchestrate and make optimal decisions. You MUST be
sharper."*

He is right, and the specific charge is right: **I found the three biggest
architectural gaps by accident.** They surfaced from a background workflow I had
launched to answer a retention question. My own adversarial review of the same
code that morning found three implementation bugs and missed all three
architecture gaps, because I was checking whether the code did what it said
rather than whether the system had what it needs.

This file is the standing answer. It is ordered, it carries status, and it is in
the repo rather than in a task tool nobody else can see.

**Rule for this file:** an item leaves only when it is measured closed, with the
check or migration that closed it named. "Probably fine" is not a status.

**The most predictive heuristic this codebase has, earned four times in one day:**
when looking for what is broken, do not look for what is missing — look for what
**exists and is never called**. G23 (`ottoq_purge_prior_runs`, correct, no
scheduler), P0 #3 (`ottoq_cert_matrix.stale`, correct, no consumer), `0167` (six
assert/check functions, correct, no caller), `0168` (the entire cost chain,
correct, no caller at link 1).

---

## PARKED 2026-12-03 — FOUR BUILDS CHASE CHOSE TO COME BACK TO

Chase, 2026-12-03: *"Okay lets come back to these remaining items, so remember it for when we might want to
tackle next."* They are what was left open after the charging halls (ottoyarddepot-sim #184, #185) and the arrival
inspection arch (#185; otto-q-core 0850-0852, #291), and D is one Chase added the same day. (See the status below the table.) Pick
from here when Chase names the next build.

Chase, 2026-12-03, on D: *"There needs to be arches at the entrance and exit of the depot that confirm arrival and
departure, but also have sensors and cameras that can talk to OTTO-Q and then be relayed to operators in their app,
whether it is orchestra or pulse. [It] will also let us know or confirm details of vehicle. Once it is entered the
depot and then exited. So this will need to be designed and then have all detail and support for what is necessary.
So just save that as well, and we will build when we've got time."*

| # | build | what exists today | what is open, and the first step | rules that gate it |
|---|---|---|---|---|
| A | **The arch's readings become a car's measured needs** | The arch does the perimeter walkaround as a machine's step (`0851`, dial `arrival_arch`, 1 at the twin depot) and the step leaves its record (`0852`). Its cameras cover all 6 fleet vehicles (ottoyarddepot-sim `arrivalArchCoverage.test.ts`). | The tread, underbody and body readings are still drawn by the twin at arrival, not read from the arch (ottoyarddepot-sim `docs/ROBOT-VISION.md` section 8, step 3). First step: list every arrival draw that stands in for an arch reading, and which need each one raises (a worn tread is `tire_replacement` since `0842`). | Rule 15 first: a reading that raises service-bay work must not raise more than the bound. Rule 9: a need found is required before the car leaves. |
| B | **What a hall door costs a car, and what OTTO-Q does about a stuck one** | `0850` says whether the doors work (dials `hall_doors`, `hall_doors_work_below_c`); the twin draws each door up in 4 s and down in 5 s (`hallDoorGate.ts`). No decision reads it. | No door costs a car any time in a visit, and doors never fault (`docs/CHARGE-HALL.md` section 7). First step: decide with Chase whether a door's time belongs in the visit at all (4-5 s against minutes of charge), then model a stuck door as its stall's way in and out being blocked: no car is seated there while it is stuck, and a car already inside finishes its charge and waits to leave. | Rule 9: a stuck door never ends a charge short; a car bound for that stall is re-seated. Rule 13: no ceiling. |
| C | **The canopy safety controller in the CAD** | The field map exists in the twin: each car's charger side guarded by its riser scanner, its far side by a cabinet-back or row-end scanner, 60 fields per the 30-post build, 24 of them crossing cabinets (ottoyarddepot-sim `canopyGuard.canopySafetyFields`). Chase kept all 60 scanners (2026-12-01). The cabinet-back scanner and its cable are in the charge arm's CAD. | The controller in each canopy's board, and its link to each cabinet's safety controller, are drawn in no CAD (ottoyarddepot-sim #185, "Not verified"). First step: put the controller in the canopy board's site model (`siteCanopy.ts`) and give each crossing stop a line in the cable schedule, as `siteArch.ts` did for the arch. | It decides nothing in the twin; it is what the controller is configured with. |
| D | **An arch at the way in and the way out: each car's arrival and departure confirmed, read, sent to OTTO-Q and shown to the operators** | The way in has its arch (ottoyarddepot-sim `sitePlan.ARRIVAL_ARCH` at the east gate, `INGRESS`): drawn, its cameras' coverage checked on all 6 fleet vehicles, its power and network run from canopy board C measured (`siteArch.ts`). OTTO-Q knows a car at the gate (`vehicle.arrived_at_gate`) and records a car that left with work open (`vehicle.departed_with_open_work`); its departure test (`ottoq_departure_clear`, `0543`) decides who may leave. | The way out (the west gate, `EGRESS`) has no arch. Nothing physical confirms that a car came in or went out: arrival is the twin's event and departure is the engine's decision, not a reading. No arch reading reaches OTTO-Q as its own record, and neither cockpit shows one: OrchestrAV (ottoyard-OTTO-Q, the owner's view, that owner's cars only) and OTTO-PULSE (ottoyard-field-ops, the depot crew's view, every owner). First step: write the design before any code: what each arch reads (identity, plate, charge port side, damage, tread, underbody), what record each pass leaves in OTTO-Q (arrival confirmed; departure confirmed, and checked against the departure test), what each cockpit shows and to whom, and the exit arch's place, supply and network, as `siteArch.ts` did for the way in. | Rule 9: the exit arch confirms, it does not decide: a car that reaches it with work open is a defect to show at once, never a car to wave through. Rule 14: OrchestrAV shows an owner only its own cars. Rule 15 and A: a reading that raises a need goes through A's bound. Rule 8: the twin depot only. |

**STATUS 2026-12-04 (Chase, the evening of 2026-12-03 CT: "okay just start. Idenfify all gaps and proceed").**
The table above is the list as it was parked; this is where each item stands.

- **D: BUILT.** `0855` (each pass in and out is a signed record with what the arch read; each visit leaves a custody
  record; the exit arch checks the departure test and raises `gate.departed_with_open_work`), `0856` (a visit still open
  has no verdict; a car on site before the run still gets a custody record), `0857` (the arch reads soil where the engine
  does, from the run's wear ledger). Exit arch at the west gate in the twin (ottoyarddepot-sim #188). Both cockpits show
  the board (OTTO-PULSE ottoyard-field-ops #41, every owner; OrchestrAV ottoyard-OTTO-Q #46, one owner). Checked on demo
  run 79734636: 117 passes of 101 cars, all 60 exits at 99% or more, none with work open.
- **A: BUILT.** `0858` (ledger 20261204063930, 12:39 AM CT 12-04), dial `arch_measured_needs`, on at the twin depot: an
  arrival pass adds to the car's open visit, as required work, each need its reading finds (tread under 3.0 mm, soil at
  or over 0.35 or 0.75, a finding under the car), marked with the pass that found it. Body damage only marks a cosmetic
  repair already there (which damage must be repaired before a car leaves is the owner's call; Chase confirmed this on 2026-12-04). Sensor
  health is not read, because in the twin it never moves (G559). Rule 15: in the twin the tread and body readings come
  from the same car state the visit was derived from, and the underbody reads 'not_modeled', so the arch adds no
  service-bay work there.
- **C: BUILT.** The canopy safety controller stands in each canopy's board in the site model
  (ottoyarddepot-sim `siteGuard.ts`, 87e02f4): a safety link to each cabinet (`CHG-SLK`) and a stop cable to each clean
  arm (`CLN-SST`) are in the arms' cable schedules, and each of the 60 fields has a stop path traced cable by cable
  (`docs/OTTO-ROBOTICS-CAD.md` finding 29). The robot facts both cockpits show (a person near the car stops the clean
  arm) were copied to OTTO-PULSE (28904db) and OrchestrAV (648c7ae).
- **B: BUILT.** Decided under the delegation and confirmed by Chase on 2026-12-04: a door's 4-5 s is not a visit step
  (`0859` §0). Chase also accepted on 2026-12-04 that a finished car waits in a stuck post for the repair.
  `0859` (ledger 20261204074309, 1:43 AM CT 12-04), dial `hall_door_faults`, on at the twin depot: while the doors work
  the twin draws stuck doors (0.05 per 1,000 door-hours, freed after 30 minutes; both ASSUMPTIONS pending `R-24`). A
  stuck post takes no car: if it is empty its charger goes Unavailable, a car reserved to it is replanned and its
  bookings are released. A car inside completes its charge and waits until the door is freed. `0860` (ledger
  20261204080828, 2:08 AM CT) makes that wait hold for every mover, after demo run 0a09b750 showed the dispatcher
  sending such a car out with the door still stuck: `ottoq_vehicle_is_tethered` answers yes for the car, the interlock
  trigger refuses the move, and the dispatcher asks first. Checked on demo run ab630894: a car held in stuck STALL-01
  for 21 minutes after its charge ended, with no mover trying to take it, then released at the repair. On the same run
  an empty-post stick showed a command issued just before the stick still seating its car in the stuck post at the next
  confirm (the shield refused the charge, so none was cut). `0861` (ledger 20261204082718, 2:27 AM CT) closes that: the
  confirm step refuses a command into a stuck post for any car but the one inside it. The renderer shows a stuck door
  (ottoyarddepot-sim bb6bbb1, `docs/CHARGE-HALL.md` section 7). Not modeled: a faster repair for a car with an
  emergency inside a stuck post.

**Not on this list, on purpose:** a service record for the 38 walkaround legs done before `0852`. `0852` §1 decided
against it: those runs are over, and a record signed now for a leg done then would say something that did not happen
when it says. (It was offered as an open item on 2026-12-01 by mistake, and corrected here.)

---

## OVERNIGHT 2026-09-19 → 20 — WHAT LANDED, AND THE THREE DECISIONS THAT ARE YOURS

Chase, 2026-09-19 ~11:30 PM CT: *"Just keep building and testing in the background
and save any architecture or major issues for me in the morning… build and test
logic that doesn't require me."* This section is that report. Every number in it
is on the twin depot (`11111111-…`, rule 8), and the two runs are `3fb415d8`
(pre-fix baseline, 1,245 ticks, governor-stopped) and `5b37ee46` (busy_day, seed
777777, speed 8.0, the same seed so the pair is CRN-comparable).

**THE HEADLINE, AND IT IS A GOOD ONE.** The rejection → re-solve loop you asked
for **already existed and already ran** — `ottoq.ottoq_react_to_refusals`, called
every tick from `decide_and_dispatch`, walks up to 25 calendar-free stalls,
reserves, books and re-emits the command with `reroute_after`. Nothing needed
building. It was being handed a world that lied to it. With that fixed, its
success rate on the refusals it can actually act on went **2 of 7 (29%) → 61 of
83 (73.5%)**.

### What landed (all applied, all committed, all on the twin depot)

| # | migration | what it fixes | recert |
|---|---|---|---|
| 0364 | proposal outcomes survive their run | G72 — an append-only `class='evidence'` disposition ledger. **Now witnessed, not asserted:** starting `5b37ee46` purged 352,673 rows and deleted the prior run outright; all 12 ledger rows describing that deleted run survived. | false |
| 0367 | the reclaimer on the path that actually runs | **G82 — 0360's reservation reclaimer had never executed once.** `ottoq_demo_metronome` calls `ottoq_sim_advance_tick_world` + `decide_and_dispatch` directly and never `ottoq_sim_advance_tick`, which is where 0360 put it. | **true** |
| 0368 | the reroute stops guessing `dcfc` | G83 — a `proceed_to_stall` with no `stall_type` fell through to the scarcest type on site (10 stalls) when its real target was staging (113). 4 of 8 reroutable refusals. | **true** |
| 0369 | the unbacked orphan | G84 — a vehicle parked in stall A still holding stall B, with nothing in the calendar behind it. 21 releasable against **15 calendar-backed plans that must survive** — the booking test is the whole safety of it. | **true** |
| 0370 | count the contradicted claims | G85 — 59 live calendar claims already overruled by a vehicle in the stall, **0 of them in `space_conflict_ledger`**. Measured only; changes no assignment. | **true** |
| 0371 | take my own nondeterminism back out | 0367 used `FOR UPDATE … SKIP LOCKED`, which makes the candidate set depend on who else held a row at that instant — inside a path the determinism pair certifies. Replaced with an unlocked, ascending-id selection. | **true** |

Checks: `0257`–`0261`. Findings: **G82–G86** in `FINDINGS.md`, with G72 closed and
the 0360 attribution retracted (see below).

### The three decisions that are yours

1. **`perimeter_walkaround` — RESOLVED AND BUILT 2026-09-20 (`0383`/`0384`, check
   `0277`), so this is no longer a decision you owe me; what follows is the record,
   and the "holding 98 of 113 staging stalls" half is RETRACTED.** The service is now
   performable, mandatory and declared: derived as `concurrency='exterior'` beside
   `sensor_clean`, admitted by the starter that was already there, metered against the
   `general_tech` pool (10 at the twin depot), completed in place by the general atom
   advancer at exactly its declared 12 minutes. Proven end to end on a rolled-back
   probe. **No completer needed writing** — `twin.ottoq_sim_advance_visit_atoms`
   completes any atom whose `ends_at` has passed and names no service; the walkaround
   was simply derived into `concurrency='hold'`, a seventh class with one member that
   no starter admits. Measured: every other class completes (cabin 75/127, gate 33/98,
   anchor 28/67, bay 23/64), `hold` 0 of 63 with not one atom ever reaching
   `in_progress`. **The retraction: `perimeter_hold` is the depot's perimeter RING —
   long-dwell parking chosen on duration alone, `need_atom IS NULL`, and no function in
   the database mentions both strings.** Those 82–98 staging holds were never this
   service's, so closing it frees not one stall and the 258 `twin.staging_overflow`
   events remain open as a staging-capacity-under-dwell question. **What IS still
   yours:** the fix makes a critical gate real. SLA.004 blocks redeploy on any
   non-deferrable `must_do` atom, and before `0383` it passed on 39 of 63 walkarounds
   because `ottoq_atoms_guard` had *withdrawn the requirement*, not because it was met.
   At night every arriving vehicle now needs 12 metered technician-minutes before it
   may deploy (~76 min of pool time for 63 walkarounds across 10 techs, competing with
   cabin work), and the advancer ranks a vehicle already in `staged_for_departure`
   BELOW charging vehicles for that same pool — a plausible starvation path I have
   deliberately not pre-empted, because both mitigations (rank a dispatch-blocked
   vehicle up, or make the walkaround `deferrable`) change what "ready for work"
   means. **That is the measurement for the next fresh run.** Original framing below,
   left as the record:

   **`perimeter_walkaround` — a mandatory service no code in this engine can
   perform, holding 98 of 113 staging stalls.** This was the big one. `db/checks/0261`
   has the full trace: a producer (`ottoq_derive_visit_needs`, night-gated and the
   gating is *correct*), two observers that say yes for 90% of arrivals, `must_do:
   true`, and **no executor anywhere** — every completion path takes a fixed service
   list and this service is in none of them. So the hold clears on expiry, which is
   what the measured **248-minute average window** is. Meanwhile **258
   `twin.staging_overflow`** events fired on the same run. Three answers, all of
   which change what "ready for work" means: **(a) make it performable** — add it to
   the twin's atom advancer as a `concurrency='hold'` service completed in place
   after its 12-minute `est_min`, turning a 248-minute hold into a 12-minute one
   (**my recommendation**, and it makes the twin *more* faithful); (b) stop it
   holding a stall; (c) stop deriving it until something can perform it. **I
   implemented none — writing a completer for a service nothing performs would be
   fabricating work completion.**

2. **Act on G85, or leave it measured?** 0370 now counts the standing
   contradictions (59, average age **114.6 minutes**, average **140.5 minutes**
   still to run). Acting on them — rebooking a holder whose stall is already taken,
   *before* it travels — would convert the 25 late `assignment_refused_occupied`
   refusals into early rebookings. That is an assignment-policy change, so it waits
   for you.

3. **CP-SAT's host.** Unchanged and still yours: `ottoq-intelligence` as an
   always-on container plus `OTTOQ_INTEL_URL` / `OTTOQ_INTEL_TOKEN`. Re-derived from
   `ottoq_intelligence_ledger` at 04:19 UTC, and this is the argument in one row:
   **`cpsat_service` averages 23 ms against cuOpt's 2,783 ms and Nemotron's 23,130
   ms** — fastest thing in the table by three orders of magnitude, 41 of 49 calls
   enacted, and it has not been called since 02:45. **CORRECTED ~09:20 AM CT: not
   because the host is down.** The box answers a CONNECT probe on 8080 and always
   did; what was missing is `OTTOQ_INTEL_URL` / `OTTOQ_INTEL_TOKEN` /
   `OTTOQ_BRIDGE_TOKEN`, absent from the project entirely. I could not have known
   the host's state either way — plain HTTP cannot egress from this container.

### Two retractions, mine

* **The improvement I credited to 0360 was not 0360's.** "Free stalls 2 → 30,
  charge 0 → 11, occupancy 21 → 43" was real but came from the one-off *manual*
  invocation I made while verifying that migration — the tick wiring never ran. A
  single manual call is not a fix; it looked like one because the numbers moved.
  G76/G77 are annotated.
* **"6.5% reroute success" was the wrong denominator.** It divided by all 31
  refusals when 24 of them are `superseded` or `vehicle_state_incompatible`, which
  the reactor is *right* to escalate and cannot reroute. The honest figure was 2 of
  7. G78's defect — an honest refusal scored as a miss — committed by me on the
  instrument measuring the fix.

### Two rules this night earned

* **A free-stall count is only meaningful as the INTERSECTION of the pointer gate
  (`stalls.reserved_by`) and the calendar gate (`ottoq_stall_bookings`).** Measured
  on staging: **59 pointer-free, 12 calendar-free, 11 free on both.** Anyone
  quoting `reserved_by` overstates availability five-fold. Third direction this
  two-authorities theme appeared in tonight (G84, the wash bays in `0260`, this).
* **A caller check must match the call syntax, not the bare name.**
  `position('ottoq_sim_advance_tick' in prosrc)` returned 4179 for the metronome and
  was read as "it calls advance_tick". 4179 is the offset of
  `ottoq_sim_advance_tick_***world***`. Third instance of one mistake class tonight,
  after the `_`-is-a-LIKE-wildcard trap and testing raw source instead of
  comment-stripped executable SQL — which bit again in `0371`'s own P9.

**And the standing heuristic at the top of this file earned two more instances, both
tonight, which is now six:** G82 — `ottoq_release_unusable_reservations`, correct,
wired into a function the live engine never calls. G86 — `perimeter_walkaround`,
produced for 90% of arrivals, mandatory, and with no executor. **Do not look for
what is missing; look for what exists and is never called.**

### ADDENDUM, 05:15 CT-minus-5 (05:15 UTC) — four more findings, and the one number that answers the CP-SAT question

Written after the section above, so it is the later half of the same night.

| # | what | state |
|---|---|---|
| G87 | `reliability.stranded_recharges` counts **neither recharges nor vehicles** — 239 events carrying 1,333 vehicle-requeues, published as `count(*)` of events under a name that says "recharge", when the writer grants no charge at all (it re-queues and temp-stages, per the never-bounce-to-the-gate doctrine). Wrong twice in opposite directions. | named; **do not quote that field** |
| G88 | **`ottoq_stall_free_between` offered charge stalls whose OCPP charger was `Faulted`** — the shared candidate source every proposer and the reroute walk go through. **CP-SAT caught it:** it declined four frames as having no offerable charge stall while our own pointer census said 4 were free, and the four were the faulted ones. **FIXED by 0372.** | fixed |
| G89 | **Two independently legal decisions summed to 239 kW over the depot's declared service maximum.** EV charging 1,691.8 kW (under its 1,800 nameplate) + BESS **charging at 968 kW** + 79 kW base load = **2,738.8 kW against `service_max_kw` 2,500**, reconstructing to 0.1 kW. `bess_dispatch` evaluates exactly **one** rule (`EN.003.bess_limits`, 234 evals, 0 failures) and it checks the battery's own envelope. **Nothing asserts the sum.** | **open — yours** |
| G90 | `site_energy_snapshots.peak_demand_kw_15min` is a **running peak of instantaneous import**, not a 15-minute quantity: ≥ `grid_import_kw` in 1,139 of 1,139 snapshots, never less. Reading it for demand billing overstates by 79%. **KPI 3 is correct** and derives its own rolling mean — the investigation started as "the KPI understates the peak by 44%" and that accusation was wrong. | named, low severity |

**G89 IS THE ANSWER TO YOUR CP-SAT QUESTION, AND IT IS BETTER THAN AN OPINION.** The
shared site power cap is one of the four load-bearing constructs CLAUDE.md 2.3 names,
and 2.5 — on R-12's evidence — records that **cuOpt cannot express a cumulative
resource at all.** G89 is the first time that constraint has actually been breached on
the twin depot, and the breach shape is exactly the one a per-consumer rule cannot
catch: each consumer legal, the sum not checked. A rule can be added (and should be,
measured-only first), but **what structurally holds a cumulative site cap while
scheduling inside it is CP-SAT.** That is what the always-on container buys, stated as
a measured breach rather than a preference.

**AND THE LOOP RESULT, NOW THAT THE RUN HAS FINISHED — `db/checks/0267` is the
definitive pair.** Both runs stopped on the same 540 sim-minute ceiling, 1,245 against
1,260 ticks, same seed, scenario, depot and speed:

| per tick | before | after | |
|---|---|---|---|
| **tasks completed** | 0.38956 | 0.42857 | **+10.0%** |
| commands issued | 8.120 | 6.258 | **−23.0%** |
| commands per dispatch | 60.2 | 45.3 | **−24.8%** |
| escalations | 0.3157 | 0.2325 | **−26.4%** |
| refusals | 0.3494 | 0.4032 | **+15.4%** |
| dispatches | 0.13494 | 0.13810 | +2.3% |

**Ten percent more work finished per tick, a quarter less command churn per dispatch, a
quarter fewer escalations — on identical inputs, and on three fewer vehicles.** The
extra refusals are the point rather than a regression: **210 of the 283 reroutable
refusals (74.2%) now find a stall**, against 2 of 7 measured just before 0368/0369.
`reservation_reclaim_blocked` was **zero across all 1,260 ticks**, which is the evidence
that 0371's removal of `SKIP LOCKED` did not reintroduce 0360's deadlock.

**AND I HAVE TO FLAG MY OWN OVERSTATEMENT, because it was in this file an hour ago.** At
halfway I read commands per tick as down **3.3x** and dispatches as up **29%**. Both were
artefacts of comparing a 51%-complete run against a finished one — command volume
accelerates in the second half of a busy_day. `0263` §2 named that confound explicitly
and then printed the numbers anyway, which is how a caveat fails to do its job. The real
delta is +10%, and +10% on identical inputs is a good night's work that does not need
help. `db/checks/0262` attributes **54 of the
first 78 reroutes to 0368 specifically**: they are the cases where the refused command
carried no `stall_type`, its real target was staging, and before 0368 the walk would
have hunted ten DCFC stalls instead of 113 staging ones.

**AND THE RE-LEARNING SUBSTRATE IS POPULATED AND ALREADY SAYING SOMETHING** (`db/checks/0266`):

| source | rank | disp | enacted | refused | superseded | rescued | enacted % | runs |
|---|---|---|---|---|---|---|---|---|
| `cuopt` | 10 | 24 | 16 | 7 | 1 | **4** | **66.67** | 1 |
| `greedy_constrained` | — | 111 | 25 | 33 | 53 | 0 | **22.52** | **2** |
| `ottoq_service_priority` | — | 2 | 0 | 0 | 2 | 0 | 0.00 | 2 |

`rescued_by_promotion = 4` is the ranked-candidate rescue path (0358/0359 + cuOpt v27)
firing for the first time — `0256` had recorded it as inert for two migrations.
`greedy_constrained` spans **two** runs and one of them was deleted outright by
tonight's purge, so the evidence-class property is now visible in a column. **And the
honest reading of 66.67% against 22.52% is "of the proposals each source commits,
cuOpt's are enacted three times as often" — a statement about selectivity as much as
quality**, because cuOpt proposes behind a gate that declines when there is nothing to
propose while greedy proposes on everything, and greedy's 53 `superseded` are a better
proposal displacing it rather than a failure. Settling which it is needs C5's
`p_policy`.

**AND THE VALIDATION THAT MATTERED MOST: THE DETERMINISM PAIR PASSES.** Run the moment
the twin depot was free (`db/checks/0268`) — `ottoq_determinism_pair(171717, 12,
'busy_day', …)`, 110.5 s, **both arms `validation_status = 'passed'`**, and
`ottoq_twin_determinism_verdict` reads **12 ticks compared, 12 identical, 0 divergent,
`deterministic = true`**. Six migrations touched the decide path tonight and five are
`forces_recert TRUE`; if the fourteen-atom property had not survived them, everything
above this line would be worthless. **It survived** — including 0371's replacement of
0367's `SKIP LOCKED` with a deterministic ascending-id selection, which is the change
this pair existed to test. The other half of that evidence is the 1,260-tick demo run
logging **zero** `ottoq.reservation_reclaim_blocked` events: the alarm never fired, so
the reclaimer neither deadlocked nor fell silent.

**A NEW STANDING INSTRUMENT: `scripts/coverage-guard.sql`.** It mechanises this file's
own heuristic and found G88 on its first run. Two bugs in it are worth knowing because
both made it lie toward manufacturing findings: matching a bare function name instead
of `name(` (the G82 prefix trap), and excluding PROCEDURES, which hid the fact that
`ottoq_demo_metronome` is one. Fixed, and the validation is that its known false
positive disappeared while its known true positive stayed.

**Five corrections of mine are recorded in the files rather than quietly fixed:** the
0360 attribution (above), the 6.5% reroute denominator (above), `cpsat_service`'s last
call (I quoted the FIRST call's date, turning a few hours of silence into six days), a
first cut of `coverage-guard` that reported 883 of 1,335 routines as uncalled, and the
partial-run figures in `0263` §2 that `0267` retracts.

**And a sixth that is the most instructive, because the trap was written down and I read
it an hour before I fell into it.** `scripts/schedule-round.sql` says, in its own header:
*"an IN-FLIGHT job of this shape reports `status='succeeded'`, `return_message='SET'`,
duration ~1 s, because the command is two statements and the row reflects the first until
the job ends. Rows under 60 s are therefore discarded as in-flight artefacts rather than
trusted as fast pairs."* I then wrote a watcher for the determinism pair that polled
`cron.job_run_details`, saw `succeeded / SET / 0.7 s`, called the pair complete and
**unscheduled the job while it was still executing.** Nothing was lost — `cron.unschedule`
removes the definition, not the running backend, and the pair was still live at 78 s when
I checked `pg_stat_activity` — but the watcher would have reported a determinism pass
that had not happened. **Reading a warning is not the same as encoding it**, and the fixed
watcher now discards any row under 60 s exactly as that header says to.

---

### Negative result, recorded so the hour is not spent twice

The wash bays looked wrong — 3 stalls reading 0 reserved / 0 occupied while
`exterior_wash` completed 11 times — and **both hypotheses were wrong.** They *are*
booked (31 bookings), through the calendar without `stalls.reserved_by`, which is
why a reservation census reads zero; and the 8 `interrupted` bookings whose planned
equals actual are not mislabelled — `ottoq_release_vacated_spaces` clips `during` to
the actual occupancy in the same UPDATE that sets the state, and the pre-clip
planned/actual survive in the `ottoq.booking_interrupted` event. The
`interruption_emission_ratio` invariant reads **16/16 = 1.000** on this run, so
interruption numbers here are trustworthy. `db/checks/0260` §2.

### SECOND ADDENDUM, 07:45 AM CT (12:45 UTC) — G89 is now instrumented, and it turned out to be the CP-SAT argument in a stronger form than I filed it

CI on PR #200 went green at **07:22 AM CT** after the migration-file fix; that was the
one thing outstanding and it is closed. Then, with the queue's own top item being
G89, I built its measurable half. Two migrations, `0374` and `0375`, plus
`db/checks/0269`. **Neither enforces anything** — no assignment changes, EN.001 is
untouched, and the enforcement decision is still yours for the reason below.

**WHAT RE-MEASURING G89 CHANGED, AND ONE THING IT DID NOT.** The finding holds
exactly. Three refinements:

1. **Nothing needed reconstructing — the site total is already a stored column.**
   `site_energy_snapshots.grid_import_kw` equals the component sum in **8,050 of
   8,050** snapshots on the twin depot, worst residual **0.10 kW**. So `0374` reads
   the twin's own meter rather than computing a second opinion, which is `0264`'s
   lesson applied on purpose.

2. **The mechanism is an incomplete meter, not just an unchecked sum** — and this is
   the sharper version of the finding. EN.001 *does* compare against
   `service_max_kw`. But its load term is
   `ottoq_depot_current_demand_kw` → `twin.ottoq_sim_compute_charger_load_kw` =
   `SUM(ocpp_sessions power)` **and nothing else**. So it asks a true question,
   correctly answered, **about a quantity that is not the site's load.** That is a
   better sentence than "nothing asserts the sum", because it says where to look.

3. **The rate is 1 in 8,050 snapshots across 9 runs — and the distribution is why
   that is not reassurance.** I nearly filed the rate as a downgrade. The histogram
   stopped me: buckets covering **1,800–2,700 kW are empty.** The site has never once
   operated between **1,714** and **2,739** kW. It does not climb toward the cap and
   occasionally tip over — it sits comfortably below and takes a single ~1,000 kW step
   clean over, and ~1,000 kW is the BESS charge magnitude. **A megawatt discontinuity
   in a metered load is the signature of a second decision adding, not of demand
   building.** So the rarity is the rarity of the coincidence. Nothing prevents it.
   That is the difference between a system that rides a limit and one that is blind to
   it, and only the second kind produces an empty middle.

**AND THE LIMITATION, because the queue's own G89 row asked for something else.** G89
recommended a projected-sum check **at `bess_dispatch`** — i.e. *before* the decision.
What I built is a **meter, not a projection**: it witnesses an excursion after the
fact and can neither prevent nor predict one. Deliberate, because it catches an
excursion however it arises rather than only via a BESS decision, and because it is
what makes the historical rate answerable across purges — which is the precondition
for deciding whether the pre-decision check is worth building. **But it does not
discharge that check, and I am not claiming it does.**

**THE DECISION THIS PUTS IN FRONT OF YOU, AND IT IS NARROWER THAN BEFORE.** Read
`SELECT * FROM public.ottoq_site_power_ledger`. It says **1 excursion, 1 clearable by
deferring the BESS charge, 0 needing EV action.** That last column is the point:
*every excursion on record would have been cleared by deferring the battery, and none
required refusing a vehicle.* At the excursion, deferring the 968 kW BESS charge
leaves **1,770.8 kW — 729 kW under the cap.** So the question is not "should the
shield refuse charging sessions" (which is what a naive site-cap rule would do) but
"should the BESS charge window yield to site headroom", which is an arbitrage
decision against demand charges. **That is a much cheaper change than a shield rule,
and it is still yours.**

**AND IT IS THE FIRST MEASURED INSTANCE OF THE CONSTRUCT cuOpt CANNOT EXPRESS.** A
shared site power cap across concurrent activities is a cumulative resource — one of
the four load-bearing constructs of CLAUDE.md 2.3 that R-12 established are absent
from cuOpt 26.08. Until tonight that was a vendor-documentation argument. It is now an
observed excursion on our own run: two legal decisions, no shared constraint between
them, 238.8 kW over a utility service contract. **Stronger than the doc citation,
because it is ours.**

**ONE SELF-CORRECTION, TWENTY MINUTES AFTER SHIPPING.** `0374` exposed a column
`usual_dominant_component` and its own comment claimed it answered *"what pushed us
over … whether enforcement should refuse a vehicle or defer a battery."* **It does
not.** It computes the largest single load, and here the two disagree: it reads
`ev_charging` (1,691.8, the biggest) while deferring the battery is what clears the
cap. A reader following that column **throttles vehicles for nothing.** `0375`
renames it `largest_component` and adds the pair that actually decides, asserted to
partition the excursions. Found by reading the instrument's own output once,
immediately after applying it — nothing else would have caught it, because the column
was correctly computed and internally consistent. **It was the name and the comment
that were wrong, which is the class of defect no assertion catches.** Same shape as
`0371` correcting `0367` earlier the same night: the instrument wrong, not the
finding, and both mine.

**AND A SECOND CORRECTION, WHICH IS THE ONE I MIND.** After applying `0374` I ran the
determinism pair — **12 of 12 identical, `deterministic = true`**, so the per-tick call
did not break the byte-identical property. The ledger then read **`live_rows = 0`**,
which is *correct* (the pair peaked at 1,050 kW against a 1,500 kW threshold, and
calling the detector by hand returned `{"tier": null, "total_kw": 498.2, "headroom_kw":
2001.8}` and wrote nothing). **But `live_rows = 0` is also exactly what a detector that
never executed would produce, and nothing in the ledger told the two apart — which is
G82, the finding I spent the night on, reproduced by me in the code that fixed it.** I
had proved the function works and *inferred* the tick runs it from `prosrc`. Better
evidence than 0360 ever had; still inference.

`0376` closes it: a third tier `armed`, one row per run on first execution, so a run
absent from it was never covered. It needed the `snapshot_id` unique index made
**partial** — an `armed` row shares its snapshot with whatever that instant later turns
out to be, and an unconditional index would have let the beacon **silently suppress a
real excursion**. A second pair then ran and the ledger holds **2 `armed` rows,
`source_kind='live'`, one per arm**, with determinism still **12 of 12**. *That* is
observation rather than inference, and it also proved the beacon is symmetric across
arms and that the partial index suppressed nothing. `db/checks/0270`.

**Seventh instance of this file's own standing heuristic, and the first where the thing
that exists and might never be called is something I wrote hours after writing the
heuristic down.** Which is the argument for `scripts/coverage-guard.sql` over
remembering it.

### THIRD ADDENDUM, 08:45 AM CT (13:45 UTC) — I HAD G89 WRONG, AND THE TRUE CAUSE IS A ONE-LINE FIX THAT IS YOURS

**Read this one before the two above it.** CI is green on every head (`0b47fe1` at
08:05 AM CT). Then I went to build the projected-sum check G89 asked for — and rule 5
stopped me, because **it already exists**, and what it turned up is better than the
finding it was checking.

**`ottoq_energy_orchestrate` computes the site sum every tick.** Literally:
`v_charge_cap := GREATEST(50, v_demand_target − v_base_load + v_solar + v_bess_dispatch)`.
The battery's own draw is subtracted kW for kW — that *is* the cumulative reasoning
G89 said was absent — and the result is published as a `charge_cap_kw` command.
**So "nothing asserts the sum" is false, and I had repeated it in `0374`'s header, its
table comment, its registry note and its lineage note.** `db/checks/0271` is the
retraction; `FINDINGS.md` G89 carries it.

**What survives of G89 is narrower and still real: no RULE asserts it.** The
orchestrator publishes, it does not refuse. **All 1,260** caps on the run carry
`"advisory": true` in their own payload. Measured against what actually flowed, the
advisory cap is mostly respected anyway — **26 of 1,260 snapshots (2.1%) drew more EV
load than the cap in force, worst overshoot 205 kW** — which is what makes this a
finding rather than an emergency.

**AND THE EXCURSION'S REAL CAUSE IS A PLANNING DEFECT WITH A ONE-LINE FIX.**
`v_demand_target` starts as `service_max_kw × factor` (2,500 × **0.9** = 2,250), then
is **replaced outright** by `ottoq_bess_reserve_target(...)` — with **no
`LEAST(v_service_max, …)`**. That function binary-searches for the lowest grid-import
ceiling the battery can hold, and **returns the forecast peak when it can hold
nothing.** It answers *"what can I do"*; the orchestrator uses it as *"what am I
allowed to do."* At **13.81% SoC** it returned **2,802** against a **2,500** contract,
producing a **1,762 kW** EV cap where the contract-derived arithmetic gives **1,210**.

| | |
|---|---|
| caps published on the run | 1,260 |
| demand targets above the 2,500 contract | **16** |
| worst demand target | **2,959** (459 kW over) |
| worst published EV cap | **2,804.4** — itself above the contract |
| **median demand target** | **1,048** |

**The median is why this is not a case for ripping the mechanism out.** At 1,048 against
a contract-derived 2,250, the reserve-shave override normally tightens the target by
more than half — it is doing its job. It loosens past the contract only when the
battery is empty and demand is high, which is exactly when it must not.

**THE DECISION, AND IT IS NARROWER AND CHEAPER THAN THE ONE I HANDED YOU AT 07:45:**

```sql
v_demand_target := LEAST(v_service_max,
                         COALESCE(ottoq_bess_reserve_target(...), v_demand_target));
```

I have not applied it. It lowers the EV charge cap in exactly those 16 ticks — trading
charging throughput at the worst moment for staying inside the utility contract. **On
the evidence that is the right trade** (a demand-charge excursion is expensive, a
breaker trip worse), but it is a throughput call on the one depot whose capacity is the
open question, so rule 8 says it is yours. Separately, making `charge_cap_kw` *binding*
inside the decide path is the larger question; per 2.9a it lands measured first, and
§2 of `0271` is that measurement: it would have bitten 26 times in 1,260 ticks at a
mean 67.7 kW.

**`0378` captures the 16 rows into `class='evidence'` first**, because
`ottoq_energy_commands` is `class='engine'` and the next demo run deletes every number
in this section. Fourth instance of the 0231 fragility in one night, after `0340`,
`0364` and `0374`. Read it with `SELECT * FROM public.ottoq_site_power_plan_audit`,
whose `all_advisory` and `all_reserve_shave` columns are assertions rather than
statistics — both read **true** over all 16, so the single-cause diagnosis covers every
row.

**AND A cuOpt CLAIM OF MINE THAT NEEDS WALKING BACK.** `0374` and `db/checks/0269` both
call this "the first measured instance of the cumulative-resource construct cuOpt cannot
express." **Overreach** — a cumulative site-power resource *is* reasoned about here, in
SQL, every tick. The honest version: **the site power cap is currently held by an
advisory publication plus an unclamped heuristic, where a scheduler carrying it as a
first-class hard constraint would not need either.** Still a point for CP-SAT. A weaker
and truer one, and I would rather you quote that version to anyone hostile.

**AND ONE MORE THING BUILT, 09:00 AM CT — `0379`, plus a bug it caught in my own key.**
`0378` deferred the "did we draw more than our own published budget" question to a
view. **That was wrong, and the reason is a real observability gap:**
`ottoq_active_charge_cap_kw` filters `status='executed'`, and
`twin.ottoq_sim_energy_controller` rewrites each prior cap to `superseded` — so on the
run, **1,259 of 1,260 caps read superseded and the single `executed` row is the run's
final command.** No query afterwards can reconstruct which cap was in force at tick N.
It has to be captured at tick time, which `0379` now does as a fourth ledger tier.

I nearly recorded the opposite: probing the accessor across all 1,260 clocks returned
non-NULL every time, which reads as "the cap was always available" and is the reverse —
it returned that one surviving row for every tick, because its 15-minute horizon is
later than every earlier clock. A historical question asked with a present-tense
predicate, caught because the answer was suspiciously clean.

**The bug `0379` caught before shipping:** `0376` keyed the ledger on `snapshot_id`
alone, on the invariant "one row per metered instant" — correct while `excursion` and
`high_water` came from one `if/elsif` and couldn't both fire. The new tier is
**independent** of both, so a tick over the site cap *and* over the published cap would
have had its second finding **silently dropped** by `ON CONFLICT DO NOTHING`. The exact
suppression `0376` existed to prevent. Key widened to `(snapshot_id, severity_tier)`.

**Validated:** determinism **12/12 for the third consecutive pair**; beacon at 4 `armed`
rows across 4 runs; the new tier exercised by a path test that this time ran inside
`BEGIN … ROLLBACK` and left **nothing** behind — which is the method `0377` should have
used, and confirms there was never a reason to write to evidence to test a write path.
`db/checks/0272`.

**One number to watch on your next busy_day run:** `ev_over_published_cap` should start
appearing — `0271` §2's reconstruction says it happened 26 times in 1,260 ticks, worst
205 kW. **If it stays at zero, that reconstruction is the thing to doubt first**, not the
detector.

### G78's STATUS HALF — DELIBERATELY NOT BUILT, and the reason is the whole point

The queue carried *"the G78 status half (`status='abstained'`) must land in one file with
`ottoq_agent_review`, `ottoq_intelligence_stack` and `ottoq_activity_feed` or it recreates
0341's non-summing buckets; forces_recert TRUE."* I picked it up, measured first, and
**stopped.**

`ottoq_proposer_scorecard` shows `abstained = 0` across **890** ledger rows, which looks
like the abstention machinery `0361` and `0364` built sitting inert. **It is not inert. It
is correct.** Measured:

| | |
|---|---|
| `forward_lex` (CP-SAT) rows in the disposition ledger | **0** |
| `forward_lex` declared in `ottoq_proposer_precedence` | 1 |
| rows with `abstained = true` | 0 of 890 |
| **distinct `disposition_reason` values containing "abstain"** | **0** |

Every reason in the ledger is concrete — `enacted_by_kernel`, `stall_reserved`,
`stall_occupied`, `entity_decided_by_other_proposal`. **cuOpt and `greedy_constrained`
genuinely never abstain**; CP-SAT is the one that abstains by design (`0364` records 9–11
of ~13–16 rows per fire), and it has never proposed in-engine because the host is
unreachable.

**So building it now would mean adding a status transition and three reader buckets,
forcing a recert, with zero rows to validate against and no way to produce one until the
instance exists.** That is a speculative abstraction, which rule 4 forbids — and worse, it
is precisely how you get an eighth instance of this file's own standing heuristic. Seven
things found today that existed and were never called; I am not adding the eighth on
purpose.

**It is blocked on the instance, not on effort.** The moment `ottoq-cpsat-propose` can
reach `/assign`, CP-SAT abstains on its first fire, and then the bucket has data the day
it is written. Building it in that order also means the three readers can be tested rather
than reasoned about.

---

## THE DISCIPLINE FIX — why the misses happened, and what changes

Three misses, one cause: **I audited behaviour, never coverage.** The certification
rounds prove the engine is *deterministic*. Nothing was asking whether it is
*complete*. Those are different questions and only one of them was instrumented.

So the standing change is a coverage instrument, run and reported like a round:

| question | instrument | status |
|---|---|---|
| Which registered rules can never fire? | rule `applies_to_actions` vs the action contexts the engine announces | **built, ad-hoc** — needs to be a standing check |
| Which routines has nothing ever called? | static reachability over bodies + views + triggers + cron + dispatch tables | **built, ad-hoc** — `0167` |
| Which certification columns are stale? | `ottoq_cert_matrix.stale` | exists, but nothing *acts* on it — the 48t column sat stale five days |
| Which KPIs have no data behind them? | none | **MISSING** — `0251` is the first piece |
| Which declared capability has no test? | none | **MISSING** |

**And a measurement lesson worth more than the numbers.** Chasing this I found
`track_functions = 'none'` — `pg_stat_user_functions` is not recording calls at
all. I was one step from reporting "250 of 543 functions never called" as a
finding. It would have been an artifact of a disabled instrument, exactly the
class of error that produced the 22-second KPI view (`0098`) and the stale
CLAUDE.md row counts. **Validate the instrument before quoting it.**

**A second lesson, about my own reasoning rather than the code, earned twice in
one day.** Both times I wrote some version of *"erring in this direction is
safe"*, and both times it was false:

* `0247` — the delete list. The reasoning was that a purge covering *too much*
  of an over-broad class was tolerable. It was not: that class held the cuOpt
  ledger, the SDR rail and the conflict ledger.
* `0251` — the backfill cutoff. The file said *"an over-stamp here is safe (it
  says 'not whole' of a run that is whole)."* It was not: a two-day arithmetic
  slip would have stamped 182 intact runs, rounds 31–35 among them, and
  suppressed the KPIs of the very runs the certification rests on.

**The phrase itself is the tell.** "Erring this way is safe" means I have worked
out the failure mode in one direction and *not* in the other, and then licensed
myself to stop. The correction is not to be more careful — it is to notice the
sentence and treat it as an unfinished analysis. Where a value either reproduces
a known set or does not, there is no safe side: pin it and assert the count
(`0251` A7 pins the backfill to exactly 729).

---

## P0 — blocking a claim we already make

| # | item | why it blocks | status |
|---|---|---|---|
| 1 | **The 48-tick flagship column is stale** | We say "the flagship matrix is green". It is six of seven. `busy_day/171717/48t` has not run since 2026-09-04, sits below the recert floor, and its history predates four fingerprint migrations. | **RAN AND FAILED ITS BAR.** Both pairs fired 2026-09-09 15:45/16:10, each passed internally, and they disagree with each other on `endst` — within it, on `world` alone (`db/checks/0169`). `0252` applied, so the column is now declared and readable. Re-test scheduled as round 37 (jobids 552/553) with `wsec` recording which world section moves; prediction committed in `0170`. **Still six of seven. Not green.** |
| 2 | **`0251`: a purged run must say "gone", not "zero"** | `ottoq_kpi_five` returns `{}`/`null` for a purged run — identical to a real run with no bookings. A hollow number that carries a run ID defeats the one rule the whole project rests on. | **APPLIED** 2026-09-12 03:42 UTC, version 20260912034252. A1–A7 passed; 729 runs stamped, matching the doomed set exactly. A purged run now returns a `purged` block and nulls; an unpurged run still carries all eleven keys. |
| 3 | **Nothing acts on `stale`** | The matrix computes staleness and no process reads it. That is how #1 survived five days. A round should schedule its own stale columns. | **half done** — `0252` drafted: `ottoq_cert_columns` declares what should be covered and `ottoq_cert_coverage()` returns MISSING/OVERDUE/UNREGISTERED. It makes the gap visible; it does **not** close the loop. The auto-scheduler is still open. |

| 3b | **G46 — the canon rebases when another run's leftovers move (`db/checks/0187`)** | Round 41 passed 10/10 pairs and agrees with round 40 on **thirteen of fourteen atoms in all nine columns**. The fourteenth, `endst`, moved in the six flagship columns by exactly one number: `endst.legs.fgn.n` 13 → 9 — a count of *other runs'* itinerary legs in live states, in the fingerprint on purpose (`0125`, the cross-run hazard set). `ottoq_cert_matrix` takes the newest pair as canon and walks back while atoms match, so a foreign-row change breaks the streak **and silently installs a new canon**. Six flagship columns went green → streak 1 with no engine change. Last night's D2/D3 runs caused it; with demo runs on flagship now routine this gate will cry wolf and then re-baseline itself. Underneath it: nine legs from a run that **completed 2026-08-29** are still `planned` — nothing closes a finished run's legs (G13's janitor gap, first flagship measurement). | **open, round 42 blocked on it.** Two candidates in `db/checks/0187`: (a) retire the residue with a scoped `UPDATE`, then report non-zero foreign residue as `inconclusive` rather than passing (the matrix already excludes inconclusive pairs; costs one migration and a one-time recert), or (b) judge the canon on the run's own sections and report `fgn` loudly beside the verdict (cheaper, no recert, but creates exactly the reported-not-judged trap G25 exists for). Needs the adversarial review `0259`/`0261` got. |

| 3c | **G47 — a certified proposer has never once been followed** | `ottoq_external_proposals` by source and context, 2026-09-13: `ottoq_service_priority` has **2,335 proposals over 15 days (08-29 → 09-13) and 0 enacted**, in the `service_sequencing` context — which demonstrably enacts, because `agent_probe` got **40 of 240** in that same context on 09-09. It is one of only three rows in `ottoq_certified_proposers`, so it is trusted enough to run inside a certification arm and has never influenced an outcome. Either the selector never consults it for that context, or every row it writes loses a tie it cannot win, or its proposals are structurally infeasible. Unexplained. | **ROOT-CAUSED the same night (`db/checks/0188`); the fix is open.** Not a dead seat and not infeasible rows. The seat is wired (`ottoq_decide_tick` line 965 calls the selector for `service_sequencing`); the proposals are consumed — **446 decisions name `ottoq_service_priority` as the enacted action's source** — and **all 446 carry `outcome_status = 'noop_no_candidate'`**, set at line 1029 under the comment "NO BAY -> DO NOT ENTER ONE". The flagship depot has **two** service bays and they are taken: 1,725 bookings in three days, booked by the bay loop §(4b) **earlier in the same tick**. So this is L-60's defect on a different resource: nothing protects the resource a proposer names, and here the competitor is the disposer's own earlier section. **The corollary matters for the whole agent thesis: under contention the proposer is exactly who loses, because it is asked last.** Fix candidates, increasing risk: (a) make the one-tick hold resource-generic, not stall-specific (it was once numbered `0264`, then `0266`; it has **no number** today — reviewed and sent back per `db/checks/0194`, and `0266` now means the matrix fix); (b) pass the bays booked this tick into the proposer's context so it abstains honestly; (c) reorder the tick so §(5) precedes §(4b) — a recert and a behaviour change for one lane, last resort. |

| 3d | **G48 — a replay pair is counted as a certification (`db/checks/0190`)** | `ottoq_determinism_pair_replay` creates its arms exactly like the certification pair — same `run_by = 'cert_harness'`, same `validation_notes` shape with an `arm_a` object — and then injects a captured proposal stream into both. `ottoq_cert_matrix` selects on exactly those two things, so a replay pair is indistinguishable from a certification pair to the instrument that decides whether a column is green. Measured: **nine pairs carrying the replay key already exist on two canon columns** — seven that actually injected a stream (24 or 5 proposals per arm) plus two zero-injection controls, and **one of the seven FAILED**; read from before the floor they appear in `pairs_seen` and as `f` in `history`. The only thing protecting today's canon is that all nine predate the recert floor. Two failure modes, the second worse: a failing replay reads as a certification failure and costs a round; a **passing** replay becomes the column's canon, so `canon_prop` silently becomes the injected stream's hash and every later certification pair correctly disagrees with it — G46's silent rebase with a worse story. The verdict already carries the marker (`replay_injected`) the matrix would need, and the matrix does not read it. | **open; fix belongs in G46's migration** — same function, same round, same recert conversation. The predicate is now exact and measured (`0190` §4): `replay` is a top-level key holding the replay_id and it is **present with a null value on a control pair**, so `? 'replay'` would wrongly drop honest certification data — use `->> 'replay' IS NULL` together with `COALESCE(arm_a->>'replay_injected', 0) = 0`; better, give replay pairs their own `run_by` so the exclusion does not depend on a jsonb key (that touches `ottoq_determinism_pair_replay`, so md5 pin + reversal assertion, and it must not disturb the certification pair it shares code with); then `ottoq_cert_coverage` should report replay staleness separately, because Posture B's claim rests on it. **Until it lands, the D3 replay proof must use a dedicated seed, not a canon column's key.** |

## P1 — the model cannot orchestrate optimally without these

| # | item | measured evidence | status |
|---|---|---|---|
| 4 | **CORRECTED 2026-09-12 — the objective function EXISTS. It is connected to nothing (G45)** | My original entry said "no objective function" and that was wrong in the direction that matters. What is true: **the SQL engine has none** — the catalog search stands, the decide path ranks by a fixed four-term key (`fits_window DESC, minutes_to_deploy ASC, open_must_do_min ASC, vehicle_id`) and there is no scalar. What I missed is that **the Python layer already has the whole thing**: `intent/intent_v1.json` declares 11 lexicographic objectives and 6 regimes; `intent/solve.py` resolves a regime to a pass sequence; `policies/regime.py` drives the solver from the declared intent; `solvers/cpsat/model.py` implements `min_tardy` / `min_peak` / `min_flow` with ε-constraints (`max_tardy_total`) and a `rejection_saving_ceiling` so weights cannot buy a better score by dropping assets. `policies/test_regime.py` shows *measured* trade-offs — `grid_peak` (min_tardy, min_peak) gives flow 2937 min / peak 150 kW, `rush` (min_tardy, min_flow, min_peak) gives 1676 min / 400 kW. And `intent/learn.py` is the learn loop, which deliberately refuses to train on run outcomes because the twin replays OTTO-Q's own decisions and would tune against our own bugs. **So the real defect is the wiring, and it is this list's governing pattern again:** `proposer/orchestrate.py` has no `psycopg`, no `supabase`, no `INSERT`, no `ottoq_submit_external_proposal`, and `grep` finds its only caller is `proposer/test_orchestrate.py`. `ottoq_certified_proposers` holds exactly three sources — `greedy_constrained` (12,403 proposals), `ottoq_service_priority` (1,904), `cuopt` (1) — and the forward/CP-SAT orchestrator is **not one of them**. The one component that optimises a declared objective cannot reach the component that decides. | **2026-09-12 17:20 UTC — the adapter is built; the seat is drafted.** `bridge/proposer_bridge.py` (non-kernel; 19 tests, no DB in CI) reads the frame, calls `propose()`, and submits `forward_lex` rows through the door — never an INSERT. `db/checks/0184` then shows the bridge alone changes nothing: the selector's `created_at DESC` always prefers the greedy row the tick regenerates, and the hold is cuOpt-gated, so a live `forward_lex` row is heard and never followed (and a replay of it would WIN the tie it loses live — §2). Drafted, PENDING, apply after round 39 is judged: `0259` moves the four literals into `ottoq_proposer_precedence` (A2: 14,779 historical winners, 0 differ; forces_recert FALSE with proof) and `0260` gives every fire a ledger row (`ottoq_proposer_fire_log`, `ottoq_proposer_submit_batch`). **And the second proposer, same seat:** `bridge/llm_proposer.py` puts a language model's PHYSICAL proposals through the door (the dial-writing Nemotron agent never touched the shield); shape-only harness, priced per fire, per-run dollar cap, `llm_advisor` seeded at rank 20 in `0259`. **Still open — narrowed 2026-09-13 01:40 UTC after two live runs (`af2def1b`, `ccf48af1`; 90 rows, 0 heard; `demo/D3_RUNBOOK.md` §5, `db/checks/0186`):** 0262 registered the hold key 0259 forgot; the hold then engaged (32 holds) and still nothing was heard, because `ottoq_build_decision_frame` carries neither stall reservations nor charger state and the selector pre-filters on both — every stall the proposer named was reserved, just-occupied, or Faulted. Next: 0263 (frame carries `reserved_by` / `reservation_expires_at` / `station_state` / per-vehicle `reserved_stall_id`) and a decision on whether a pending `holds_tick` proposal also holds its stall for one tick (tick path, forces recert). Then the live run, capture and replay pair. **[CORRECTION 2026-09-13 14:35 UTC: the frame fix shipped as `0265`, not `0263` — applied 12:26 UTC, consumer verified in `db/checks/0195`. The one-tick hold was SENT BACK (`db/checks/0194`) and has no number. So of this sentence's two "next" items the first is done and the second is not going to happen in the form described; the live run, capture and replay pair remain open, and the replay must use a dedicated seed, never a canon column's key.]** (a) and (b) below unchanged. *Original text:* **re-scoped, not started.** The work is an adapter + certification, not a design: submit through `ottoq_submit_external_proposal` under the existing deferral pattern so the disposer still disposes, register as a certified proposer, and let `h_prop` hash it into the verdict. **Two things must be settled first:** (a) `intent_v1`'s `steady_state` order (readiness → service_completion → energy_cost → … → bess_peak_shave 10th) vs the prototype's regime pass orders must be reconciled explicitly, or an A/B measures two different questions; (b) R-13 is still the right request, but narrowed — the *structure* question is largely answered by the prototype, so what remains is whether lexicographic-with-ε matches published practice and whether the weights are sourceable. #14 is unblocked by this entry: the quantity IS defined, just not where the engine can see it. |
| 5 | **DCFC cooldown absent** | Zero matches for `cooldown\|cool_down\|min_gap\|recovery_min` across every function in `public`, `ottoq`, `twin`. Back-to-back fast charges on one charger are schedulable with no gap. CLAUDE.md 2.5 names it as load-bearing. | not started |
| 6 | **Tariff never reaches a scheduling decision** | No function that writes a booking, reserves a stall or emits a command references tariff. Price is snapshotted, billed onto the SDR, rule-evaluated by `TW.004` (never fires) — never used to place work. | not started |
| 7 | **The overnight wave is a slot, not a mechanism** | `ottoq_plan_overnight_wave`: 0 callers. `ottoq_wave_plan`: 0 rows. `TW.002`: never evaluated. The twin reaches a charged fleet by charging everything. | not started |
| 8 | **No re-solve** | A shield refusal produces a hold and a logged decision; the vehicle is reconsidered next tick and nothing triggers a re-solve. `0156` exists because a proposal that could never fit was re-made and re-refused every tick for a whole run while a slower point stood empty. | not started |
| 8b | **The settlement rail is financially empty (`0168`)** | 220,946 SDRs, 100% with a `tariff_id`, **0% with energy, cost or cost components**. `ottoq_visit_cost_attribution` has 0 rows and **no function anywhere inserts into it**; `ottoq_compute_visit_cost` has 0 callers; the attach trigger is enabled, correct, and has never fired; `sdr_issued` 125,648 vs `sdr_costs_attached` 0. CLAUDE.md 2.6 calls the SDR the strategic instruction of the entire build — telemetry and protocol are real, **settlement is a pipe with nothing flowing**. Blocks the `energy_cost` objective, which is one of only five with a *sourced* dollar value. | **not started — needs a judgement call from Chase first: may twin-simulated energy produce a dollar figure that looks like production revenue?** |
| 8c | **The readiness floor is measured by a function nothing calls** | `intent_v1` ranks `readiness` **first, as a floor**. `ottoq_kpi_dispatch_readiness(p_run)` measures it *well*: filters to deadline-bearing needs, bounds by the run horizon (0176), separates `no_charge_needed` from `stranded`, and **reports its own denominators** (`visits_with_due`, `visits_without_due`, `due_beyond_horizon`) — the `0189` population discipline. It has **0 callers** and is **absent from `ottoq_kpi_five`**. Fifth instance of the pattern. **Not a one-line fix:** its `end_soc` comes from `public.vehicles.current_soc`, which the function itself flags as *live shared state, not run-scoped* — the `0145` defect class. Wiring it into the shipped payload without a run-scoped end-SoC source would put a non-reproducible read into a KPI. | **not started** — needs the run-scoped end-SoC first |
| 8d | **`dispatch_due_at` coverage is correct, and I nearly filed it as a bug** | 52,817 of 104,957 needs carry a due time — which looks like 50% blindness until you group it: `overnight_hold` 100%, `immediate_dispatch` 100%, `standard` 0%, `tech_hold` 0%. It is populated for exactly the urgency classes that *have* a deadline. A standard visit cannot be late; a tech hold is open-ended. **Recorded as a non-finding on purpose** — the near-miss is the useful part, and it is the same shape as `track_functions='none'`: a ratio that looks alarming until you ask what the denominator means. | closed, no action |
| 9 | **Cold-start, and segmented charging** | Both reach planning only as durations/derates. Scheduled segments with a per-segment power profile are CP-SAT-only. | not started |

## APPLY ORDER for the next window (written 2026-09-13 05:25 UTC, after round 41)

Nothing below is applied. The preconditions are the standing ones: `pg_stat_activity` clear of
`ottoq_determinism_pair` / `ottoq_ab_pair`, no `r4*` cron job scheduled, no `ottoq_sim_runs` row
`running` or `paused`. Verified clean at 05:14 UTC (0 live runs, 0 cert jobs, 0 busy backends).

| # | change | what it fixes | gate / recert | verify with |
|---|---|---|---|---|
| 1 | ~~**`0263` matrix admissibility: G46 + G48 in one file**~~ — **DONE 2026-09-13 13:56 UTC, SHIPPED AS `0266` (not 0263), version `20260913135634`.** The review that returned "sound_with_changes" and "unsound" (`db/checks/0193`) was answered in full; the rebuilt file and its six review lenses are recorded in `db/checks/0197`, the standing shape check in `0198`. Nine columns green, streaks intact; the foreign half now has its own canon in `ottoq_cert_residue` | the canon rebases when another run's leftover legs move (`0187`), and a replay pair is counted as a certification (`0190`) | same function, same round, same recert conversation — classification is part of the design, not an afterthought | `ottoq_cert_matrix` before/after on the same floor; the nine replay pairs must vanish from `pairs_seen`; `db/checks/0187` §1 and `0190` §1–2 re-run |
| 2 | **`0265` the frame carries what the selector filters on** (renumbered from 0263 — the matrix fix takes 0263/0264, see the note below) | `L-61`: the proposer plans onto stalls that are reserved, just-occupied, or behind a `Faulted` charger | the frame builder IS on the certified tick path (`ottoq_decide_tick` line 32 → `ottoq_capture_decision_snapshot`), but the frame's content is **not** one of the fourteen atoms — exposure is `ottoq_score_run`, `ottoq_certify_run`'s B1–B3 breach checks and the twin digest. Classify from that, with proof | a frame fetched for a live run must carry `reserved_by`, `reservation_expires_at`, `station_state`, `ocpp_charger_id` and a per-vehicle reservation; `proposer/` treats reserved-for-other and `Faulted` as busy; the 14 atoms unchanged in a probe pair |
| 3 | **the one-tick resource hold — NUMBER RELEASED (it is NOT `0266`; `0266` is the matrix fix, applied). REVIEWED AND SENT BACK, `db/checks/0194`: both lenses unsound, and the decisive finding is that it cannot arm at all under contention (the ARM needs `reserved_by IS NULL`; at tick 3 of `ccf48af1` that set was empty). Redirected to `0188` fix (b), visibility, of which `0265` is the first half** | `L-60` for stalls **and** G47 for service bays (`0188`) — so the mechanism must be **resource-generic**, not stall-specific | run-scoped key defaulting to 0, spliced with md5 pins on `prosrc` and a reversal assertion, exactly as `0259`/`0261` did | with the key off, a probe pair must be byte-identical on all fourteen atoms; with it on, a held proposal's named resource must survive the reservation book, greedy, and the local heuristic for one tick; no vehicle starved |
| 3b | ~~**one observed retention purge pass**~~ **DONE 2026-09-13 14:16-14:25 UTC — 7,300,205 rows across 939 doomed runs, every table matching the pre-flight prediction exactly, and the nine flagship foreign live legs 9 → 0 (`db/checks/0201`). The blocker was not scheduling: `ottoq_retention_purge_runs` REFUSED with "1 blocking run-scope defect" because `0260` left `ottoq_proposer_fire_log` with no FK to `ottoq_sim_runs` — fixed by `0267` (`db/checks/0200`). STILL OPEN: VACUUM/REINDEX (the space is not back — 17 GB database, `ottoq_events` 3429 MB unchanged by the delete) and putting the run purge on cron, which it has never been on.** Original entry: then REINDEX, then the nightly cron | the nine residue legs G46 is about to be blamed for; and `db/checks/0191`: the purge is a **canon-rebasing event**, so it must run after the matrix fix and before round 42, never on a nightly cron before the fix | none — the procedure already refuses on a blocking run-scope defect, refuses an allow-list wider than `class=engine`, refuses an allow-listed parent of a RESTRICT FK, and **skips while a determinism pair is in flight** | `db/checks/0191` §1 before and after; `endst.legs.fgn.n` must reach 0 and stay there; a purged run must still answer `purged` through `ottoq_kpi_five` (0251) |
| 4 | ~~**round 42**~~ **DONE 2026-09-13 16:49 UTC — ten pairs, nine columns, all three predictions HELD.** Nine of nine engine columns green with every canon RE-DERIVED unchanged across the 7,300,205-row purge (48t streak 6 → 8); the residue column moved to `13e2e154` and named `legs` on exactly the seven flagship columns, and moved on neither instrument for the two grid columns. 0193's stricter proof also holds: `r42_i` and `r42_j` agree with each other on all fourteen atoms. `db/canons/round42.md` | three flagship streaks to rebuild, on a canon that is stable **because** the janitor already ran. It is also the first real test of `0266`'s split: the engine columns must still match canons recorded BEFORE the purge while the residue column moves and names `legs` | — | `scripts/schedule-round.sql` with `v_round := 42`; judge per `db/canons/round41.md`'s format |
| 5 | **the replay proof** (Posture B, `0237`/`0239`) | the claim that a nondeterministic proposer can be consumed safely is still unproven end to end | **must use a dedicated seed, never a canon column's key**, until G48 is fixed (`0190`) | `ottoq_proposal_replay_capture` from run `ccf48af1` (90 `forward_lex` rows), then `ottoq_determinism_pair_replay`; `h_prop` non-trivial and equal across arms |
| 6 | **the live D3 run** | the demo claim itself: an agent proposes, the kernel follows or refuses with a reason | only after 2 and 3; flagship, not grid (`demo/D3_RUNBOOK.md` §6) | `db/checks/0189` afterwards — a `forward_lex` row must read `followed`, or the verdict column must say which of the two zeros it is |

Order matters in exactly three places: 1 before 3b before 4 (a round judged against a rebasing
canon proves nothing, and the janitor rebases it — `db/checks/0191`), 2 before 3 before 6 (a hold
that protects a resource the proposer cannot see is a hold on the wrong resource), and the nightly
purge cron comes last of all, because switching it on before the matrix fix costs a round every
night the purge reaches a run with live residue.

**RENUMBERING, decided 2026-09-13 05:45 UTC.** Two design workflows ran in parallel and both wanted
`0263`/`0264`. The matrix fix goes first (a round judged against a rebasing canon proves nothing), so it
takes the numbers: **`0263`** matrix admissibility (G46 + G48: a replay is not a certification, and a
canon is a pair the depot was clean for) and **`0264`** the coverage clock (a column that stops
certifying must say so, rather than reading OK because the matrix went quiet). The proposer pair moves
up: **`0265`** the frame, **`0266`** the one-tick resource hold. Every `0263`/`0264` reference in
`demo/D3_RUNBOOK.md` §5, `proposer/README.md` L-61/L-62 and `AGENT_API.md` predates this decision and
means the frame fix and the hold — i.e. `0265`/`0266`.

**AND THE RENUMBERING DID NOT SURVIVE CONTACT. CORRECTED 2026-09-13 14:35 UTC, from the applied
migrations rather than from this note.** What the plan above says and what is in `db/migrations/`
disagree, and the plan is the one that is wrong:

| planned | actually |
|---|---|
| `0263` matrix admissibility (G46 + G48) | **shipped as `0266`**, applied 13:56:34 UTC, version `20260913135634` |
| `0264` the coverage clock | **never built.** The number is unused |
| `0265` the frame | `0265`, applied 12:26 UTC — the one line that matched |
| `0266` the one-tick resource hold | **has no number.** Reviewed and sent back (`db/checks/0194`); it will take a fresh number if it is redesigned |

So **`0263` and `0264` are free and mean nothing**, and `0266` means the matrix fix and only that.
Anyone following the table above would have gone looking for today's work at `0263`, found an empty
number, and concluded G46 was still open. Two further numbers were spent the same afternoon and are
NOT in the plan above at all: **`0267`** the fire log's missing FK (the blocker that had been silently
stopping the retention purge since `0260`) and **`0268`** the lineage row `0267` omitted.
The lesson is the one this file keeps relearning: a numbering plan is a claim about the future, and the
applied migrations are the only record of the past. Read `MIGRATION_LOG.md`, not this paragraph.

**And one design simplification `0191` hands to step 1:** `0187`'s candidate (a) proposed a bespoke
scoped `UPDATE` to retire the nine stale legs. It does not need one. `ottoq_itinerary_legs` is
allow-listed, `class=engine`, and the run holding all nine residue legs is finished, non-production,
three weeks old and archived — so the purge will retire them as a side effect of doing its job, with
guards the bespoke UPDATE would have to re-earn. Fix the instrument; let the janitor clean the floor.

## P0b — the named carrier of the one uncertified column

**APPLY ORDER for the window after round 38's last pair (15:55 UTC + runtime), `pg_stat_activity` clear:** `0256` (trigger fix, `forces_recert=TRUE`) → `0257` (second floor + catalog pin, `forces_recert=FALSE`) → `0258` (the live-playback refusal, `forces_recert=FALSE`). **The order is not cosmetic:** `0257`'s A6 pins `ottoq_determinism_pair` by md5, so it asserts the state of the tree it was written against and must run before anything else is added. All three carry their own pre-flight and md5 guards, and all three still header `migration-version: PENDING`, which is the in-repo marker that they are drafted and unapplied. **And the CI lesson from 14:32 UTC:** adding any file to `db/migrations/` makes `MIGRATION_LOG.md` and `scripts/check-drift.sql` stale — run `scripts/gen-migration-index.py` and `scripts/gen-drift-sql.sh` in the SAME commit, or `tests/test_migration_hygiene.py` turns the PR red.

| # | item | measured evidence | status |
|---|---|---|---|
| 0b | **G46: the sim teardown stamps the wall clock into hashed world state (`0173`)** | `ottoq_sim_advance_tick` → `ottoq_sim_release_depot` on reaching the scenario's sim-clock end (`0102`'s teardown) → `last_state_change = now()` on every vehicle → hashed by `ottoq_world_fingerprint`. Measured: all 116 vehicles carry the single value `2026-09-12 06:20:00.190665`, the wall-clock instant the job fired, against a sim clock of Sep 1–2. `now()` is the TRANSACTION timestamp and both arms share one transaction, so **a determinism pair can never fail on it** — invisible by construction. The teardown fires only at 1,440 sim minutes = **exactly tick 48**, which is why six columns reproduce across three days and the seventh cannot across 32 minutes. Third instance of the G15/`0137` family. | **APPLIED** 2026-09-12 13:06 UTC, version `20260912130622`, `forces_recert=TRUE`. A1-A7 passed; body `46738ed8` -> `714f812d`; floor moved to 13:06:22. **NOT SUFFICIENT ALONE** - see 0c, which was found by asking why a wall clock was still landing after the fix. Sweep done the general way: of all 28 hashed columns across the five fingerprint sections, `vehicles.last_state_change` is the ONLY wall-clock-written one, by exactly three routines (`ottoq_sim_release_depot`, `twin.ottoq_sim_seed_fleet` ×2, `ottoq_benchmark_reset`) — all sim setup/teardown, none production, and release_depot's write already sits inside a sim-only `v_world_reset` branch (`0114`). Fix: stamp the sim clock each already holds. `forces_recert=TRUE` — lands at the START of a window with a full round behind it. **Blocks certifying `busy_day/171717/48t`.** |
| 0c | **P0b-c ANSWERED: the BEFORE trigger re-stamps what the teardown fixed (`0176`)** | One UPDATE, one expression, two stored values. After round 38's 14:15 pair: 96 flagship vehicles hold `2026-09-01 08:00:00` (the run's sim clock, 0255's value) and **20 hold `2026-09-12 14:15:00.155073`** (the transaction's wall clock) - written by the single `UPDATE vehicles SET ... last_state_change=COALESCE(v_sim_clock, now())` in `ottoq_sim_release_depot`. A statement cannot store two values for one expression, so **the split itself proves a BEFORE trigger rewrote the subset**; no second query needed. The trigger is `trg_vehicle_state_change` -> `log_vehicle_state_change`, and the subset is exactly the `0061` equal-value case: at a teardown the value written IS the final sim clock, so every vehicle that last changed state in the final tick has `NEW = OLD`, the guard fires, and the fallback runs. Its sim branch asks for `status='running'` and **both teardown routes flip the status first** - `stop_and_reset` via `mark_stopped` ("the lookup path can no longer find it"), `advance_tick_world` via `status='completed'` mid-function (`0103`) - so it falls through to `NOW()`. Invisible inside a pair forever (`now()` is the transaction timestamp, both arms share it); invisible at 6/12/24 ticks (route A runs after the atoms are captured, and the next pair's reset canonicalizes it - which is why `0175` measured grid `endst.world` stable for three days while the grid depot carries a 13:43 wall stamp on one of four vehicles); **visible at 48 ticks only**, where route B fires inside tick 48, before the atoms. | **0256 drafted, not applied.** Fix: a second, status-independent COALESCE branch reading the `ottoq.sim_run_id` GUC that both teardown routes already set one line earlier - `0092` added it for this exact class of blindness, and the trigger is the one teardown reader that never consults it. Inserted *after* the existing branch so nothing that resolves today changes; narrowed by the same depot predicate and by `run_by <> 'production_live'` (all 8 production runs carry a real-clock `sim_clock_current`, and `production_start`/`_stop` are themselves GUC setters, so production keeps `NOW()` explicitly rather than by luck); the GUC is parsed behind a uuid-shape test because a bad cast inside this trigger would abort a tick. Verified sufficient rather than partial: `sim_clock_current` is **not NULL** on route B (`2026-09-02 02:00:00` on all four recent 48t runs), so 0255's branch does resolve there and the trigger was the only thing replacing it. `forces_recert=TRUE`. Prediction committed in `0176` before round 38's 15:23/15:55 pairs: they still disagree. |
| 0d | **P0b-b CLOSED (`0182`): four off-path wall clocks judged, three correctly left alone** | `twin.ottoq_world_advance` serves only `production_live` runs and a production depot's world genuinely runs on the wall clock — **changing it would be the error**; it also killed my own metronome hypothesis for 0c, since cert runs never match its `WHERE`. `ottoq_cert_arm` + `ottoq_cert_arm_wave` are reachable only from `ottoq_cert_battery_step`, whose sole entry point is cron **jobid 13, `active=false` since 2026-07-30** after 9,240 runs — dormant, with a recorded precondition: fix both before that job is ever re-enabled. `twin.ottoq_sim_confirm_commands`'s `now()` fallback is **proven** unreachable on the cert path: `advance_tick_world:39` passes `v_new_sim_clock`, assigned unconditionally at `:30` and only clamped at `:31` (NOT the same thing as the `out_sim_clock_after` out-parameter that route A tests for NULL — conflating them would have produced a fix for a bug that does not exist). Also corrected: a `prosrc ~ name` scan reported 4 callers of `world_advance` and **two were comments**, one of them in `decide_and_dispatch`, which IS on the cert path — had it been real, 0255's scope claim would have been wrong. A name-match count is not a call graph. | **closed with one migration and four written arguments** — three of the four would have been WRONG to change, which is why it was a list item instead of a sweep inside 0255. |
| 0e | **A tick whose SIZE is real elapsed time, and only a NULL prevents it (`0182` §5, `0258` drafted)** | Found while reading `advance_tick_world` for 0d. With `payload->>'playback_mode' = 'live'` the tick length is `clock_timestamp() - last_tick_at`, so **the sim clock itself** — not a stamp on it — would differ between two arms, and every duration, deadline, booking and charge interval downstream. **Unlike every other item on P0b-b, no fingerprint would be subtle about it: the pair could never pass, and the cause would be a jsonb key with no migration behind it.** The function's own comment states the invariant — *"'fixed' (default) … so certs/benchmarks stay deterministic"* — and **nothing enforces it**. Measured: 971 cert + 9 benchmark runs all lack the key (→ `fixed`); exactly one run in history used `live` (`operator_demo`, 2026-08-29); `ottoq_determinism_pair` has **zero** mentions of `playback`. `twin.ottoq_sim_start_run` never writes the key, so a cert run is `fixed` **by absence**. | **`0258` drafted, `forces_recert=FALSE` and A5 measures it** (0 of 982 cert/benchmark runs ever non-fixed, so no past verdict could differ). Guard is at the **point of use**, not the pair's pre-flight: the scenario table has no such column, so a pre-flight read would have asserted nothing — a guard that always passes, worse than none — and the key is read every tick, so a payload edited mid-run has to be caught there. **It refuses rather than coercing:** a certification whose clock is not the clock its payload claims must not produce a verdict. Production and demo keep `live` untouched. |

## P2 — registered but unreachable capability

| # | item | measured evidence | status |
|---|---|---|---|
| 10 | **9 of 29 rules can never fire (G44)** | Six are `block` severity. The engine announces four action contexts; every unreached rule listens outside that set. `SM.001` has had 1.19M vehicle state-change events go past it. | **ROOT-CAUSED 2026-09-13 (`db/checks/0192`).** Measured: the shield has ever been probed at **four** contexts — `task_start` (2,701,143 evaluations, 13 rules), `stall_assignment` (544,413, 5), `redeployment` (90,244, 6), `bess_dispatch` (2,222, 1) — three starts and one energy dispatch. Nothing probes at completion, arrival, a state transition, or an override. And **all nine unreachable rules have evaluator functions that EXIST and are callable**; the code is loaded and nothing calls it. The reachable twenty are all preconditions; the nine are invariants over transitions and outcomes (state-machine legality for vehicle / stall / BESS, role gating including `emergency_stop` and `brain_pause`, audit note on override, physical presence at completion, queue depth at arrival), and a gate placed at a start cannot check any of them. **Claim consequence, now in `AGENT_HARNESS.md`: twenty of twenty-nine, at four probe points — never 29, never 52.** Each fix needs a new probe point, which moves `h_rule` (a certification atom), so each is `forces_recert=TRUE` unless gated off by default, and none belongs in the same window as `0263`/`0264`. |
| 11 | **`SM.006` fail-closed defect** | Verified by me from the catalog, not taken on report: `pronargs=5, pronargdefaults=0` against a dispatcher hard-coded to `%I($1,$2,$3,$4)`. Every other active evaluator is 4-arg. `SM.001`/`002`/`003` each have a dedicated 4-arg wrapper; SM.006 alone was wired straight to the generic. | **APPLIED** 2026-09-12 03:38 UTC, version 20260912033843. Re-confirmed from the live catalog first: 1 bad-arity rule → 0, 1 dangling 4-arg signature → 0, SM.006 now points at `ottoq_eval_sm_006_bess_transition`. A5 asserts the routing is unchanged, so the rule is still unreachable and no verdict can move — the mine is defused, #10 is untouched. |
| 12 | **137 routines have no in-database caller** | Static reachability, corrected for dispatch tables. ~27 are API surface and ~15 ML scaffold; the rest need triage. Named subsets: 6 assertion/check functions never run, 3 janitors never scheduled, 4 A/B functions. | `0167` measures; triage not started |
| 13 | **Multi-tenancy is empty** | `ottoq_rule_parameters`: 0 rows. `ottoq_rule_overrides`: 0 rows. All four OEM SLA rows carry identical values on every enforceable field. **No active rule produces a different verdict for a different operator.** | not started |
| 14 | **`ottoq_ab_runs` is an empty instrument** | 68–77 rows, one policy, one seed, no writer. And the baselines evaluate **no rules at all**, so greedy would "win" on throughput by checking nothing. Blocked behind #4: the quantity has not been defined. | blocked on #4 |

| 4b | **The entire Python intelligence layer has zero production callers** | Not a restatement of #4 — it is the scope. `proposer/orchestrate.py`, `policies/regime.py`, `intent/solve.py`, `intent/learn.py`, `solvers/cpsat/model.py` are all tested (886 passed / 5 skipped at last full run) and all reachable only from tests. `tests/test_separation.py` enforces kernel/pack separation on them, so the boundary discipline is real — what is missing is a door into the engine. **This is the sixth and largest instance of the list's governing pattern: correct machinery with no caller.** | not started — same work as #4 |
| 4c | **Two world sections are invisible to every stream atom** | Found while narrowing `0169`. `h_bkg` hashes `ottoq_stall_bookings` (the calendar) and never the `stalls` table's own `reserved_by` / `reserved_at` / `reservation_expires_at`; `h_nrg` hashes `ottoq_energy_commands` (what was *commanded*) and never `ottoq_bess_units` state, whose `lifetime_kwh_charged` / `_discharged` / `current_cycle_count` are **cumulative across runs**. So identical commands do not entail identical battery state, and an identical calendar does not entail identical stall rows. These are the only two of five world sections with that property, which is why they are the prime suspects for the 48-tick divergence. | **instrument shipped** (`0254`, `wsec` MEASURED); mechanism not yet named |

| 4d | **The deadline readiness is measured against is a constant (`0172`)** | All 56 `immediate_dispatch` needs in run `1d1b43de` have `dispatch_due_at` = arrival + **exactly 45 minutes**, identical, never consulting the service bundle. In the same run a DCFC alone averages **73 booked minutes** (max 212) and L2 averages 84. So tardiness against this deadline largely measures "a DCFC takes longer than 45 minutes" — physics — and minimising it would reward **skipping the charge**, the one thing the L1 shield exists to prevent. I nearly shipped "54 of 57 deadlines missed, 95%" off this. **0146 from the other side: an objective term is only as meaningful as the constraint it is measured against.** | **MEASURED AND NARROWED (`0179`); no longer blocks #4 step 1.** The denominator needed nothing built — the atoms already carry `est_min` + a lane (`concurrency`) + `predecessors`, i.e. CLAUDE.md 2.3's flow shop in data, so a lower bound on time-to-ready is `max over lanes(sum est_min) + the ["*"] tail`. Pinned to run `5d00244c`: **116 visits = 51 scorable + 2 provably unachievable + 63 with no deadline at all**. TWO CORRECTIONS to 0172, both toward less drama: (a) the deadline is constant **per urgency class**, not per table — every `immediate_dispatch` window is exactly 45 min, but `overnight_hold` takes five distinct values from 360 to 540 min in one run; (b) only **2 of 53 (3.8%)** are arithmetically impossible, not the 95% the flat reading produced — and they are exactly the two archetypes that put a CHARGE inside a 45-minute window (`D_charge_and_go` 78 min of critical path, `A_charge_clean_go` 89 min). The charge-free pass-through archetype needs 7–40 min against the same 45 and is comfortable. So the defect is **a deadline bug in two archetypes**, not a broken metric. | **licensed now:** tardiness over the 51, always published beside the 2 infeasible (with archetypes) and the 63 with no deadline. **Not licensed:** tardiness from an atom's actual duration — 58.3% of done atoms have no start/end and charge has none at all (4h). Real fix remains deriving `dispatch_due_at` from the bundle, now sized: two archetypes. |
| 4e | **Two clocks in one row, and they silently return nothing (`0172`)** | `ottoq_visit_needs.created_at` is **wall** clock; `arrived_at` and `dispatch_due_at` are **sim** clock — eight days apart in a cert run. `ottoq_vehicle_dispatches` is the same (`created_at` wall, `dispatched_at` sim). A metric joining across the two domains returns 0 rows with no error: my first tardiness proxy reported 0 scorable of 91 and looked entirely plausible. | **discipline, not a code change (yet).** Use `arrived_at`, never `created_at`, for anything measured in sim time. Worth a naming or comment pass on both tables so the next reader cannot make the same join. |
| 4f | **DCFC durations sit outside the declared catalog, and perimeter_hold is the largest stall consumer** | Same pinned run. `charge_dcfc` avg **73 min**, max **212** — CLAUDE.md 2.4 declares DCFC as 20–45 min, so either the catalog figure or the twin's duration model is wrong, and both are load-bearing (the catalog is what packs extend; the duration model is what every schedule is built on). Separately `perimeter_hold` consumes **45,025 booked minutes** across 118 bookings averaging 6.4 h — more than `charge_l2` (36,887) or `charge_dcfc` (16,117). Whether that is intended is not established. | not started — two separate questions, both measured, neither diagnosed |
| 4g | **0171's second floor is UNBLOCKED: satisfaction is recorded one level down (`0177`)** | `0171` called `service_completion` BLOCKED because every one of 107,055 `ottoq_visit_needs` rows reads `superseded` and `complete` never appears. The measurement was right; **the conclusion was wrong.** The work record is not the row status, it is `atoms[].status`. Pinned to run `5d00244c` (busy_day/424242/12t, 14:29 UTC): 549 atoms, **247 done**, 295 never started, 4 in_progress, 2 cancelled, 1 open — inside a run whose every row says `superseded`. And it clears the bar a KPI has to clear before it ships, on measurement not argument: across four round-38 pairs **both arms agree exactly** on atoms/must_do/done (535/381/248, 549/379/239, 548/375/243, 549/386/247) while the value **varies** with seed and scenario (must_do completion 57.7 / 54.9 / 56.8 / 56.7%) — reproducible AND sensitive, which is exactly what `0172` caught the readiness deadline failing to be. So 0171's sentence "the need table records DEMAND and never records SATISFACTION" is retired: true of the column, false of the table. | **0257 DRAFTED, not applied.** Ships as a COUNT (`done / must_do` per run) with the limits travelling inside the same object: `ottoq_kpi_service_completion(run)` returns the shape census, `pct_of_done_with_a_duration` (41.7% today), a `duration_source` string naming which shapes may not be cited, and `undeclared_services` — which is **not empty**, so the instrument cannot report a clean vocabulary it has not earned (the G25/G28 rule). Shape copied from the first floor, `ottoq_kpi_dispatch_readiness`, which already reports `due_beyond_horizon` and an `end_soc_source` caveat. Plus `ottoq_assert_service_vocabulary()`, both directions, shaped on `0213`'s touch pin and **raising** rather than answering when the catalog or the observation set is empty. The vocabulary is pinned to `service_cadence_policy`, not `service_definitions` (`0178`). `forces_recert=FALSE` and **A6 measures that** by pinning `ottoq_world_fingerprint` and `ottoq_determinism_pair` by md5. A2 pins the hand-measured figures; A3 pins the arm-identity that makes the metric shippable at all. Every query in it was run read-only first. |
| 4h | **Three completion vocabularies, and the one that matters carries no duration (`0177`)** | Of 247 done atoms in run `5d00244c`: **103 EXECUTED** (`started_at` + `ends_at` + `done_at`), **80 CREDITED** (`done_at` only — no start, no end), **64 SATISFIED** (`closed_at` + `closed_by='ottoq_satisfied'`, **no `done_at` at all**). All 64 of the third shape are `charge`. So a completion COUNT works everywhere, a DURATION works for **41.7%** of completed work, and for **charge it is 0%** — the one operation whose duration dominates every schedule in the system records no start, no end, only the instant a satisfaction check noticed it was no longer needed. **This withdraws 4f's framing.** The atom's own estimate for charge in that run is `est_min` 35.8, inside CLAUDE.md 2.4's 20-45 band; the 73 minutes is how long a STALL was BOOKED. Two different quantities, and the number that would reconcile them is precisely the one shape 3 does not record. | **not started, and PRICED (`0180`): it is a one-round change, not a small one.** `atoms` sits inside `endst` — one of the fourteen ENFORCED verdict atoms — because `ottoq_boot_state_fingerprint` hashes `to_jsonb(row)` minus only four keys (`visit_id`, `sim_run_id`, `created_at`, `updated_at`, `meta`), and `atoms` is not one of them. Demonstrated, not read off a column list: removing `atoms` from that projection changes the md5 on both of the run's widest rows. So stamping start/end on charge atoms **forces a recert**, must land at the start of a window with a full round behind it (0255's discipline), and should be **batched with other recert-forcing changes** since the cost is per-window not per-migration. Fix itself is unchanged: `ottoq.ottoq_close_satisfied_charge_needs` must stamp a start and an end like the atom-execution path. Until then **no tardiness or duration figure may cite charge**, and 4f's "73 vs 45" must not be quoted. **The general rule 0180 makes explicit:** any change to a column or jsonb key that projection does not exclude is recert-forcing, however cosmetic. *Upside of the same fact:* the second floor's inputs are byte-identical across arms **by enforcement**, not by observation. |
| 4i | **The visit ledger records that a visit CLOSED, never that it COMPLETED (`0181`)** | `ottoq_visit_needs` has two terminal values for a finished visit — `complete` and `carried_over` — and **110,601 rows carry neither. 100% read `superseded`.** The transition is not missing: the last statement of `twin.ottoq_sim_advance_visit_atoms`, called **every tick** by `ottoq_sim_advance_tick_world`, sets `CASE WHEN <deferrable work undone> THEN 'carried_over' ELSE 'complete' END` for any open need whose vehicle has reached `deployed`/`en_route_to_deployment`. Correct semantics: a visit completes when the asset goes back out. It is **pre-empted inside one function** — `twin.ottoq_sim_dispatch_vehicle` sets `current_state='deployed'` at line 80 and calls `ottoq_release_visit_artifacts(…,'redeployed')` at line 90, which supersedes `open/in_progress/carried_over`, with no tick boundary between. The window the terminal UPDATE needs is not small, it is empty. **So the row cannot distinguish a visit that finished from one that was abandoned** — which is why `0177`/`0257` had to read `atoms[].status`, and why CLAUDE.md 2.6's "every completed operation terminates in an SDR" has a seam here: an SDR emitter that asked the row would get `superseded` every time. *Not claimed:* dead code. 12 of 13 routines that write a deployed state never release, so a fifo/manual tick could reach it; most write it at run start before needs exist, or are dormant harnesses. | not started. **Fix is small and ordered:** the release already receives a reason, and `'redeployed'` is exactly the terminal UPDATE's condition — so release should apply the same CASE (complete/carried_over on redeploy, `superseded` only for genuine abandonment), which also makes the tick-path UPDATE redundant under otto_q: one writer, one transition. **Cost (`0180`): `status` is inside `endst`, so this is `forces_recert=TRUE` and batches with 4h rather than going in front of it.** Also the method note: a read-only workflow called the `carried_over` writer a read predicate — a literal inside a `CASE` on the right of `SET` is a write, and no prosrc regexp tells them apart. Verdict verified from the bodies, not taken on report. |

## P3 — hygiene with a real cost

| # | item | evidence | status |
|---|---|---|---|
| 15 | Finish G23 | purge built fail-closed (`0250`); **#2 is now applied, so the blocker is cleared**. Remaining: one observed full pass, then `REINDEX` on the calendar's three GiST EXCLUDE constraints (deleting rows does not shrink a GiST index — `0164` Q4), then cron. Still deliberately unscheduled. | in progress — unblocked |
| 16 | `no_overlap_v2` is fully redundant given v3 | strict superset state list, identical predicate, scan counters 0.25% apart. 170 MB + a share of every insert. | not started |
| 17 | 28 of 35 `db/fn_current` captures are stale | re-measured 2026-09-09; `ottoq_decide_tick`'s capture predates `0132` and lacks the site power gate | labelled honestly; bodies not refreshed |
| 18 | G26: production and the proof harness share one database | root cause behind G43 | not started |
| 19 | G12: CI does not run the SQL | migrations and checks never execute against a database in CI | not started |
| 20 | G14: calibration priors sit outside the reproducibility key | the weekly ingest can refit them mid-round | not started |
| 21 | G8, G9, G10, G13 | command lifecycle; forward power schedule; SDR terminus; Benchmark depot janitor | not started |

---

## Research to hand Hermes

Chase offered to route research. These are the questions where an external answer
changes the build rather than decorating it:

1. **Objective functions in depot/fleet turnaround scheduling (for #4).** What
   objective structures do published flexible-flow-shop and EV-depot schedulers
   actually optimise, and how do they handle the fact that no operator publishes
   a dollar value for a late minute? `intent_v1` chose lexicographic ordering for
   that reason (R-10) — the question is whether that survives contact with a
   solver that needs a scalar, or whether the standard move is a hierarchy of
   ε-constraints. Needs sources with dates and URLs.
2. **DCFC cooldown / thermal recovery as a scheduling constraint (for #5).**
   Real charger-side minimum-gap figures by cabinet class, sourced. Our 18-minute
   figure lives only in the CP-SAT prototype and I do not know where it came from.
3. **Demand-charge-aware load shifting (for #6).** How schedulers place *vehicle*
   load (not just battery dispatch) against a 15-minute demand window.

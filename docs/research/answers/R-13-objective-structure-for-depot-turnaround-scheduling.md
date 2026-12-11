# R-13 — Objective structure for depot-turnaround scheduling (answer)

- **Request:** R-13 (filed 2026-09-09, narrowed 2026-09-12)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

Answered to the narrowed priorities (ordering > cost of unavailability > demand-charge
representation > DCFC cooldown). Every claim carries its date and URL. **NOT FOUND** is used
where nothing published exists; per the narrowing, nothing here is invented.

## 1. The ordering: readiness is ranked above energy cost in published depot practice, and demand charge is handled as a bounded second stage, not a co-equal weight

The clearest published precedent for the ordering you need is the MHD electric-truck depot
literature:

- **Depot Charging Schedule Optimization for Medium- and Heavy-Duty Battery-Electric Trucks**
  (MDPI *World Electric Vehicle Journal* 15(8):379, 2024; https://www.mdpi.com/2032-6653/15/8/379,
  read 2026-12-08) solves in two lexicographic stages. **LP1 minimizes energy variable cost
  (TOU) alone**; **LP2 then minimizes fleetwide peak demand subject to a cost bound** —
  constraint (8) sets "the new TOU cost to be no greater than the minimized TOU cost found by
  LP1 plus the daily demand charge under the fleet flat charging rate," and constraint (9)
  walks an ascending list of feasible hourly demand levels. Readiness is enforced as **hard
  constraints (4)–(6): each vehicle must receive its full predicted daily energy within its
  dwell windows** — i.e. readiness is a *floor*, not a coefficient, exactly as `intent_v1`
  models it. The paper's own evidence for the energy-vs-peak ordering in practice: Frito-Lay
  Federal Way cut peak demand 23% (138 kW → 106 kW) with a "tuning parameter" and saved
  6–12% on energy bills; Stockton USD's electric buses flattened to 689 kW and saved
  >$11,000/month (both cited in the paper from NREL/TP-5400-66382 and project reports).
- **Optimal Electric Bus Depot Charging: Cost Savings, Grid Limits, and Robustness
  Trade-Offs** (arXiv:2607.29304, 2026; https://arxiv.org/html/2607.29304v1, read 2026-12-08)
  minimizes charging cost **including demand charge** against a shared grid connection limit,
  with each bus required to "recover its trip energy before departure" — again readiness as a
  hard constraint, cost as the objective, and the grid limit as a hard cap. Their headline:
  optimization beats charge-on-arrival by ~17% cost at Einsiedeln with 40%+ peak-shaving
  headroom under loose limits.

**Answer to the ordering question:** no published source ranks *asset readiness* against
*demand-charge exposure* and *labour/bay occupancy* in one stated hierarchy — that trio is
not published by any operator or vendor. What IS published, consistently, is: **(i) service
feasibility (energy-before-departure / trip coverage) as hard constraints ranked above
everything; (ii) energy cost as the primary objective; (iii) peak demand minimized in a
second stage under a cost bound** (the MDPI two-LP structure is effectively
lexicographic-with-ε, so your built structure matches published practice). Bay/labour
occupancy appears in none of the depot-charging literature as an objective term — that part of
your ranking has no published ordering to lean on and should be defended as commander's
intent, not as a citation.

## 2. Cost of unavailability (the number that would make readiness rankable in dollars)

Widened per the request beyond robotaxi (R-10's NOT FOUND stands):

- **$79.33 per vehicle-hour** total downtime cost for a commercial fleet, decomposed as
  $31.25/hour driver cost + $48.08/hour lost profit — Fleet Maintenance / Avpoint "The true
  cost of vehicle downtime" (trade-press; https://www.fleetmaintenance.com/shop-operations/shop-management/article/12062632/the-true-cost-of-vehicle-downtime,
  read 2026-12-08).
- **$448–$760+ per day** unplanned downtime for a Class 8 truck, "often past $1,000/day for
  specialized heavy units"; $400–$800/day trades-van figure — Wensel Repair fleet downtime
  calculator (trade-press; https://wenselrepair.com/fleet-downtime-cost/, read 2026-12-08);
  the same $448–$760/day band is quoted by Michelin B2B ("for every hour of unplanned
  downtime, commercial fleets lose an average of $760 in revenue" — note Michelin conflates
  hour and day in its headline; the $760 figure reads as a day figure,
  https://business.michelinman.com/blog/articles/downtime-the-silent-killer-of-commercial-fleet-profitability,
  read 2026-12-08).
- **Robotaxi/AV per-hour unavailability: NOT FOUND.** No operator publishes a dollar value for
  a robotaxi being late to ready or unavailable per hour, consistent with R-10. The Class 8
  and van figures above are the closest transferable numbers; all three sources are
  trade-press or vendor marketing, **not** primary — label them as such if used as priors.

## 3. Demand-charge representation

- Published schedulers do **not** optimize the 15-minute rolling peak directly. The MDPI LP
  model (above) works on **hourly dwell-hour granularity** and minimizes the maximum *hourly*
  energy demand via the LP2 iteration; the demand charge γ enters as a monthly $/kW rate in
  the cost bound. The peak is thus an **epigraph-style max term** (max over intervals), never
  a linear sum — it is handled by an auxiliary variable plus iteration, or as a hard grid
  limit (arXiv:2607.29304, "a shared grid connection" and "tight limits reduce peak shaving
  potential").
- The commitment horizon: demand charge is a monthly billing construct, but every scheduler
  found commits day-ahead (MDPI: single-day instance; 2607.29304: per-planning-day rolling).
- **No source found** that represents the 15-minute (rather than hourly) interval in the
  optimization. If the twin's utility rate uses a 15-minute demand window (as most US
  non-residential tariffs do), the published-practice answer is: hourly peak proxy + monthly
  rate, with the 15-minute exposure absorbed by the margin between hourly average and
  sub-hourly peaks.

## 4. DCFC cooldown minimum gap (BUILD_QUEUE #5)

- **No published EV-charging scheduler models a sequence-dependent minimum cooldown gap
  between sessions on the same cabinet.** NOT FOUND across the depot-charging literature
  above; the constraint does not exist in any formulation found this cycle. Your 18-minute
  figure has no traceable published source — treat it as an assumption, not a calibration.
- What IS published is **thermal derating, not cooldown**: field experiments in Qatar
  (ScienceDirect, *Energy Reports*/"Impact of extreme climatic conditions on fast EV charger
  performance", 2026; https://www.sciencedirect.com/science/article/pii/S2590174526004435,
  read 2026-12-08) measured a charger control algorithm initiating "continuous thermal
  derating from an early peak near 45 kW down to values below 20 kW as the session
  progressed" with "approximately 8–9 kW of available output per 10 °C reduction in ambient
  temperature" — i.e. the hardware self-derates power rather than demanding idle gaps.
- Cabinet-class figures: liquid-cooled-cable cabinets "hold 500 A continuously" (BTC Power
  trade article, 2026; https://btcpower.com/blog/dc-fast-charging-for-commercial-sites-what-buyers-need-to-know-before-they-spec-a-charger/,
  read 2026-12-08), which structurally reduces any cooldown need below the air-cooled case.
  No maker publishes a minimum-gap-by-cabinet-class table. **Recommendation:** keep the
  cooldown as a declarative sequence-dependent setup-time constraint in the pack, with the
  parameter marked `ASSUMPTION`, bounded below by 0 and informed by derating curves rather
  than by a fictive 18 minutes.

## Sanity check on the built structure (requested, one paragraph)

Lexicographic-with-ε is established practice for exactly this problem shape: the MDPI
two-LP scheme is a published lexicographic (cost → peak-under-bound) procedure with
readiness as hard constraints, and the bus-depot robust paper puts demand charge in the
objective with a hard grid cap and hard per-vehicle energy floors. Your
`min_tardy`/`min_peak`/`min_flow` pass sequence with ε-constraints and a
`rejection_saving_ceiling` is consistent with the field; nothing found suggests elicited
scalar weights are the norm.

## OPEN QUESTIONS

1. A published ordering that includes bay/labour occupancy does not exist; if the kernel
   needs one, it must be justified from pilot telemetry (L1), not the literature.
2. If a 15-minute-accurate demand-charge objective is ever needed, no published formulation
   does it; the build track would be first.

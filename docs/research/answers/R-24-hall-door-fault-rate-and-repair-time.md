# R-24 — Charging-hall stall doors: stick rate and repair time (answer)

- **Request:** R-24 (filed 2026-12-04)
- **Answer date:** 2026-12-08
- **Status:** final

## The rate

1. **Maker-published failure rates for high-speed roll-up doors: NOT FOUND.** As the request
   found for EFAFSS (1,000,000 cycles/year, 12-year life — design life, not a failure rate),
   no maker of high-speed doors publishes MTBF or failures-per-duration for the
   stuck-shut/cannot-open-from-controls failure mode. The one peer-reviewed measured figure
   found this cycle:

   - **Frontiers in Mechanical Engineering (2026): before-and-after case study of industrial
     rolling doors, Lima, Peru** (structured preventive-maintenance program, July–December
     2024 measurement; https://www.frontiersin.org/journals/mechanical-engineering/articles/10.3389/fmech.2026.1991577/full,
     read 2026-12-08): **MTBF 359.61 h at baseline → 2,338.45 h after the PM program**
     (mean paired difference +1,978.84 h, p = 0.002). In failures per 1,000 door-hours:
     **2.79 (baseline, poor maintenance) → 0.43 (post-PM)**. The paper counts operational
     failures (door unavailable) in a high-cycle industrial setting — a rolling-door fleet
     without a structured PM program, so it is an upper-bound regime for a maintained
     high-cycle depot, not a maker figure for self-repairing high-speed doors specifically.

   **Reading for 0859:** the assumed 0.05 per 1,000 door-hours is ~8× below the best-measured
   post-PM figure (0.43) and ~56× below the unmaintained baseline (2.79). The assumption is
   optimistic relative to the only measured study; if the twin's doors are
   well-maintained self-repairing curtains (which re-seat after minor impact per the Rytec
   Turbo-Seal document already cited), a maintained-door rate somewhere between 0.05 and
   0.43 per 1,000 door-hours is the defensible band — label the choice.

2. Reliability figures beyond rated cycles: NOT FOUND (EFAFSS design life and Rytec's
   self-repairing re-entry behavior are the only maker statements located).
3. Cold/wind/ice effect on the rate: **NOT FOUND** — no published quantification of
   failure-rate change with weather for this door class.

## The repair

4. **Repair time: NOT FOUND published.** No maker or study publishes an MTTR split for
   typical (reset safety device / re-feed curtain / manual release) vs slow (drive, motor or
   controller swap requiring a service visit). The 30-minute assumption stays labeled. (For
   scale, the Lima study's PM program reduced downtime; the paper reports availability
   metrics but no per-failure MTTR for the stuck-shut mode.)
5. **Manual release:** high-speed roll-up doors generally ship with a manual
   crank/auxiliary-release provision, but **no maker publishes a time-to-open figure for
   manual operation** (Rytec's published statement covers only the self-repairing curtain
   re-entering its guides after a minor impact;
   https://www.rytecdoors.com/sites/default/files/documents/Turbo-Seal%20SR%20LIT100719.pdf,
   read 2026-12-08). NOT FOUND as a number.

## The charger while the door is stuck (OCPP 2.0.1) — verified, with a correction

6. **Yes, 0859's assumption is correct, and the requirement numbers cited in the libocpp PR
   are off by two rows.** From the OCPP 2.0.1 Part 2 Specification (official text, FHWA
   docket copy, https://downloads.regulations.gov/FHWA-2022-0008-0404/attachment_6.pdf,
   read 2026-12-08):

   - **G03.FR.05** (Change Availability EVSE/Connector): "When a transaction is in progress.
     The Charging Station SHALL respond with availability status **Scheduled** to indicate
     that it is scheduled to occur after the transaction has finished."
   - **G04.FR.06** (Change Availability Charging Station): identical wording for whole-station
     requests.
   - The requirement the libocpp PR cited as the transaction rule, **G03.FR.03**, is actually
     the "already in the requested state → respond Accepted" rule; **G04.FR.04** likewise.
     The behavior is the same (status becomes effective only at transaction end), but the
     correct citations for the ongoing-transaction behavior are **G03.FR.05 / G04.FR.06**,
     with G03.FR.04/G04.FR.05 requiring the follow-up StatusNotification once the change
     takes effect, and G03.FR.08/G04.FR.09 requiring persistence across reboot/power loss.

   So 0859's model — leave the post's charger state unchanged while a car is inside, set
   Unavailable only when the post is empty — matches the standard. Worth adding:
   G03.FR.08/G04.FR.09 mean an Inoperative set explicitly via ChangeAvailabilityRequest
   **survives power loss**, so a stuck-door Unavailable flag will persist through a charger
   or site reboot.

## OPEN QUESTIONS

1. A stuck-door rate for the twin's actual door vendor would come from the site's own
   maintenance logs (L1 telemetry), not from any public source — nothing exists to cite.

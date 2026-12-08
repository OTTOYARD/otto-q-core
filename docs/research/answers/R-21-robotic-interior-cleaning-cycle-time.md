# R-21 — Robot-arm interior clean cycle time (answer)

- **Request:** R-21 (filed 2026-10-17; partial answers table added by build track 2026-10-19)
- **Answer date:** 2026-12-08
- **Status:** final — request stays OPEN on its core question (no measured robot-arm interior
  cycle time for a passenger car has been published), but the comparison figures (Q3) are now
  sourced.

## 1. Robot-arm interior cycle time per vehicle

**NOT FOUND** (re-searched 2026-12-08). The three known data points remain the only ones:
Teslarati's unattributed "under two minutes" for Tesla's Austin cleaning robot (2026-07-13);
Aseon Labs' CEO interview figure — "a complete servicing cycle takes approximately 30
minutes" (plug in, trash removal, wipe, vacuum, exterior scan) and "a car might need just
ten minutes" for a quick top-up/scan/tidy, with **no time for the interior clean alone**
(Robotics & Automation News, 2026-10-02); and GM Cruise's US 12,686,365 B2, which describes
the mechanics but gives no cycle time. No new deployed/piloted system with a published
interior cycle time surfaced this cycle.

## 2. Door handling

Unchanged from the partial table: the Cruise patent's two paths (robot presses door button,
or dispatch commands the vehicle to open doors); Zoox's auto-opening doors; Waymo's gig
workers for door-closing (Fortune, 2026-02-25). Nothing new found.

## 3. Human rental-fleet / robotaxi interior turn (vacuum + wipe-down) — NEW, sourced

- **15 minutes** for the interior step (vacuum, wipe touch points, screens, glass inside)
  of a standard rental turnaround, in a published step-timed checklist: CarCEO, "Rental Car
  Turnaround Time: A Timed Cleaning and Ready-to-Rent Checklist" (trade-press,
  https://carceo.pro/blog/rental-car-turnaround-cleaning-checklist, read 2026-12-08). The
  same checklist puts check-in at 8 min, exterior wash at 10 min, dry at 4 min.
- Corroborating, lower-quality: Enterprise branch staff report typical cleans in
  **<15 minutes**, with >30 minutes treated as a fee-triggering mess (Reddit
  r/EnterpriseCarRental; forum, low confidence, read 2026-12-08).

**Use:** the twin's 10.0-minute robotic interior lane is consistent with a trained human
interior turn of ~15 minutes (robot should beat the human vacuum+wipe); Aseon's 30-minute
full servicing cycle brackets it from above.

## 4. Share of robot cycles needing human completion

**NOT FOUND** (nothing published quantifies a per-vehicle human-intervention share for any
robot interior cleaner).

## Recommendation

Keep the 0746 assumption (10.0 min robot + 1.5 min attendant) and the 0758 assumption
(2.5 min/side + 0.8 min motion), both labelled `ASSUMPTION — pending measured figure`. The
honest bracket is now: "under 2 minutes" (outlet framing, no attribution) < twin's
assumption < ~15 minutes (sourced human turn) < 30 minutes (Aseon whole-vehicle cycle).

## OPEN QUESTIONS

1. A first-party Tesla or Aseon cycle-time statement (press, spec sheet, or permit filing)
   would close this; none exists as of 2026-12-08.

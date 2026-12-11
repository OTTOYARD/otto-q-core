# R-19 — Is there a required dwell between BESS charging and discharging? (answer)

- **Request:** R-19 (filed 2026-09-20)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

## 1. Does IEEE 1547-2018 / 1547.1-2020 impose a minimum dwell in a non-exporting state
between active-power absorption and injection?

**No such clause exists in IEEE 1547-2018.** Verification: the full standard text was read
this cycle (hosted copy of IEEE Std 1547-2018, approved 2018-02-15,
https://aulasvirtuales.udistrital.edu.co/pluginfile.php/722266/mod_folder/content/0/1547-2018.pdf,
read 2026-12-08 — a byte copy of the IEEE publication, used for clause verification because
the IEEE store copy is paywalled). The clauses governing state changes are:

- **Clause 6 (reactive power/voltage capabilities) and Clause 4.10 + 6.6 (enter service /
  return to service):** enter-service after an abnormal-condition trip uses a
  **randomized delay, default 300 s** — a ceiling-style coordination delay for *re-energizing
  after a trip*, not a dwell required between charge and discharge. (NERC Reliability
  Guideline on IEEE 1547-2018 notes the five-minute enter-service default,
  https://www.nerc.com/globalassets/our-work/guidelines/reliability/guideline-ieee_1547-2018_bps_perspectives---clean.pdf,
  read 2026-12-08.)
- **Response-time requirements** (open-loop response, ramp rates, the "shall transition in no
  greater than 30 s" ceiling cited by NREL/IREC/Sandia in the request) are **maxima on
  transition duration**, not minima.

No clause anywhere in the standard imposes a minimum time in a non-exporting state between
absorption and injection. IEEE 1547.1-2020 (conformance testing) tests against those same
performance ceilings; nothing in its scope introduces a dwell floor. **Conclusion: the
`db/checks/0295` decision is correct — the dwell half of SM.006 has no standards basis; keep
the transition-matrix half.**

## 2. Vendor-documented dwell (Tesla Megapack, Sungrow, SMA, Power Electronics)

**NOT FOUND.** No major grid-tied BESS inverter vendor documents a required dwell or a minimum
charge↔discharge reversal interval in public product documentation, as of 2026-12-08. (Tesla
Megapack product documentation publishes energy, power, and efficiency figures; no dwell or
reversal-interval parameter appears in any public Tesla, Sungrow, SMA, or Power Electronics
document found.)

## 3. Battery-health basis

**No quantified per-chemistry dwell basis was found (LFP or NMC).** Published battery-aging
work quantifies degradation as a function of C-rate, SoC window, temperature and throughput —
not as a required rest interval between current reversals. The qualitative direction (avoid
high-rate reversals at temperature extremes) exists in the aging literature but is not
expressible as "N seconds of dwell" from any source found. If a rule is ever wanted, it
would have to be parameterized from fleet-specific cell data, not cited.

## 4. Sampling interval needed to observe a transition

The 30-s transition ceiling (from the secondary summaries already in the request) means a
compliant full-power reversal can complete inside one 30-s tick. Vendors do not publish
typical charge↔discharge reversal times; inverter control loops operate on sub-second to
seconds timescales (e.g. grid-support response requirements are sub-second), so the physical
reversal is far below the twin's sampling ability. **Conclusion: the twin's 30-second tick
can never adjudicate dwell; the rule belongs at the command layer (transition-matrix
validation at dispatch time), exactly where 0295 puts it.** The 14.4% direct-charge↔-
discharge transitions remain fully consistent with IEEE 1547 compliance, as the request
anticipated.

## OPEN QUESTIONS

1. The clause verification used a hosted byte-copy of the standard; if the build track wants
   a purchase-grade citation, buy IEEE 1547-2018 from IEEE SA and cite clause numbers
   directly. Nothing in the copy read suggests any minimum-dwell language.

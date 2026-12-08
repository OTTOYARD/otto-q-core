# R-22 — Transformer nameplate thermal constants, standard ratings, charger efficiency (answer)

- **Request:** R-22 (filed 2026-11-11)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

## 1. Nameplate constants for a 2,500 kVA / 13.8 kV → 480Y/277 V liquid-filled 65 °C-rise pad-mount

Best public maker sheet found (Larson Electronics submittal spec, 2.5 MVA, 65 °C rise, ONAN,
complying ANSI/IEEE C57.12.00 / C57.12.28 / C57.12.34 / C57.12.70;
https://larsonelectronics.com/images/product/Specsheet/285522.PDF and
https://larsonelectronics.com/images/product/SubmittalSpecSheet/316313.PDF, read 2026-12-08):

| Quantity | Published value | 0810 assumption |
|---|---|---|
| No-load loss | ±2,700 W | — |
| Load loss at 100% (85 °C ref) | ±15,500 W | — |
| Total loss at 100% | ±18,200 W | 1.0% of rating = 25 kW, split 1:5 NLL:LL |
| Impedance | 5.0–7.5% typical | — |

So 0810's 1.0%-of-rating total-loss assumption is close to this maker's 0.73%, but its 1:5
NLL:LL split is **wrong for this unit — the actual ratio is ~1:5.7–6.7** (2.7 kW : 15.5–18.2
kW). A second maker ladder (2500 kVA: NLL 2,680 W, LL 27,786 W → ratio 1:10.4;
https://winley-electric.com/sale-42474458-2500kva-three-phase-pad-mounted-transformer-step-down-12470v-to-400v.html,
read 2026-12-08, non-US secondary) shows the ratio varies by maker — use the nameplate of
the actual unit, or the Larson values as the labeled prior.

**Rated rises:** the maker sheets publish "65 °C temperature rise" (average winding). The
C57.91 decomposition (65 °C avg winding = 55 °C top-oil + 10 °C winding-over-oil average,
with hot-spot rise over ambient = 80 °C at rated) matches 0810's 55/25 assumption closely
enough: 55 + 25 = 80 °C rated hot-spot rise over ambient, the standard value for 65 °C-rise
units (see item 3 sources).

**Time constants (top-oil, winding): NOT PUBLISHED by any maker found.** The loading guide
(Dong et al., IEEE TPWRD 2020, arXiv:1909.06996 — already in the request) says these "can be
provided by the transformer manufacturer"; no public datasheet lists them. 0810's 180/5
minutes stays an assumption.

## 2. Standard three-phase pad-mounted ratings, 480 V secondary

**Eaton functional specification PS202002EN** (three-phase pad-mounted, 45–10,000 kVA,
read 2026-12-08;
https://www.eaton.com/content/dam/eaton/products/medium-voltage-power-distribution-control-systems/cooper-power-series-transformers/functional-specification-for-three-phase-pad-mounted-distribution-transformers-45-10000-kva-ps202002en.pdf):
kVA ratings for secondaries ≤700 V are **45, 75, 112.5, 150, 225, 300, 500, 750, 1000, 1500,
2000, 2500, 3000, 3750** (range continues 5000–10,000 for >700 V secondaries). Note: **IEEE
C57.12.34's own scope is "2500 kVA and smaller"** (per its title in the Eaton spec), so the
3000/3750 kVA rungs are maker-standard, not C57.12.34-standard. **0810's assumed ladder is
exactly the Eaton ladder** — confirmed, not an assumption anymore. Nominal impedance per
C57.12.34 (Eaton Consulting Application Guide): 5.75% for 750–3750 kVA.

## 3. IEEE C57.91 limits

Clause-numbered text is paywalled; the current edition is **IEEE C57.91-2025**
(https://standards.ieee.org/ieee/C57.91/7163/, read 2026-12-08). From standards-based
secondary sources consistent with C57.91-1995/2011:

- **Normal insulation life: 180,000 hours (20.5 years)** — IEEE transformers subcommittee
  material (O. Roizman, "Loading Guide C57.91 New Clause 7 and Annex A",
  https://grouper.ieee.org/groups/transformers/subcommittees/insulation_life/c57.91/F21-PC57.91-OlegRoizman-Clause7,AnnexA.pdf,
  read 2026-12-08) — "minimum life expectancy", with the aging acceleration factor equal to
  1.0 at **110 °C** hot-spot (the basis of 0810's aging equation).
- **Loading limits (Table 8 of C57.91-1995, per the Amperis C57.91 loading calculator,
  https://amperis.com/en/resources/tools/transformer-loading-hot-spot-calculator/, read
  2026-12-08):** normal life loading **120 °C hot-spot / 105 °C top-oil**; planned
  loading beyond nameplate **130 °C**; long-time emergency **140 °C / 110 °C oil**;
  short-time emergency **180 °C**, with top oil ≤110 °C and load ≤200% in all cases.
  Aging acceleration: 1.0 at 110 °C, 2.71 at 120 °C, 6.98 at 130 °C, 17.2 at 140 °C.
- So 0810's "110 °C / aging factor 1.0" criterion is the **aging-rate** reference, while the
  loading **limits** for normal life are 120/105. Recommend the build track use the aging
  equation at 110 °C for equivalent-aging accounting and enforce 120/105 as normal-life
  limits, citing C57.91-2025 once purchased. Clause numbers themselves: verify against the
  2025 edition (the 1995 table numbering may have moved).

## 4. ABB Terra HP power cabinet (maker's own data sheets)

- **Terra HP UL Gen2 data sheet** (ABB library, R5;
  https://library.e.abb.com/public/49ff023197ba4be0a66ef56d733884ff/ABB_Terra-HP_UL_G2_Data-SheetR5.pdf,
  read 2026-12-08): 175 kW peak / **160 kW continuous per power cabinet; 350 kW peak / 320 kW
  continuous with two cabinets**; supports 150–920 VDC; **power factor ≥ 0.97; efficiency
  95% at full load** (the reseller sheet's ≥94% was conservative).
- **Terra HP Gen3 UL 350 kW user manual** (ABB 9AKK107992A6491 via search.abb.com library,
  read 2026-12-08): **efficiency ≥ 94% at ≥ 20% load**; power factor at full load 0.97; AC
  input (CE UM) shows input-current data by grid type.
- **Efficiency at 25/50/75/100% as a table: NOT PUBLISHED** — ABB publishes a floor (≥94% at
  ≥20%) and a full-load value, not a curve. 0810's flat-94% at every load is defensible
  against the published floor but conservative vs 95% at full load.
- **Standby draw with no car connected: NOT FOUND** in any ABB public document (Gen2/Gen3
  datasheets and manuals). It is small but nonzero; treat 0810's zero-standby as a labeled
  simplification.

## 5. NEC (NFPA 70) 2023, 625.42 — quoted

From NFPA-permitted reprints (Leviton Captain Code 2023,
https://leviton.com/content/dam/leviton/commercial-industrial/product_documents/take_one/2023-Captain-Code-NEC-Code-Changes%20(1).pdf;
quoted at https://ev-powershare.com/code-and-technical, both read 2026-12-08):

> **625.42 Rating.** "Service and feeder shall be sized in accordance with the product
> ratings, unless the overall rating of the installation can be limited through controls as
> permitted by 625.42(A) or (B)."
> **(A) Energy Management System.** "Where an EMS in accordance with 750.30 provides load
> management of EVSE, the maximum equipment load on a service and feeder shall be the
> maximum load permitted by the EMS."
> Related: **NEC 220.70**: "If an energy management system (EMS) is used to limit the current
> to a feeder or service in accordance with 750.30, a single value equal to the maximum
> ampere setpoint of the EMS shall be permitted to be used in load calculations for the
> feeder or service."

The 125% continuous-load rule sits in 625.42's parent sentence ("EV charging loads shall be
considered to be continuous loads") plus 210.20(A)/215.3, and **220.57** counts EVSE at
7,200 VA or nameplate, whichever is larger, in the standard calculation. The mechanism the
build wants after rule 13 — "the ceiling is what the EMS permits" — is 625.42(A) + 220.70,
quoted above. (2026 NEC renames the overload type to "power control system, listed to
UL 3141" — see hyreelectrical.com summary, trade-press, read 2026-12-08.)

## 6. NES Electric Service Guidelines v21 — largest load at 13.8 kV

The v21 PDF was pulled and read directly (effective 2026-03-09,
https://nespower.com/-/media/project/nes/common/pdfs/builders-and-developers/electric-service-guidelines-v21.pdf,
read 2026-12-08). What it publishes (p. 16, Table 1):

- **Three-phase standard service ratings, maximum allowable demand:** 208Y/120 V — 500 kVA
  overhead / 1,500 kVA underground; **480Y/277 V — 500 kVA overhead / 2,500 kVA
  underground**; 4160Y/2400 V — 1,500 kVA overhead / 5,000 kVA underground.
- **Primary voltage standard service rating** (NES Engineering approval required):
  13,800 V (3-wire), or 69,000 or 161,000 V (3-wire); 23,900 GrdY/13,800 V (4-wire).

**A hard "largest load at 13.8 kV before 23.9 kV / dedicated substation" threshold is NOT
PUBLISHED in v21.** 13.8 kV primary service is engineering-approval-only, case by case; the
only public capacity numbers are the Table 1 maximums above and the conductor-size loading
tables in the NES Underground Plate Book
(https://nespower.com/-/media/project/nes/common/pdfs/builders-and-developers/underground-plate-book-040126.pdf,
read 2026-12-08), which bound feeder loading by wire size at 13.8/23.9/4.16 kV, not a
service threshold. **NOT FOUND as a single figure — ask NES Engineering for the depot's
service study.**

## OPEN QUESTIONS

1. Time constants and standby draw require the actual transformer nameplate and the ABB
   site-specific documentation respectively; neither is publicly published.
2. C57.91 clause numbers should be verified against the 2025 edition text (purchase) before
   quoting clause numbers in any external document.

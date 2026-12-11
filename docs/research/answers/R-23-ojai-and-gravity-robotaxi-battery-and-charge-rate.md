# R-23 — Waymo Ojai and Lucid Gravity robotaxi: battery, charge rate, inlet (answer)

- **Request:** R-23 (filed 2026-11-14)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

## Waymo Ojai (Zeekr-built)

1. **Peak DC power: NOT FOUND (official).** No Waymo, Zeekr, or NHTSA document states the
   Ojai's DC charge rate. One trade blog claims 250–350 kW on 800 V chargers (AVFleetTech,
   2026-06, https://avfleettech.com/ojai-800v-av-depot-infrastructure/ — **unsourced blog,
   do not use as calibration**). The only observed depot hardware is a 160 kW dual-CCS1 unit
   photographed charging an Ojai (Reddit photo, forum-grade,
   https://reddit.com/r/waymo/comments/1slllx7/waymo_ojai_charging_peak, read 2026-12-08).
   The 0833 assumption (200 kW) is as good as anything public; the observed-evidence
   alternative is 160 kW (inference from the Autel unit, labeled).
2. **Battery: 93 kWh per NHTSA certification documents** (Wikipedia, "Waymo Ojai", citing
   the certification documents; read 2026-12-08:
   https://en.wikipedia.org/wiki/Waymo_Ojai — motor 268 hp/342 N·m; platform Zeekr SEA-M;
   production December 2024–present; US final assembly Mesa, AZ; in passenger service since
   May 2026, open to all riders in SF/LA/Phoenix per Electrek 2026-08-20:
   https://electrek.co/2026/08/20/waymo-zeekr-ojai-chinese-ev-robotaxi-all-riders/). The
   76 kWh LFP report is superseded — the 93 kWh figure is the one corroborated by the
   certification documents and every 2026 report. **Usable vs gross: NOT FOUND** (93 kWh is
   the only published figure; treat as gross). Gross/usable split must stay a labeled
   assumption.
3. **Charge inlet: NOT FOUND as an official spec.** The Waymo Ojai California Emergency
   Response Guide (Revision June 2026, a Waymo CDN document incorporating the Zeekr RT
   responder guide; https://storage.googleapis.com/gweb-mobius-waymo-cdn/waymo/uploads/827bca1b72cc72bef5819dd3a1c4a35cc5df1deb.pdf,
   read 2026-12-08) confirms a "Charge port" as a numbered HV component and lists the DC/DC
   converter as "400V/12V" (a 400 V-class auxiliary description), but publishes no connector
   type or geometry. **Field evidence says CCS1** in US depot operation (the Autel dual-CCS1
   unit above; also consumer-Zeekr US discussion expecting CCS1 rather than CCS2). Keep the
   0824 geometry assumptions (left rear quarter, 0.95 m height) labeled; connector-side
   evidence points CCS1, consistent with the assumption.
4. **Ojai charge curve: NOT FOUND.** No power-vs-SoC curve is published for the Ojai.

## Lucid Gravity (Lucid/Uber/Nuro robotaxi)

5. **Battery pack: NOT FOUND as an official robotaxi spec.** Lucid's public materials
   describe the production Gravity; the robotaxi program's pack is not separately specified.
   The Grand Touring's 123 kWh gross (evkx.net, per the 0833 assumption) remains the labeled
   proxy; InsideEVs on the driverless-testing milestone describes the vehicle as "up to
   450 miles of range... and 400-kilowatt" charging (InsideEVs, 2026:
   https://insideevs.com/news/816506/lucid-gravity-robotaxis-driverless-testing/, read
   2026-12-08) without stating the pack size of the robotaxi units.
6. **Peak DC power:** Lucid's own owner documentation states **"Lucid Gravity is capable of
   charging at up to 400 kW"** (Lucid Motors public charging guide, official:
   https://lucidmotors.com/knowledge/ownership/charging/public-charging, read 2026-12-08).
   The 400 kW-on-1000 V / up-to-225 kW-on-500 V split is GCN's reporting (trade-press,
   https://gcn.com/?p=22469, per the 0833 note); Lucid's public guide does not publish the
   500 V-charger figure. The 400 kW official figure makes the 0833 assumption (400 kW)
   **confirmed from the maker**.
7. **Ownership/operation:** the vehicles "will be owned and operated by Uber or its
   third-party fleet partners" (Uber press release, 2025-07-17,
   https://investor.uber.com/news-events/news/press-release-details/2025/Lucid-Nuro-and-Uber-Partner-on-Next-Generation-Autonomous-Robotaxi-Program/default.aspx,
   read 2026-12-08; Nuro's program page, updated 2026, states Uber "has licensed the Nuro
   Driver and will own and operate the vehicles along with its third-party fleet partners"
   and now says **35,000+ vehicles**, https://www.nuro.ai/nuro-lucid-uber-robotaxi, read
   2026-12-08). Nuro leads the safety case; Lucid integrates hardware on its assembly
   line; the program chose the **SF Bay Area** for its first launch (press release
   2025-11-25, same Nuro page). **No Nashville-specific deployment or fleet-partner name is
   published** — the twin's 'Uber Robotaxi Nashville' owner remains a placeholder; NOT FOUND
   for who would own/operate a Nashville fleet.

## OPEN QUESTIONS

1. Ojai peak power and connector need a Waymo statement or a good depot photo/log; the
   160 kW Autel observation is the best public evidence and it implies depot charging at
   or below 160 kW regardless of the vehicle's peak.
2. The Gravity robotaxi pack (which of Lucid's pack options the program carries) is not
   published anywhere found.

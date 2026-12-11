# R-20 — Fast-charge curves for the twin's robotaxis (answer)

- **Request:** R-20 (filed 2026-09-30)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

## 1. I-PACE fast-charge curve (power vs SoC, ≥100 kW charger)

The request is right that Fastned publishes this only as an image — no numeric table was
found on Fastned's pages (checked 2026-12-08). Best available, by source class:

- **EV Database** (secondary, modelled from Fastned-derived curves; applies to MY2018–2020
  and per EV Database the same curve for the 2020–23 update):
  https://ev-database.org/car/1097/Jaguar-I-Pace-EV400, read 2026-12-08 — max DC power
  **104 kW**, average power 10–80% **83 kW**, **10–80% in 45 min**, port CCS, left side front.
- **EVKX.net** (secondary, explicit charging-curve model, "last modified Aug 08, 2026",
  covering MY2019–MY2025; https://evkx.net/models/jaguar/i-pace/i-pace_ev400/chargingcurve/,
  read 2026-12-08): peak DC **100 kW**; **"optimum charging area 7%–46%"** (i.e. near-peak
  power only below ~46% SoC); average 10–80% **72.1 kW / 49 min 19 s**; battery 90 kWh, 388 V.
  Modelled SoC-points from the page: 10–80% at 72.1 kW avg, tapering such that the last
  80→100% leg runs at an average of **~14.8 kW**.
- **Field measurements** (Bjørn Nyland videos, corroborated by owner reports on
  https://i-paceforum.com/threads/the-100kw-deception.6185, read 2026-12-08; forum, low
  confidence): ~100 kW only briefly below ~8–10% SoC; ~80 kW through the 10–40% band;
  ~50 kW by 80% SoC. Fastned's own support article
  (https://support.fastned.nl/hc/en-gb/articles/360000788848-Charging-with-a-Jaguar-I-PACE,
  per the same forum quoting it) describes ~100 kW held to ~40% SoC, then taper.

**Where each car sits (per the request's question):** EV Database and EVKX cover the 2019–2020
cars and state the curve carries to later model years; none of these sources separates a
post-H280-software car. State which car the twin uses in the calibration provenance.

## 2. I-PACE 80% → 100% on DC

- **EVKX modelled:** 10–100% takes **2 h 49 min 30 s** at 27.0 kW average; subtracting the
  10–80% leg (49 min 19 s) gives **~120 minutes for 80→100%** at ~14.8 kW average
  (url above, read 2026-12-08).
- **Jaguar official:** "0–80% in around 40 minutes on a 100 kW charger"; no 80–100% figure
  published. (Electrek, 2018-03-01, quoting Jaguar's launch press release:
  https://electrek.co/2018/03/01/jaguar-i-pace-all-electric-production/, read 2026-12-08.)
- **Field:** the taper above 80% is severe (~50 kW at 80%, falling fast) — consistent with a
  2-hour 80→100% leg, not 49 minutes.

**Calibration consequence:** the twin's fitted 49-minute 80–100% leg is **not supported** —
every source found says the tail is roughly 2–2.5 hours. Rule 9 (charge to 100%) therefore
holds a fast charger far longer than the twin currently models; the charger-count
measurement will move when the curve is replaced.

## 3. Zoox robotaxi max DC power

**NOT FOUND.** As of 2026-12-08 Zoox publishes no charging power, connector, or charge-time
figures; no NHTSA/FMVSS exemption document surfaced states one (Zoox's Las Vegas paid rides
began August 2026 after a NHTSA temporary exemption — CNBC, 2026-07-30,
https://www.cnbc.com/2026/07/30/amazon-zoox-robotaxi-rides-las-vegas.html, read 2026-12-08 —
but the exemption reporting does not cover charging). The 100 kW assumption stays labelled.

## 4. Tesla Cybercab

- **Battery: 48 kWh** — EPA certification documents per Electrek, 2026-06-15
  (https://electrek.co/2026/06/15/tesla-cybercab-epa-specs-curb-weight-battery-motor-power,
  read 2026-12-08): lithium-ion single pack, 326 V, 146 Ah (~47.6 kWh), AC recharge energy
  53.365 kWh; curb weight 3,113 lb; 219 HP motor. Wikipedia (read 2026-12-08) gives 4680
  cells, 88S6P, ~293 mi range: https://en.wikipedia.org/wiki/Tesla_Cybercab.
- **Charging method:** the production Cybercab is **DC-only with a concealed NACS port**
  behind a rear-bumper access panel — **no onboard charger, so no AC charging** (confirmed
  by Tesla at the Austin launch event, September 2026, per Electrek 2026-11-17:
  https://electrek.co/2026/11/17/tesla-cybercab-home-charging-wireless-problem, read
  2026-12-08). The inductive pad shown in Tesla's 2024 video charged at **up to 25 kW**,
  with Tesla describing wireless efficiency as ">90%"; the wireless home/fleet pad is not
  yet purchasable (same Electrek article; InsideEVs on the 25 kW video:
  https://insideevs.com/news/737726/tesla-cybercab-robotaxi-charging-speed/). Austin-fleet
  Cybercabs are manually plugged into public Superchargers today (InsideEVs, 2026:
  https://insideevs.com/news/807667/tesla-supercharger-robotaxi-dedicated/, read 2026-12-08).

## 5. Waymo Ojai (Zeekr-built)

- **Battery: 93 kWh** per NHTSA certification documents (Wikipedia, "Waymo Ojai", citing
  NHTSA certification docs, read 2026-12-08:
  https://en.wikipedia.org/wiki/Waymo_Ojai); motor 268 hp / 342 N·m; platform Zeekr SEA-M,
  final assembly Mesa, Arizona. Gross vs usable: NOT FOUND (93 kWh is the only published
  figure; treat as gross). Architecture: **800 V** class (multiple reports, e.g. ArenaEV
  2026: https://www.arenaev.com/waymo_launches_first_purposebuilt_robotaxi-news-5924.php).
- **Peak DC power: NOT FOUND from any official source.** One trade blog (AVFleetTech,
  2026-06: https://avfleettech.com/ojai-800v-av-depot-infrastructure/) claims "250 to 350
  kilowatts at peak" on 800 V chargers — **blog-grade, no cited source; do not calibrate on
  it.** Field evidence is CCS1 at ~160 kW-class depot hardware (a Reddit photo set showing
  an Autel 160 kW dual-CCS1 unit charging an Ojai; forum, low confidence:
  https://reddit.com/r/waymo/comments/1slllx7/waymo_ojai_charging_peak). Waymo's own
  Emergency Response Guide for the Ojai (Revision June 2026,
  https://storage.googleapis.com/gweb-mobius-waymo-cdn/waymo/uploads/827bca1b72cc72bef5819dd3a1c4a35cc5df1deb.pdf,
  read 2026-12-08) confirms a charge port and 400 V HV architecture class (DC/DC "400V/12V")
  but publishes no charging power or connector type. Keep the 200 kW assumption labelled, or
  adopt 160 kW from the only observed depot hardware (inference, labelled).

## 6. Waymo's I-PACE fleet charge limit

**No Waymo public statement found** (searched 2026-12-08). Context that matters: consumer
I-PACEs ship with an **80% default charge target** (Jaguar owner documentation: "it is
recommended to charge to 80% capacity... The default setting is 80%", quoted at
https://ipaceforums.co.uk/threads/setting-for-save-the-battery-90.5589, read 2026-12-08), and
**Jaguar recall H514 (2025) limits charging to 80%** on affected vehicles as a fire-risk
mitigation (owner reports, https://reddit.com/r/ipace/comments/1hl12uy/charging_now_limited_to_80_after_recall,
read 2026-12-08). Whether Waymo's fleet is recall-affected or runs its own ceiling is not
published.

## OPEN QUESTIONS

1. A measured 10-point I-PACE curve (power at 10…95% from one logged session with
   timestamps) still does not exist publicly; a Fastned curve digitization would have to be
   done off the published image (allowed, but label it).
2. Zoox charging power remains the twin's largest unsourced robotaxi parameter.

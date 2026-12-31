# May a robotaxi keep working with an open error code? And what brings a dirty car home?

**Found by direct search, 2026-12-30 between 8:30 and 9:25 PM CT** (CLAUDE.md rule 3: my own searches and the texts
themselves, no research agents). Written for the two rules Chase gave at 8:30 PM CT that evening (CLAUDE.md, rule 9). Each
claim has the date it applies to and its URL. "Read" means that I read the text itself; "summary" means that I saw only a
search engine's summary of it.

## 1. The answer in short

- **No text I found lets the operator, or the car, decide on the road that a fault is small enough to go on earning with.**
  Where safety rules are strict, the default is "repaired, or checked and cleared, first". The one exception is a list that
  was approved beforehand (airlines).
- **No text I found says in so many words that a robotaxi with a small fault must come home.** The rules ask for a safe stop
  when the car can no longer drive by itself, for a car that watches its own faults, and for a record of repairs. Chase's rule
  is stricter than the letter of these laws, and it answers all of them.
- **Nobody publishes how often a robotaxi has a fault or a dirty cabin.** Both rates in the lab are assumptions.

## 2. Faults: what the rules say

| Claim | Applies to | Source |
|---|---|---|
| "A motor vehicle shall not be operated in such a condition as to likely cause an accident or a breakdown of the vehicle." And a vehicle found unsafe on the road "may be continued in operation only to the nearest place where repairs can safely be effected", and only if that is "less hazardous to the public than to permit the vehicle to remain on the highway" | US interstate trucks and buses, 49 CFR 396.7, text of 2026-12-01, read. **Not written for robotaxis. A comparison** | https://www.ecfr.gov/current/title-49/section-396.7 |
| Before a vehicle goes out again, a reported defect "which would be likely to affect the safety of operation" is repaired, and the carrier certifies "that the defect or deficiency has been repaired or that repair is unnecessary" | The same, 49 CFR 396.11(a)(3), read | https://www.ecfr.gov/current/title-49/section-396.11 |
| "No person may take off an airplane with inoperable instruments or equipment installed unless" an approved Minimum Equipment List exists for that airplane. What is essential for safe operation may not be on the list | US airlines, 14 CFR 121.628, text of 2026-12-01, read. A comparison | https://www.ecfr.gov/current/title-14/section-121.628 |
| The driving system "shall self-diagnose faults and failures"; it "shall respond safely" to one "that does not significantly compromise" its performance, and makes a safe stop for one that keeps it from driving. It leaves that stop only after confirmation "that the cause(s) of the MRM is no longer present" (MRM: the manoeuvre that ends in the safe stop) | European Union, Implementing Regulation 2022/1426, Annex II, 4.1 and 5.3, read on a mirror (the official page came back empty). An amendment of 2026 numbers the annexes anew | https://lawplayer.com/eu/act/32022R1426 · official: https://eur-lex.europa.eu/eli/reg_impl/2022/1426/oj |
| Every day before it works, the operator makes an extended departure check: a test drive, then brakes, steering, lights, tires and wheels, chassis, the safety-relevant electronic systems and the sensors. Every 90 days a full inspection by the maker's handbook, with a report of all defects found and repairs made | Germany, AFGBV § 13 (1) and (7), as amended 2026-05-12, read, in German | https://lxgesetze.de/afgbv/13 |
| The safety case "may include" a chapter on fleet operations with "processes to track damage, maintenance inspections, and return to service". A "system failure" is one that keeps the car from driving reliably, and includes a performance that is "degraded or inhibited". Such failures and cars that got stuck are reported monthly (testing) or quarterly (deployment) | California DMV, Articles 3.7 and 3.8, adopted 2026-04-28, read. **No sentence found that a car with a defect must be repaired before it is used again** | https://www.dmv.ca.gov/portal/file/order-to-adopt-article-3-7-regulations-pdf/ · https://www.dmv.ca.gov/portal/file/order-to-adopt-article-3-8-regulations-pdf/ |
| A car without a driver may run if it "is capable of achieving a minimal risk condition in the event of an ADS failure", and is held "to the same laws as conventionally operated motor vehicles" | Tennessee, the state's own form RV-1302023, citing Tenn. Code §§ 55-30-103 and 55-30-108, read | https://www.tn.gov/content/dam/tn/revenue/documents/forms/titlereg/RV-1302023.pdf |
| Waymo's cars carry a second computer that takes over when the main one fails, "bringing the vehicle to a safe stop" | Waymo's answer to NHTSA (PE24016), read | https://static.nhtsa.gov/odi/inv/2024/INRD-PE24016-19622.pdf |
| At a Waymo depot a car's roof display shows what kind of servicing it needs, "whether that's charging or troubleshooting" | News report from the depot, read | https://www.aol.com/articles/look-inside-waymos-largest-robotaxi-091401383.html |

## 3. Dirty cars: what operators do

| Claim | Applies to | Source |
|---|---|---|
| Waymo relies on riders to report a mess: a fee of $50, and up to $100 when the next rider finds it. Remote staff can use the cabin's cameras to check that a car is clean | US, July 2026, summary | https://www.insurancejournal.com/news/southcentral/2026/07/14/877530.htm · https://www.jalopnik.com/2249108/waymo-fleet-handlers-clean-up-nighmare-messes/ |
| 46.3% of nearly 1,500 taxi drivers ever had a passenger be sick in the car. No rate a day | United Kingdom survey, summary | https://www.taxi-point.co.uk/post/nearly-half-of-all-uk-taxi-drivers-hit-by-costly-passenger-vomiting-incidents-survey-reveals |

**ASSUMPTION, no source:** riders report 3% of the cars a day (the twin's own dial, `rider_flag_daily_pct`), about 1 ride in
800 to 1,000, and the cabin camera finds as many again. The lab also plays riders at 10% a day.

## 4. What the lab did with it

- The sorting of the twin's 22 codes into faults and messages, and into where each fault is put right, is
  `lab/research/p4_max_throughput/p4_codes.sql` (`lab.code_says`). It is ours. **A car maker's own list replaces it.**
- The rate of codes is the twin's own: 0.0001 a driving minute, about 0.051 codes a car a day, two thirds of them faults.
  `twin.ottoq_sim_maybe_spawn_dtc` takes it from the disengagement reports of California's test cars, which are not the
  same thing as fault codes.
- Not found, and worth asking an operator or a car maker: the list of codes with their severity, which of them the car clears
  by a restart and a self-check, and how many a car has in a month.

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
- **A battery fault is the one kind that a charge can make worse, and one car in the lab's mix has a recall for it** (section 5,
  added on 2026-12-31).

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

## 5. A fault in the battery or the power system, and the charger

**Found by direct search, 2026-12-31 between 2:35 and 3:00 AM CT; corrected at 4:45 AM after a second reading, and one source added.** The question: may a car with a battery or power fault go on a
fast charger before its repair? OTTO-Q lets a car with a fault charge first when both service bays are taken.

**In short.** For one car that Waymo runs, the 2021 Jaguar I-PACE, the maker asks its owners for three things: charge it to 90%
at most, charge it outside, and park it outside, away from buildings, because the battery may overheat, which raises the risk of
a fire. The letter to the owners asks this until the interim remedy is in, a software update that then holds the car at 90%. The
notice of the safety agency says until the recall repair is complete. Of the same car of 2019 and 2020 the maker says that faults
inside the battery do this above about 85% charge.

**The maker limits the charge. It does not forbid it, and the car may drive on.** No source read here gives a general rule for
robotaxis. The build track's proposal is stricter than the maker: a car with a battery or power fault is not charged at all before
its repair (`CLAUDE.md`, rule 9, and draft migration `0895`). A maker knows which fault its car has. The depot has a code.

| Claim | Applies to | Source |
|---|---|---|
| "The high voltage battery may overheat." Owners are asked "to park outside and away from structures, charge outside, and limit their charge to a maximum of 90% until the recall repair is complete". Until then a software update limits the charge to 90%. "The final remedy is currently under development" | Jaguar I-PACE of 2020 and 2021, 2,278 cars, recall 26V-067 of 2026-02-09, read. It replaces three earlier recalls | https://static.nhtsa.gov/odi/rcl/2026/RCAK-26V067-3237.pdf |
| The letter to the owners of the "2021MY Jaguar I-PACE Self Driving System (WAYMO)" asks for the same three things "Until such time as the interim remedy has been completed". The interim remedy: "a software update to have their maximum state of charge adjusted to 90% while a permanent remedy is developed". And: "Please be advised that Jaguar does not yet have the permanent remedy." The car's own warnings are "Traction Battery Fault" and "Stop Safely Battery Fault" | The same recall, letter of 2026-03-30, read | https://static.nhtsa.gov/odi/rcl/2026/RIONL-26V067-8347.pdf |
| Why the charge matters: the battery packs have "a greater propensity for short circuits in the battery cells which generates heat build-up and will, where the battery State Of Charge (SOC) is greater than circa 85% trigger thermal overload". Until the repair: 75% at most, away from structures, outside. A car with the earlier updates "will, where a defect is detected, display a warning on the instrument cluster and limit the state of charge of the battery to no more than 75%. In this condition, vehicles can continue to be driven." | I-PACE of 2019 and 2020, recall 24V-183, edition of 2024-08-09, read | https://static.nhtsa.gov/odi/rcl/2024/RCRIT-24V183-9979.pdf |
| 80% at most, and Jaguar buys the cars back | I-PACE of 2019, recall 24V-633, read | https://static.nhtsa.gov/odi/rcl/2024/RCRIT-24V633-0026.pdf |
| After a crash: "Do not store a vehicle with a damaged or burning lithium-ion battery within 50 feet of a structure or another vehicle until the battery is discharged." Or behind "a barrier of earth, steel, concrete, or solid masonry" on all sides. When airbags have opened, the battery is checked, its temperature among other things | Guidance of NHTSA and SAE J2990 as the US accident board quotes them, NTSB report SR-20/01 of 2020-11-13, read | https://www.ntsb.gov/safety/safety-studies/Documents/SR2001.pdf |
| The standard code `P0AA6` means that the high-voltage battery has lost its insulation. The causes: "A loss of Hybrid/EV Battery Pack coolant" or "A loss of high voltage isolation within the battery cells or battery sections themselves". "Some customers may comment that their vehicle will not charge." The twin gives this code to 2 cars in 1,000 at the start of a run (`0847`) | Chevrolet Volt 2011 to 2015, Cadillac ELR 2014 to 2016 and their sister cars, General Motors bulletin 21-NA-224 of November 2022, read | https://static.nhtsa.gov/odi/tsbs/2022/MC-10227375-0001.pdf |
| A charger tests the car's insulation before each fast charge and refuses the charge when it is bad | IEC 61851-23, summary only | https://www.ti.com/document-viewer/lit/html/TIDUEZ8/GUID-4CC70371-50B9-4686-8755-77284AA43C6C |

**What it means here.**

- **The limit costs the depot nothing in cars.** The last tenth of a charge is the slowest. In the engine it is the owner's own
  charge limit (`0539`, `0605`), one car at a time. No limit goes by model.
- **"Charge outside, and away from buildings" is a question about the depot's layout,** and one for Chase, the partners and the
  insurer: 88 of the lab's 450 cars and 22 of the live twin's 116 are I-PACEs. In the twin's data none falls under these recalls: they
  carry the model years 2023 to 2026, and the recalls cover 2019 to 2021. So the 90% limit on the lab's test day
  (`battery_day.sql`) is a what-if. A partner's real cars are checked one by one, by their vehicle identification number, and
  by whether the software update is in.
- **The other codes wait for the car maker's list.** Which battery codes allow a charge, and up to how much, the maker has to say.
  Until then the three that the twin's catalogue has (`AV-SN010`, `AV-PT001`, `AV-PT010`) allow none, and neither does a code that
  nobody has sorted, `P0AA6` among them.
- **Some cars guard themselves:** an I-PACE of 2019 or 2020 with the earlier updates stops at 75% when it finds the defect, and some
  owners of a Volt with lost insulation report that it does not charge. Not found, and worth asking: what an operator does today with
  a robotaxi that reports such a fault, and what that car does by itself.

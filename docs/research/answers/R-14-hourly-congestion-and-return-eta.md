# R-14 — Hour-of-day congestion profile and return-trip ETA, Nashville (answer)

- **Request:** R-14 (filed 2026-09-14)
- **Answer date:** 2026-12-08
- **Status:** final
- **Sources verified as of:** 2026-12-08

The hour-by-hour shape IS published, and from the exact source the request named: the TomTom
Traffic Index Nashville page renders a per-day time-of-day table that was retrievable as text
this cycle (the request's 2026-09-14 attempt found it client-side only). Values below are from
https://www.tomtom.com/traffic-index/city/nashville-tn/ (2025 edition data, read 2026-12-08).

## 1. Hourly travel-time profile, Nashville city, 10 km trip, 2025

TomTom publishes travel time for a 10 km drive at **2-hour blocks** (not single hours), per
day of week, city and metro. Single-hour values are NOT published — the finest public
granularity is the 2-hour block. Weekday (Monday) city values, minutes per 10 km:

| Block (local) | City time | Implied speed (km/h) | Speed factor vs daily mean |
|---|---|---|---|
| 00:00–02:00 | 13:00 | 46.2 | 1.06 |
| 02:00–04:00 | 12:20 | 48.6 | 1.12 |
| 04:00–06:00 | 9:20 | 64.3 | 1.48 |
| 06:00–08:00 | 11:00 | 54.5 | 1.25 |
| 08:00–10:00 | 14:40 | 40.9 | 0.94 |
| 10:00–12:00 | 13:10 | 45.6 | 1.05 |
| 12:00–14:00 | 14:30 | 41.4 | 0.95 |
| 14:00–16:00 | 16:00 | 37.5 | 0.86 |
| 16:00–18:00 | 19:50 | 30.3 | 0.70 |
| 18:00–20:00 | 15:00 | 40.0 | 0.92 |
| 20:00–22:00 | 13:30 | 44.4 | 1.02 |
| 22:00–24:00 | 13:10 | 45.6 | 1.05 |

Speed factor = (Monday daily-mean travel time) ÷ (block travel time), so 1.0 = daily mean and
a factor below 1 means slower-than-average traffic (the daily mean of the 12 blocks is
13.79 min per 10 km). To get effective speed, multiply free-flow speed by the factor. Tue–Thu are within ±3% of Monday at every block; Friday runs ~3–8%
slower in the 14:00–20:00 blocks; Sat/Sun are slowest overnight, 15:00–16:30 min per 10 km
at 00:00–04:00, with midday ~12–14 min and no 16:00 peak (full table on the page). **Weekend hours are published
separately per day** — the request's weekday/weekend split is directly available.

Summary statistics on the same page: city average speed (all times, 2025) **39.2 km/h**;
average speed during rush hour **32 km/h**; congestion level at 16:00 **155%**; distance
driven in 15 min at 16:00 **4.4 km**; worst day 2025: Thursday May 8 (59%); average travel
time for a 10 km drive 15 min 18 s (+25 s vs 2024).

## 2. Rush-hour clock hours

TomTom's own buckets for Nashville are **morning rush ≈ 07:00–09:00** (block 08:00 city peak
14:40, metro 16:20; "Morning rush hour: 15 min 23 s per 10 km, congestion 42.6%, 39 km/h")
and **evening rush ≈ 16:00–18:00** ("Evening rush hour: 21 min 49 s per 10 km, congestion
83.7%, 27.5 km/h"). The 0314 assumption of 07:00–09:00 and 16:00–18:00 local is therefore
**consistent with the published buckets**; the exact block edges are 2-hour, so 07:00 vs
08:00 start cannot be resolved from this source.

## 3. Free-flow speed

TomTom does not publish a free-flow speed for Nashville on the public page; it publishes
**congestion level** (38.1% city average 2025), which is defined as the ratio of
free-flow-speed-based extra time to travel time. The 04:00–06:00 block (9:20 per 10 km,
64.3 km/h) is the best proxy for free-flow conditions available from the page — clearly
labelled here as a proxy, not a published free-flow figure. Highway average speed 2025:
**73.7 km/h** (published). A published free-flow number: NOT FOUND on the public page.

## 4. Precipitation speed reduction

Peer-reviewed, quantified:

- **Freeways, rain events: 3–16% speed decrease** (summary of prior work) and connected-vehicle
  analysis — Sakhare et al., *MDPI Infrastructures* 5(1):9 (2023),
  https://www.mdpi.com/2624-8921/5/1/9, read 2026-12-08.
- **Southern California freeways: average free-flow speed reduction of 5.7% (light), 6.91%
  (medium), 8.65% (heavy) rain** — Dhaliwal, *The Effects of Rain on Freeway Traffic in
  Southern California* (CSU ScholarWorks, 2017),
  https://scholarworks.calstate.edu/downloads/j9602296c, read 2026-12-08.
- Urban caution: one Chinese urban study found ~30% of road speeds *increased* during rain
  (Li et al. 2020; https://www.rddl.com.cn/EN/10.13284/j.cnki.rddl.003223, abstract read
  2026-12-08) — rain is not a uniform multiplicative factor on urban streets.
- **Recommended:** use a 3–8% speed reduction for rain hours (freeway-derived, labelled),
  not a per-mm curve; no published per-mm/day factor for urban signalized networks was found.

## 5. Robotaxi/AV distance-from-base distribution

**NOT FOUND.** No published service-radius or distance-from-depot distribution for an AV
fleet was located (Waymo, Zoox, and Tesla publish nothing of this shape). The internal
derivation (trip duration × mean speed) remains the only basis; label it as such.

## OPEN QUESTIONS

1. Single-hour (not 2-hour-block) resolution requires TomTom Traffic Stats (paid product) or
   an INRIX scorecard pull for Nashville; the public page cannot resolve 07:00 vs 08:00.
2. Free-flow speed as a TomTom-defined figure needs the paid dataset; 04:00–06:00 block is
   the public proxy.

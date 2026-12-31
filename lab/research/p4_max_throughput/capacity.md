# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays

**Under way, 2026-12-31: the figures on this page are those of rules 11.** On that day Chase set the return percentage: a car that only needs a charge comes home between 15 and 20% battery (`CLAUDE.md`, rule 9). The programs in this folder already play that rule (rules 12), and three sweeps are done under it: `sweeps/all_weeks.json`, `sweeps/limit.json`, `sweeps/simple.json`. One depot then holds **375 cars in a mild week, 375 in July and 125 in January**, and not the 450, 400 and 125 below. The full twin's days and the other sweeps are being played again, and this page follows.

Simulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.
The standard is 30 minutes at most for a charge or a service to start. A wait for a charger counts from the minute the car could first have had one: at the gate, or, if it had
to stand parked in the city at its calling line first or drove on with sensors that were due for a clean, from there. The drive home comes before that and is not in the 30 minutes:
24 minutes on average, and 8 to 49 for 90 of 100 cars. A wash is timed from the minute the car is at the depot and free for it. One that falls due on the road waits for the car's next visit (timed
from the minute it fell due, 51 of 100 start within 30 minutes).

One fleet works every day of the week, so a size holds in a season when it passes three tests:

1. The fast model, 48 weeks or more (runs of 12 weeks without a break): each day of the week holds at least 95 times in 100. A day holds when at least 95% of its charges
   and of its washes start within 30 minutes, riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM, and no car runs flat. What riders ask for is counted
   up to 90% of the fleet at one time. Where the same cars would give them less even in a depot with a charger for every car (a cold day, thirsty cars), it is 97% of that.
2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car is left at the gate, leaves short or with
   work open.
3. The two service bays, by a calculation of 20,000 days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes, on the average day of the week.

## The largest fleet, by season

| season | average air | largest fleet that holds | days it holds in the fast model | charges within 30 min in the fast model | charge wait in the fast model: average / 95 of 100 / longest, each on an average day; the longest on any day | days in the full twin (listed below) | fewer than one car a day over 30 min up to (fast model and bay calculation) | the next size |
|---|---|---|---|---|---|---|---|---|
| mild week | 20 °C | **450** | 997 of 1008 | 99.79% | 1.5 / 6 / 19 min; 264 min | 7 | 425 | 475: the service bays |
| July week | 27.1 °C | **400** | 1002 of 1008 | 99.88% | 1.2 / 6 / 15 min; 154 min | 1 | 400 | 425: in the fast model it holds on 134 of 144 Saturdays |
| January week | 4.2 °C | **125** | 991 of 1008 | 99.64% | 0.3 / 1 / 3 min; 198 min | 1 | 125 | 150: in the fast model it holds on 131 of 144 Fridays |

Cars that ran flat, on all of these days of the fast model together: 1 in a mild week with 450 cars, 1 in a July week with 400 cars, 21 in a January week with 125 cars. Each such day counts as a day that does not hold.

In a January week with 125 cars riders got less than 97% of the hours they ask for on 108 of the 1,008 days. On those days the same cars would give no more in a depot with a charger for each of them, so the depot is judged against that.

## How near the mark 450 cars stand

In the fast model a size at an edge is judged on 144 weeks. 450 cars hold on 137 of those 144 Saturdays, the least that passes. So the sizes at the edge were played on every mild week that was drawn to judge them: those 144, 192 more, 96 that a separate check inside this project drew after that, and 240 that a second check fixed before the first of them was played. Saturday is the day that decides. How many of them hold:

| cars | the 144 weeks that judge | 192 more weeks | 96 weeks of a first check | 240 weeks of a second check | all 672 weeks |
|---|---|---|---|---|---|
| 425 | 141 | 189 | 96 | 238 | 664: 98.8 in 100 |
| **450** | 137 | 182 | 93 | 230 | 642: 95.5 in 100 |
| 475 | 123 | 172 | 84 | 194 | 573: 85.3 in 100 |

The mark is 95 in 100. With 450 cars about 1 Saturday in 22 misses it: **450 is the edge itself**, and 425 cars hold with some room (1 in 84 misses). None of this counts the minutes of the drive back to the riders. With 11 to 12 minutes for it after each visit, and no delays on it, the most is **425** cars in the fast model. On 27 of the 30 Saturdays that 450 cars missed too many charges started late, and on the other 3 a car ran out of battery. Over the 30, 80.1 to 99.8 in 100 charges started within 30 minutes, 1 to 126 cars waited longer, and the longest wait of the day was 39 to 188 minutes. 27 of those 30 days had 12 to 17 °C outside: a cool day on which the cabins need heat, and the chargers have no hours left for it. The full twin played one such Saturday, at 14 °C with 450 cars: 94.1% of its 606 charges started within 30 minutes, and the longest wait was 133 minutes. It was a wet day too: 11 mm of rain, and 24 in 100 drives home came late, where a dry day has 18. From the same cars at 6 AM the fast model misses the mark in 5 of 16 plays, and in 2 of 16 with the delays of a dry day.

**January is the least sure size.** Its coldest days set it, and the full twin has played one with 116 cars at -8 °C (100% of the charges within 30 minutes, the longest wait 1). Its January day with 125 cars had the average air, 4.2 °C, and 9 of the 30 chargers were at work on average. Between 8 PM and 1 AM riders were up to 8 in 100 short of cars in an hour, though no car waited more than 2 minutes for a charger: too many were in to charge, which a larger depot does not change. On the day at -8 °C riders got 93.7% of the car-hours they ask for from 8 AM to 10 PM. With a charger for every car the same cars would give them 93.4% (the fast model). So the cold takes those hours, not the depot. Between 8 PM and 1 AM up to 18 in 100 of the cars that riders ask for were missing in an hour. In that cold 62 in 100 calls for a charge came above 20% battery, the highest at 42%, so that no car runs flat in traffic, and 3 cars still reached the gate with less than 5%.

## What a weekend takes out of the batteries, and what Sunday gives back

The battery of the whole fleet at 6 AM, in percent of all that it can hold, on the weekends of the full twin. A single day passes only if the fleet ends it with about as much as it began. In a real week a Friday and a Saturday may take more, because lighter days follow, so no row here was failed for its battery. The fast model plays that for 12 weeks without a break.

| cars | run | Friday 6 AM | Saturday 6 AM | Sunday 6 AM | Monday 6 AM |
|---|---|---|---|---|---|
| 450 | `03fa9600` | 67.5% | 64.2% | 65.2% | 69.1% |
| 450 | `c4933f1b` | 65.9% | 64.1% | 62.5% | 70.1% |

On a Sunday riders ask for fewer cars than there are, so the chargers catch up. On these Sundays 445 and 463 charges waited 0.7 and 1.1 minutes on average and 18 at most.

## How long cars wait, by the size of the fleet

The fast model, the average day of a season. `Hours of work` are the hours that all cars together drive for riders in a day, and the last column is what they would earn at $16 to $24 an hour: an estimate from one operator's public figures (`db/migrations/0569`), before any cost, and not a result of the simulation. More cars work more hours also past the size that holds: the 30 minutes set the size, not the income.

**mild week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 200 | 0.0 min | 0 min | 1 min | 22 min | 100% | 202 | 2,860 | $46,000 to $69,000 |
| 300 | 0.1 min | 0 min | 4 min | 21 min | 100% | 305 | 4,296 | $69,000 to $103,000 |
| 350 | 0.2 min | 1 min | 6 min | 27 min | 100% | 349 | 5,019 | $80,000 to $120,000 |
| 400 | 0.5 min | 3 min | 10 min | 62 min | 99% | 414 | 5,744 | $92,000 to $138,000 |
| 425 | 0.9 min | 4 min | 14 min | 238 min | 97% | 443 | 6,103 | $98,000 to $146,000 |
| **450** | 1.5 min | 6 min | 19 min | 264 min | 93% | 468 | 6,466 | $103,000 to $155,000 |
| 475 | 2.5 min | 10 min | 28 min | 311 min | 83% | 493 | 6,826 | $109,000 to $164,000 |
| 500 | 5.1 min | 20 min | 56 min | 306 min | 59% | 524 | 7,190 | $115,000 to $173,000 |
| 525 | 16.8 min | 54 min | 98 min | 326 min | 43% | 543 | 7,539 | $121,000 to $181,000 |
| 550 | 33.0 min | 85 min | 124 min | 384 min | 34% | 564 | 7,876 | $126,000 to $189,000 |
| 600 | 88.3 min | 170 min | 234 min | 587 min | 9% | 590 | 8,454 | $135,000 to $203,000 |

**July week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 300 | 0.1 min | 0 min | 4 min | 24 min | 100% | 316 | 4,296 | $69,000 to $103,000 |
| 350 | 0.3 min | 2 min | 7 min | 29 min | 100% | 363 | 5,019 | $80,000 to $120,000 |
| 375 | 0.5 min | 3 min | 10 min | 42 min | 100% | 398 | 5,378 | $86,000 to $129,000 |
| **400** | 1.2 min | 6 min | 15 min | 154 min | 95% | 435 | 5,740 | $92,000 to $138,000 |
| 425 | 2.0 min | 8 min | 20 min | 148 min | 90% | 465 | 6,103 | $98,000 to $146,000 |
| 450 | 3.6 min | 14 min | 33 min | 338 min | 76% | 489 | 6,466 | $103,000 to $155,000 |
| 475 | 5.4 min | 20 min | 47 min | 228 min | 64% | 507 | 6,826 | $109,000 to $164,000 |
| 500 | 13.6 min | 45 min | 90 min | 332 min | 39% | 538 | 7,180 | $115,000 to $172,000 |

**January week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 75 | 0.0 min | 0 min | 0 min | 7 min | 100% | 99 | 1,056 | $17,000 to $25,000 |
| 100 | 0.0 min | 0 min | 1 min | 70 min | 100% | 132 | 1,413 | $23,000 to $34,000 |
| 116 | 0.2 min | 1 min | 2 min | 92 min | 98% | 153 | 1,640 | $26,000 to $39,000 |
| **125** | 0.3 min | 1 min | 3 min | 198 min | 98% | 164 | 1,768 | $28,000 to $42,000 |
| 150 | 1.4 min | 4 min | 7 min | 255 min | 94% | 208 | 2,122 | $34,000 to $51,000 |
| 200 | 9.2 min | 25 min | 39 min | 547 min | 77% | 284 | 2,820 | $45,000 to $68,000 |
| 250 | 20.9 min | 49 min | 71 min | 704 min | 66% | 342 | 3,525 | $56,000 to $85,000 |
| 300 | 58.1 min | 113 min | 145 min | 956 min | 50% | 410 | 4,149 | $66,000 to $100,000 |
| 350 | 97.9 min | 166 min | 198 min | 1217 min | 46% | 450 | 4,746 | $76,000 to $114,000 |
| 400 | 171.4 min | 264 min | 305 min | 1485 min | 27% | 493 | 5,160 | $83,000 to $124,000 |

## Each day of the week, fast model

How many of that day hold, the average wait for a charger, and how many in 100 charges start within 30 minutes. A size has 48 weeks, and 144 where the last column says 1,008 days.

**mild week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 200 | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.0 min, 100.00% |
| 300 | 48, 0.1 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.1 min, 100.00% |
| 350 | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.4 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.2 min, 100.00% |
| 400 | 48, 0.2 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.8 min, 100.00% | 48, 1.4 min, 99.98% | 48, 0.1 min, 100.00% | 336 of 336, 0.5 min, 100.00% |
| 425 | 144, 0.2 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.6 min, 100.00% | 144, 1.7 min, 99.94% | 141, 2.4 min, 99.72% | 144, 0.4 min, 99.99% | 1,005 of 1,008, 0.9 min, 99.94% |
| **450** | 144, 0.2 min, 100.00% | 144, 0.5 min, 100.00% | 144, 0.6 min, 100.00% | 144, 1.1 min, 100.00% | 141, 2.5 min, 99.68% | 137, 4.0 min, 99.19% | 143, 0.7 min, 99.89% | 997 of 1,008, 1.5 min, 99.79% |
| 475 | 144, 0.3 min, 100.00% | 144, 0.8 min, 99.99% | 143, 0.9 min, 99.92% | 144, 1.6 min, 100.00% | 129, 4.4 min, 98.51% | 123, 6.2 min, 97.78% | 142, 1.4 min, 99.58% | 969 of 1,008, 2.5 min, 99.30% |
| 500 | 48, 0.5 min, 100.00% | 47, 1.4 min, 99.56% | 47, 2.2 min, 99.47% | 48, 2.9 min, 99.88% | 29, 8.6 min, 93.43% | 18, 12.4 min, 90.26% | 38, 4.6 min, 97.00% | 275 of 336, 5.1 min, 96.72% |
| 525 | 48, 0.9 min, 100.00% | 47, 3.8 min, 99.02% | 46, 5.4 min, 98.20% | 35, 8.1 min, 94.61% | 2, 20.3 min, 81.00% | 0, 41.5 min, 63.04% | 6, 31.2 min, 65.69% | 184 of 336, 16.8 min, 85.13% |
| 550 | 48, 1.8 min, 99.91% | 47, 4.1 min, 99.08% | 45, 5.5 min, 98.04% | 29, 10.7 min, 92.79% | 0, 32.7 min, 73.09% | 0, 79.0 min, 38.22% | 0, 90.3 min, 20.39% | 169 of 336, 33.0 min, 73.82% |
| 600 | 8, 38.6 min, 52.61% | 36, 9.8 min, 93.47% | 35, 13.2 min, 93.18% | 0, 32.1 min, 74.10% | 0, 86.5 min, 48.51% | 0, 209.3 min, 4.11% | 0, 234.4 min, 4.32% | 79 of 336, 88.3 min, 53.13% |

**July week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 300 | 48, 0.1 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.1 min, 100.00% |
| 350 | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.4 min, 100.00% | 47, 0.7 min, 100.00% | 48, 0.1 min, 100.00% | 335 of 336, 0.3 min, 100.00% |
| 375 | 144, 0.1 min, 100.00% | 144, 0.2 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.5 min, 100.00% | 143, 0.8 min, 100.00% | 144, 1.3 min, 99.99% | 144, 0.3 min, 100.00% | 1,007 of 1,008, 0.5 min, 100.00% |
| **400** | 144, 0.2 min, 100.00% | 144, 0.5 min, 99.99% | 144, 0.7 min, 100.00% | 143, 1.1 min, 99.92% | 142, 1.9 min, 99.83% | 141, 2.8 min, 99.56% | 144, 0.6 min, 99.97% | 1,002 of 1,008, 1.2 min, 99.88% |
| 425 | 144, 0.3 min, 100.00% | 142, 1.0 min, 99.74% | 140, 1.2 min, 99.90% | 141, 1.9 min, 99.68% | 139, 3.1 min, 99.28% | 134, 4.4 min, 98.72% | 144, 1.0 min, 99.98% | 984 of 1,008, 2.0 min, 99.57% |
| 450 | 143, 0.7 min, 99.87% | 142, 1.7 min, 99.57% | 141, 1.9 min, 99.71% | 134, 3.2 min, 98.87% | 123, 5.3 min, 97.38% | 105, 8.6 min, 94.56% | 140, 1.8 min, 99.51% | 928 of 1,008, 3.6 min, 98.30% |
| 475 | 48, 1.0 min, 99.96% | 47, 2.2 min, 99.73% | 46, 2.9 min, 98.95% | 42, 4.9 min, 97.49% | 36, 8.3 min, 94.74% | 20, 12.5 min, 89.95% | 45, 3.3 min, 98.66% | 284 of 336, 5.4 min, 96.71% |
| 500 | 47, 1.4 min, 99.77% | 43, 4.5 min, 97.48% | 42, 6.1 min, 96.70% | 30, 11.2 min, 92.13% | 12, 18.1 min, 83.03% | 5, 30.3 min, 73.32% | 25, 17.5 min, 81.79% | 204 of 336, 13.6 min, 88.43% |

**January week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 75 | 143, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 1,003 of 1,008, 0.0 min, 100.00% |
| 100 | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 143, 0.0 min, 99.99% | 143, 0.1 min, 99.87% | 143, 0.0 min, 100.00% | 141, 0.0 min, 100.00% | 142, 0.1 min, 99.95% | 999 of 1,008, 0.0 min, 99.97% |
| 116 | 143, 0.1 min, 99.87% | 142, 0.0 min, 99.99% | 141, 0.1 min, 99.83% | 141, 0.3 min, 99.68% | 141, 0.3 min, 99.72% | 142, 0.3 min, 99.63% | 143, 0.1 min, 99.86% | 993 of 1,008, 0.2 min, 99.78% |
| **125** | 143, 0.2 min, 99.75% | 143, 0.1 min, 99.99% | 141, 0.3 min, 99.67% | 141, 0.3 min, 99.53% | 139, 0.6 min, 99.36% | 141, 0.3 min, 99.61% | 143, 0.3 min, 99.70% | 991 of 1,008, 0.3 min, 99.64% |
| 150 | 141, 1.2 min, 98.89% | 137, 0.6 min, 99.31% | 139, 0.7 min, 99.07% | 138, 1.1 min, 98.98% | 131, 2.7 min, 97.62% | 137, 1.7 min, 98.55% | 138, 1.1 min, 98.96% | 961 of 1,008, 1.4 min, 98.72% |
| 200 | 43, 12.0 min, 94.85% | 43, 6.5 min, 94.78% | 41, 5.2 min, 95.93% | 43, 3.5 min, 96.46% | 34, 12.7 min, 90.19% | 35, 12.0 min, 90.75% | 38, 11.2 min, 92.58% | 277 of 336, 9.2 min, 93.42% |
| 250 | 41, 20.3 min, 91.36% | 41, 16.4 min, 91.78% | 38, 14.6 min, 91.22% | 39, 10.2 min, 93.02% | 27, 24.6 min, 84.88% | 29, 29.5 min, 81.14% | 30, 27.7 min, 85.23% | 245 of 336, 20.9 min, 87.96% |
| 300 | 34, 49.3 min, 81.73% | 37, 44.1 min, 84.16% | 35, 43.0 min, 81.90% | 31, 37.0 min, 77.51% | 19, 65.0 min, 68.02% | 14, 83.3 min, 57.28% | 18, 77.8 min, 66.03% | 188 of 336, 58.1 min, 72.95% |
| 350 | 32, 94.3 min, 68.96% | 37, 73.2 min, 78.61% | 35, 72.5 min, 76.07% | 29, 71.6 min, 71.66% | 15, 105.3 min, 57.56% | 11, 133.9 min, 45.85% | 16, 128.3 min, 53.81% | 175 of 336, 97.9 min, 63.94% |
| 400 | 19, 170.4 min, 53.19% | 29, 117.2 min, 70.72% | 27, 118.4 min, 69.46% | 17, 123.1 min, 60.29% | 11, 197.6 min, 40.35% | 6, 239.1 min, 29.69% | 9, 228.2 min, 34.63% | 118 of 336, 171.4 min, 50.75% |

## A whole year

18 Nashville years in the fast model, each 365 days without a break: each day has its own cold, heat and rain, and the riders of its day of the week. Rain makes the drives home later here, but it sends no car home for a sensor clean. All days count together here, not each day of the week by itself as for the sizes above.

| cars | 200 | 250 | 275 | 300 | 350 | 400 | 425 | 450 | 475 | 500 | 550 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| days that hold | 98.1% | 96.6% | 94.9% | 91.7% | 89.4% | 81.0% | 76.1% | 71.4% | 64.8% | 51.0% | 25.4% |
| charges that start within 30 minutes | 99.27% | 98.45% | 97.24% | 95.51% | 93.30% | 87.16% | 83.71% | 80.88% | 77.26% | 69.94% | 47.70% |
| average wait, minutes | 1.0 | 2.4 | 4.5 | 8.1 | 14.1 | 31.5 | 43.5 | 55.7 | 69.7 | 94.1 | 170.7 |
| longest run of days that do not hold | 7 | 12 | 13 | 19 | 19 | 30 | 33 | 50 | 50 | 70 | 85 |
| the weakest day of the week, days that hold | Fri 97.2% | Sat 93.9% | Sat 89.1% | Sat 80.9% | Sat 76.8% | Sat 65.5% | Sat 59.5% | Sat 51.7% | Sat 40.7% | Sat 17.3% | Fri 0.0% |
| cars that ran flat, a year | 6 | 10 | 12 | 17 | 18 | 23 | 24 | 26 | 28 | 32 | 40 |
| days that hold if a cabin takes the heat measured on two standing cars, 0.10 kW a degree and not 0.15 |  |  | 97.9% |  | 94.3% |  | 83.4% | 79.7% |  |  |  |

By month, the share of days that hold:

| cars | Jan | Feb | Mar | Apr | May | Jun | Jul | Aug | Sep | Oct | Nov | Dec |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 200 | 88.0% | 95.0% | 99.5% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.6% | 95.2% |
| 250 | 79.6% | 90.3% | 98.4% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 98.5% | 92.7% |
| 275 | 72.8% | 85.1% | 97.3% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 96.5% | 86.4% |
| 300 | 64.2% | 77.0% | 91.9% | 99.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.8% | 92.0% | 75.4% |
| 350 | 57.7% | 70.0% | 88.7% | 99.4% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.3% | 87.8% | 69.0% |
| 400 | 39.6% | 48.6% | 72.8% | 95.7% | 99.5% | 99.4% | 98.9% | 99.6% | 100.0% | 96.2% | 72.8% | 47.3% |
| 425 | 30.6% | 37.5% | 61.6% | 90.6% | 98.9% | 99.3% | 98.2% | 98.2% | 99.8% | 94.6% | 63.7% | 38.2% |
| 450 | 24.6% | 30.4% | 54.5% | 87.2% | 97.8% | 97.4% | 93.5% | 95.3% | 98.9% | 91.6% | 53.7% | 29.6% |
| 475 | 19.4% | 23.2% | 43.4% | 78.7% | 95.2% | 92.4% | 87.1% | 85.5% | 97.0% | 86.7% | 43.3% | 23.5% |
| 500 | 11.1% | 14.1% | 28.9% | 62.8% | 81.7% | 75.0% | 63.3% | 69.4% | 82.2% | 75.1% | 31.7% | 14.5% |
| 550 | 2.3% | 3.8% | 11.1% | 33.5% | 49.6% | 38.1% | 28.5% | 31.0% | 44.6% | 43.7% | 13.1% | 3.9% |

## How early may a car be called home?

The sizes at the edge in a mild week, 144 weeks each in the fast model, the same weeks for every line. A car that only needs a charge is called before it is near 10% only when OTTO-Q sees that the chargers will be full later. The lines differ in the most battery at which it may be called early for a charge. Three lines change one thing more. A car whose sensors are due comes at once in every line. A size holds when its weakest day of the week holds 137 of 144 times.

| called early at most at | half of the cars are called under | 425 cars: the weakest day of the week, all days, average wait | 450 cars: the weakest day of the week, all days, average wait | 475 cars: the weakest day of the week, all days, average wait | the answer |
|---|---|---|---|---|---|
| 20% | 18% | holds: Saturday 141 of 144, 99.7% of all days, 0.9 min | holds: Saturday 137 of 144, 98.9% of all days, 1.5 min | no: Saturday 123 of 144, 96.1% of all days, 2.5 min | **450** |
| never | 12% | no: Saturday 72 of 144, 84.7% of all days, 3.9 min | no: Saturday 48 of 144, 77.6% of all days, 5.5 min | no: Saturday 19 of 144, 68.2% of all days, 8.0 min | **300** |
| 15% | 15% | no: Saturday 136 of 144, 98.9% of all days, 1.0 min | no: Saturday 126 of 144, 97.2% of all days, 1.6 min | no: Saturday 108 of 144, 93.8% of all days, 2.8 min | **400** |
| 25% | 19% | holds: Saturday 141 of 144, 99.7% of all days, 1.1 min | holds: Saturday 137 of 144, 98.9% of all days, 1.7 min | no: Saturday 119 of 144, 96.0% of all days, 2.8 min | **450** |
| 35% | 19% | holds: Saturday 140 of 144, 99.6% of all days, 1.1 min | no: Saturday 135 of 144, 98.9% of all days, 1.7 min | no: Saturday 118 of 144, 96.1% of all days, 2.7 min | **425** |
| 25%, and up to an hour early whenever a charger is open | 20% | holds: Saturday 143 of 144, 99.9% of all days, 0.9 min | holds: Saturday 138 of 144, 99.2% of all days, 1.6 min | no: Saturday 128 of 144, 97.7% of all days, 2.4 min | **450** |
| 20%, and a check of each car once in 24 hours | 20% | holds: Saturday 141 of 144, 99.6% of all days, 1.1 min | holds: Saturday 137 of 144, 99.1% of all days, 1.8 min | no: Saturday 121 of 144, 96.8% of all days, 2.7 min | **450** |
| 20%, and no car early for a sensor clean | 18% | no: Saturday 132 of 144, 97.6% of all days, 1.4 min | no: Saturday 124 of 144, 95.8% of all days, 2.2 min | no: Saturday 98 of 144, 91.4% of all days, 3.3 min | **375** |

The answer of a line is the largest size with every smaller size of the line holding too. The lines that fail at 425 cars were played with smaller fleets as well.

## How close the edge is

The sizes at the edge in a mild week, 144 weeks each in the fast model, the same weeks for every line, and only the charge changes. In the full twin each car has its own charging speed and uses its own share of energy. A size holds when its weakest day of the week holds 137 of 144 times: that day stands beside the answer.

| what changes | 400 cars | 425 cars | 450 cars | 475 cars |
|---|---|---|---|---|
| as the sweeps have it | holds: Saturday 142 | holds: Saturday 141 | holds: Saturday 137 | no: Saturday 123 |
| each car its own charging speed and thirst, the averages as they are | holds: Friday 143 | holds: Saturday 140 | holds: Saturday 138 | no: Saturday 125 |
| a change of cars half a minute shorter, as the full twin's days have it | holds: Friday 144 | holds: Saturday 142 | holds: Friday 141 | no: Saturday 129 |
| every charge 3% longer | holds: Friday 143 | holds: Saturday 140 | no: Saturday 130 | no: Saturday 100 |
| every charge 3% longer, and each car its own speed and thirst | holds: Saturday 143 | holds: Saturday 139 | no: Saturday 123 | no: Saturday 69 |

## If the batteries are not new

In both programs a battery holds as much as a new one. The twin gives each car a battery that is 88 to 100% healthy, 96% on average, and lets that slow its charge, but not what it holds. The fast model with batteries that hold less, 144 weeks a size in a mild week: a size holds when its weakest day of the week holds 137 of 144 times.

| a battery holds | 325 cars | 350 cars | 375 cars | 400 cars | 425 cars | 450 cars | largest that holds |
|---|---|---|---|---|---|---|---|
| 96% of a new one |  |  | holds: Friday 144 | holds: Friday 143 | holds: Saturday 137 | no: Saturday 120 | **425** |
| 90% of a new one | holds: Saturday 142 | holds: Friday 144 | holds: Friday 144 | holds: Friday 137 | no: Saturday 116 |  | **400** |

**What one small error does to the 450 cars**, from the last two tables, in the fast model: 450 if each car has its own charging speed and energy use; 425 if every charge takes 3% longer; 425 if both of these together; 425 if each battery holds 4% less than a new one. The two service bays carry about 470 cars as they are, by the calculation of 20,000 days: about 410 if every job there takes a tenth longer; about 370 if a repair takes 90 minutes on average, not 75.

## What to plan with, and what to promise

**In mild weather, plan with 350 cars and promise 275, while nobody has measured the inputs.** A January week holds far fewer: 125 with every input as it stands, and no such cases were played for it. 450 is the most in mild weather with every input as it stands in inputs.md. 15 of them nobody has measured for this depot. Here they are off at the same time, for better or for worse: 32 cases, each with its own set of inputs drawn between a low and a high end, and the largest fleet that holds in a mild week in each case (the fast model, 48 weeks a size). 350 cars hold in 17 of the 32 cases, and 275 in 31. 29 of the 32 cases give 275 to 425, the least is 250 and the most 500. Over a whole year with its winter, 275 cars meet the standard on 94.9% of the days, 350 on 89.4% and 450 on 71.4%. 250 is the largest size played that does so on 95 of 100 days of the year. That counts all days together. By the test of the sizes above, each day of the week by itself, it is 200: with 250 cars 94 in 100 Saturdays of the year hold.

| fleet | 250 | 275 | 300 | 325 | 350 | 375 | 400 | 425 | 450 | 475 | 500 | 525 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| holds in, of 32 cases | 32 | 31 | 28 | 25 | 17 | 13 | 6 | 5 | 2 | 2 | 1 | 0 |

Not in these cases: the two service bays (with twice the repairs they reach their limit at about 340 cars), a depot where a car waits for a technician, the riders at the busiest hour, the mix of cars, a charge to less than 100%, the early calls, wrong drive times, cold and rain, a wash that calls a car home, dirt that stays on a parked car, energy lost in a charger, power that a car takes while it stands in the depot, and the time to send a car's data. None of these sizes counts the drive back to the riders either.

| input | low end | used here | high end | how much it moves the answer (-1 to 1) |
|---|---|---|---|---|
| miles a car a day, midweek | 125 | 143 | 170 | -0.61 |
| minutes of a charge, against those used | 0.9 | 1 | 1.2 | -0.59 |
| computer and sensors, kW | 0.6 | 1 | 1.6 | -0.40 |
| days between two washes of a car | 1.5 | 3 | 5 | -0.36 |
| dirt on the sensors a km (a car comes home at 0.35) | 0.0008 | 0.0016 | 0.0032 | -0.27 |
| energy to move the car a mile, kWh | 0.25 | 0.28 | 0.33 | +0.23 |
| repairs, against those used | 0.5 | 1 | 2 | -0.18 |
| reports of a dirty car, a car a day | 0.02 | 0.06 | 0.13 | +0.12 |
| minutes to change cars at a charger, against the 5.7 used | 0.8 | 1 | 1.6 | -0.11 |
| what a battery holds, against a new one | 0.9 | 1 | 1 | +0.08 |
| minutes of a wash | 5 | 6.5 | 10 | +0.06 |
| broken chargers at a time | 0.5 | 1.4 | 3 | -0.05 |
| a parked car in the city, kW | 0.3 | 0.5 | 1 | +0.04 |
| how far from the depot cars work, km | 3 | 5 | 10 | -0.04 |
| share of the drives home that meet a delay | 0.1 | 0.18 | 0.3 | +0.00 |

The last column is the rank correlation of the input with the answer, over 32 cases. Chance alone gives up to 0.35 either way, so only the inputs beyond that show clearly (4 of the 15).

## Three things that the twin takes the easy way

In both programs a car that leaves the depot can take a rider at once, a wash that falls due on the road calls no car home, and dirt dries off the sensors of a parked car. Here each of them is turned around, and then all three. A mild week, 144 weeks a size, the fast model.
Called home at the very minute, the washes come in waves, mostly on a Tuesday, three days after the weekend's: the three wash bays are late then at sizes that the chargers carry with ease. So a second line lets OTTO-Q bring a car in ahead of time.

| what changes | largest fleet that holds | its weakest day | the next size |
|---|---|---|---|
| as it is | **450** | 137 of 144 Saturdays | 475: 123 of 144 Saturdays |
| a car drives to the riders first, 11 to 12 minutes after each visit | **425** | 141 of 144 Saturdays | 450: 133 of 144 Saturdays |
| a wash that falls due calls the car home at that minute | **350** | 137 of 144 Tuesdays | 375: 135 of 144 Tuesdays |
| a wash that falls due calls the car home, and a car may come for it ahead of time while chargers and wash bays have room | **425** | 138 of 144 Tuesdays | 450: 133 of 144 Tuesdays |
| a parked car keeps its dirt | **450** | 138 of 144 Saturdays | 475: 125 of 144 Saturdays |
| all three, with the washes called ahead | **425** | 138 of 144 Tuesdays | 450: 134 of 144 Tuesdays |

The miles of the drive back are in the days all the same: a car drives as many miles a day here as the published figure, which has every mile in it. Only its minutes are not.

## What it is worth to plan each call home

The same depot, cars and riders in a mild week, and only the way a car is called home changes. From the fourth line on, each line adds to the one above it.
The first line is not today's depot. It has every other fix of README.md, and it calls cars at 10% battery where today's software calls them at 40 to 45%. The fast model.

| how a car is called home | largest fleet that holds | its days | the next size |
|---|---|---|---|
| Cars come in waves at night, as the software calls them today, but at 10% battery. Today it calls them at 40 to 45% | **150** | 1003 of 1,008 | 175: 538 of 1008 days, 92.4% within 30 minutes |
| Each car comes home at 10% battery, and nothing looks at the chargers first | **250** | 1003 of 1,008 | 275: 998 of 1008 days, 99.8% within 30 minutes |
| OTTO-Q calls each car near 10% battery, when a charger will be free for it | **300** | 1000 of 1,008 | 325: 996 of 1008 days, 99.7% within 30 minutes |
| Some cars also come early, at 20% battery or less, before the chargers fill up: the rule of this table | **450** | 997 of 1,008 | 475: 969 of 1008 days, 99.3% within 30 minutes |
| Cars also come up to an hour early when a charger is open, at 25% battery or less | **450** | 1000 of 1,008 | 475: 985 of 1008 days, 99.6% within 30 minutes |
| The same, at 35% battery or less, with a check of each car once in 24 hours and calls at night | **450** | 1005 of 1,008 | 475: 994 of 1008 days, 99.8% within 30 minutes |

## Cars with dirty sensors

Until rules 9 the engine's own gate stood in front of this call: while the depot looked busy, a car whose sensors were due for a clean was refused, minute after minute, and worked on. On 4 days with 475 cars that held about half of them (48 to 59 in 100) for more than 30 minutes, the longest for 12.5 hours, and no figure showed it. An independent check found it. Now such a car is called at once. The planner sees the dirt coming, as it sees a battery run down, and before a rush for the chargers a car may come a little early for its clean, from 25% dirt. The largest fleet that holds in a mild week, each line on 144 weeks of the fast model:

| what changes | largest fleet that holds | the next size |
|---|---|---|
| the rule of this table | **450** | 475: 323 of 336 days, 99.3% within 30 minutes |
| a car with dirty sensors is held in the city until the chargers have room, as OTTO-Q does today, and its wait counts | **275** | 300: 977 of 1008 days, 99.0% within 30 minutes |
| no car comes early for a clean | **375** | 400: 993 of 1008 days, 99.7% within 30 minutes |
| a car is called at 50% dirt, not 35% | **425** | 450: 997 of 1008 days, 99.8% within 30 minutes |
| no car ever comes home for dirty sensors alone | **450** | 475: 987 of 1008 days, 99.6% within 30 minutes |
| rain dirties the sensors by the twin's own rule (10 mm makes a day 6 times as dirty) | **125** | 150: 962 of 1008 days, 99.5% within 30 minutes |
| rain dirties them by a tenth of that | **350** | 375: 959 of 1008 days, 95.1% within 30 minutes |

The twin's rule for rain never works (it looks for the day under another name), and the days of the full twin that count for a size were dry. So these sizes hold for days on which rain sends no car home for a sensor clean. How often a real robotaxi needs a clean that its own washers cannot do, dry and wet, is the thing to ask an operator.

## Faults, and where each is put right

No car works with an open fault, and none leaves the depot with one (Chase, 2026-12-30; `CLAUDE.md`, rule 9). On the 10 days of the full twin here 177 faults came up, 1 for each 21 days of a car. 5 came while the car was on its way home already, and each of the others called its car within 1 minute, but for 4 whose car could not drive after a collision and was towed. 81 needed a service bay. No car of the 4,450 that left had one open. The twin's list has 22 codes and counts all of them alike. `p4_codes.sql` sorts them: 17 are faults, and 5 are messages, such as "software update available" or "heavy rain", for which no car comes home. **The sorting is ours, until a car maker gives its own.** It decides what the depot carries (the calculation of 20,000 days):

| rule | cars at which 5 in 100 jobs start late: two bays | with a third bay |
|---|---|---|
| only the faults that need hands on the car take a bay, the others end at the charging post (here) | 470 | over 800 |
| every fault takes a bay | 260 | 530 |
| every code does, the messages too | 190 | - |
| as here, and a car with a battery or power fault, one repair in ten, waits there and charges after its repair (proposed) | 450 | - |
| as here, and every car whose fault needs a bay waits there and charges after its repair | 310 | - |
| one or two small codes may stay open, and the third takes a bay (rules 10, and the live twin today) | 480 | - |

How often is the twin's own rate, 0.0001 a driving minute, from the disengagement reports of California's test cars. Nobody publishes how often a robotaxi has a fault.

## The two service bays, by a calculation of 20,000 days

At most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. On the average day of the week the two bays reach that mark at about 470 cars. A Saturday alone has more jobs, and there they reach it at about 420: with 450 cars 14.8 jobs come and 6 in 100 are late.

| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |
|---|---|---|---|---|---|---|---|
| 300 | 8.6 | 1.6% | 1.3 min | 7.3 | 34% | none yet | - |
| 350 | 10.1 | 2.3% | 1.8 min | 8.6 | 40% | 0 of 17 on 1 day | 0.0 to 30.7% |
| 400 | 11.5 | 3.3% | 2.6 min | 9.8 | 45% | 1 of 101 on 8 days | 0.1 to 8.7% |
| 425 | 12.2 | 3.8% | 3.0 min | 10.4 | 48% | 1 of 101 on 8 days | 0.1 to 8.7% |
| 450 | 12.9 | 4.5% | 3.6 min | 11.0 | 51% | 1 of 101 on 8 days | 0.1 to 8.7% |
| 475 | 13.7 | 5.2% | 4.1 min | 11.6 | 54% | 1 of 84 on 7 days | 0.1 to 10.3% |
| 500 | 14.3 | 6.0% | 4.7 min | 12.2 | 57% | 1 of 84 on 7 days | 0.1 to 10.3% |
| 550 | 15.8 | 7.9% | 6.3 min | 13.4 | 62% | none yet | - |
| 600 | 17.2 | 10.0% | 8.1 min | 14.6 | 68% | none yet | - |
| 650 | 18.6 | 12.6% | 10.2 min | 15.8 | 73% | none yet | - |

## The same days in both programs

Each full day played again in the fast model, from the same cars with the same batteries at 6 AM, the same riders and the same rules, 16 times with other chances. On the days under rules 10 each car also keeps its own energy use and charging speed. The share within 30 minutes is of all charges of the day. Days of older rules stand here for this comparison only: they do not count for a size.

| rules | cars | day | full twin: average / 95th / longest wait | within 30 min | fast model: average / 95th / longest | within 30 min, the least and the most of 16 | the day passes in the full twin; in the fast model | run |
|---|---|---|---|---|---|---|---|---|
| 11 | 116 | Saturday, -8 °C | 0.0 / 0 / 1 min | 100.0% of 280 | 0.5 / 4 / 15 min | 100.0% (99.3 to 100.0) | yes; 14 of 16 | `0da93ad7` |
| 11 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 181 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `3700a6c6` |
| 11 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 195 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `6bdcfd87` |
| 11 | 450 | Saturday, 14 °C | 7.1 / 40 / 133 min | 94.1% of 606 | 5.4 / 23 / 88 min | 96.7% (89.8 to 100.0) | no; 11 of 16 | `6fff2050` |
| 11 | 450 | Friday, 19.8 °C | 1.6 / 9 / 13 min | 100.0% of 570 | 1.8 / 9 / 20 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Saturday, 19.8 °C | 3.6 / 12 / 24 min | 100.0% of 609 | 2.8 / 11 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Sunday, 19.8 °C | 0.7 / 6 / 11 min | 100.0% of 445 | 0.6 / 5 / 14 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Wednesday, 19.8 °C | 1.0 / 7 / 21 min | 100.0% of 445 | 1.0 / 6 / 32 min | 99.6% (99.5 to 99.6) | yes; 16 of 16 | `076de5b0` |
| 11 | 450 | Friday, 19.8 °C | 11.8 / 43 / 100 min | 88.2% of 527 | 8.0 / 30 / 41 min | 94.5% (69.1 to 100.0) | no; 10 of 16 | `ab689f59` |
| 11 | 450 | Friday, 19.8 °C | 4.5 / 14 / 24 min | 100.0% of 558 | 2.5 / 11 / 21 min | 100.0% (99.6 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 450 | Saturday, 19.8 °C | 3.4 / 10 / 16 min | 100.0% of 566 | 2.9 / 12 / 21 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 450 | Sunday, 19.8 °C | 1.1 / 7 / 18 min | 100.0% of 463 | 1.0 / 6 / 18 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 400 | Saturday, 27.1 °C | 2.1 / 10 / 18 min | 100.0% of 541 | 3.2 / 13 / 23 min | 100.0% (99.6 to 100.0) | yes; 16 of 16 | `231f2e0e` |
| 10 | 116 | Saturday, -8 °C | 0.0 / 0 / 4 min | 100.0% of 268 | 0.5 / 4 / 17 min | 100.0% (99.6 to 100.0) | yes; 14 of 16 | `666e6c5a` |
| 10 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 2 min | 100.0% of 176 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03222382` |
| 10 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 190 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `526bc43a` |
| 10 | 450 | Saturday, 14 °C | 20.8 / 105 / 186 min | 79.6% of 589 | 17.1 / 83 / 121 min | 80.9% (74.2 to 90.6) | no; 0 of 16 | `229c00de` |
| 10 | 450 | Friday, 19.8 °C | 2.4 / 10 / 15 min | 100.0% of 546 | 1.6 / 9 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Saturday, 19.8 °C | 2.2 / 10 / 17 min | 100.0% of 558 | 2.9 / 12 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Friday, 19.8 °C | 8.0 / 36 / 55 min | 92.9% of 521 | 11.4 / 48 / 62 min | 86.1% (68.2 to 94.9) | no; 0 of 16 | `a7b423b7` |
| 10 | 450 | Wednesday, 19.8 °C | 0.7 / 5 / 14 min | 100.0% of 434 | 1.0 / 7 / 16 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f795ef5d` |
| 10 | 450 | Friday, 19.8 °C | 2.3 / 12 / 20 min | 100.0% of 549 | 1.9 / 10 / 18 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 450 | Saturday, 19.8 °C | 3.1 / 11 / 19 min | 100.0% of 567 | 3.6 / 13 / 23 min | 100.0% (99.7 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 400 | Saturday, 27.1 °C | 3.7 / 12 / 18 min | 100.0% of 523 | 3.9 / 15 / 26 min | 99.1% (87.3 to 100.0) | yes; 15 of 16 | `134975da` |
| 9 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 181 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `66293674` |
| 9 | 475 | Friday, 19.8 °C | 23.2 / 126 / 748 min | 82.2% of 534 | 43.4 / 284 / 742 min | 78.8% (74.5 to 81.5) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Saturday, 19.8 °C | 31.5 / 206 / 650 min | 80.3% of 559 | 38.5 / 254 / 661 min | 79.7% (77.0 to 81.9) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Friday, 19.8 °C | 22.8 / 143 / 529 min | 85.6% of 555 | 50.0 / 329 / 759 min | 78.2% (75.7 to 80.4) | no; 0 of 16 | `c9a67dcb` |
| 9 | 475 | Saturday, 19.8 °C | 31.1 / 232 / 483 min | 84.8% of 546 | 39.2 / 284 / 662 min | 80.7% (77.2 to 83.9) | no; 0 of 16 | `c9a67dcb` |
| 9 | 425 | Saturday, 27.1 °C | 40.7 / 263 / 811 min | 83.5% of 527 | 47.7 / 295 / 878 min | 79.2% (77.8 to 80.8) | no; 0 of 16 | `56c9f8fc` |
| 8 | 475 | Friday, 19.8 °C | 2.9 / 11 / 16 min | 100.0% of 537 | 1.0 / 7 / 16 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `ddd2edc1` |
| 8 | 425 | Saturday, 27.1 °C | 3.3 / 11 / 16 min | 100.0% of 571 | 2.1 / 10 / 19 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `5de93f0f` |
| 6 | 450 | Wednesday, 4.2 °C | 25.6 / 97 / 143 min | 73.3% of 555 | 11.0 / 43 / 104 min | 90.1% (78.8 to 99.7) | no; 4 of 16 | `47d83c15` |
| 6 | 550 | Saturday, 19.8 °C | 9.5 / 41 / 174 min | 94.5% of 578 | 10.5 / 31 / 111 min | 94.2% (80.0 to 99.5) | no; 9 of 16 | `cc74a87e` |
| 6 | 550 | Sunday, 19.8 °C | 2.6 / 11 / 20 min | 100.0% of 565 | 2.9 / 12 / 25 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `f70fb0ce` |
| 6 | 625 | Wednesday, 19.8 °C | 4.5 / 13 / 30 min | 100.0% of 586 | 5.0 / 16 / 63 min | 99.3% (97.7 to 100.0) | no; 16 of 16 | `5a9a42d6` |
| 6 | 625 | Wednesday, 19.8 °C | 4.2 / 12 / 23 min | 100.0% of 610 | 5.7 / 16 / 49 min | 98.9% (98.0 to 99.5) | yes; 16 of 16 | `9cd97ff3` |
| 6 | 600 | Wednesday, 27.1 °C | 4.7 / 13 / 34 min | 99.8% of 606 | 7.8 / 23 / 108 min | 97.6% (85.9 to 99.8) | yes; 15 of 16 | `3510b12e` |
| 5 | 450 | Wednesday, 4.2 °C | 6.3 / 41 / 87 min | 91.2% of 571 | 10.2 / 61 / 105 min | 87.8% (75.7 to 97.4) | no; 3 of 16 | `00867e5e` |
| 5 | 650 | Wednesday, 19.8 °C | 8.7 / 40 / 90 min | 91.3% of 575 | 21.1 / 84 / 247 min | 78.5% (61.0 to 87.2) | no; 0 of 16 | `2a3253e2` |
| 5 | 600 | Wednesday, 27.1 °C | 1.3 / 6 / 13 min | 100.0% of 597 | 5.1 / 22 / 139 min | 96.6% (93.3 to 99.2) | yes; 14 of 16 | `5dbe4dd4` |

The energy of the same days, for the days whose cars bring their own energy use and charging speed:

| cars | day | a car used: full twin / fast model | the fleet's battery at the end: full twin | fast model, and the least and the most of 16 | run |
|---|---|---|---|---|---|
| 116 | Saturday, -8 °C | 178.1 / 176.8 kWh | 71.1% | 73.0% (70.4 to 75.2) | `0da93ad7` |
| 116 | Saturday, -8 °C | 178.0 / 176.4 kWh | 70.8% | 72.2% (70.5 to 74.5) | `666e6c5a` |
| 116 | Saturday, 4.2 °C | 119.6 / 118.8 kWh | 62.3% | 59.9% (55.5 to 64.0) | `03222382` |
| 116 | Saturday, 4.2 °C | 118.8 / 119.0 kWh | 66.0% | 61.7% (58.4 to 64.5) | `3700a6c6` |
| 125 | Saturday, 4.2 °C | 119.6 / 119.7 kWh | 66.2% | 65.0% (61.9 to 70.1) | `526bc43a` |
| 125 | Saturday, 4.2 °C | 119.9 / 119.2 kWh | 64.6% | 63.7% (59.8 to 67.7) | `6bdcfd87` |
| 450 | Saturday, 14 °C | 91.1 / 91.7 kWh | 62.3% | 63.0% (60.2 to 64.7) | `229c00de` |
| 450 | Saturday, 14 °C | 91.5 / 92.0 kWh | 62.5% | 63.1% (61.3 to 64.1) | `6fff2050` |
| 450 | Friday, 19.8 °C | 83.5 / 83.8 kWh | 64.2% | 64.4% (63.2 to 66.1) | `03fa9600` |
| 450 | Saturday, 19.8 °C | 84.5 / 84.9 kWh | 65.2% | 64.0% (62.7 to 65.0) | `03fa9600` |
| 450 | Sunday, 19.8 °C | 64.8 / 64.4 kWh | 69.1% | 69.9% (68.5 to 72.2) | `03fa9600` |
| 450 | Wednesday, 19.8 °C | 67.8 / 68.2 kWh | 67.8% | 67.5% (66.1 to 69.1) | `076de5b0` |
| 450 | Friday, 19.8 °C | 83.6 / 83.8 kWh | 62.6% | 64.0% (63.0 to 65.7) | `591c3895` |
| 450 | Saturday, 19.8 °C | 84.4 / 84.9 kWh | 61.2% | 63.3% (62.4 to 65.4) | `591c3895` |
| 450 | Friday, 19.8 °C | 83.3 / 83.4 kWh | 65.3% | 66.2% (64.4 to 67.5) | `a7b423b7` |
| 450 | Friday, 19.8 °C | 83.5 / 83.5 kWh | 64.7% | 63.2% (61.9 to 64.5) | `ab689f59` |
| 450 | Friday, 19.8 °C | 83.8 / 84.2 kWh | 64.1% | 64.7% (63.0 to 66.1) | `c4933f1b` |
| 450 | Saturday, 19.8 °C | 85.1 / 85.2 kWh | 62.5% | 63.5% (62.1 to 64.9) | `c4933f1b` |
| 450 | Sunday, 19.8 °C | 65.1 / 64.8 kWh | 70.1% | 70.5% (68.6 to 71.4) | `c4933f1b` |
| 450 | Wednesday, 19.8 °C | 67.6 / 68.4 kWh | 68.7% | 69.5% (67.6 to 72.5) | `f795ef5d` |
| 450 | Friday, 19.8 °C | 84.1 / 84.2 kWh | 62.6% | 64.2% (62.3 to 65.9) | `f8d39310` |
| 450 | Saturday, 19.8 °C | 85.6 / 85.3 kWh | 62.2% | 63.7% (61.9 to 65.4) | `f8d39310` |
| 400 | Saturday, 27.1 °C | 89.1 / 89.5 kWh | 64.2% | 65.1% (63.5 to 67.1) | `134975da` |
| 400 | Saturday, 27.1 °C | 88.8 / 89.5 kWh | 64.1% | 65.3% (63.6 to 66.6) | `231f2e0e` |

## The full twin's days: mild week

Service bays, all these days together: 98.8% of the 84 jobs that came by themselves started within 30 minutes, the longest wait 40.0 minutes (108 jobs more were upkeep that started ahead of its day). The full twin played this size on 7 days. On the average of them, 77 of its 450 cars were out for more than 25 hours at one time, and 12 did not come to the depot in the 24 hours. The longest time out was 40.0 hours. A car keeps 5% of its battery for the gate, or more in the cold. 4 of the 3,557 visits came in with less than 5%, the emptiest with 3.6%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 450 | Wednesday | base | yes | 1.0 / 7.0 / 21.0 min | 100.0% of 445 | 1.0 / 21.0 min | 1.1 / 53.0 min | 100.0% of 10 | 0, 1, 0 | 6 / 10.1 | 99.9% | 92.9% | 19.2 | 30.6 MWh / 2.1 MW | 145.2 | 67.26 to 67.85% | `076de5b0` |
| 450 | Friday | base | yes | 1.6 / 9.0 / 13.0 min | 100.0% of 570 | 1.6 / 13.0 min | 0.9 / 13.2 min | 100.0% of 14 | 0, 0, 0 | 16 / 10.1 | 99.9% | 91.7% | 23.2 | 36.0 MWh / 2.1 MW | 181.8 | 67.45 to 64.19% | `03fa9600` |
| 450 | Saturday | base | yes | 3.6 / 12.0 / 24.0 min | 100.0% of 609 | 3.6 / 24.0 min | 0.7 / 7.0 min | 100.0% of 19 | 0, 0, 0 | 14 / 10.1 | 99.8% | 91.2% | 24.7 | 38.3 MWh / 2.4 MW | 183.2 | 64.19 to 65.15% | `03fa9600` |
| 450 | Sunday | base | yes | 0.7 / 6.0 / 11.0 min | 100.0% of 445 | 0.6 / 11.0 min | 0.6 / 8.0 min | 100.0% of 3 | 0, 0, 0 | 28 / 10.1 | 99.9% | 93.2% | 19.0 | 30.8 MWh / 2.3 MW | 138.3 | 65.15 to 69.08% | `03fa9600` |
| 450 | Friday | base | yes | 4.5 / 14.0 / 24.0 min | 100.0% of 558 | 4.5 / 24.0 min | 0.7 / 6.0 min | 91.7% of 12 | 0, 0, 1 | 10 / 10.1 | 99.9% | 91.3% | 23.6 | 36.8 MWh / 2.4 MW | 181.9 | 65.92 to 64.09% | `c4933f1b` |
| 450 | Saturday | base | yes | 3.4 / 10.0 / 16.0 min | 100.0% of 566 | 3.4 / 16.0 min | 0.5 / 4.2 min | 100.0% of 14 | 0, 0, 0 | 14 / 10.1 | 99.7% | 91.4% | 23.8 | 37.5 MWh / 2.4 MW | 184.0 | 64.09 to 62.46% | `c4933f1b` |
| 450 | Sunday | base | yes | 1.1 / 7.0 / 18.0 min | 100.0% of 463 | 1.0 / 15.0 min | 0.6 / 7.2 min | 100.0% of 12 | 0, 0, 0 | 22 / 10.1 | 99.9% | 92.9% | 20.1 | 32.5 MWh / 2.3 MW | 138.0 | 62.46 to 70.11% | `c4933f1b` |
| 450 | Friday | no planner: each car comes home near 10% battery, whatever the chargers do | no: charge, every job | 11.8 / 43.0 / 100.0 min | 88.2% of 527 | 11.8 / 100.0 min | 0.8 / 8.0 min | 92.9% of 14 | 62, 0, 1 | 15 / 10.1 | 99.9% | 91.2% | 22.5 | 36.2 MWh / 2.2 MW | 181.6 | 67.48 to 64.66% | `ab689f59` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 450 | Wednesday | 1.2 / 40.0 min | 99.6% | 88: 0 | 0.8 / 20.0 min | 19 (8) | 99.9% | 99.8% | 0.0 | 311 | `076de5b0` |
| 450 | Friday | 1.7 / 29.0 min | 100.0% | 69: 0 | 1.4 / 13.0 min | 22 (10) | 99.9% | 92.0% | 8.0 | 245 | `03fa9600` |
| 450 | Saturday | 3.6 / 24.0 min | 100.0% | 47: 0 | 3.0 / 13.0 min | 28 (14) | 99.8% | 88.4% | 11.0 | 243 | `03fa9600` |
| 450 | Sunday | 0.7 / 11.0 min | 100.0% | 90: 0 | 0.4 / 11.0 min | 12 (4) | 99.9% | 99.9% | 0.0 | 297 | `03fa9600` |
| 450 | Friday | 4.8 / 41.0 min | 99.5% | 115: 0 | 4.6 / 19.0 min | 20 (10) | 99.9% | 92.0% | 8.0 | 255 | `c4933f1b` |
| 450 | Saturday | 3.6 / 42.0 min | 99.6% | 63: 0 | 2.7 / 16.0 min | 25 (10) | 99.7% | 88.4% | 11.0 | 242 | `c4933f1b` |
| 450 | Sunday | 1.2 / 41.0 min | 99.6% | 100: 0 | 0.8 / 12.0 min | 22 (9) | 99.9% | 99.9% | 0.0 | 307 | `c4933f1b` |
| 450 | Friday | 11.8 / 100.0 min | 88.2% | 167: 0 | 12.6 / 100.0 min | 21 (9) | 99.9% | 92.1% | 8.0 | 258 | `ab689f59` |

## The full twin's days: July week

Service bays, all these days together: 100.0% of the 17 jobs that came by themselves started within 30 minutes, the longest wait 1.0 minutes (9 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. On that day 47 of its 400 cars were out for more than 25 hours at one time, and 4 did not come to the depot in the 24 hours. The longest time out was 34.1 hours. A car keeps 5% of its battery for the gate, or more in the cold. 1 of the 525 visits came in with less than 5%, the emptiest with 2.3%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 400 | Saturday | base | yes | 2.1 / 10.0 / 18.0 min | 100.0% of 541 | 2.1 / 17.0 min | 1.0 / 17.0 min | 100.0% of 17 | 0, 0, 0 | 9 / 9 | 99.2% | 90.8% | 22.8 | 35.3 MWh / 2.5 MW | 181.7 | 64.32 to 64.13% | `231f2e0e` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 400 | Saturday | 2.4 / 49.0 min | 99.4% | 53: 1 | 2.2 / 18.0 min | 16 (11) | 99.2% | 87.9% | 11.0 | 228 | `231f2e0e` |

## The full twin's days: January week

Service bays, all these days together: 100.0% of the 8 jobs that came by themselves started within 30 minutes, the longest wait 1.0 minutes (5 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. No car was out for more than 25 hours at one time, and each came to the depot in the 24 hours. The longest time out was 23.7 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 369 visits came in with less than 5%. 20 of the 282 calls for a charge alone came above 20% battery, the highest at 29.2%: cars with a small battery or a long way home, which need more of it to get there in the cold. None of them was called early.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | base | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 181 | 0.0 / 1.0 min | 0.6 / 4.2 min | 100.0% of 3 | 0, 0, 0 | 2 / 2.6 | 98.4% | 89.5% | 8.2 | 13.6 MWh / 1.2 MW | 180.8 | 66.88 to 66.0% | `3700a6c6` |
| 125 | Saturday | base | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 195 | 0.0 / 1.0 min | 0.5 / 1.0 min | 100.0% of 5 | 0, 0, 0 | 2 / 2.8 | 98.5% | 89.2% | 8.8 | 14.8 MWh / 1.5 MW | 182.4 | 65.87 to 64.59% | `6bdcfd87` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | 0.0 / 1.0 min | 100.0% | 31: 0 | 0.0 / 0.0 min | 6 (2) | 98.4% | 86.9% | 11.0 | 63 | `3700a6c6` |
| 125 | Saturday | 0.0 / 1.0 min | 100.0% | 33: 0 | 0.0 / 0.0 min | 7 (3) | 98.5% | 87.0% | 11.0 | 68 | `6bdcfd87` |

## Single days at another air, in the full twin

One day cannot judge a size, so none of these counts above. They test the fast model on the kind of day that decides a size. The fast model played each of them again from the same cars at 6 AM, 16 times with other chances.

Riders' hours are those from 8 AM to 10 PM. In brackets, on a day on which riders got less than 97% of them: what the same cars would give them in a depot with a charger for every car, by the fast model. The day is judged against that.

| cars | day | average air | holds in the full twin | charge wait: average / 95th / longest | within 30 | riders' hours met | battery | fast model: passes, average wait, within 30 (the least and the most of 16) | run |
|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday, January | -8 °C | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 280 | 93.7% (93.4%) | 69.06 to 71.06% | 14 of 16, 0.5 min, 100.0% (99.3 to 100.0) | `0da93ad7` |
| 450 | Saturday, mild | 14 °C, 11 mm of rain | no: charge | 7.1 / 40.0 / 133.0 min | 94.1% of 606 | 99.7% | 63.13 to 62.52% | 11 of 16, 5.4 min, 96.7% (89.8 to 100.0) | `6fff2050` |

## Many cars at once, by fleet size

At 5 PM on a mild Wednesday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, 24 days a line.
The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.

| cars in the fleet | 10 at once | 20 at once | 30 at once | 40 at once | 60 at once | 80 at once | the most at once with 95 in 100 within 30 minutes |
|---|---|---|---|---|---|---|---|
| 100 | 0.0 min, 100 | 0.1 min, 100 | 3.8 min, 99 | 10.8 min, 86 | 23.3 min, 58 | 46.4 min, 50 | **30** |
| 200 | 0.0 min, 100 | 0.4 min, 100 | 7.3 min, 94 | 15.6 min, 67 | 35.0 min, 41 | 52.2 min, 32 | **20** |
| 300 | 0.0 min, 100 | 2.5 min, 100 | 11.6 min, 85 | 21.7 min, 58 | 42.1 min, 36 | 64.2 min, 26 | **20** |
| 400 | 0.3 min, 100 | 4.2 min, 99 | 13.7 min, 80 | 24.0 min, 55 | 45.9 min, 35 | 66.8 min, 26 | **20** |
| 425 | 0.4 min, 100 | 5.5 min, 98 | 14.8 min, 77 | 26.3 min, 52 | 49.0 min, 33 | 69.9 min, 25 | **20** |
| 450 | 1.1 min, 100 | 7.3 min, 96 | 17.7 min, 71 | 28.8 min, 50 | 51.5 min, 32 | 72.5 min, 24 | **20** |
| 475 | 0.9 min, 100 | 7.8 min, 97 | 17.8 min, 69 | 28.8 min, 50 | 49.7 min, 33 | 71.6 min, 25 | **20** |
| 500 | 4.4 min, 100 | 12.5 min, 88 | 22.4 min, 65 | 33.8 min, 45 | 56.9 min, 28 | 78.5 min, 21 | **10** |

## Many cars at once, at any hour

The emptiest cars on the road are all called home in one minute, on top of the day's own calls. The most of them with 95 in 100 on a charger within 30 minutes of the gate, and in brackets within 10 minutes. The fast model, 24 days a number; the numbers tried are 5, 10, 15, 20, 25, 30, 40, 50, 60, 80. 0 means fewer than 5. A day begins at 6 AM, so 12 AM and 3 AM are the night after it.

| cars in the fleet | day | 12 AM | 3 AM | 6 AM | 9 AM | 12 PM | 3 PM | 6 PM | 9 PM | at any hour |
|---|---|---|---|---|---|---|---|---|---|---|
| 300 | Wednesday | 20 (15) | 25 (20) | 25 (20) | 20 (15) | 20 (15) | 20 (15) | 25 (15) | 20 (10) | **20** (10), 7 in 100 of the fleet |
| 300 | Saturday | 15 (5) | 20 (15) | 25 (20) | 15 (5) | 20 (10) | 20 (15) | 20 (15) | 15 (5) | **15** (5), 5 in 100 of the fleet |
| 400 | Wednesday | 20 (10) | 25 (20) | 20 (15) | 15 (5) | 15 (5) | 15 (5) | 20 (15) | 20 (10) | **15** (5), 4 in 100 of the fleet |
| 400 | Saturday | 10 (0) | 20 (10) | 20 (15) | 10 (0) | 15 (5) | 10 (0) | 10 (0) | 15 (0) | **10** (0), 2 in 100 of the fleet |
| 450 | Wednesday | 15 (10) | 25 (20) | 15 (10) | 15 (5) | 15 (0) | 15 (5) | 20 (10) | 20 (10) | **15** (0), 3 in 100 of the fleet |
| 450 | Saturday | 10 (0) | 10 (0) | 15 (10) | 10 (0) | 10 (0) | 10 (0) | 5 (0) | 10 (0) | **5** (0), 1 in 100 of the fleet |

## When something breaks, by fleet size

A mild day with a failure at 5 PM. The fast model, 24 days a line: how many in 100 of the day's charges start within 30 minutes, the longest wait of the average day, and how many days pass. The full twin played one with 450 cars: 100 in 100 within 30 minutes and 21 minutes at most (see "A transformer fails"). The fast model has 100.0 and 19 minutes for 450 cars. The two do not break the same: the fast model takes away the 5 chargers of a transformer, and the full twin's failure stopped 5 that worked and left about 24 of 30.

| cars in the fleet | one transformer out for 4 hours, on a Wednesday | every charger out for 1 hour, on a Wednesday | one transformer out for 4 hours, on a Saturday | every charger out for 1 hour, on a Saturday |
|---|---|---|---|---|
| 200 | 100.0, 1 min, 24 | 93.0, 57 min, 1 | 100.0, 2 min, 24 | 95.9, 57 min, 20 |
| 300 | 100.0, 2 min, 24 | 93.5, 57 min, 1 | 100.0, 16 min, 24 | 95.1, 57 min, 13 |
| 350 | 100.0, 4 min, 24 | 93.6, 58 min, 1 | 100.0, 19 min, 24 | 94.3, 58 min, 9 |
| 400 | 100.0, 11 min, 24 | 93.9, 57 min, 3 | 99.9, 29 min, 24 | 93.3, 65 min, 2 |
| 425 | 100.0, 16 min, 24 | 94.4, 57 min, 7 | 99.7, 35 min, 24 | 92.8, 67 min, 0 |
| 450 | 100.0, 19 min, 24 | 93.5, 58 min, 3 | 99.4, 42 min, 24 | 92.0, 79 min, 0 |
| 475 | 100.0, 22 min, 24 | 93.4, 58 min, 5 | 95.7, 105 min, 19 | 86.0, 118 min, 0 |
| 500 | 99.9, 26 min, 24 | 92.8, 61 min, 3 | 83.6, 135 min, 3 | 73.0, 135 min, 0 |
| **the largest fleet that still holds on that day** | **500**, the largest tried | **under 200** | **450** | **under 200** |

## Many cars at once, in the full twin

The same at 5 PM on a mild Wednesday of the full twin (2026-09-16), one day for each number of cars. 

| rules | fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |
|---|---|---|---|---|---|---|---|---|
| 11 | 450 | 20 | 18.1% | 9.6 / 27.0 / 27.0 min | 100.0% | 26.0 min | none did | `76d9d458` |
| 11 | 450 | 40 | 22.1% | 29.8 / 63.0 / 66.0 min | 47.5% | 66.0 min | 142 | `76d9d458` |
| 11 | 450 | 60 | 25.6% | 53.6 / 106.0 / 108.0 min | 28.3% | 105.0 min | 192 | `76d9d458` |

## A transformer fails

The same day of the full twin twice, with and without the failure. 

| rules | fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |
|---|---|---|---|---|---|---|---|---|
| 11 | 450 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 24 of 30 work | with it | 1.9 / 21.0 min | 100.0% | 0 | 99.9% | `76d9d458` |
| 11 | 450 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 24 of 30 work | without it | 1.0 / 21.0 min | 100.0% | 0 | 99.9% | `76d9d458` |

## What these days stand on

- Each car drives about 143 miles on a midweek day and about 180 on a Saturday. Over the week that is about 150 miles a day, and 154 with the drives home. A car then uses 0.47 kWh a mile in all, with its computer and its cabin.
- At the busiest hour of a midweek day, riders ask for 90% of the fleet. The hours follow a month of real trips in Chicago.
- On Friday and Saturday evenings riders ask for more cars than there are. What they ask above 90% of the fleet does not count.
- The fleet has the live twin's mix of cars. No operator has this exact mix. The top charging speed of 2 car models is an assumption.
- A car that only needs a charge comes home near 10% battery. OTTO-Q calls many of these cars early, at 20% or less, before the chargers fill up. With 450 cars that is 6 in 10 over a week, and 8 in 10 on a Friday or Saturday. Today's software does not do this yet.
- A car also comes home when its sensors are dirty, when a rider or the cabin camera reports a mess, or with a fault. That can be at any battery, and the car charges on the same visit.
- The twin calls a car for a sensor clean at 35% dirt. Before a rush for the chargers, a car can come at 25% dirt. With 450 cars that is about 143 visits a day. So each car comes for a clean about once in 3 days. Each visit cleans the sensors.
- Rain does not dirty the sensors in these days. The twin has a rule for that, but an error in its program stops it. If rain sends cars home, a wet day holds far fewer cars.
- In cold air a car comes home a little earlier, so that it can stand 90 minutes in traffic. After 48 hours OTTO-Q calls a car in any case.
- A car is at most 5 km from the depot when OTTO-Q calls it.
- On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.
- OTTO-Q knows how many minutes each drive home takes, except for those delays.
- The drive home comes before the 30 minutes. It takes 24 minutes on average, and 8 to 49 for 90 of 100 cars.
- A wait ends when the car has its charger. The robot then needs 2 minutes to connect it.
- Time in a wash bay or a service bay before a charge is not a wait for a charger.
- Each car charges to 100%.
- Each battery holds as much as a new one. In the fast model a mild week holds 425 cars with 4% less, and 400 with 10% less.
- Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.
- The computer and the sensors of a car use 1 kW. A parked car in the city uses 0.5 kW. A car in the depot is switched off.
- To heat or cool a car takes 0.5 kW. Each degree Celsius below 17 °C or above 27 °C takes 0.15 kW more.
- A robot connects the charger and cleans the cabin at the charger. The robots do not break down.
- A car is washed about every third day, on a visit that it makes anyway. A wash takes 6.5 minutes. If a wash comes due while the car is out, the car gets it on its next visit. That time does not count as a wait. Counted from the minute it falls due, 51 of 100 washes start within 30 minutes.
- A charger gives up to 350 kW. The site has power for every charger at full speed, and the chargers lose no energy.
- Each charger breaks down about once in 2 days. So 1 or 2 of the 30 are out at a time. Half of the repairs take less than 1 hour, and 1 in 20 takes more than 7 hours.
- At night riders need few cars, and most cars park away from the depot. The depot has places for 131 cars.
- In the fast model each day has its own weather. The full twin's days that count for a size are dry, with the average air of their season.
- Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. Today's software does not do this yet.
- About 1 car in 100 breaks down each day, and about 1 in 700 has a collision. Each goes to a service bay before it works again. A car that has to be towed after a collision works no more in the full twin. The first rate is an assumption.
- Each fault calls its car home at once, and no car leaves the depot with one. On the full twin's days each car had a fault about once in 3 weeks, with the breakdowns. Nobody publishes a real rate.
- About half of the faults end at the charger: the robot cleans a lens, the system starts again, or a technician looks at the car. The others need a service bay.
- A message is not a fault, for example a software update that waits. It calls no car home. Its work is done on the next visit.
- Riders report 3 of 100 cars a day as dirty, and the cabin camera finds as many more. Each of these cars comes home at once. Both rates are assumptions.
- A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. 1 car in 5 also gets new brakes then, for 90 minutes more. A service bay needs 3 minutes to change cars.
- Technicians and parts are there day and night.
- The time for a car to send its driving data is not in these days.
- A car that leaves can take a rider at once. The minutes of the drive back to the riders do not count. With 11 to 12 minutes for it after each visit, and no delays, the most is 425 cars.
- Cars never block one another inside the depot, and there is no line at the gate itself.

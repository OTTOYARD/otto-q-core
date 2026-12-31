# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays

Simulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.
The standard is 30 minutes at most for a charge or a service to start. A wait for a charger counts from the minute the car could first have had one: at the gate, or, if it had
to stand parked in the city at its calling line first or drove on with sensors that were due for a clean, from there. The drive home comes before that and is not in the 30 minutes:
25 minutes on average, and 9 to 50 for 90 of 100 cars. A wash is timed from the minute the car is at the depot and free for it. One that falls due on the road waits for the car's next visit (timed
from the minute it fell due, 50 of 100 start within 30 minutes).

One fleet works every day of the week, so a size holds in a season when it passes three tests:

1. The fast model, 48 weeks or more (runs of 12 weeks without a break): each day of the week holds at least 95 times in 100. A day holds when at least 95% of its charges
   and of its washes start within 30 minutes, riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM, and no car runs flat. What riders ask for is counted
   up to 90% of the fleet at one time. Where the same cars would give them less even in a depot with a charger for every car (a cold day, thirsty cars), it is 97% of that.
2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car is left at the gate, leaves short or with
   work open.
3. The two service bays, by a calculation of 2,000 days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes.

## The largest fleet, by season

| season | average air | largest fleet that holds | days it holds in the fast model | charges within 30 min in the fast model | charge wait in the fast model: average / 95 of 100 / longest, each on an average day; the longest on any day | days in the full twin (listed below) | fewer than one car a day over 30 min up to (fast model and bay calculation) | the next size |
|---|---|---|---|---|---|---|---|---|
| mild week | 20 °C | **450** | 998 of 1008 | 99.8% | 1.4 / 6 / 18 min; 207 min | 5 | 425 | 475: in the fast model it holds on 125 of 144 Saturdays |
| July week | 27.1 °C | **400** | 1004 of 1008 | 99.92% | 1.2 / 5 / 14 min; 84 min | 1 | 400 | 425: in the fast model it holds on 129 of 144 Saturdays |
| January week | 4.2 °C | **125** | 990 of 1008 | 99.68% | 0.3 / 1 / 3 min; 159 min | 1 | 125 | 150: in the fast model it holds on 129 of 144 Fridays |

Cars that ran flat, on all of these days of the fast model together: 5 in a mild week with 450 cars, 1 in a July week with 400 cars, 21 in a January week with 125 cars. Each such day counts as a day that does not hold.

In a January week with 125 cars riders got less than 97% of the hours they ask for on 107 of the 1,008 days. On those days the same cars would give no more in a depot with a charger for each of them, so the depot is judged against that.

## How near the mark 450 cars stand

In the fast model a size at an edge is judged on 144 weeks. 450 cars hold on 137 of those 144 Saturdays, the least that passes. So the sizes at the edge were played on every mild week that was drawn to judge them: those 144, 192 more, 96 that an independent reviewer drew after that, and 240 that a second one fixed before the first of them was played. Saturday is the day that decides. How many of them hold:

| cars | the 144 weeks that judge | 192 more weeks | 96 weeks of a first reviewer | 240 weeks of a second reviewer | all 672 weeks |
|---|---|---|---|---|---|
| 425 | 144 | 183 | 95 | 235 | 657: 97.8 in 100 |
| **450** | 137 | 183 | 90 | 233 | 643: 95.7 in 100 |
| 475 | 125 | 170 | 82 | 201 | 578: 86.0 in 100 |

The mark is 95 in 100. With 450 cars about 1 Saturday in 23 misses it: **450 is the edge itself**, and 425 cars hold with some room (1 in 45 misses). None of this counts the minutes of the drive back to the riders. With 11 to 12 minutes for it after each visit, and no delays on it, the most is **425** cars in the fast model. On the 29 Saturdays that 450 cars missed, 77.4 to 94.6 in 100 charges started within 30 minutes, 32 to 134 cars waited longer, and the longest wait of the day was 97 to 207 minutes. 26 of those 29 days had 12 to 17 °C outside: a cool day on which the cabins need heat, and the chargers have no hours left for it. The full twin played one such Saturday, at 14 °C with 450 cars: 79.6% of its 589 charges started within 30 minutes, and the longest wait was 186 minutes. It was a wet day too: 11 mm of rain, and 27 in 100 drives home came late, where a dry day has 18. From the same cars at 6 AM the fast model misses the mark in 16 of 16 plays, and in 16 of 16 with the delays of a dry day.

**January is the least sure size.** Its coldest days set it, and the full twin has played one with 116 cars at -8 °C (100% of the charges within 30 minutes, the longest wait 4). Its January day with 125 cars had the average air, 4.2 °C, and 9 of the 30 chargers were at work on average. Between 8 PM and 1 AM riders were up to 7 in 100 short of cars in an hour, though no car waited more than 2 minutes for a charger: too many were in to charge, which a larger depot does not change. On the day at -8 °C riders got 93.7% of the car-hours they ask for from 8 AM to 10 PM. With a charger for every car the same cars would give them 93.4% (the fast model). So the cold takes those hours, not the depot. Between 8 PM and 1 AM up to 22 in 100 of the cars that riders ask for were missing in an hour. In that cold 62 in 100 calls for a charge came above 20% battery, the highest at 44%, so that no car runs flat in traffic, and 2 cars still reached the gate with less than 5%.

## What a weekend takes out of the batteries, and what Sunday gives back

The battery of the whole fleet at 6 AM, in percent of all that it can hold, on the weekends of the full twin. A single day passes only if the fleet ends it with about as much as it began. In a real week a Friday and a Saturday may take more, because lighter days follow, so no row here was failed for its battery. The fast model plays that for 12 weeks without a break.

| cars | run | Friday 6 AM | Saturday 6 AM | Sunday 6 AM | Monday 6 AM |
|---|---|---|---|---|---|
| 450 | `591c3895` | 65.5% | 62.6% | 61.2% | 67.3% |
| 450 | `f8d39310` | 66.2% | 62.6% | 62.2% | 68.0% |

On a Sunday riders ask for fewer cars than there are, so the chargers catch up. On these Sundays 468 and 451 charges waited 2.7 and 1.4 minutes on average and 17 at most. The washes and the service bays of that day cannot be judged: the computer stopped two hours of the clock before its end, and the lab's notes of when each job fell due were lost (`sundays.json`). So the Sunday counts for the batteries only.

## How long cars wait, by the size of the fleet

The fast model, the average day of a season. `Hours of work` are the hours that all cars together drive for riders in a day, and the last column is what they would earn at $16 to $24 an hour: an estimate from one operator's public figures (`db/migrations/0569`), before any cost, and not a result of the simulation. More cars work more hours also past the size that holds: the 30 minutes set the size, not the income.

**mild week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 200 | 0.0 min | 0 min | 1 min | 10 min | 100% | 199 | 2,860 | $46,000 to $69,000 |
| 300 | 0.1 min | 0 min | 4 min | 23 min | 100% | 299 | 4,299 | $69,000 to $103,000 |
| 350 | 0.1 min | 1 min | 6 min | 27 min | 100% | 343 | 5,022 | $80,000 to $121,000 |
| 400 | 0.5 min | 3 min | 10 min | 39 min | 98% | 406 | 5,744 | $92,000 to $138,000 |
| 425 | 0.9 min | 4 min | 14 min | 130 min | 97% | 436 | 6,103 | $98,000 to $146,000 |
| **450** | 1.4 min | 6 min | 18 min | 207 min | 94% | 460 | 6,466 | $103,000 to $155,000 |
| 475 | 2.2 min | 9 min | 25 min | 262 min | 84% | 485 | 6,826 | $109,000 to $164,000 |
| 500 | 4.2 min | 17 min | 48 min | 292 min | 65% | 516 | 7,190 | $115,000 to $173,000 |
| 525 | 14.0 min | 50 min | 94 min | 326 min | 46% | 535 | 7,544 | $121,000 to $181,000 |
| 550 | 29.1 min | 80 min | 118 min | 375 min | 40% | 555 | 7,887 | $126,000 to $189,000 |
| 600 | 79.6 min | 158 min | 219 min | 514 min | 11% | 581 | 8,484 | $136,000 to $204,000 |

**July week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 300 | 0.1 min | 0 min | 5 min | 23 min | 100% | 310 | 4,296 | $69,000 to $103,000 |
| 350 | 0.2 min | 1 min | 7 min | 28 min | 100% | 357 | 5,019 | $80,000 to $120,000 |
| 375 | 0.5 min | 3 min | 10 min | 58 min | 100% | 391 | 5,378 | $86,000 to $129,000 |
| **400** | 1.2 min | 5 min | 14 min | 84 min | 97% | 428 | 5,740 | $92,000 to $138,000 |
| 425 | 1.9 min | 8 min | 21 min | 196 min | 90% | 457 | 6,103 | $98,000 to $146,000 |
| 450 | 3.3 min | 13 min | 32 min | 263 min | 78% | 481 | 6,466 | $103,000 to $155,000 |
| 475 | 4.8 min | 18 min | 45 min | 212 min | 65% | 499 | 6,826 | $109,000 to $164,000 |
| 500 | 13.0 min | 44 min | 87 min | 282 min | 41% | 530 | 7,175 | $115,000 to $172,000 |

**January week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 75 | 0.0 min | 0 min | 0 min | 27 min | 100% | 97 | 1,056 | $17,000 to $25,000 |
| 100 | 0.0 min | 0 min | 1 min | 45 min | 99% | 130 | 1,413 | $23,000 to $34,000 |
| 116 | 0.2 min | 1 min | 2 min | 144 min | 98% | 151 | 1,640 | $26,000 to $39,000 |
| **125** | 0.3 min | 1 min | 3 min | 159 min | 98% | 162 | 1,768 | $28,000 to $42,000 |
| 150 | 1.3 min | 4 min | 7 min | 251 min | 94% | 205 | 2,122 | $34,000 to $51,000 |
| 200 | 9.2 min | 24 min | 38 min | 605 min | 76% | 281 | 2,822 | $45,000 to $68,000 |
| 250 | 21.9 min | 51 min | 75 min | 792 min | 66% | 337 | 3,522 | $56,000 to $85,000 |
| 300 | 58.9 min | 114 min | 148 min | 949 min | 51% | 405 | 4,149 | $66,000 to $100,000 |
| 350 | 99.1 min | 167 min | 199 min | 1257 min | 45% | 443 | 4,746 | $76,000 to $114,000 |
| 400 | 172.2 min | 262 min | 301 min | 1451 min | 28% | 487 | 5,168 | $83,000 to $124,000 |

## Each day of the week, fast model

How many of that day hold, the average wait for a charger, and how many in 100 charges start within 30 minutes. A size has 48 weeks, and 144 where the last column says 1,008 days.

**mild week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 200 | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.0 min, 100.00% |
| 300 | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.1 min, 100.00% |
| 350 | 48, 0.1 min, 100.00% | 48, 0.0 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.1 min, 100.00% | 336 of 336, 0.1 min, 100.00% |
| 400 | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.8 min, 100.00% | 48, 1.4 min, 99.98% | 48, 0.2 min, 100.00% | 336 of 336, 0.5 min, 100.00% |
| 425 | 144, 0.1 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.5 min, 100.00% | 144, 1.4 min, 99.99% | 144, 2.3 min, 99.85% | 144, 0.3 min, 99.99% | 1,008 of 1,008, 0.9 min, 99.97% |
| **450** | 144, 0.2 min, 100.00% | 144, 0.4 min, 100.00% | 144, 0.6 min, 100.00% | 144, 0.8 min, 100.00% | 142, 2.3 min, 99.89% | 137, 3.9 min, 99.12% | 143, 0.7 min, 99.83% | 998 of 1,008, 1.4 min, 99.80% |
| 475 | 144, 0.2 min, 100.00% | 143, 0.7 min, 99.97% | 143, 0.9 min, 99.95% | 144, 1.6 min, 99.97% | 137, 3.6 min, 99.28% | 125, 5.7 min, 97.73% | 141, 1.1 min, 99.71% | 977 of 1,008, 2.2 min, 99.43% |
| 500 | 48, 0.3 min, 100.00% | 47, 1.6 min, 99.43% | 47, 2.0 min, 99.46% | 45, 2.9 min, 99.31% | 35, 7.6 min, 95.08% | 28, 9.4 min, 93.58% | 44, 2.8 min, 98.59% | 294 of 336, 4.2 min, 97.66% |
| 525 | 48, 0.7 min, 100.00% | 47, 2.8 min, 99.29% | 47, 3.4 min, 99.30% | 39, 5.5 min, 97.74% | 4, 18.9 min, 82.32% | 2, 35.3 min, 71.14% | 10, 24.9 min, 73.47% | 197 of 336, 14.0 min, 88.34% |
| 550 | 48, 1.5 min, 99.94% | 47, 3.9 min, 99.12% | 45, 4.7 min, 98.58% | 35, 9.1 min, 94.24% | 0, 29.4 min, 74.92% | 0, 71.6 min, 41.07% | 0, 77.0 min, 27.12% | 175 of 336, 29.1 min, 75.75% |
| 600 | 17, 29.5 min, 67.13% | 41, 6.9 min, 97.01% | 30, 14.1 min, 92.80% | 0, 32.4 min, 76.07% | 0, 77.4 min, 52.23% | 0, 186.4 min, 5.66% | 0, 214.2 min, 5.84% | 88 of 336, 79.6 min, 56.68% |

**July week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 300 | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.2 min, 100.00% | 48, 0.0 min, 100.00% | 336 of 336, 0.1 min, 100.00% |
| 350 | 48, 0.1 min, 100.00% | 47, 0.1 min, 100.00% | 48, 0.1 min, 100.00% | 48, 0.3 min, 100.00% | 48, 0.4 min, 100.00% | 48, 0.5 min, 100.00% | 48, 0.1 min, 100.00% | 335 of 336, 0.2 min, 100.00% |
| 375 | 144, 0.1 min, 100.00% | 144, 0.2 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.5 min, 100.00% | 143, 0.8 min, 100.00% | 144, 1.1 min, 99.99% | 144, 0.3 min, 100.00% | 1,007 of 1,008, 0.5 min, 100.00% |
| **400** | 144, 0.2 min, 100.00% | 143, 0.5 min, 99.81% | 143, 0.7 min, 99.90% | 143, 1.1 min, 99.94% | 144, 1.8 min, 99.96% | 143, 2.5 min, 99.87% | 144, 0.5 min, 100.00% | 1,004 of 1,008, 1.2 min, 99.92% |
| 425 | 144, 0.3 min, 100.00% | 143, 0.8 min, 99.95% | 143, 1.1 min, 99.87% | 141, 1.8 min, 99.66% | 140, 2.8 min, 99.40% | 129, 4.6 min, 98.25% | 143, 0.9 min, 99.95% | 983 of 1,008, 1.9 min, 99.52% |
| 450 | 144, 0.5 min, 99.98% | 143, 1.6 min, 99.71% | 141, 1.7 min, 99.80% | 135, 2.7 min, 99.04% | 127, 4.9 min, 97.54% | 100, 8.2 min, 94.46% | 144, 1.4 min, 99.72% | 934 of 1,008, 3.3 min, 98.40% |
| 475 | 48, 1.0 min, 99.98% | 47, 1.9 min, 99.65% | 46, 2.6 min, 99.00% | 39, 4.8 min, 97.11% | 36, 7.4 min, 94.94% | 25, 10.8 min, 90.75% | 44, 2.5 min, 99.02% | 285 of 336, 4.8 min, 96.87% |
| 500 | 47, 1.7 min, 99.40% | 44, 3.4 min, 98.41% | 43, 5.4 min, 97.10% | 33, 10.1 min, 92.48% | 15, 18.4 min, 84.14% | 5, 29.4 min, 74.89% | 27, 16.8 min, 83.46% | 214 of 336, 13.0 min, 89.28% |

**January week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 75 | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 1,004 of 1,008, 0.0 min, 100.00% |
| 100 | 144, 0.0 min, 100.00% | 144, 0.0 min, 99.98% | 144, 0.0 min, 99.98% | 144, 0.1 min, 99.99% | 142, 0.0 min, 100.00% | 144, 0.1 min, 99.99% | 143, 0.0 min, 99.98% | 1,005 of 1,008, 0.0 min, 99.99% |
| 116 | 140, 0.2 min, 99.79% | 144, 0.1 min, 100.00% | 141, 0.1 min, 99.85% | 142, 0.2 min, 99.71% | 140, 0.4 min, 99.43% | 141, 0.3 min, 99.67% | 143, 0.1 min, 99.89% | 991 of 1,008, 0.2 min, 99.74% |
| **125** | 142, 0.4 min, 99.70% | 142, 0.1 min, 99.99% | 142, 0.2 min, 99.64% | 140, 0.3 min, 99.62% | 139, 0.5 min, 99.54% | 142, 0.3 min, 99.63% | 143, 0.3 min, 99.71% | 990 of 1,008, 0.3 min, 99.68% |
| 150 | 142, 0.9 min, 99.36% | 137, 0.6 min, 99.21% | 139, 0.8 min, 98.97% | 140, 1.1 min, 99.02% | 129, 2.9 min, 97.46% | 136, 1.4 min, 98.58% | 138, 1.2 min, 98.90% | 961 of 1,008, 1.3 min, 98.73% |
| 200 | 42, 11.7 min, 94.69% | 42, 6.7 min, 94.52% | 42, 4.1 min, 96.25% | 43, 3.2 min, 97.05% | 36, 12.6 min, 90.57% | 35, 12.2 min, 90.07% | 38, 12.5 min, 92.41% | 278 of 336, 9.2 min, 93.42% |
| 250 | 40, 19.5 min, 92.75% | 42, 16.7 min, 91.49% | 38, 15.1 min, 91.22% | 37, 10.1 min, 93.10% | 26, 25.2 min, 84.58% | 29, 32.3 min, 81.50% | 31, 30.6 min, 84.59% | 243 of 336, 21.9 min, 88.02% |
| 300 | 33, 50.6 min, 82.26% | 39, 44.3 min, 84.38% | 36, 43.8 min, 81.30% | 31, 38.1 min, 77.62% | 20, 66.5 min, 68.92% | 11, 83.7 min, 57.27% | 18, 78.2 min, 66.18% | 188 of 336, 58.9 min, 73.15% |
| 350 | 32, 97.6 min, 69.62% | 37, 70.8 min, 79.94% | 35, 74.2 min, 75.32% | 28, 70.7 min, 71.84% | 15, 106.5 min, 57.38% | 10, 138.5 min, 43.92% | 16, 128.9 min, 53.64% | 173 of 336, 99.1 min, 63.76% |
| 400 | 20, 171.9 min, 53.43% | 29, 118.8 min, 70.41% | 25, 122.3 min, 67.18% | 17, 127.0 min, 59.84% | 11, 194.3 min, 39.91% | 6, 238.1 min, 31.19% | 10, 227.8 min, 36.11% | 118 of 336, 172.2 min, 50.67% |

## A whole year

18 Nashville years in the fast model, each 365 days without a break: each day has its own cold, heat and rain, and the riders of its day of the week. Rain makes the drives home later here, but it sends no car home for a sensor clean. All days count together here, not each day of the week by itself as for the sizes above.

| cars | 200 | 250 | 275 | 300 | 350 | 400 | 425 | 450 | 475 | 500 | 550 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| days that hold | 98.0% | 96.6% | 94.7% | 91.7% | 89.5% | 81.2% | 76.0% | 71.8% | 66.1% | 52.5% | 26.2% |
| charges that start within 30 minutes | 99.27% | 98.43% | 97.25% | 95.54% | 93.34% | 87.39% | 83.90% | 81.23% | 77.68% | 70.70% | 49.05% |
| average wait, minutes | 1.0 | 2.4 | 4.5 | 8.0 | 14.0 | 31.2 | 43.1 | 54.5 | 68.5 | 92.8 | 167.6 |
| longest run of days that do not hold | 7 | 12 | 13 | 22 | 20 | 33 | 34 | 34 | 50 | 65 | 91 |
| the weakest day of the week, days that hold | Fri 97.4% | Sat 93.6% | Sat 88.6% | Sat 81.4% | Sat 76.7% | Sat 66.9% | Sat 59.5% | Sat 51.6% | Sat 42.0% | Sat 20.1% | Sat 0.0% |
| cars that ran flat, a year | 8 | 10 | 15 | 15 | 20 | 23 | 25 | 25 | 26 | 32 | 35 |
| days that hold if a cabin takes the heat measured on two standing cars, 0.10 kW a degree and not 0.15 |  |  | 97.6% |  | 94.5% |  | 83.8% | 80.0% |  |  |  |

By month, the share of days that hold:

| cars | Jan | Feb | Mar | Apr | May | Jun | Jul | Aug | Sep | Oct | Nov | Dec |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 200 | 87.5% | 93.5% | 99.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.8% | 95.9% |
| 250 | 78.3% | 90.7% | 99.1% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 98.3% | 92.1% |
| 275 | 72.2% | 84.1% | 96.4% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 95.7% | 86.9% |
| 300 | 63.6% | 76.6% | 92.5% | 99.8% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.6% | 92.4% | 75.6% |
| 350 | 58.1% | 69.6% | 87.8% | 99.3% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.5% | 87.4% | 70.8% |
| 400 | 39.2% | 48.0% | 73.3% | 96.5% | 99.5% | 99.8% | 99.3% | 99.5% | 100.0% | 96.8% | 73.0% | 47.7% |
| 425 | 30.1% | 38.5% | 63.3% | 90.9% | 98.7% | 99.4% | 96.8% | 98.6% | 100.0% | 94.3% | 61.7% | 38.2% |
| 450 | 25.1% | 30.6% | 55.2% | 85.6% | 97.8% | 97.4% | 95.3% | 95.3% | 99.6% | 91.8% | 54.1% | 30.8% |
| 475 | 20.3% | 23.6% | 46.2% | 78.7% | 95.3% | 95.0% | 88.5% | 87.6% | 97.4% | 88.2% | 46.5% | 22.9% |
| 500 | 12.0% | 13.9% | 30.3% | 63.0% | 84.2% | 77.6% | 67.4% | 70.4% | 85.4% | 74.2% | 34.4% | 14.9% |
| 550 | 2.7% | 3.4% | 12.2% | 34.6% | 51.6% | 40.9% | 29.2% | 33.3% | 44.4% | 44.8% | 12.6% | 3.8% |

## How early may a car be called home?

The sizes at the edge in a mild week, 144 weeks each in the fast model, the same weeks for every line. A car that only needs a charge is called before it is near 10% only when OTTO-Q sees that the chargers will be full later. The lines differ in the most battery at which it may be called early for a charge. Three lines change one thing more. A car whose sensors are due comes at once in every line. A size holds when its weakest day of the week holds 137 of 144 times.

| called early at most at | half of the cars are called under | 425 cars: the weakest day of the week, all days, average wait | 450 cars: the weakest day of the week, all days, average wait | 475 cars: the weakest day of the week, all days, average wait | the answer |
|---|---|---|---|---|---|
| 20% | 18% | holds: Friday 144 of 144, 100.0% of all days, 0.9 min | holds: Saturday 137 of 144, 99.0% of all days, 1.4 min | no: Saturday 125 of 144, 96.9% of all days, 2.2 min | **450** |
| never | 12% | no: Saturday 64 of 144, 83.6% of all days, 4.0 min | no: Saturday 52 of 144, 76.2% of all days, 5.7 min | no: Saturday 13 of 144, 67.5% of all days, 8.3 min | **275** |
| 15% | 15% | no: Saturday 134 of 144, 98.3% of all days, 1.0 min | holds: Saturday 137 of 144, 98.5% of all days, 1.5 min | no: Saturday 109 of 144, 93.8% of all days, 2.7 min | **400** |
| 25% | 18% | holds: Friday 143 of 144, 99.9% of all days, 1.0 min | holds: Saturday 140 of 144, 99.5% of all days, 1.6 min | no: Saturday 129 of 144, 97.6% of all days, 2.4 min | **450** |
| 35% | 18% | holds: Saturday 143 of 144, 99.9% of all days, 1.1 min | holds: Saturday 138 of 144, 99.2% of all days, 1.6 min | no: Saturday 124 of 144, 97.5% of all days, 2.4 min | **450** |
| 25%, and up to an hour early whenever a charger is open | 20% | holds: Friday 144 of 144, 100.0% of all days, 0.9 min | holds: Saturday 141 of 144, 99.6% of all days, 1.4 min | no: Saturday 130 of 144, 98.0% of all days, 2.1 min | **450** |
| 20%, and a check of each car once in 24 hours | 19% | holds: Saturday 142 of 144, 99.8% of all days, 1.0 min | holds: Saturday 138 of 144, 99.0% of all days, 1.7 min | no: Saturday 129 of 144, 98.1% of all days, 2.5 min | **450** |
| 20%, and no car early for a sensor clean | 17% | no: Saturday 132 of 144, 98.0% of all days, 1.4 min | no: Saturday 122 of 144, 96.1% of all days, 2.1 min | no: Saturday 96 of 144, 91.7% of all days, 3.1 min | **375** |

The answer of a line is the largest size with every smaller size of the line holding too. The lines that fail at 425 cars were played with smaller fleets as well. Called early at 15% at most, 450 cars pass and 425 do not: so near the edge that is chance, and the answer is 400.

## How close the edge is

The sizes at the edge in a mild week, 144 weeks each in the fast model, the same weeks for every line, and only the charge changes. In the full twin each car has its own charging speed and uses its own share of energy. A size holds when its weakest day of the week holds 137 of 144 times: that day stands beside the answer.

| what changes | 400 cars | 425 cars | 450 cars | 475 cars |
|---|---|---|---|---|
| as the sweeps have it | holds: Friday 144 | holds: Friday 144 | holds: Saturday 137 | no: Saturday 125 |
| each car its own charging speed and thirst, the averages as they are | holds: Saturday 143 | holds: Friday 143 | holds: Saturday 139 | no: Saturday 123 |
| a change of cars half a minute shorter, as the full twin's days have it | holds: Friday 144 | holds: Saturday 140 | holds: Saturday 139 | no: Saturday 131 |
| every charge 3% longer | holds: Friday 143 | holds: Saturday 142 | no: Saturday 135 | no: Saturday 113 |
| every charge 3% longer, and each car its own speed and thirst | holds: Saturday 142 | holds: Friday 141 | no: Saturday 128 | no: Saturday 82 |

## If the batteries are not new

In both programs a battery holds as much as a new one. The twin gives each car a battery that is 88 to 100% healthy, 96% on average, and lets that slow its charge, but not what it holds. The fast model with batteries that hold less, 144 weeks a size in a mild week: a size holds when its weakest day of the week holds 137 of 144 times.

| a battery holds | 325 cars | 350 cars | 375 cars | 400 cars | 425 cars | 450 cars | largest that holds |
|---|---|---|---|---|---|---|---|
| 96% of a new one |  |  | holds: Saturday 143 | holds: Friday 142 | holds: Saturday 138 | no: Saturday 124 | **425** |
| 90% of a new one | holds: Friday 144 | holds: Friday 144 | holds: Saturday 143 | holds: Friday 137 | no: Saturday 123 |  | **400** |

**What one small error does to the 450 cars**, from the last two tables, in the fast model: 450 if each car has its own charging speed and energy use; 425 if every charge takes 3% longer; 425 if both of these together; 425 if each battery holds 4% less than a new one. The two service bays carry about 480 cars as they are, by the calculation of 2,000 days: about 420 if every job there takes a tenth longer; about 390 if a repair takes 90 minutes on average, not 75.

## What to plan with, and what to promise

**In mild weather, plan with 350 cars and promise 275, while nobody has measured the inputs.** A January week holds far fewer: 125 with every input as it stands, and no such cases were played for it. 450 is the most in mild weather with every input as it stands in inputs.md. 15 of them nobody has measured for this depot. Here they are off at the same time, for better or for worse: 32 cases, each with its own set of inputs drawn between a low and a high end, and the largest fleet that holds in a mild week in each case (the fast model, 48 weeks a size). 350 cars hold in 18 of the 32 cases, and 275 in all 32. 29 of the 32 cases give 275 to 425, the least is 275 and the most 500. Over a whole year with its winter, 275 cars meet the standard on 94.7% of the days, 350 on 89.5% and 450 on 71.8%. 250 is the largest size played that does so on 95 of 100 days of the year. That counts all days together. By the test of the sizes above, each day of the week by itself, it is 200: with 250 cars 94 in 100 Saturdays of the year hold.

| fleet | 275 | 300 | 325 | 350 | 375 | 400 | 425 | 450 | 475 | 500 | 525 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| holds in, of 32 cases | 32 | 28 | 27 | 18 | 13 | 9 | 5 | 3 | 1 | 1 | 0 |

Not in these cases: the two service bays (with twice the repairs they reach their limit at about 360 cars), a depot where a car waits for a technician, the riders at the busiest hour, the mix of cars, a charge to less than 100%, the early calls, wrong drive times, cold and rain, a wash that calls a car home, dirt that stays on a parked car, energy lost in a charger, power that a car takes while it stands in the depot, and the time to send a car's data. None of these sizes counts the drive back to the riders either.

| input | low end | used here | high end | how much it moves the answer (-1 to 1) |
|---|---|---|---|---|
| miles a car a day, midweek | 125 | 143 | 170 | -0.66 |
| minutes of a charge, against those used | 0.9 | 1 | 1.2 | -0.57 |
| computer and sensors, kW | 0.6 | 1 | 1.6 | -0.40 |
| dirt on the sensors a km (a car comes home at 0.35) | 0.0008 | 0.0016 | 0.0032 | -0.36 |
| days between two washes of a car | 1.5 | 3 | 5 | -0.34 |
| energy to move the car a mile, kWh | 0.25 | 0.28 | 0.33 | +0.28 |
| repairs, against those used | 0.5 | 1 | 2 | -0.11 |
| minutes to change cars at a charger, against the 5.7 used | 0.8 | 1 | 1.6 | -0.10 |
| how far from the depot cars work, km | 3 | 5 | 10 | -0.09 |
| minutes of a wash | 5 | 6.5 | 10 | +0.09 |
| what a battery holds, against a new one | 0.9 | 1 | 1 | +0.08 |
| a parked car in the city, kW | 0.3 | 0.5 | 1 | +0.07 |
| share of the drives home that meet a delay | 0.1 | 0.18 | 0.3 | -0.07 |
| reports of a dirty car, a car a day | 0.01 | 0.03 | 0.1 | -0.02 |
| broken chargers at a time | 0.5 | 1.4 | 3 | -0.01 |

The last column is the rank correlation of the input with the answer, over 32 cases. Chance alone gives up to 0.35 either way, so only the inputs beyond that show clearly (4 of the 15).

## Three things that the twin takes the easy way

In both programs a car that leaves the depot can take a rider at once, a wash that falls due on the road calls no car home, and dirt dries off the sensors of a parked car. Here each of them is turned around, and then all three. A mild week, 144 weeks a size, the fast model.
Called home at the very minute, the washes come in waves, mostly on a Tuesday, three days after the weekend's: the three wash bays are late then at sizes that the chargers carry with ease. So a second line lets OTTO-Q bring a car in ahead of time.

| what changes | largest fleet that holds | its weakest day | the next size |
|---|---|---|---|
| as it is | **450** | 137 of 144 Saturdays | 475: 125 of 144 Saturdays |
| a car drives to the riders first, 11 to 12 minutes after each visit | **425** | 141 of 144 Saturdays | 450: 135 of 144 Saturdays |
| a wash that falls due calls the car home at that minute | **350** | 138 of 144 Tuesdays | 375: 132 of 144 Tuesdays |
| a wash that falls due calls the car home, and a car may come for it ahead of time while chargers and wash bays have room | **400** | 142 of 144 Tuesdays | 425: 134 of 144 Tuesdays |
| a parked car keeps its dirt | **450** | 138 of 144 Saturdays | 475: 126 of 144 Saturdays |
| all three, with the washes called ahead | **425** | 138 of 144 Tuesdays | 450: 127 of 144 Tuesdays |

425 cars hold with all three and not with the washes called ahead alone: 138 and 134 of 144 Tuesdays, and the mark is 137. So chance decides between 400 and 425 cars there.

The miles of the drive back are in the days all the same: a car drives as many miles a day here as the published figure, which has every mile in it. Only its minutes are not.

## What it is worth to plan each call home

The same depot, cars and riders in a mild week, and only the way a car is called home changes. From the fourth line on, each line adds to the one above it.
The first line is not today's depot. It has every other fix of README.md, and it calls cars at 10% battery where today's software calls them at 40 to 45%. The fast model.

| how a car is called home | largest fleet that holds | its days | the next size |
|---|---|---|---|
| Cars come in waves at night, as the software calls them today, but at 10% battery. Today it calls them at 40 to 45% | **150** | 995 of 1,008 | 175: 532 of 1008 days, 91.9% within 30 minutes |
| Each car comes home at 10% battery, and nothing looks at the chargers first | **250** | 1002 of 1,008 | 275: 986 of 1008 days, 99.6% within 30 minutes |
| OTTO-Q calls each car near 10% battery, when a charger will be free for it | **275** | 1001 of 1,008 | 300: 991 of 1008 days, 99.6% within 30 minutes |
| Some cars also come early, at 20% battery or less, before the chargers fill up: the rule of this table | **450** | 998 of 1,008 | 475: 977 of 1008 days, 99.4% within 30 minutes |
| Cars also come up to an hour early when a charger is open, at 25% battery or less | **450** | 1004 of 1,008 | 475: 988 of 1008 days, 99.7% within 30 minutes |
| The same, at 35% battery or less, with a check of each car once in 24 hours and calls at night | **450** | 1006 of 1,008 | 475: 989 of 1008 days, 99.7% within 30 minutes |

## Cars with dirty sensors

Until rules 9 the engine's own gate stood in front of this call: while the depot looked busy, a car whose sensors were due for a clean was refused, minute after minute, and worked on. On 4 days with 475 cars that held about half of them (48 to 59 in 100) for more than 30 minutes, the longest for 12.5 hours, and no figure showed it. An independent check found it. Now such a car is called at once. The planner sees the dirt coming, as it sees a battery run down, and before a rush for the chargers a car may come a little early for its clean, from 25% dirt. The largest fleet that holds in a mild week, each line on 48 weeks of the fast model:

| what changes | largest fleet that holds | the next size |
|---|---|---|
| the rule of this table | **450** | 475: 326 of 336 days, 99.4% within 30 minutes |
| a car with dirty sensors is held in the city until the chargers have room, as OTTO-Q does today, and its wait counts | **275** | 300: 325 of 336 days, 99.0% within 30 minutes |
| no car comes early for a clean | **375** | 400: 329 of 336 days, 99.7% within 30 minutes |
| a car is called at 50% dirt, not 35% | **450** | 475: 329 of 336 days, 99.7% within 30 minutes |
| no car ever comes home for dirty sensors alone | **450** | 475: 329 of 336 days, 99.7% within 30 minutes |
| rain dirties the sensors by the twin's own rule (10 mm makes a day 6 times as dirty) | **125** | 150: 322 of 336 days, 99.4% within 30 minutes |
| rain dirties them by a tenth of that | **275** | 300: 327 of 336 days, 96.8% within 30 minutes |

The twin's rule for rain never works (it looks for the day under another name), and the days of the full twin that count for a size were dry. So these sizes hold for days on which rain sends no car home for a sensor clean. How often a real robotaxi needs a clean that its own washers cannot do, dry and wet, is the thing to ask an operator.

## If no car may leave with a trouble code open

In the twin a car with one or two small trouble codes goes on working, and the third calls it to a service bay. In the full twin's days here 1,661 of 3,482 departures carried one or two (973 of them a moderate one, such as "front brake pads near minimum thickness"). By the twin's own draw 43 in 100 small codes are moderate, 26 are minor, and 31 are notices such as "software update available". If they had to be repaired in a bay before the car goes out again, the two bays and not the chargers would hold the fleet (the calculation of 2,000 days):

| rule | cars at which 5 in 100 jobs start late: two bays | with a third bay |
|---|---|---|
| one or two small codes may stay open until the third, a repair or the maintenance (here, and in the live twin) | 480 | over 800 |
| every small code is repaired on the car's next visit | 220 | 440 |
| only the moderate ones are (43 in 100) | 350 | over 600 |
| only those that a person must put hands on are (22 in 100: steering motor, brake pads, lidar) | 400 | - |

Many small codes need no bay: a notice can be cleared from afar, and a camera that is covered is cleaned at the charger on every visit. The twin has no such job for a code.

## The two service bays, by a calculation of 2,000 days

At most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. The two bays reach that mark at about 480 cars.

| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |
|---|---|---|---|---|---|---|---|
| 300 | 8.3 | 1.4% | 1.1 min | 7.3 | 33% | none yet | - |
| 350 | 9.8 | 2.2% | 1.7 min | 8.6 | 39% | 0 of 9 on 1 day | 0.0 to 45.6% |
| 400 | 11.1 | 2.9% | 2.3 min | 9.8 | 44% | 2 of 64 on 6 days | 0.6 to 15.6% |
| 425 | 11.8 | 3.3% | 2.7 min | 10.4 | 47% | 2 of 64 on 6 days | 0.6 to 15.6% |
| 450 | 12.6 | 4.0% | 3.1 min | 11.0 | 50% | 2 of 64 on 6 days | 0.6 to 15.6% |
| 475 | 13.2 | 4.7% | 3.8 min | 11.6 | 52% | 2 of 55 on 5 days | 0.7 to 17.8% |
| 500 | 13.9 | 5.6% | 4.4 min | 12.2 | 56% | 2 of 55 on 5 days | 0.7 to 17.8% |
| 550 | 15.3 | 7.4% | 5.7 min | 13.4 | 61% | none yet | - |
| 600 | 16.7 | 9.0% | 7.3 min | 14.6 | 66% | none yet | - |
| 650 | 18.2 | 11.9% | 9.7 min | 15.8 | 72% | none yet | - |

## The same days in both programs

Each full day played again in the fast model, from the same cars with the same batteries at 6 AM, the same riders and the same rules, 16 times with other chances. On the days under rules 10 each car also keeps its own energy use and charging speed. The share within 30 minutes is of all charges of the day. Days of older rules stand here for this comparison only: they do not count for a size.

| rules | cars | day | full twin: average / 95th / longest wait | within 30 min | fast model: average / 95th / longest | within 30 min, the least and the most of 16 | the day passes in the full twin; in the fast model | run |
|---|---|---|---|---|---|---|---|---|
| 10 | 116 | Saturday, -8 °C | 0.0 / 0 / 4 min | 100.0% of 268 | 0.4 / 3 / 14 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `666e6c5a` |
| 10 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 2 min | 100.0% of 176 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03222382` |
| 10 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 190 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `526bc43a` |
| 10 | 450 | Saturday, 14 °C | 20.8 / 105 / 186 min | 79.6% of 589 | 14.5 / 74 / 130 min | 82.9% (78.4 to 89.5) | no; 0 of 16 | `229c00de` |
| 10 | 450 | Friday, 19.8 °C | 2.4 / 10 / 15 min | 100.0% of 546 | 1.7 / 9 / 22 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Saturday, 19.8 °C | 2.2 / 10 / 17 min | 100.0% of 558 | 2.6 / 11 / 21 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Friday, 19.8 °C | 8.0 / 36 / 55 min | 92.9% of 521 | 10.9 / 48 / 62 min | 86.3% (74.6 to 96.7) | no; 1 of 16 | `a7b423b7` |
| 10 | 450 | Wednesday, 19.8 °C | 0.7 / 5 / 14 min | 100.0% of 434 | 1.2 / 8 / 16 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f795ef5d` |
| 10 | 450 | Friday, 19.8 °C | 2.3 / 12 / 20 min | 100.0% of 549 | 1.8 / 9 / 20 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 450 | Saturday, 19.8 °C | 3.1 / 11 / 19 min | 100.0% of 567 | 3.2 / 12 / 23 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 400 | Saturday, 27.1 °C | 3.7 / 12 / 18 min | 100.0% of 523 | 2.4 / 11 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `134975da` |
| 9 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 181 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `66293674` |
| 9 | 475 | Friday, 19.8 °C | 23.2 / 126 / 748 min | 82.2% of 534 | 43.1 / 287 / 688 min | 78.5% (75.3 to 82.1) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Saturday, 19.8 °C | 31.5 / 206 / 650 min | 80.3% of 559 | 38.0 / 247 / 699 min | 79.0% (77.1 to 82.1) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Friday, 19.8 °C | 22.8 / 143 / 529 min | 85.6% of 555 | 43.8 / 293 / 643 min | 78.4% (77.0 to 80.6) | no; 0 of 16 | `c9a67dcb` |
| 9 | 475 | Saturday, 19.8 °C | 31.1 / 232 / 483 min | 84.8% of 546 | 34.1 / 258 / 590 min | 82.5% (79.2 to 85.6) | no; 0 of 16 | `c9a67dcb` |
| 9 | 425 | Saturday, 27.1 °C | 40.7 / 263 / 811 min | 83.5% of 527 | 42.8 / 264 / 778 min | 79.2% (77.6 to 81.2) | no; 0 of 16 | `56c9f8fc` |
| 8 | 475 | Friday, 19.8 °C | 2.9 / 11 / 16 min | 100.0% of 537 | 1.0 / 7 / 18 min | 100.0% (99.6 to 100.0) | yes; 16 of 16 | `ddd2edc1` |
| 8 | 425 | Saturday, 27.1 °C | 3.3 / 11 / 16 min | 100.0% of 571 | 1.8 / 9 / 20 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `5de93f0f` |
| 6 | 450 | Wednesday, 4.2 °C | 25.6 / 97 / 143 min | 73.3% of 555 | 8.0 / 28 / 72 min | 95.6% (82.4 to 100.0) | no; 11 of 16 | `47d83c15` |
| 6 | 550 | Saturday, 19.8 °C | 9.5 / 41 / 174 min | 94.5% of 578 | 7.2 / 19 / 79 min | 98.8% (94.6 to 100.0) | no; 15 of 16 | `cc74a87e` |
| 6 | 550 | Sunday, 19.8 °C | 2.6 / 11 / 20 min | 100.0% of 565 | 2.4 / 12 / 24 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `f70fb0ce` |
| 6 | 625 | Wednesday, 19.8 °C | 4.5 / 13 / 30 min | 100.0% of 586 | 4.6 / 15 / 53 min | 99.6% (98.9 to 100.0) | no; 16 of 16 | `5a9a42d6` |
| 6 | 625 | Wednesday, 19.8 °C | 4.2 / 12 / 23 min | 100.0% of 610 | 5.1 / 15 / 46 min | 99.0% (98.1 to 99.5) | yes; 16 of 16 | `9cd97ff3` |
| 6 | 600 | Wednesday, 27.1 °C | 4.7 / 13 / 34 min | 99.8% of 606 | 6.4 / 18 / 92 min | 98.5% (95.6 to 99.7) | yes; 16 of 16 | `3510b12e` |
| 5 | 450 | Wednesday, 4.2 °C | 6.3 / 41 / 87 min | 91.2% of 571 | 8.2 / 52 / 93 min | 89.9% (80.8 to 95.9) | no; 1 of 16 | `00867e5e` |
| 5 | 650 | Wednesday, 19.8 °C | 8.7 / 40 / 90 min | 91.3% of 575 | 16.1 / 70 / 227 min | 84.2% (62.0 to 95.3) | no; 1 of 16 | `2a3253e2` |
| 5 | 600 | Wednesday, 27.1 °C | 1.3 / 6 / 13 min | 100.0% of 597 | 3.1 / 14 / 109 min | 98.2% (96.2 to 100.0) | yes; 16 of 16 | `5dbe4dd4` |

The energy of the same days, for the days whose cars bring their own energy use and charging speed:

| cars | day | a car used: full twin / fast model | the fleet's battery at the end: full twin | fast model, and the least and the most of 16 | run |
|---|---|---|---|---|---|
| 116 | Saturday, -8 °C | 178.0 / 176.3 kWh | 70.8% | 70.9% (68.6 to 72.8) | `666e6c5a` |
| 116 | Saturday, 4.2 °C | 119.6 / 118.8 kWh | 62.3% | 60.4% (57.3 to 63.1) | `03222382` |
| 125 | Saturday, 4.2 °C | 119.6 / 119.6 kWh | 66.2% | 65.1% (61.4 to 67.7) | `526bc43a` |
| 450 | Saturday, 14 °C | 91.1 / 91.8 kWh | 62.3% | 63.3% (61.0 to 65.2) | `229c00de` |
| 450 | Friday, 19.8 °C | 83.6 / 83.8 kWh | 62.6% | 64.0% (62.5 to 66.1) | `591c3895` |
| 450 | Saturday, 19.8 °C | 84.4 / 84.9 kWh | 61.2% | 63.0% (61.3 to 64.6) | `591c3895` |
| 450 | Friday, 19.8 °C | 83.3 / 83.4 kWh | 65.3% | 65.7% (64.6 to 66.5) | `a7b423b7` |
| 450 | Wednesday, 19.8 °C | 67.6 / 68.4 kWh | 68.7% | 69.2% (67.1 to 71.4) | `f795ef5d` |
| 450 | Friday, 19.8 °C | 84.1 / 84.2 kWh | 62.6% | 63.8% (62.3 to 65.5) | `f8d39310` |
| 450 | Saturday, 19.8 °C | 85.6 / 85.2 kWh | 62.2% | 63.4% (62.0 to 65.3) | `f8d39310` |
| 400 | Saturday, 27.1 °C | 89.1 / 89.5 kWh | 64.2% | 64.1% (63.0 to 65.1) | `134975da` |

## The full twin's days: mild week

Service bays, all these days together: 96.4% of the 55 jobs that came by themselves started within 30 minutes, the longest wait 55.0 minutes (68 jobs more were upkeep that started ahead of its day). The full twin played this size on 5 days. On the average of them, 81 of its 450 cars were out for more than 25 hours at one time, and 9 did not come to the depot in the 24 hours. The longest time out was 40.6 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 2,590 visits came in with less than 5%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 450 | Wednesday | base | yes | 0.7 / 5.0 / 14.0 min | 100.0% of 434 | 0.7 / 14.0 min | 0.7 / 10.2 min | 92.9% of 14 | 0, 0, 1 | 8 / 10.1 | 99.8% | 93.2% | 18.7 | 30.7 MWh / 2.4 MW | 145.2 | 67.88 to 68.65% | `f795ef5d` |
| 450 | Friday | base | yes | 2.4 / 10.0 / 15.0 min | 100.0% of 546 | 2.3 / 15.0 min | 1.3 / 45.0 min | 100.0% of 10 | 0, 1, 0 | 17 / 10.1 | 99.9% | 91.8% | 23.1 | 36.1 MWh / 2.3 MW | 181.6 | 65.47 to 62.6% | `591c3895` |
| 450 | Saturday | base | yes | 2.2 / 10.0 / 17.0 min | 100.0% of 558 | 2.2 / 17.0 min | 0.5 / 1.2 min | 92.3% of 13 | 0, 0, 1 | 17 / 10.1 | 99.8% | 91.5% | 23.8 | 37.3 MWh / 2.1 MW | 183.0 | 62.6 to 61.24% | `591c3895` |
| 450 | Friday | base | yes | 2.3 / 12.0 / 20.0 min | 100.0% of 549 | 2.3 / 20.0 min | 0.7 / 7.2 min | 100.0% of 9 | 0, 0, 0 | 8 / 10.1 | 99.9% | 92.0% | 23.0 | 36.1 MWh / 2.2 MW | 182.0 | 66.18 to 62.6% | `f8d39310` |
| 450 | Saturday | base | yes | 3.1 / 11.0 / 19.0 min | 100.0% of 567 | 3.0 / 19.0 min | 0.7 / 6.0 min | 100.0% of 9 | 0, 0, 0 | 19 / 10.1 | 99.9% | 91.2% | 24.4 | 38.2 MWh / 2.2 MW | 184.9 | 62.6 to 62.16% | `f8d39310` |
| 450 | Friday | no planner: each car comes home near 10% battery, whatever the chargers do | no: charge, every job | 8.0 / 36.0 / 55.0 min | 92.9% of 521 | 8.0 / 55.0 min | 0.9 / 34.0 min | 91.7% of 12 | 37, 1, 1 | 20 / 10.1 | 99.9% | 91.5% | 22.5 | 36.5 MWh / 2.5 MW | 181.6 | 67.23 to 65.29% | `a7b423b7` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | departures with one or two small trouble codes (moderate) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 450 | Wednesday | 0.8 / 31.0 min | 99.8% | 89: 0 | 0.8 / 13.0 min | 195 of 406 (115) | 99.8% | 99.8% | 0.0 | 304 | `f795ef5d` |
| 450 | Friday | 2.4 / 31.0 min | 99.8% | 46: 0 | 1.5 / 15.0 min | 256 of 536 (151) | 99.9% | 92.0% | 8.0 | 257 | `591c3895` |
| 450 | Saturday | 2.3 / 27.0 min | 100.0% | 60: 0 | 1.8 / 15.0 min | 261 of 555 (157) | 99.8% | 88.5% | 11.0 | 263 | `591c3895` |
| 450 | Friday | 2.4 / 46.0 min | 99.8% | 71: 0 | 1.5 / 20.0 min | 242 of 531 (128) | 99.9% | 92.0% | 8.0 | 260 | `f8d39310` |
| 450 | Saturday | 3.1 / 21.0 min | 100.0% | 56: 0 | 3.0 / 13.0 min | 268 of 558 (149) | 99.9% | 88.5% | 11.0 | 239 | `f8d39310` |
| 450 | Friday | 8.0 / 55.0 min | 92.9% | 169: 0 | 7.6 / 53.0 min | 235 of 501 (139) | 99.9% | 92.0% | 8.0 | 256 | `a7b423b7` |

## The full twin's days: July week

Service bays, all these days together: 100.0% of the 9 jobs that came by themselves started within 30 minutes, the longest wait 16.2 minutes (10 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. On that day 51 of its 400 cars were out for more than 25 hours at one time, and 2 did not come to the depot in the 24 hours. The longest time out was 32.7 hours. A car keeps 5% of its battery for the gate, or more in the cold. 1 of the 510 visits came in with less than 5%, the emptiest with 4.7%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 400 | Saturday | base | yes | 3.7 / 12.0 / 18.0 min | 100.0% of 523 | 3.7 / 18.0 min | 0.5 / 2.0 min | 100.0% of 9 | 0, 0, 0 | 10 / 9 | 99.5% | 90.9% | 22.5 | 35.5 MWh / 2.4 MW | 182.2 | 64.16 to 64.16% | `134975da` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | departures with one or two small trouble codes (moderate) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 400 | Saturday | 3.9 / 44.0 min | 99.6% | 82: 1 | 3.8 / 18.0 min | 264 of 520 (166) | 99.5% | 88.2% | 11.0 | 235 | `134975da` |

## The full twin's days: January week

Service bays, all these days together: 100.0% of the 4 jobs that came by themselves started within 30 minutes, the longest wait 1.0 minutes (9 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. No car was out for more than 25 hours at one time, and each came to the depot in the 24 hours. The longest time out was 23.1 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 360 visits came in with less than 5%. 23 of the 291 calls for a charge alone came above 20% battery, the highest at 31.4%: cars with a small battery or a long way home, which need more of it to get there in the cold. None of them was called early.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | base | yes | 0.0 / 0.0 / 2.0 min | 100.0% of 176 | 0.0 / 0.0 min | 0.6 / 1.2 min | 100.0% of 1 | 0, 0, 0 | 5 / 2.6 | 98.4% | 89.4% | 8.1 | 13.7 MWh / 1.3 MW | 182.3 | 63.84 to 62.29% | `03222382` |
| 125 | Saturday | base | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 190 | 0.0 / 1.0 min | 0.5 / 1.0 min | 100.0% of 3 | 0, 0, 0 | 2 / 2.8 | 98.7% | 89.6% | 8.7 | 14.7 MWh / 1.4 MW | 182.1 | 67.76 to 66.24% | `526bc43a` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | departures with one or two small trouble codes (moderate) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | 0.0 / 2.0 min | 100.0% | 30: 0 | 0.0 / 0.0 min | 87 of 184 (54) | 98.4% | 86.9% | 11.0 | 68 | `03222382` |
| 125 | Saturday | 0.0 / 1.0 min | 100.0% | 37: 0 | 0.0 / 0.0 min | 88 of 192 (53) | 98.7% | 87.2% | 11.0 | 63 | `526bc43a` |

## Single days at another air, in the full twin

One day cannot judge a size, so none of these counts above. They test the fast model on the kind of day that decides a size. The fast model played each of them again from the same cars at 6 AM, 16 times with other chances.

Riders' hours are those from 8 AM to 10 PM. In brackets, on a day on which riders got less than 97% of them: what the same cars would give them in a depot with a charger for every car, by the fast model. The day is judged against that.

| cars | day | average air | holds in the full twin | charge wait: average / 95th / longest | within 30 | riders' hours met | battery | fast model: passes, average wait, within 30 (the least and the most of 16) | run |
|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday, January | -8 °C | yes | 0.0 / 0.0 / 4.0 min | 100.0% of 268 | 93.7% (93.4%) | 68.48 to 70.78% | 16 of 16, 0.4 min, 100.0% (100.0 to 100.0) | `666e6c5a` |
| 450 | Saturday, mild | 14 °C, 11 mm of rain | no: charge, every job, no car left at the gate, no car ran flat | 20.8 / 105.0 / 186.0 min | 79.6% of 589 | 99.8% | 62.85 to 62.29% | 0 of 16, 14.5 min, 82.9% (78.4 to 89.5) | `229c00de` |

## Many cars at once, by fleet size

At 5 PM on a mild Wednesday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, 24 days a line.
The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.

| cars in the fleet | 10 at once | 20 at once | 30 at once | 40 at once | 60 at once | 80 at once | the most at once with 95 in 100 within 30 minutes |
|---|---|---|---|---|---|---|---|
| 100 | 0.0 min, 100 | 0.0 min, 100 | 3.3 min, 98 | 9.8 min, 86 | 23.0 min, 57 | 38.5 min, 50 | **30** |
| 200 | 0.0 min, 100 | 1.1 min, 100 | 8.2 min, 90 | 16.6 min, 67 | 36.7 min, 40 | 55.5 min, 30 | **20** |
| 300 | 0.1 min, 100 | 2.8 min, 100 | 11.7 min, 85 | 20.9 min, 59 | 41.3 min, 36 | 62.9 min, 27 | **20** |
| 400 | 0.1 min, 100 | 5.8 min, 97 | 15.9 min, 74 | 26.5 min, 51 | 47.8 min, 34 | 70.0 min, 24 | **20** |
| 425 | 0.3 min, 100 | 4.6 min, 98 | 14.6 min, 77 | 25.2 min, 54 | 47.3 min, 34 | 68.8 min, 26 | **20** |
| 450 | 0.8 min, 100 | 6.6 min, 99 | 17.2 min, 71 | 28.7 min, 48 | 49.9 min, 32 | 72.3 min, 24 | **20** |
| 475 | 1.7 min, 98 | 7.6 min, 95 | 18.2 min, 72 | 28.6 min, 51 | 50.7 min, 33 | 73.8 min, 24 | **20** |
| 500 | 4.8 min, 99 | 12.9 min, 86 | 23.6 min, 60 | 35.1 min, 42 | 57.9 min, 27 | 80.2 min, 21 | **10** |

## Many cars at once, at any hour

The emptiest cars on the road are all called home in one minute, on top of the day's own calls. The most of them with 95 in 100 on a charger within 30 minutes of the gate, and in brackets within 10 minutes. The fast model, 24 days a number; the numbers tried are 5, 10, 15, 20, 25, 30, 40, 50, 60, 80. 0 means fewer than 5. A day begins at 6 AM, so 12 AM and 3 AM are the night after it.

| cars in the fleet | day | 12 AM | 3 AM | 6 AM | 9 AM | 12 PM | 3 PM | 6 PM | 9 PM | at any hour |
|---|---|---|---|---|---|---|---|---|---|---|
| 300 | Wednesday | 20 (15) | 25 (25) | 25 (20) | 25 (15) | 20 (15) | 20 (15) | 20 (15) | 20 (10) | **20** (10), 7 in 100 of the fleet |
| 300 | Saturday | 15 (5) | 20 (15) | 25 (20) | 15 (10) | 20 (10) | 20 (15) | 20 (10) | 15 (10) | **15** (5), 5 in 100 of the fleet |
| 400 | Wednesday | 20 (10) | 25 (20) | 20 (15) | 15 (5) | 15 (0) | 15 (10) | 20 (10) | 15 (10) | **15** (0), 4 in 100 of the fleet |
| 400 | Saturday | 10 (0) | 15 (10) | 20 (15) | 15 (5) | 15 (0) | 15 (0) | 10 (0) | 15 (0) | **10** (0), 2 in 100 of the fleet |
| 450 | Wednesday | 20 (10) | 25 (20) | 15 (10) | 15 (5) | 15 (0) | 15 (5) | 20 (10) | 20 (5) | **15** (0), 3 in 100 of the fleet |
| 450 | Saturday | 10 (0) | 10 (0) | 15 (10) | 15 (0) | 10 (0) | 10 (0) | 10 (0) | 15 (0) | **10** (0), 2 in 100 of the fleet |

## When something breaks, by fleet size

A mild day with a failure at 5 PM. The fast model, 24 days a line: how many in 100 of the day's charges start within 30 minutes, the longest wait of the average day, and how many days pass. The full twin played one with 450 cars: 100 in 100 within 30 minutes and 17 minutes at most (see "A transformer fails"). The fast model has 100.0 and 19 minutes for 450 cars. The two do not break the same: the fast model takes away the 5 chargers of a transformer, and the full twin's failure stopped 5 that worked and left about 25 of 30.

| cars in the fleet | one transformer out for 4 hours, on a Wednesday | every charger out for 1 hour, on a Wednesday | one transformer out for 4 hours, on a Saturday | every charger out for 1 hour, on a Saturday |
|---|---|---|---|---|
| 200 | 100.0, 1 min, 24 | 92.7, 57 min, 1 | 100.0, 1 min, 24 | 95.6, 57 min, 19 |
| 300 | 100.0, 2 min, 24 | 93.4, 57 min, 1 | 100.0, 15 min, 24 | 94.9, 58 min, 10 |
| 350 | 100.0, 3 min, 24 | 93.9, 57 min, 1 | 100.0, 20 min, 24 | 94.5, 58 min, 9 |
| 400 | 100.0, 11 min, 24 | 93.8, 58 min, 1 | 100.0, 25 min, 24 | 93.0, 66 min, 2 |
| 425 | 100.0, 16 min, 24 | 94.4, 57 min, 6 | 99.9, 28 min, 24 | 92.6, 70 min, 0 |
| 450 | 100.0, 19 min, 24 | 93.8, 58 min, 3 | 98.6, 52 min, 22 | 91.6, 78 min, 0 |
| 475 | 100.0, 21 min, 24 | 93.4, 58 min, 3 | 96.8, 80 min, 20 | 88.0, 115 min, 0 |
| 500 | 100.0, 23 min, 24 | 93.4, 61 min, 5 | 86.0, 136 min, 5 | 76.3, 134 min, 0 |
| **the largest fleet that still holds on that day** | **500**, the largest tried | **under 200** | **425** | **under 200** |

## Many cars at once, in the full twin

The same at 5 PM on a mild Wednesday of the full twin (2026-09-16), one day for each number of cars. 

| rules | fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |
|---|---|---|---|---|---|---|---|---|
| 10 | 450 | 20 | 16.8% | 10.7 / 29.0 / 31.0 min | 95.0% | 31.0 min | 69 | `a5e1371f` |
| 10 | 450 | 40 | 20.1% | 33.5 / 68.0 / 72.0 min | 42.5% | 75.0 min | 161 | `a5e1371f` |
| 10 | 450 | 60 | 22.8% | 54.4 / 108.0 / 119.0 min | 33.3% | 117.0 min | 192 | `a5e1371f` |

## A transformer fails

The same day of the full twin twice, with and without the failure. 

| rules | fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |
|---|---|---|---|---|---|---|---|---|
| 10 | 450 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 25 of 30 work | with it | 1.3 / 17.0 min | 100.0% | 0 | 99.8% | `f795ef5d` |
| 10 | 450 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 25 of 30 work | without it | 0.7 / 14.0 min | 100.0% | 0 | 99.8% | `f795ef5d` |

## What these days stand on

- Each car drives about 143 miles on a midweek day and about 180 on a Saturday. Over the week that is about 150 miles a day, and 154 with the drives home. A car then uses 0.47 kWh a mile in all, with its computer and its cabin.
- At the busiest hour of a midweek day, riders ask for 90% of the fleet. The hours follow a month of real trips in Chicago.
- On Friday and Saturday evenings riders ask for more cars than there are. What they ask above 90% of the fleet does not count.
- The fleet has the live twin's mix of cars. No operator has this exact mix. The top charging speed of 2 car models is an assumption.
- A car that only needs a charge comes home near 10% battery. OTTO-Q calls many of these cars early, at 20% or less, before the chargers fill up. With 450 cars that is 6 in 10 over a week, and 8 in 10 on a Friday or Saturday. Today's software does not do this yet.
- A car also comes home when its sensors are dirty, after a rider's report, or with a fault. That can be at any battery, and the car charges on the same visit.
- The twin calls a car for a sensor clean at 35% dirt. Before a rush for the chargers, a car can come at 25% dirt. With 450 cars that is about 145 visits a day. So each car comes for a clean about once in 3 days. Each visit cleans the sensors.
- Rain does not dirty the sensors in these days. The twin has a rule for that, but a fault stops it. If rain sends cars home, a wet day holds far fewer cars.
- In cold air a car comes home a little earlier, so that it can stand 90 minutes in traffic. After 48 hours OTTO-Q calls a car in any case.
- A car is at most 5 km from the depot when OTTO-Q calls it.
- On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.
- OTTO-Q knows how many minutes each drive home takes, except for those delays.
- The drive home comes before the 30 minutes. It takes 25 minutes on average, and 9 to 50 for 90 of 100 cars.
- A wait ends when the car has its charger. The robot then needs 2 minutes to connect it.
- Time in a wash bay or a service bay before a charge is not a wait for a charger.
- Each car charges to 100%.
- Each battery holds as much as a new one. In the fast model a mild week holds 425 cars with 4% less, and 400 with 10% less.
- Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.
- The computer and the sensors of a car use 1 kW. A parked car in the city uses 0.5 kW. A car in the depot is switched off.
- To heat or cool a car takes 0.5 kW. Each degree Celsius below 17 °C or above 27 °C takes 0.15 kW more.
- A robot connects the charger and cleans the cabin at the charger. The robots do not break down.
- A car is washed about every third day, on a visit that it makes anyway. A wash takes 6.5 minutes. If a wash comes due while the car is out, the car gets it on its next visit. That time does not count as a wait. Counted from the minute it falls due, 50 of 100 washes start within 30 minutes.
- A charger gives up to 350 kW. The site has power for every charger at full speed, and the chargers lose no energy.
- Each charger breaks down about once in 2 days. So 1 or 2 of the 30 are out at a time. Half of the repairs take less than 1 hour, and 1 in 20 takes more than 7 hours.
- At night riders need few cars, and most cars park away from the depot. The depot has places for 131 cars.
- In the fast model each day has its own weather. The full twin's days that count for a size are dry, with the average air of their season.
- Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. Today's software does not do this yet.
- About 1 car in 100 breaks down each day, and about 1 in 700 has a collision. Each goes to a service bay before it works again. A car that has to be towed after a collision works no more in the full twin. The first rate is an assumption.
- A third small trouble code calls a car to a service bay at once. A car with 1 or 2 small codes keeps its work, as in the live twin.
- A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. 1 car in 5 also gets new brakes then, for 90 minutes more. A service bay needs 3 minutes to change cars.
- Technicians and parts are there day and night.
- The time for a car to send its driving data is not in these days.
- A car that leaves can take a rider at once. The minutes of the drive back to the riders do not count. With 11 to 12 minutes for it after each visit, and no delays, the most is 425 cars.
- Cars never block one another inside the depot, and there is no line at the gate itself.

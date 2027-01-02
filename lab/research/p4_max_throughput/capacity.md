# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays

Simulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.
The standard is 30 minutes at most for a charge or a service to start. A wait for a charger counts from the minute the car could first have had one: at the gate, or, if it had
to stand parked in the city at its calling line first or drove on with sensors that were due for a clean, from there. The drive home comes before that and is not in the 30 minutes:
22 minutes on average, and 7 to 48 for 90 of 100 cars. A wash is timed from the minute the car is at the depot and free for it. One that falls due on the road waits for the car's next visit (timed
from the minute it fell due, 51 of 100 start within 30 minutes).

One fleet works every day of the week, so a size holds in a season when it passes three tests:

1. The fast model, 48 weeks or more, and 672 for the sizes at the edge (runs of 12 weeks without a break): each day of the week holds at least 95 times in 100. A day holds when at least 95% of its charges
   and of its washes start within 30 minutes, riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM, and no car runs flat. What riders ask for is counted
   up to 90% of the fleet at one time. Where the same cars would give them less even in a depot with a charger for every car (a cold day, thirsty cars), it is 97% of that.
2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car is left at the gate, leaves short or with
   work open.
3. The two service bays, by a calculation of 20,000 days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes, on the average day of the week.

## One size for the whole year

A contract runs all year, so one fleet has to do for every month, January included (Chase, 2026-12-31). The sizes by season further down do not give that number: in January the largest fleet that holds on every day of the week is 125. But the winter is not one long problem. With 250 cars 220 of the 222 misses in 18 years fall on days that average under 5 °C, about 51 days a year (17 of them under 0 °C). Larger fleets also miss on milder days: 400 cars do on 535 of their 1,372. So the question for a contract is on how many days a year one fixed fleet misses the standard. 18 Nashville years of 365 days in the fast model:

| cars, all year | days a year that miss, the rules as they are | with the plan for cold days | and 5 more chargers | and 10 more |
|---|---|---|---|---|
| 150 | 2.5 |  |  |  |
| 200 | 6.2 | 1.6 |  |  |
| **250** | 12.3 | 3.2 |  |  |
| 275 | 20.3 | 5.3 |  |  |
| 300 | 30.2 | 9.5 | 3.6 | 2.6 |
| 325 | 35.9 |  |  |  |
| 350 | 41.4 | 21.2 | 6.3 | 3.9 |
| 375 | 53.9 | 35.1 | 10.2 | 5.1 |
| 400 | 76.2 |  |  |  |

**January is the month to speak about.** With 250 cars 6.7 of the 12.3 days are January days: that month by itself holds on 78.5% of its days, and with the plan on 93.5%. February holds on 91.1%, December holds on 92.1%, and each other month on 98.6% or more. On a day that misses, 69 in 100 charges still start within 30 minutes, and the longest wait is 186 minutes on average (606 at most). About 8 cars a year run flat, 4.5 with the plan. Up to 8 missed days come in a row, 4 with the plan.

**Two yardsticks.** Here all days of the year count together. The sizes by season ask for more: each day of the week by itself at least 95 times in 100. With 250 cars 96.6% of all days hold, but of the Saturdays alone 93.4% and of the Sundays 94.7%. By the stricter test the size for the year is 200 cars as the rules are (weakest day 97.4%) and 275 with the plan (97%), and 250 pass it with the plan too (98.4%).

On very cold days the cars could not give riders 97 in 100 of their hours even with a charger for each, and the mark is then 97 in 100 of what they could give. With 250 cars riders get less than 97 in 100 on 6.2 days a year, and 0.9 of those count as held. With the plan it is 8.4 days, and 6.7 of those count as held.

**The plan for cold days is proposed. It is not agreed, and nothing in the engine has it.** It is in force on days that average under 5 °C (41 °F), about 51 a year, and its early calls begin in the evening before. OTTO-Q may then call a car early from 40% battery, not from 20%: an exception to the standing rule, so it needs Chase's word. And a charge ends at 80%, not at 100%: how full a car charges is its owner's answer, so this is a term in each owner's contract, or that owner's cars do not get it.
The 80% does more than the early calls. With 250 cars 8.3 days a year miss with the early calls alone and 4.8 with the 80% alone.

**How sure.** Some inputs are not measured here: miles a day, charging minutes, dirt, and above all the heat in the cabin. With all of them off at once by what they may be off (32 sets, two years each), and with the plan:

| cars, all year | days a year that miss, middle of the sets | one set in ten more than | the most | sets with 7 days or fewer |
|---|---|---|---|---|
| **250** | 5.5 | 19.5 | 37 | 20 of 32 |
| 300 | 28.75 | 83.5 | 190 | 0 of 32 |

Without the plan 250 cars miss 21 days a year in the middle of the same sets, and more than 40 in one set of ten. They hold on 95 of 100 days of the year in 11 of the 32 sets, and with the plan in 28.

So **250 cars is the size to sign for until a real winter is measured**: it misses about a week a year or less in the middle case. More cars come on top from month to month in the warm part of the year. Chase has not chosen a number.

**The full twin played the same freezing Saturday both ways** (0 °C, 300 cars). As the rules are, 41.7% of the 554 charges started within 30 minutes, the longest wait was 210 minutes (run `79c0972d-1abf-4499-ba4c-0a851f521be5`). With the plan 99.8% of 820, the longest 41 (run `b011e609-4633-45df-be5a-0daa53bc8c6e`). A car then comes home 2.7 times that day, not 1.8. Riders got 95.3% of the car-hours they asked for from 8 AM to 10 PM, and 97.9% without the plan. With a charger for every car the same cars would give them 97.3% (the fast model), and the mark is 97 in 100 of that, 94.4%. Of the calls for a charge 60 in 100 came above 20% battery, the highest at 40%.

**Personal cars that live at the depot,** beside 250 robotaxis and with the plan. Each has a parking place of its own and is charged at night, on a charger that no robotaxi needs:

| personal cars | days a year that miss for the robotaxis | charges a night | charged in the night they were due | latest | robotaxis in another lot at night |
|---|---|---|---|---|---|
| 0 | 3.2 |  |  |  | 121 |
| 25 | 2.8 | 11 | 99.3% | 4 nights late | 138 |
| 50 | 3.6 | 22 | 98.9% | 4 nights late | 162 |
| 75 | 3.1 | 32 | 98.2% | 4 nights late | 187 |

And a harder case, each of them driven 50 miles a day and plugged in every night: with 50 of them the robotaxis miss 3.4 days a year, and 97.8% of the 54 charges a night are done in that night; with 75 of them the robotaxis miss 2.6 days a year, and 96.4% of the 81 charges a night are done in that night.

**The chargers carry them. The parking is the limit.** The depot has 131 places. Around 3 AM riders ask for few cars, so of 250 robotaxis 121 stand in another lot on an average night, more than 135 on one night in 20 and 140 at most (`sweeps/parking.json`). That last number is the one to rent for. A personal car that lives here takes its place for good, and nearly one robotaxi more stands elsewhere for each.

## The largest fleet, by season

| season | average air | largest fleet that holds | days it holds in the fast model | charges within 30 min in the fast model | charge wait in the fast model: average / 95 of 100 / longest, each on an average day; the longest on any day | days in the full twin (listed below) | fewer than one car a day over 30 min up to (fast model and bay calculation) | the next size |
|---|---|---|---|---|---|---|---|---|
| mild week | 20 °C | **400** | 4694 of 4704 | 99.96% | 0.6 / 3 / 11 min; 81 min | 6 | 400 | 425: in the fast model it stands right on the mark: it holds on 641 of all 672 Saturdays, and on 317 of the 336 that judge every size (the mark there is 320) |
| July week | 27.1 °C | **375** | 4698 of 4704 | 99.97% | 0.6 / 3 / 11 min; 87 min | 1 | 375 | 400: in the fast model it holds on 616 of 672 Saturdays |
| January week | 4.2 °C | **125** | 4607 of 4704 | 99.65% | 0.3 / 1 / 3 min; 221 min | 1 | 125 | 150: in the fast model it holds on 613 of 672 Fridays |

Cars that ran flat, on all of these days of the fast model together: 98 in a January week with 125 cars. Each such day counts as a day that does not hold.

In a January week with 125 cars riders got less than 97% of the hours they ask for on 503 of the 4,704 days. On those days the same cars would give no more in a depot with a charger for each of them, so the depot is judged against that.

## How near the mark each size stands

The fast model plays a size on 48 weeks, and on 96 and then 192 more where that does not settle it. The sizes at the edge of each season have every week that was drawn to judge them, 672: those 336, 96 that a separate check inside this project drew, and 240 that a second check fixed before the first of them was played. The mark is 95 in 100 on the weakest day of the week. How many of those days hold:

| season | cars | its weakest day | first 48 weeks | 96 more | 192 more | 96 of a first check | 240 of a second check | all 672 weeks |
|---|---|---|---|---|---|---|---|---|
| mild week | 375 | Saturday | 48 | 96 | 192 | 96 | 240 | 672: 100.0 in 100 |
| mild week | **400** | Saturday | 48 | 96 | 186 | 96 | 236 | 662: 98.5 in 100 |
| mild week | 425 | Saturday | 48 | 90 | 179 | 95 | 229 | 641: 95.4 in 100 |
| July week | **375** | Saturday | 48 | 95 | 192 | 95 | 237 | 667: 99.3 in 100 |
| July week | 400 | Saturday | 43 | 84 | 177 | 89 | 223 | 616: 91.7 in 100 |
| January week | 116 | Saturday | 45 | 96 | 183 | 93 | 232 | 649: 96.6 in 100 |
| January week | **125** | Saturday | 45 | 94 | 186 | 93 | 228 | 646: 96.1 in 100 |
| January week | 150 | Saturday | 44 | 92 | 176 | 89 | 221 | 622: 92.6 in 100 |

In mild weather about 1 Saturday in 67 misses it with 400 cars. 425 cars stand right on the mark: 641 of all 672 Saturdays hold (the mark is 639), and 317 of the 336 that judge every size in this file (the mark is 320). Such a size does not count, so **400 is the largest fleet that holds**. None of this counts the minutes of the drive back to the riders. With 11 to 12 minutes for it after each visit, and no delays on it, the most is **425** cars in the fast model. On 10 of the 10 Saturdays that 400 cars missed too many charges started late. Over the 10, 83.5 to 92.7 in 100 charges started within 30 minutes, 38 to 98 cars waited longer, and the longest wait of the day was 47 to 81 minutes. 9 of those 10 days had 10 to 16 °C outside: a cool day on which the cabins need heat, and the chargers have no hours left for it. The full twin has not played such a day: its mild days have the average air of the season.

**January is the least sure size.** Its coldest days set it, and the full twin has played one with 116 cars at -8 °C (100% of the charges within 30 minutes, the longest wait 8) and one with 300 cars at 0 °C (41.7% of the charges within 30 minutes, the longest wait 210), both as the rules are ("One size for the whole year" has the second one with the plan for cold days). Its January day with 125 cars had the average air, 4.2 °C, and 9 of the 30 chargers were at work on average. Between 8 PM and 1 AM riders were up to 8 in 100 short of cars in an hour, though no car waited more than 2 minutes for a charger: too many were in to charge, which a larger depot does not change. On the day at -8 °C riders got 93.6% of the car-hours they ask for from 8 AM to 10 PM. With a charger for every car the same cars would give them 93.4% (the fast model). So the cold takes those hours, not the depot. Between 8 PM and 1 AM up to 21 in 100 of the cars that riders ask for were missing in an hour. In that cold 58 in 100 calls for a charge came above 20% battery, the highest at 44%, so that no car runs flat in traffic, and 1 car still reached the gate with less than 5%.

## What a weekend takes out of the batteries, and what Sunday gives back

The battery of the whole fleet at 6 AM, in percent of all that it can hold, on the weekends of the full twin. A single day passes only if the fleet ends it with about as much as it began. In a real week a Friday and a Saturday may take more, because lighter days follow, so no row here was failed for its battery. The fast model plays that for 12 weeks without a break.

| cars | run | Friday 6 AM | Saturday 6 AM | Sunday 6 AM | Monday 6 AM |
|---|---|---|---|---|---|
| 375 | `37eb6f9b` | 68.7% | 65.0% | 65.5% | 71.5% |
| 375 | `db5120f0` | 68.8% | 66.7% | 64.4% | 70.5% |
| 400 | `2eb37e8d` | 69.8% | 66.3% | 65.4% | 71.4% |
| 400 | `d5c75533` | 67.8% | 67.0% | 66.1% | 72.1% |

On a Sunday riders ask for fewer cars than there are, so the chargers catch up. On these Sundays 388 to 426 charges a day waited 0.1 to 0.3 minutes on average and 17 at most.

## How long cars wait, by the size of the fleet

The fast model, the average day of a season. `Hours of work` are the hours that all cars together drive for riders in a day, and the last column is what they would earn at $16 to $24 an hour: an estimate from one operator's public figures (`db/migrations/0569`), before any cost, and not a result of the simulation. More cars work more hours also past the size that holds: the 30 minutes set the size, not the income.

**mild week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 200 | 0.0 min | 0 min | 1 min | 18 min | 100% | 208 | 2,862 | $46,000 to $69,000 |
| 300 | 0.1 min | 0 min | 3 min | 33 min | 100% | 315 | 4,299 | $69,000 to $103,000 |
| 350 | 0.1 min | 0 min | 5 min | 32 min | 100% | 362 | 5,022 | $80,000 to $121,000 |
| 375 | 0.2 min | 1 min | 7 min | 48 min | 100% | 393 | 5,381 | $86,000 to $129,000 |
| **400** | 0.6 min | 3 min | 11 min | 81 min | 99% | 427 | 5,744 | $92,000 to $138,000 |
| 425 | 1.1 min | 6 min | 15 min | 143 min | 96% | 457 | 6,103 | $98,000 to $146,000 |
| 450 | 2.1 min | 9 min | 20 min | 122 min | 91% | 483 | 6,466 | $103,000 to $155,000 |
| 500 | 10.4 min | 35 min | 50 min | 286 min | 51% | 536 | 7,180 | $115,000 to $172,000 |
| 550 | 56.2 min | 117 min | 135 min | 492 min | 14% | 575 | 7,810 | $125,000 to $187,000 |
| 600 | 122.6 min | 216 min | 235 min | 547 min | 0% | 602 | 8,334 | $133,000 to $200,000 |

**July week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 300 | 0.1 min | 0 min | 4 min | 30 min | 100% | 328 | 4,296 | $69,000 to $103,000 |
| 350 | 0.2 min | 1 min | 8 min | 37 min | 100% | 377 | 5,019 | $80,000 to $120,000 |
| **375** | 0.6 min | 3 min | 11 min | 87 min | 99% | 410 | 5,378 | $86,000 to $129,000 |
| 400 | 1.7 min | 8 min | 18 min | 143 min | 92% | 446 | 5,740 | $92,000 to $138,000 |
| 425 | 3.5 min | 14 min | 25 min | 166 min | 82% | 473 | 6,099 | $98,000 to $146,000 |
| 450 | 6.8 min | 24 min | 37 min | 189 min | 60% | 496 | 6,458 | $103,000 to $155,000 |
| 500 | 26.3 min | 71 min | 86 min | 312 min | 26% | 549 | 7,145 | $114,000 to $171,000 |

**January week**

| cars | average wait | 95 of 100 wait at most | longest wait of an average day | longest wait of all days | days on which nobody waits over 30 min | visits a day | hours of work a day | fares a day, an estimate |
|---|---|---|---|---|---|---|---|---|
| 75 | 0.0 min | 0 min | 0 min | 13 min | 100% | 100 | 1,056 | $17,000 to $25,000 |
| 100 | 0.1 min | 0 min | 1 min | 100 min | 100% | 134 | 1,413 | $23,000 to $34,000 |
| 116 | 0.2 min | 1 min | 2 min | 152 min | 98% | 155 | 1,640 | $26,000 to $39,000 |
| **125** | 0.3 min | 1 min | 3 min | 221 min | 98% | 166 | 1,769 | $28,000 to $42,000 |
| 150 | 1.3 min | 4 min | 7 min | 338 min | 94% | 210 | 2,122 | $34,000 to $51,000 |
| 200 | 9.2 min | 24 min | 36 min | 517 min | 77% | 287 | 2,820 | $45,000 to $68,000 |
| 250 | 20.8 min | 48 min | 68 min | 713 min | 67% | 345 | 3,522 | $56,000 to $85,000 |
| 300 | 59.4 min | 115 min | 140 min | 878 min | 50% | 414 | 4,146 | $66,000 to $100,000 |
| 350 | 98.6 min | 166 min | 191 min | 1136 min | 46% | 456 | 4,736 | $76,000 to $114,000 |
| 400 | 175.4 min | 269 min | 296 min | 1421 min | 26% | 500 | 5,136 | $82,000 to $123,000 |

## Each day of the week, fast model

How many of that day hold, the average wait for a charger, and how many in 100 charges start within 30 minutes. The last column says on how many days: a size far from its edge has 48 weeks (336 days), one nearer to it 144 or 336 weeks, and the sizes at the edge 672 (4,704 days).

**mild week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 200 | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 1,008 of 1,008, 0.0 min, 100.00% |
| 300 | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.2 min, 99.99% | 144, 0.0 min, 100.00% | 1,008 of 1,008, 0.1 min, 100.00% |
| 350 | 144, 0.0 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.2 min, 100.00% | 144, 0.3 min, 100.00% | 144, 0.1 min, 100.00% | 1,008 of 1,008, 0.1 min, 100.00% |
| 375 | 672, 0.0 min, 100.00% | 672, 0.1 min, 100.00% | 672, 0.1 min, 100.00% | 672, 0.1 min, 100.00% | 672, 0.4 min, 100.00% | 672, 0.6 min, 99.98% | 672, 0.1 min, 100.00% | 4,704 of 4,704, 0.2 min, 100.00% |
| **400** | 672, 0.1 min, 100.00% | 672, 0.3 min, 100.00% | 672, 0.3 min, 100.00% | 672, 0.4 min, 100.00% | 672, 0.9 min, 99.99% | 662, 1.6 min, 99.79% | 672, 0.2 min, 100.00% | 4,694 of 4,704, 0.6 min, 99.96% |
| 425 | 672, 0.1 min, 100.00% | 671, 0.5 min, 99.96% | 672, 0.6 min, 99.99% | 671, 0.8 min, 99.98% | 671, 1.8 min, 99.95% | 641, 2.9 min, 99.28% | 671, 0.5 min, 99.98% | 4,669 of 4,704, 1.1 min, 99.86% |
| 450 | 144, 0.2 min, 100.00% | 143, 0.8 min, 99.94% | 142, 1.4 min, 99.74% | 143, 1.7 min, 99.91% | 141, 3.3 min, 99.54% | 125, 5.1 min, 97.97% | 143, 0.9 min, 99.91% | 981 of 1,008, 2.1 min, 99.51% |
| 500 | 48, 0.8 min, 100.00% | 47, 2.9 min, 99.31% | 42, 5.0 min, 98.12% | 34, 7.3 min, 94.86% | 17, 16.6 min, 82.46% | 0, 24.8 min, 76.03% | 32, 9.6 min, 91.48% | 220 of 336, 10.4 min, 90.83% |
| 550 | 43, 4.5 min, 97.18% | 25, 11.6 min, 89.24% | 13, 18.6 min, 81.72% | 0, 32.6 min, 67.84% | 0, 59.0 min, 45.50% | 0, 127.8 min, 14.76% | 0, 125.1 min, 11.18% | 81 of 336, 56.2 min, 56.67% |
| 600 | 3, 64.0 min, 32.10% | 0, 30.3 min, 68.47% | 0, 44.1 min, 61.91% | 0, 70.5 min, 47.84% | 0, 137.1 min, 23.71% | 0, 249.1 min, 3.41% | 0, 254.1 min, 3.75% | 3 of 336, 122.6 min, 34.17% |

**July week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 300 | 144, 0.0 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.2 min, 100.00% | 144, 0.1 min, 100.00% | 1,008 of 1,008, 0.1 min, 100.00% |
| 350 | 144, 0.1 min, 100.00% | 144, 0.1 min, 100.00% | 144, 0.2 min, 100.00% | 144, 0.2 min, 99.99% | 144, 0.3 min, 100.00% | 144, 0.5 min, 100.00% | 144, 0.1 min, 100.00% | 1,008 of 1,008, 0.2 min, 100.00% |
| **375** | 672, 0.1 min, 100.00% | 672, 0.3 min, 100.00% | 672, 0.4 min, 100.00% | 672, 0.5 min, 99.99% | 672, 0.7 min, 99.99% | 667, 1.3 min, 99.88% | 671, 0.4 min, 99.96% | 4,698 of 4,704, 0.6 min, 99.97% |
| 400 | 671, 0.4 min, 99.96% | 666, 0.8 min, 99.91% | 664, 1.3 min, 99.78% | 661, 1.5 min, 99.73% | 657, 2.2 min, 99.59% | 616, 4.0 min, 98.33% | 662, 1.1 min, 99.68% | 4,597 of 4,704, 1.7 min, 99.52% |
| 425 | 48, 0.6 min, 99.98% | 47, 1.6 min, 99.73% | 45, 3.2 min, 98.78% | 41, 4.1 min, 97.20% | 45, 4.2 min, 98.00% | 33, 7.7 min, 93.27% | 47, 1.7 min, 99.65% | 306 of 336, 3.5 min, 97.88% |
| 450 | 47, 1.2 min, 99.73% | 44, 3.0 min, 98.43% | 42, 6.1 min, 96.52% | 38, 6.7 min, 95.41% | 36, 9.5 min, 91.94% | 20, 15.0 min, 84.91% | 46, 3.0 min, 98.97% | 273 of 336, 6.8 min, 94.61% |
| 500 | 44, 4.4 min, 97.06% | 35, 9.1 min, 92.63% | 22, 16.6 min, 84.66% | 7, 24.9 min, 74.95% | 6, 34.0 min, 66.00% | 0, 53.4 min, 53.74% | 18, 32.4 min, 64.47% | 132 of 336, 26.3 min, 74.99% |

**January week**

| cars | Monday | Tuesday | Wednesday | Thursday | Friday | Saturday | Sunday | all days |
|---|---|---|---|---|---|---|---|---|
| 75 | 143, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 144, 0.0 min, 100.00% | 143, 0.0 min, 100.00% | 1,006 of 1,008, 0.0 min, 100.00% |
| 100 | 333, 0.0 min, 99.99% | 333, 0.0 min, 100.00% | 335, 0.0 min, 100.00% | 335, 0.1 min, 99.89% | 331, 0.1 min, 99.98% | 333, 0.1 min, 100.00% | 332, 0.1 min, 99.85% | 2,332 of 2,352, 0.1 min, 99.96% |
| 116 | 665, 0.1 min, 99.95% | 668, 0.1 min, 99.99% | 657, 0.2 min, 99.81% | 658, 0.3 min, 99.72% | 651, 0.4 min, 99.55% | 649, 0.4 min, 99.57% | 667, 0.1 min, 99.89% | 4,615 of 4,704, 0.2 min, 99.76% |
| **125** | 666, 0.1 min, 99.92% | 665, 0.1 min, 99.88% | 658, 0.2 min, 99.78% | 661, 0.3 min, 99.72% | 650, 0.6 min, 99.29% | 646, 0.6 min, 99.37% | 661, 0.2 min, 99.80% | 4,607 of 4,704, 0.3 min, 99.65% |
| 150 | 656, 0.3 min, 99.77% | 653, 0.4 min, 99.48% | 650, 0.8 min, 99.16% | 640, 1.3 min, 98.71% | 613, 2.2 min, 97.90% | 622, 2.2 min, 97.92% | 643, 0.9 min, 99.15% | 4,477 of 4,704, 1.3 min, 98.78% |
| 200 | 42, 12.1 min, 94.38% | 43, 7.3 min, 93.81% | 41, 5.4 min, 95.46% | 44, 3.4 min, 96.94% | 37, 11.2 min, 91.34% | 36, 12.2 min, 89.80% | 36, 11.9 min, 92.07% | 279 of 336, 9.2 min, 93.21% |
| 250 | 38, 17.9 min, 92.71% | 42, 15.8 min, 91.34% | 40, 13.7 min, 91.21% | 38, 10.5 min, 92.64% | 29, 22.3 min, 87.07% | 28, 32.0 min, 78.75% | 29, 30.0 min, 83.22% | 244 of 336, 20.8 min, 87.69% |
| 300 | 33, 52.6 min, 79.05% | 38, 41.1 min, 83.41% | 34, 42.5 min, 80.26% | 32, 37.3 min, 78.27% | 18, 67.0 min, 67.46% | 12, 88.3 min, 54.41% | 18, 78.9 min, 64.42% | 185 of 336, 59.4 min, 71.65% |
| 350 | 31, 95.2 min, 69.05% | 37, 70.0 min, 79.62% | 35, 71.0 min, 75.42% | 25, 69.3 min, 69.61% | 15, 108.7 min, 54.00% | 11, 138.3 min, 43.68% | 13, 130.1 min, 53.01% | 167 of 336, 98.6 min, 62.60% |
| 400 | 20, 172.0 min, 51.48% | 25, 119.4 min, 66.67% | 23, 122.7 min, 65.99% | 15, 129.8 min, 56.25% | 9, 198.2 min, 38.13% | 5, 246.7 min, 27.02% | 9, 234.2 min, 33.47% | 106 of 336, 175.4 min, 47.99% |

## A whole year

18 Nashville years in the fast model, each 365 days without a break: each day has its own cold, heat and rain, and the riders of its day of the week. Rain makes the drives home later here, but it sends no car home for a sensor clean. All days count together here, not each day of the week by itself as for the sizes above.

| cars | 150 | 200 | 250 | 275 | 300 | 325 | 350 | 375 | 400 |
|---|---|---|---|---|---|---|---|---|---|
| days that hold | 99.3% | 98.3% | 96.6% | 94.4% | 91.7% | 90.2% | 88.7% | 85.2% | 79.1% |
| charges that start within 30 minutes | 99.86% | 99.29% | 98.36% | 97.02% | 95.39% | 94.11% | 92.71% | 90.21% | 85.46% |
| average wait, minutes | 0.1 | 1.0 | 2.4 | 4.8 | 8.0 | 10.9 | 14.7 | 21.1 | 33.4 |
| longest run of days that do not hold | 4 | 5 | 8 | 13 | 22 | 27 | 20 | 28 | 31 |
| the weakest day of the week, days that hold | Sat 99.0% | Sun 97.4% | Sat 93.4% | Sat 87.6% | Sat 80.3% | Sat 76.4% | Sat 75.0% | Sat 69.8% | Sat 59.6% |
| cars that ran flat, a year | 2 | 6 | 8 | 10 | 12 | 13 | 9 | 10 | 11 |
| days that hold if a cabin takes the heat measured on two standing cars, 0.10 kW a degree and not 0.15 |  |  | 98.7% |  | 95.6% |  | 93.8% | 91.4% |  |

By month, the share of days that hold:

| cars | Jan | Feb | Mar | Apr | May | Jun | Jul | Aug | Sep | Oct | Nov | Dec |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 150 | 95.5% | 97.2% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 98.9% |
| 200 | 88.5% | 95.0% | 99.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 96.2% |
| 250 | 78.5% | 91.1% | 98.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.1% | 92.1% |
| 275 | 71.3% | 83.7% | 96.8% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 95.9% | 85.1% |
| 300 | 64.0% | 75.6% | 91.8% | 99.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.5% | 92.6% | 77.1% |
| 325 | 58.4% | 72.2% | 90.5% | 99.6% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.6% | 89.1% | 71.7% |
| 350 | 55.4% | 68.7% | 86.7% | 99.3% | 100.0% | 100.0% | 100.0% | 100.0% | 100.0% | 99.3% | 86.7% | 67.0% |
| 375 | 49.1% | 57.7% | 81.5% | 97.0% | 99.6% | 99.8% | 99.8% | 100.0% | 100.0% | 98.6% | 80.7% | 57.4% |
| 400 | 36.6% | 45.0% | 68.5% | 93.0% | 99.3% | 99.6% | 98.4% | 98.2% | 99.6% | 96.1% | 69.1% | 44.3% |

## The rule with one part of it changed

A car that only needs a charge comes home between 15 and 20% battery (Chase, 2026-12-31). In a mild week, in the fast model, on 48 weeks a size, and on 144 or 336 where that does not settle it. A car whose sensors are due comes at once in every line. *Battery at the call* is the middle of all calls for a charge.

| a car comes home for a charge | largest fleet that holds | its weakest day | average wait | battery at the call | visits a car a day | the next size |
|---|---|---|---|---|---|---|
| the rule of this table: from 20% down before a rush for the chargers, at 15% at the latest | **400** | 144 of 144 Fridays | 0.6 min | 19% | 1.07 | 425: 317 of 336 Saturdays |
| without a plan: each car at 15%, and never earlier | **250** | 326 of 336 Saturdays | 0.2 min | 15% | 1.01 | 275: 310 of 336 Saturdays |
| the rule, and a car may come early at any hour, not only before a rush | **400** | 142 of 144 Saturdays | 1.0 min | 20% | 1.16 | 425: 316 of 336 Saturdays |
| the rule, and a car at 15% works on until its charger is about to open | **450** | 322 of 336 Saturdays | 1.6 min | 20% | 1.07 | 475: 123 of 144 Saturdays |
| the rule, and a check of each car once in 24 hours | **425** | 323 of 336 Saturdays | 1.6 min | 20% | 1.09 | 450: 125 of 144 Saturdays |
| the rule, and no car early for a sensor clean | **350** | 320 of 336 Saturdays | 0.3 min | 17% | 1.02 | 375: 310 of 336 Saturdays |

## The simple rule, without the plan

The live twin has called its cars home between 15 and 20% since 2027-01-02 (`db/migrations/0897`), and its planner is not switched on: a car comes at 15% at once, and from 20% down while a charger stands open that no other car needs, the emptiest car first. The fast model (`sweeps/simple.json`).

| season | largest fleet that holds | its weakest day | average wait | the next size | the live twin's 116 cars | with the plan |
|---|---|---|---|---|---|---|
| mild week | **275** | 143 of 144 Saturdays | 0.1 min | 300: 304 of 336 Saturdays | hold, 144 of 144 Fridays, 0.0 min on average | 400 |
| July week | **300** | 327 of 336 Saturdays | 0.2 min | 325: 316 of 336 Saturdays | hold, 144 of 144 Fridays, 0.0 min on average | 375 |
| January week | **125** | 323 of 336 Fridays | 0.4 min | 150: 128 of 144 Fridays | hold, 325 of 336 Fridays, 0.3 min on average | 125 |

In these files a car keeps 5% of its battery for the gate. The live software keeps a reserve of its own and counts 0.20 points of battery for each minute of the way home. With a reserve of 10%, which this rule needs there, every size in this table stands.

## What a return percentage costs

"Ultimately it will be up to the vehicle owner when they want their vehicle to return" (Chase, 2026-12-31). Each line is a depot whose cars all come home for a charge in one window: OTTO-Q picks the minute from the upper battery down, and calls the car at once at the lower one. A car that comes home fuller comes home more often, and the slow last part of its charge is a larger share of its stay. The fast model.

| a car comes home for a charge | largest fleet, mild week | largest fleet, July week | largest fleet, January week | visits a car a day, mild week | hours a car works a day, mild week |
|---|---|---|---|---|---|
| near 10%, or early at 20% at most (the rule until 2026-12-30) | **450** | **400** | **125** | 1.04 | 14.4 |
| **between 15 and 20% (the rule of this table)** | **400** | **375** | **125** | 1.07 | 14.4 |
| between 20 and 25% | **375** | **375** | **125** | 1.09 | 14.3 |
| between 25 and 30% | **375** | **375** | **125** | 1.15 | 14.3 |
| between 30 and 35% | **375** | **350** | **125** | 1.21 | 14.3 |
| between 35 and 40% | **350** | **350** | **125** | 1.27 | 14.3 |
| between 40 and 45% (about where the live twin called until 2027-01-01) | **350** | **275** | **125** | 1.35 | 14.3 |
| between 15 and 25% | **425** | **375** | **125** | 1.09 | 14.4 |
| between 15 and 30% | **425** | **400** | **125** | 1.11 | 14.3 |
| between 15 and 20%, and it works on at the lower one until its charger is about to open | **450** | **400** | **125** | 1.07 | 14.4 |
| at exactly 15%, one number and no window | **375** | **375** | **125** | 1.04 | 14.3 |
| at exactly 20%, one number and no window | **275** | **350** | **125** | 1.08 | 14.3 |
| at exactly 30%, one number and no window | **275** | **275** | **125** | 1.19 | 14.3 |

An owner may name one number and not a window. OTTO-Q then keeps it exactly and cannot bring the car home before a rush. In a mild week the depot then holds 375 cars at exactly 15% (400 with a window of five points above it), 275 cars at exactly 20% (375 with a window of five points above it), 275 cars at exactly 30% (375 with a window of five points above it). If only some owners choose another line, we expect a number between the lines. That is not played.

## How close the edge is

The sizes at the edge in a mild week, 48 weeks a size in the fast model, and up to 336 where 48 leave it open, the same weeks for every line, and only the charge changes. In the full twin each car has its own charging speed and uses its own share of energy. A size holds when its weakest day of the week holds at least 95 times in 100: that day stands beside the answer.

| what changes | 375 cars | 400 cars | 425 cars | 450 cars |
|---|---|---|---|---|
| as the sweeps have it | holds: Friday 144 of 144 | holds: Friday 144 of 144 | no: Saturday 317 of 336 |  |
| each car its own charging speed and thirst, the averages as they are | holds: Friday 144 of 144 | holds: Saturday 143 of 144 | holds: Saturday 320 of 336 | no: Saturday 119 of 144 |
| a change of cars half a minute shorter, as the full twin's days have it | holds: Saturday 143 of 144 | holds: Saturday 331 of 336 | holds: Saturday 321 of 336 | no: Saturday 298 of 336 |
| every charge 3% longer | holds: Friday 144 of 144 | holds: Saturday 325 of 336 | no: Saturday 307 of 336 |  |
| every charge 3% longer, and each car its own speed and thirst | holds: Friday 144 of 144 | holds: Saturday 323 of 336 | no: Saturday 122 of 144 |  |

## If the batteries are not new

In both programs a battery holds as much as a new one. The twin gives each car a battery that is 88 to 100% healthy, 96% on average, and lets that slow its charge, but not what it holds. Batteries that hold less, in a mild week, 48 weeks a size in the fast model, and up to 336 where 48 leave it open: a size holds when its weakest day of the week holds at least 95 times in 100.

| a battery holds | 325 cars | 350 cars | 375 cars | 400 cars | largest that holds |
|---|---|---|---|---|---|
| 96% of a new one |  |  | holds: Friday 144 of 144 | no: Saturday 319 of 336 | **375** |
| 90% of a new one | holds: Saturday 143 of 144 | holds: Friday 144 of 144 | holds: Friday 143 of 144 | no: Saturday 116 of 144 | **375** |

**What one small error does to the 400 cars**, from the last two tables, in the fast model: 425 if each car has its own charging speed and energy use; 400 if every charge takes 3% longer; 400 if both of these together; 375 if each battery holds 4% less than a new one. The two service bays carry about 470 cars as they are, by the calculation of 20,000 days: about 410 if every job there takes a tenth longer; about 380 if a repair takes 90 minutes on average, not 75.

## What to plan with, and what to promise

**A contract that runs all year: 250 cars** ("One size for the whole year", with its own 32 cases). Cars that come on top from month to month need the mild part of the year: **in mild weather, plan with 325 cars in all and promise 275, while nobody has measured the inputs.** In winter nothing comes on top: by the same test a January week holds 125. 400 is the most in mild weather with every input as it stands in inputs.md. 15 of them nobody has measured for this depot. Here they are off at the same time, for better or for worse: 32 cases, each with its own set of inputs drawn between a low and a high end, and the largest fleet that holds in a mild week in each case (the fast model, 48 weeks a size). 325 cars hold in 19 of the 32 cases, and 275 in 29. 28 of the 32 cases give 275 to 400, the least is 250 and the most 425. Over a whole year with its winter, 275 cars meet the standard on 94.4% of the days, 325 on 90.2% and 400 on 79.1%. 250 is the largest size played that does so on 95 of 100 days of the year. That counts all days together. By the test of the sizes above, each day of the week by itself, it is 200: with 250 cars 93 in 100 Saturdays of the year hold.

| fleet | 250 | 275 | 300 | 325 | 350 | 375 | 400 | 425 | 450 |
|---|---|---|---|---|---|---|---|---|---|
| holds in, of 32 cases | 32 | 29 | 25 | 19 | 15 | 10 | 5 | 1 | 0 |

Not in these cases: the two service bays (with twice the repairs they reach their limit at about 340 cars), a depot where a car waits for a technician, the riders at the busiest hour, the mix of cars, a charge to less than 100%, another return percentage, wrong drive times, cold and rain, a wash that calls a car home, dirt that stays on a parked car, energy lost in a charger, power that a car takes while it stands in the depot, and the time to send a car's data. None of these sizes counts the drive back to the riders either.

| input | low end | used here | high end | how much it moves the answer (-1 to 1) |
|---|---|---|---|---|
| miles a car a day, midweek | 125 | 143 | 170 | -0.62 |
| minutes of a charge, against those used | 0.9 | 1 | 1.2 | -0.54 |
| computer and sensors, kW | 0.6 | 1 | 1.6 | -0.34 |
| days between two washes of a car | 1.5 | 3 | 5 | -0.33 |
| dirt on the sensors a km (a car comes home at 0.35) | 0.0008 | 0.0016 | 0.0032 | -0.29 |
| energy to move the car a mile, kWh | 0.25 | 0.28 | 0.33 | +0.17 |
| minutes of a wash | 5 | 6.5 | 10 | +0.17 |
| what a battery holds, against a new one | 0.9 | 1 | 1 | +0.15 |
| minutes to change cars at a charger, against the 5.7 used | 0.8 | 1 | 1.6 | -0.08 |
| broken chargers at a time | 0.5 | 1.4 | 3 | -0.05 |
| repairs, against those used | 0.5 | 1 | 2 | -0.05 |
| reports of a dirty car, a car a day | 0.02 | 0.06 | 0.13 | +0.04 |
| a parked car in the city, kW | 0.3 | 0.5 | 1 | +0.03 |
| share of the drives home that meet a delay | 0.1 | 0.18 | 0.3 | -0.01 |
| how far from the depot cars work, km | 3 | 5 | 10 | -0.00 |

The last column is the rank correlation of the input with the answer, over 32 cases. Chance alone gives up to 0.35 either way, so only the inputs beyond that show clearly (2 of the 15).

## Three things that the twin takes the easy way

In both programs a car that leaves the depot can take a rider at once, a wash that falls due on the road calls no car home, and dirt dries off the sensors of a parked car. Here each of them is turned around, and then all three. A mild week, 48 weeks a size in the fast model, and up to 336 where 48 leave it open.
Called home at the very minute, the washes come in waves, mostly on a Tuesday, three days after the weekend's: the three wash bays are late then at sizes that the chargers carry with ease. So a second line lets OTTO-Q bring a car in ahead of time.

| what changes | largest fleet that holds | its weakest day | the next size |
|---|---|---|---|
| as it is | **400** | 144 of 144 Fridays | 425: 317 of 336 Saturdays |
| a car drives to the riders first, 11 to 12 minutes after each visit | **425** | 320 of 336 Saturdays | 450: 124 of 144 Saturdays |
| a wash that falls due calls the car home at that minute | **400** | 143 of 144 Saturdays | 425: 312 of 336 Saturdays |
| a wash that falls due calls the car home, and a car may come for it ahead of time while chargers and wash bays have room | **400** | 143 of 144 Saturdays | 425: 316 of 336 Saturdays |
| a parked car keeps its dirt | **425** | 323 of 336 Saturdays | 450: 128 of 144 Saturdays |
| all three, with the washes called ahead | **400** | 142 of 144 Saturdays | 425: 308 of 336 Saturdays |

The miles of the drive back are in the days all the same: a car drives as many miles a day here as the published figure, which has every mile in it. Only its minutes are not.

## What it is worth to plan each call home

The same depot, cars and riders in a mild week, and only the way a car is called home changes. The fast model.
The first line is not today's depot. It has every other fix of README.md, and it calls cars at 15% battery where the software called them at 40 to 45% until 2027-01-01.

| how a car is called home | largest fleet that holds | its days | the next size |
|---|---|---|---|
| Cars come in waves at night, as the software called them until 2027-01-01, but at 15% battery. It called them at 40 to 45% | **150** | 1007 of 1,008 | 175: 260 of 336 days, 96.4% within 30 minutes |
| Each car comes home at 15% battery, and nothing looks at the chargers first | **250** | 2342 of 2,352 | 275: 2325 of 2352 days, 99.8% within 30 minutes |
| Each car comes home from 20% battery down while a charger stands open for it, and at 15% at the latest: the simple rule, on in the live twin since 2027-01-02 | **275** | 1007 of 1,008 | 300: 2319 of 2352 days, 99.8% within 30 minutes |
| OTTO-Q plans the chargers, and calls a car from 20% down before a rush for them, at 15% at the latest: the rule of this table | **400** | 4694 of 4,704 | 425: 4669 of 4704 days, 99.9% within 30 minutes |
| The same, but a car at 15% works on until its charger is about to open | **450** | 2336 of 2,352 | 475: 975 of 1008 days, 99.4% within 30 minutes |
| The rule until 2026-12-30: near 10% battery, and early, at 20% at most, before a rush | **450** | 1005 of 1,008 | 475: 2309 of 2352 days, 99.7% within 30 minutes |

Planning tells on Fridays and Saturdays. Of the same 336 weeks with 400 cars, 336 Fridays and 330 Saturdays meet the standard with it. With the simple rule 263 Fridays and 171 Saturdays do, and with neither 216 Fridays and 92 Saturdays. On the other five days of the week each way meets it at least 326 times in 336. So one Friday that passes without planning proves nothing against it.

## Cars with dirty sensors

Until rules 9 the engine's own gate stood in front of this call: while the depot looked busy, a car whose sensors were due for a clean was refused, minute after minute, and worked on. On 4 days with 475 cars that held about half of them (48 to 59 in 100) for more than 30 minutes, the longest for 12.5 hours, and no figure showed it. An independent check found it. Now such a car is called at once. The planner sees the dirt coming, as it sees a battery run down, and before a rush for the chargers a car may come a little early for its clean, from 25% dirt. The largest fleet that holds in a mild week, each line on 336 weeks of the fast model:

| what changes | largest fleet that holds | the next size |
|---|---|---|
| the rule of this table | **400** | 425: 2330 of 2352 days, 99.8% within 30 minutes |
| a car with dirty sensors is held in the city until the chargers have room, as OTTO-Q did until 2027-01-01, and its wait counts | **275** | 300: 2310 of 2352 days, 99.2% within 30 minutes |
| no car comes early for a clean | **350** | 375: 2326 of 2352 days, 99.8% within 30 minutes |
| a car is called at 50% dirt, not 35% | **375** | 400: 992 of 1008 days, 99.7% within 30 minutes |
| no car ever comes home for dirty sensors alone | **325** | 350: 2323 of 2352 days, 99.8% within 30 minutes |
| rain dirties the sensors by the twin's own rule (10 mm makes a day 6 times as dirty) | **150** | 175: 304 of 336 days, 96.2% within 30 minutes |
| rain dirties them by a tenth of that | **300** | 325: 2285 of 2352 days, 96.6% within 30 minutes |

The twin's rule for rain never works (it looks for the day under another name), and the days of the full twin that count for a size were dry. So these sizes hold for days on which rain sends no car home for a sensor clean. How often a real robotaxi needs a clean that its own washers cannot do, dry and wet, is the thing to ask an operator.

## Faults, and where each is put right

No car works with an open fault, and none leaves the depot with one (Chase, 2026-12-30; `CLAUDE.md`, rule 9). On the 16 days of the full twin here 264 faults came up, 1 for each 21 days of a car. 11 came while the car was on its way home already, and each of the others called its car within 1 minute, but for 3 whose car could not drive after a collision and was towed. 112 needed a service bay. No car of the 6,683 that left had one open. The twin's list has 22 codes and counts all of them alike. `p4_codes.sql` sorts them: 17 are faults, and 5 are messages, such as "software update available" or "heavy rain", for which no car comes home. **The sorting is ours, until a car maker gives its own.** It decides what the depot carries (the calculation of 20,000 days):

| rule | cars at which 5 in 100 jobs start late: two bays | with a third bay |
|---|---|---|
| only the faults that need hands on the car take a bay, the others end at the charging post (here) | 470 | over 800 |
| every fault takes a bay | 260 | 530 |
| every code does, the messages too | 190 | - |
| as here, and a car with a battery or power fault, one repair in ten, waits there and charges after its repair (proposed) | 450 | - |
| as here, and every car whose fault needs a bay waits there and charges after its repair | 310 | - |
| one or two small codes may stay open, and the third takes a bay (rules 10, and the live twin until 2027-01-01) | 480 | - |

How often is the twin's own rate, 0.0001 a driving minute, from the disengagement reports of California's test cars. Nobody publishes how often a robotaxi has a fault.

## The two service bays, by a calculation of 20,000 days

At most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. On the average day of the week the two bays reach that mark at about 470 cars. A Saturday alone has more jobs, and there they reach it at about 420: with 400 cars 13.2 jobs come and 4.2 in 100 are late.

| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |
|---|---|---|---|---|---|---|---|
| 300 | 8.6 | 1.6% | 1.3 min | 7.3 | 34% | none yet | - |
| 350 | 10.1 | 2.3% | 1.8 min | 8.6 | 40% | 9 of 142 on 14 days | 2.6 to 14.4% |
| 375 | 10.8 | 2.8% | 2.3 min | 9.2 | 43% | 9 of 142 on 14 days | 2.6 to 14.4% |
| 400 | 11.5 | 3.3% | 2.6 min | 9.8 | 45% | 9 of 142 on 14 days | 2.6 to 14.4% |
| 425 | 12.2 | 3.8% | 3.0 min | 10.4 | 48% | 9 of 142 on 14 days | 2.6 to 14.4% |
| 450 | 12.9 | 4.5% | 3.6 min | 11.0 | 51% | 5 of 59 on 6 days | 2.7 to 23.7% |
| 475 | 13.7 | 5.2% | 4.1 min | 11.6 | 54% | none yet | - |
| 500 | 14.3 | 6.0% | 4.7 min | 12.2 | 57% | none yet | - |
| 550 | 15.8 | 7.9% | 6.3 min | 13.4 | 62% | none yet | - |
| 600 | 17.2 | 10.0% | 8.1 min | 14.6 | 68% | none yet | - |
| 650 | 18.6 | 12.6% | 10.2 min | 15.8 | 73% | none yet | - |

## The same days in both programs

Each full day played again in the fast model, from the same cars with the same batteries at 6 AM, the same riders and the same rules, 16 times with other chances. From rules 10 on each car also keeps its own energy use and charging speed. The share within 30 minutes is of all charges of the day. Days of older rules stand here for this comparison only: they do not count for a size.

| rules | cars | day | full twin: average / 95th / longest wait | within 30 min | fast model: average / 95th / longest | within 30 min, the least and the most of 16 | the day passes in the full twin; in the fast model | run |
|---|---|---|---|---|---|---|---|---|
| 12 | 116 | Saturday, -8 °C | 0.1 / 0 / 8 min | 100.0% of 272 | 0.5 / 4 / 15 min | 100.0% (100.0 to 100.0) | yes; 12 of 16 | `27e3b34f` |
| 12 | 300 | Saturday, 0 °C | 57.6 / 186 / 210 min | 41.7% of 554 | 69.6 / 187 / 208 min | 36.9% (33.8 to 40.1) | no; 0 of 16 | `79c0972d` |
| 12 | 300 | Saturday, 0 °C, with the plan for cold days | 2.9 / 11 / 41 min | 99.8% of 820 | 2.4 / 11 / 28 min | 99.9% (99.6 to 100.0) | yes; 14 of 16 | `b011e609` |
| 12 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 185 | 0.0 / 0 / 1 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `710d1b74` |
| 12 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 205 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `10e335f4` |
| 12 | 375 | Saturday, 14 °C | 1.6 / 9 / 15 min | 100.0% of 518 | 1.2 / 8 / 17 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `70f307fa` |
| 12 | 375 | Friday, 19.8 °C | 1.4 / 8 / 14 min | 100.0% of 472 | 0.8 / 5 / 14 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `37eb6f9b` |
| 12 | 375 | Saturday, 19.8 °C | 1.2 / 9 / 16 min | 100.0% of 494 | 0.6 / 4 / 15 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `37eb6f9b` |
| 12 | 375 | Sunday, 19.8 °C | 0.1 / 1 / 7 min | 100.0% of 392 | 0.1 / 1 / 5 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `37eb6f9b` |
| 12 | 375 | Friday, 19.8 °C, without planning | 1.2 / 8 / 18 min | 100.0% of 462 | 0.7 / 5 / 18 min | 99.8% (98.3 to 100.0) | yes; 16 of 16 | `7f0eccb3` |
| 12 | 375 | Friday, 19.8 °C, without planning | 0.5 / 3 / 14 min | 100.0% of 461 | 0.8 / 6 / 18 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `9e12ed37` |
| 12 | 375 | Saturday, 19.8 °C, without planning | 2.1 / 11 / 22 min | 100.0% of 491 | 6.2 / 35 / 48 min | 92.2% (84.5 to 100.0) | yes; 6 of 16 | `9e12ed37` |
| 12 | 375 | Wednesday, 19.8 °C | 0.2 / 1 / 7 min | 100.0% of 374 | 0.0 / 0 / 3 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `a124b13d` |
| 12 | 375 | Friday, 19.8 °C | 1.6 / 10 / 26 min | 100.0% of 467 | 0.6 / 5 / 14 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `db5120f0` |
| 12 | 375 | Saturday, 19.8 °C | 1.2 / 9 / 18 min | 100.0% of 488 | 0.4 / 3 / 14 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `db5120f0` |
| 12 | 375 | Sunday, 19.8 °C | 0.2 / 1 / 7 min | 100.0% of 388 | 0.2 / 1 / 9 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `db5120f0` |
| 12 | 400 | Friday, 19.8 °C | 0.7 / 5 / 10 min | 100.0% of 508 | 1.2 / 8 / 17 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `2eb37e8d` |
| 12 | 400 | Saturday, 19.8 °C | 1.6 / 8 / 72 min | 99.8% of 524 | 2.0 / 11 / 22 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `2eb37e8d` |
| 12 | 400 | Sunday, 19.8 °C | 0.3 / 2 / 17 min | 100.0% of 413 | 0.3 / 2 / 11 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `2eb37e8d` |
| 12 | 400 | Friday, 19.8 °C | 2.8 / 14 / 23 min | 100.0% of 527 | 1.6 / 10 / 21 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `d5c75533` |
| 12 | 400 | Saturday, 19.8 °C | 3.0 / 13 / 22 min | 100.0% of 514 | 1.9 / 11 / 21 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `d5c75533` |
| 12 | 400 | Sunday, 19.8 °C | 0.2 / 1 / 13 min | 100.0% of 426 | 0.2 / 1 / 9 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `d5c75533` |
| 12 | 375 | Saturday, 27.1 °C | 2.8 / 12 / 17 min | 100.0% of 510 | 1.5 / 10 / 21 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `d58351dd` |
| 11 | 116 | Saturday, -8 °C | 0.0 / 0 / 1 min | 100.0% of 280 | 0.6 / 4 / 15 min | 100.0% (100.0 to 100.0) | yes; 13 of 16 | `0da93ad7` |
| 11 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 181 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `3700a6c6` |
| 11 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 195 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `6bdcfd87` |
| 11 | 450 | Saturday, 14 °C | 7.1 / 40 / 133 min | 94.1% of 606 | 8.5 / 40 / 113 min | 92.3% (81.3 to 99.8) | no; 5 of 16 | `6fff2050` |
| 11 | 450 | Friday, 19.8 °C | 1.6 / 9 / 13 min | 100.0% of 570 | 2.0 / 10 / 20 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Saturday, 19.8 °C | 3.6 / 12 / 24 min | 100.0% of 609 | 3.4 / 12 / 23 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Sunday, 19.8 °C | 0.7 / 6 / 11 min | 100.0% of 445 | 0.5 / 3 / 13 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03fa9600` |
| 11 | 450 | Wednesday, 19.8 °C | 1.0 / 7 / 21 min | 100.0% of 445 | 1.1 / 8 / 31 min | 99.6% (99.5 to 99.6) | yes; 16 of 16 | `076de5b0` |
| 11 | 450 | Friday, 19.8 °C, without planning | 11.8 / 43 / 100 min | 88.2% of 527 | 10.3 / 38 / 52 min | 88.2% (75.2 to 97.9) | no; 4 of 16 | `ab689f59` |
| 11 | 450 | Friday, 19.8 °C | 4.5 / 14 / 24 min | 100.0% of 558 | 3.4 / 12 / 22 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 450 | Saturday, 19.8 °C | 3.4 / 10 / 16 min | 100.0% of 566 | 3.2 / 12 / 23 min | 99.9% (98.8 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 450 | Sunday, 19.8 °C | 1.1 / 7 / 18 min | 100.0% of 463 | 0.9 / 7 / 17 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `c4933f1b` |
| 11 | 400 | Saturday, 27.1 °C | 2.1 / 10 / 18 min | 100.0% of 541 | 3.2 / 13 / 22 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `231f2e0e` |
| 10 | 116 | Saturday, -8 °C | 0.0 / 0 / 4 min | 100.0% of 268 | 0.6 / 5 / 16 min | 100.0% (99.6 to 100.0) | yes; 12 of 16 | `666e6c5a` |
| 10 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 2 min | 100.0% of 176 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `03222382` |
| 10 | 125 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 190 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `526bc43a` |
| 10 | 450 | Saturday, 14 °C | 20.8 / 105 / 186 min | 79.6% of 589 | 17.6 / 90 / 129 min | 81.4% (74.7 to 89.2) | no; 0 of 16 | `229c00de` |
| 10 | 450 | Friday, 19.8 °C | 2.4 / 10 / 15 min | 100.0% of 546 | 1.8 / 10 / 19 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Saturday, 19.8 °C | 2.2 / 10 / 17 min | 100.0% of 558 | 2.6 / 11 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `591c3895` |
| 10 | 450 | Friday, 19.8 °C, without planning | 8.0 / 36 / 55 min | 92.9% of 521 | 9.0 / 35 / 49 min | 91.1% (76.2 to 100.0) | no; 8 of 16 | `a7b423b7` |
| 10 | 450 | Wednesday, 19.8 °C | 0.7 / 5 / 14 min | 100.0% of 434 | 0.9 / 6 / 15 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f795ef5d` |
| 10 | 450 | Friday, 19.8 °C | 2.3 / 12 / 20 min | 100.0% of 549 | 1.9 / 10 / 20 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 450 | Saturday, 19.8 °C | 3.1 / 11 / 19 min | 100.0% of 567 | 3.6 / 13 / 23 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `f8d39310` |
| 10 | 400 | Saturday, 27.1 °C | 3.7 / 12 / 18 min | 100.0% of 523 | 3.6 / 13 / 23 min | 100.0% (99.8 to 100.0) | yes; 16 of 16 | `134975da` |
| 9 | 116 | Saturday, 4.2 °C | 0.0 / 0 / 1 min | 100.0% of 181 | 0.0 / 0 / 0 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `66293674` |
| 9 | 475 | Friday, 19.8 °C | 23.2 / 126 / 748 min | 82.2% of 534 | 50.9 / 321 / 806 min | 77.2% (74.1 to 79.8) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Saturday, 19.8 °C | 31.5 / 206 / 650 min | 80.3% of 559 | 38.6 / 252 / 643 min | 79.7% (76.7 to 83.2) | no; 0 of 16 | `8b5e7104` |
| 9 | 475 | Friday, 19.8 °C | 22.8 / 143 / 529 min | 85.6% of 555 | 45.2 / 298 / 746 min | 79.0% (77.4 to 82.2) | no; 0 of 16 | `c9a67dcb` |
| 9 | 475 | Saturday, 19.8 °C | 31.1 / 232 / 483 min | 84.8% of 546 | 39.5 / 281 / 696 min | 81.8% (76.8 to 85.3) | no; 0 of 16 | `c9a67dcb` |
| 9 | 425 | Saturday, 27.1 °C | 40.7 / 263 / 811 min | 83.5% of 527 | 48.4 / 306 / 873 min | 79.6% (77.0 to 81.6) | no; 0 of 16 | `56c9f8fc` |
| 8 | 475 | Friday, 19.8 °C | 2.9 / 11 / 16 min | 100.0% of 537 | 1.4 / 8 / 18 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `ddd2edc1` |
| 8 | 425 | Saturday, 27.1 °C | 3.3 / 11 / 16 min | 100.0% of 571 | 2.4 / 11 / 21 min | 100.0% (100.0 to 100.0) | yes; 16 of 16 | `5de93f0f` |
| 6 | 450 | Wednesday, 4.2 °C | 25.6 / 97 / 143 min | 73.3% of 555 | 8.4 / 28 / 73 min | 95.2% (84.9 to 99.8) | no; 11 of 16 | `47d83c15` |
| 6 | 550 | Saturday, 19.8 °C | 9.5 / 41 / 174 min | 94.5% of 578 | 11.2 / 34 / 132 min | 93.6% (80.1 to 98.0) | no; 11 of 16 | `cc74a87e` |
| 6 | 550 | Sunday, 19.8 °C | 2.6 / 11 / 20 min | 100.0% of 565 | 2.8 / 12 / 27 min | 99.9% (99.5 to 100.0) | yes; 16 of 16 | `f70fb0ce` |
| 6 | 625 | Wednesday, 19.8 °C | 4.5 / 13 / 30 min | 100.0% of 586 | 5.5 / 17 / 82 min | 99.0% (97.5 to 99.8) | no; 16 of 16 | `5a9a42d6` |
| 6 | 625 | Wednesday, 19.8 °C | 4.2 / 12 / 23 min | 100.0% of 610 | 6.1 / 18 / 65 min | 98.6% (97.0 to 99.2) | yes; 16 of 16 | `9cd97ff3` |
| 6 | 600 | Wednesday, 27.1 °C | 4.7 / 13 / 34 min | 99.8% of 606 | 8.1 / 23 / 112 min | 97.6% (91.7 to 99.8) | yes; 14 of 16 | `3510b12e` |
| 5 | 450 | Wednesday, 4.2 °C | 6.3 / 41 / 87 min | 91.2% of 571 | 7.6 / 43 / 98 min | 91.2% (76.0 to 99.1) | no; 6 of 16 | `00867e5e` |
| 5 | 650 | Wednesday, 19.8 °C | 8.7 / 40 / 90 min | 91.3% of 575 | 23.3 / 95 / 263 min | 76.1% (64.4 to 84.0) | no; 0 of 16 | `2a3253e2` |
| 5 | 600 | Wednesday, 27.1 °C | 1.3 / 6 / 13 min | 100.0% of 597 | 7.1 / 34 / 155 min | 93.8% (82.2 to 99.2) | yes; 9 of 16 | `5dbe4dd4` |

The energy of the same days, for the days whose cars bring their own energy use and charging speed:

| cars | day | a car used: full twin / fast model | the fleet's battery at the end: full twin | fast model, and the least and the most of 16 | run |
|---|---|---|---|---|---|
| 116 | Saturday, -8 °C | 178.1 / 176.6 kWh | 71.1% | 71.6% (68.7 to 74.5) | `0da93ad7` |
| 116 | Saturday, -8 °C | 176.4 / 176.0 kWh | 72.6% | 69.8% (66.4 to 72.2) | `27e3b34f` |
| 116 | Saturday, -8 °C | 178.0 / 176.5 kWh | 70.8% | 71.0% (68.2 to 73.5) | `666e6c5a` |
| 300 | Saturday, 0 °C | 134.9 / 133.6 kWh | 57.8% | 53.0% (50.5 to 54.2) | `79c0972d` |
| 300 | Saturday, 0 °C, with the plan for cold days | 137.9 / 139.3 kWh | 58.2% | 58.9% (57.9 to 60.5) | `b011e609` |
| 116 | Saturday, 4.2 °C | 119.6 / 119.2 kWh | 62.3% | 61.1% (56.6 to 64.2) | `03222382` |
| 116 | Saturday, 4.2 °C | 118.8 / 119.1 kWh | 66.0% | 62.0% (58.8 to 66.9) | `3700a6c6` |
| 116 | Saturday, 4.2 °C | 118.8 / 118.9 kWh | 67.5% | 65.0% (61.0 to 69.0) | `710d1b74` |
| 125 | Saturday, 4.2 °C | 119.3 / 119.4 kWh | 68.8% | 67.7% (63.6 to 72.8) | `10e335f4` |
| 125 | Saturday, 4.2 °C | 119.6 / 119.5 kWh | 66.2% | 65.0% (62.8 to 67.1) | `526bc43a` |
| 125 | Saturday, 4.2 °C | 119.9 / 119.3 kWh | 64.6% | 64.2% (61.7 to 67.0) | `6bdcfd87` |
| 375 | Saturday, 14 °C | 90.5 / 91.0 kWh | 65.6% | 65.4% (64.2 to 66.5) | `70f307fa` |
| 450 | Saturday, 14 °C | 91.1 / 91.7 kWh | 62.3% | 63.0% (61.1 to 64.7) | `229c00de` |
| 450 | Saturday, 14 °C | 91.5 / 91.9 kWh | 62.5% | 63.2% (60.4 to 64.5) | `6fff2050` |
| 375 | Friday, 19.8 °C | 82.9 / 83.2 kWh | 65.0% | 65.6% (64.4 to 66.8) | `37eb6f9b` |
| 375 | Saturday, 19.8 °C | 83.8 / 84.3 kWh | 65.5% | 66.7% (65.9 to 67.8) | `37eb6f9b` |
| 375 | Sunday, 19.8 °C | 64.2 / 64.1 kWh | 71.5% | 72.3% (70.8 to 74.4) | `37eb6f9b` |
| 375 | Friday, 19.8 °C, without planning | 83.1 / 83.1 kWh | 66.8% | 66.7% (64.8 to 68.2) | `7f0eccb3` |
| 375 | Friday, 19.8 °C, without planning | 83.2 / 83.1 kWh | 66.3% | 67.3% (66.3 to 68.1) | `9e12ed37` |
| 375 | Saturday, 19.8 °C, without planning | 83.6 / 84.0 kWh | 69.6% | 69.8% (68.3 to 71.1) | `9e12ed37` |
| 375 | Wednesday, 19.8 °C | 67.1 / 68.1 kWh | 69.8% | 71.2% (69.9 to 72.1) | `a124b13d` |
| 375 | Friday, 19.8 °C | 83.2 / 83.7 kWh | 66.7% | 66.5% (64.3 to 67.8) | `db5120f0` |
| 375 | Saturday, 19.8 °C | 85.0 / 84.7 kWh | 64.4% | 65.1% (63.6 to 66.4) | `db5120f0` |
| 375 | Sunday, 19.8 °C | 64.5 / 64.5 kWh | 70.5% | 71.9% (70.8 to 73.3) | `db5120f0` |
| 400 | Friday, 19.8 °C | 83.6 / 83.8 kWh | 66.3% | 66.7% (65.2 to 68.0) | `2eb37e8d` |
| 400 | Saturday, 19.8 °C | 84.7 / 84.8 kWh | 65.4% | 66.1% (64.7 to 67.9) | `2eb37e8d` |
| 400 | Sunday, 19.8 °C | 64.5 / 64.5 kWh | 71.4% | 72.4% (71.5 to 73.3) | `2eb37e8d` |
| 400 | Friday, 19.8 °C | 83.2 / 83.4 kWh | 67.0% | 66.4% (65.3 to 67.6) | `d5c75533` |
| 400 | Saturday, 19.8 °C | 84.1 / 84.2 kWh | 66.1% | 66.4% (65.4 to 67.9) | `d5c75533` |
| 400 | Sunday, 19.8 °C | 64.4 / 64.2 kWh | 72.1% | 72.8% (71.5 to 74.2) | `d5c75533` |
| 450 | Friday, 19.8 °C | 83.5 / 83.9 kWh | 64.2% | 64.2% (63.2 to 65.9) | `03fa9600` |
| 450 | Saturday, 19.8 °C | 84.5 / 84.9 kWh | 65.2% | 64.2% (62.8 to 65.7) | `03fa9600` |
| 450 | Sunday, 19.8 °C | 64.8 / 64.6 kWh | 69.1% | 69.9% (68.9 to 71.2) | `03fa9600` |
| 450 | Wednesday, 19.8 °C | 67.8 / 68.4 kWh | 67.8% | 67.6% (66.2 to 69.8) | `076de5b0` |
| 450 | Friday, 19.8 °C | 83.6 / 83.8 kWh | 62.6% | 63.8% (63.0 to 64.7) | `591c3895` |
| 450 | Saturday, 19.8 °C | 84.4 / 84.9 kWh | 61.2% | 63.4% (62.5 to 65.3) | `591c3895` |
| 450 | Friday, 19.8 °C, without planning | 83.3 / 83.5 kWh | 65.3% | 65.3% (64.2 to 66.1) | `a7b423b7` |
| 450 | Friday, 19.8 °C, without planning | 83.5 / 83.5 kWh | 64.7% | 63.8% (61.8 to 65.5) | `ab689f59` |
| 450 | Friday, 19.8 °C | 83.8 / 84.2 kWh | 64.1% | 63.8% (62.5 to 65.7) | `c4933f1b` |
| 450 | Saturday, 19.8 °C | 85.1 / 85.2 kWh | 62.5% | 63.7% (62.1 to 65.5) | `c4933f1b` |
| 450 | Sunday, 19.8 °C | 65.1 / 65.0 kWh | 70.1% | 70.7% (69.5 to 72.0) | `c4933f1b` |
| 450 | Wednesday, 19.8 °C | 67.6 / 68.5 kWh | 68.7% | 68.9% (67.6 to 71.6) | `f795ef5d` |
| 450 | Friday, 19.8 °C | 84.1 / 84.2 kWh | 62.6% | 63.7% (62.4 to 65.0) | `f8d39310` |
| 450 | Saturday, 19.8 °C | 85.6 / 85.2 kWh | 62.2% | 63.5% (62.7 to 64.2) | `f8d39310` |
| 375 | Saturday, 27.1 °C | 88.7 / 89.0 kWh | 67.3% | 67.2% (65.9 to 68.1) | `d58351dd` |
| 400 | Saturday, 27.1 °C | 89.1 / 89.5 kWh | 64.2% | 65.2% (64.3 to 66.2) | `134975da` |
| 400 | Saturday, 27.1 °C | 88.8 / 89.4 kWh | 64.1% | 65.3% (63.9 to 66.5) | `231f2e0e` |

## The full twin's days: mild week

Service bays, all these days together: 93.1% of the 130 jobs that came by themselves started within 30 minutes, the longest wait 66.0 minutes (151 jobs more were upkeep that started ahead of its day). The full twin played this size on 6 days. On the average of them, 55 of its 400 cars were out for more than 25 hours at one time, and 5 did not come to the depot in the 24 hours. The longest time out was 35.6 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 5,821 visits came in with less than 5%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 375 | Wednesday | base | yes | 0.2 / 1.0 / 7.0 min | 100.0% of 374 | 0.2 / 7.0 min | 0.7 / 6.2 min | 84.6% of 13 | 0, 0, 2 | 11 / 8.4 | 99.8% | 93.0% | 15.5 | 25.2 MWh / 2.1 MW | 144.6 | 69.65 to 69.8% | `a124b13d` |
| 375 | Friday | base | yes | 1.4 / 8.0 / 14.0 min | 100.0% of 472 | 1.4 / 14.0 min | 0.8 / 7.2 min | 100.0% of 14 | 0, 0, 0 | 7 / 8.4 | 99.7% | 92.1% | 19.0 | 29.7 MWh / 2.1 MW | 181.2 | 68.74 to 65.04% | `37eb6f9b` |
| 375 | Saturday | base | yes | 1.2 / 9.0 / 16.0 min | 100.0% of 494 | 1.2 / 16.0 min | 0.6 / 4.0 min | 100.0% of 16 | 0, 0, 0 | 11 / 8.4 | 99.7% | 91.7% | 20.3 | 31.5 MWh / 1.9 MW | 182.0 | 65.04 to 65.53% | `37eb6f9b` |
| 375 | Sunday | base | yes | 0.1 / 1.0 / 7.0 min | 100.0% of 392 | 0.1 / 7.0 min | 0.6 / 6.0 min | 100.0% of 3 | 0, 0, 0 | 15 / 8.4 | 99.8% | 93.4% | 16.4 | 26.2 MWh / 1.9 MW | 137.7 | 65.53 to 71.51% | `37eb6f9b` |
| 375 | Friday | base | yes | 1.6 / 10.0 / 26.0 min | 100.0% of 467 | 1.6 / 26.0 min | 0.6 / 5.2 min | 100.0% of 8 | 0, 0, 0 | 6 / 8.4 | 99.8% | 92.1% | 19.2 | 30.4 MWh / 2.2 MW | 180.6 | 68.75 to 66.68% | `db5120f0` |
| 375 | Saturday | base | yes | 1.2 / 9.0 / 18.0 min | 100.0% of 488 | 1.2 / 18.0 min | 0.5 / 1.0 min | 80.0% of 10 | 0, 0, 2 | 9 / 8.4 | 99.8% | 91.8% | 20.1 | 30.9 MWh / 2.0 MW | 183.2 | 66.68 to 64.39% | `db5120f0` |
| 375 | Sunday | base | yes | 0.2 / 1.0 / 7.0 min | 100.0% of 388 | 0.2 / 7.0 min | 0.7 / 6.2 min | 100.0% of 7 | 0, 0, 0 | 19 / 8.4 | 99.9% | 93.1% | 16.5 | 26.2 MWh / 2.0 MW | 137.0 | 64.39 to 70.52% | `db5120f0` |
| 400 | Friday | base | yes | 2.8 / 14.0 / 23.0 min | 100.0% of 527 | 2.8 / 23.0 min | 0.8 / 6.2 min | 90.9% of 11 | 0, 0, 1 | 9 / 9 | 99.8% | 91.6% | 21.5 | 32.9 MWh / 2.1 MW | 181.6 | 67.76 to 66.96% | `d5c75533` |
| 400 | Saturday | base | yes | 3.0 / 13.0 / 22.0 min | 100.0% of 514 | 3.0 / 22.0 min | 0.6 / 5.0 min | 100.0% of 12 | 0, 0, 0 | 2 / 9 | 99.7% | 91.7% | 21.6 | 33.1 MWh / 2.4 MW | 182.3 | 66.96 to 66.14% | `d5c75533` |
| 400 | Sunday | base | yes | 0.2 / 1.0 / 13.0 min | 100.0% of 426 | 0.2 / 13.0 min | 0.7 / 4.2 min | 100.0% of 5 | 0, 0, 0 | 17 / 9 | 99.9% | 93.3% | 17.9 | 27.9 MWh / 1.9 MW | 137.9 | 66.14 to 72.14% | `d5c75533` |
| 400 | Friday | base | yes | 0.7 / 5.0 / 10.0 min | 100.0% of 508 | 0.7 / 10.0 min | 0.7 / 6.2 min | 100.0% of 11 | 0, 0, 0 | 11 / 9 | 99.8% | 91.8% | 21.5 | 32.0 MWh / 1.9 MW | 181.4 | 69.77 to 66.34% | `2eb37e8d` |
| 400 | Saturday | base | yes | 1.6 / 8.0 / 72.0 min | 99.8% of 524 | 1.6 / 72.0 min | 0.7 / 10.0 min | 69.2% of 13 | 1, 0, 4 | 14 / 9 | 99.6% | 91.4% | 22.0 | 33.4 MWh / 2.0 MW | 183.3 | 66.34 to 65.43% | `2eb37e8d` |
| 400 | Sunday | base | yes | 0.3 / 2.0 / 17.0 min | 100.0% of 413 | 0.3 / 17.0 min | 0.7 / 4.0 min | 100.0% of 7 | 0, 0, 0 | 17 / 9 | 99.9% | 92.9% | 18.0 | 28.0 MWh / 1.9 MW | 137.3 | 65.43 to 71.38% | `2eb37e8d` |
| 375 | Friday | no planner: each car comes home at its lowest battery, whatever the chargers do | yes | 1.2 / 8.0 / 18.0 min | 100.0% of 462 | 1.2 / 18.0 min | 0.7 / 9.0 min | 90.0% of 10 | 0, 0, 1 | 8 / 8.4 | 99.9% | 92.1% | 19.4 | 31.1 MWh / 2.3 MW | 181.6 | 66.79 to 66.79% | `7f0eccb3` |
| 375 | Friday | no planner: each car comes home at its lowest battery, whatever the chargers do | yes | 0.5 / 3.0 / 14.0 min | 100.0% of 461 | 0.5 / 14.0 min | 0.6 / 5.0 min | 63.6% of 11 | 0, 0, 4 | 12 / 8.4 | 99.9% | 92.1% | 19.2 | 30.8 MWh / 2.2 MW | 181.8 | 67.18 to 66.31% | `9e12ed37` |
| 375 | Saturday | no planner: each car comes home at its lowest battery, whatever the chargers do | yes | 2.1 / 11.0 / 22.0 min | 100.0% of 491 | 2.1 / 22.0 min | 0.7 / 9.5 min | 100.0% of 15 | 0, 0, 0 | 11 / 8.4 | 99.8% | 91.7% | 20.5 | 32.5 MWh / 2.1 MW | 182.1 | 66.31 to 69.62% | `9e12ed37` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 375 | Wednesday | 0.2 / 7.0 min | 100.0% | 89: 0 | 0.2 / 6.0 min | 17 (8) | 99.8% | 99.7% | 0.0 | 235 | `a124b13d` |
| 375 | Friday | 1.4 / 14.0 min | 100.0% | 99: 0 | 0.7 / 8.0 min | 22 (10) | 99.7% | 91.8% | 8.0 | 200 | `37eb6f9b` |
| 375 | Saturday | 1.2 / 16.0 min | 100.0% | 70: 0 | 0.8 / 12.0 min | 27 (13) | 99.7% | 88.2% | 11.0 | 199 | `37eb6f9b` |
| 375 | Sunday | 0.1 / 7.0 min | 100.0% | 87: 0 | 0.1 / 7.0 min | 9 (2) | 99.8% | 99.8% | 0.0 | 226 | `37eb6f9b` |
| 375 | Friday | 1.6 / 26.0 min | 100.0% | 101: 0 | 1.0 / 23.0 min | 15 (8) | 99.8% | 91.8% | 8.0 | 197 | `db5120f0` |
| 375 | Saturday | 1.2 / 18.0 min | 100.0% | 87: 0 | 1.8 / 16.0 min | 19 (9) | 99.8% | 88.3% | 11.0 | 199 | `db5120f0` |
| 375 | Sunday | 0.2 / 7.0 min | 100.0% | 83: 0 | 0.0 / 4.0 min | 15 (5) | 99.9% | 99.8% | 0.0 | 236 | `db5120f0` |
| 400 | Friday | 2.8 / 23.0 min | 100.0% | 83: 0 | 3.2 / 22.0 min | 22 (10) | 99.8% | 92.0% | 8.0 | 215 | `d5c75533` |
| 400 | Saturday | 3.0 / 22.0 min | 100.0% | 72: 0 | 3.1 / 21.0 min | 24 (10) | 99.7% | 88.4% | 11.0 | 216 | `d5c75533` |
| 400 | Sunday | 0.2 / 13.0 min | 100.0% | 87: 0 | 0.2 / 9.0 min | 12 (3) | 99.9% | 99.8% | 0.0 | 250 | `d5c75533` |
| 400 | Friday | 0.7 / 10.0 min | 100.0% | 81: 0 | 0.8 / 7.0 min | 19 (9) | 99.8% | 92.0% | 8.0 | 213 | `2eb37e8d` |
| 400 | Saturday | 1.6 / 72.0 min | 99.8% | 81: 0 | 2.2 / 72.0 min | 21 (7) | 99.6% | 88.3% | 11.0 | 198 | `2eb37e8d` |
| 400 | Sunday | 0.3 / 17.0 min | 100.0% | 94: 0 | 0.7 / 17.0 min | 16 (6) | 99.9% | 99.8% | 0.0 | 258 | `2eb37e8d` |
| 375 | Friday | 1.2 / 18.0 min | 100.0% | 130: 0 | 1.0 / 17.0 min | 16 (7) | 99.9% | 91.9% | 8.0 | 199 | `7f0eccb3` |
| 375 | Friday | 0.5 / 14.0 min | 100.0% | 126: 0 | 0.5 / 14.0 min | 18 (8) | 99.9% | 91.9% | 8.0 | 199 | `9e12ed37` |
| 375 | Saturday | 2.1 / 22.0 min | 100.0% | 129: 0 | 1.7 / 16.0 min | 27 (12) | 99.8% | 88.3% | 11.0 | 171 | `9e12ed37` |

## The full twin's days: July week

Service bays, all these days together: 100.0% of the 12 jobs that came by themselves started within 30 minutes, the longest wait 21.0 minutes (11 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. On that day 45 of its 375 cars were out for more than 25 hours at one time, and 2 did not come to the depot in the 24 hours. The longest time out was 33.9 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 495 visits came in with less than 5%.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 375 | Saturday | base | yes | 2.8 / 12.0 / 17.0 min | 100.0% of 510 | 2.8 / 17.0 min | 0.6 / 5.0 min | 100.0% of 12 | 0, 0, 0 | 10 / 8.4 | 99.5% | 91.1% | 20.9 | 33.4 MWh / 2.0 MW | 181.9 | 66.59 to 67.33% | `d58351dd` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 375 | Saturday | 2.9 / 17.0 min | 100.0% | 82: 0 | 3.1 / 17.0 min | 14 (8) | 99.5% | 88.0% | 11.0 | 209 | `d58351dd` |

## The full twin's days: January week

Service bays, all these days together: 100.0% of the 8 jobs that came by themselves started within 30 minutes, the longest wait 1.0 minutes (4 jobs more were upkeep that started ahead of its day). The full twin played this size on 1 day. No car was out for more than 25 hours at one time, and each came to the depot in the 24 hours. The longest time out was 23.2 hours. A car keeps 5% of its battery for the gate, or more in the cold. None of the 386 visits came in with less than 5%. 23 of the 304 calls for a charge alone came above 20% battery, the highest at 31.4%: cars with a small battery or a long way home, which need more of it to get there in the cold. None of them was called early.

| cars | day | rules | pass | charge wait: average / 95th / longest | within 30 | of them at the gate: average / longest | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | base | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 185 | 0.0 / 1.0 min | 0.6 / 1.2 min | 100.0% of 3 | 0, 0, 0 | 3 / 2.6 | 98.5% | 89.4% | 8.3 | 13.8 MWh / 1.3 MW | 181.4 | 66.81 to 67.54% | `710d1b74` |
| 125 | Saturday | base | yes | 0.0 / 0.0 / 1.0 min | 100.0% of 205 | 0.0 / 1.0 min | 0.5 / 1.0 min | 100.0% of 5 | 0, 0, 0 | 1 / 2.8 | 98.6% | 89.2% | 9.2 | 15.4 MWh / 1.2 MW | 181.5 | 64.8 to 68.79% | `10e335f4` |

The same days by harder questions. *From the need*: the wait for a charger from the first minute at which the car was at its calling line or its sensors were due, whether it was still earning then or not. *All riders*: how much of what riders would take in the 24 hours the fleet gave them, if what they ask for above 90% of the fleet counts too.

| cars | day | from the need: average / longest | within 30 | cars with sensors due: called later than due | their wait: average / longest | faults that came up (in a service bay) | riders' hours met | of all riders | hours in which they ask for more than 90% | parked elsewhere, the most by night | run |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday | 0.0 / 1.0 min | 100.0% | 28: 0 | 0.0 / 0.0 min | 4 (1) | 98.5% | 87.0% | 11.0 | 55 | `710d1b74` |
| 125 | Saturday | 0.0 / 1.0 min | 100.0% | 30: 0 | 0.0 / 1.0 min | 8 (3) | 98.6% | 87.0% | 11.0 | 63 | `10e335f4` |

## Single days at another air, in the full twin

One day cannot judge a size, so none of these counts above. They test the fast model on the kind of day that decides a size. The fast model played each of them again from the same cars at 6 AM, 16 times with other chances.

Riders' hours are those from 8 AM to 10 PM. In brackets, on a day on which riders got less than 97% of them: what the same cars would give them in a depot with a charger for every car, by the fast model. The day is judged against that.

| cars | day | average air | holds in the full twin | charge wait: average / 95th / longest | within 30 | riders' hours met | battery | fast model: passes, average wait, within 30 (the least and the most of 16) | run |
|---|---|---|---|---|---|---|---|---|---|
| 116 | Saturday, January | -8 °C | yes | 0.1 / 0.0 / 8.0 min | 100.0% of 272 | 93.6% (93.4%) | 68.16 to 72.56% | 12 of 16, 0.5 min, 100.0% (100.0 to 100.0) | `27e3b34f` |
| 300 | Saturday, January | 0 °C | no: charge, every job, no car left at the gate | 57.6 / 186.0 / 210.0 min | 41.7% of 554 | 97.9% (96.6%) | 59.49 to 57.82% | 0 of 16, 69.6 min, 36.9% (33.8 to 40.1) | `79c0972d` |
| 300 | Saturday, January, with the plan for cold days | 0 °C | yes | 2.9 / 11.0 / 41.0 min | 99.8% of 820 | 95.3% (97.3%) | 58.59 to 58.18% | 14 of 16, 2.4 min, 99.9% (99.6 to 100.0) | `b011e609` |
| 375 | Saturday, mild | 14 °C, 11 mm of rain | yes | 1.6 / 9.0 / 15.0 min | 100.0% of 518 | 99.4% | 65.55 to 65.58% | 16 of 16, 1.2 min, 100.0% (100.0 to 100.0) | `70f307fa` |

## Many cars at once, by fleet size

At 5 PM on a mild Wednesday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, 24 days a line.
The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.

| cars in the fleet | 10 at once | 20 at once | 30 at once | 40 at once | 60 at once | 80 at once | the most at once with 95 in 100 within 30 minutes |
|---|---|---|---|---|---|---|---|
| 100 | 0.0 min, 100 | 0.0 min, 100 | 2.6 min, 98 | 9.4 min, 89 | 22.1 min, 60 | 37.3 min, 53 | **30** |
| 200 | 0.0 min, 100 | 0.0 min, 100 | 4.0 min, 98 | 12.9 min, 75 | 32.3 min, 45 | 48.3 min, 36 | **30** |
| 300 | 0.0 min, 100 | 1.3 min, 100 | 9.8 min, 88 | 19.2 min, 63 | 38.7 min, 39 | 61.1 min, 28 | **20** |
| 350 | 0.2 min, 100 | 3.9 min, 98 | 13.3 min, 81 | 23.7 min, 55 | 44.1 min, 35 | 65.9 min, 26 | **20** |
| 375 | 0.1 min, 100 | 3.5 min, 100 | 13.4 min, 82 | 24.1 min, 54 | 46.7 min, 34 | 66.6 min, 25 | **20** |
| 400 | 0.8 min, 100 | 7.1 min, 97 | 17.0 min, 73 | 27.9 min, 49 | 49.8 min, 32 | 71.6 min, 24 | **20** |
| 425 | 1.4 min, 100 | 9.5 min, 96 | 19.6 min, 66 | 30.4 min, 48 | 52.9 min, 30 | 74.9 min, 22 | **20** |
| 450 | 3.4 min, 100 | 10.7 min, 92 | 21.6 min, 64 | 32.0 min, 45 | 55.3 min, 28 | 76.2 min, 22 | **10** |

## Many cars at once, at any hour

The emptiest cars on the road are all called home in one minute, on top of the day's own calls. The most of them with 95 in 100 on a charger within 30 minutes of the gate, and in brackets within 10 minutes. The fast model, 24 days a number; the numbers tried are 5, 10, 15, 20, 25, 30, 40, 50, 60, 80. 0 means fewer than 5. A day begins at 6 AM, so 12 AM and 3 AM are the night after it.

| cars in the fleet | day | 12 AM | 3 AM | 6 AM | 9 AM | 12 PM | 3 PM | 6 PM | 9 PM | at any hour |
|---|---|---|---|---|---|---|---|---|---|---|
| 300 | Wednesday | 20 (15) | 25 (25) | 25 (20) | 20 (10) | 20 (15) | 20 (15) | 20 (15) | 20 (15) | **20** (10), 7 in 100 of the fleet |
| 300 | Saturday | 10 (0) | 20 (15) | 25 (20) | 20 (10) | 20 (10) | 25 (15) | 20 (15) | 20 (10) | **10** (0), 3 in 100 of the fleet |
| 350 | Wednesday | 20 (15) | 25 (25) | 25 (20) | 20 (10) | 20 (10) | 20 (10) | 20 (10) | 20 (15) | **20** (10), 6 in 100 of the fleet |
| 350 | Saturday | 15 (5) | 20 (10) | 25 (20) | 15 (10) | 15 (10) | 20 (10) | 15 (5) | 20 (5) | **15** (5), 4 in 100 of the fleet |
| 400 | Wednesday | 15 (10) | 25 (25) | 25 (20) | 15 (5) | 15 (5) | 15 (10) | 20 (10) | 15 (10) | **15** (5), 4 in 100 of the fleet |
| 400 | Saturday | 10 (0) | 20 (5) | 20 (10) | 15 (5) | 20 (10) | 15 (0) | 10 (0) | 15 (0) | **10** (0), 2 in 100 of the fleet |

## When something breaks, by fleet size

A mild day with a failure at 5 PM. The fast model, 24 days a line: how many in 100 of the day's charges start within 30 minutes, the longest wait of the average day, and how many days pass. The full twin played one with 375 cars: 98.9 in 100 within 30 minutes and 43 minutes at most (see "A transformer fails"). The fast model has 100.0 and 12 minutes for 375 cars, so read these sizes as the upper end. The two do not break the same: the fast model takes away the 5 chargers of a transformer, and the full twin's failure stopped 5 that worked and left about 23 of 30.

| cars in the fleet | one transformer out for 4 hours, on a Wednesday | every charger out for 1 hour, on a Wednesday | one transformer out for 4 hours, on a Saturday | every charger out for 1 hour, on a Saturday |
|---|---|---|---|---|
| 200 | 100.0, 1 min, 24 | 94.5, 57 min, 8 | 100.0, 2 min, 24 | 96.4, 57 min, 21 |
| 250 | 100.0, 1 min, 24 | 94.9, 58 min, 16 | 100.0, 3 min, 24 | 95.9, 57 min, 21 |
| 300 | 100.0, 1 min, 24 | 94.6, 57 min, 10 | 100.0, 14 min, 24 | 95.4, 58 min, 18 |
| 325 | 100.0, 5 min, 24 | 94.4, 57 min, 7 | 100.0, 19 min, 24 | 94.7, 58 min, 10 |
| 350 | 100.0, 7 min, 24 | 94.0, 57 min, 3 | 100.0, 21 min, 24 | 94.2, 58 min, 10 |
| 375 | 100.0, 12 min, 24 | 93.6, 58 min, 5 | 100.0, 24 min, 24 | 93.5, 58 min, 7 |
| 400 | 100.0, 22 min, 24 | 91.5, 58 min, 1 | 99.9, 26 min, 24 | 91.1, 63 min, 0 |
| 425 | 99.9, 22 min, 24 | 91.4, 59 min, 0 | 98.1, 34 min, 21 | 88.4, 66 min, 0 |
| **the largest fleet that still holds on that day** | **425**, the largest tried | **under 200** | **400** | **under 200** |

## Many cars at once, in the full twin

The same at 5 PM on a mild Wednesday of the full twin (2026-09-16), one day for each number of cars. 

| rules | fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |
|---|---|---|---|---|---|---|---|---|
| 12 | 375 | 20 | 21.0% | 11.0 / 29.0 / 29.0 min | 100.0% | 32.0 min | 68 | `a124b13d` |
| 12 | 375 | 30 | 22.6% | 25.0 / 56.0 / 56.0 min | 63.3% | 56.0 min | 101 | `a124b13d` |
| 12 | 375 | 40 | 24.2% | 34.8 / 72.0 / 76.0 min | 45.0% | 74.0 min | 124 | `a124b13d` |
| 12 | 375 | 60 | 27.6% | 55.7 / 118.0 / 123.0 min | 35.0% | 121.0 min | 182 | `a124b13d` |

## A transformer fails

The same day of the full twin twice, with and without the failure. 

| rules | fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |
|---|---|---|---|---|---|---|---|---|
| 12 | 375 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 23 of 30 work | with it | 2.7 / 43.0 min | 98.9% | 4 | 99.8% | `a124b13d` |
| 12 | 375 | 5 working chargers stop from 4:59 PM to 8:59 PM; about 23 of 30 work | without it | 0.2 / 7.0 min | 100.0% | 0 | 99.8% | `a124b13d` |

## What these days stand on

- Each car drives about 143 miles on a midweek day and about 180 on a Saturday. Over the week that is about 150 miles a day, and 153 with the drives home. A car then uses 0.47 kWh a mile in all, with its computer and its cabin.
- At the busiest hour of a midweek day, riders ask for 90% of the fleet. The hours follow a month of real trips in Chicago.
- On Friday and Saturday evenings riders ask for more cars than there are. What they ask above 90% of the fleet does not count.
- The fleet has the live twin's mix of cars. No operator has this exact mix. The top charging speed of 2 car models is an assumption.
- A car that only needs a charge comes home between 15 and 20% battery. At 15% OTTO-Q calls it at once. From 20% down OTTO-Q calls it early if the chargers will be full later. With 400 cars that is 26 of 100 such calls over a week, and 35 of 100 on a Friday or Saturday. The live software has this part since January 2, 2027. It is not switched on.
- Each car owner can choose another percentage. In these days no owner has.
- A car also comes home when its sensors are dirty, when a rider or the cabin camera reports a mess, or with a fault. That can be at any battery, and the car charges on the same visit.
- The twin calls a car for a sensor clean at 35% dirt. Before a rush for the chargers, a car can come at 25% dirt. With 400 cars that is about 124 visits a day. So each car comes for a clean about once in 3 days. Each visit cleans the sensors.
- Rain does not dirty the sensors in these days. The twin has a rule for that, but an error in its program stops it. If rain sends cars home, a wet day holds far fewer cars.
- In hard cold a car with a small battery comes home earlier, so that it can stand 90 minutes in traffic. After 48 hours OTTO-Q calls a car in any case.
- A car is at most 5 km from the depot when OTTO-Q calls it.
- On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.
- OTTO-Q knows how many minutes each drive home takes, except for those delays.
- The drive home comes before the 30 minutes. It takes 22 minutes on average, and 7 to 48 for 90 of 100 cars.
- A wait ends when the car has its charger. The robot then needs 2 minutes to connect it.
- Time in a wash bay or a service bay before a charge is not a wait for a charger.
- Each car charges to 100%.
- Each battery holds as much as a new one. In the fast model a mild week holds 375 cars with 4% less, and 375 with 10% less.
- Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.
- The computer and the sensors of a car use 1 kW. A parked car in the city uses 0.5 kW. A car in the depot is switched off.
- To heat or cool a car takes 0.5 kW. Each degree Celsius below 17 °C or above 27 °C takes 0.15 kW more.
- A robot connects the charger and cleans the cabin at the charger. The robots do not break down.
- A car is washed about every third day, on a visit that it makes anyway. A wash takes 6.5 minutes. If a wash comes due while the car is out, the car gets it on its next visit. That time does not count as a wait. Counted from the minute it falls due, 51 of 100 washes start within 30 minutes.
- A charger gives up to 350 kW. The site has power for every charger at full speed, and the chargers lose no energy. With a tenth lost, a mild week holds 375 cars.
- Each charger breaks down about once in 2 days. So 1 or 2 of the 30 are out at a time. Half of the repairs take less than 1 hour, and 1 in 20 takes more than 7 hours.
- At night riders need few cars, and most cars park away from the depot. The depot has places for 131 cars.
- In the fast model each day has its own weather. The full twin's days that count for a size are dry, with the average air of their season.
- Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. The live software has this part since January 2, 2027. It is not switched on.
- About 1 car in 100 breaks down each day, and about 1 in 700 has a collision. Each goes to a service bay before it works again. A car that has to be towed after a collision works no more in the full twin. The first rate is an assumption.
- Each fault calls its car home at once, and no car leaves the depot with one. On the full twin's days each car had a fault about once in 3 weeks, with the breakdowns. Nobody publishes a real rate.
- About half of the faults end at the charger: the robot cleans a lens, the system starts again, or a technician looks at the car. The others need a service bay.
- A message is not a fault, for example a software update that waits. It calls no car home. Its work is done on the next visit.
- Riders report 3 of 100 cars a day as dirty, and the cabin camera finds as many more. Each of these cars comes home at once. Both rates are assumptions.
- A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. 1 car in 5 also gets new brakes then, for 90 minutes more. A service bay needs 3 minutes to change cars.
- Technicians and parts are there day and night.
- The time for a car to send its driving data is not in these days.
- A car that leaves can take a rider at once. The minutes of the drive back to the riders do not count. With 11 to 12 minutes for it after each visit, and no delays, 400 cars still hold, and 425 stand right on the mark (320 of 336 Saturdays).
- Cars never block one another inside the depot, and there is no line at the gate itself.

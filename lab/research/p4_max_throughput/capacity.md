# Capacity of the standard depot: 30 fast chargers, 3 wash bays, 2 service bays

> **The figures in this file no longer count (2026-12-30).** They come from older rules. An independent check then found that cars with dirty
> sensors waited out in the city for hours, and that no table counted that wait. The rule is corrected in the code beside this file (rules 10),
> and the days are being played again. Until the new tables are here, quote no fleet size from this folder.

Simulated days, 24 hours each (6 AM to 6 AM Central). Written by capacity_table.py.
The standard is 30 minutes at most for a charge or a service to start. A size holds when it passes three tests:

1. The fast model, 48 days with other chances each: at least 95 in 100 of the days pass. A day passes when at least 95% of its charges and of its washes start within
   30 minutes, no car is left waiting, and riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM.
2. The full twin, minute by minute, every row with its run: the same, over all its days together, and on every one of them no car leaves short or with work open,
   none runs flat, and the fleet's battery ends the day at most 2.5 points under where it began (over n days, 2.5 divided by the square root of n).
3. The two service bays, by a calculation of 2,000 days: at most 5 in 100 of the jobs that come by themselves wait over 30 minutes.

## The largest fleet, by kind of day

| kind of day | air | largest fleet that holds | days of 48 it passes (fast model) | days in the full twin | charge wait: average / longest of the average day | cars a day over 30 min for a post or a wash | fewer than one car a day over 30 min up to | the next size |
|---|---|---|---|---|---|---|---|---|
| mild weekday | 19.8 °C | **625** | 48 of 48 | 1 | 4.5 / 32 min | 2.26 | 600 | 650 fails: 43 of 48 days pass in the fast model |
| mild Saturday | 19.8 °C | **550** | 46 of 48 | 1 | 5.5 / 32 min | 2.56 | 525 | 575 fails: 32 of 48 days pass in the fast model |
| July weekday | 27.1 °C | **600** | 47 of 48 | 1 | 5.6 / 36 min | 3.49 | 550 | 625 fails: 2 of 48 days pass in the fast model |

In the fast model only, no day of them played in the full twin: mild Friday 575, mild Sunday 550, January weekday 450, January Saturday 350, heat wave, 32 C 450, cold snap, -5 C 225.

## The share of a year's days that a fleet holds

365 days of a Nashville year in the fast model: each day's cold, heat and rain, and its riders by day of the week.

| cars | 200 | 225 | 250 | 275 | 300 | 325 | 350 | 375 | 400 | 425 | 450 | 475 | 500 | 525 | 550 | 575 | 600 | 625 | 650 | 675 | 700 | 725 | 750 | 775 | 800 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| days it holds | 97% | 96% | 95% | 94% | 92% | 92% | 91% | 89% | 86% | 84% | 81% | 78% | 70% | 59% | 50% | 41% | 33% | 23% | 11% | 3% | 0% | 0% | 0% | 0% | 0% |

## What it is worth to plan each call home

The same depot, cars and riders on a mild weekday, and only the way a car is called home changes. Each line keeps the ones above it from the third on.
The fast model, 24 days a size around the limit.

| how a car is called home | largest fleet that holds | the next size |
|---|---|---|
| The software today: a car comes home at 10% battery, and many come in waves at night | **150** | 175: 1 of 24 days, 89.2% within 30 minutes |
| Each car comes home near 10% battery, and nothing looks at the chargers first | **425** | 450: 19 of 24 days, 97.3% within 30 minutes |
| OTTO-Q calls each car near 10% battery, when a charger will be free for it | **500** | 525: 21 of 24 days, 98.2% within 30 minutes |
| OTTO-Q also checks each car once in 24 hours | **600** | 625: 18 of 24 days, 97.3% within 30 minutes |
| OTTO-Q also calls cars early before a busy hour, at 35% battery or less | **625** | 650: 22 of 24 days, 99.0% within 30 minutes |

## The wait by fleet size, fast model, 48 days a size

Average / longest wait for a post on the average day, and how many of 48 days pass.

| cars | mild weekday | mild Saturday | July weekday | mild Friday | mild Sunday | January weekday | January Saturday | heat wave, 32 C | cold snap, -5 C |
|---|---|---|---|---|---|---|---|---|---|
| 100 | 0.0 / 1 min, 48 |  |  |  |  |  |  |  |  |
| 150 |  |  |  |  |  |  |  |  | 1.3 / 18 min, 48 |
| 200 | 2.3 / 25 min, 48 |  |  |  |  |  |  |  | 1.4 / 20 min, 48 |
| 225 |  |  |  |  |  |  |  |  | 1.7 / 24 min, 48 |
| 250 |  |  |  |  |  |  | 2.0 / 21 min, 48 |  | 6.0 / 63 min, 27 |
| 275 |  |  |  |  |  |  |  |  | 32.4 / 179 min, 0 |
| 300 | 1.5 / 23 min, 48 | 1.5 / 21 min, 48 | 1.1 / 24 min, 48 | 1.8 / 23 min, 48 | 0.7 / 18 min, 48 | 1.2 / 19 min, 48 | 2.6 / 23 min, 48 |  | 145.5 / 321 min, 0 |
| 325 |  |  |  |  |  |  | 2.7 / 24 min, 48 |  |  |
| 350 | 1.4 / 24 min, 48 | 1.3 / 21 min, 48 | 1.0 / 22 min, 48 | 1.5 / 23 min, 48 | 0.4 / 16 min, 48 | 1.3 / 20 min, 48 | 4.0 / 30 min, 46 |  |  |
| 375 |  |  |  |  |  |  | 13.3 / 83 min, 15 |  |  |
| 400 | 1.3 / 21 min, 48 | 1.5 / 21 min, 48 | 1.4 / 22 min, 48 | 1.6 / 22 min, 48 | 0.4 / 12 min, 48 | 2.3 / 23 min, 48 | 79.3 / 212 min, 0 | 3.4 / 24 min, 48 |  |
| 425 |  |  |  |  |  | 3.5 / 25 min, 48 |  |  |  |
| 450 | 2.0 / 23 min, 48 | 2.2 / 23 min, 48 | 2.5 / 24 min, 48 | 2.2 / 23 min, 48 | 0.9 / 18 min, 48 | 5.1 / 31 min, 46 |  | 4.6 / 30 min, 47 |  |
| 475 |  |  |  |  |  | 18.5 / 102 min, 1 |  | 6.1 / 45 min, 41 |  |
| 500 | 2.7 / 25 min, 48 | 3.9 / 26 min, 48 | 3.6 / 26 min, 48 | 3.2 / 25 min, 48 | 1.8 / 21 min, 48 | 130.4 / 308 min, 0 |  | 9.3 / 74 min, 17 |  |
| 525 |  | 4.8 / 28 min, 48 | 4.0 / 26 min, 48 | 4.0 / 26 min, 48 | 3.2 / 24 min, 48 |  |  | 18.8 / 118 min, 0 |  |
| 550 | 3.3 / 25 min, 48 | 5.5 / 32 min, 46 | 4.2 / 28 min, 48 | 4.7 / 29 min, 48 | 4.2 / 27 min, 48 |  |  | 40.7 / 183 min, 0 |  |
| 575 | 3.5 / 26 min, 48 | 8.3 / 54 min, 32 | 4.7 / 29 min, 47 | 5.6 / 33 min, 47 | 6.8 / 38 min, 42 |  |  |  |  |
| 600 | 3.8 / 28 min, 48 | 17.5 / 108 min, 0 | 5.6 / 36 min, 47 | 7.1 / 50 min, 39 | 35.5 / 108 min, 4 |  |  |  |  |
| 625 | 4.5 / 32 min, 48 | 53.2 / 198 min, 0 | 16.9 / 112 min, 2 | 16.7 / 107 min, 4 | 142.6 / 235 min, 0 |  |  |  |  |
| 650 | 6.8 / 46 min, 43 | 123.2 / 289 min, 0 | 70.3 / 211 min, 0 | 31.6 / 176 min, 0 | 239.4 / 327 min, 0 |  |  |  |  |
| 675 | 16.9 / 94 min, 9 |  |  |  |  |  |  |  |  |
| 700 | 58.8 / 165 min, 0 |  |  |  |  |  |  |  |  |
| 750 | 344.8 / 475 min, 0 |  |  |  |  |  |  |  |  |

## The two service bays, by a calculation of 2,000 days

At most 5 in 100 of the jobs that come by themselves may wait over 30 minutes. The two bays reach that mark at about 680 cars.

| cars | jobs that come by themselves, a day | wait over 30 min | average wait | upkeep done ahead, a day | bays busy | the full twin's days within 50 cars: late of all | the true share those leave open |
|---|---|---|---|---|---|---|---|
| 350 | 9.0 | 0.9% | 0.8 min | 8.6 | 37% | none yet | - |
| 450 | 11.5 | 1.7% | 1.4 min | 11.0 | 47% | none yet | - |
| 550 | 14.0 | 3.0% | 2.4 min | 13.4 | 58% | 0 of 25 on 2 days | 0.0 to 23.1% |
| 600 | 15.1 | 3.2% | 2.7 min | 14.7 | 63% | 0 of 36 on 3 days | 0.0 to 17.3% |
| 650 | 16.6 | 4.3% | 3.5 min | 15.9 | 68% | 0 of 19 on 2 days | 0.0 to 28.4% |
| 700 | 17.8 | 5.4% | 4.4 min | 17.0 | 73% | none yet | - |
| 750 | 19.2 | 6.4% | 5.1 min | 18.2 | 79% | none yet | - |
| 850 | 21.6 | 8.5% | 7.2 min | 20.4 | 88% | none yet | - |

## The full twin's days: mild weekday, 19.8 °C average

Service bays, all these days together: 100.0% of the 11 jobs that came by themselves started within 30 minutes, the longest wait 1.0 minutes (19 jobs more were upkeep done ahead). The full twin played this size on 1 day. Of its 625 cars 57 were out for more than 25 hours at one time, the longest 30.1 hours, and 5 did not come to the depot in the 24 hours.

| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 625 | base | yes | 4.2 / 12.0 / 23.0 min | 100.0% of 610 | 0.9 / 13.0 min | 100.0% of 11 | 0, 0, 0 | 18 / 14 | 99.9% | 93.1% | 26.6 | 46.3 MWh / 2.4 MW | 146.4 | 71.7 to 73.1% | `9cd97ff3` |

## The full twin's days: mild Saturday, 19.8 °C average

Service bays, all these days together: 100.0% of the 17 jobs that came by themselves started within 30 minutes, the longest wait 2.0 minutes (17 jobs more were upkeep done ahead). The full twin played this size on 1 day. Of its 550 cars 76 were out for more than 25 hours at one time, the longest 34.7 hours, and 12 did not come to the depot in the 24 hours.

| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 550 | base | yes | 6.2 / 20.0 / 47.0 min | 99.1% of 577 | 1.0 / 52.0 min | 100.0% of 17 | 5, 1, 0 | 16 / 12.4 | 99.9% | 92.1% | 26.9 | 47.8 MWh / 2.4 MW | 183.0 | 60.2 to 57.7% | `cc74a87e` |

## The full twin's days: July weekday, 27.1 °C average

Service bays, all these days together: 100.0% of the 8 jobs that came by themselves started within 30 minutes, the longest wait 14.2 minutes (23 jobs more were upkeep done ahead). The full twin played this size on 1 day. Of its 600 cars 81 were out for more than 25 hours at one time, the longest 32.0 hours, and 5 did not come to the depot in the 24 hours.

| cars | rules | pass | charge wait: average / 95th / longest | within 30 | wash: average / longest | bay within 30 | over 30 min: charge, wash, bay | upkeep done / the schedule needs | riders' hours met | out + ready | posts charging | energy a day / highest quarter hour | miles a car | battery | run |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 600 | base | yes | 4.6 / 13.0 / 25.0 min | 100.0% of 606 | 0.8 / 10.0 min | 100.0% of 8 | 0, 0, 0 | 22 / 13.5 | 99.9% | 92.8% | 26.7 | 46.3 MWh / 2.9 MW | 146.0 | 71.7 to 72.2% | `3510b12e` |

## Many cars at once, by fleet size

At 5 PM on a mild weekday the emptiest cars on the road are all called home in one minute, on top of the day's own calls. The fast model, 24 days a line.
The average wait of those cars for a charger, and how many in 100 have one within 30 minutes.

| cars in the fleet | 10 at once | 20 at once | 30 at once | 40 at once | 60 at once | 80 at once | the most at once with 95 in 100 within 30 minutes |
|---|---|---|---|---|---|---|---|
| 200 | 0.0 min, 100 | 0.0 min, 100 | 4.4 min, 96 | 12.5 min, 77 | 30.2 min, 47 | 46.7 min, 35 | **30** |
| 300 | 0.0 min, 100 | 3.4 min, 98 | 12.6 min, 80 | 20.9 min, 61 | 39.7 min, 39 | 58.8 min, 29 | **20** |
| 350 | 2.3 min, 100 | 10.6 min, 88 | 20.9 min, 67 | 30.4 min, 49 | 48.2 min, 34 | 68.1 min, 25 | **10** |
| 400 | 4.8 min, 99 | 13.8 min, 85 | 24.0 min, 61 | 34.7 min, 44 | 53.4 min, 29 | 73.7 min, 23 | **10** |
| 450 | 10.8 min, 98 | 21.1 min, 74 | 31.1 min, 50 | 41.1 min, 37 | 61.5 min, 24 | 85.3 min, 18 | **10** |
| 500 | 13.6 min, 95 | 24.2 min, 70 | 35.3 min, 42 | 44.7 min, 32 | 64.4 min, 22 | 88.4 min, 16 | **under 10** |
| 550 | 16.6 min, 88 | 27.1 min, 60 | 37.4 min, 39 | 48.6 min, 27 | 69.2 min, 19 | 91.7 min, 15 | **under 10** |
| 600 | 17.0 min, 90 | 27.0 min, 62 | 37.5 min, 39 | 46.7 min, 31 | 69.1 min, 20 | 91.3 min, 16 | **under 10** |
| 625 | 16.2 min, 91 | 25.9 min, 64 | 36.1 min, 41 | 46.6 min, 29 | 68.5 min, 20 | 92.8 min, 14 | **under 10** |

## Many cars at once, in the full twin

The same at 5 PM on a normal day of the full twin. This day was played under rules 5, where no car is late on its way home.

| fleet | cars called at once | battery | wait: average / 95th / longest | within 30 | longest wait of any other car | minutes until no car waits over 30 | run |
|---|---|---|---|---|---|---|---|
| 600 | 30 | 19.4% | 37.1 / 87.0 / 88.0 min | 36.7% | 72.0 min | 183 | `a8a22c77` |
| 600 | 60 | 24.4% | 69.8 / 127.0 / 134.0 min | 20.0% | 134.0 min | 230 | `a8a22c77` |

## A transformer fails

The same day of the full twin twice, with and without the failure. Played under rules 5, where no car is late on its way home.

| fleet | failure | | wait for a charger: average / longest | within 30 min | cars over 30 min | riders' hours met | run |
|---|---|---|---|---|---|---|---|
| 600 | 4 chargers stop from 4:59 PM to 8:59 PM; 24.2 of 30 work | with it | 5.8 / 78.0 min | 94.5% | 31 | 99.9% | `a8a22c77` |
| 600 | 4 chargers stop from 4:59 PM to 8:59 PM; 24.2 of 30 work | without it | 1.6 / 41.0 min | 99.6% | 2 | 99.9% | `a8a22c77` |

## What these days stand on

- Each car drives about 143 miles on a weekday, and 150 miles a day over the week.
- Riders ask for at most 90% of the fleet at one time. The hours follow a month of real trips in Chicago.
- The fleet has the live twin's mix of cars. No operator has this exact mix.
- A car comes home near 10% battery. In cold air it comes a little earlier, so that it can stand 90 minutes in traffic.
- After 24 hours out, OTTO-Q calls a car for a check. It does this only when a charger is free and no emptier car needs it. After 48 hours it calls the car in any case.
- OTTO-Q can call a car early, at 35% battery or less, before a busy hour. The live depot does not do this yet.
- On the way home, 18 of 100 cars meet a delay of 5 to 90 minutes. So OTTO-Q calls cars to arrive up to 15 minutes before their charger is free.
- Each car charges to 100%.
- Air at 40 °C makes a charge 5% longer. Tests of eight cars show 4%.
- The computer and the sensors of a car use 1 kW. A parked car uses 0.5 kW.
- A robot connects the charger and cleans the cabin at the charger. A wash takes 6.5 minutes. The robots do not break down.
- The site has power for every charger at full speed. A charger breaks down about once in 2 days, and its repair takes 1 to 3 hours.
- When riders ask for fewer cars, some cars park away from the depot. The depot has places for 131 cars.
- January and July are average days. A colder or a hotter day holds fewer cars.
- Each car has maintenance and a calibration about each 90 days. OTTO-Q does them up to 9 days early, when a service bay is empty. The live depot does not do this yet.
- About 1 car in 100 breaks down each day. This is an assumption, not a measurement.
- A third small trouble code sends a car to a service bay when a bay is free. Until then the car works, for 4 hours at most.
- A repair takes 30 to 119 minutes, and 8 of 100 are done twice. A calibration takes 60 minutes and maintenance 40. Technicians and parts are there day and night.
- The time for a car to send its driving data is not in these days.
- A car that leaves can take a rider at once. The drive back to the riders is not counted.
- Cars never block one another inside the depot, and there is no line at the gate itself.

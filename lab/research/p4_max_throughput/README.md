# P4: how many cars can the standard depot look after in a day?

The question (Chase, 2026-12-28 to 2026-12-30): with the standard depot as it is (30 fast chargers, 3 wash bays, 2 service bays, the
arm at the post), how large a ride-hail fleet can it keep serviced, with "20 to 30 minutes or 30 minutes max for a charge or service to
occur", while cars stay out earning until they really need to come home?

## Status

**The days that count are being played now (rules 5, one minute a tick). Until `capacity.md` stands beside this file, no figure of this
folder may be quoted.** When it does, only its own rows may, each with its run.

## The two instruments

| instrument | what it is | what it may be used for |
|---|---|---|
| the lab engine (`run_p4.sh`) | production's own OTTO-Q engine (ledger 20261206191317) on a private replica, with the lab files below. One minute a tick, every car, stall, robot and message | every figure we publish |
| the fast model (`fast_model.c`, `fast_model.py`) | a minute-by-minute copy of the same depot, cars, riders and rules, without the engine. A day in under a second | finding where to look: fleet sizes, rules, and what each input is worth. Never published on its own |

`fast_model.py check --scores scores.jsonl --starts starts` plays every scored engine day again from the same cars as they stood at 6 AM,
eight times over, and prints the two side by side.

## A day

36 simulated hours from 6 PM Central. The fleet starts settled: the fast model plays five days first and hands each car over as it
stands (`settle.py`). Twelve hours let the engine find its own rhythm. **The next 24 hours, 6 AM to 6 AM, are measured.**

    ./run_p4.sh 650 171717 f5 --step 1 --day mild          # or january, july, friday, saturday, january_saturday
    /var/tmp/ottoq_lab_venv/bin/python -I score_day.py ottoq_cap_normal_day_650_171717_f5 --out scores.jsonl
    python3 -I capacity_table.py                           # writes capacity.md and capacity.json

One minute a tick matters. At five a post takes up to 10 minutes to change over, against about 5 at one, and a day near the limit fails
because of the clock and not because of the depot.

## The pass mark

A fleet size is judged on all its days of one kind together:

- of all its charges, of all its washes, and of all its jobs, at least **95 in 100 start within 30 minutes** of when the car could start
  them. A car that changes posts because its post broke is timed again. Time in a bay is not counted as waiting for a post;
- on every one of those days nobody is left waiting at the gate, no car leaves short of its charge or with work open (rule 9), none runs flat;
- riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM;
- the fleet's battery ends the day at most 2.5 points below where it began (over n days together, 2.5 divided by the square root of n). By
  chance alone it moves 0.8 to 1.7 points a day (one standard deviation, 456 fast-model days), so a smaller drop says nothing.

**The two service bays are held to the same 95 in 100**, on the jobs that came by themselves. Upkeep that OTTO-Q did ahead, in an empty bay, never
waits, so it does not count for the mark. An engine day cannot judge them: 650 cars send the bays about 15 such jobs a day, and a depot with 20 in 100
late would still look right on such a day two times in five. So a calculation of the two bays alone, 2,000 days long, is the judge (`bays_alone.c`, every run in
`sweeps/bays_alone.txt`): 1.5 in 100 late at 450 cars, 2.6 at 550, 4.2 at 650, 5.3 at 700, 9.7 at 850. **The two bays reach the mark at about 690 cars**,
nearly the size at which the 30 chargers do. The engine days are the check on the calculation: `capacity.md` has, for each size, how many of the engine's own jobs
were late and the range that count leaves open.

Beside the pass mark stands a harder line: the largest size at which, on the average of its days, **fewer than one car a day** waits over 30
minutes for anything. Which of the two is the headline is Chase's decision.

## What the number stands on

Every input, where it comes from, how sure we are, and what the answer would be if it is wrong. The last column is the fast model's (12 days each, mild
weekday, where these inputs give **650** cars at 95 in 100): it says which inputs matter, not what we publish. All of them: `sweeps/`. They were played with the service
bays as they were before rules 5 (every car charged first). Played again with the new bays, 12 days each, the limits stay where they were: mild weekday 650,
July 600, January 450, Saturday 525 to 550.

| input | in these days | from | how sure | fleet size if it is something else |
|---|---|---|---|---|
| Miles a car a day | 143 with riders or between them | More than 7 million miles a week over more than 7,000 Waymo cars, December 2026 (source in `p4_road.sql`) | our division of two published figures. Probably 8 to 13% low; California is nearer 208 | 100 miles: 775. 125: 700. 157: 600. 172: 575. 208: 475 |
| Car mix | the live twin's 116 cars, copied: 41% Waymo (half Ojai, half I-Pace), 28% Tesla, 26% Zoox, 5% Uber's Lucid Gravity | the twin | no operator has this mix | half Ojai, half I-Pace: 575. All Ojai: 850. All I-Pace: 425. All Model Y: 575. All Zoox: 775. All Cybercab: 850 |
| How full a car is charged | 100% | Chase, 2026-09-27 | his to set. Owner contracts allow 80 to 100% | 90%: 750. 80%: 800 |
| Minutes on a charger | each model's own curve: 65 minutes on average, 38 to 103 | the twin's curves (finding R-20) | an I-Pace's last 20% (52 minutes here) is the least sure | that last 20% in 26 minutes: 700. In 74: 600. In 120: 550. A Zoox at 200 kW, not 100: 700 |
| The computer and the sensors | 1.0 kW while out | an analyst's estimate for Waymo (`p4_road.sql`); the same page has 1.5 to 3 for the industry | one source | 0.7 kW: 700. 1.3: 600. 1.5: 575. 2.0: 475 |
| Energy to move | 0.28 kWh a mile, 0.45 all in | the engine's formula. Reported with self-driving hardware: 0.40 to 0.53 | fair | 0.31 a mile: 600. 0.35: 525 |
| A parked car out of the depot | 0.5 kW | none found | an assumption | 1.0 kW: 625. 1.5: 600 |
| Weather | the month's average day in Nashville | NOAA normals 1991-2020 | good, but a real month has colder and hotter days | the kinds of day in `capacity.md`. A 32 °C day: 475. A −5 °C day: 250 |
| Heat and the charger | 4 to 5% longer at 40 °C | U.S. national laboratories, eight cars (`p4_cooled_pack.sql`) | good | the twin's present rule (no cooling): 575. In July 450, not 600 |
| Riders by hour | Chicago's month of 7.0 million trips | city data (`ridehail/demand_shape.py`) | good for the shape. Nashville's own is not public | Friday 600, Saturday 525 |
| Riders at the busiest hour | want at most 90% of the fleet at one time | the twin's setting | an assumption | 80%: 675. 100%: 625 |
| When a car is called for its battery | near 10% (8.5% plus its own drive home) | Chase, 2026-12-29 | his rule | 7%, 12%, 15% or 20%: 650 |
| Calls before a rush | at 35% battery or less | the lab's rule | **Chase's to decide** | at 20% or less: 650 on this day, 575 in July, 300 on a January Saturday (350 with 35%). Never: 500 |
| Drive home | within 5 km, 20 minutes with the rider dropped off first | an assumption | the depot's place decides it | within 10 km: 625. 15 km: 600 |
| Changing cars at a charger | 5.7 minutes: 2 to drive in and connect, the rest to finish, disconnect and leave | the arm's own timings, and 328 changes measured in the engine | good for the twin. No real depot measured yet | 8 minutes: 625. 10: 600 |
| Chargers out of order | 1.4 of 30, 1.8 hours each | the twin: 3 in 100 charges end in a fault | a modelling choice | none: 700. 3 of 30: 600. 6-hour repairs: 650 |
| Wash | 6.5 minutes, about every third day, on a visit the car makes anyway | the twin's wash program; "every third night" is Chase's | the minutes are a vendor's kind of figure | 10 minutes: 625. Every day: 650 |
| Riders' reports | 3 cars in 100 a day | none found: only the fees are public | an assumption | 0, 6 or 10 in 100: 650 |
| Service bays | upkeep once a quarter. By themselves come, a day at 650 cars: 6 repairs, 6 cars with a third small trouble code, 3 sets of tires | Chase (rule 15); the engine's fault rates and job minutes; the tires in `p4_upkeep.sql` | assumptions, with technicians and parts there day and night | the bays alone hold 690 cars. If a third small code sent no car to a bay: past 850. If every job took a quarter longer: 515. If one repair in ten took 6 hours more: 500. With one bay shut for good: 150 |
| Power | enough for every charger at full speed | the twin's site: 12.25 MW assumed, 4.4 MW the most ever used | to be confirmed with the utility | not tested |

And the depot itself, on the same scale: 28 chargers 600, 30 chargers 650, 40 chargers 875. One charger is worth about 22 cars.

## What was missing, and what was done about it

Found by reading finished lab days and the engine's own functions, then checked by independent readers. Every fix is a lab file. None is in
production.

**In OTTO-Q itself.** The number needs these from production. Without them the same depot holds far fewer cars.

| what was missing | what it cost | the lab file |
|---|---|---|
| Nobody asked when a charger would be open. Cars were called at a battery line or on a night wave, and bunched at the gate while posts stood free at other hours | the largest loss of all. Even with appointments, a fleet called for its battery only is 500 cars and not 650 (`sweeps/days_strict.json`) | `p4_appointments.sql`: every call is an appointment for a post that will be open when the car gets there, and the charges of the next rush are spread back over the quiet hours before it |
| A wash was due by the calendar night, with no memory of the last one | 34 to 71% of washes were on cars not near due, and the wash line stood two hours deep | `p4_washes.sql`: each car on its own clock, on a visit it makes anyway |
| Nothing counted the places inside: 270 of 300 cars "parked" at 3 AM in a depot that holds 131 | the night looked free | `p4_yard.sql`: a finished car no rider needs waits near the riders when the yard is full |
| Sensors were cleaned on arrival only from the line that calls a car home | a car left at 0.30 and came back for it hours later | `p4_fair.sql` |
| Random draws ranked cars: 3 in 10 day arrivals "immediate dispatch", 3 in 4 night arrivals "hold" | one owner's car could wait behind another's (rule 14) | `p4_fair.sql` |
| A car called home for a serious fault got no repair, 17 of 17 | rule 9 | `p4_traps.sql` |
| A service bay's free time was read from the plan and not from the job in it | a broken car waited 48 minutes beside two empty bays, and two more waited 67 and 50 behind it | `p4_traps.sql` |
| A car left a service bay before its work could be done, and every job was ticked off | on one 650-car day 34 stays had 2,075 minutes of work in 1,495 minutes, and 15 were too short. The bays looked emptier than they are | `p4_bays.sql`: a stay lasts as long as the work in it |
| A bay was held for a car that was not ready, while a ready one waited beside it | 8 to 20 minutes at a time | `p4_bays.sql`: the first ready car takes the first free bay |
| Upkeep came by a random draw or not at all | bays full of work that nothing had measured | `p4_upkeep.sql`: about once a quarter (rule 15) |
| A car that needed a service bay went to a charger first, also with a bay empty, and to the wash before its repair | 29 of 34 such cars on one 650-car day. An hour and a half later the bay was full. In the calculation 9 in 100 jobs late at 650 cars and not 4 | `p4_bays.sql`: an empty bay first, the charge and the wash after it |
| Upkeep that had waited until it was due came in twos and threes, in front of broken cars | in the calculation 35 in 100 of the service-bay jobs at 650 cars would wait over 30 minutes, and the two bays, not the chargers, would hold the fleet under 350 | `p4_bays.sql`: done ahead in the last tenth of the quarter by a timetable, when no car known to need a bay would start later for it and riders have their cars |
| Wheel racks were loaded for cars out on the road | a car that stood charged and ready waited 3 hours and 34 minutes for a place in a rack | `p4_racks.sql` |
| A car's new wheels sat in the rack of the busy bay, and the arm of the empty one cannot reach them | one car stood ready for 39 minutes beside an empty bay. In the calculation 6 in 100 jobs late at 650 cars and not 4 | `p4_racks.sql`: a technician rolls the set to the empty bay, 10 minutes (an assumption) |
| A rider's report on a parked car was ticked off by a clean done before it | 5 of 20 such reports on one day | `p4_flags.sql` |

**In the twin's world.** These make the lab's day like a real one. Some helped the number and some hurt it.

| what was wrong | the lab file |
|---|---|
| Every car out of the depot drove all the time, 275 miles a day, asked for or not. A Waymo drives about 143 | `p4_road.sql` |
| The self-driving computer drew 0.3 kW. Waymo's draws about 1 | `p4_road.sql` |
| Riders by hour were a hand-set curve that emptied the roads at night | `ridehail_v1.sql`, `demand_friday.sql`, `demand_saturday.sql`: Chicago's 7.0 million trips |
| A battery had no cooling, so a charge in 40 °C air took twice as long. Eight measured cars took 4% longer (finding G186, open in production) | `p4_cooled_pack.sql` |
| Power began the instant a car was given its post | `p4_plug_in.sql`: two minutes to drive in and connect |
| The Cybercab had a 75 kWh battery. EPA: 47.6 | `p4_traps.sql` |
| All of a run's rider reports fell in its first 14 hours, so the measured day had none | `p4_flags.sql` |
| The seed dealt the weather, so a "January day" could be a warm one | `p4_air.sql` |
| No day had one maintenance job | `p4_upkeep.sql` |
| Every run began with 1 car in 200 broken and 1 in 100 on worn tires, on top of the day's own | `p4_upkeep.sql`: a depot that has been at work repaired those yesterday |
| Every run began with no car that had a small trouble code. The engine sends a car to a bay at its third, about 6 cars a day at 650, and no lab day had ever shown one | `p4_upkeep.sql`: each car starts with the codes it would have gathered |

Two things a reader should know about the twin's own service bays. A repair whose green light the technician declines takes its time again, about 2 in 16. And a
car that breaks down inside the depot is brought to the bays first, 25 minutes in the twin: those minutes are not counted as a wait for a bay, and `score_day.py`
prints them on a line of their own.

`p4_asked.sql` notes when each job was asked for, so that a wait is timed from there. `p4_speed.sql` and `p4_quick.sql` only make the same answers
come sooner.

**One figure in production reads wrong, and it matters to anyone outside.** `ottoq_visit_needs.arrived_at` is stamped when a car is called, 17 to 20
minutes before it reaches the gate, so `public.ottoq_kpi_charge_wait` counts the drive home as waiting: on one 300-car day it says a median of 20
minutes where the cars waited 0. The true arrival is `ottoq_vehicle_dispatches.actual_return_at`, and `score_day.py` reads that one.

## Many cars at once

`continue_day.py` copies a day that was stopped at 4:59 PM and goes on from it: once as it was, and once each with the 30, 60, 90 and 120 emptiest cars on
the road called home in the same minute (`surge_now.sql`). `surge_read.py` reads the waits. All the copies share the first day's run, so tell them apart
by database name.

## The same answers, sooner

`p4_quick.sql` keeps the plans of small functions that every statement planned again, remembers a dial until one is written, and compares a car's record in
one pass. Checked by playing one copy twice, with and without it. The engine is deterministic: two plays of one copy give the same day.

| what was played | seconds a tick, before and after | what was the same |
|---|---|---|
| a 600-car night, 9 five-minute ticks, and a 150-car day, 30 ticks | 2.68, 1.79 (the night) | every table and event |
| a 650-car evening, 12 one-minute ticks (the dials and the record) | 2.24, 1.81 | cars, stalls, trips, charges, legs, needs, decisions, bookings, recall decisions with their inputs, and the contents of 21,381 events. Only made-up ids and real-clock stamps differ |

## Files

| file | what |
|---|---|
| `run_p4.sh` | one day in the engine. `RULES` in it is the number of the files' rules; a day under an older number does not count |
| `p4_*.sql`, `ridehail_v1.sql`, `demand_*.sql` | the lab files above. Their headers hold the sources |
| `whatif_*.sql` | one input changed (`--what-if`, `--target`) |
| `settle.py`, `engine_start.py`, `starts/` | the fleet handed to the engine at 6 PM, and the engine's fleet handed back at 6 AM |
| `score_day.py`, `scores.jsonl` | a finished day, scored |
| `input_sheet.py`, `input_sheet.json` | what the cars and stations really did: drive home, minutes on a charger by model, each job, trips and miles a day |
| `capacity_table.py`, `capacity.md`, `capacity.json` | the answer. The cockpit's Capacity tab and `../findings/P4.sql` carry `capacity.json` |
| `sweep.py`, `sweeps/` | the fast model over fleet sizes, kinds of day, rules and inputs |
| `bays_alone.c`, `bays_alone.sh`, `sweeps/bays_alone.txt` | the two service bays alone, 2,000 days a line. The judge of the bays |
| `continue_day.py`, `surge_now.sql`, `surge_read.py`, `surge.jsonl` | many cars at once |
| `record_day.py` | every minute of a day, for the cockpit's recorded-day page |
| `jobs_*.txt`, `results.jsonl` | the days as queued, and one row a run from the harness |

## Superseded

Nothing before rules 5 may be quoted (rules 1 to 4 were days of 2026-12-29 and 2026-12-30, before the service bays were right). `curve.py`, `capacity_curve.*`, `days.jsonl`, `wait_table.*`, `read_day.py`, `post_states.sql`, `surge_return.sql`,
`surge_pct_*.sql`, `surge_smoke_hour6.sql`, `ridehail_real_mileage.sql`, `ridehail_trip_home.sql`, `ridehail_pull_*.sql`, `whatif_deep_cycle.sql` and
`whatif_deploy_floor_75.sql` belong to the days of 2026-12-28 and 2026-12-29: cars called home at 45 to 80% battery, or driving all day for nobody, on a
five-minute clock. They stay as the record of how the answer was reached.

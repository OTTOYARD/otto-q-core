# P4: how many cars can the standard depot look after in a day?

> **The figures in this file no longer count (2026-12-30).** They come from older rules. An independent check then found that cars with dirty
> sensors waited out in the city for hours, and that no table counted that wait. The rule is corrected in the code beside this file (rules 10),
> and the days are being played again. Until the new tables are here, quote no fleet size from this folder.

The question (Chase, 2026-12-28 to 2026-12-30): with the standard depot as it is (30 fast chargers, 3 wash bays, 2 service bays, the
arm at the post), how large a ride-hail fleet can it keep serviced, with "20 to 30 minutes or 30 minutes max for a charge or service to
occur", while cars stay out earning until they really need to come home?

## Status

**The answer is `capacity.md`, made by `capacity_table.py` under rules 6. Only its rows may be quoted, each with its run or with the words "in the fast model".**
What the days stand on is `inputs.md`.

## The two instruments

| instrument | what it is | what it may be used for |
|---|---|---|
| the lab engine (`run_p4.sh`) | production's own OTTO-Q engine (ledger 20261206191317) on a private replica, with the lab files below. One minute a tick, every car, stall, robot and message | every figure we publish |
| the fast model (`fast_model.c`, `fast_model.py`) | a minute-by-minute copy of the same depot, cars, riders and rules, without the engine. A day in under a second | how often a size holds: 48 days for each, with other chances. What each input and each rule is worth. A size that only this model has played is named as such |

`fast_model.py check --scores scores.jsonl --starts starts` plays every scored engine day again from the same cars as they stood at 6 AM,
eight times over, and prints the two side by side.

## A day

36 simulated hours from 6 PM Central. The fleet starts settled: the fast model plays five days first and hands each car over as it
stands (`settle.py`). Twelve hours let the engine find its own rhythm. **The next 24 hours, 6 AM to 6 AM, are measured.**

    ./run_p4.sh 625 171717 f6 --step 1 --day mild          # or january, july, friday, saturday, sunday, january_saturday
    /var/tmp/ottoq_lab_venv/bin/python -I score_day.py ottoq_cap_normal_day_625_171717_f6 --out scores.jsonl
    python3 sweep.py chance year year_measured_heat surge  # the fast model's days (about an hour on one core)
    python3 -I capacity_table.py                           # writes capacity.md and capacity.json
    python3 -I input_table.py                              # writes inputs.md and inputs.json

One minute a tick matters. At five a post takes up to 10 minutes to change over, against about 5 at one, and a day near the limit fails
because of the clock and not because of the depot.

## The pass mark

A fleet size of one kind of day holds when three tests say so:

1. **the full twin**, on all its days of that kind and size together (below);
2. **the fast model**, on at least 95 in 100 of 48 days with other chances: other cars break, other riders report, other cars are late. One good day in the full twin
   can be luck. Forty-six of forty-eight is not;
3. **the two service bays**, by a calculation of 2,000 days: at most 5 in 100 jobs start later than 30 minutes.

A day passes when:

- of all its charges, of all its washes, and of all its jobs, at least **95 in 100 start within 30 minutes** of when the car could start
  them. A car that changes posts because its post broke is timed again. Time in a bay is not counted as waiting for a post;
- nobody is left waiting at the gate, no car leaves short of its charge or with work open (rule 9), none runs flat;
- riders have at least 97% of the car-hours they ask for from 8 AM to 10 PM;
- the fleet's battery ends the day at most 2.5 points below where it began (over n days together, 2.5 divided by the square root of n). By
  chance alone it moves 0.8 to 1.7 points a day (one standard deviation, 456 fast-model days), so a smaller drop says nothing.

**The two service bays are held to the same 95 in 100**, on the jobs that came by themselves. Upkeep that OTTO-Q did ahead, in an empty bay, never
waits, so it does not count for the mark. A day cannot judge them: 650 cars send the bays about 17 such jobs a day, and a depot with 20 in 100
late would still look right on such a day two times in five. So a calculation of the two bays alone, 2,000 days long, is the judge (`bays_alone.c`, every run in
`sweeps/bays_alone.txt`): 1.7 in 100 late at 450 cars, 3.0 at 550, 4.3 at 650, 5.4 at 700, 8.5 at 850. **The two bays reach the mark at about 680 cars**,
above the size at which the 30 chargers do. The engine days are the check on the calculation: `capacity.md` has, for each size, how many of the engine's own jobs
were late and the range that count leaves open.

Beside the pass mark stands a harder line: the largest size at which, on the average of its days, **fewer than one car a day** waits over 30
minutes for anything. Which of the two is the headline is Chase's decision. So is the day it must hold on: a depot has one fleet all week and all year, so
`capacity.md` also has the size that holds on every kind of day of a mild week, and the share of a Nashville year on which each size holds.

## What the number stands on

`inputs.md`: every input, where it is from, how sure we are, and how many cars the depot would hold if it is something else. The last column is read from the sweeps,
never typed. The four that move the number most are the energy a car uses in a day (its miles, its computer, the cold), how full it is charged, which cars they are, and the
right to call a car home before it is empty.

A charger does about 20 charges a day here. Others plan one for 6 or 7 cars, because their cars all charge at night. Here the cars come home around the clock by appointment, so
the chargers work day and night, about 27 of 30 at any time. That is also why a full depot has little in reserve (see "Many cars at once").

## What was missing, and what was done about it

Found by reading finished lab days and the engine's own functions, then checked by independent readers. Every fix is a lab file. None is in
production.

**In OTTO-Q itself.** The number needs these from production. Without them the same depot holds far fewer cars.

| what was missing | what it cost | the lab file |
|---|---|---|
| Nobody asked when a charger would be open. Cars were called at a battery line or on a night wave, and bunched at the gate while posts stood free at other hours | the largest loss of all. On a mild weekday the depot holds 150 cars with the calls OTTO-Q makes today (at 10%, and in waves at night), 425 if each car just comes home near 10% and nobody looks at the chargers, 500 if those calls are appointments, 600 with the daily check-in, and 625 with calls ahead of a rush, the whole planner (`sweeps/policy.json`) | `p4_appointments.sql`: every call is an appointment for a post that will be open when the car gets there, and the charges of the next rush are spread back over the quiet hours before it. Cars are asked to come 15 minutes before their post opens, and a rush is started 60 minutes before it must |
| A wash was due by the calendar night, with no memory of the last one | 34 to 71% of washes were on cars not near due, and the wash line stood two hours deep | `p4_washes.sql`: each car on its own clock, on a visit it makes anyway |
| Nothing counted the places inside: 270 of 300 cars "parked" at 3 AM in a depot that holds 131 | the night looked free | `p4_yard.sql`: a finished car no rider needs waits near the riders when the yard is full |
| Sensors were cleaned on arrival only from the line that calls a car home | a car left at 0.30 and came back for it hours later | `p4_fair.sql` |
| Random draws ranked cars: 3 in 10 day arrivals "immediate dispatch", 3 in 4 night arrivals "hold" | one owner's car could wait behind another's (rule 14) | `p4_fair.sql` |
| A car called home for a serious fault got no repair, 17 of 17 | rule 9 | `p4_traps.sql` |
| A service bay's free time was read from the plan and not from the job in it | a broken car waited 48 minutes beside two empty bays, and two more waited 67 and 50 behind it | `p4_traps.sql` |
| A car left a service bay before its work could be done, and every job was ticked off | on one 650-car day 34 stays had 2,075 minutes of work in 1,495 minutes, and 15 were too short. The bays looked emptier than they are | `p4_bays.sql`: a stay lasts as long as the work in it |
| A bay was held for a car that was not ready, while a ready one waited beside it | 8 to 20 minutes at a time | `p4_bays.sql`: the first ready car takes the first free bay |
| Upkeep came by a random draw or not at all | bays full of work that nothing had measured | `p4_upkeep.sql`: about once a quarter (rule 15) |
| A car that needed a service bay went to a charger first, also with a bay empty, and to the wash before its repair | 29 of 34 such cars on one 650-car day. An hour and a half later the bay was full. In the calculation 13.7 in 100 jobs late at 650 cars and not 7.3 | `p4_bays.sql`: an empty bay first, the charge and the wash after it |
| Upkeep that had waited until it was due came in twos and threes, in front of broken cars | in the calculation 40.9 in 100 of the service-bay jobs at 650 cars would wait over 30 minutes, and 11.2 at 350: the two bays, not the chargers, would hold the fleet under 350 | `p4_bays.sql`: done ahead in the last tenth of the quarter by a timetable, when no car known to need a bay would start later for it and riders have their cars |
| Wheel racks were loaded for cars out on the road | a car that stood charged and ready waited 3 hours and 34 minutes for a place in a rack | `p4_racks.sql` |
| A car's new wheels sat in the rack of the busy bay, and the arm of the empty one cannot reach them | one car stood ready for 39 minutes beside an empty bay. In the calculation 5.8 in 100 jobs late at 650 cars and not 4.3 | `p4_racks.sql`: a technician rolls the set to the empty bay, 10 minutes (an assumption) |
| A rider's report on a parked car was ticked off by a clean done before it | 5 of 20 such reports on one day | `p4_flags.sql` |
| A car's third small trouble code called it to a service bay at once, at any hour, though the car still worked | in the calculation 7.3 in 100 jobs late at 650 cars and not 4.3: the bays would hold 560 cars and not 680 | `p4_bays.sql`: it works on until a bay is open for it, 4 hours at most. **Chase's to decide** |
| A car kept the same 5% of battery for its drive home in all weather | at 2 °C a 75 kWh car with 5% stands for 55 minutes, and a delay can be 90 | `p4_appointments.sql`: it keeps enough to stand 90 minutes in that day's weather, and 1%. A 75 kWh car keeps 10% at 2 °C, 5% on a mild day |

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
| No car was ever late on its way home. The twin deals each trip a card with its delay, and nothing read it | `p4_late.sql`: 18 of 100 cars come 5 to 90 minutes late, more in cold and rain |
| A repair always took 76 minutes, and a declined one the same again at once | `p4_bays.sql`: 30 to 119 minutes, as the engine draws it for a repair that it finds itself |
| Every run began with no car that had a small trouble code. The engine sends a car to a bay at its third, about 6 cars a day at 650, and no lab day had ever shown one | `p4_upkeep.sql`: each car starts with the codes it would have gathered |

Two things a reader should know about the twin's own service bays. A repair whose green light the technician declines takes its time again, 8 in 100. And a
car that breaks down inside the depot is brought to the bays first, 25 minutes in the twin: those minutes are not counted as a wait for a bay, and `score_day.py`
prints them on a line of their own.

`p4_asked.sql` notes when each job was asked for, so that a wait is timed from there. `p4_speed.sql` and `p4_quick.sql` only make the same answers
come sooner.

**One figure in production reads wrong, and it matters to anyone outside.** `ottoq_visit_needs.arrived_at` is stamped when a car is called, 17 to 20
minutes before it reaches the gate, so `public.ottoq_kpi_charge_wait` counts the drive home as waiting: on one 300-car day it says a median of 20
minutes where the cars waited 0. The true arrival is `ottoq_vehicle_dispatches.actual_return_at`, and `score_day.py` reads that one.

## Many cars at once

At 5 PM the emptiest cars on the road are all called home in one minute, on top of the day's own calls. How many can come before more than 5 in 100 of them wait over 30
minutes? `sweep.py surge` plays it in the fast model for ten fleet sizes: **30 at a fleet of 200 cars, 20 at a fleet of 300 cars, 10 at a fleet of 350 to 450 cars, fewer than 10 at 500 cars and more**. A depot that is full by plan has no room for a crowd. That is the price of so many cars on 30 chargers,
and it is why OTTO-Q spreads the calls.

The full twin checks that table. `continue_day.py` copies a day that was stopped at 4:59 PM and goes on from it: once as it was, and once each with the 30 and the 60 emptiest cars
called home in the same minute (`surge_now.sql`, read by `surge_read.py`). At 600 cars, 30 at once waited 37 minutes on average there and 34 in the fast model, 60 at once 70 and 65.
Those copies were played under rules 5, where no car is late. All of them share the first day's run, so tell them apart by database name.

## A transformer fails

The same day once more, with transformer TX-A1 out from 4:59 PM to 8:59 PM (`transformer_out.sql`, both days in `outage.jsonl`): 4 of its 5 chargers stop, 24 of the 30 are left. Of the
day's charges 94.5 in 100 start within 30 minutes and not 99.6, the longest wait is 78 minutes and not 41, riders still get 99.9% of their car-hours, and no car is left short.
Ten cars reach the gate under 5% battery, the emptiest at 3.4%. Played under rules 5 as well.

The fast model can lose power too (`trip_posts`, `trip_hour`, `trip_hours`), and `sweep.py surge` plays such an evening for ten fleet sizes: (sweep not played yet).
It is kinder than the full twin there: for the day above it gives 97.9 in 100 within 30 minutes with 5 chargers out (12 days, the worst 90.3), and 99.1 with 4.
Read its sizes as the upper end.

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
| `capacity_finding.py` | the same answer as a row for `ottoq_research_findings` (`../findings/P4.sql`) |
| `input_table.py`, `inputs.md`, `inputs.json` | the input sheet, with the fleet size for each input that may be wrong |
| `brief/` | a one-page brief for partners and investors, and the program that makes its data from `capacity.json` |
| `sweep.py`, `sweeps/` | the fast model: `chance.json` (48 days for each size), `year.json` (365 days), `surge.json`, and what each rule and input is worth |
| `bays_alone.c`, `bays_alone.sh`, `sweeps/bays_alone.txt` | the two service bays alone, 2,000 days a line. The judge of the bays |
| `continue_day.py`, `surge_now.sql`, `surge_read.py`, `surge.jsonl` | many cars at once in the full twin |
| `transformer_out.sql`, `outage.jsonl` | the day that lost a transformer, and the same day without the failure |
| `record_day.py` | every minute of a day, for the cockpit's recorded-day page |
| `jobs_*.txt`, `results.jsonl` | the days as queued, and one row a run from the harness |

## Superseded

Nothing before rules 6 may be quoted. Rules 1 to 4 were days of 2026-12-29 and 2026-12-30, before the service bays were right. Rules 5 had no late cars, called cars 5 minutes
before their post opened, and kept the same 5% in the cold: their 600-car July day, 650-car mild day and 450-car January day are in `scores.jsonl`, and the two tests above stand on one more. `curve.py`, `capacity_curve.*`, `days.jsonl`, `wait_table.*`, `read_day.py`, `post_states.sql`, `surge_return.sql`,
`surge_pct_*.sql`, `surge_smoke_hour6.sql`, `ridehail_real_mileage.sql`, `ridehail_trip_home.sql`, `ridehail_pull_*.sql`, `whatif_deep_cycle.sql` and
`whatif_deploy_floor_75.sql` belong to the days of 2026-12-28 and 2026-12-29: cars called home at 45 to 80% battery, or driving all day for nobody, on a
five-minute clock. They stay as the record of how the answer was reached.

# P4: how many cars can the standard depot look after?

The question (Chase, 2026-12-28 to 2026-12-30, with two rules added on the evening of 2026-12-30, a third on the morning of 2026-12-31, and that afternoon the point that one fleet has to be looked after all year): with the standard depot as it is (30 fast chargers, 3 wash bays, 2 service bays, the
arm at the post), how large a ride-hail fleet can it keep serviced, with "20 to 30 minutes or 30 minutes max for a charge or service to
occur", while cars stay out earning until they really need to come home?

## Status

**The answer is `capacity.md`, made by `capacity_table.py` under rules 12. Only its rows may be quoted, each with its run or with the words "in the fast model".**
What the days stand on is `inputs.md`.

**One fleet for the whole year: 250 cars.** A contract runs all year, so this is the size to sign for (the owner's point of 2026-12-31: a depot cannot send 200 cars away every winter). Over 18 Nashville years in the fast model 250 cars miss the standard on 12 days a year as the rules are, nearly all of them days that average under 5 °C, and more than half of them in January (6.7 of them), and on 3 with a plan for cold days that is proposed and not agreed. 300 cars miss on 30, and on 9.5 with the plan. With the unmeasured inputs off all at once, and with the plan, 250 cars miss 5.5 days in the middle case and 300 cars 29. `capacity.md` has the plan, its price and the proof in the full twin under "One size for the whole year".

**In a mild week the most is about 400 cars, in steps of 25: over 672 weeks about 1 Saturday in 67 misses the mark there, and 1 in 22 with 425, which is too near the mark of 1 in 20 to count. With the minutes of the drive back to the riders counted the most is 425.** So in the warm part of the year more cars can come from month to month. 325 in all is the size to plan with then, and 275 the size to promise, while nobody has measured the inputs at a real depot. Kept all year, winter included, they would meet the standard on fewer days: 275 cars on 94.4% of them, 325 on 90.2% and 400 on 79.1%.

One paragraph for a reader outside:

> In simulation, one standard depot with 30 fast chargers looks after 250 robotaxis all year round. Over 18 years of Nashville weather they miss our standard on about 12 days a year, nearly all of them cold ones and more than half of them in January, and on about 3 with a plan for cold days that we propose and nobody has agreed to yet. The standard is that at least 95 in 100 charges and washes of a day start within 30 minutes of when the car is at the depot and free for them, after a drive home of about 22 minutes, and that riders get the cars they ask for. In a mild week the same depot keeps about 400 in service, with about 440 charges a day and about 540 on a Saturday, and a car is ready about 71 minutes after it comes through the gate. About 1 Saturday in 67 misses the mark at this size, and 1 in 22 with 425 cars. Nobody has measured our inputs at a real depot, so for the cars that come on top in mild months we plan with 325 in all and promise 275: with 15 inputs off at the same time, 325 still hold in 19 of 32 cases, and 275 in 29. By the same test, each day of the week 95 times in 100, the most is 375 cars in a July week and about 125 in a January week, where the freezing days decide. A car that only needs a charge comes home between 15 and 20% battery, unless its owner names another percentage. The depot needs parking elsewhere for most of the fleet at night, the right to pick the minute of that call, cars that keep their own sensors clean in the rain, technicians and parts day and night, and OTTO-Q's planner and upkeep timetable, which the live software has since 2027-01-02, switched off. Every car with a fault is called home at once and leaves repaired: about 14 visits a day for it over a week in the fast model, and in the full twin 19 to 24 faults a day on its 4 mild Fridays and Saturdays with 400 cars, 19 on average over all 6 days with them. Which of them a technician can put right at the charger is our own sorting: if every fault took a service bay, the two bays would hold about 260 cars. A scheduled wash that falls due on the road waits for the car's next visit; a car that a rider or its cabin camera reports dirty comes home at once. The minutes of the drive back to the riders are not counted: with them the most is 425.

**Rules 12 add the return percentage that the owner set on 2026-12-31** (`CLAUDE.md`, rule 9). A car that only needs a charge comes home between 15 and 20% battery, unless its own owner names another percentage. At 15% it is called at once, whatever the chargers do. From 20% down
OTTO-Q picks the minute, and calls a car early only before a rush for the chargers. Until rules 11 a car worked on to about 10%, and one depot held 450 cars in a mild week, 400 in July and 125 in January. Now it holds 400, 375 and 125. A car that comes home fuller comes more often, so the slow last part of
a charge comes more often too, and the plan has five points of battery to move a charge in, and not ten. If a car at 15% may work on until its charger is about to open, a mild week holds 450 cars (322 of 336 Saturdays). Which of the two the rule means is the owner's to say: these days take the strict one. `capacity.md` has what other percentages cost ("What a return percentage costs").

**Rules 11 were two rules of the owner, set on 2026-12-30** (`CLAUDE.md`, rule 9). No car works with an open fault, and none leaves the depot with one. And a scheduled wash waits for the car's next visit, while a car that is
known to be dirty, by a rider's report or by the camera in its cabin, comes home at once. Under rules 10 a car could work on with one or two small trouble codes: on their full days about half of all departures carried one or two (1,661 of 3,482).
Now each fault calls its car home within a minute, and the full twin's 16 usual days have not one departure with a fault open. The sizes of that time did not move with them. What decides is where a fault is put right (`capacity.md`, "Faults, and where each is put right").

**One fleet works every day, so it is judged on whole weeks.** On Friday and Saturday riders ask for a third more than on a midweek day, or over, and the cars drive about a quarter
more: at most 90% of the fleet is ever out. The chargers cannot give all of it back on the day itself. Sunday pays the rest back, if the fleet is not too large. A larger fleet misses the
mark on the weekend itself, Saturday first (425 cars hold on 671 of 672 Fridays, 641 of 672 Saturdays, 671 of 672 Sundays and 672 Mondays). With 600 cars the line lasts into Monday in most weeks (600 cars hold on 0 of 48 Fridays, 0 of 48 Saturdays, 0 of 48 Sundays and 3 Mondays) and is mostly gone by Tuesday, so in a mild season no size that was played
falls further behind from week to week. The Saturdays that miss at 400 cars are nearly all cool ones, 10 to 16 °C outside on 9 of the 10 of them: heat in the cabin then takes up to about 12 kWh more a car in a day, and the chargers have no hours left for it
(`why_fail.py` lists each missed day with what it missed on). Until rules 6 each kind of day was played after days like itself: that named 625 cars for a weekday and 550 for a Saturday, and a depot has one
fleet for both.

## The two instruments

| instrument | what it is | what it may be used for |
|---|---|---|
| the full twin (`run_p4.sh`) | production's own OTTO-Q engine (ledger 20261206191317) on a private replica, with the lab files below. One minute a tick, every car, stall, robot and message | the waits, the work and the energy of a day that we name. Every such figure has its run |
| the fast model (`fast_model.c`, `fast_model.py`) | a minute-by-minute copy of the same depot, cars, riders and rules, without the engine. A week in under a second | how often a size holds: 48 weeks for each, in four stretches of 12 weeks without a break, with other weather, breakdowns and delays (144 or 336 weeks where that leaves it open, and 672 for the sizes at the edge of each season). What each input and each rule is worth. A size that only this model has played is named as such |

`fast_model.py check --scores scores.jsonl --starts starts --out both.json` plays each scored day that has its cars in `starts/` again, from the same cars as they stood at 6 AM, under the same rules, sixteen
times over with other chances. `capacity.md` has the two side by side ("The same days in both programs"). Of the 23 days under these rules 22 pass in the full twin. The one that does not is the Saturday at 0 °C as the rules are (300 cars). The fast model fails it too. Two that pass, the Saturday at -8 °C (116 cars) and the Saturday at 0 °C with the plan for cold days (300 cars), do so against what the same cars would give riders with a charger each, which only the fast model can say. `scores.jsonl` has them as failed for the riders' hours. 41 older days, under their own rules, stand there for this comparison only, because most days that fail are among them. The two programs give the same verdict on 59 of all 64 days. On four of the others the full twin fails and the fast model passes 11, 11, 16, 8 of 16 plays: near and past the size that holds the fast model can be the kinder one. On the Saturday without the planner (375 cars) it is the stricter one: the full twin passes, and the fast model 6 of 16 plays. On the days that pass under these rules, the full twin's cars wait 0.1 minutes longer on average. On these days each car of the fast model keeps the energy use and the charging speed that the twin dealt it: a car's energy of the day is the same within 1.5%, and the fleet's battery at the end of the day lies inside the fast model's 16 plays on 17 of 23 days, and at most 3.6 points outside them on the others.

A separate check inside this project read the fast model beside the SQL, rule by rule, under rules 10. It differs in small things, nearly all of them on the strict side. On 240 Saturdays (the 144 that judge the size and 96 that this check drew) 450 cars held on 232 with the SQL's own values and on 227 with this model's, and no size changed.

`compare_parts.py` sets the parts of a visit side by side (`parts.json`). Over 9 days of the full twin (`d5c75533`, `2eb37e8d`, `d58351dd`, `710d1b74`, `10e335f4`) 3,270 full charges took 1.00 times the fast model's minutes for the same car, battery and air. 640 changes of cars at a charger, with the next car already waiting, took 5.2 minutes from power off to power on, and 5.7 in the fast model. 3,711 drives home took 21.9 minutes, and 1.2 chargers were out of work at a time.

**What a small error does.** `sweep.py edge` plays the same weeks again and changes only the charge. The full twin deals each car its own charging speed and its own thirst, and in the
fast model all cars of a model are alike:

| what changes in the fast model | the largest fleet that holds | its weakest day | the next size |
|---|---|---|---|
| as the sweeps have it | 400 | 144 of 144 Fridays | 425: 317 of 336 Saturdays |
| each car its own charging speed and thirst, the averages as they are | 425 | 320 of 336 Saturdays | 450: 119 of 144 Saturdays |
| a change of cars half a minute shorter, as the full twin's days have it | 425 | 321 of 336 Saturdays | 450: 298 of 336 Saturdays |
| every charge 3% longer | 400 | 325 of 336 Saturdays | 425: 307 of 336 Saturdays |
| every charge 3% longer, and each car its own speed and thirst | 400 | 323 of 336 Saturdays | 425: 122 of 144 Saturdays |

**How near the mark.** The fast model plays a size on 48 weeks, and on 96 and then 192 more where that does not settle it. `sweep.py all_weeks` plays the sizes at the edge of each season on every week that was drawn to judge them, 672: those 336, 96 that a separate check inside this project drew after that, and 240 that a second check fixed before the first of them was played. The mark is 95 in 100 on the weakest day of the week. On all 672 mild ones 375 cars hold on 672 Saturdays (100.0 in 100), 400 cars hold on 662 Saturdays (98.5 in 100), 425 cars hold on 641 Saturdays (95.4 in 100). In a July week 375 cars hold on 667 Saturdays (99.3 in 100), 400 cars hold on 616 Saturdays (91.7 in 100). In a January week 116 cars hold on 649 Saturdays (96.6 in 100), 125 cars hold on 646 Saturdays (96.1 in 100), 150 cars hold on 622 Saturdays (92.6 in 100). On 10 of the 10 Saturdays that 400 cars missed in mild weather too many charges started late. Over the 10, 83.5 to 92.7 in 100 charges started within 30 minutes, and the longest wait of the day was 47 to 81 minutes.

**A battery holds as much as a new one in both programs.** The twin deals each car a battery that is 88 to 100% healthy, 96% on average, and lets that slow the charge but not shorten the drive. `sweep.py wear` plays the mild weeks with
batteries that hold less: 375 cars hold if a battery holds 4% less and 375 cars hold if a battery holds 10% less.

So 400 is the most this depot holds. One small error is enough to lower it: it is 375 if each battery holds 4% less than a new one. It is no smaller if each car has its own charging speed and energy use, or if every charge takes 3% longer. The two service bays reach their own limit at about 470 cars on the average day of the week and at about 420 on a Saturday alone. On the average day it is at about 410 if every job there takes a tenth longer and at about 380 if a repair takes 90 minutes on average, not 75. Errors do not come alone: 15 inputs have never been measured for this depot, and most of them have more room to be worse than to be better.
`sweep.py range` draws 32 cases in which all of them are off at once, and `sweep.py cases` plays each on 48 other weeks: 325 cars hold in 19 of the 32 cases, and 275 in 29. That is what the size to plan with (half of the cases or more) and the size
to promise (9 in 10 or more) stand on.

## A day, and a weekend

A day is 36 simulated hours from 6 PM Central the evening before. The fleet starts settled: the fast model plays five days first and hands each car over as it
stands (`settle.py`). Twelve hours let the engine find its own rhythm. **The next 24 hours, 6 AM to 6 AM, are measured.** A weekend goes on without a break
from Thursday 6 PM, the evening before, and its days are measured one by one: Friday, Saturday and Sunday (the Sunday in a copy of each run that went on, `continue_day.py`). Each run has its own seed, so no two of them share a breakdown. Every day that counts for a size was dry, by the draw of the twin's own
weather. The Saturday at 14 °C, which counts for none, was wet: 11 mm of rain, and 27 in 100 drives home came late, where a dry day has 18. In neither program does rain dirty a car's sensors: see "Cars with dirty sensors" in `capacity.md`, because that is a condition of the number.

    ./run_p4.sh 400 171717 f12wk --step 1 --day weekend    # or monday ... sunday, july_saturday, january_tuesday, mild
    /var/tmp/ottoq_lab_venv/bin/python -I score_day.py ottoq_cap_normal_day_400_171717_f12wk --as-it-goes 3 --out scores.jsonl
    python3 sweep.py weeks limit all_weeks simple unplanned returns edge kind wear policy target january inputs miles mix data range cases surge crowds   # the fast model: every sweep of weeks that the two tables and this page read
    python3 sweep.py year year_plan year_plan_35 year_plan_40 year_from year_halves year_sure year_measured_heat year_plan_measured_heat year_guests year_guests_hard parking   # whole years. Both lines together: a night on four cores
    /var/tmp/ottoq_lab_venv/bin/python -I engine_start.py ottoq_cap_normal_day_400_171717_f12wk starts/400_171717_f12wk_sat.json 2026-09-19T11:00:00+00:00   # the fleet at 6 AM of a day played
    python3 fast_model.py check --scores scores.jsonl --starts starts --out both.json     # the same days in the fast model
    ./bays_alone.sh > sweeps/bays_alone.txt                # the two service bays (about 15 minutes)
    python3 -I capacity_table.py                           # writes capacity.md and capacity.json
    python3 -I input_table.py                              # writes inputs.md and inputs.json

One minute a tick matters. At five a post takes up to 10 minutes to change over, against about 5 at one, and a day near the limit fails
because of the clock and not because of the depot.

## The pass mark

A fleet size holds when three tests say so:

1. **the fast model**, over 48 weeks or more (stretches of 12 without a break): each day of the week, Monday to Sunday, holds at least 95 times in 100. One good day can be luck;
2. **the full twin**, on all its days of that season and size together, and on each of them no car is left at the gate, leaves short of its charge or with work open;
3. **the two service bays**, by a calculation of 20,000 days: at most 5 in 100 of the jobs that come by themselves start later than 30 minutes, on the average day of the week.

A day holds when:

- of all its charges, and of all its washes, at least **95 in 100 start within 30 minutes** of when the car could start them. The clock of a charge starts at the gate,
  or before it: when a car stands parked in the city at its calling line because no charger is open for it, or drives on with sensors that are due for a clean, those minutes count too. It stops when the car has its
  charger, and connecting takes 2 minutes more. A car that changes posts because its post broke is timed again. Time in a bay is not counted as waiting for a post. A car that reaches 15% is called in that minute, so none works on past its line:
  timed from that minute, at least 99.8 in 100 still start within 30 minutes on each of the 16 days played ("From the need" in `capacity.md`). **A wash that falls due while the car is out does not call it home** (the owner's rule). It is done on the next visit, and its clock starts there: at the end of the two weekends with 400 cars 26 and 28 cars were out with a wash overdue, by 7 and 7 hours on average and 19 at most. The plan asks for a wash every third day, and on these days a car got one every 2.4 to 3.5 days.
  With a due wash that calls the car home at that very minute, the largest fleet stays 400 cars, and 400 cars hold on 143 of 144 Saturdays, because the washes then come in waves and the wash bays are late. Called ahead of time as well, while chargers and wash bays have room, the largest fleet stays 400 cars, and 400 cars hold on 143 of 144 Saturdays;
- riders get at least 97% of the car-hours, from 8 AM to 10 PM, that the same cars would give them on that day in a depot with a charger for every car, 40 wash bays and 20 service bays. On a mild day that is 97% of what they ask for, and the full twin is held to that. On a very cold day, or with cars that use more energy, the cars themselves give less at any depot. What riders ask for is counted up to 90% of the fleet at one time: on a Friday and a Saturday evening they would take
  more cars than there are, and `capacity.md` has the share of everything they would take too;
- no car runs flat.

**The drive home is not a wait**, and it stands beside these figures: 22 minutes from the call to the gate on average, 7 to 48 for 90 of 100. **The fleet's battery** may end a Friday or a Saturday lower than it began, because lighter days follow: the Fridays took 0.8 and 3.4 points, the Saturdays took 0.8 and 0.9 points, the Sundays gave back 6.0 and 5.9 points (400 cars, `capacity.md`, "What a weekend takes out of the batteries"). A single day played by itself must end within 2.5 points of where it began.

Three waits inside the depot are in no figure, because they start no job late that a car could begin. A repair ends with a technician's sign-off, and the car stands until it comes: 6 times on nine usual days (two in January, one in July, both weekends with 400 cars), 36 minutes on average and 55 at most. A car that is called home for a fault that needs a service bay charges first when both bays are taken, and stays on its charger to the end when one opens: of the 55 such cars that reached a bay on those days 41 were in one within 3 minutes of the gate, and 14 charged first and were in one 41 to 116 minutes after it. And the clean of a car that was reported dirty was done 55 minutes after the report on average, the drive home included, and 143 at most, when an outside wash had to wait for the end of the charge.

**No wash waited longer than 30 minutes** on those days. The longest waited 10.

So a day that holds can still have a few cars that wait longer. `capacity.md` has the average wait, the longest of an average day and the longest of all days for every fleet size, and the largest fleet with **fewer than one car a day**
over 30 minutes.

**The two service bays are judged over many days and not day by day.** 400 cars send them about 12 jobs a day that come by themselves. One of those late is more than 5 in 100, so on many days the
bays miss the mark by one car. Over 20,000 average days 3.3 in 100 are late at 400 cars, and the mark is reached at about 470 cars. More jobs come on a Saturday: there
4.2 in 100 are late at 400 cars, and the mark is reached at about 420 (`bays_alone.c`, every run in `sweeps/bays_alone.txt`). The clock starts when the car is at the depot and free for the bay. A car that breaks down inside is towed to the bays first, about 25 minutes that are not counted, and a car
that charges first is free after its charge. Upkeep that OTTO-Q did ahead, in an empty bay, does not count for the mark: no car was called or held for it. What makes this margin is assumed: how long a
repair takes, and technicians day and night (`p4_bays.sql` has the what-ifs). **And it rests on where a fault is put right.** `p4_codes.sql` sorts the 22 codes of the twin's list:
17 are faults and 5 are messages, for which no car comes home. By the twin's own rates about half of the faults end at the charging post, with a clean, a restart or a technician's look, and the others need a bay. If every fault took a bay, the two bays would hold about 260 cars, and about 190 if the messages did too.
**A car with a battery or power fault is repaired before it charges** (`p4_battery.sql`, proposed on 2026-12-31; 0895 in the live engine, on in the twin since 2027-01-02). Every other car that finds both bays taken charges first. If one repair in ten is such a fault, 3.8 in 100 are late at 400 cars. If every car whose fault needs a bay
waited there for its repair, 8.5 in 100 would be, and the two bays would hold about 310 cars. The twin never sends 7 of its 22 codes: four for a low tire, and the three about the battery and the power. So this rule changes no day in the tables, and `battery_day.sql` is a test day that has such codes.
**The sorting is ours until a car maker gives its own.** With the engine's own upkeep intervals of today (maintenance every 36 days, calibration every 20) the two bays carry about 300 cars, and cannot keep up at 400: the intervals here, about once a quarter, are an assumption too (rule 15).

## More cars, more hours of work

A larger fleet works more hours for riders, also past the size that holds. `capacity.md` has them by fleet size, with an estimate of the fares: those hours at $16 to $24, the project's own price of a car-hour (`db/migrations/0569`, from a run rate of $350
million a year on about 2,500 cars, [a review of 2025](https://www.thedriverlessdigest.com/p/waymos-2025-year-in-review-the-year)). **It is an estimate before any cost, not a result of the simulation.** With 400 cars it is 5,744 hours and $92,000 to $138,000 a day. With 500 it would be 7,180 hours and $115,000 to $172,000 a day, but 9 in 100 charges start later than 30 minutes and 48 of 48 Saturdays miss the mark. So the 30 minutes set the size and not the income, and a longer wait would
buy more hours of work. That choice is Chase's.

## What the number stands on

`inputs.md`: every input, where it is from, how sure we are, and how many cars the depot would hold if it is something else. The last column is read from the sweeps,
never typed. `sweep.py range` puts 15 inputs off at the same time (miles, energy, the computer, what a battery holds, minutes on a charger, broken chargers, late cars, washes, dirt, repairs and so on), and `capacity.md`
has that range, for the chargers and the wash bays alone. `sweep.py kind` turns three things around that both programs take the easy way (the drive back to the riders, due washes that call no car, dirt that dries off a parked car): with all three the largest fleet stays 400 cars, and 400 cars hold on 142 of 144 Saturdays. The mix of cars, how full they are charged, the cold and the early calls are not in that range. What moves the number most: the cold, rain if it dirties the sensors, how well the drive home is known, which cars they are,
their miles and the energy of their computer, how full they are charged, and the battery at which a car comes home.

**OTTO-Q knows the drive home of every car to the minute, but for the delays.** The lab's planner reads the very minutes that the drive will take. Only the delays surprise it: 18 drives in 100, by 5 to 90 minutes. In the full twin's days 81 of 100 drives took the planned minutes, and 19 took longer, by 23 minutes on average (`input_sheet.json`). Real arrival times will miss their plan more often.
With other misses on top of those delays, in the fast model a mild week holds 425 cars (right at the mark: 320 of 336 Saturdays) if each drive misses its planned minutes by a quarter, and 400 cars if a car then keeps 7% for the gate and not 5%. It holds 375 cars if each drive misses by half and a car keeps 10%, and a car that misjudges its way by half can still run flat: 51 to 58 cars in 336 weeks at each size played, 375 and 400 cars. If the plan knows only the average drive and not where each car is, and a car keeps 8%, a mild week holds 400 cars as before, and no car runs flat. So before go-live: measure how far the arrival times that the cars report miss, and set the battery that a car keeps for the gate from that.

A charger does about 15 charges a day here, for a fleet with 13 cars for each charger. Others plan one for 6 or 7 cars, and their cars charge more often. A maker of charging robots says about 6,
for cars that are "running 24/7, three to four times per day" ([interview](https://ca.news.yahoo.com/recharge-those-robotaxis-more-robots-091401852.html)). In the model of a [research paper of 2026](https://arxiv.org/abs/2611.07699) the chargers stop being the limit when 1 car in 7 can charge at once: a car there works for
six hours at most and stays for one. Here a car drives about 153 miles a day and comes in about once, for a little over an hour, around the clock and by appointment. So about 18 of the 30 are at work at any time on average over a week, and on a Friday or a Saturday at most one working charger stands open for 6 to 10 hours of the day (4 such days of the full twin with 400 cars). That is also why a full depot has
little in reserve (see "Many cars at once").

## What was missing, and what was done about it

Found by reading finished lab days and the engine's own functions, then checked by independent readers. Every fix is a lab file. Since 2027-01-02
the fixes to OTTO-Q itself are in the live database too (0871 to 0898): twelve of their switches are on at the twin depot, and the planner's are not. The fixes to the twin's world are not (`TO_PRODUCTION.md`).

**In OTTO-Q itself.** The number needs these from production. Without them the same depot holds far fewer cars.

| what was missing | what it cost | the lab file |
|---|---|---|
| Nobody asked when a charger would be open. Cars were called at a battery line or on a night wave, and bunched at the gate while posts stood free at other hours | the largest loss of all. In a mild week the depot holds 150 cars if they come in waves at night, as the software called them until 2027-01-01, but at 15% battery (its own line was 40 to 45%), and 250 if each car just comes home at 15% and nobody looks at the chargers. It holds 275 if a car comes from 20% down while a charger stands open that no other car needs (the simple rule, on in the live twin since 2027-01-02, without a plan), and 400 if OTTO-Q plans the chargers and calls a car from 20% down before a rush, the rule here. With early calls at any hour, and not only before a rush, the fleet is the same, with more visits (1.16 a car a day and not 1.07) and longer waits (1.0 minutes on average and not 0.6). Each edge is judged over 48 weeks or more (`sweeps/policy.json`, `sweeps/limit.json`, `sweeps/simple.json`) | `p4_appointments.sql`: the charges of the next rush are spread back over the quiet hours before it, each call an appointment for a post that will be open when the car gets there, and a car at 15% is called at once. Cars are asked to come 15 minutes before their post opens, and a rush is started up to 4 hours before it must. Dirty sensors, a rider's report and a serious fault call it at once |
| **The engine would not call a car with dirty sensors while the depot looked busy**: with more cars on their way home than twice the free chargers. In a full depot that is 18 to 21 hours of the day. The car drove on, and no figure showed it | on two mild weekends with 475 cars 134 to 165 of the 166 to 187 such cars a day were called later than due, one of them 12 and a half hours. With those hours counted 80 to 86 in 100 charges of the four days start within 30 minutes, and not 99.8 to 100: 475 cars did not hold. In the fast model that rule holds 275 cars in a mild week. An independent recount found it | `p4_fair.sql`: called at once. `p4_appointments.sql`: the planner sees the dirt coming, as it sees a battery run down, and before a rush for the chargers a car may come for its clean from 25% dirt, not 35% |
| The line at the chargers ran by who is needed first and who charges fastest | on a 550-car Saturday all 5 charges that waited over 30 minutes at the depot were of the slowest model, and one owner's cars waited behind another's (rule 14) | `p4_fair.sql`: first come, first served, and minutes stood parked in the city count as waiting |
| A trouble code that came on the drive home was on no visit, and the check at the door did not read it | one car left with a safety-critical fault open, on a 550-car Saturday. The only case in the days played, and against rule 9 | `p4_traps.sql`: it goes on the visit, and the car stays until it is repaired |
| A collision led to no inspection and no repair | the bays looked emptier than they are, by about 1 car in 700 a day | `p4_traps.sql`: a car that can still drive comes home at once and is repaired. A car that has to be towed works no more on that run: the engine puts it in the yard with no visit, as if it had gone to a body shop (about 1 car every 2.5 days with 450) |
| A wash was due by the calendar night, with no memory of the last one | 34 to 71% of washes were on cars not near due, and the wash line stood two hours deep | `p4_washes.sql`: each car on its own clock, on a visit it makes anyway |
| Nothing counted the places inside: 270 of 300 cars "parked" at 3 AM in a depot that holds 131 | the night looked free | `p4_yard.sql`: a finished car no rider needs waits near the riders when the yard is full |
| Sensors were cleaned on arrival only from the line that calls a car home | a car left at 0.30 and came back for it hours later | `p4_fair.sql`: cleaned on every visit, while the car charges |
| The dispatcher counted a car on its way home as one that serves riders | its replacement left up to half an hour late | `p4_fair.sql`: only cars that are out count |
| Random draws ranked cars: 3 in 10 day arrivals "immediate dispatch", 3 in 4 night arrivals "hold" | one owner's car could wait behind another's (rule 14) | `p4_fair.sql` |
| A car called home for a serious fault got no repair, 17 of 17 | rule 9 | `p4_traps.sql` |
| A service bay's free time was read from the plan and not from the job in it | a broken car waited 48 minutes beside two empty bays, and two more waited 67 and 50 behind it | `p4_traps.sql` |
| A car left a service bay before its work could be done, and every job was ticked off | on one 650-car day 34 stays had 2,075 minutes of work in 1,495 minutes, and 15 were too short. The bays looked emptier than they are | `p4_bays.sql`: a stay lasts as long as the work in it |
| A bay was held for a car that was not ready, while a ready one waited beside it | 8 to 20 minutes at a time | `p4_bays.sql`: the first ready car takes the first free bay |
| A bay changed cars in no time: 69 of 73 changes on three days took 0 or 1 minute | the bays looked emptier than they are | `p4_bays.sql`: 3 minutes, an assumption |
| Upkeep came by a random draw or not at all | 3 to 5 cars in a day and a half went to a bay for work that nothing had measured, two of the six long waits came from that, and no car had its maintenance | `p4_upkeep.sql`: about once a quarter (rule 15) |
| A car that needed a service bay went to a charger first, also with a bay empty, and to the wash before its repair | 29 of 34 such cars on one 650-car day. An hour and a half later the bay was full. In the calculation 7.6 in 100 jobs late at 400 cars and not 3.3 | `p4_bays.sql`: an empty bay first, the charge and the wash after it |
| Upkeep that had waited until it was due came in twos and threes, in front of broken cars | in the calculation 18.8 in 100 of the service-bay jobs at 400 cars would wait over 30 minutes and not 7.6, and 10.3 at 300: the two bays, not the chargers, would hold the fleet | `p4_bays.sql`: done ahead in the last tenth of the quarter by a timetable, when no car known to need a bay would start later for it and riders have their cars |
| Wheel racks were loaded for cars out on the road | a car that stood charged and ready waited 3 hours and 34 minutes for a place in a rack | `p4_racks.sql` |
| A car's new wheels sat in the rack of the busy bay, and the arm of the empty one cannot reach them | one car stood ready for 39 minutes beside an empty bay. In the calculation 4.1 in 100 jobs late at 400 cars and not 3.3 | `p4_racks.sql`: a technician rolls the set to the empty bay, 10 minutes (an assumption) |
| A rider's report on a parked car was ticked off by a clean done before it | 5 of 20 such reports on one day | `p4_flags.sql` |
| A car worked on, and left the depot, with one or two small trouble codes open. The third called it. A plain message, such as heavy rain, counted like a fault | about half the departures of the full days under rules 10 had one or two open. The two bays would hold about 480 cars that way and not 470 | `p4_codes.sql`: every fault calls its car at once, each code is closed by its own work, and the check at the door holds a car with a fault. **The owner's rule, 2026-12-30** |
| A mess that the camera in the cabin sees called nobody. The engine counts litter, and nothing that decides reads it | a car drove on with a cabin that no rider wants | `p4_flags.sql`: the camera's report calls the car as a rider's does, 3 cars in 100 a day each (an assumption). **The owner's rule, 2026-12-30** |
| A car that the planner held at its charger line did not hear its other needs: a rider's report, dirty sensors, silence | one car of a July Saturday under rules 11 was called 6 minutes late. It took a car at 10% battery or less that waited for its appointment | `p4_appointments.sql`: the line holds back the charge only |
| A repaired car was not washed until a technician had signed | one wash on a full day waited 34 to 53 minutes | `p4_bays.sql`: washed meanwhile, and it still leaves only with the signature |
| A car kept the same 5% of battery for its drive home in all weather | at 2 °C a 75 kWh car with 5% stands for 55 minutes, and a delay can be 90 | `p4_appointments.sql`: it keeps enough to stand 90 minutes in that day's weather, and 1%. A 75 kWh car keeps 10% at 2 °C, 5% on a mild day |

**In the twin's world.** These make the lab's days like real ones. Some helped the number and some hurt it.

| what was wrong | the lab file |
|---|---|
| Every car out of the depot drove all the time, 275 miles a day, asked for or not. A Waymo drives about 143 | `p4_road.sql` |
| The self-driving computer drew 0.3 kW. Waymo's draws about 1 | `p4_road.sql` |
| Riders by hour were a hand-set curve that emptied the roads at night, and every day of the week was the same | `ridehail_v1.sql`, `p4_week.sql`: Chicago's 7.0 million trips, hour by hour, for each day of the week |
| A battery had no cooling, so a charge in 40 °C air took twice as long. Eight measured cars took 4% longer (finding G186, open in production) | `p4_cooled_pack.sql` |
| Power began the instant a car was given its post | `p4_plug_in.sql`: two minutes to drive in and connect |
| The Cybercab had a 75 kWh battery. EPA: 47.6 | `p4_traps.sql` |
| All of a run's rider reports fell in its first 14 hours, so the measured day had none | `p4_flags.sql` |
| The seed dealt the weather, so a "January day" could be a warm one | `p4_air.sql` |
| No day had one maintenance job | `p4_upkeep.sql` |
| Every run began with 1 car in 200 broken and 1 in 100 on worn tires, on top of the day's own | `p4_upkeep.sql`: a depot that has been at work repaired the broken cars yesterday, and changed two in five of the worn sets |
| No car was ever late on its way home. The twin deals each trip a card with its delay, and nothing read it | `p4_late.sql`: 18 of 100 cars come 5 to 90 minutes late, more in cold and rain |
| A repair always took 76 minutes, and a declined one the same again at once | `p4_bays.sql`: 30 to 119 minutes, as the engine draws it for a repair that it finds itself |
| All of the twin's trouble codes counted alike, and any repair cleared them all | `p4_codes.sql`: a code is open under its own name until its own work is done. About 4 cars a day come to a bay for one at 400 cars |
| The number of riders' reports was drawn for 24 hours, however long the run: the 36-hour days of rules 10 had 0.5 to 3.9% of the fleet a day and the two weekends 1.1 and 1.7% | `p4_flags.sql`: 3% a day, for the run as long as it is |

And four in the fast model itself. It drew the repair of a broken charger at random around 1.9 hours, with too few long ones: the engine's own repairs are half under an hour, and 1 in 20 over 7 hours. It sent
cars home for a sensor clean at random, 6 in 100 a day, where the engine goes by the dirt that each car gathers on the road: on a Friday or a Saturday about 4 cars in 10 come for that, at about 50% battery, and over a mild week a car comes for it about once in 3 days. And a car that warms its battery on the way
home (a what-if for January) did not set that energy aside first, so some reached the gate empty. And it held a car with dirty sensors in the city as the engine did, and counted no wait for it. It now has the engine's repairs and its dirt
rule, counts that wait, and plays the rule that calls such a car at once. With the old rule it says what the full twin's days say, that such a fleet does not hold, and it is the stricter of the two: 51 and 45 minutes on average where the full twin has 23 and 23 (475 cars, Fridays), 39 and 39 where the full twin has 32 and 31 (475 cars, Saturdays) and 48 where the full twin has 41 (425 cars, Saturday in July).

And two more in the fast model, found on 2026-12-31 by playing the full twin's days of rules 12 in it. Cars that were done stood on at empty chargers overnight, where the twin sends them to rest near the riders once the yard is full. And among cars with the same battery it always
sent out the lowest numbers first, so the same cars worked while the same cars stood: the engine sends the fullest first and lets chance decide between equals, minute by minute. With both put right a mild week holds 400 cars and not 375, and no other season's size moved. Every sweep here was played again after that.

And four in the scorer. It did not read the dirt, so it saw no wait of a car whose sensors were due. It took a car that broke down a second time inside a bay for one that had waited 83 minutes at the gate: its true longest wait there that day was 24. It counted a car that was towed after a crash as a visit.
An independent recount of six finished days found these three, and agreed with every other figure. And it timed a car that stood parked in the city against the calling line of a car at work, which is higher, and so it reported waits of up to 131 minutes that never happened. A parked car is now timed against its own line. Every row of
`scores.jsonl` under rules 9 and 10 was scored again, and rules 11 and 12 were scored with it from the start. Since rules 11 it also reads when each fault and each report came up and when its car was called. The older ones (rules 5 to 8) lack the wait of dirty sensors.

Two things a reader should know about the twin's own service bays. A repair whose sign-off the technician declines takes its time again, 8 in 100. And a
car that breaks down inside the depot is brought to the bays first, 25 minutes in the twin: `score_day.py` prints those minutes on a line of their own.

`p4_asked.sql` notes when each job was asked for, so that a wait is timed from there. `p4_speed.sql` and `p4_quick.sql` only make the same answers
come sooner.

**One figure in production reads wrong, and it matters to anyone outside.** `ottoq_visit_needs.arrived_at` is stamped when a car is called, about 22
minutes before it reaches the gate, so `public.ottoq_kpi_charge_wait` counts the drive home as waiting: on one 300-car day it says a median of 20
minutes where the cars waited 0. The true arrival is `ottoq_vehicle_dispatches.actual_return_at`, and `score_day.py` reads that one. 0871 (`waits_timed_from_the_gate`) puts it right, and its switch is off.

## Where the cars are when nobody rides

The depot has places for 131 cars and a few more in the bays. At 3 AM riders need few cars, so much of the fleet stands parked near the riders, away from the depot. On an average night 121 of 250 robotaxis stand there around 3 AM, and 228 of 400 (the fast model, `sweeps/parking.json`) (`capacity.json` has
the most that stood there at one time, as `rest_night`, by the cars' own speed readings). Without other parking the depot would keep only about 145 cars: at the quietest hour of a midweek night, 3 AM, riders ask for 1 car in 10 (by the same sum about 168 cars on a Friday night and 175 on a Saturday night). That parking is not in these days, and nor are the minutes of the drive from the depot back to the riders after a visit. The miles of that drive are: a car drives about 153 miles a day here, drives home included, and the published 143 has every mile of a car in it. With 11 to 12 minutes for the way back after each visit, the largest fleet is 425 cars and not 400, and 400 cars hold on 143 of 144 Saturdays.

## Many cars at once

At 5 PM the emptiest cars on the road are all called home in one minute, on top of the day's own calls. How many can come before more than 5 in 100 of them wait over 30
minutes? `sweep.py surge` plays it in the fast model for eight fleet sizes: **30 at a fleet of 100 to 200 cars, 20 at a fleet of 300 to 425 cars, 10 at a fleet of 450 cars**. `sweep.py crowds` asks the same of every third hour of a Wednesday and a Saturday: with 300 cars, at the worst hour 20 at once on a Wednesday and 10 on a Saturday (within 10 minutes: 10 and fewer than 5); with 400 cars, at the worst hour 15 at once on a Wednesday and 10 on a Saturday (within 10 minutes: 5 and fewer than 5). `capacity.md` has every hour.
A depot that is full by plan has little room for a crowd. That is the price of so many cars on 30 chargers, and it is why OTTO-Q spreads the calls.

The full twin checks that table. `continue_day.py` copies a Wednesday that was stopped at 4:59 PM and goes on from it, once each with the 20, the 30, the 40 and the 60 emptiest cars
called home in the same minute (`surge_now.sql`, read by `surge_read.py`). At 375 cars (run `a124b13d`): 20 at once waited 11 minutes on average and 29 at most, 100 in 100 within 30 (the fast model: 3.5 on average, 100 in 100), and after 68 minutes no car waited over 30 any more; 30 at once waited 25 minutes on average and 56 at most, 63 in 100 within 30 (the fast model: 13.4 on average, 82 in 100), and after 101 minutes no car waited over 30 any more; 40 at once waited 34.8 minutes on average and 76 at most, 45 in 100 within 30 (the fast model: 24.1 on average, 54 in 100), and after 124 minutes no car waited over 30 any more; 60 at once waited 55.7 minutes on average and 123 at most, 35 in 100 within 30 (the fast model: 46.7 on average, 34 in 100), and after 182 minutes no car waited over 30 any more.
Copies of one day share its run, so tell them apart by database name.

## A transformer fails

The same Wednesday once more, with transformer TX-A1 out from 4:59 PM to 8:59 PM (`transformer_out.sql`, both days in `outage.jsonl`, 375 cars, run `a124b13d`): 5 working chargers stop, and with others out for repair about 23 of the 30 work through those hours. Of the day's charges 98.9 in 100 start within 30 minutes and 100 without the failure, the average wait is 2.7 minutes and 0.2 without it, the longest 43 and 7. Riders get 99.8% of their car-hours on both days, no car is left short, and on neither day does a car reach the gate under 5% battery.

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
| `run_p4.sh` | one day or one weekend in the engine. `RULES` in it is the number of the files' rules; a day under an older number does not count |
| `p4_*.sql`, `ridehail_v1.sql` | the lab files above. Their headers hold the sources. The files 0871 to 0898 in `db/migrations/` are the same rules written for OTTO-Q itself, in the live database since 2027-01-02, and each changes nothing until a person turns its switch (`TO_PRODUCTION.md`) |
| `whatif_*.sql` | one input changed (`--what-if`, `--target`) |
| `settle.py`, `engine_start.py`, `starts/` | the fleet handed to the engine at 6 PM, and the engine's fleet handed back at 6 AM |
| `score_day.py`, `scores.jsonl` | a finished day, scored. `rules` in a row says which rules it was played under |
| `input_sheet.py`, `input_sheet.json` | what the cars and stations really did: drive home, minutes on a charger by model, each job, trips and miles a day |
| `capacity_table.py`, `capacity.md`, `capacity.json` | the answer. The cockpit's Capacity tab and `../findings/P4.sql` carry `capacity.json` |
| `capacity_finding.py` | the same answer as a row for `ottoq_research_findings` (`../findings/P4.sql`) |
| `input_table.py`, `inputs.md`, `inputs.json` | the input sheet, with the fleet size for each input that may be wrong |
| `brief/` | a one-page brief for partners and investors, and the program that makes its data from `capacity.json` |
| `sweep.py`, `sweeps/` | the fast model: `weeks.json` (48 weeks for each size, mild, July and January), `year.json` (18 years, each without a break), `year_plan.json` (the same years with the plan for cold days, proposed), `year_plan_35.json` and `year_plan_40.json` (with 5 and 10 more chargers), `year_from.json` and `year_halves.json` (the plan at other temperatures, and each half of it alone), `year_sure.json` (the unmeasured inputs off at once, both ways), `year_guests.json` and `year_guests_hard.json` (personal cars that live at the depot), `parking.json` (how many robotaxis stand in another lot at night), `policy.json` and `limit.json` (ways of calling cars home), `simple.json` (the simple rule without the plan, in each season, and both ways with the live software's own reserve), `returns.json` (what an owner's return percentage costs), `range.json` and `cases.json` (15 inputs off at once: 32 cases, and how many of them each fleet survives), `edge.json` (a slower or a quicker charge at the edge), `all_weeks.json` (the sizes at the edge of each season on all 672 weeks that were drawn to judge them), `kind.json` (three easy assumptions turned around), `wear.json` (worn batteries), `surge.json` and `crowds.json` (many cars at once), and what each input is worth |
| `bays_alone.c`, `bays_alone.sh`, `sweeps/bays_alone.txt` | the two service bays alone, 20,000 days a line. The judge of the bays, also for other answers to where a fault is put right |
| `why_fail.py` | each missed day of the fast model, and what it missed on: waits, washes, riders, the air, the rain |
| `compare_parts.py`, `parts.json`, `both.json` | the parts of a visit in the full twin's days beside the fast model's, and whole days in both |
| `continue_day.py`, `surge_now.sql`, `surge_read.py`, `surge.jsonl` | many cars at once in the full twin |
| `transformer_out.sql`, `outage.jsonl` | the day that lost a transformer, and the same day without the failure |
| `battery_day.sql` | a test day with many battery and power faults, and the I-PACEs held to 90% charge as Jaguar's recall of 2026 asks. No size is read from it |
| `first_step_check.sql` | for the live twin: whether the rules of 2026-12-30 and 2026-12-31 held in a run, twelve questions with what each answer should be (`TO_PRODUCTION.md`, "The first step"). It only reads |
| `first_step_on.sql`, `first_step_off.sql` | for the live twin: turn those rules on, all of them or none, and the way back |
| `record_day.py` | every minute of a day, for the cockpit's recorded-day page |
| `jobs_*.txt`, `results.jsonl` | the days as queued, and one row a run from the harness |

## Superseded

Nothing before rules 12 may be quoted. **Rules 11** let a car work on to about 10% battery, called it for the next charger to open, and early at 20% at most: 450 cars in a mild week, 400 in July and 125 in January. Their thirteen full days are in `scores.jsonl` (`run_p4.sh --latest 0` plays them). **Rules 10** gave the same three sizes. There a car worked on with one or two small trouble codes, the third called it to a service bay, plain messages counted as codes, and only riders reported a dirty car, fewer of them than they should. Their eleven full days are in `scores.jsonl`: eight
usual ones, a very cold Saturday, a cool one and a Friday without the planner. Nothing before rules 10 may be quoted even beside them. The riders' part of the pass mark changed once more after that, on 2026-12-30: a depot could cost riders three points of their hours with normal cars, and only one with cars that use more energy. In the cases with many inputs off at once that named 150 cars where nobody waited. Now it is the same share for every car. No mild and no July figure moved: there riders never got less than 97%. **Rules 9 named 475 cars, and that was too many**: the engine held cars with dirty sensors out in the city while the depot looked busy, and no wait counted it. They also cleaned sensors only from 20% dirt and let a third small trouble code wait
for a free bay. Their six days are in `scores.jsonl`, scored again with the wait counted: the five with 425 and 475 cars fail. Rules 1 to 4 were days of 2026-12-29 and 2026-12-30, before the service bays were right. Rules 5 had no late cars, called cars 5 minutes
before their post opened, and kept the same 5% in the cold: their 600-car July day, 650-car mild day and 450-car January day are in `scores.jsonl`, and a first transformer test with 600 cars is in `outage.jsonl`. Rules 6 judged each kind of day
after days like itself, let OTTO-Q call cars early at up to 35% battery and once every 24 hours, served the charger line in the engine's order, and gave a bay no time to change cars: their six days are in `scores.jsonl` too. No day was scored under rules 7.
Rules 8 let OTTO-Q call any car up to an hour early while a charger was open, at 25% battery at most, so nearly every car that came to charge was called at 12 to 25%, 16 to 18% in the middle, with a rush ahead or without one. Now it may only before a rush, and at 20% at most. On the busiest days most calls for a charge are still early ones (25 to 50 in 100 on the 9 Fridays and Saturdays of the full twin with 375 and 400 cars, at about 20% battery, and 15 to 23 in 100 on the days played in full on a Sunday and a Wednesday). A July Saturday with 425 cars and a Friday with 475, both passed, are in `scores.jsonl` (`--rule hour` plays them).
`curve.py`, `capacity_curve.*`, `days.jsonl`, `wait_table.*`, `read_day.py`, `post_states.sql`, `surge_return.sql`,
`surge_pct_*.sql`, `surge_smoke_hour6.sql`, `ridehail_real_mileage.sql`, `ridehail_trip_home.sql`, `ridehail_pull_*.sql`, `whatif_deep_cycle.sql` and
`whatif_deploy_floor_75.sql` belong to the days of 2026-12-28 and 2026-12-29: cars called home at 45 to 80% battery, or driving all day for nobody, on a
five-minute clock. They stay as the record of how the answer was reached. `demand_*.sql` gave the Saturdays and Sundays until rules 6 their riders. `p4_week.sql` replaces them.

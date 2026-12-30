#!/bin/bash
# Every run of bays_alone.c behind the figures in p4_bays.sql, p4_upkeep.sql and README.md: 2,000 days each, THREADS (4) at a time, about 15 minutes.
#   bays_alone.sh > sweeps/bays_alone.txt
set -eu; cd "$(dirname "$0")"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; gcc -O2 -o "$B/bays_alone" bays_alone.c -lm
all() { local t=$1; shift; echo; echo "$t"; for n in $SIZES; do echo $n "$@" | sed 's/^/cars=/'; done | xargs -P ${THREADS:-4} -L 1 "$B/bays_alone" | sort -n; }
echo "Two service bays alone, 2,000 days a line (bays_alone.c). LAB ONLY: a calculation, no engine day."
SIZES="300 350 400 425 450 475 500 550 600 650"
all "The rules here: upkeep by timetable, an empty bay before the charge, a third small trouble code calls the car at once"
SIZES="300 350 400 450 500 550 600 650"
all "A third small trouble code by appointment, after 4 hours at most (rules 6 to 9)" codes=1
all "The rules here, but every car charges first" first=0
all "The same, and no upkeep ahead" first=0 rule=0
SIZES="100 150 200 225 250 300 350 400 450"
all "No car leaves with a trouble code open: every small code is repaired in a bay on the car's next visit" fix=1
SIZES="200 250 300 350 375 400 425 450 475"
all "Only the moderate codes are repaired on the next visit (43 in 100 of the small ones)" fix=0.43
SIZES="300 350 400 425 450 475 500"
all "Only the codes a person must put hands on (22 in 100: steering motor, brake pads, lidar)" fix=0.22
SIZES="350 400 450 500 550 600"
echo; echo "What if (the rules here)"
all "no time between two cars" change=0
all "no collisions" coll=0
all "both, and every day alike (the calculation until 2026-12-30)" change=0 coll=0 week=0
all "a Saturday alone" only=5
all "a repair takes 90 minutes on average, not 75" repair_longer=1.2
all "every job takes a tenth longer" longer=1.1
all "every job takes a quarter longer" longer=1.25
all "one repair in ten takes 6 hours longer" slow_repair=0.1
all "nobody knows how long a repair will take" blind=1
all "repairs a quarter more often" serious=0.0083 repair=0.0038
all "repairs twice as often" serious=0.0132 repair=0.0061
all "half as many small codes again" small=0.067
all "a third small trouble code sends no car to a bay" codes=2
all "a finished car stands 3.4 hours, not 2" stand=3.4
all "the technician passes every repair" redo=0
all "the timetable is 40 minutes out, not 20" lead_error=40
all "a set of wheels stays in its rack: its car waits for that bay" carry=-1
all "tires last half as long (14,000 miles a set)" tire_life=0.5
all "208 miles a car a day" miles=208
SIZES="450 500 600 700 800"
all "a third bay" bays=3
SIZES="200 250 300 350 400 450 500"
all "a third bay, and no car leaves with a trouble code open" bays=3 fix=1
SIZES="350 400 450 500 550 600"
all "a third bay, and only the moderate codes are repaired on the next visit" bays=3 fix=0.43
SIZES="150 200 300 400"
all "one bay is shut for good" bays=1
all "technicians only from 6 AM to 10 PM" hours=16
all "the engine's present intervals (maintenance every 36 days, calibration every 20) with the rules here" quarter=36 calib_days=20

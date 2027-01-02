#!/bin/bash
# Every run of bays_alone.c behind the figures in p4_bays.sql, p4_upkeep.sql and README.md: 20,000 days each, THREADS (4) at a time, about 25 minutes. A line of 2,000 days can be 0.4 in 100 off.
#   bays_alone.sh > sweeps/bays_alone.txt
set -eu; cd "$(dirname "$0")"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; gcc -O2 -o "$B/bays_alone" bays_alone.c -lm
all() { local t=$1; shift; echo; echo "$t"; for n in $SIZES; do echo $n "$@" days=20000 | sed 's/^/cars=/'; done | xargs -P ${THREADS:-4} -L 1 "$B/bays_alone" | sort -n; }
echo "Two service bays alone, 20,000 days a line (bays_alone.c). LAB ONLY: a calculation, no engine day."
SIZES="300 350 375 400 425 450 475 500 550 600 650"
all "The rules here: upkeep by timetable, an empty bay before the charge, every fault calls its car at once and those that need hands on the car take a bay"
SIZES="150 200 225 250 275 300 350 400 450"
all "Every fault is put right in a service bay, none at the charging post" small=0.0281
all "Every code is, the messages too" small=0.0444
SIZES="300 350 400 450 475 500 550 600 650"
all "One or two small codes may stay open, the third calls the car at once (rules 10, and the live twin today)" small=0.0444 debt=3
all "The third by appointment, after 4 hours at most (rules 6 to 9)" small=0.0444 debt=3 codes=1
SIZES="200 300 350 375 400 425 450 475 500"
all "A car with a battery or power fault (taken as one repair in ten) waits for its repair and charges after it (proposed 2026-12-31)" hold=0.1
all "Every car whose fault needs a service bay waits for its repair and charges after it" hold=1
SIZES="300 350 400 450 500 550 600 650"
all "The rules here, but every car charges first" first=0
all "The same, and no upkeep ahead" first=0 rule=0
SIZES="350 375 400 450 500 550 600"
echo; echo "What if (the rules here)"
all "no time between two cars" change=0
all "no collisions" coll=0
all "both, and every day alike (the calculation until 2026-12-30)" change=0 coll=0 week=0
all "a Saturday alone" only=5
all "a repair takes 90 minutes on average, not 75" repair_longer=1.2
all "every job takes a tenth longer" longer=1.1
SIZES="200 250 300 350 400 450 500 550 600"
all "every job takes a quarter longer" longer=1.25
all "one repair in ten takes 6 hours longer" slow_repair=0.1
SIZES="350 400 450 500 550 600"
all "nobody knows how long a repair will take" blind=1
all "repairs a quarter more often" serious=0.0083 repair=0.0038
SIZES="200 250 300 350 400 450 500 550 600"
all "repairs twice as often" serious=0.0132 repair=0.0061
all "half as many faults again" serious=0.0099 small=0.0146
all "twice as many faults" serious=0.0132 small=0.0194
SIZES="350 400 450 500 550 600"
all "no small fault needs a bay" small=0
all "a finished car stands 3.4 hours, not 2" stand=3.4
all "the technician passes every repair" redo=0
all "the timetable is 40 minutes out, not 20" lead_error=40
all "a set of wheels stays in its rack: its car waits for that bay" carry=-1
all "tires last half as long (14,000 miles a set)" tire_life=0.5
all "208 miles a car a day" miles=208
SIZES="450 500 600 700 800"
all "a third bay" bays=3
SIZES="350 400 450 500 550 600"
all "a third bay, and every fault is put right in a service bay" bays=3 small=0.0281
SIZES="150 200 300 400"
all "one bay is shut for good" bays=1
all "technicians only from 6 AM to 10 PM" hours=16
all "the engine's present intervals (maintenance every 36 days, calibration every 20) with the rules here" quarter=36 calib_days=20

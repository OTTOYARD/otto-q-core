#!/bin/bash
# Every run of bays_alone.c behind the figures in p4_bays.sql, p4_upkeep.sql and README.md: 2,000 days each, four at a time, about 15 minutes.
#   bays_alone.sh > sweeps/bays_alone.txt
set -eu; cd "$(dirname "$0")"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; gcc -O2 -o "$B/bays_alone" bays_alone.c -lm
all() { local t=$1; shift; echo; echo "$t"; for n in $SIZES; do echo "cars=$n $*"; done | xargs -P 4 -L 1 "$B/bays_alone" | sort -n; }
echo "Two service bays alone, 2,000 days a line (bays_alone.c). LAB ONLY: a calculation, no engine day."
SIZES="350 450 550 600 650 700 750 850"
all "The rules here: upkeep by timetable, an empty bay before the charge, a third small trouble code by appointment"
all "A third small trouble code calls the car at once (the engine today, and the rules until 2026-12-30)" codes=0
all "The same, and every car charges first" codes=0 first=0
all "The same, and no upkeep ahead" codes=0 first=0 rule=0
SIZES="350 450 550 600 650 700"
echo; echo "What if (the rules here)"
all "a third small trouble code sends no car to a bay" codes=2
all "worn tires are renewed ahead too, by the timetable" tires=1
all "half as many small codes again" small=0.067
all "repairs a quarter more often" serious=0.0083 repair=0.0038
all "repairs twice as often" serious=0.0132 repair=0.0061
all "every job takes a quarter longer" longer=1.25
all "one repair in ten takes 6 hours longer" slow_repair=0.1
all "the technician passes every repair" redo=0
all "the timetable is 40 minutes out, not 20" lead_error=40
all "a set of wheels stays in its rack: its car waits for that bay" carry=-1
all "tires last half as long (14,000 miles a set)" tire_life=0.5
all "208 miles a car a day" miles=208
all "no car is late" late=0
SIZES="650 700 750 850"
all "a third bay" bays=3
SIZES="150 250 350 450"
all "one bay is shut for good" bays=1
all "the engine's present intervals (maintenance every 36 days, calibration every 20) with the rules here" quarter=36 calib_days=20

#!/bin/bash
# Every run of bays_alone.c behind the figures in p4_bays.sql, p4_upkeep.sql and README.md: 2,000 days each, four at a time, about 3 minutes.
#   bays_alone.sh > sweeps/bays_alone.txt
set -eu; cd "$(dirname "$0")"; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; gcc -O2 -o "$B/bays_alone" bays_alone.c -lm
all() { local t=$1; shift; echo; echo "$t"; for n in $SIZES; do echo "cars=$n $*"; done | xargs -P 4 -L 1 "$B/bays_alone" | sort -n; }
echo "Two service bays alone, 2,000 days a line (bays_alone.c). LAB ONLY: a calculation, no engine day."
SIZES="350 450 550 650 700 750 850 950"
all "The rules here: upkeep by timetable, and an empty bay at the gate comes before the charge" rule=2 first=1
all "The timetable alone: every car charges first" rule=2 first=0
all "Rules 4 of run_p4.sh: upkeep only while no car has service-bay work open anywhere, charge first" rule=1 first=0
all "No upkeep ahead, charge first" rule=0 first=0
SIZES="450 500 550 650 700 750 850"
echo; echo "What if (the rules here)"
all "a third small trouble code sends no car to a bay" codes=0
all "half as many codes again" codes=0.067
all "repairs as the four days counted them (0.0074 a car a day)" repair=0.0074
all "repairs a quarter more often (0.0121 a car a day, the most the 16 counted ones allow)" repair=0.0121
all "every job takes a quarter longer" longer=1.25
all "one repair in ten takes 6 hours longer" slow_repair=0.1
all "a third small code sends no car to a bay, and every job takes a quarter longer" codes=0 longer=1.25
all "the timetable is 40 minutes out, not 20" lead_error=40
all "a set of wheels stays in its rack: its car waits for that bay" carry=-1
all "tires last half as long (14,000 miles a set)" tire=0.0102
SIZES="700 750 850 950"
all "a third bay" bays=3
SIZES="150 250 350 450"
all "one bay is shut for good" bays=1
all "the engine's present intervals (maintenance every 36 days, calibration every 20), no upkeep ahead, charge first" quarter=36 calib_days=20 rule=0 first=0
all "the engine's present intervals with the rules here" quarter=36 calib_days=20

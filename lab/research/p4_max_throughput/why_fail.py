#!/usr/bin/env python3
"""why_fail.py: what the days that miss the mark have in common, in the fast model.

    python3 why_fail.py mild 425,450 2000 16
    python3 why_fail.py january 75,116,125 100 8

Plays RUNS runs of 12 weeks of a season (sweep.py's own, under its headline rule), from run number FIRST on, for each fleet size, and lists every day that
misses: the share of charges and of washes within 30 minutes, the riders' share from 8 AM to 10 PM and what the same cars would give them with a charger for
each of them, the cars that ran flat, the day's air and rain, and the waits. README.md, "The answer", says what the lists show. It writes no file."""
import sys

import sweep

if __name__ == "__main__":
    season, first, runs = sys.argv[1], int(sys.argv[3]), int(sys.argv[4])
    for fleet in (int(x) for x in sys.argv[2].split(",")):
        missed = [(k, i // 7, x) for k in range(runs) for i, x in enumerate(sweep.chain((sweep.RULE, fleet, season, first + k, 84))["days"]) if not x["holds"]]
        print(f"{fleet} cars: {len(missed)} of {runs * 84} days missed")
        for run, week, x in missed:
            print(f"   run {run} week {week} {x['day'][:3]}: within 30 {x['within_30_pct']:.1f}, washes {x['wash_within_30_pct']:.1f}, riders {x['riders_served_8am_10pm_pct']:.1f} (with a charger for every car {x.get('riders_no_limit')}), "
                  f"flat {x['flat']}, air {x['air']:.1f}, rain {x['rain_mm']:.0f} mm, wait {x['wait_mean']:.1f}, longest {x['wait_max']:.0f}")

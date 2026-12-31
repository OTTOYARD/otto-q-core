#!/usr/bin/env python3
"""The hour-of-day shape of ride-hail demand, measured, for the lab's ride-hail duty cycle (ridehail_v1.sql).

Source: City of Chicago, "Transportation Network Providers - Trips (2023-2024)", data.cityofchicago.org dataset n26f-ihde,
every reported ride-hail trip. Pulled 2026-12-29 with the query in QUERY below: trips started 2024-09-08 to 2024-10-05
(four whole weeks, 6,996,805 trips), counted by start hour (local, Central) and day of week. Mean trip: 20.4 minutes,
7.4 miles. The answer as downloaded is beside this file.

Prints the Tuesday-to-Thursday shape as a share of its busiest hour: what ottoq_deploy_target_fraction is given in
ridehail_v1.sql. Run: python3 -I demand_shape.py [--fetch]
"""
import json, os, sys, urllib.parse, urllib.request
HERE = os.path.dirname(os.path.abspath(__file__))
FILE = os.path.join(HERE, "chicago_tnp_2024-09-08_to_2024-10-05_by_hour_dow.json")
QUERY = {"$select": "date_extract_hh(trip_start_timestamp) as hh, date_extract_dow(trip_start_timestamp) as dow, "
                    "count(*) as n, avg(trip_seconds) as secs, avg(trip_miles) as miles",
         "$where": "trip_start_timestamp between '2024-09-08T00:00:00' and '2024-10-06T00:00:00'",
         "$group": "hh,dow", "$limit": "500"}
if "--fetch" in sys.argv:
    url = "https://data.cityofchicago.org/resource/n26f-ihde.json?" + urllib.parse.urlencode(QUERY)
    open(FILE, "wb").write(urllib.request.urlopen(url, timeout=600).read())
rows = json.load(open(FILE))
wk, tot, secs, miles = [0.0] * 24, 0.0, 0.0, 0.0
for r in rows:
    n = float(r["n"]); tot += n; secs += n * float(r["secs"]); miles += n * float(r["miles"])
    if int(r["dow"]) in (2, 3, 4):      # Tuesday to Thursday (0 is Sunday)
        wk[int(r["hh"])] += n
peak = max(wk)
print(json.dumps({"trips": int(tot), "mean_trip_min": round(secs / tot / 60, 1), "mean_trip_miles": round(miles / tot, 2),
                  "tue_to_thu_share_of_busiest_hour": [round(x / peak, 3) for x in wk]}, indent=1))

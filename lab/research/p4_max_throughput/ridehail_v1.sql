-- Ride-hail duty cycle, version 1. LAB ONLY (p2_capacity/capacity_day.py --lab-sql); never applied to production.
-- Run with:  --dial reserve_margin_pct=5 --dial soil_rate_per_km=0.0008  and, for the 80% charge, whatif_charge_target_80.sql.
--
-- Chase, 2026-12-29: cars "would theoretically be randomly out and servicing riders back-and-forth, and then only return
-- based on their parameter ... if they're at 10%, they're fine and then when they get close to 5% charge, they need to head
-- back ... if they are at 10% and any given trip requires 10+ battery percentage ... they need to return ... otherwise if
-- they're at 20 or 30 or 40% they should still be out collecting revenue".
--
-- What the twin does today, read from the engine and from the lab day ottoq_cap_normal_day_200_171717_deep80:
--   1. Only 134 of about 570 trips home were for charge. Sensor soil sent 125 cars home at 43%, falling demand 88 at 36%,
--      the night pre-stage 77 at 76%, the wash cadence 42 at 51%.
--   2. The twin drives a car 443 km (275 miles) a day; soil builds by the kilometre (soil_rate_per_km 0.0016), so a car
--      crosses the sensor-soil line (0.35) about twice a day. A real robotaxi drives about half that: 7,000 Waymo cars and
--      more than 7 million miles a week (December 2026) are about 143 miles a car a day (my division, not a published
--      figure). California is higher: 13.1 million miles in September 2026 over about 2,100 cars is about 208, which the lab
--      runs as its upper case. An earlier note here put California at 3,000-3,300 cars, and so at 130-150 miles: the fleet
--      was overstated (corrected 2026-12-30). The twin's energy an hour out (7.2 kW, 98 kWh a car a day) is near a real
--      car's, since its energy a mile is light (26-28 kWh per 100 miles against about 40) by nearly the same factor.
--   3. Demand by hour is a hand-set curve that takes nearly every car off the road from midnight to 4 AM (0.5-3% of the
--      peak). Measured ride-hail keeps 10-27% of the peak hour's trips through the night.
--
-- What this file changes, on the replica only:
--   a. A car's reserve is 5% (vehicles.min_soc_threshold). With the run's reserve_margin_pct = 5, the charge recall is
--      decided at 10% or below: the floor plus one more trip (a mean 20.4-minute trip at the depot's p99 burn of 0.20% a
--      minute is 4.1 points). The kernel's critical rung (reserve plus the burn of the drive home) is usually under it, and
--      over it on 17% of the checks of a finished day (53,243 read): a car far from the depot is then called above 10%.
--   b. Demand by hour is Chicago's measured ride-hail shape, Tuesday to Thursday (ridehail/demand_shape.py; 6,996,805
--      trips, 2024-09-08 to 2024-10-05), as a share of the busiest hour. The scenario's peak (90% of the fleet) is kept.
--   c. (by dial) soil builds at 0.0008 a km, so a car's soil in a day is what 225 real km would give at the twin's rate.
-- Not changed: the wash cadence, the night pre-stage, faults, the charge curves, hand-over times, the depot.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.vehicles SET min_soc_threshold = 5 WHERE home_depot_id = '11111111-1111-1111-1111-111111111111';

CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_fraction(p_hour integer, p_peak numeric DEFAULT 0.90)
 RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak,0.90),
    COALESCE(p_peak,0.90) * (ARRAY[0.269,0.157,0.105,0.106,0.165,0.299,0.475,0.676,0.889,0.867,0.742,0.742,
                                   0.766,0.778,0.793,0.834,0.854,0.938,1.000,0.953,0.821,0.787,0.711,0.529]
                             )[(((p_hour % 24)+24)%24) + 1]));
$f$;

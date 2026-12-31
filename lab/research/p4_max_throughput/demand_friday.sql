-- Riders by hour on a Friday, 6 AM Friday to 6 AM Saturday, in units of the Tuesday-to-Thursday peak hour: the same Chicago
-- file as ridehail_v1.sql (7.0 million trips, 2024-09-08 to 2024-10-05). LAB ONLY; run after ridehail_v1.sql. A Friday asks
-- for 1.35 times the weekday's trips: a weekday until 2 PM, then above the weekday peak from 4 PM to midnight. The fleet
-- still sends out at most the scenario's peak share (90%), so the hours above 1.0 all read as the peak.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_fraction(p_hour integer, p_peak numeric DEFAULT 0.90)
 RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak,0.90),
    COALESCE(p_peak,0.90) * (ARRAY[0.923,0.700,0.491,0.302,0.243,0.257,0.484,0.657,0.855,0.838,0.818,0.822,
                                   0.846,0.870,0.902,0.957,1.017,1.188,1.329,1.362,1.180,1.156,1.236,1.139]
                             )[(((p_hour % 24)+24)%24) + 1]));
$f$;

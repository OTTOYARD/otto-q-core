-- Riders by hour on a Saturday, 6 AM Saturday to 6 AM Sunday, in units of the Tuesday-to-Thursday peak hour: the same Chicago
-- file as ridehail_v1.sql (7.0 million trips, 2024-09-08 to 2024-10-05). LAB ONLY; run after ridehail_v1.sql. A Saturday asks
-- for 1.4 times the weekday's trips, runs above the weekday peak from 3 PM to 1 AM and is quiet from 4 AM to 9 AM. The fleet
-- still sends out at most the scenario's peak share (90%), so the hours above 1.0 all read as the peak.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_fraction(p_hour integer, p_peak numeric DEFAULT 0.90)
 RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak,0.90),
    COALESCE(p_peak,0.90) * (ARRAY[1.097,0.796,0.594,0.391,0.291,0.282,0.350,0.442,0.589,0.712,0.850,0.901,
                                   0.951,0.978,1.043,1.083,1.177,1.290,1.383,1.405,1.240,1.207,1.291,1.243]
                             )[(((p_hour % 24)+24)%24) + 1]));
$f$;

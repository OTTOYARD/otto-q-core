-- Riders by hour on a Sunday, 6 AM Sunday to 6 AM Monday, in units of the Tuesday-to-Thursday peak hour: the same Chicago
-- file as ridehail_v1.sql (7.0 million trips, 2024-09-08 to 2024-10-05). LAB ONLY; run after ridehail_v1.sql. A Sunday asks
-- for 1.08 times the weekday's trips, most of them in its first hours: Saturday night runs on until 3 AM. The day measured here
-- (from 6 AM) is quieter than a weekday, busy from 10 AM to 6 PM with no rush. But it follows the week's two busiest days, so
-- the fleet starts it with less battery.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION public.ottoq_deploy_target_fraction(p_hour integer, p_peak numeric DEFAULT 0.90)
 RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak,0.90),
    COALESCE(p_peak,0.90) * (ARRAY[0.312,0.193,0.133,0.133,0.203,0.329,0.345,0.394,0.488,0.657,0.840,0.904,
                                   0.890,0.847,0.856,0.895,0.868,0.889,0.878,0.822,0.737,0.657,0.603,0.480]
                             )[(((p_hour % 24)+24)%24) + 1]));
$f$;

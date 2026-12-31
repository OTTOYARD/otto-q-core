-- P4, the days of the week. LAB ONLY; run after ridehail_v1.sql, p4_fair.sql and p4_road.sql, in a run that begins on a named day of the week
-- (run_p4.sh --day thursday, --day weekend). Never applied to production.
--
-- The engine knows the hour and not the day: its riders' curve is the average of a Tuesday, a Wednesday and a Thursday. The same Chicago file
-- (ridehail/, 7.0 million trips, 2024-09-08 to 2024-10-05) has the days apart, and they differ. A lab day runs from 6 AM to 6 AM and has its own night:
-- against that average a Monday has 0.87 of the trips, a Tuesday 0.94, a Wednesday 0.98, a Thursday 1.08, a Friday 1.33, a Saturday 1.40 and a Sunday
-- 0.93. A fleet is one size all week, so the busy days decide it, and the days after them have to charge what the busy ones took out of the batteries.
-- From here on the calendar of the run says which day it is, for the riders a car is sent to, for the planner's look at the hours ahead and for the scorer.
-- share: trips in that hour against the busiest hour of the average Tuesday to Thursday. Hours above 1.0 read as the peak: a fleet never sends out more
-- than the scenario's peak share (90%), so on a Friday and a Saturday evening riders would take more cars than there are. 0 is Sunday.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE TABLE IF NOT EXISTS lab.riders_week (dow int, hour int, share numeric NOT NULL, PRIMARY KEY (dow, hour));
INSERT INTO lab.riders_week VALUES
  (0, 0, 1.097), (0, 1, 0.796), (0, 2, 0.594), (0, 3, 0.391), (0, 4, 0.291), (0, 5, 0.282), (0, 6, 0.345), (0, 7, 0.394), (0, 8, 0.488), (0, 9, 0.657), (0, 10, 0.840), (0, 11, 0.904), (0, 12, 0.890), (0, 13, 0.847), (0, 14, 0.856), (0, 15, 0.895), (0, 16, 0.868), (0, 17, 0.889), (0, 18, 0.878), (0, 19, 0.822), (0, 20, 0.737), (0, 21, 0.657), (0, 22, 0.603), (0, 23, 0.480),
  (1, 0, 0.312), (1, 1, 0.193), (1, 2, 0.133), (1, 3, 0.133), (1, 4, 0.203), (1, 5, 0.329), (1, 6, 0.480), (1, 7, 0.649), (1, 8, 0.837), (1, 9, 0.785), (1, 10, 0.717), (1, 11, 0.689), (1, 12, 0.715), (1, 13, 0.715), (1, 14, 0.737), (1, 15, 0.782), (1, 16, 0.783), (1, 17, 0.819), (1, 18, 0.816), (1, 19, 0.743), (1, 20, 0.644), (1, 21, 0.597), (1, 22, 0.511), (1, 23, 0.386),
  (2, 0, 0.241), (2, 1, 0.143), (2, 2, 0.100), (2, 3, 0.098), (2, 4, 0.151), (2, 5, 0.288), (2, 6, 0.467), (2, 7, 0.665), (2, 8, 0.872), (2, 9, 0.846), (2, 10, 0.714), (2, 11, 0.724), (2, 12, 0.742), (2, 13, 0.758), (2, 14, 0.769), (2, 15, 0.813), (2, 16, 0.836), (2, 17, 0.900), (2, 18, 0.944), (2, 19, 0.879), (2, 20, 0.747), (2, 21, 0.701), (2, 22, 0.610), (2, 23, 0.431),
  (3, 0, 0.259), (3, 1, 0.150), (3, 2, 0.097), (3, 3, 0.098), (3, 4, 0.154), (3, 5, 0.294), (3, 6, 0.475), (3, 7, 0.668), (3, 8, 0.882), (3, 9, 0.873), (3, 10, 0.740), (3, 11, 0.731), (3, 12, 0.760), (3, 13, 0.775), (3, 14, 0.782), (3, 15, 0.826), (3, 16, 0.838), (3, 17, 0.921), (3, 18, 0.976), (3, 19, 0.930), (3, 20, 0.811), (3, 21, 0.772), (3, 22, 0.677), (3, 23, 0.499),
  (4, 0, 0.307), (4, 1, 0.177), (4, 2, 0.117), (4, 3, 0.122), (4, 4, 0.189), (4, 5, 0.316), (4, 6, 0.483), (4, 7, 0.696), (4, 8, 0.914), (4, 9, 0.881), (4, 10, 0.772), (4, 11, 0.770), (4, 12, 0.796), (4, 13, 0.802), (4, 14, 0.829), (4, 15, 0.862), (4, 16, 0.889), (4, 17, 0.994), (4, 18, 1.080), (4, 19, 1.050), (4, 20, 0.903), (4, 21, 0.887), (4, 22, 0.847), (4, 23, 0.657),
  (5, 0, 0.450), (5, 1, 0.281), (5, 2, 0.179), (5, 3, 0.158), (5, 4, 0.212), (5, 5, 0.329), (5, 6, 0.484), (5, 7, 0.657), (5, 8, 0.855), (5, 9, 0.838), (5, 10, 0.818), (5, 11, 0.822), (5, 12, 0.846), (5, 13, 0.870), (5, 14, 0.902), (5, 15, 0.957), (5, 16, 1.017), (5, 17, 1.188), (5, 18, 1.329), (5, 19, 1.362), (5, 20, 1.180), (5, 21, 1.156), (5, 22, 1.236), (5, 23, 1.139),
  (6, 0, 0.923), (6, 1, 0.700), (6, 2, 0.491), (6, 3, 0.302), (6, 4, 0.243), (6, 5, 0.257), (6, 6, 0.350), (6, 7, 0.442), (6, 8, 0.589), (6, 9, 0.712), (6, 10, 0.850), (6, 11, 0.901), (6, 12, 0.951), (6, 13, 0.978), (6, 14, 1.043), (6, 15, 1.083), (6, 16, 1.177), (6, 17, 1.290), (6, 18, 1.383), (6, 19, 1.405), (6, 20, 1.240), (6, 21, 1.207), (6, 22, 1.291), (6, 23, 1.243)
ON CONFLICT (dow, hour) DO UPDATE SET share = EXCLUDED.share;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('lab_real_week', 'LAB: 1 = riders by the hour and the day of the week (p4_week.sql).', 1, 0, 1, 'lab.riders_share') ON CONFLICT (param_key) DO NOTHING;
CREATE OR REPLACE FUNCTION lab.riders_share(p_at timestamptz, p_peak numeric DEFAULT 0.90) RETURNS numeric LANGUAGE sql STABLE AS $f$
  SELECT GREATEST(0.005, LEAST(COALESCE(p_peak, 0.90), COALESCE(p_peak, 0.90) * w.share)) FROM lab.riders_week w, (SELECT p_at AT TIME ZONE 'America/Chicago' AS t) q
   WHERE w.dow = EXTRACT(DOW FROM q.t)::int AND w.hour = EXTRACT(HOUR FROM q.t)::int
$f$;
SELECT lab.swap(lab.fn('lab', 'riders_ask'), 'ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE ''America/Chicago'')::int,', 'lab.riders_share(p_clock,');
SELECT lab.swap(lab.fn('public', 'ottoq_deploy_target_now'), 'public.ottoq_deploy_target_fraction(EXTRACT(HOUR FROM p_clock AT TIME ZONE ''America/Chicago'')::int,', 'lab.riders_share(p_clock,');
SELECT lab.swap(lab.fn('public', 'ottoq_decide_tick'), 'ottoq_deploy_target_fraction(EXTRACT(HOUR FROM (v_clock AT TIME ZONE ''America/Chicago''))::int,', 'lab.riders_share(v_clock,');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_auto_dispatch_tick'), 'ottoq_deploy_target_fraction(
      v_hour,', 'lab.riders_share(p_sim_clock_now,');

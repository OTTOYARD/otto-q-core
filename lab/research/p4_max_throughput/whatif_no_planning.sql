-- What if nobody planned the chargers? LAB ONLY; run last (run_p4.sh --rule strict --what-if no_planning). Never applied to production.
--
-- The control for the planner. Every car comes home the moment its battery reaches its own line (from rules 12 on the return percentage, 15%; until rules
-- 11 it was 8.5% plus what its drive home uses, so about 10%), and nobody looks at whether a post will be open when it gets there. No early calls, no daily check-in, no calls at night. It is what
-- each car would do by itself. All else is the same as in every other day: the cars, the riders, the posts, the robots, the washes, the upkeep and
-- the two service bays.
--
-- run_p4.sh sets lab_early_min, "how long before its post opens a called car may reach the gate", to 100,000 minutes: every opening is near enough.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
UPDATE public.ottoq_policy_param_catalog SET max_value = 100000 WHERE param_key = 'lab_early_min';

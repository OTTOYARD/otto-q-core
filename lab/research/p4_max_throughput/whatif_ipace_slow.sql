-- What if a Jaguar I-PACE takes about two hours from 80 to 100%, and not 52 minutes? LAB ONLY; run last. Never applied to production.
-- Nobody has published a measured curve above 80%. The engine's is a fit; the one source that gives a time to 100% is a model of the car
-- (EVKX: 10 to 100% in 169.5 minutes, so about 120 for the last leg). docs/research/answers/R-20-fast-charge-curves-for-the-twins-robotaxis.md
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
SELECT lab.swap(lab.fn('public', 'ottoq_sim_compute_charge_rate'), '0.332, 0.309, 0.278, 0.219, 0.103]', '0.332, 0.124, 0.111, 0.088, 0.041]');
-- and the planner knows it
SELECT lab.fill_car();

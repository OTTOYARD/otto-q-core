-- P4, a wash when the car is due one. LAB ONLY; run after p4_traps.sql. Never applied to production.
--
-- What was missing: the night wash rule asks only whether tonight is the car's night in three. It never asks when the car
-- was last washed. 34 to 71% of the washes of the lab days of 2026-12-29 were on cars not near due, cars were called home
-- for them within the hour of leaving, and the wash line stood two hours deep (README.md, "what was missing").
--
-- What this does: a car is washed on the visit it is making anyway, at any hour, once 0.83 of its own wash interval has
-- passed (48 to 96 hours, drawn for each car at the start of a run, 72 on average: a wash every three days), as long as
-- fewer than nine cars wait for the three bays. From its full interval on it is must-do however long the line (the needs
-- card, unchanged), so no car leaves with a due wash undone (rule 9). Nobody is called home for a wash (p4_appointments.sql).
-- The founder's "every third night" becomes "every third day": his to confirm.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION lab.wash_line(p_run uuid) RETURNS int LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT count(DISTINCT n.vehicle_id)::int FROM ottoq_visit_needs n JOIN vehicles v ON v.id = n.vehicle_id CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
   WHERE n.sim_run_id = p_run AND n.status IN ('open', 'in_progress') AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot')
     AND a->>'svc' = 'exterior_wash' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')
$f$;
SELECT lab.swap(lab.fn('ottoq', 'ottoq_derive_visit_needs'),
  '  IF (v_is_night
       AND COALESCE((SELECT (config->>''wash_group'')::int FROM public.vehicles WHERE id = p_vehicle_id),
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3)) = (v_sim_day % 3))',
  '  IF (COALESCE(v_wash_ratio, 1) >= 0.83 AND lab.wash_line(p_sim_run_id) < 9)');

-- P4, three small faults the audit's checkers found in how cars are ordered, sent out and cleaned. LAB ONLY; run after
-- p4_traps.sql. Never applied to production.
--   1. The charging line. The twin marked 3 in 10 day arrivals "immediate dispatch" by a random draw, and those cars went to the
--      front of the line for a post: on the 500-car Saturday they waited 1.2 minutes on average and the others 6.9. A random
--      draw can put one owner's car behind another's (CLAUDE.md rule 14). No car is marked now; the line keeps the engine's own
--      order, longest wait first for the minutes its charge takes.
--   2. Cars sent out to riders. A car driving home was still counted as serving riders until it reached the gate, so its
--      replacement left up to half an hour late. Only cars that are out count now.
--   3. Sensors. A car came home for dirty sensors at 0.35 on the twin's soil scale, and the arrival check cleaned them only from
--      0.35 up, so a car at 0.30 left as it was and came back for it hours later. A car that is here for something else now has
--      them cleaned from 0.20 (5 minutes, while it charges). The trip home for them keeps its own line.
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects)
VALUES ('lab_clean_here_from', 'LAB: soil at or above which a car already at the depot has its sensors cleaned; the trip home for it keeps sensor_soil_threshold.', 0.20, 0, 1, 'public.ottoq_arch_found_needs')
ON CONFLICT (param_key) DO NOTHING;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_observe_asset'), 'COALESCE((v_plan->>''immediate_dispatch_p_day'')::numeric, 0.30)', '0.0');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_auto_dispatch_tick'), 'WHERE sim_run_id = p_sim_run_id AND status IN (''active'', ''returning'');', 'WHERE sim_run_id = p_sim_run_id AND status = ''active'';');
SELECT lab.swap(lab.fn('public', 'ottoq_arch_found_needs'),
  'AND r.soil >= public.ottoq_policy_get(p_sim_run_id, ''sensor_soil_threshold'', 0.35)',
  'AND r.soil >= LEAST(public.ottoq_policy_get(p_sim_run_id, ''sensor_soil_threshold'', 0.35), public.ottoq_policy_get(p_sim_run_id, ''lab_clean_here_from'', 0.20))');

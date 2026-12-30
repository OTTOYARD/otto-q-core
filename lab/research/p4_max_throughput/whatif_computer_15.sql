-- What if the self-driving computer and its sensors draw 1.5 kW and not 1.0? LAB ONLY; run last (after p4_road.sql).
-- 1.0 is an analyst's estimate for Waymo's cars; the same page has 1.5 to 3 kW as typical for the industry (p4_road.sql has the link).
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_compute_discharge_rate'), 'v_accessory_kw     NUMERIC := 1.0;', 'v_accessory_kw     NUMERIC := 1.5;');

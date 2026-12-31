-- P4, a battery that is cooled while it fast-charges. LAB ONLY; run after p4_appointments.sql. Never applied to production.
--
-- What was wrong: the twin's battery has no cooling (finding G186, FINDINGS.md). It sits 5 to 13 degrees above the air, warms by
-- 15 more in its first half hour on the post, and takes 2% less power for every degree above 35. So a charge took 14% longer than
-- its own curve on the mild lab day (20 C) and 27% longer at 24 C (measured on four finished lab days). By the same rule it takes
-- 1.21 times as long in 23 C air and 2.07 times as long in 40 C air.
--
-- What cars do (all read 2026-12-30; the ratios are read off the charts, good to about 0.03):
--   At 40 C against 23 C, a charge from 10 to 100% at up to 350 kW, eight cars of 2022 or later. Mean 1.04 times as long.
--     Argonne National Laboratory, EV Profile Capture 2024 (ANL/TAPS-25/2), figures 28 and 29, https://www.osti.gov/servlets/purl/2572891:
--       six cars, tested straight after 40 to 60 minutes of driving: 1.22, 0.98, 1.07, 1.04, 1.04, 0.97. "High temperature charging was
--       observed to have a negligible effect on the shape of the charging profiles for the evaluated vehicles."
--     NREL, EVs@Scale NextGen Profiles: Station Impact Analysis 2025, https://www.osti.gov/servlets/purl/3013242, two cars left at that heat
--       for at least 4 hours: Hyundai Ioniq 5 0.97 (figure 9), Ford F-150 Lightning 1.00 (table 3; 1.08 from 10 to 80%).
--   At 30 C: four cars' curves measured "under ideal charging conditions of ambient temperature of 30 C" (Nature Communications, 2025-12-05,
--     https://doi.org/10.1038/s41467-025-65970-y).
--   At 50 C against 25 C: 1.97, 1.07, 0.95 and 1.43 times as long, and one car refused (U.S. DOE, DE-EE0005501, figure 10, cars of 2013 to 2015
--     on a 50 kW charger, https://www.osti.gov/servlets/purl/1481912). The two cars there that cool the battery with liquid did worst: 1.97, and
--     the refusal. No car in the lab's days meets this heat.
--   One report says otherwise and could not be read at its source: a British test of one car, about 1.4 times as long at 40 C (HORIBA MIRA,
--     from a search summary only).
-- So the battery is held at 35 degrees up to 30 C of air (full speed). It is 0.25 degrees warmer for each degree of air from 30 to 40
-- (1.05 times as long at 40 C), and 1.05 warmer for each degree above 40 (1.35 times as long at 50 C, the mean of the four).
-- The lab's days: at most 27 C on the mild day, 33 to 35 C on the July day (1 to 3% longer in its hottest hours).
--
-- Below 35 degrees nothing changes: a cold battery charges as slowly as the engine has it. That is close to what cars do. At -7 C the engine's
-- rule gives 1.24 times as long; seven of the cars above took 1.42, 1.10, 1.47, 1.27, 0.84, 1.41 and 1.03 times as long, mean 1.22. The cars
-- of 2013 to 2015 took longer: 1.12 to 1.81 at 0 C. About one January charge in ten is on a car that had stood still for an hour or more
-- (59 of 572, run f7ad9e49); the two cars tested after hours of standing in the cold are the 1.41 and the 1.03.
-- run_p4.sh --heat engine leaves this file out, to show what the engine's present rule costs.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
CREATE OR REPLACE FUNCTION lab.pack_most(p_air numeric) RETURNS numeric LANGUAGE sql IMMUTABLE AS $f$
  SELECT 35 + 0.25 * GREATEST(0, p_air - 30) + 0.80 * GREATEST(0, p_air - 40)
$f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_charge_sessions'),
  '    v_rate_kw := ottoq_sim_compute_charge_rate(',
  '    v_battery_temp := LEAST(v_battery_temp, lab.pack_most(v_ambient_temp));
    v_rate_kw := ottoq_sim_compute_charge_rate(');
-- and the plan reads the same battery
SELECT lab.fill_slow_by_air(true);

-- P4, a battery that is cooled while it fast-charges. LAB ONLY; run after p4_appointments.sql. Never applied to production.
--
-- What was wrong: the twin's battery has no cooling (finding G186, FINDINGS.md). It sits 5 to 13 degrees above the air, warms by
-- 15 more in its first half hour on the post, and takes 2% less power for every degree above 35. So a charge took 14% longer than
-- its own curve on the mild lab day (20 C) and 27% longer at 24 C (measured on four finished lab days), and it would take 55%
-- longer on a July afternoon at 33 C. Cars that fast-charge cool the battery while they do, and the measurements found do not
-- show that loss (all read 2026-12-30):
--   - Nature Communications, 2025-12-05, doi 10.1038/s41467-025-65970-y: four cars' curves measured "under ideal charging
--     conditions of ambient temperature of 30 C"
--   - Energies 2018, 11(8), 1937, a climate chamber: +25 and +40 C "do not influence the normal charging operations"
--   - U.S. Department of Energy, DE-EE0005501, figure 10: a full charge at 50 C took 1.97, 1.07, 0.95 and 1.43 times as long as at
--     25 C (four cars left for hours at that heat; a fifth refused to charge)
-- So the battery is held at 35 degrees while the air is at or under 40 C (full speed), and is 1.3 degrees warmer for each degree of
-- air above that: 1.35 times as long at 50 C, the average of those four. Below 35 nothing changes: a cold battery charges as slowly
-- as before. run_p4.sh --heat engine leaves this file out, to show what the engine's present rule costs.
CREATE OR REPLACE FUNCTION lab.pack_most(p_air numeric) RETURNS numeric LANGUAGE sql IMMUTABLE AS $f$ SELECT 35 + 1.3 * GREATEST(0, p_air - 40) $f$;
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_charge_sessions'),
  '    v_rate_kw := ottoq_sim_compute_charge_rate(',
  '    v_battery_temp := LEAST(v_battery_temp, lab.pack_most(v_ambient_temp));
    v_rate_kw := ottoq_sim_compute_charge_rate(');
-- and the plan reads the same battery
SELECT lab.fill_slow_by_air(true);

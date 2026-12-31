-- P4, cars called home by appointment. LAB ONLY; run after p4_traps.sql, ridehail_v1.sql, any charge-target file and
-- p4_road.sql. Never applied to production.
--
-- What was missing: OTTO-Q called a car home at a battery line, or on a night wave, without asking when a post would be
-- open. Low cars bunched at the gate at some hours and posts stood free at others.
--
-- What this does, once a tick, for the whole fleet:
--   1. When does each working post open to a new car? A free post now; a post in use when its charge ends (the car's own
--      acceptance curve) and the car is off it.
--   2. The cars already waiting, then the cars driving in, take those openings in the order they reach the gate.
--   3. Every other car that needs the depot is given the next opening, and is called when its drive home from where it is
--      (its rider dropped off first) ends at that opening. Until then it stays out and earns:
--        battery        from rules 12 on at the return percentage, lab_return_by_pct (15%): the car is called home at once, whatever the posts
--                       are doing (Chase, 2026-12-31: "Recalling between 15 to 20%"), also between two plans, in a run's first five minutes
--                       and with no post that works. With that dial at 0, the rules until 11: at or under
--                       lab_call_at_pct (8.5%) plus what its own drive home uses, so about 10% for a car a normal drive away and more
--                       for one far out, for the next opening; the car that has been at its line longest first. Under both, a car that
--                       would reach the gate at the 5% floor (more in the cold: lab.gate_keep) is called whatever the posts are doing.
--                       The minutes a car stands parked at its line with no rider are a wait for a post: lab.at_line keeps them, the
--                       line at the gate goes on from them (p4_fair.sql) and score_day.py counts them
--        ahead_of_rush  only with lab_look_ahead_h > 0: a car whose battery would run down in a rush for the posts, called while a post
--                       would otherwise stand open. With no rush ahead of it no car is called early. See lab.look_ahead below. Never
--                       above lab_ahead_max_pct (20%)
--        sensor_clean_ahead  the same for the sensors (rules 10): a car whose sensors will be due before its battery, called a little before that, from
--                       lab_sensor_early (0.25) of dirt up, while a post would otherwise stand open and only when a rush would catch it. Its main
--                       reason is the clean; it charges on the same visit. A car whose battery would be due first is never called this way
--        daily_check_in out lab_checkin_h (24) hours or more: the daily cabin clean and check, the charge done with it. The
--                       car longest out first. 0 turns it off
--        surplus        10 PM to 6 AM, cars no rider needs, emptiest first, while the depot has room. lab_night_calls 0
--                       turns it off
--      Within a line no owner goes before another (rule 14): the order reads battery and hours only.
--      18 trips in 100 meet traffic on the way home and arrive 5 to 90 minutes late (p4_late.sql), and the post meant for that car would stand open. So a
--      car is called to arrive lab_early_min (15) minutes before its post opens: another car is then there to take it. And the look-ahead starts a rush
--      lab_ahead_slack_min (60) minutes before its latest minute. In the fast model of rules 6, 24 days a size, days that pass at 5 and 30 minutes, then at 15 and 60:
--      July 600 cars 1 in 16, then 24 in 24; January 450 1 in 24, then 24 in 24; Saturday 550 (at 15 and 30) 22, then 24. The average wait goes from 3 to 5 minutes.
--      Until rules 8 that hour counted for every car, with a rush ahead or not, so nearly every car came home at about 17% battery and none waited for its
--      10%. From rules 9 it counts only for a car that the plan had to move forward (lab_ahead_rush_only 1). Fast model, 144 mild weeks: 450 cars by the old
--      way (25% battery at most), 450 cars by this one, 300 cars if no car is ever called early, 375 cars if none is for its sensors. At 450 cars 123 calls a
--      day are for a low battery, at 11% on average, and 167 for a rush ahead, at 17%.
--      Rules 12, the window of 15 to 20%: the look-ahead has five points of battery to move a charge in, about an hour of driving, and not ten. So it may
--      use all of them (lab_ahead_slack_min 240) and plans on every post (lab_ahead_spare_posts 0). Fast model, 400 cars, 144 mild weeks: 137 Saturdays hold
--      with these two and 126 with 60 minutes and 3 posts. On all 672 mild weeks 375 cars hold, and 425 where a car at 15% works on until its post is about
--      to open (lab_return_by_waits 1).
--      The Wednesday and the two weekends of rules 12 were played before the last IF of this file was written: a car that crossed 15% between two plans was
--      called with the next plan, a minute later, and at 14.9% on average.
-- Calls for a fault, a rider's report, lost contact, a due service or sensors that are due stay the engine's own. The engine's
-- battery line and wash wave no longer call anybody; nor does its night wave in a run with the dial overnight_recall_enabled = 0.
-- Its critical-battery call stays as a net under this one, and so does its fixed timer, at 48 hours (timer_backstop_min = 2880).
-- At 30 hours the timer called one car in seven on a 650-car day, in bunches and with no post open.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES
  ('lab_call_at_pct', 'LAB: battery at or under which a car may be called home to charge, plus what its own drive home uses.', 8.5, 0, 100, 'lab.appointments'),
  ('lab_return_by_pct', 'LAB: the return percentage. Above 0, a car is called home for a charge at this battery at the latest, at once and whatever the chargers do. 0 = at lab_call_at_pct, for the next opening.', 0, 0, 100, 'lab.appointments, lab.look_ahead'),
  ('lab_return_by_waits', 'LAB: 1 = at the return percentage a car is called for the next opening, and works on until then.', 0, 0, 1, 'lab.appointments'),
  ('lab_floor_pct', 'LAB: battery a car keeps when it reaches the gate.', 5, 0, 50, 'lab.appointments'),
  ('lab_delay_reserve_min', 'LAB: ... or more: what it would use to stand this long in traffic in this hour''s weather, and 1%; 0 = always the floor.', 90, 0, 240, 'lab.gate_keep'),
  ('lab_checkin_h', 'LAB: hours out after which a car is called for its daily clean and check; 0 = never.', 24, 0, 1000, 'lab.appointments'),
  ('lab_night_calls', 'LAB: 1 = from 10 PM to 6 AM cars no rider needs come home for an open post.', 1, 0, 1, 'lab.appointments'),
  ('lab_early_min', 'LAB: how long before its post opens a called car may reach the gate.', 15, 0, 60, 'lab.appointments'),
  ('lab_change_before_min', 'LAB: post held before the charge starts (car in, arm connects), for the plan.', 2.5, 0, 30, 'lab.appointments'),
  ('lab_change_after_min', 'LAB: post held after the charge ends (arm off, car out), for the plan.', 5, 0, 30, 'lab.appointments'),
  ('lab_plan_burn_kw', 'LAB: what a working car draws at most, to size its last drive home (4.8 kW on average on the mild lab day, 7 in January).', 6.5, 1, 30, 'lab.appointments'),
  ('lab_look_ahead_h', 'LAB: hours of charging planned ahead, so that a rush for posts is started early; 0 = off, 24 = a day.', 0, 0, 40, 'lab.look_ahead'),
  ('lab_ahead_spare_posts', 'LAB: posts the look-ahead leaves out of its plan, for the cars nobody could foresee.', 3, 0, 29, 'lab.look_ahead'),
  ('lab_ahead_slack_min', 'LAB: how long before its latest minute a car may come.', 60, 0, 240, 'lab.look_ahead'),
  ('lab_ahead_max_pct', 'LAB: the look-ahead calls no car above this battery.', 20, 0, 100, 'lab.look_ahead'),
  ('lab_ahead_rush_only', 'LAB: 1 = the look-ahead calls only a car that a rush would otherwise catch (the plan had to move its charge forward); 0 = any car, up to lab_ahead_slack_min before its own latest minute.', 1, 0, 1, 'lab.look_ahead'),
  ('lab_sensor_early', 'LAB: dirt from which a car whose sensors will be due before its battery may be called a little early for the clean, when a rush would catch it; 0 = never.', 0, 0, 1, 'lab.appointments'),
  ('lab_yard_places', 'LAB: cars the depot holds with no car in a bay: 101 parking stalls and 30 posts. The 12 inspection spaces are for arriving cars.', 131, 31, 5000, 'lab.appointments, lab.yard_excess')
ON CONFLICT (param_key) DO NOTHING;

-- minutes on a 350 kW post from empty to 0, 1, ... 100%, by the engine's own charging function, for each car (a what-if that changes the
-- cars or their charging fills it again)
CREATE TABLE IF NOT EXISTS lab.car (vehicle_id uuid PRIMARY KEY, kwh float8 NOT NULL, post_min float8[] NOT NULL);
CREATE OR REPLACE FUNCTION lab.fill_car() RETURNS void LANGUAGE sql AS $f$
DELETE FROM lab.car;
INSERT INTO lab.car
SELECT v.id, v.battery_capacity_kwh, array_prepend(0::float8, array_agg(q.m::float8 ORDER BY q.k))
  FROM public.vehicles v
  CROSS JOIN LATERAL (
    SELECT k, sum(v.battery_capacity_kwh / 100.0 * 60.0 / GREATEST(0.5, public.ottoq_sim_compute_charge_rate(
                p_soc_pct := k - 0.5, p_battery_temp_c := 25, p_ambient_temp_c := 25, p_charger_max_kw := 350,
                p_vehicle_max_kw := v.inlet_max_kw, p_battery_capacity_kwh := v.battery_capacity_kwh,
                p_battery_soh_pct := COALESCE((v.config->>'battery_soh_pct')::numeric, 95), p_noise_seed := 0, p_noise_salt := 'plan')))
              OVER (ORDER BY k) AS m
      FROM generate_series(1, 100) k) q
 WHERE v.home_depot_id = '11111111-1111-1111-1111-111111111111' AND v.category = 'autonomous'
 GROUP BY v.id;
$f$;
SELECT lab.fill_car();
CREATE OR REPLACE FUNCTION lab.at_pct(m float8[], x float8) RETURNS float8 LANGUAGE sql IMMUTABLE AS $f$
  SELECT m[k + 1] + (LEAST(100, GREATEST(0, x)) - k) * (m[LEAST(k + 2, 101)] - m[k + 1]) FROM (SELECT floor(LEAST(100, GREATEST(0, x)))::int AS k) q
$f$;
CREATE OR REPLACE FUNCTION lab.charge_min(m float8[], a float8, b float8) RETURNS float8 LANGUAGE sql IMMUTABLE AS $f$
  SELECT GREATEST(0, lab.at_pct(m, b) - lab.at_pct(m, a))
$f$;

-- how much longer a charge takes than on a battery at 25 degrees, by the air when it starts: the engine puts a battery 5 to 13
-- degrees above the air, warms it by up to 15 more in the first half hour on the post, and slows its charge under 15 and over 35
-- degrees. Averaged over an hour on the post, from the engine's own charging function. Measured on four finished lab days (1,900
-- charges): 0.98 at 5 C, 1.04 at 15 C, 1.13 to 1.16 at 20 C, 1.26 to 1.28 at 24 C; this gives 1.01, 1.05, 1.13 and 1.23.
-- With p_cooled the battery stays under lab.pack_most (p4_cooled_pack.sql).
CREATE TABLE IF NOT EXISTS lab.slow_by_air (air int PRIMARY KEY, slow float8 NOT NULL);
CREATE OR REPLACE FUNCTION lab.fill_slow_by_air(p_cooled boolean) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_kw numeric := public.ottoq_sim_compute_charge_rate(50, 25, 25, 350, 200, 93, 95, 0, 'plan'); a int; v_most numeric;
BEGIN
  DELETE FROM lab.slow_by_air;
  FOR a IN -35..50 LOOP
    v_most := 1000; IF p_cooled THEN v_most := lab.pack_most(a); END IF;
    INSERT INTO lab.slow_by_air
    SELECT a, avg(v_kw / GREATEST(0.1, public.ottoq_sim_compute_charge_rate(50, LEAST(v_most, a + 5 + u * 0.5 + LEAST(15, m * 0.5)), a, 350, 200, 93, 95, 0, 'plan')))
      FROM generate_series(0, 16) u, generate_series(0, 55, 5) m;
  END LOOP;
END $f$;
SELECT lab.fill_slow_by_air(false);
CREATE OR REPLACE FUNCTION lab.charge_slow(p_air numeric) RETURNS float8 LANGUAGE sql STABLE AS $f$
  SELECT COALESCE((SELECT slow FROM lab.slow_by_air WHERE air = LEAST(50, GREATEST(-35, round(p_air)))::int), 1)
$f$;

-- What a car keeps when it reaches the gate. In mild air 5% is enough for the longest delay a drive home meets (90 minutes, p4_late.sql): cabin and
-- computer draw 1.5 kW, 3% of a 75 kWh battery. At 0 C they draw 4 kW, and the same delay takes 8%: a car that left with 5% to spare would stop on
-- the road. So the reserve follows the weather and the size of the battery, and the calling line moves up with it. In the fast model, January, 425
-- cars: a car at 1% or less on 13 days of 24 without this, on 3 with it, and no fewer cars looked after.
CREATE OR REPLACE FUNCTION lab.gate_keep(p_run uuid, p_clock timestamptz, OUT floor float8, OUT kwh float8) LANGUAGE sql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
  SELECT ottoq_policy_get(p_run, 'lab_floor_pct', 5)::float8,
         ottoq_policy_get(p_run, 'lab_delay_reserve_min', 90)::float8 / 60.0 * 1.10 * ottoq_sim_compute_discharge_rate(0, ottoq_sim_site_ambient_c(p_run, p_clock), 90, 0, NULL, 0, 'plan')::float8
$f$;

-- What the hours ahead hold, in steps of ten minutes: the energy a car out will have used by the end of each step, on average
-- (riders by hour, the cars that must be out because the depot holds only so many, the engine's energy formula), and how slow
-- a charge will be. The air is today's with the month's usual swing by hour. dirt: what the same driving puts on the sensors of a car that gathers it at the
-- average rate, by the end of each step (the engine's own rule: soil_rate_per_km for each km; what dries off again is taken in lab.dirt_step). On a dry day: the
-- engine counts no rain (it looks for the day's rain under a name the rain is not filed under).
CREATE OR REPLACE FUNCTION lab.hours_ahead(p_run uuid, p_clock timestamptz, p_steps int, OUT used float8[], OUT slow float8[], OUT dirt float8[]) LANGUAGE plpgsql STABLE
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE
  v_air float8 := COALESCE(ottoq_sim_site_ambient_c(p_run, p_clock), 20); v_now int := EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int;
  v_half float8 := COALESCE((ottoq_feed_plan('ambient_temp_c')->'monthly'->to_char(p_clock AT TIME ZONE 'America/Chicago', 'MM')->>'diurnal_half_c')::float8, 5);
  v_places float8 := ottoq_policy_get(p_run, 'lab_yard_places', 131); v_kmh float8 := ottoq_policy_get(p_run, 'lab_work_kmh', 16.8); v_parked float8 := ottoq_policy_get(p_run, 'lab_standby_kw', 0.5);
  v_fleet float8; v_at timestamptz; v_h int; v_last int := -1; v_kw float8; v_t float8; v_slow float8; v_ask float8; v_work float8; v_sum float8 := 0;
  v_soil float8 := ottoq_policy_get(p_run, 'soil_rate_per_km', 0.0016) * v_kmh / 6; v_dirt float8 := 0;
BEGIN
  SELECT count(*) INTO v_fleet FROM vehicles v JOIN ottoq_sim_runs r ON r.depot_id = v.home_depot_id WHERE r.sim_run_id = p_run AND v.category = 'autonomous';
  used := '{}'; slow := '{}'; dirt := '{}';
  FOR k IN 0..p_steps - 1 LOOP
    v_at := p_clock + k * interval '10 minutes'; v_h := EXTRACT(HOUR FROM v_at AT TIME ZONE 'America/Chicago')::int;
    IF v_h <> v_last THEN
      v_last := v_h; v_t := v_air + v_half * (cos(radians(15.0 * (v_h - 14))) - cos(radians(15.0 * (v_now - 14))));
      v_slow := lab.charge_slow(v_t::numeric); v_ask := lab.riders_ask(p_run, v_at);
      v_work := LEAST(1, v_ask / GREATEST(1, v_ask, v_fleet - v_places));
      v_kw := v_work * 1.02 * ottoq_sim_compute_discharge_rate((v_kmh / 0.625)::numeric, v_t::numeric, 90, 0.625, NULL, 0, 'plan') + (1 - v_work) * v_parked;
    END IF;
    v_sum := v_sum + v_kw / 6; used := used || v_sum; slow := slow || v_slow; v_dirt := v_dirt + v_work * v_soil; dirt := dirt || v_dirt;
  END LOOP;
END $f$;
-- the first of those steps at whose end a car's sensors are due, 0 if they are due now, NULL if not within the hours looked at. p_rate: how fast this car gathers
-- dirt (its own config, 1 on average); p_dries: what dries off in ten minutes; the dirt never falls below nothing
CREATE OR REPLACE FUNCTION lab.dirt_step(p_soil float8, p_rate float8, p_dirt float8[], p_dries float8, p_due float8) RETURNS int LANGUAGE plpgsql IMMUTABLE AS $f$
DECLARE s float8 := p_soil; n int := array_length(p_dirt, 1);
BEGIN
  IF s >= p_due THEN RETURN 0; END IF;
  IF s + p_rate * p_dirt[n] < p_due THEN RETURN NULL; END IF;                       -- not even if nothing dried
  s := GREATEST(0, s + p_rate * p_dirt[1] - p_dries);
  IF s >= p_due THEN RETURN 1; END IF;
  FOR k IN 2..n LOOP
    s := GREATEST(0, s + p_rate * (p_dirt[k] - p_dirt[k - 1]) - p_dries);
    IF s >= p_due THEN RETURN k; END IF;
  END LOOP;
  RETURN NULL;
END $f$;

-- The look-ahead. Every car out has a latest minute at which its charge can start: its battery, less what the hours ahead will
-- take, reaches the calling line, or its sensors are due (rules 10; then its battery is fuller and its charge shorter), whichever comes first. The posts are given to those charges from the last one backwards, each as late as it can be
-- and still leave room for the ones after it. With no rush ahead every car keeps its own latest minute and nobody comes early;
-- with one, the charges that will not fit in it slide forward into the quiet hours before, emptiest car first. minutes from now. sensors_first: the car's
-- sensors will be due before its battery.
CREATE OR REPLACE FUNCTION lab.look_ahead(p_run uuid, p_clock timestamptz, p_posts int) RETURNS TABLE (car uuid, late float8, sensors_first boolean) LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
#variable_conflict use_column
DECLARE
  v_steps int := (ottoq_policy_get(p_run, 'lab_look_ahead_h', 0) * 6)::int; v_np int := GREATEST(1, p_posts - ottoq_policy_get(p_run, 'lab_ahead_spare_posts', 3)::int);
  v_call_at float8 := ottoq_policy_get(p_run, 'lab_call_at_pct', 8.5); v_hold float8 := ottoq_policy_get(p_run, 'lab_change_before_min', 2.5) + ottoq_policy_get(p_run, 'lab_change_after_min', 5);
  v_burn_kw float8 := ottoq_policy_get(p_run, 'lab_plan_burn_kw', 6.5); v_drive float8 := 14;       -- the average drive home, a rider dropped off first
  v_used float8[]; v_slow float8[]; v_dirt float8[]; v_from float8[]; b int; r record; v_at float8; v_need float8; v_soc float8; v_keep record;
  v_all boolean := ottoq_policy_get(p_run, 'lab_ahead_rush_only', 1) < 1; v_by float8 := ottoq_policy_get(p_run, 'lab_return_by_pct', 0);
  v_due float8 := CASE WHEN ottoq_policy_get(p_run, 'lab_sensor_call', 1) >= 1 THEN ottoq_policy_get(p_run, 'sensor_soil_threshold', 0.35) ELSE 1e9 END;
  v_dries float8 := ottoq_policy_get(p_run, 'soil_decay_per_tick', 0.010) / 3.0;        -- the engine's number is for 30 minutes on the road
BEGIN
  IF v_steps < 1 THEN RETURN; END IF;
  SELECT * INTO v_keep FROM lab.gate_keep(p_run, p_clock);
  SELECT h.used, h.slow, h.dirt INTO v_used, v_slow, v_dirt FROM lab.hours_ahead(p_run, p_clock, v_steps) h;
  v_from := array_fill(1e9::float8, ARRAY[v_np]);
  FOR r IN
    SELECT q.car, q.kwh, q.post_min, q.soc, q.target, q.first AS dirt_first, 10.0 * CASE WHEN q.first THEN q.dirty ELSE q.flat END + v_drive AS by_min,
           CASE WHEN q.first THEN GREATEST(q.line, q.soc - (CASE WHEN q.dirty > 0 THEN v_used[q.dirty] ELSE 0 END + v_burn_kw * v_drive / 60.0) / q.kwh * 100.0) ELSE q.line END AS low      -- its battery when that charge starts
      FROM (SELECT z.*, z.dirty IS NOT NULL AND (z.flat IS NULL OR z.dirty < z.flat) AS first
              FROM (SELECT o.*, lab.dirt_step(o.soil, o.rate, v_dirt, v_dries, v_due) AS dirty, CASE WHEN o.spare < v_used[v_steps] THEN width_bucket(o.spare, v_used) + 1 END AS flat
                      FROM (SELECT p.*, (p.soc - p.line) / 100.0 * p.kwh - v_burn_kw * v_drive / 60.0 AS spare
                              FROM (SELECT d.vehicle_id AS car, c.kwh, c.post_min, GREATEST(v_call_at + GREATEST(0, 1 + v_keep.kwh / c.kwh * 100.0 - v_keep.floor), v_by - v_burn_kw * v_drive / 60.0 / c.kwh * 100.0) AS line, ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target,
                                           GREATEST(0, d.soc_at_dispatch_pct - COALESCE(d.energy_consumed_kwh, 0) / v.battery_capacity_kwh * 100.0)::float8 AS soc,
                                           COALESCE(w.soil_index, 0)::float8 AS soil, COALESCE(NULLIF(v.config->>'soil_rate', '')::float8, 1) AS rate
                                      FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id JOIN lab.car c ON c.vehicle_id = v.id
                                      LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_run
                                     WHERE d.sim_run_id = p_run AND d.status = 'active') p) o) z) q
     WHERE q.first OR q.flat IS NOT NULL
     ORDER BY by_min DESC, q.car
  LOOP
    b := 1; FOR i IN 2..v_np LOOP IF v_from[i] > v_from[b] THEN b := i; END IF; END LOOP;
    v_need := v_hold + lab.charge_min(r.post_min, r.low, r.target) * v_slow[LEAST(v_steps, GREATEST(1, (r.by_min / 10)::int))];
    v_at := LEAST(v_from[b] - v_need, r.by_min);
    IF v_at < r.by_min THEN                                                            -- earlier than it must: fuller, so quicker
      v_soc := LEAST(r.soc, r.low + (v_used[LEAST(v_steps, GREATEST(1, (r.by_min / 10)::int))] - v_used[LEAST(v_steps, GREATEST(1, (v_at / 10)::int))]) / r.kwh * 100.0);
      v_need := v_hold + lab.charge_min(r.post_min, v_soc, r.target) * v_slow[LEAST(v_steps, GREATEST(1, (v_at / 10)::int))];
      v_at := LEAST(v_from[b] - v_need, r.by_min);
    END IF;
    v_from[b] := v_at;
    IF v_all OR v_at < r.by_min THEN car := r.car; late := v_at; sensors_first := r.dirt_first; RETURN NEXT; END IF;      -- a car that keeps its own latest minute has no rush ahead of it
  END LOOP;
END $f$;

CREATE TABLE IF NOT EXISTS lab.plan_log (at timestamptz, posts int, open_now int, waiting int, homebound int, called jsonb, inside int, asked int, out int);

CREATE OR REPLACE FUNCTION lab.appointments(p_run uuid, p_clock timestamptz, p_tick numeric) RETURNS jsonb LANGUAGE plpgsql
SET search_path TO 'twin', 'ottoq', 'public', 'extensions' AS $f$
DECLARE
  v_depot uuid; v_open float8[] := '{}'; v_calls jsonb := '{}'; v_n int; b int; i int; r record;
  v_tick float8 := GREATEST(p_tick, 0.1); v_begin float8; v_arrive float8; v_soc float8; v_must boolean; v_due boolean;
  v_early float8 := ottoq_policy_get(p_run, 'lab_early_min', 15); v_before float8 := ottoq_policy_get(p_run, 'lab_change_before_min', 2.5);
  v_after float8 := ottoq_policy_get(p_run, 'lab_change_after_min', 5); v_keep record;
  v_call_at float8 := ottoq_policy_get(p_run, 'lab_call_at_pct', 8.5); v_checkin float8 := ottoq_policy_get(p_run, 'lab_checkin_h', 24);
  v_burn_kw float8 := ottoq_policy_get(p_run, 'lab_plan_burn_kw', 6.5);
  v_hour int := EXTRACT(HOUR FROM p_clock AT TIME ZONE 'America/Chicago')::int; v_night boolean;
  v_inside int; v_homebound int := 0; v_out int; v_asked int; v_waiting int := 0; v_room int; v_extra int := 0; v_share numeric; v_free int := 0;
  v_count jsonb := '{}'; v_trigger text; v_slow float8 := lab.charge_slow(ottoq_sim_site_ambient_c(p_run, p_clock));
  v_slack float8 := ottoq_policy_get(p_run, 'lab_ahead_slack_min', 60); v_ahead_max float8 := ottoq_policy_get(p_run, 'lab_ahead_max_pct', 20);
  v_dirt_early float8 := ottoq_policy_get(p_run, 'lab_sensor_early', 0); v_by float8 := ottoq_policy_get(p_run, 'lab_return_by_pct', 0); v_by_waits boolean := ottoq_policy_get(p_run, 'lab_return_by_waits', 0) >= 1;
BEGIN
  SELECT depot_id INTO v_depot FROM ottoq_sim_runs WHERE sim_run_id = p_run;
  -- in the first five minutes of a run the cars that stood on the posts are still being put back on them: every post looks free
  IF p_clock <= (SELECT sim_clock_start FROM ottoq_sim_runs WHERE sim_run_id = p_run) + interval '5 minutes' THEN RETURN '{}'::jsonb; END IF;
  v_night := v_hour >= 22 OR v_hour < 6;
  SELECT * INTO v_keep FROM lab.gate_keep(p_run, p_clock);
  v_share := lab.work_share(p_run, p_clock);
  v_asked := lab.riders_ask(p_run, p_clock);

  -- 1. when each working post opens
  FOR r IN
    SELECT s.id, v.id AS car, v.current_soc::float8 AS soc, o.id AS session, c.post_min, lab.charge_slow(COALESCE(o.ambient_temp_c, ottoq_sim_site_ambient_c(p_run, p_clock))) AS slow,
           CASE WHEN v.id IS NOT NULL THEN ottoq_effective_target_soc_at(v.id, p_clock)::float8 END AS target
      FROM stalls s JOIN ottoq_ocpp_chargers h ON h.charger_id = s.ocpp_charger_id
      LEFT JOIN vehicles v ON v.id = s.current_vehicle_id
      LEFT JOIN ocpp_sessions o ON o.stall_id = s.id AND o.status = 'active' AND o.sim_run_id = p_run
      LEFT JOIN lab.car c ON c.vehicle_id = v.id
     WHERE s.depot_id = v_depot AND s.stall_kind = 'charging' AND h.station_state::text <> 'Faulted'
     ORDER BY s.id
  LOOP
    IF r.car IS NULL THEN v_open := v_open || 0::float8; v_free := v_free + 1;
    ELSIF r.session IS NOT NULL OR r.soc < r.target - 1 THEN
      v_open := v_open || (ceil(lab.charge_min(r.post_min, r.soc, r.target) * r.slow / v_tick) * v_tick + v_after);
    ELSE v_open := v_open || LEAST(v_after, v_tick);
    END IF;
  END LOOP;
  v_n := COALESCE(array_length(v_open, 1), 0);
  IF v_n = 0 THEN RETURN '{}'::jsonb; END IF;

  -- 2. the cars here that still need a post (one in a service bay when its stay ends), then the cars driving in, in the order they can take it
  FOR r IN
    SELECT q.*, c.post_min FROM (
      SELECT v.id AS car, CASE WHEN v.current_state = 'in_service_bay' THEN GREATEST(0, COALESCE(EXTRACT(EPOCH FROM ((v.config->>'service_ends_at')::timestamptz - p_clock)) / 60.0, 0)) ELSE 0 END::float8 AS arrive,
             min(n.arrived_at) AS since, v.current_soc::float8 AS soc, ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, false AS homebound
        FROM vehicles v JOIN ottoq_visit_needs n ON n.vehicle_id = v.id AND n.sim_run_id = p_run AND n.status IN ('open', 'in_progress')
        LEFT JOIN stalls s ON s.id = v.current_stall_id
       WHERE v.home_depot_id = v_depot AND v.category = 'autonomous' AND v.current_state::text NOT IN ('deployed', 'en_route_to_depot', 'offline')
         AND s.stall_kind IS DISTINCT FROM 'charging'
         AND EXISTS (SELECT 1 FROM jsonb_array_elements(n.atoms) a WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))
       GROUP BY v.id
      UNION ALL
      SELECT d.vehicle_id, GREATEST(0, ceil((EXTRACT(EPOCH FROM (d.returning_started_at - p_clock)) / 60.0 + COALESCE(d.return_eta_minutes, 30)) / v_tick) * v_tick)::float8,
             d.returning_started_at, v.current_soc::float8, ottoq_effective_target_soc_at(v.id, p_clock)::float8, true
        FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id
       WHERE d.sim_run_id = p_run AND d.status = 'returning') q
      JOIN lab.car c ON c.vehicle_id = q.car
     ORDER BY q.arrive, q.since, q.car
  LOOP
    IF r.homebound THEN v_homebound := v_homebound + 1; ELSE v_waiting := v_waiting + 1; END IF;
    CONTINUE WHEN r.soc >= r.target - 1;
    b := 1; FOR i IN 2..v_n LOOP IF v_open[i] < v_open[b] THEN b := i; END IF; END LOOP;
    v_open[b] := GREATEST(v_open[b], r.arrive) + v_before + lab.charge_min(r.post_min, r.soc, r.target) * v_slow + v_after;
  END LOOP;

  -- 3. the cars out, each given the next opening
  SELECT count(*) INTO v_out FROM ottoq_vehicle_dispatches WHERE sim_run_id = p_run AND status = 'active';
  SELECT count(*) INTO v_inside FROM vehicles WHERE home_depot_id = v_depot AND category = 'autonomous' AND current_state::text NOT IN ('deployed', 'en_route_to_depot');
  v_room := ottoq_policy_get(p_run, 'lab_yard_places', 131)::int - v_inside - v_homebound;
  IF v_night AND ottoq_policy_get(p_run, 'lab_night_calls', 1) >= 1 THEN
    v_extra := GREATEST(0, LEAST(v_room, v_out - v_asked - 2));                        -- a car driving home serves nobody
  END IF;
  FOR r IN
    WITH outside AS MATERIALIZED (
      SELECT d.vehicle_id AS car, d.dispatch_id, c.kwh, c.post_min, GREATEST(v_keep.floor, 1 + v_keep.kwh / c.kwh * 100.0) AS keep, EXTRACT(EPOCH FROM (p_clock - d.dispatched_at))::float8 / 3600.0 AS out_h,
             GREATEST(0, d.soc_at_dispatch_pct - COALESCE(d.energy_consumed_kwh, 0) / v.battery_capacity_kwh * 100.0)::float8 AS soc,
             ottoq_effective_target_soc_at(v.id, p_clock)::float8 AS target, COALESCE(w.soil_index, 0)::float8 AS soil
        FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id JOIN lab.car c ON c.vehicle_id = v.id
        LEFT JOIN ottoq_vehicle_wear w ON w.vehicle_id = v.id AND w.sim_run_id = p_run
       WHERE d.sim_run_id = p_run AND d.status = 'active'),
    asked AS MATERIALIZED (
      SELECT x.*, l.late, x.soc <= GREATEST(v_call_at + x.keep - v_keep.floor + 15, v_by) AS low, COALESCE(x.soc <= v_ahead_max AND l.late <= 60 + v_slack, false) AS ahead,
             COALESCE(v_dirt_early > 0 AND l.sensors_first AND x.soil >= v_dirt_early AND l.late <= 60 + v_slack, false) AS clean, v_checkin > 0 AND x.out_h >= v_checkin AS long_out,
             CASE WHEN v_extra > 0 AND x.soc < x.target - 3 THEN row_number() OVER (ORDER BY x.soc, x.car) END AS emptiest
        FROM outside x LEFT JOIN lab.look_ahead(p_run, p_clock, v_n) l USING (car)),
    timed AS MATERIALIZED (
      SELECT a.*, k.working, (ceil((ottoq_computed_eta_minutes(a.car, v_depot, p_run, p_clock) + lab.finish_ride_min(p_run, a.car, p_clock, k.working)) / v_tick) * v_tick)::float8 AS drive
        FROM asked a CROSS JOIN LATERAL (SELECT lab.working(p_run, a.car, p_clock, v_share) AS working) k WHERE a.low OR a.ahead OR a.clean OR a.long_out OR a.emptiest <= 60),
    sorted AS (
      SELECT t.*, CASE WHEN t.soc <= GREATEST(v_call_at + t.keep - v_keep.floor + v_burn_kw * t.drive / 60.0 / t.kwh * 100.0, v_by) THEN 1 WHEN t.ahead AND t.late <= t.drive + v_slack THEN 2 WHEN t.clean AND t.late <= t.drive + v_slack THEN 3 WHEN t.long_out THEN 4 WHEN t.emptiest <= 60 THEN 5 END AS why
        FROM timed t)
    SELECT s.*
      FROM sorted s LEFT JOIN lab.at_line l ON l.dispatch_id = s.dispatch_id WHERE s.why IS NOT NULL
     ORDER BY s.why, CASE s.why WHEN 1 THEN -COALESCE(l.at_min, 0) WHEN 2 THEN s.late WHEN 3 THEN s.late WHEN 4 THEN -s.out_h ELSE s.soc END, s.car
  LOOP
    IF r.why = 1 THEN
      INSERT INTO lab.at_line AS q (dispatch_id, car, since, at_min, parked_min) VALUES (r.dispatch_id, r.car, p_clock, v_tick, CASE WHEN r.working THEN 0 ELSE v_tick END)
      ON CONFLICT (dispatch_id) DO UPDATE SET at_min = q.at_min + EXCLUDED.at_min, parked_min = q.parked_min + EXCLUDED.parked_min;
    END IF;
    b := 1; FOR i IN 2..v_n LOOP IF v_open[i] < v_open[b] THEN b := i; END IF; END LOOP;
    -- nobody further down can be on time for an opening more than an hour and a half off; only an empty car still matters
    EXIT WHEN r.why > 1 AND v_open[b] > 90;
    v_arrive := r.soc - v_burn_kw * r.drive / 60.0 / r.kwh * 100.0;
    v_must := r.why = 1 AND (v_arrive - v_burn_kw * v_tick / 60.0 / r.kwh * 100.0 <= r.keep OR (r.soc <= v_by AND NOT v_by_waits));
    v_due := v_open[b] <= r.drive + v_early;
    CONTINUE WHEN r.why = 5 AND (LEAST(v_extra, v_room) <= 0 OR NOT v_due);
    IF v_must OR v_due THEN
      v_trigger := (ARRAY['low_soc_reserve', 'ahead_of_rush', 'sensor_clean_ahead', 'daily_check_in', 'surplus_to_demand'])[r.why];
      v_calls := v_calls || jsonb_build_object(r.car::text, jsonb_build_object('trigger', v_trigger, 'must', v_must, 'opens_in_min', round(v_open[b]::numeric, 1),
                                                                              'drive_min', r.drive, 'soc', round(r.soc::numeric, 1), 'keeps', round(r.keep::numeric, 1), 'hours_out', round(r.out_h::numeric, 1), 'soil', round(r.soil::numeric, 3)));
      v_count := v_count || jsonb_build_object(v_trigger, COALESCE((v_count->>v_trigger)::int, 0) + 1);
      v_room := v_room - 1; IF r.why = 5 THEN v_extra := v_extra - 1; END IF;
    END IF;
    -- called or not, the opening is this car's
    v_open[b] := GREATEST(v_open[b], r.drive) + v_before + lab.charge_min(r.post_min, GREATEST(2, v_arrive), r.target) * v_slow + v_after;
  END LOOP;
  INSERT INTO lab.plan_log VALUES (p_clock, v_n, v_free, v_waiting, v_homebound, v_count, v_inside, v_asked, v_out);
  RETURN v_calls;
END $f$;

SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '  v_lab_working boolean;',
  '  v_lab_working boolean;
  v_lab_calls jsonb := lab.appointments(p_sim_run_id, p_sim_clock_now, p_tick_minutes);');
SELECT lab.swap(lab.fn('twin', 'ottoq_sim_advance_deployed_telemetry'),
  '    v_should_return := COALESCE(v_ret_should, false);
',
  '    v_should_return := COALESCE(v_ret_should, false);
    IF v_dispatch.status = ''active'' THEN
      IF v_lab_calls ? v_dispatch.vehicle_id::text
         AND NOT (v_should_return AND v_ret_trigger IN (''critical_reserve'', ''fault_safety_critical'', ''fault_major'', ''fault_at_post'', ''rider_flag_cleaning'', ''comms_stale''))
         AND NOT (v_should_return AND v_ret_trigger = ''sensor_soil'' AND v_lab_calls->v_dispatch.vehicle_id::text->>''trigger'' <> ''low_soc_reserve'') THEN
        v_should_return := true;
        v_ret_trigger := v_lab_calls->v_dispatch.vehicle_id::text->>''trigger'';
        v_ret_urgency := CASE WHEN v_ret_trigger = ''low_soc_reserve'' THEN ''urgent'' ELSE ''routine'' END;
        v_ret_deferrable := false;
        v_ret_ev := COALESCE(v_ret_ev, ''{}''::jsonb) || jsonb_build_object(''lab_appointment'', v_lab_calls->v_dispatch.vehicle_id::text);
      ELSIF v_should_return AND v_ret_trigger = ''low_soc_reserve'' THEN
        SELECT q.should_return AND q.return_trigger NOT IN (''overnight_prestage'', ''wash_cadence''), q.return_trigger, q.urgency, q.is_deferrable, q.evidence || jsonb_build_object(''soc'', v_new_soc, ''also'', ''low_soc_reserve'')
          INTO v_ret_should, v_ret_trigger, v_ret_urgency, v_ret_deferrable, v_ret_ev
          FROM public.ottoq_recall_naive_threshold_v1(v_dispatch.vehicle_id, v_dispatch.sim_run_id, p_sim_clock_now, p_tick_minutes, 100) q;
        v_should_return := COALESCE(v_ret_should, false);
      ELSIF v_should_return AND v_ret_trigger IN (''overnight_prestage'', ''wash_cadence'') THEN
        v_should_return := false;
      END IF;
      IF NOT v_should_return AND v_new_soc <= ottoq_policy_get(p_sim_run_id, ''lab_return_by_pct'', 0) AND ottoq_policy_get(p_sim_run_id, ''lab_return_by_waits'', 0) < 1 THEN
        v_should_return := true; v_ret_trigger := ''low_soc_reserve''; v_ret_urgency := ''urgent''; v_ret_deferrable := false;
        v_ret_ev := COALESCE(v_ret_ev, ''{}''::jsonb) || jsonb_build_object(''soc'', v_new_soc, ''lab_at_the_return_percentage'', true);
      END IF;
    END IF;
');

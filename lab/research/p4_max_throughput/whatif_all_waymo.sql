-- What if one operator with Waymo's two cars, half Ojai and half I-PACE, used the whole depot? LAB ONLY; run first (before p4_traps.sql).
-- The lab's fleet is a copy of the twin's own cars: 40% Waymo, 31% Tesla, 29% Zoox and Lucid at 116. No operator runs that mix. The I-PACE holds a
-- post longest (95 minutes from 17 to 100%, against 50 for an Ojai), so this is the harder fleet. Nothing but the car changes: its battery, its
-- limits, its plug, its class and its owner.
DO $lab_only$ BEGIN IF current_database() !~ '^ottoq_cap_' THEN RAISE EXCEPTION 'LAB ONLY: this file runs on a lab copy (ottoq_cap_...), not on %', current_database(); END IF; END $lab_only$;
WITH src AS (SELECT DISTINCT ON (inlet_max_kw) * FROM public.vehicles
              WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous' AND make = 'Waymo' ORDER BY inlet_max_kw, id),
cars AS (SELECT id, row_number() OVER (ORDER BY md5(id::text)) % 2 AS odd FROM public.vehicles
          WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous')
UPDATE public.vehicles v
   SET make = s.make, model = s.model, vehicle_class_code = s.vehicle_class_code, fleet_operator_id = s.fleet_operator_id, battery_capacity_kwh = s.battery_capacity_kwh,
       inlet_type = s.inlet_type, inlet_max_kw = s.inlet_max_kw, connector_type = s.connector_type, max_charge_rate_kw = s.max_charge_rate_kw
  FROM cars c JOIN src s ON (s.model = 'Ojai') = (c.odd = 1) WHERE v.id = c.id;
DO $$ BEGIN
  IF (SELECT count(DISTINCT model) FROM public.vehicles WHERE home_depot_id = '11111111-1111-1111-1111-111111111111' AND category = 'autonomous') <> 2 THEN RAISE EXCEPTION 'expected two models'; END IF;
END $$;

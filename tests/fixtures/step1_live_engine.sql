-- What 0871-0898 are applied to in tests/test_step1_drafts_sql.py. Written by a program from the engine's catalog, 2026-12-31.
--   1. stand-ins of the tables that the 28 files write to or refer to: the real columns, no triggers, no rules, enums and map types as text
--   2. the rows of four small tables that the files read when they are applied
--   3. the live texts of the functions that the files change, and of the few that their new functions call
-- The texts are proved by the files themselves: each checks the md5 of every body before it changes it.
DO $r$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END $r$;
CREATE SCHEMA IF NOT EXISTS twin;
CREATE SCHEMA IF NOT EXISTS ottoq;
CREATE SCHEMA IF NOT EXISTS extensions;
SET check_function_bodies = off;

CREATE TABLE public.depots (
  id uuid,
  name text,
  slug text,
  address text,
  city text,
  state text,
  zip text,
  country text DEFAULT 'US'::text,
  origin_lat double precision,
  origin_lng double precision,
  origin_point text,
  geofence text,
  timezone text DEFAULT 'America/Chicago'::text,
  status text DEFAULT 'active'::text,
  config jsonb DEFAULT '{}'::jsonb,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  service_voltage numeric,
  service_max_kw numeric,
  service_max_kva numeric,
  service_provider text,
  service_tariff_code text,
  dcfc_max_concurrent_kw numeric,
  dcfc_safety_margin_pct numeric DEFAULT 10.0,
  demand_charge_threshold_kw numeric,
  demand_response_program text,
  demand_response_active boolean DEFAULT false,
  operating_timezone text DEFAULT 'America/Chicago'::text,
  operational_hours_start time without time zone,
  operational_hours_end time without time zone,
  overnight_staging_threshold_minutes integer DEFAULT 120,
  quiet_hours_start time without time zone,
  quiet_hours_end time without time zone,
  shift_change_buffer_minutes integer DEFAULT 15,
  site_length_ft numeric,
  site_width_ft numeric,
  site_acres numeric,
  site_layout jsonb,
  daily_throughput_target integer,
  feed_mode text DEFAULT 'sim'::text,
  PRIMARY KEY (id)
);
CREATE TABLE public.vehicles (
  id uuid,
  fleet_operator_id uuid,
  retail_member_id uuid,
  home_depot_id uuid,
  category text,
  vin text,
  make text,
  model text,
  year smallint,
  license_plate text,
  color text,
  display_name text,
  battery_capacity_kwh numeric(6,2),
  max_charge_rate_kw numeric(6,2),
  connector_type text DEFAULT 'CCS'::text,
  target_soc integer DEFAULT 100,
  current_soc integer,
  min_soc_threshold integer DEFAULT 15,
  platform text,
  av_api_vehicle_id text,
  av_dispatch_capable boolean DEFAULT false,
  current_state text,
  current_stall_id uuid,
  current_depot_id uuid,
  last_state_change timestamp with time zone,
  default_service_sequence jsonb,
  config jsonb DEFAULT '{}'::jsonb,
  is_active boolean DEFAULT true,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  inlet_type text,
  inlet_max_kw numeric,
  current_soc_updated_at timestamp with time zone,
  current_soc_source text,
  owning_sim_run_id uuid,
  robotic_tether_until timestamp with time zone,
  robotic_tether_stall_id uuid,
  robotic_tether_direction text,
  robotic_tether_phase text,
  vehicle_class_code text,
  PRIMARY KEY (id)
);
CREATE TABLE public.stalls (
  id uuid,
  depot_id uuid,
  stall_code text,
  stall_type text,
  display_name text,
  relative_x double precision DEFAULT 0,
  relative_y double precision DEFAULT 0,
  heading_degrees smallint DEFAULT 0,
  absolute_lat double precision,
  absolute_lng double precision,
  absolute_point text,
  distance_from_entrance integer DEFAULT 0,
  status text DEFAULT 'available'::text,
  current_vehicle_id uuid,
  equipment_config jsonb DEFAULT '{}'::jsonb,
  fiducial_marker_id text,
  uwb_beacon_id text,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  zone text,
  reserved_for_mission_id uuid,
  connector_type text,
  connector_max_kw numeric,
  supported_inlet_types text[],
  ocpp_charger_id uuid,
  stall_kind text,
  canopy_code text,
  covered boolean DEFAULT false,
  stall_width_ft numeric,
  stall_depth_ft numeric,
  reserved_by uuid,
  reserved_at timestamp with time zone,
  reservation_expires_at timestamp with time zone,
  staging_role text,
  PRIMARY KEY (id)
);
CREATE TABLE public.ottoq_sim_runs (
  sim_run_id uuid DEFAULT gen_random_uuid(),
  sim_run_seq bigserial,
  scenario_id uuid,
  scenario_code text,
  started_at timestamp with time zone DEFAULT now(),
  ended_at timestamp with time zone,
  last_tick_at timestamp with time zone,
  next_tick_due_at timestamp with time zone,
  sim_clock_start timestamp with time zone,
  sim_clock_current timestamp with time zone,
  sim_clock_end timestamp with time zone,
  time_scale numeric DEFAULT 60.0,
  tick_interval_seconds integer DEFAULT 30,
  tick_count integer DEFAULT 0,
  depot_id uuid,
  random_seed bigint DEFAULT 42,
  status text DEFAULT 'initializing'::text,
  failure_reason text,
  events_generated bigint DEFAULT 0,
  vehicles_simulated integer DEFAULT 0,
  charge_sessions integer DEFAULT 0,
  tasks_completed integer DEFAULT 0,
  anomalies_injected integer DEFAULT 0,
  emergencies_triggered integer DEFAULT 0,
  rule_evaluations bigint DEFAULT 0,
  rule_failures bigint DEFAULT 0,
  predictions_emitted bigint DEFAULT 0,
  recommendations_made bigint DEFAULT 0,
  timeline_cursor integer DEFAULT 0,
  validation_status text,
  validation_notes text,
  validation_assertions jsonb DEFAULT '[]'::jsonb,
  run_by text,
  notes text,
  payload jsonb DEFAULT '{}'::jsonb,
  policy text DEFAULT 'otto_q'::text,
  ab_group_id uuid,
  crn_streams jsonb,
  demo_speed_x numeric DEFAULT 1.0,
  purged_at timestamp with time zone,
  PRIMARY KEY (sim_run_id)
);
CREATE TABLE public.ottoq_visit_needs (
  visit_id uuid DEFAULT gen_random_uuid(),
  vehicle_id uuid,
  sim_run_id uuid,
  depot_id uuid,
  arrived_at timestamp with time zone,
  visit_key text,
  archetype text,
  urgency text DEFAULT 'standard'::text,
  dispatch_due_at timestamp with time zone,
  target_soc numeric,
  atoms jsonb DEFAULT '[]'::jsonb,
  status text DEFAULT 'open'::text,
  source text DEFAULT 'twin_generator'::text,
  meta jsonb,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (visit_id)
);
CREATE TABLE public.ottoq_vehicle_dispatches (
  dispatch_id uuid DEFAULT gen_random_uuid(),
  vehicle_id uuid,
  sim_run_id uuid,
  fleet_operator_id uuid,
  dispatched_at timestamp with time zone,
  scheduled_return_at timestamp with time zone,
  actual_return_at timestamp with time zone,
  planned_duration_min numeric,
  actual_duration_min numeric,
  arrival_jitter_min numeric,
  soc_at_dispatch_pct numeric,
  soc_at_return_pct numeric,
  energy_consumed_kwh numeric,
  miles_driven numeric,
  return_trigger text,
  return_state text,
  status text DEFAULT 'active'::text,
  data_source text DEFAULT 'twin'::text,
  created_at timestamp with time zone DEFAULT now(),
  returning_started_at timestamp with time zone,
  return_eta_minutes numeric,
  return_evidence jsonb,
  heartbeat_count integer DEFAULT 0,
  planned_return_at timestamp with time zone,
  eta_refreshed_at timestamp with time zone,
  eta_source text,
  PRIMARY KEY (dispatch_id)
);
CREATE TABLE public.ottoq_dtc_catalog (
  dtc_code text,
  category text,
  severity text,
  title text,
  description text,
  introduced_in text,
  PRIMARY KEY (dtc_code)
);
CREATE TABLE public.ottoq_wheel_sets (
  set_id uuid DEFAULT gen_random_uuid(),
  depot_id uuid,
  vehicle_id uuid,
  fleet_operator_id uuid,
  drawn_for_run uuid,
  kind text,
  state text,
  wall_stall_id uuid,
  tread_mm_at_order numeric,
  ordered_at timestamp with time zone,
  on_site_at timestamp with time zone,
  loaded_at timestamp with time zone,
  fitted_at timestamp with time zone,
  fitted_in_stall_id uuid,
  collected_at timestamp with time zone,
  note text,
  created_at timestamp with time zone DEFAULT now(),
  wall_cell integer,
  PRIMARY KEY (set_id)
);
CREATE TABLE public.ottoq_wheel_walls (
  stall_id uuid,
  depot_id uuid,
  new_set_cells integer,
  worn_set_cells integer,
  note text,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (stall_id)
);
CREATE TABLE public.ottoq_rider_cleaning_flags (
  flag_id uuid DEFAULT gen_random_uuid(),
  sim_run_id uuid,
  vehicle_id uuid,
  depot_id uuid,
  flag_kind text,
  status text DEFAULT 'pending'::text,
  why text,
  return_trigger text DEFAULT 'rider_flag_cleaning'::text,
  service_atom text,
  stall_type_required text,
  raised_at_sim_clock timestamp with time zone,
  recalled_at_sim_clock timestamp with time zone,
  recalled_visit_key text,
  served_at_sim_clock timestamp with time zone,
  reserved_stall_id uuid,
  drawn_seed bigint,
  created_at timestamp with time zone DEFAULT now(),
  recalled_visit_id uuid,
  PRIMARY KEY (flag_id)
);
CREATE TABLE public.ottoq_vehicle_incidents (
  incident_id uuid DEFAULT gen_random_uuid(),
  vehicle_id uuid,
  sim_run_id uuid,
  occurred_at timestamp with time zone,
  recorded_at timestamp with time zone DEFAULT now(),
  incident_type text,
  severity text,
  at_lat numeric,
  at_lng numeric,
  speed_kmh_at_event numeric,
  soc_pct_at_event numeric,
  description text,
  requires_tow boolean DEFAULT false,
  resolution_status text DEFAULT 'open'::text,
  data_source text DEFAULT 'twin'::text,
  linked_event_id uuid,
  PRIMARY KEY (incident_id)
);
CREATE TABLE public.ottoq_policy_param_catalog (
  param_key text,
  description text,
  default_value numeric,
  min_value numeric,
  max_value numeric,
  affects text,
  min_exclusive numeric,
  max_exclusive numeric,
  agent_writable boolean DEFAULT false,
  agent_min_value numeric,
  agent_max_value numeric,
  agent_max_drift_pct numeric,
  PRIMARY KEY (param_key)
);
CREATE TABLE public.ottoq_policy_params (
  scope_type text,
  scope_id uuid,
  param_key text,
  param_value numeric,
  updated_by text DEFAULT 'system'::text,
  updated_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (scope_type, scope_id, param_key)
);
CREATE TABLE public.ottoq_schema_snapshots (
  snapshot_id bigserial,
  taken_at timestamp with time zone DEFAULT now(),
  label text,
  object_kind text,
  schema_name text,
  object_name text,
  definition text,
  def_md5 text,
  PRIMARY KEY (snapshot_id)
);
CREATE TABLE public.ottoq_gate_passes (
  pass_id uuid DEFAULT gen_random_uuid(),
  pass_seq bigserial,
  sim_run_id uuid,
  data_source text,
  depot_id uuid,
  vehicle_id uuid,
  fleet_operator_id uuid,
  asset_class_code text,
  direction text,
  arch text,
  passed_at timestamp with time zone,
  prior_state text,
  visit_id uuid,
  reading_source text,
  identity jsonb,
  readings jsonb,
  verdict text,
  open_items jsonb DEFAULT '[]'::jsonb,
  alerts text[],
  event_id uuid,
  payload_hash text,
  signature text,
  signature_key_id text,
  signature_algorithm text DEFAULT 'hmac-sha256'::text,
  recorded_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (pass_id)
);
CREATE TABLE public.ottoq_stall_bookings (
  booking_id uuid DEFAULT gen_random_uuid(),
  sim_run_id uuid,
  stall_id uuid,
  vehicle_id uuid,
  visit_id uuid,
  leg_id uuid,
  purpose text,
  during tstzrange,
  state text DEFAULT 'held'::text,
  booked_at timestamp with time zone DEFAULT now(),
  booked_by text DEFAULT 'otto_q'::text,
  released_at timestamp with time zone,
  release_reason text,
  source text,
  decision_id uuid,
  need_code text,
  need_atom text,
  need_source text,
  leg_source text,
  why text,
  decision_link text,
  booked_at_sim timestamp with time zone,
  PRIMARY KEY (booking_id)
);
CREATE TABLE public.ottoq_ops_approvals (
  approval_id uuid DEFAULT gen_random_uuid(),
  approval_type text,
  vehicle_id uuid,
  visit_id uuid,
  sim_run_id uuid,
  depot_id uuid,
  status text DEFAULT 'pending'::text,
  priority text DEFAULT 'normal'::text,
  payload jsonb,
  requested_at timestamp with time zone,
  decide_after timestamp with time zone,
  expires_at timestamp with time zone,
  decided_at timestamp with time zone,
  decided_by text,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (approval_id)
);
CREATE TABLE public.ottoq_ocpp_chargers (
  charger_id uuid DEFAULT gen_random_uuid(),
  depot_id uuid,
  ocpp_identifier text,
  vendor text,
  model text,
  serial_number text,
  firmware_version text,
  ocpp_protocol_version text DEFAULT '2.0.1'::text,
  station_state text DEFAULT 'Unavailable'::text,
  station_state_changed_at timestamp with time zone DEFAULT now(),
  last_heartbeat_at timestamp with time zone,
  max_kw numeric,
  num_connectors integer DEFAULT 1,
  connector_states jsonb DEFAULT '{}'::jsonb,
  last_fault_code text,
  last_fault_at timestamp with time zone,
  last_fault_payload jsonb,
  installed_at timestamp with time zone,
  decommissioned_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (charger_id)
);
CREATE TABLE public.ottoq_itinerary_legs (
  leg_id uuid DEFAULT gen_random_uuid(),
  itinerary_id uuid,
  sim_run_id uuid,
  vehicle_id uuid,
  seq integer,
  leg_type text,
  from_stall_id uuid,
  to_stall_id uuid,
  planned_start_sim timestamp with time zone,
  planned_end_sim timestamp with time zone,
  planned_duration_s integer,
  duration_basis jsonb DEFAULT '{}'::jsonb,
  actual_start_sim timestamp with time zone,
  actual_end_sim timestamp with time zone,
  status text DEFAULT 'planned'::text,
  deviation_s integer,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (leg_id)
);
CREATE TABLE public.ottoq_telemetry_packets (
  packet_id uuid DEFAULT gen_random_uuid(),
  packet_seq bigserial,
  vehicle_id uuid,
  sim_run_id uuid,
  fleet_operator_id uuid,
  packet_at timestamp with time zone DEFAULT now(),
  sim_clock_at timestamp with time zone,
  soc_pct numeric,
  soc_source text DEFAULT 'oem_telemetry'::text,
  battery_temp_c numeric,
  motor_temp_c numeric,
  cabin_temp_c numeric,
  ambient_temp_c numeric,
  tire_pressures_psi numeric[],
  speed_kmh numeric,
  heading_deg numeric,
  current_lat numeric,
  current_lng numeric,
  instant_power_kw numeric,
  power_15min_avg_kw numeric,
  vehicle_state text,
  odometer_km numeric,
  range_remaining_km numeric,
  dtc_codes text[],
  active_warnings text[],
  signal_strength_pct numeric,
  packet_integrity text,
  dropped_reason text,
  data_source text DEFAULT 'twin'::text,
  created_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (packet_id)
);
CREATE TABLE public.ottoq_approach_band (
  sim_run_id uuid,
  depot_id uuid,
  vehicle_id uuid,
  current_state text,
  category text,
  current_soc integer,
  inlet_type text,
  inlet_max_kw numeric,
  scheduled_return_at timestamp with time zone,
  sim_clock_current timestamp with time zone,
  minutes_out numeric,
  freeze_min numeric,
  horizon_min numeric,
  zone text,
  zone_reason text,
  approached boolean,
  entered boolean,
  in_cuopt_window boolean,
  zone_c_hardware boolean,
  zone_c_flag boolean
);
CREATE TABLE public.ottoq_cert_lineage (
  name text,
  forces_recert boolean DEFAULT true,
  note text,
  classified_at timestamp with time zone DEFAULT now(),
  forces_dial_restart boolean,
  PRIMARY KEY (name)
);
CREATE TABLE public.ottoq_run_scope_registry (
  table_schema text,
  table_name text,
  column_name text,
  class text,
  note text,
  registered_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (table_schema, table_name, column_name)
);
CREATE TABLE public.ottoq_recall_implementations (
  impl_id smallint,
  implementation text,
  evaluator_function text,
  status text,
  note text,
  PRIMARY KEY (impl_id)
);
CREATE TABLE public.service_cadence_policy (
  svc text,
  display_name text,
  category text,
  lane text,
  est_min_default numeric,
  interval_h numeric,
  interval_km numeric,
  cadence_kind text,
  due_soon_ratio numeric DEFAULT 0.75,
  due_ratio numeric DEFAULT 1.00,
  overdue_ratio numeric DEFAULT 1.25,
  critical_ratio numeric DEFAULT 1.60,
  must_do_at text DEFAULT 'never'::text,
  lane_stalls integer,
  observed_clear_pct numeric,
  sequence_order integer DEFAULT 50,
  notes text,
  is_active boolean DEFAULT true,
  updated_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (svc)
);
CREATE TABLE public.vehicle_need_profile (
  vehicle_id uuid,
  profile_version text DEFAULT 'v1'::text,
  drawn_for_run uuid,
  drawn_seed bigint,
  drawn_at timestamp with time zone DEFAULT now(),
  drawn_at_sim_clock timestamp with time zone,
  battery_soh_pct numeric,
  battery_chemistry text DEFAULT 'NMC'::text,
  charge_accept_kw numeric,
  pack_temp_c numeric,
  dcfc_safe boolean DEFAULT true,
  dcfc_block_reason text,
  cell_balance_due_at timestamp with time zone,
  min_ready_soc_pct numeric,
  exterior_soil_level numeric,
  cabin_condition text DEFAULT 'clean'::text,
  last_wash_at timestamp with time zone,
  last_deep_clean_at timestamp with time zone,
  wash_interval_h numeric DEFAULT 72,
  deep_clean_interval_h numeric DEFAULT 336,
  calib_interval_h numeric,
  calib_interval_km numeric,
  last_calibration_at timestamp with time zone,
  sensor_health_pct numeric,
  software_version text,
  sw_target_version text,
  sw_update_size_mb integer,
  odometer_km numeric,
  pm_interval_km numeric,
  km_at_last_pm numeric,
  last_pm_at timestamp with time zone,
  open_fault_codes text[],
  worst_fault_severity smallint DEFAULT 99,
  tire_tread_mm numeric,
  tire_rotation_due_km numeric,
  brake_wear_pct numeric,
  next_deploy_at timestamp with time zone,
  priority_class text DEFAULT 'standard'::text,
  assigned_shift text DEFAULT 'flex'::text,
  item_retrieval_pending boolean DEFAULT false,
  item_reported_at timestamp with time zone,
  item_description text,
  updated_at timestamp with time zone DEFAULT now(),
  wear_km_applied numeric,
  wear_km_applied_run uuid,
  rider_flag_pending boolean DEFAULT false,
  rider_flag_kind text,
  rider_flag_due_at timestamp with time zone,
  last_tire_rotation_at timestamp with time zone,
  PRIMARY KEY (vehicle_id)
);
CREATE TABLE public.ottoq_vehicle_wear (
  vehicle_id uuid,
  sim_run_id uuid,
  drive_km_total numeric DEFAULT 0,
  drive_hours_total numeric DEFAULT 0,
  backfilled_km numeric DEFAULT 0,
  backfilled_hours numeric DEFAULT 0,
  km_at_last_pm numeric DEFAULT 0,
  hours_at_last_calibration numeric DEFAULT 0,
  calibrated_at timestamp with time zone,
  soil_index numeric DEFAULT 0,
  cabin_litter_events integer DEFAULT 0,
  open_dtc_count integer DEFAULT 0,
  worst_open_dtc_rank smallint DEFAULT 99,
  last_advanced_tick bigint,
  last_advanced_sim_clock timestamp with time zone,
  km_per_tick_ema numeric DEFAULT 0,
  drive_ticks_observed integer DEFAULT 0,
  updated_at timestamp with time zone DEFAULT now(),
  PRIMARY KEY (vehicle_id, sim_run_id)
);
CREATE TABLE public.ottoq_rules (
  rule_id uuid DEFAULT gen_random_uuid(),
  rule_code text,
  version integer DEFAULT 1,
  category text,
  title text,
  description text,
  rationale text,
  severity text DEFAULT 'error'::text,
  enforcement text DEFAULT 'block'::text,
  override_allowed boolean DEFAULT false,
  override_min_role text,
  scope text,
  evaluator_function text,
  default_parameters jsonb DEFAULT '{}'::jsonb,
  applies_to_actions text[],
  applies_to_entities text[],
  status text DEFAULT 'active'::text,
  introduced_in text,
  deprecated_at timestamp with time zone,
  deprecation_reason text,
  successor_rule_code text,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  created_by text,
  external_references jsonb DEFAULT '{}'::jsonb,
  PRIMARY KEY (rule_id)
);
CREATE TABLE public.ottoq_fleet_operator_slas (
  sla_id uuid DEFAULT gen_random_uuid(),
  fleet_operator_id uuid,
  contract_reference text,
  effective_from timestamp with time zone DEFAULT now(),
  effective_until timestamp with time zone,
  status text DEFAULT 'active'::text,
  version integer DEFAULT 1,
  min_soc_at_deployment_pct numeric,
  preferred_soc_at_deployment_pct numeric,
  max_charge_target_pct numeric,
  min_charge_target_pct numeric,
  max_visit_duration_minutes integer,
  max_queue_wait_minutes integer,
  expected_visit_duration_minutes integer,
  max_concurrent_vehicles_at_depot integer,
  max_queue_depth integer,
  max_overnight_stage_count integer,
  required_services_before_deploy text[],
  blocked_services text[],
  oem_acceptance_required boolean DEFAULT true,
  oem_acceptance_timeout_seconds integer DEFAULT 180,
  oem_acceptance_on_timeout text DEFAULT 'auto_accept'::text,
  oem_webhook_callback_url text,
  oem_acceptance_mode text DEFAULT 'oem_webhook_final_only'::text,
  maintenance_window_start time without time zone,
  maintenance_window_end time without time zone,
  allow_maintenance_during_peak boolean DEFAULT false,
  reporting_email text,
  reporting_webhook text,
  reporting_frequency text DEFAULT 'per_visit'::text,
  reports_must_be_signed boolean DEFAULT true,
  audit_retention_days integer DEFAULT 2555,
  pii_redaction_required boolean DEFAULT false,
  penalty_schedule jsonb DEFAULT '{}'::jsonb,
  notes text,
  signed_by_oem text,
  signed_by_depot text,
  signed_at timestamp with time zone,
  created_at timestamp with time zone DEFAULT now(),
  updated_at timestamp with time zone DEFAULT now(),
  return_reserve_soc_pct numeric,
  PRIMARY KEY (sla_id)
);
-- the files' ON CONFLICT and the engine's one-active-row rules are not needed here

INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "sensor", "description": "SOC reading variance above normal (sensor drift suspected)", "dtc_code": "AV-SN010", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "Battery sensor noisy"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "hardware", "description": "Front brake pads near minimum thickness", "dtc_code": "AV-H0010", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "Brake pad wear advisory"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "perception", "description": "Front-left camera reports possible occlusion / dirt", "dtc_code": "AV-P0001", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Camera occlusion (FL)"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "perception", "description": "Front-right camera occlusion", "dtc_code": "AV-P0002", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Camera occlusion (FR)"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "hardware", "description": "Primary AV compute encountered an error; failover engaged", "dtc_code": "AV-H0050", "introduced_in": "20260613_a4_3", "severity": "safety_critical", "title": "Compute unit fault"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "powertrain", "description": "Battery coolant temp elevated", "dtc_code": "AV-PT001", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Coolant temperature high"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "weather_road", "description": "Wiper speed elevated; vision confidence reduced", "dtc_code": "AV-W0001", "introduced_in": "20260613_a4_3", "severity": "info", "title": "Heavy rain detected"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "perception", "description": "Spinning LIDAR rotation rate below threshold", "dtc_code": "AV-P0003", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "LIDAR rotation slow"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "operator", "description": "Safety driver took manual control", "dtc_code": "AV-O0001", "introduced_in": "20260613_a4_3", "severity": "info", "title": "Manual override engaged"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "powertrain", "description": "Power inverter reported transient fault", "dtc_code": "AV-PT010", "introduced_in": "20260613_a4_3", "severity": "major", "title": "Motor inverter fault"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "operator", "description": "Door cycle blocked; possible passenger interference", "dtc_code": "AV-O0010", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Passenger door obstruction"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "planning", "description": "Planning solution did not converge within timing budget (single instance)", "dtc_code": "AV-PL010", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "Path planner timeout"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "planning", "description": "Re-plan rate above normal \u2014 complex traffic situation", "dtc_code": "AV-PL001", "introduced_in": "20260613_a4_3", "severity": "info", "title": "Path replan elevated"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "weather_road", "description": "Wheel-slip events detected", "dtc_code": "AV-W0010", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "Road surface slick"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "software", "description": "OTA update available", "dtc_code": "AV-S0001", "introduced_in": "20260613_a4_3", "severity": "info", "title": "Software update pending"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "hardware", "description": "EPS motor temperature above warning threshold", "dtc_code": "AV-H0001", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Steering motor temp high"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "perception", "description": "Front stereo cameras calibration drifted beyond tolerance", "dtc_code": "AV-P0010", "introduced_in": "20260613_a4_3", "severity": "major", "title": "Stereo calibration drift"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "software", "description": "Telemetry packets dropped due to buffer overflow", "dtc_code": "AV-S0010", "introduced_in": "20260613_a4_3", "severity": "moderate", "title": "Telemetry buffer overflow"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "sensor", "description": "Front-left tire pressure below threshold", "dtc_code": "AV-SN001", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Tire pressure low (FL)"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "sensor", "description": "Front-right tire pressure below threshold", "dtc_code": "AV-SN002", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Tire pressure low (FR)"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "sensor", "description": "Rear-left tire pressure below threshold", "dtc_code": "AV-SN003", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Tire pressure low (RL)"}$row$::jsonb);
INSERT INTO public.ottoq_dtc_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_dtc_catalog, $row${"category": "sensor", "description": "Rear-right tire pressure below threshold", "dtc_code": "AV-SN004", "introduced_in": "20260613_a4_3", "severity": "minor", "title": "Tire pressure low (RR)"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "soc", "category": "energy", "critical_ratio": 1.6, "display_name": "Charge to target", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 25, "interval_h": null, "interval_km": null, "is_active": true, "lane": "anchor", "lane_stalls": 45, "must_do_at": "due", "notes": "Anchor atom. must_do_at=due preserves today's exact behaviour. CHARGING WORKS - do not retune.", "observed_clear_pct": 41.8, "overdue_ratio": 1.25, "sequence_order": 10, "svc": "charge", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "cosmetic", "critical_ratio": 1.6, "display_name": "Cosmetic repair", "due_ratio": 1.0, "due_soon_ratio": 0.7, "est_min_default": 60, "interval_h": null, "interval_km": null, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "never", "notes": "Cosmetic only, never blocks redeploy. Carried forward honestly.", "observed_clear_pct": 1.9, "overdue_ratio": 1.25, "sequence_order": 70, "svc": "cosmetic_repair", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "data", "critical_ratio": 1.6, "display_name": "Data offload", "due_ratio": 1.0, "due_soon_ratio": 0.75, "est_min_default": 27, "interval_h": null, "interval_km": null, "is_active": true, "lane": "digital", "lane_stalls": null, "must_do_at": "always", "notes": "0695 (Part A item 3, docs/DATA_OFFLOAD.md). An autonomous car's logged data, off over a wired uplink at a charger or a service bay: raised by the deriver from the observation data_offload_hours, sized hours x 60 / 4.5 minutes (1 TB an hour kept, 10 Gbps per uplink), 10 to 40. Lane digital: it takes no technician and no bay; ottoq_svc_to_stall_type maps the lane to NULL. Must-do once raised (CLAUDE.md rule 9): the car does not leave with it open, and an unfinished transfer holds its car on its uplink stall (ottoq.ottoq_uplink_transfer_holds).", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 52, "svc": "data_offload", "updated_at": "2026-10-10T11:36:09.958495+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "time_or_soil", "category": "cleanliness", "critical_ratio": 1.75, "display_name": "Exterior wash", "due_ratio": 1.0, "due_soon_ratio": 0.7, "est_min_default": 10, "interval_h": 72, "interval_km": null, "is_active": true, "lane": "wash_bay", "lane_stalls": 3, "must_do_at": "due", "notes": "3 wash bays, 10 min: ample headroom. Escalates at 1.25x cadence. 0869 (Chase 2026-12-06, G565): must-do once due.", "observed_clear_pct": 36.4, "overdue_ratio": 1.25, "sequence_order": 40, "svc": "exterior_wash", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "mechanical", "critical_ratio": 1.6, "display_name": "Fault repair", "due_ratio": 1.0, "due_soon_ratio": 0.5, "est_min_default": 76, "interval_h": null, "interval_km": null, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "always", "notes": "Safety. Always must_do regardless of cadence - unchanged. due_soon_ratio=0.50 so severity 99 (no fault, pseudo-ratio 0.00) grades ok, not due_soon.", "observed_clear_pct": 14.1, "overdue_ratio": 1.25, "sequence_order": 30, "svc": "fault_repair", "updated_at": "2026-08-02T00:27:04.40864+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "time_or_condition", "category": "cleanliness", "critical_ratio": 1.4, "display_name": "Interior deep clean", "due_ratio": 1.0, "due_soon_ratio": 0.7, "est_min_default": 20, "interval_h": 336, "interval_km": null, "is_active": true, "lane": "detail", "lane_stalls": 0, "must_do_at": "due", "notes": "Detail staff lane clears 57%. Also escalated by cabin_condition soiled/biohazard. 0869 (Chase 2026-12-06, G565): must-do once due.", "observed_clear_pct": 56.7, "overdue_ratio": 1.08, "sequence_order": 45, "svc": "interior_deep_clean", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "cleanliness", "critical_ratio": 1.6, "display_name": "Interior inspection", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 4, "interval_h": null, "interval_km": null, "is_active": true, "lane": "cabin", "lane_stalls": null, "must_do_at": "always", "notes": "Cheap tech-pool lane at the charge stall.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 20, "svc": "interior_inspection", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "cleanliness", "critical_ratio": 1.6, "display_name": "Interior tidy", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 5, "interval_h": null, "interval_km": null, "is_active": true, "lane": "cabin", "lane_stalls": null, "must_do_at": "always", "notes": "Cheap tech-pool lane, 3-5 min at the charge stall.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 25, "svc": "interior_tidy", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "items", "critical_ratio": 1.6, "display_name": "Passenger item retrieval", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 4, "interval_h": null, "interval_km": null, "is_active": true, "lane": "cabin", "lane_stalls": null, "must_do_at": "always", "notes": "Customer property. Cabin lane, always mandatory.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 12, "svc": "item_retrieval", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "km", "category": "mechanical", "critical_ratio": 1.4, "display_name": "Mechanical PM", "due_ratio": 1.0, "due_soon_ratio": 0.8, "est_min_default": 40, "interval_h": null, "interval_km": 8000, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "due", "notes": "SERVICE_BAY STARVED. Escalates only at critical. Also driven by tire/brake wear. 0869 (Chase 2026-12-06, G565): must-do once due on its km cycle; brake wear only at critical, as before (G556). 0870 (Chase 2026-12-06, G556): brake wear at the card's due line (80%) makes maintenance must-do; a maintenance visit renews brakes at 65% or more (a technician, 90 minutes, the tire robot's arms parked), and wear goes back to 0.", "observed_clear_pct": 1.8, "overdue_ratio": 1.2, "sequence_order": 60, "svc": "mechanical_pm", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "inspection", "critical_ratio": 1.6, "display_name": "Perimeter walkaround", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 12, "interval_h": null, "interval_km": null, "is_active": true, "lane": "exterior", "lane_stalls": null, "must_do_at": "always", "notes": "0383/G86. Night-shift walkaround raised by the asset observer, performed at the vehicle where it stands (the atom carries at_perimeter:true) and metered against the general_tech pool exactly like sensor_clean. Declared here to close ottoq_assert_service_vocabulary, which reported this as the only observed-but-undeclared service. lane=exterior deliberately: ottoq_svc_to_stall_type maps that lane to NULL, so the service consumes a technician and never a bay. est_min_default 12 matches derive's own COALESCE((p_obs->>'perimeter_walkaround_min')::int, 12). must_do_at=always mirrors sensor_clean and fault_repair: event-raised, and mandatory once raised.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 27, "svc": "perimeter_walkaround", "updated_at": "2026-09-20T16:18:46.722758+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "gate", "critical_ratio": 1.6, "display_name": "Readiness gate", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 3, "interval_h": null, "interval_km": null, "is_active": true, "lane": "gate", "lane_stalls": null, "must_do_at": "always", "notes": "Final gate, always mandatory.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 90, "svc": "readiness_check", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "diagnostic", "critical_ratio": 1.6, "display_name": "Remote diagnostics", "due_ratio": 1.0, "due_soon_ratio": 0.7, "est_min_default": 5, "interval_h": null, "interval_km": null, "is_active": true, "lane": "digital", "lane_stalls": null, "must_do_at": "never", "notes": "Advisory, never blocks redeploy.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 75, "svc": "remote_diagnostics", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "time_or_km", "category": "sensor", "critical_ratio": 1.45, "display_name": "Sensor calibration", "due_ratio": 1.0, "due_soon_ratio": 0.8, "est_min_default": 60, "interval_h": 250, "interval_km": null, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "due", "notes": "SERVICE_BAY STARVED (2 bays/116 vehicles, 1.7% cleared). Escalates only at critical. 0573: 60 min typical (30-120), public static calibration times. 0869 (Chase 2026-12-06, G565): must-do once due on its own interval; sensor health is left out until it moves in the twin (G559).", "observed_clear_pct": 1.7, "overdue_ratio": 1.2, "sequence_order": 55, "svc": "sensor_calibration", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "sensor", "critical_ratio": 1.6, "display_name": "Sensor clean", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 5, "interval_h": null, "interval_km": null, "is_active": true, "lane": "exterior", "lane_stalls": null, "must_do_at": "always", "notes": "Cheap tech-pool lane, safety-relevant perception hygiene.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 25, "svc": "sensor_clean", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "version", "category": "software", "critical_ratio": 1.6, "display_name": "Software update", "due_ratio": 1.0, "due_soon_ratio": 0.7, "est_min_default": 30, "interval_h": null, "interval_km": null, "is_active": true, "lane": "digital", "lane_stalls": null, "must_do_at": "always", "notes": "Digital lane, no physical stall. Two versions behind = overdue. 0869 (Chase 2026-12-06, G565): must-do whenever the car is behind its target version (the card's sw_behind gate), not only two versions behind.", "observed_clear_pct": 87.1, "overdue_ratio": 1.25, "sequence_order": 50, "svc": "software_update", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "condition", "category": "mechanical", "critical_ratio": 1.6, "display_name": "Tire replacement", "due_ratio": 1.0, "due_soon_ratio": 0.75, "est_min_default": 12, "interval_h": null, "interval_km": null, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "due", "notes": "OTTO-TIRE (0842): the service bay's tire robot fits a new set of wheels (8.0 mm tread). Graded by the needs card on tread depth, not on these ratios: due under 3.0 mm, critical under 2.7 mm. A flat is not this robot's work: Chase, 2026-11-17, a flat comes in on a tow truck and is jacked up where it is parked. 12 min: the twin's program for all 4 wheels (534 s on a Tesla Model Y) plus the drive on and off, ASSUMPTION.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 62, "svc": "tire_replacement", "updated_at": "2026-12-29T02:06:41.174176+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "time", "category": "mechanical", "critical_ratio": 1.25, "display_name": "Tire rotation", "due_ratio": 1.0, "due_soon_ratio": 0.9, "est_min_default": 12, "interval_h": 2190, "interval_km": null, "is_active": true, "lane": "service_bay", "lane_stalls": 2, "must_do_at": "due", "notes": "OTTO-TIRE (0842): Chase, 2026-11-17, rotations are scheduled quarterly and only occur a few times per simulation run. Every 2,190 h. One due within 14 days rides along when the car is in the service bay for other required work. Not graded while the tires are due for replacement. 12 min, ASSUMPTION.", "observed_clear_pct": null, "overdue_ratio": 1.1, "sequence_order": 64, "svc": "tire_rotation", "updated_at": "2026-12-29T02:06:41.174176+00:00"}$row$::jsonb);
INSERT INTO public.service_cadence_policy SELECT * FROM jsonb_populate_record(NULL::public.service_cadence_policy, $row${"cadence_kind": "event", "category": "diagnostic", "critical_ratio": 1.6, "display_name": "Triage", "due_ratio": 1.0, "due_soon_ratio": 0.0, "est_min_default": 3, "interval_h": null, "interval_km": null, "is_active": true, "lane": "cabin", "lane_stalls": null, "must_do_at": "always", "notes": "Cheap tech-pool lane, always mandatory.", "observed_clear_pct": null, "overdue_ratio": 1.25, "sequence_order": 15, "svc": "triage_check", "updated_at": "2026-08-02T00:21:08.545128+00:00"}$row$::jsonb);
INSERT INTO public.ottoq_recall_implementations SELECT * FROM jsonb_populate_record(NULL::public.ottoq_recall_implementations, $row${"evaluator_function": "ottoq_recall_interval_scheduled_v1", "impl_id": 3, "implementation": "interval_scheduled_v1", "note": "0448 (G181). naive_threshold_v1 with interval maintenance treated as scheduled work: no recall below recall_interval_hard_overdue_mult x the interval; above it, after recall_min_productive_min, a non-deferrable service_interval_overdue whose visit makes the atom must_do. Parked: twin runs and dial experiments only, until a human marks it active. RETIRED by 0542 (CLAUDE.md rule 9): it kept a car working past its maintenance interval, up to recall_interval_hard_overdue_mult x the interval, before recalling it. ottoq_evaluate_return_need refuses it in any run (OQ211). The evaluator function stays, unused.", "status": "retired"}$row$::jsonb);
INSERT INTO public.ottoq_recall_implementations SELECT * FROM jsonb_populate_record(NULL::public.ottoq_recall_implementations, $row${"evaluator_function": "ottoq_recall_naive_threshold_v1", "impl_id": 1, "implementation": "naive_threshold_v1", "note": "The live rung ladder, copied from the catalog byte-for-byte under this name (0206 A1). Deliberately naive: fixed thresholds, top-down, first hit wins; no forecasting, no cost model, no learning. Every smarter successor has this baseline to beat on the same ledger.", "status": "active"}$row$::jsonb);
INSERT INTO public.ottoq_recall_implementations SELECT * FROM jsonb_populate_record(NULL::public.ottoq_recall_implementations, $row${"evaluator_function": "ottoq_recall_fixed_window_dummy", "impl_id": 2, "implementation": "fixed_window_dummy", "note": "The swap proof and nothing more: recalls every deployed asset inside a policy window (recall_fixed_window_from_hour .. to_hour, depot-local). Not a policy anyone should run. Selecting it is a policy write; no call site changes.", "status": "parked"}$row$::jsonb);
INSERT INTO public.ottoq_policy_param_catalog SELECT * FROM jsonb_populate_record(NULL::public.ottoq_policy_param_catalog, $row${"affects": "ottoq_evaluate_return_need -> ottoq_recall_decisions.implementation; every return-to-depot decision", "agent_max_drift_pct": null, "agent_max_value": null, "agent_min_value": null, "agent_writable": false, "default_value": 1, "description": "Which registered Recall Decision procedure decides (ottoq_recall_implementations.impl_id): 1 = naive_threshold_v1, the live ladder; 2 = fixed_window_dummy, the swap proof; 3 = interval_scheduled_v1 (0448), interval maintenance as scheduled work. 0542: 3 (interval_scheduled_v1) is RETIRED under CLAUDE.md rule 9 (it let a car work past its maintenance interval before recall), so the ceiling is 2 and the resolver refuses it in any run.", "max_exclusive": null, "max_value": 2, "min_exclusive": null, "min_value": 1, "param_key": "recall_implementation_id"}$row$::jsonb);
CREATE TYPE public.ottoq_decide_tick_result AS (tick_seq bigint, sim_clock timestamp with time zone, requests_built integer, enacted integer, overridden integer, deferred integer, errored integer, shield_disarmed integer, total_latency_ms integer);
CREATE TYPE public.ottoq_rule_result AS (passed boolean, reason text, severity_override text, payload jsonb, suggested_action text);

CREATE FUNCTION public.ottoq_certification_in_flight(p_x boolean) RETURNS integer LANGUAGE sql AS 'SELECT 0';

CREATE OR REPLACE FUNCTION public.ottoq_policy_get(p_sim_run_id uuid, p_param_key text, p_default numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE v numeric; v_depot uuid; v_seen text;
BEGIN
  SELECT param_value INTO v FROM ottoq_policy_params
   WHERE scope_type='run' AND scope_id=p_sim_run_id AND param_key=p_param_key;
  IF v IS NOT NULL THEN
    -- 0533 (G258): the read witness. A dial pair asks, after each arm, whether the arm read its own run-scoped value of
    -- the dial at all: a dial nothing reads at run scope cannot make two arms differ. One entry per run and key, in a
    -- transaction-local setting, so it costs nothing outside the run tier and leaves with the transaction.
    v_seen := COALESCE(current_setting('ottoq.run_scope_reads', true), '');
    IF strpos(v_seen, ',' || p_sim_run_id::text || ':' || p_param_key || ',') = 0 THEN
      PERFORM set_config('ottoq.run_scope_reads',
                         CASE WHEN v_seen = '' THEN ',' ELSE v_seen END || p_sim_run_id::text || ':' || p_param_key || ',', true);
    END IF;
    RETURN v;
  END IF;
  SELECT depot_id INTO v_depot FROM ottoq_sim_runs WHERE sim_run_id=p_sim_run_id;
  IF v_depot IS NOT NULL THEN
    SELECT param_value INTO v FROM ottoq_policy_params
     WHERE scope_type='depot' AND scope_id=v_depot AND param_key=p_param_key;
    IF v IS NOT NULL THEN RETURN v; END IF;
  END IF;
  -- global tier: sentinel, not NULL (scope_id is in the primary key)
  SELECT param_value INTO v FROM ottoq_policy_params
   WHERE scope_type='global' AND scope_id='00000000-0000-0000-0000-000000000000'::uuid
     AND param_key=p_param_key;
  RETURN COALESCE(v, p_default);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_tire_replacement_due(p_tread_mm numeric)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0842: a worn set: tread under 3.0 mm, the line at which the needs card grades the tires 'due'. Unknown tread is
  -- never due.
  SELECT COALESCE(p_tread_mm < 3.0, false)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_brake_renewal_due(p_brake_wear_pct numeric)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0870 (G556): brakes a technician renews on a maintenance visit: at or over 65% worn, the card's due_soon line (at 80%
  -- the brakes are the need themselves). Unknown wear is never due.
  SELECT COALESCE(p_brake_wear_pct >= 65, false)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_brake_job_minutes()
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0870 (G556): how long a technician takes to renew the brakes, pads on both axles, in the service bay with the tire
  -- robot's arms parked. ASSUMPTION, Chase's to set: 30 to 60 minutes an axle for a professional technician
  -- (https://engineerfix.com/how-long-does-it-take-to-change-brake-pads/, read 2026-12-06), so 60 to 120 for two; 90.
  SELECT 90::numeric
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_wheel_set_waits(p_vehicle_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0862 (rule 9): the car's tire replacement is due, its depot has wheel walls, and no set of its own is in a wall.
  -- Such a car is not sent to a service bay; it waits for its set, and it is not departure-clear (0845).
  SELECT COALESCE((
    SELECT public.ottoq_tire_replacement_due(p.tire_tread_mm)
       AND EXISTS (SELECT 1 FROM public.ottoq_wheel_walls w WHERE w.depot_id = v.home_depot_id)
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_wheel_sets s
                        WHERE s.vehicle_id = p.vehicle_id AND s.kind = 'new' AND s.state = 'in_wall')
      FROM public.vehicle_need_profile p JOIN public.vehicles v ON v.id = p.vehicle_id
     WHERE p.vehicle_id = p_vehicle_id), false)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_wheel_wall_admits(p_vehicle_id uuid, p_stall_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0862: false only for a bay whose wall does not hold the due car's set while another bay's wall does. An arm
  -- reaches only its own bay's walls.
  SELECT NOT EXISTS (
    SELECT 1 FROM public.ottoq_wheel_sets s JOIN public.vehicle_need_profile p ON p.vehicle_id = s.vehicle_id
     WHERE s.vehicle_id = p_vehicle_id AND s.kind = 'new' AND s.state = 'in_wall'
       AND s.wall_stall_id IS DISTINCT FROM p_stall_id
       AND public.ottoq_tire_replacement_due(p.tire_tread_mm))
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_effective_reserve_soc(p_vehicle_id uuid, p_as_of timestamp with time zone)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  SELECT GREATEST(
    COALESCE(
      (SELECT s.return_reserve_soc_pct FROM ottoq_fleet_operator_slas s
        WHERE s.fleet_operator_id = v.fleet_operator_id AND s.status='active'
          AND s.effective_from <= p_as_of
          AND (s.effective_until IS NULL OR s.effective_until > p_as_of)
        ORDER BY s.version DESC LIMIT 1),
      v.min_soc_threshold, 20),
    COALESCE(v.min_soc_threshold, 20)
  )
  FROM vehicles v WHERE v.id = p_vehicle_id;
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_add_fault_repair(p_sim_run_id uuid, p_depot_id uuid, p_vehicle_id uuid, p_clock timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0555 (G290, CLAUDE.md rule 9): a vehicle fault is service-bay work the car owes, and the card is where the depot keeps
-- what a car owes. Returns the visit that carries the repair, or NULL when the car has no open fault.
DECLARE
  v_cfg jsonb; v_exc jsonb; v_visit uuid; v_atoms jsonb; v_min int; v_atom jsonb; v_key text;
BEGIN
  SELECT config INTO v_cfg FROM public.vehicles WHERE id = p_vehicle_id;
  IF NOT public.ottoq_vehicle_fault_open(v_cfg) THEN RETURN NULL; END IF;
  v_exc := v_cfg->'exception';
  v_min := COALESCE((SELECT round(cp.est_min_default)::int FROM public.service_cadence_policy cp
                      WHERE cp.svc = 'fault_repair' AND cp.is_active LIMIT 1), 76);
  v_atom := jsonb_build_object(
    'svc', 'fault_repair', 'must_do', true, 'deferrable', false, 'est_min', v_min, 'status', 'pending',
    'concurrency', 'bay', 'requires_bay', 'service_bay', 'raised_in_depot', true,
    'fault_class', v_exc->>'fault_class', 'fault_severity', v_exc->>'severity',
    'immobilizing', COALESCE((v_exc->>'immobilizing')::boolean, false),
    'why', format('Vehicle fault %s (%s%s), raised %s. It is repaired in the service bay before anything else, and the '
                  || 'car does not leave until it is (CLAUDE.md rule 9).',
                  COALESCE(v_exc->>'fault_class', 'unclassified'), COALESCE(v_exc->>'severity', 'severity unknown'),
                  CASE WHEN COALESCE((v_exc->>'immobilizing')::boolean, false) THEN ', immobilizing' ELSE '' END,
                  COALESCE(v_exc->>'flagged_at', 'at an unknown time')));

  -- the newest open visit of the run: the one twin.ottoq_sim_advance_service_flow's bay exit reads and credits
  SELECT n.visit_id, n.atoms INTO v_visit, v_atoms
    FROM public.ottoq_visit_needs n
   WHERE n.vehicle_id = p_vehicle_id AND n.status IN ('open', 'in_progress')
     AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1;

  IF v_visit IS NOT NULL THEN
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(v_atoms, '[]'::jsonb)) a WHERE a->>'svc' = 'fault_repair') THEN
      -- one fault_repair per visit: an open one is made must-do, a done one from an earlier fault is reopened
      UPDATE public.ottoq_visit_needs n
         SET atoms = (SELECT jsonb_agg(CASE WHEN x.a->>'svc' = 'fault_repair'
                                            THEN (x.a - 'done_at' - 'closed_at' - 'started_at' - 'ends_at') || v_atom
                                            ELSE x.a END ORDER BY x.o)
                        FROM jsonb_array_elements(n.atoms) WITH ORDINALITY x(a, o))
       WHERE n.visit_id = v_visit;
    ELSE
      UPDATE public.ottoq_visit_needs n
         SET atoms = COALESCE(n.atoms, '[]'::jsonb) || jsonb_build_array(v_atom)
       WHERE n.visit_id = v_visit;
    END IF;
  ELSE
    v_key := p_vehicle_id::text || ':vf:' || to_char(p_clock AT TIME ZONE 'UTC', 'YYYYMMDDHH24MISS');
    INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                          atoms, status, source, meta)
    VALUES (p_vehicle_id, p_sim_run_id, p_depot_id, p_clock, v_key, 'F_vehicle_fault', 'tech_hold',
            jsonb_build_array(v_atom), 'open', 'vehicle_fault_repair',
            jsonb_build_object('generator', 'ottoq_add_fault_repair', 'fault_class', v_exc->>'fault_class'))
    ON CONFLICT (vehicle_id, visit_key, (COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)))
    DO UPDATE SET atoms = EXCLUDED.atoms, status = 'open', meta = EXCLUDED.meta
    RETURNING visit_id INTO v_visit;
  END IF;
  RETURN v_visit;
END
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_book_workflow_legs(p_sim_run_id uuid, p_vehicle_id uuid, p_depot_id uuid, p_clock timestamp with time zone, p_max_shift_min integer DEFAULT 240, p_shift_step_min integer DEFAULT 10, p_leg_types text[] DEFAULT NULL::text[], p_not_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_source text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_leg        RECORD;
  v_want_type  text;
  v_purpose    text;
  v_booking    uuid;
  v_from       timestamptz;
  v_to         timestamptz;
  v_dur        interval;
  v_shift_min  int;
  v_hold       jsonb;
  v_booked     int := 0;
  v_shifted    int := 0;
  v_failed     int := 0;
  v_skipped    int := 0;
  v_fault_wait int := 0;   -- 0558 (G292)
  v_detail     jsonb := '[]'::jsonb;
BEGIN
  FOR v_leg IN
    SELECT l.leg_id, l.seq, l.leg_type, l.planned_start_sim, l.planned_end_sim, l.itinerary_id
      FROM public.ottoq_itinerary_legs l
     WHERE l.sim_run_id = p_sim_run_id
       AND l.vehicle_id = p_vehicle_id
       AND l.status = 'planned'
       AND l.to_stall_id IS NULL
       AND l.planned_start_sim IS NOT NULL
       AND l.planned_end_sim   IS NOT NULL
       AND l.planned_end_sim   > p_clock
       AND (p_leg_types IS NULL OR l.leg_type = ANY (p_leg_types))
     ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id  /* 0130 */
  LOOP
    -- Which physical resource does this leg need?
    v_want_type := CASE v_leg.leg_type
      WHEN 'charge_dcfc' THEN 'dcfc'
      WHEN 'charge_l2'   THEN 'l2'
      WHEN 'wash'        THEN 'wash_bay'
      WHEN 'detail'      THEN 'wash_bay'   -- no detail_bay stalls are seeded; detail shares the wash lane
      WHEN 'service'     THEN 'service_bay'
      ELSE NULL
    END;

    -- 'stage' is a hold: temp vs perimeter is chosen by DURATION, not by type.
    IF v_leg.leg_type = 'stage' THEN
      v_hold := ottoq.ottoq_book_hold_stall(
        p_sim_run_id, p_depot_id, p_vehicle_id,
        GREATEST(v_leg.planned_start_sim, COALESCE(p_not_before, v_leg.planned_start_sim)),
        GREATEST(v_leg.planned_end_sim,
                 GREATEST(v_leg.planned_start_sim, COALESCE(p_not_before, v_leg.planned_start_sim))
                   + interval '1 minute'),
        NULL, v_leg.leg_id);
      IF COALESCE((v_hold->>'booked')::boolean, false) THEN
        UPDATE public.ottoq_itinerary_legs
           SET to_stall_id = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                               WHERE b.booking_id = (v_hold->>'booking_id')::uuid)
         WHERE leg_id = v_leg.leg_id;
        IF p_source IS NOT NULL THEN
          UPDATE public.ottoq_stall_bookings SET source = COALESCE(source, p_source)
           WHERE booking_id = (v_hold->>'booking_id')::uuid;
        END IF;
        v_booked := v_booked + 1;
        v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type,
                      'booked', true, 'class', v_hold->>'hold_class', 'tier', v_hold->>'tier_used');
      ELSE
        v_failed := v_failed + 1;
        v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type, 'booked', false);
      END IF;
      CONTINUE;
    END IF;

    -- Concurrent cabin work + movement legs ride another booking; no stall of their own.
    IF v_want_type IS NULL THEN
      v_skipped := v_skipped + 1;
      CONTINUE;
    END IF;

    -- 0558 (G292, CLAUDE.md rule 9): no charger is held for a car with an open vehicle fault. The emission gate refuses
    -- its charge until the repair is done (0557), so the charger would stand idle: on 0411's run an L2 stood idle from
    -- 6:20 AM for a car that could not charge. The leg stays unbooked; the next pass after the repair books it.
    IF v_leg.leg_type IN ('charge_dcfc','charge_l2')
       AND public.ottoq_vehicle_fault_open((SELECT vh.config FROM public.vehicles vh WHERE vh.id = p_vehicle_id)) THEN
      v_fault_wait := v_fault_wait + 1;
      v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type, 'booked', false,
                    'stall_type', v_want_type, 'reason', 'vehicle_fault_open');
      CONTINUE;
    END IF;

    -- 0863 (0862): no service bay is held for a car that waits for its wheel set. The leg stays unbooked; the next
    -- pass after its set is in a wall books it, in that wall's bay.
    IF v_leg.leg_type = 'service' AND public.ottoq_wheel_set_waits(p_vehicle_id) THEN
      v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type, 'booked', false,
                    'stall_type', v_want_type, 'reason', 'wheel_set_not_in_wall');
      CONTINUE;
    END IF;

    v_purpose := CASE v_leg.leg_type
      WHEN 'charge_dcfc' THEN 'charge_dcfc' WHEN 'charge_l2' THEN 'charge_l2'
      WHEN 'wash' THEN 'wash' WHEN 'detail' THEN 'detail' WHEN 'service' THEN 'service' END;

    v_dur      := GREATEST(v_leg.planned_end_sim - v_leg.planned_start_sim, interval '1 minute');
    v_shift_min := 0;
    v_booking  := NULL;

    -- Try the planned window; if contended, walk forward until something opens.
    -- p_not_before is the arrival floor: a bay is never held for a moment the vehicle
    -- cannot physically be standing in it.
    WHILE v_booking IS NULL AND v_shift_min <= p_max_shift_min LOOP
      v_from := GREATEST(v_leg.planned_start_sim, COALESCE(p_not_before, v_leg.planned_start_sim))
                  + make_interval(mins => v_shift_min);
      v_to   := v_from + v_dur;
      v_booking := ottoq.ottoq_find_and_book_stall(
        p_sim_run_id, p_depot_id, p_vehicle_id, v_purpose, v_from, v_to,
        v_want_type, NULL, NULL, v_leg.leg_id, 'otto_q', NULL);
      IF v_booking IS NULL THEN
        v_shift_min := v_shift_min + GREATEST(p_shift_step_min, 1);
      END IF;
    END LOOP;

    IF v_booking IS NOT NULL THEN
      UPDATE public.ottoq_itinerary_legs
         SET to_stall_id      = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                                  WHERE b.booking_id = v_booking),
             planned_start_sim = v_from,
             planned_end_sim   = v_to
       WHERE leg_id = v_leg.leg_id;
      IF p_source IS NOT NULL THEN
        UPDATE public.ottoq_stall_bookings SET source = COALESCE(source, p_source)
         WHERE booking_id = v_booking;
      END IF;
      v_booked := v_booked + 1;
      IF v_shift_min > 0 THEN v_shifted := v_shifted + 1; END IF;
      v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type,
                    'booked', true, 'stall_type', v_want_type, 'shifted_min', v_shift_min,
                    'from', v_from, 'to', v_to);
    ELSE
      v_failed := v_failed + 1;
      v_detail := v_detail || jsonb_build_object('seq', v_leg.seq, 'leg', v_leg.leg_type,
                    'booked', false, 'stall_type', v_want_type,
                    'reason', 'no capacity within ' || p_max_shift_min || ' min');
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'vehicle_id', p_vehicle_id, 'booked', v_booked, 'shifted', v_shifted,
    'unbookable', v_failed, 'rides_another_booking', v_skipped, 'waits_for_repair', v_fault_wait,
    'legs', v_detail);
END
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_derive_visit_needs(p_vehicle_id uuid, p_sim_run_id uuid, p_run uuid, p_clock timestamp with time zone, p_depot_id uuid, p_obs jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_soc numeric; v_target numeric; v_cycles int; v_m jsonb := '[]'::jsonb;
  v_depot uuid := p_depot_id; v_clock timestamptz := p_clock; v_run uuid := p_run; v_plan jsonb; v_visit text;
  v_precip_stress numeric := 0; v_boost numeric := 0;
  v_conf numeric;
  v_hour int; v_urgency text; v_due timestamptz; v_visit_target numeric;
  v_is_night boolean; v_night_start int; v_night_end int;
  v_fault boolean := false; v_ota boolean := false;
  v_band_lo numeric; v_band_hi numeric;
  v_sla_floor numeric; v_sim_day int;
  v_carry jsonb; v_carry_visit uuid; v_atom jsonb;
  v_archetype text;
  v_wear RECORD; v_soil numeric := 0; v_cap numeric; v_inlet_kw numeric; v_soh numeric;
  v_curve numeric; v_svcspd numeric; v_pm_int numeric; v_calib_int numeric; v_washcad int;
  v_wash_min int; v_deep_min int; v_pm_min int; v_calib_min int; v_charge_min int := 0;
  v_last_wash timestamptz; v_wash_int numeric; v_wash_ratio numeric; v_wash_overdue boolean := false;
  v_cabin_cond text; v_deep_clean_due boolean := false;
  v_rf_id uuid; v_rf_kind text; v_rf_status text; v_rf_visit text;
  v_rf_svc text; v_rf_min int;
  v_visit_id uuid; v_rf_prev_visit_id uuid; v_this_visit_id uuid;
  v_rf_place boolean := false; v_rf_retire boolean := false;
  v_pm_due boolean := false; v_calib_due boolean := false;   --: 0715
  v_tread numeric; v_rot_last timestamptz; v_rot_ratio numeric;              -- 0842
  v_tire_replace boolean := false; v_tire_rotate boolean := false;          -- 0842
  v_observer  text := COALESCE(p_obs->>'observer',  'unknown');
  v_generator text := COALESCE(p_obs->>'generator', 'v5_state');
BEGIN
  IF p_obs IS NULL OR jsonb_typeof(p_obs) <> 'object' THEN
    RAISE EXCEPTION 'ottoq_derive_visit_needs: observations are required (got %)', COALESCE(jsonb_typeof(p_obs),'NULL')
      USING ERRCODE = 'P0001';
  END IF;

  -- ===== ASSET STATE =====
  SELECT current_soc, public.ottoq_effective_target_soc_at(p_vehicle_id, v_clock) /* 0539: the owner's, not the last plan's stamp */, COALESCE((config->>'cycles_since_wash')::int,0),
         battery_capacity_kwh, inlet_max_kw,
         (config->>'battery_soh_pct')::numeric, (config->>'charge_curve_scalar')::numeric,
         (config->>'service_speed_scalar')::numeric, (config->>'pm_interval_km')::numeric,
         (config->>'calib_interval_h')::numeric, (config->>'wash_cadence_cycles')::int
    INTO v_soc, v_target, v_cycles,
         v_cap, v_inlet_kw, v_soh, v_curve, v_svcspd, v_pm_int, v_calib_int, v_washcad
    FROM public.vehicles WHERE id = p_vehicle_id;
  IF v_soc IS NULL THEN RETURN NULL; END IF;
  SELECT w.soil_index,
         w.drive_km_total    - COALESCE(w.km_at_last_pm,0)             AS km_since_pm,
         w.drive_hours_total - COALESCE(w.hours_at_last_calibration,0) AS h_since_calib
    INTO v_wear FROM public.ottoq_vehicle_wear w
   WHERE w.vehicle_id = p_vehicle_id AND (p_sim_run_id IS NULL OR w.sim_run_id = p_sim_run_id)
   ORDER BY w.updated_at DESC LIMIT 1;
  -- an OBSERVED soil reading outranks modelled wear; the twin observer never sets it
  v_soil := COALESCE((p_obs->>'soil_index')::numeric, v_wear.soil_index, 0);

  SELECT p.last_wash_at, p.wash_interval_h, p.cabin_condition
    INTO v_last_wash, v_wash_int, v_cabin_cond
    FROM public.vehicle_need_profile p
   WHERE p.vehicle_id = p_vehicle_id;

  v_plan  := public.ottoq_feed_plan('service_manifest');
  v_visit := p_vehicle_id::text || ':' || to_char(v_clock, 'YYYYMMDDHH24MISS');
  v_sim_day := (v_clock::date - DATE '2020-01-01');

  -- ===== OBSERVATIONS (environment) =====
  v_precip_stress := COALESCE((p_obs->>'precip_stress')::numeric, 0);
  v_boost         := COALESCE((p_obs->>'wet_boost')::numeric, 0);

  -- ===== POLICY =====
  v_band_lo := COALESCE((v_plan->>'confirm_band_lo')::numeric, 0.40);
  v_band_hi := COALESCE((v_plan->>'confirm_band_hi')::numeric, 0.75);

  -- ===== URGENCY: a fault holds the car; otherwise the observed intent, else standard =====
  v_fault := COALESCE((p_obs->>'fault')::boolean, false);
  v_hour  := EXTRACT(HOUR FROM (v_clock AT TIME ZONE 'America/Chicago'))::int;
  IF v_fault THEN
    v_urgency := 'tech_hold';
  ELSE
    v_urgency := COALESCE(p_obs->>'urgency_intent', 'standard');
  END IF;
  v_due := CASE v_urgency
    WHEN 'immediate_dispatch' THEN v_clock + interval '45 minutes'
    WHEN 'overnight_hold' THEN
      (((v_clock AT TIME ZONE 'America/Chicago')::date
        + CASE WHEN v_hour >= 4 THEN 1 ELSE 0 END) + time '07:00') AT TIME ZONE 'America/Chicago'
    ELSE NULL END;
  BEGIN
    SELECT min_soc_at_deployment_pct INTO v_sla_floor
      FROM public.ottoq_get_active_sla((SELECT fleet_operator_id FROM public.vehicles WHERE id = p_vehicle_id));
  EXCEPTION WHEN OTHERS THEN v_sla_floor := NULL; END;
  v_sla_floor := COALESCE(v_sla_floor, 80);
  -- 0539 (CLAUDE.md rule 9): every visit charges the car to its target, whatever the urgency. An immediate dispatch
  -- keeps its 45-minute due time. It was also charged less, to the SLA floor + 5 (85), which no owner asked for.
  v_visit_target := v_target;

  -- ===== DURATIONS: nominal x observed variability x the vehicle's service-speed scalar =====
  v_wash_min  := GREATEST(8, LEAST(10, round(9 * COALESCE((p_obs->>'deal_wash_time')::numeric, 1.0) * COALESCE(v_svcspd,1))))::int;
  v_deep_min  := GREATEST(12, round(20 * COALESCE((p_obs->>'deal_detail_time')::numeric, 1.0) * COALESCE(v_svcspd,1)))::int;
  v_pm_min    := GREATEST(20, round(40 * COALESCE((p_obs->>'deal_maintenance_time')::numeric, 1.0) * COALESCE(v_svcspd,1)))::int;
  v_calib_min := GREATEST(30, round(60 * COALESCE(v_svcspd,1)))::int;  -- 0573: 60 min typical (30-120), public static calibration times
  IF v_soc < v_visit_target - 1 THEN
    v_charge_min := GREATEST(8, round(COALESCE(
      public.ottoq_estimate_charge_minutes(v_soc, v_visit_target, 150, COALESCE(v_inlet_kw,150),
                                    COALESCE(v_cap,75), 25, COALESCE(v_soh,95),
                                    GREATEST(0.2, COALESCE((p_obs->>'charge_rate_mult')::numeric, 1.0)
                                                  / GREATEST(0.2, COALESCE(v_curve,1.0)))), 25)))::int;
  END IF;

  -- ===== ATOMS =====
  IF v_soc < v_visit_target - 1 THEN
    v_m := v_m || jsonb_build_object('svc','charge','must_do',true,'deferrable',false,
      'target_soc',v_visit_target,'est_min',v_charge_min,'concurrency','anchor');
  END IF;
  v_m := v_m || jsonb_build_object('svc','readiness_check','must_do',true,'deferrable',false,
      'est_min',3,'concurrency','gate','predecessors',jsonb_build_array('*'));
  v_night_start := COALESCE((v_plan->>'night_start_hour')::int, 20);
  v_night_end   := COALESCE((v_plan->>'night_end_hour')::int, 6);
  v_is_night    := (v_hour >= v_night_start OR v_hour < v_night_end);

  IF COALESCE((p_obs->>'interior_inspection')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','interior_inspection','must_do',true,'deferrable',false,
      'est_min', COALESCE((p_obs->>'interior_inspection_min')::int, 3),
      'concurrency','cabin','at_charge_stall',true);
  END IF;

  IF COALESCE((p_obs->>'interior_tidy')::boolean, false) THEN
    v_conf := COALESCE((p_obs->>'interior_tidy_confidence')::numeric, 1.0);
    v_m := v_m || jsonb_build_object('svc','interior_tidy','must_do',true,'deferrable',false,
      'est_min', COALESCE((p_obs->>'interior_tidy_min')::int, 4),
      'concurrency','cabin','confidence',v_conf,
      'confirm_required', v_conf BETWEEN v_band_lo AND v_band_hi);
  END IF;
  IF COALESCE((p_obs->>'item_retrieval')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','item_retrieval','must_do',true,'deferrable',false,
      'est_min',4,'concurrency','cabin','confidence',1.0,'confirm_required',false);
  END IF;
  IF COALESCE((p_obs->>'sensor_clean')::boolean, false) THEN
    v_conf := COALESCE((p_obs->>'sensor_clean_confidence')::numeric, 1.0);
    v_m := v_m || jsonb_build_object('svc','sensor_clean','must_do',true,'deferrable',false,
      'est_min',5,'concurrency','exterior','confidence',v_conf,
      'confirm_required', v_conf BETWEEN v_band_lo AND v_band_hi);
  END IF;
  IF COALESCE((p_obs->>'remote_diagnostics')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','remote_diagnostics','must_do',true,'deferrable',true,
      'est_min',5,'concurrency','digital');
  END IF;
  v_ota := COALESCE((p_obs->>'ota_pending')::boolean, false);
  IF v_ota THEN
    v_m := v_m || jsonb_build_object('svc','software_update','must_do',true,'deferrable',true,
      'est_min', COALESCE((p_obs->>'ota_min')::int, 30),
      'concurrency','digital','blocks_dispatch_while_running',true);
  END IF;
  -- 0695: data offload, the robotaxi catalog's (CLAUDE.md 2.4). The car's logged data comes off over a wired uplink at
  -- a charger or a service bay, sized by the hours of driving the observation says it carries (1 TB an hour kept, 10
  -- Gbps per uplink: docs/DATA_OFFLOAD.md), between 10 and 40 minutes. Raised on a visit that charges, so the car
  -- stands on a charger anyway; a visit with no charge leaves the hours for the next one.
  IF COALESCE((p_obs->>'data_offload_hours')::numeric, 0) > 0 AND v_soc < v_visit_target - 1 THEN
    v_m := v_m || jsonb_build_object('svc','data_offload','must_do',true,'deferrable',false,
      'est_min', GREATEST(10, LEAST(40, ceil((p_obs->>'data_offload_hours')::numeric * 60.0 / 4.5)))::int,
      'concurrency','digital','needs_uplink',true,
      'hours_out', round((p_obs->>'data_offload_hours')::numeric, 2));
  END IF;
  -- a soiled/biohazard cabin is must-clean on THIS arrival (state), else the observed cadence draw (deferrable)
  v_deep_clean_due := COALESCE(v_cabin_cond IN ('soiled','biohazard'), false);
  IF v_deep_clean_due OR COALESCE((p_obs->>'deep_clean_drawn')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','interior_deep_clean',
      'must_do', true, 'deferrable', NOT v_deep_clean_due,
      'est_min',v_deep_min,'concurrency','bay','requires_bay','detail','carryover_eligible',true);
  END IF;

  -- exterior wash: hours-clock overdue (0082/0085), night rotation, soil override, cycles backstop. No draw.
  v_wash_ratio := CASE WHEN v_last_wash IS NULL OR COALESCE(v_wash_int,0) <= 0
                       THEN NULL
                       ELSE EXTRACT(EPOCH FROM (v_clock - v_last_wash)) / 3600.0 / v_wash_int END;
  v_wash_overdue := COALESCE(v_wash_ratio, 0) >= COALESCE(
                      (SELECT c.overdue_ratio FROM public.service_cadence_policy c
                        WHERE c.svc = 'exterior_wash' AND c.is_active), 1.25);
  IF (v_is_night
       AND COALESCE((SELECT (config->>'wash_group')::int FROM public.vehicles WHERE id = p_vehicle_id),
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3)) = (v_sim_day % 3))
     OR v_soil >= COALESCE((v_plan->>'wash_soil_override')::numeric, 0.75)
     OR v_cycles >= COALESCE((v_plan->>'wash_backstop_cycles')::int, 9)
     OR v_wash_overdue THEN
    v_m := v_m || jsonb_build_object('svc','exterior_wash',
      'must_do', true, 'deferrable', NOT v_wash_overdue,
      'est_min',v_wash_min,'concurrency','bay','requires_bay','wash_bay','carryover_eligible',true);
  END IF;

  -- rider-flagged cleaning (0018/0019/0020): read the lifecycle, shape the atom, consume after the row exists
  IF v_run IS NOT NULL THEN
    SELECT f.flag_id, f.flag_kind, f.status, f.recalled_visit_key, f.recalled_visit_id
      INTO v_rf_id, v_rf_kind, v_rf_status, v_rf_visit, v_rf_prev_visit_id
      FROM public.ottoq_rider_cleaning_flags f
     WHERE f.sim_run_id = v_run AND f.vehicle_id = p_vehicle_id
       AND f.status IN ('pending','recalled')
       AND f.raised_at_sim_clock <= v_clock;

    IF v_rf_id IS NOT NULL THEN
      IF v_rf_kind = 'exterior' THEN
        v_rf_svc := 'exterior_wash'; v_rf_min := v_wash_min;
      ELSE
        v_rf_svc := 'interior_deep_clean'; v_rf_min := v_deep_min;
      END IF;

      SELECT n.visit_id INTO v_this_visit_id
        FROM public.ottoq_visit_needs n
       WHERE n.vehicle_id = p_vehicle_id
         AND n.visit_key  = v_visit
         AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
           = COALESCE(v_run,        '00000000-0000-0000-0000-000000000000'::uuid);

      IF v_rf_status = 'recalled'
         AND v_rf_prev_visit_id IS NOT NULL
         AND v_rf_prev_visit_id IS DISTINCT FROM v_this_visit_id THEN
        v_rf_retire := true;
        v_rf_status := 'served';
      ELSE
        v_rf_place  := true;
        v_rf_status := 'recalled';
      END IF;
    END IF;

    IF v_rf_place THEN
      IF EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_rf_svc) THEN
        SELECT jsonb_agg(CASE WHEN a->>'svc' = v_rf_svc
                              THEN a || jsonb_build_object('must_do', true, 'deferrable', false,
                                     'carryover_eligible', false,
                                     'rider_flagged', true,
                                     'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
                                     'return_trigger', 'rider_flag_cleaning')
                              ELSE a END)
          INTO v_m FROM jsonb_array_elements(v_m) a;
      ELSE
        v_m := v_m || jsonb_build_object(
          'svc', v_rf_svc, 'must_do', true, 'deferrable', false,
          'est_min', v_rf_min, 'concurrency', 'bay',
          'requires_bay', CASE WHEN v_rf_svc = 'exterior_wash' THEN 'wash_bay' ELSE 'detail' END,
          'carryover_eligible', false,
          'rider_flagged', true,
          'rider_flag_kind', COALESCE(v_rf_kind,'interior'),
          'return_trigger', 'rider_flag_cleaning',
          'why', 'Rider-reported ' || COALESCE(v_rf_kind,'interior')
                 || ' cleanliness issue; vehicle was recalled for this.');
      END IF;
    END IF;
  END IF;

  IF v_is_night AND COALESCE((p_obs->>'perimeter_walkaround')::boolean, false) THEN
    v_m := v_m || (jsonb_build_object('svc','perimeter_walkaround','must_do',true,'deferrable',false,
      'est_min', COALESCE((p_obs->>'perimeter_walkaround_min')::int, 12),
      'concurrency','exterior','at_perimeter',true)
      -- 0851: with the arrival inspection arch, its cameras do the walkaround as the car drives through the gate: a
      -- machine's step (digital: no technician from the pool), about 30 seconds (ASSUMPTION), still required
      || CASE WHEN public.ottoq_arrival_arch(COALESCE(p_sim_run_id, v_run))
              THEN jsonb_build_object('concurrency','digital','est_min',0.5,'performed_by','arrival_arch')
              ELSE '{}'::jsonb END);
  END IF;
  IF COALESCE((p_obs->>'sensor_calibration')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','sensor_calibration','must_do',true,'deferrable',true,
      'est_min',v_calib_min,'slot','dedicated_service','concurrency','bay','requires_bay','service_bay',
      'predecessors',jsonb_build_array('exterior_wash'),'carryover_eligible',true);
  END IF;
  IF COALESCE((p_obs->>'mechanical_pm')::boolean, false) THEN
    v_m := v_m || jsonb_build_object('svc','mechanical_pm','must_do',true,'deferrable',true,
      'est_min',v_pm_min,'concurrency','bay','requires_bay','service_bay','carryover_eligible',true);
  END IF;
  /* 0715 (G218, CLAUDE.md rule 9): preventive maintenance and calibration are finished before a car leaves. An
     interval that is due puts its work on this visit, required, whatever the observer drew and whatever brought
     the car in. The due test is the recall's own (ottoq_recall_naive_threshold_v1) on the wear read above. It
     replaces 0448's block, which keyed on a trigger (service_interval_overdue) no live recall emits since 0542. */
  v_pm_due    := COALESCE(v_wear.km_since_pm, 0)
                 >= COALESCE(v_pm_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'pm_interval_km', 8000));
  v_calib_due := COALESCE(v_wear.h_since_calib, 0)
                 >= COALESCE(v_calib_int, public.ottoq_policy_get(COALESCE(p_sim_run_id, v_run), 'calib_interval_h', 250));
  IF v_calib_due AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'sensor_calibration') THEN
    v_m := v_m || jsonb_build_object('svc','sensor_calibration','must_do',true,'deferrable',false,
      'est_min',v_calib_min,'slot','dedicated_service','concurrency','bay','requires_bay','service_bay',
      'predecessors',jsonb_build_array('exterior_wash'),'carryover_eligible',false);
  END IF;
  IF v_pm_due AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'mechanical_pm') THEN
    v_m := v_m || jsonb_build_object('svc','mechanical_pm','must_do',true,'deferrable',false,
      'est_min',v_pm_min,'concurrency','bay','requires_bay','service_bay','carryover_eligible',false);
  END IF;
  IF v_pm_due OR v_calib_due THEN
    SELECT jsonb_agg(CASE WHEN (a->>'svc' = 'mechanical_pm' AND v_pm_due)
                            OR (a->>'svc' = 'sensor_calibration' AND v_calib_due)
                          THEN a || jsonb_build_object('must_do', true, 'deferrable', false,
                                 'carryover_eligible', false, 'interval_due', true)
                          ELSE a END ORDER BY o)
      INTO v_m FROM jsonb_array_elements(v_m) WITH ORDINALITY AS t(a, o);
  END IF;
  /* 0842 (Chase, 2026-11-17): the service bays' tire robot does two jobs, a worn set of tires and the quarterly
     rotation. Both are read from the car's own profile, so each is required on this visit whatever the observer drew
     (0715's rule). A worn set (tread under 3.0 mm, the needs card's own 'due') is replaced, and a car whose tires are
     replaced is not also rotated. A rotation is due a quarter after the last one; one due within 14 days rides along
     when the car is going to the service bay for other required work. A flat is not this robot's work: it comes in on
     a tow truck and is changed where it is parked. */
  SELECT p.tire_tread_mm, p.last_tire_rotation_at INTO v_tread, v_rot_last
    FROM public.vehicle_need_profile p WHERE p.vehicle_id = p_vehicle_id;
  v_rot_ratio    := public.ottoq_tire_rotation_ratio(v_rot_last, v_clock);
  v_tire_replace := public.ottoq_tire_replacement_due(v_tread);
  v_tire_rotate  := NOT v_tire_replace
                    AND (COALESCE(v_rot_ratio, 0) >= 1
                         OR (COALESCE(v_rot_ratio, 0) >= 1 - 14 * 24 / public.ottoq_tire_rotation_interval_h()
                             AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e
                                          WHERE e->>'requires_bay' = 'service_bay'
                                            AND COALESCE((e->>'must_do')::boolean, false))));
  IF v_tire_replace AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'tire_replacement') THEN
    v_m := v_m || jsonb_build_object('svc','tire_replacement','must_do',true,'deferrable',false,
      'est_min',public.ottoq_tire_job_minutes('tire_replacement'),'concurrency','bay','requires_bay','service_bay',
      'carryover_eligible',false,'tread_mm',v_tread);
  END IF;
  IF v_tire_rotate AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'tire_rotation') THEN
    v_m := v_m || jsonb_build_object('svc','tire_rotation','must_do',true,'deferrable',false,
      'est_min',public.ottoq_tire_job_minutes('tire_rotation'),'concurrency','bay','requires_bay','service_bay',
      'carryover_eligible',false,'rotation_ratio',v_rot_ratio,'ridealong',COALESCE(v_rot_ratio, 0) < 1);
  END IF;
  IF COALESCE((p_obs->>'cosmetic_repair')::boolean, false) THEN
    v_conf := COALESCE((p_obs->>'cosmetic_confidence')::numeric, 1.0);
    v_m := v_m || jsonb_build_object('svc','cosmetic_repair','must_do',true,'deferrable',true,
      'est_min',60,'disposition','offline_candidate','concurrency','bay','requires_bay','service_bay',
      'confidence',v_conf,'confirm_required', v_conf BETWEEN v_band_lo AND v_band_hi,
      'carryover_eligible',true);
  END IF;
  IF v_fault THEN
    v_m := v_m || jsonb_build_object('svc','fault_repair','must_do',true,'deferrable',false,
      'est_min', COALESCE((p_obs->>'fault_repair_min')::int, 60),
      'concurrency','bay','requires_bay','service_bay','requires_tech_greenlight',true);
  END IF;

  -- ===== CARRYOVER (0193 scope: the caller's run id, verbatim; see header, RECORDED) =====
  SELECT visit_id, atoms INTO v_carry_visit, v_carry
    FROM public.ottoq_visit_needs
   WHERE vehicle_id = p_vehicle_id AND status = 'carried_over' AND COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY created_at DESC LIMIT 1;
  IF v_carry IS NOT NULL THEN
    FOR v_atom IN SELECT * FROM jsonb_array_elements(v_carry) LOOP
      IF COALESCE((v_atom->>'carryover_eligible')::boolean, false)
         AND NOT COALESCE((v_atom->>'done')::boolean, false)
         AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_atom->>'svc') THEN
        v_m := v_m || (v_atom || jsonb_build_object('carried',true));
      END IF;
    END LOOP;
    UPDATE public.ottoq_visit_needs SET status = 'complete',
           meta = COALESCE(meta,'{}'::jsonb) || jsonb_build_object('carryover_consumed_by', v_visit)
     WHERE visit_id = v_carry_visit;
  END IF;

  -- 0698 (G413, CLAUDE.md rule 9): the supersede below closes every open visit of the car, and the new visit must not
  -- lose what they still owe. Every required atom an open or in-progress visit of the car on THIS run has not done or
  -- cancelled comes onto the new visit as it stood (carried, with the old visit's key), unless the new visit already
  -- has that service. Not the charge or the readiness check (set afresh here from the car as it is now), not an atom
  -- the guard tagged as not required (no executor: it would hold the car forever), not another run's. Ordered by the
  -- old visits' sim-clock arrival, then key, then atom order, so a pair's arms carry the same atoms the same way.
  FOR v_atom IN
    SELECT x.a || jsonb_build_object('carried', true, 'carried_from_visit', o.visit_key)
      FROM public.ottoq_visit_needs o
     CROSS JOIN LATERAL jsonb_array_elements(o.atoms) WITH ORDINALITY AS x(a, k)
     WHERE o.vehicle_id = p_vehicle_id AND o.status IN ('open','in_progress')
       AND COALESCE(o.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         -- 0841 (G552, rule 9): a caller that passes no run id (the wash triage) still carries what this run's
         -- visits owe: the run is the one the new visit's row is written under
         = COALESCE(p_sim_run_id, v_run, '00000000-0000-0000-0000-000000000000'::uuid)
       -- 0868 (G566): and an atom under way with a planned end, required or not: it is work being done now, and it
       -- ends on its own at its planned end
       AND (COALESCE((x.a->>'must_do')::boolean, false)
            OR (x.a->>'status' = 'in_progress' AND x.a ? 'ends_at'))
       AND COALESCE(x.a->>'status', 'pending') NOT IN ('done', 'cancelled')
       AND COALESCE(x.a->>'svc', '') NOT IN ('charge', 'readiness_check', '')
     ORDER BY o.arrived_at, o.visit_key, x.k
  LOOP
    IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = v_atom->>'svc') THEN
      v_m := v_m || v_atom;
    -- 0868 (G566): work under way takes the place of the new visit's own atom of its service, in that atom's place.
    -- Dropped for a pending copy, an arm's clean stayed in progress on the superseded visit: the post's hold (0760)
    -- reads open visits only, so the car left mid-clean, the starter (0867) saw an empty cabin and sent a technician
    -- in, and the clean was owed again from the start. It keeps what it was (performer, post, planned end, leg), and
    -- it is required if either was.
    ELSIF v_atom->>'status' = 'in_progress' AND v_atom ? 'ends_at'
          AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e
                           WHERE e->>'svc' = v_atom->>'svc' AND e->>'status' = 'in_progress') THEN
      v_m := (SELECT jsonb_agg(CASE WHEN z.k = f.k0
                                    THEN v_atom || CASE WHEN COALESCE((z.e->>'must_do')::boolean, false)
                                                        THEN jsonb_build_object('must_do', true) ELSE '{}'::jsonb END
                                    ELSE z.e END ORDER BY z.k)
                FROM jsonb_array_elements(v_m) WITH ORDINALITY AS z(e, k)
               CROSS JOIN (SELECT min(y.k) AS k0 FROM jsonb_array_elements(v_m) WITH ORDINALITY AS y(e, k)
                            WHERE y.e->>'svc' = v_atom->>'svc') f
               WHERE z.e->>'svc' IS DISTINCT FROM v_atom->>'svc' OR z.k = f.k0);
    END IF;
  END LOOP;

  v_archetype := CASE
    WHEN v_fault THEN 'E_tech_hold_fault'
    WHEN v_rf_id IS NOT NULL AND v_rf_status = 'recalled' THEN 'R_rider_flag_cleaning'
    WHEN v_ota THEN 'J_ota_wave'
    WHEN v_urgency = 'overnight_hold' THEN 'C_overnight'
    WHEN NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'charge') THEN 'M_pass_through_or_P_triage'
    WHEN v_urgency = 'immediate_dispatch'
         AND EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'interior_tidy') THEN 'A_charge_clean_go'
    WHEN v_urgency = 'immediate_dispatch' THEN 'D_charge_and_go'
    WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(v_m) e WHERE e->>'svc' = 'mechanical_pm') THEN 'B_full_service'
    ELSE 'std_mixed' END;

  -- ===== THE LEDGER ROW (unscoped supersede verbatim; see header, RECORDED) =====
  UPDATE public.ottoq_visit_needs SET status = 'superseded'
   WHERE vehicle_id = p_vehicle_id AND status IN ('open','in_progress');
  INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key,
                                 archetype, urgency, dispatch_due_at, target_soc, atoms, meta)
  VALUES (p_vehicle_id, v_run, v_depot, v_clock, v_visit,
          v_archetype, v_urgency, v_due, v_visit_target, ottoq.ottoq_atoms_guard(v_m),
          jsonb_build_object('plan', CASE WHEN v_plan IS NULL THEN 'legacy' ELSE 'service_manifest.v1' END,
                             'crn', v_run IS NOT NULL, 'precip_stress', round(v_precip_stress,3),
                             'wet_boost', round(v_boost,3), 'soc_at_arrival', v_soc,
                             'sla_floor', v_sla_floor, 'generator', v_generator,
                             'rider_flagged', (v_rf_id IS NOT NULL AND v_rf_status = 'recalled'),
                             'rider_flag_kind', v_rf_kind,
                             'observer', v_observer))
  ON CONFLICT (vehicle_id, visit_key, (COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)))
  DO UPDATE
    SET atoms = EXCLUDED.atoms, urgency = EXCLUDED.urgency, archetype = EXCLUDED.archetype,
        dispatch_due_at = EXCLUDED.dispatch_due_at, target_soc = EXCLUDED.target_soc,
        meta = EXCLUDED.meta, status = 'open'
  RETURNING visit_id INTO v_visit_id;

  IF v_rf_id IS NOT NULL AND v_visit_id IS NOT NULL THEN
    IF v_rf_retire THEN
      UPDATE public.ottoq_rider_cleaning_flags
         SET status = 'served', served_at_sim_clock = COALESCE(served_at_sim_clock, v_clock)
       WHERE flag_id = v_rf_id;
    ELSIF v_rf_place THEN
      UPDATE public.ottoq_rider_cleaning_flags
         SET status                = 'recalled',
             recalled_at_sim_clock = COALESCE(recalled_at_sim_clock, v_clock),
             recalled_visit_key    = v_visit,
             recalled_visit_id     = v_visit_id
       WHERE flag_id = v_rf_id;
    END IF;
  END IF;

  UPDATE public.vehicles SET config = jsonb_set(
      jsonb_set(COALESCE(config,'{}'::jsonb), '{service_manifest}', v_m),
      '{service_manifest_meta}', jsonb_build_object(
        'visit', v_visit,
        'visit_id', v_visit_id,
        'plan', CASE WHEN v_plan IS NULL THEN 'legacy' ELSE 'service_manifest.v1' END,
        'crn', v_run IS NOT NULL,
        'precip_stress', round(v_precip_stress, 3),
        'wet_boost', round(v_boost, 3),
        'urgency', v_urgency,
        'rider_flagged', (v_rf_id IS NOT NULL AND v_rf_status = 'recalled'),
        'generator', v_generator,
        'observer', v_observer))
   WHERE id = p_vehicle_id;
  RETURN v_m;
END;
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_place_unplaced_vehicles(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone, p_max integer DEFAULT 60)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_rec RECORD; v_disp jsonb; v_hold jsonb; v_stall uuid;
  v_from timestamptz; v_until timestamptz;
  v_placed int := 0; v_failed int := 0; v_workflows int := 0; v_wf jsonb;
BEGIN
  FOR v_rec IN
    SELECT v.id, v.current_state::text AS st
      FROM public.vehicles v
     WHERE v.home_depot_id = p_depot_id
       AND v.category = 'autonomous'
       AND v.current_stall_id IS NULL
       AND v.current_state::text IN (
             'arrived_at_gate','staged_awaiting_service','staged_for_departure',
             'charge_complete_holding','service_complete_holding')
     ORDER BY v.id
     LIMIT GREATEST(p_max, 1)
  LOOP
    v_disp := ottoq.ottoq_arrival_disposition(p_sim_run_id, p_depot_id, v_rec.id, p_clock);

    -- A 'redeploy' verdict for a vehicle still physically here means "ready, waiting
    -- for a slot". Hold it briefly rather than leaving it nowhere.
    IF (v_disp->>'action') = 'redeploy' THEN
      v_from  := p_clock;
      v_until := p_clock + interval '20 minutes';
    ELSE
      v_from  := COALESCE((v_disp->>'stage_from')::timestamptz, p_clock);
      v_until := COALESCE((v_disp->>'stage_until')::timestamptz, p_clock + interval '30 minutes');
    END IF;

    v_hold := ottoq.ottoq_book_hold_stall(p_sim_run_id, p_depot_id, v_rec.id, v_from, v_until);

    IF COALESCE((v_hold->>'booked')::boolean, false) THEN
      SELECT b.stall_id INTO v_stall FROM public.ottoq_stall_bookings b
       WHERE b.booking_id = (v_hold->>'booking_id')::uuid;
      IF v_stall IS NOT NULL
         AND public.ottoq_reserve_stall(v_stall, v_rec.id, p_clock, 1800) THEN
        -- keep departure intent intact; only give it somewhere to be
        -- A CAR ON THE ARM IS NOT UNPLACED, IT IS BUSY. This function exists to
        -- tidy up vehicles with no stall; a mated car has one and is mid-cycle.
        -- Counted as failed, not placed, so the tally stays honest and the car is
        -- picked up on a later pass once the arm is clear.
        IF twin.ottoq_arm_refuse_move(v_rec.id, 'place_unplaced_vehicles',
                                      v_stall, p_sim_run_id, p_clock) THEN
          v_failed := v_failed + 1;
          -- 0471 (G203): the car stays on the arm, so neither the hold nor the reservation just taken will be used.
          UPDATE public.ottoq_stall_bookings
             SET state = 'released', released_at = p_clock, release_reason = 'move_refused_on_arm'
           WHERE booking_id = (v_hold->>'booking_id')::uuid AND state = 'held';
          UPDATE public.stalls
             SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
           WHERE id = v_stall AND reserved_by = v_rec.id AND current_vehicle_id IS NULL;
        ELSE
          UPDATE public.vehicles
             SET current_stall_id = v_stall, last_state_change = p_clock
           WHERE id = v_rec.id;
          UPDATE public.stalls SET current_vehicle_id = v_rec.id, status = 'occupied'
           WHERE id = v_stall;
          v_placed := v_placed + 1;
        END IF;
      ELSE
        v_failed := v_failed + 1;
        -- 0471 (G203): the reserve was refused (another car holds the pointer), so the hold is released now.
        UPDATE public.ottoq_stall_bookings
           SET state = 'released', released_at = p_clock, release_reason = 'reserve_refused_place_unplaced'
         WHERE booking_id = (v_hold->>'booking_id')::uuid AND state = 'held';
      END IF;
    ELSE
      v_failed := v_failed + 1;
    END IF;
  END LOOP;

  FOR v_rec IN
    SELECT DISTINCT l.vehicle_id AS id
      FROM public.ottoq_itinerary_legs l
      JOIN public.vehicles v ON v.id = l.vehicle_id
     WHERE l.sim_run_id = p_sim_run_id
       AND l.status = 'planned'
       AND l.to_stall_id IS NULL
       AND l.planned_end_sim > p_clock
       AND v.home_depot_id = p_depot_id
     ORDER BY 1   /* 0054: run-stable order before LIMIT */
     LIMIT GREATEST(p_max, 1)
  LOOP
    BEGIN
      v_wf := ottoq.ottoq_book_workflow(p_sim_run_id, v_rec.id, p_depot_id, p_clock);
      v_workflows := v_workflows + COALESCE((v_wf->>'booked')::int, 0);
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  RETURN jsonb_build_object('placed', v_placed, 'unplaceable', v_failed,
                            'workflow_legs_booked', v_workflows);
END
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_rider_flag_indepot_sweep(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_rec RECORD;
  v_n int := 0; v_opened int := 0; v_appended int := 0;
  v_svc text; v_min int; v_bay text; v_stall_type text;
  v_visit_id uuid; v_visit_key text; v_atoms jsonb; v_has boolean;
  v_atom jsonb; v_holding boolean;
BEGIN
  IF p_sim_run_id IS NULL OR p_depot_id IS NULL OR p_clock IS NULL THEN RETURN 0; END IF;

  FOR v_rec IN
    SELECT f.flag_id, f.vehicle_id, f.flag_kind, f.raised_at_sim_clock,
           v.current_state::text AS vstate
      FROM public.ottoq_rider_cleaning_flags f
      JOIN public.vehicles v ON v.id = f.vehicle_id
     WHERE f.sim_run_id = p_sim_run_id
       AND f.status     = 'pending'
       AND f.raised_at_sim_clock <= p_clock
       AND v.home_depot_id = p_depot_id
       -- NOT ON THE ROAD. This is the exact complement of the condition
       -- public.ottoq_evaluate_return_need requires, so between the two of them
       -- every flagged vehicle is owned by exactly one path and never by both.
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_dispatches d
                        WHERE d.vehicle_id = f.vehicle_id
                          AND d.sim_run_id = p_sim_run_id
                          AND d.status IN ('active','returning'))
       AND v.current_state NOT IN ('deployed','en_route_to_deployment','en_route_to_depot')
     ORDER BY f.raised_at_sim_clock, f.vehicle_id
     LIMIT 40
  LOOP
    -- TOTAL MAPPING. Identical to the one 0018 uses in the arrival manifest.
    IF v_rec.flag_kind = 'exterior' THEN
      v_svc := 'exterior_wash';        v_min := 25; v_bay := 'wash_bay';
    ELSE
      v_svc := 'interior_deep_clean';  v_min := 35; v_bay := 'detail';
    END IF;

    -- Resolve through the same total resolver the booker uses, so an atom that
    -- names a stall type this depot does not have is impossible rather than
    -- discovered at booking time. NULL here would mean "no bay", which for a
    -- cleaning atom is wrong, so fall back to the wash lane explicitly.
    v_stall_type := COALESCE(ottoq.ottoq_svc_to_stall_type(v_svc, p_depot_id), 'wash_bay');

    v_atom := jsonb_build_object(
      'svc', v_svc, 'must_do', true, 'deferrable', false,
      'est_min', v_min, 'concurrency', 'bay',
      'requires_bay', v_bay,
      'stall_type_required', v_stall_type,
      'carryover_eligible', false,
      'rider_flagged', true,
      'rider_flag_kind', COALESCE(v_rec.flag_kind, 'interior'),
      'return_trigger', 'rider_flag_cleaning',
      'raised_in_depot', true,
      'why', 'Rider-reported ' || COALESCE(v_rec.flag_kind,'interior')
             || ' cleanliness issue. The vehicle was already in the depot when the '
             || 'report matured, so the cleaning was added to this visit rather than '
             || 'triggering a recall.');

    -- The newest OPEN / IN_PROGRESS visit for this vehicle IN THIS RUN.
    -- 0020: `OR n.sim_run_id IS NULL` removed. Attaching this run's rider work to
    -- a run-less or foreign visit row is the same cross-run defect this file
    -- exists to close; if no in-run visit is open, one is opened below.
    v_visit_id := NULL; v_visit_key := NULL; v_atoms := NULL;
    SELECT n.visit_id, n.visit_key, n.atoms
      INTO v_visit_id, v_visit_key, v_atoms
      FROM public.ottoq_visit_needs n
     WHERE n.vehicle_id = v_rec.vehicle_id
       AND n.status IN ('open','in_progress')
       AND n.sim_run_id = p_sim_run_id
     /* 0060: same as twin.ottoq_demand_rebook_after_eviction — created_at is a
        per-tick wall-clock constant; visit_key is the run-stable ledger key. This
        pick decides which open visit the rider flag's work is appended to. */
     ORDER BY n.created_at DESC, n.visit_key DESC
     LIMIT 1;

    IF v_visit_id IS NOT NULL THEN
      -- PROMOTE-OR-APPEND, exactly as 0018 does on arrival: if the routine draw
      -- already put this atom on the visit, make it must_do rather than adding a
      -- duplicate the sequencer would try to work twice.
      SELECT EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(v_atoms,'[]'::jsonb)) e
                      WHERE e->>'svc' = v_svc) INTO v_has;
      IF v_has THEN
        UPDATE public.ottoq_visit_needs n
           SET atoms = (SELECT jsonb_agg(CASE WHEN a->>'svc' = v_svc
                                 THEN a || jsonb_build_object(
                                        'must_do', true, 'deferrable', false,
                                        'carryover_eligible', false,
                                        'rider_flagged', true,
                                        'rider_flag_kind', COALESCE(v_rec.flag_kind,'interior'),
                                        'return_trigger', 'rider_flag_cleaning',
                                        'raised_in_depot', true)
                                 ELSE a END)
                          FROM jsonb_array_elements(COALESCE(n.atoms,'[]'::jsonb)) a),
               meta  = COALESCE(n.meta,'{}'::jsonb)
                       || jsonb_build_object('rider_flagged', true,
                                             'rider_flag_kind', v_rec.flag_kind,
                                             'rider_flag_path', 'indepot_sweep')
         WHERE n.visit_id = v_visit_id;
      ELSE
        UPDATE public.ottoq_visit_needs n
           SET atoms = COALESCE(n.atoms,'[]'::jsonb) || v_atom,
               meta  = COALESCE(n.meta,'{}'::jsonb)
                       || jsonb_build_object('rider_flagged', true,
                                             'rider_flag_kind', v_rec.flag_kind,
                                             'rider_flag_path', 'indepot_sweep')
         WHERE n.visit_id = v_visit_id;
      END IF;
      v_appended := v_appended + 1;
    ELSE
      -- NO OPEN VISIT. This is the 15-sim-hour case: the car finished its visit,
      -- the flag matured afterwards, and there was nothing left to attach work
      -- to. Open a visit whose whole content is the cleaning. urgency
      -- 'standard' on purpose -- 'overnight_hold' carries a dispatch_due_at gate
      -- in ottoq_decide_tick (2) that would hold the car past the work.
      v_visit_key := v_rec.vehicle_id::text || ':rf:' || to_char(p_clock, 'YYYYMMDDHH24MISS');
      INSERT INTO public.ottoq_visit_needs
        (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype,
         urgency, atoms, status, source, meta)
      VALUES
        (v_rec.vehicle_id, p_sim_run_id, p_depot_id, p_clock, v_visit_key,
         'R_rider_flag_cleaning', 'standard', jsonb_build_array(v_atom), 'open',
         'rider_flag_indepot_sweep',
         jsonb_build_object('rider_flagged', true,
                            'rider_flag_kind', v_rec.flag_kind,
                            'rider_flag_path', 'indepot_sweep',
                            'generator', 'ottoq_rider_flag_indepot_sweep'))
      ON CONFLICT (vehicle_id, visit_key, (COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)))
      DO UPDATE
        SET atoms = EXCLUDED.atoms, status = 'open', meta = EXCLUDED.meta
      RETURNING visit_id INTO v_visit_id;
      v_opened := v_opened + 1;
    END IF;

    -- THE FLAG IS NOW CONSUMED, AND ONLY NOW. Ownership has moved to the must_do
    -- atom on the visit named by v_visit_id -- a row that provably exists,
    -- because the database just handed back its primary key. 0019 stamped a
    -- reconstructed string here instead; that is the defect this closes.
    UPDATE public.ottoq_rider_cleaning_flags
       SET status                = 'recalled',
           recalled_at_sim_clock = COALESCE(recalled_at_sim_clock, p_clock),
           recalled_visit_key    = v_visit_key,
           recalled_visit_id     = v_visit_id,
           stall_type_required   = COALESCE(stall_type_required, v_stall_type)
     WHERE flag_id = v_rec.flag_id;

    -- Put the car where the bay router can see it, but ONLY if it is holding.
    v_holding := v_rec.vstate IN ('staged_for_departure','charge_complete_holding',
                                  'service_complete_holding','staged_awaiting_service','offline');
    IF v_holding AND v_rec.vstate <> 'staged_awaiting_service' THEN
      UPDATE public.vehicles
         SET current_state     = 'staged_awaiting_service'::vehicle_state,
             last_state_change = p_clock,
             config            = jsonb_set(COALESCE(config,'{}'::jsonb),
                                           '{svc_step}', to_jsonb('need_service'::text))
       WHERE id = v_rec.vehicle_id;
    END IF;

    -- Give the visit an itinerary so the bay leg exists. Never fatal: section
    -- 4b of ottoq_decide_tick can place the vehicle from the needs card alone.
    IF v_holding THEN
      BEGIN
        PERFORM public.ottoq_plan_visit_itinerary(p_sim_run_id, v_rec.vehicle_id, p_clock);
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'rider flag in-depot replan failed for %: % %', v_rec.vehicle_id, SQLSTATE, SQLERRM;
      END;
    END IF;

    v_n := v_n + 1;
  END LOOP;

  -- ONE summary event per tick. Event-write amplification is the known tick-cost
  -- driver on this instance (0012), so this stage never writes per vehicle.
  IF v_n > 0 THEN
    BEGIN
      PERFORM public.ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'rider_flag_indepot_sweep',
        p_event_type := 'ottoq.rider_flag_serviced_in_depot',
        p_entity_type := 'depot', p_entity_id := p_depot_id, p_depot_id := p_depot_id,
        p_payload := jsonb_build_object(
          'flags_actioned', v_n, 'visits_opened', v_opened, 'visits_appended', v_appended,
          'sim_clock', p_clock,
          'doctrine', 'a parked car needs no recall, it needs the atom on its visit'),
        p_severity := 'info', p_ingest_source := 'ottoq', p_data_source := 'twin',
        p_sim_run_id := p_sim_run_id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'rider flag sweep summary event dropped: % %', SQLSTATE, SQLERRM;
    END;
  END IF;

  RETURN v_n;
EXCEPTION
  -- 0020. The placement guard is NOT swallowed. Everything else still fails safe.
  WHEN SQLSTATE 'OQ020' THEN
    RAISE;
  WHEN OTHERS THEN
    RAISE WARNING 'ottoq_rider_flag_indepot_sweep FAILED SAFELY: % %', SQLSTATE, SQLERRM;
    RETURN 0;
END
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_route_faulted_cars_to_repair(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
-- 0555 (G290): a car the tow brought into emergency staging, with no cut-short visit for the readmit to resume, is not
-- left there for the rest of the day. Its repair goes on its card and it is staged for the service bay. The departure
-- test holds it until the repair is done.
-- 0557 (G291): and a car already staged with an open fault, on any step but need_service, goes back to need_service with
-- its repair on the card. Whatever relabels a staged car (a sweep, a triage, an approval), a faulted car does not wait
-- in the charge line or the wash line for work it does not get before its repair. A car already staged keeps its clock
-- (0546 (a), G272): only a move into staging stamps it.
-- 0558 (G292): and the plan a faulted car follows puts its repair first, with no charger held for it before the repair.
-- (i) A held charge booking of a car with an open fault is released and its charge leg unbooked, and a charger reserved
-- for it that it is not standing on is cleared: the emission gate refuses its charge (0557), so the charger would stand
-- idle. (ii) A staged car awaiting its repair whose plan does not put the repair ahead of every charge and bay leg still
-- to go is re-planned: those legs are skipped, their held bay bookings released (a parking hold stays), the plan closed,
-- and the planner, which puts an open fault's repair first, plans again. The planner builds no plan over one with legs
-- still to go, so without (ii) a car routed here from the charge line kept a plan whose first leg the gate refuses.
DECLARE v_rec record; v_n int := 0; v_cars jsonb := '[]'::jsonb; v_visit uuid; v_was_staged boolean;
        v_rel int := 0; v_unres int := 0; v_rp int := 0; v_relb int := 0; v_rp_cars jsonb := '[]'::jsonb; k int; kb int;
BEGIN
  IF p_depot_id IS NULL OR p_clock IS NULL THEN RETURN 0; END IF;
  FOR v_rec IN
    SELECT vh.id, vh.config, vh.current_state::text AS st
      FROM public.vehicles vh
     WHERE vh.home_depot_id = p_depot_id AND vh.category = 'autonomous'
       AND public.ottoq_vehicle_fault_open(vh.config)
       AND ((vh.current_state = 'emergency_staged'
             AND COALESCE(vh.config->'exception'->>'status', '') = 'retrieved_staged')
         OR (vh.current_state = 'staged_awaiting_service'
             AND COALESCE(vh.config->>'svc_step', '') <> 'need_service'))
     ORDER BY vh.id   -- run-stable cursor order (0050)
  LOOP
    v_was_staged := v_rec.st = 'staged_awaiting_service';
    v_visit := ottoq.ottoq_add_fault_repair(p_sim_run_id, p_depot_id, v_rec.id, p_clock);
    IF v_was_staged THEN
      UPDATE public.vehicles
         SET config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || jsonb_build_object('exception', (config->'exception')
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock))
       WHERE id = v_rec.id;
    ELSE
      UPDATE public.vehicles
         SET current_state = 'staged_awaiting_service'::vehicle_state, last_state_change = p_clock,
             config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb('need_service'::text))
                      || jsonb_build_object('exception', (config->'exception')
                           || jsonb_build_object('status', 'awaiting_repair', 'routed_to_repair_at', p_clock))
       WHERE id = v_rec.id;
    END IF;
    BEGIN
      PERFORM public.ottoq_plan_visit_itinerary(p_sim_run_id, v_rec.id, p_clock);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0555 route to repair: re-plan failed for %: % %', v_rec.id, SQLSTATE, SQLERRM;
    END;
    v_n := v_n + 1;
    v_cars := v_cars || jsonb_build_array(jsonb_build_object(
                'vehicle_id', v_rec.id, 'visit_id', v_visit,
                'from', CASE WHEN v_was_staged THEN 'staged on ' || COALESCE(v_rec.config->>'svc_step', 'no step')
                             ELSE 'emergency_staged' END,
                'fault_class', v_rec.config->'exception'->>'fault_class',
                'severity', v_rec.config->'exception'->>'severity',
                'immobilizing', v_rec.config->'exception'->'immobilizing'));
  END LOOP;

  -- 0558 (G292) (i): no charger held for a car that cannot charge before its repair
  FOR v_rec IN
    SELECT b.booking_id, b.leg_id
      FROM public.ottoq_stall_bookings b
      JOIN public.vehicles vh ON vh.id = b.vehicle_id
     WHERE b.sim_run_id = p_sim_run_id AND b.state = 'held' AND b.purpose IN ('charge_dcfc', 'charge_l2')
       AND vh.home_depot_id = p_depot_id AND public.ottoq_vehicle_fault_open(vh.config)
     ORDER BY b.vehicle_id, lower(b.during), b.stall_id   -- run-stable cursor order (0050): no minted id
  LOOP
    UPDATE public.ottoq_stall_bookings b
       SET state = 'released', released_at = GREATEST(p_clock, COALESCE(b.booked_at_sim, p_clock)),
           release_reason = 'vehicle_fault_open'
     WHERE b.booking_id = v_rec.booking_id AND b.state = 'held';
    UPDATE public.ottoq_itinerary_legs SET to_stall_id = NULL
     WHERE leg_id = v_rec.leg_id AND status = 'planned';
    v_rel := v_rel + 1;
  END LOOP;
  UPDATE public.stalls s
     SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
    FROM public.vehicles vh
   WHERE s.reserved_by = vh.id AND s.current_vehicle_id IS NULL AND s.depot_id = p_depot_id
     AND s.stall_type::text IN ('dcfc', 'l2')
     AND vh.home_depot_id = p_depot_id AND public.ottoq_vehicle_fault_open(vh.config);
  GET DIAGNOSTICS v_unres = ROW_COUNT;

  -- 0558 (G292) (ii): a staged car awaiting its repair follows a plan with the repair first
  FOR v_rec IN
    SELECT vh.id
      FROM public.vehicles vh
     WHERE vh.home_depot_id = p_depot_id AND vh.category = 'autonomous'
       AND vh.current_state = 'staged_awaiting_service'
       AND COALESCE(vh.config->>'svc_step', '') = 'need_service'
       AND public.ottoq_vehicle_fault_open(vh.config)
       -- the visit the planner reads (the newest open one) still owes the repair
       AND EXISTS (SELECT 1
                     FROM (SELECT n.atoms FROM public.ottoq_visit_needs n
                            WHERE n.vehicle_id = vh.id AND n.status IN ('open', 'in_progress')
                              AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                            ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1) nv,
                          jsonb_array_elements(nv.atoms) a
                    WHERE a->>'svc' = 'fault_repair' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))
       -- and its plan does not have the repair ahead of every charge and bay leg still to go
       AND NOT EXISTS (
             SELECT 1
               FROM public.ottoq_vehicle_itineraries i
               JOIN public.ottoq_itinerary_legs lr ON lr.itinerary_id = i.itinerary_id
              WHERE i.vehicle_id = vh.id AND i.sim_run_id = p_sim_run_id AND i.status = 'active'
                AND lr.status IN ('planned', 'active') AND lr.leg_type = 'service'
                AND lr.duration_basis->>'atom' = 'fault_repair'
                AND NOT EXISTS (SELECT 1 FROM public.ottoq_itinerary_legs lo
                                 WHERE lo.itinerary_id = i.itinerary_id AND lo.status IN ('planned', 'active')
                                   AND lo.leg_type IN ('charge_dcfc', 'charge_l2', 'wash', 'detail', 'service')
                                   AND lo.seq < lr.seq))
     ORDER BY vh.id   -- run-stable cursor order (0050)
  LOOP
    BEGIN
      UPDATE public.ottoq_stall_bookings b
         SET state = 'released', released_at = GREATEST(p_clock, COALESCE(b.booked_at_sim, p_clock)),
             release_reason = 'replanned_repair_first'
        FROM public.ottoq_itinerary_legs l
        JOIN public.ottoq_vehicle_itineraries i ON i.itinerary_id = l.itinerary_id
       WHERE b.leg_id = l.leg_id AND b.vehicle_id = v_rec.id AND b.state = 'held'
         AND b.purpose IN ('charge_dcfc', 'charge_l2', 'wash', 'detail', 'service', 'inspect')
         AND i.vehicle_id = v_rec.id AND i.sim_run_id = p_sim_run_id AND i.status = 'active' AND l.status = 'planned';
      GET DIAGNOSTICS kb = ROW_COUNT;
      UPDATE public.ottoq_itinerary_legs l SET status = 'skipped'
        FROM public.ottoq_vehicle_itineraries i
       WHERE l.itinerary_id = i.itinerary_id AND i.vehicle_id = v_rec.id AND i.sim_run_id = p_sim_run_id
         AND i.status = 'active' AND l.status = 'planned';
      UPDATE public.ottoq_vehicle_itineraries SET status = 'completed'
       WHERE vehicle_id = v_rec.id AND sim_run_id = p_sim_run_id AND status = 'active';
      k := COALESCE(public.ottoq_plan_visit_itinerary(p_sim_run_id, v_rec.id, p_clock), 0);
      v_rp := v_rp + 1; v_relb := v_relb + kb;
      v_rp_cars := v_rp_cars || jsonb_build_array(jsonb_build_object(
                     'vehicle_id', v_rec.id, 'legs_planned', k, 'bay_bookings_released', kb));
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0558 re-plan repair first: failed for %: % %', v_rec.id, SQLSTATE, SQLERRM;
    END;
  END LOOP;

  IF v_n > 0 OR v_rel > 0 OR v_unres > 0 OR v_rp > 0 THEN
    BEGIN
      PERFORM public.ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'route_faulted_cars_to_repair',
        p_event_type := 'ottoq.faulted_car_routed_to_repair', p_entity_type := 'depot', p_entity_id := p_depot_id,
        p_depot_id := p_depot_id,
        p_payload := jsonb_build_object('routed', v_n, 'cars', v_cars,
          'charge_bookings_released', v_rel, 'charger_reservations_cleared', v_unres,
          'replanned_repair_first', v_rp, 'replanned_cars', v_rp_cars, 'bay_bookings_released', v_relb,
          'note', 'a faulted car goes to the service bay for its repair before anything else, and does not charge or '
                  || 'leave until it is repaired (CLAUDE.md rule 9)'),
        p_severity := 'warning', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0555 route to repair: summary event dropped: % %', SQLSTATE, SQLERRM;
    END;
  END IF;
  RETURN v_n;
EXCEPTION WHEN OTHERS THEN
  -- never allowed to take the tick down (house rule 4)
  RAISE WARNING 'ottoq.ottoq_route_faulted_cars_to_repair FAILED SAFELY: % %', SQLSTATE, SQLERRM;
  RETURN 0;
END
$function$;

CREATE OR REPLACE FUNCTION ottoq.ottoq_stall_free_between(p_sim_run_id uuid, p_depot_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_stall_type text DEFAULT NULL::text, p_staging_role text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_zones text[] DEFAULT NULL::text[])
 RETURNS TABLE(stall_id uuid, stall_code text, stall_type text, staging_role text, zone text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  WITH g AS MATERIALIZED (
    SELECT
      (public.ottoq_policy_get(p_sim_run_id, 'calendar_occupancy_guard', 0) >= 1) AS guard_on,
      GREATEST(public.ottoq_policy_get(p_sim_run_id, 'occupied_stall_horizon_min',     45), 1) AS horizon_min,
      GREATEST(public.ottoq_policy_get(p_sim_run_id, 'occupied_stall_horizon_max_min', 240), 1) AS horizon_max_min,
      COALESCE((SELECT r.sim_clock_current FROM public.ottoq_sim_runs r
                 WHERE r.sim_run_id = p_sim_run_id), p_from) AS now_sim
  )
  SELECT s.id, s.stall_code, s.stall_type::text, s.staging_role, s.zone
  FROM public.stalls s CROSS JOIN g
  WHERE s.depot_id = p_depot_id
    AND s.status NOT IN ('maintenance','closed')
    AND (p_stall_type   IS NULL OR s.stall_type::text = p_stall_type)
    AND (p_staging_role IS NULL OR s.staging_role     = p_staging_role)
    AND (p_zones        IS NULL OR s.zone             = ANY (p_zones))
    -- ══════════════════ 0372 (G88): CHARGER HEALTH IS THE THIRD GATE ══════════════════
    -- A charge stall whose OCPP charger reports 'Faulted' cannot charge, so offering it
    -- is never correct -- and this function is the SHARED candidate source for every
    -- proposer and for ottoq.ottoq_react_to_refusals' reroute walk. Before this it
    -- checked the stall's own `status` and the calendar and not the charger, so a
    -- faulted-charger stall read as available: CP-SAT declined a frame where our own
    -- pointer census said 4 charge stalls were free, and all four were the faulted ones
    -- (db/checks/0264 §2). The only two routines that DID check are
    -- ottoq_l2_optimize_assignments and ottoq_replan_after_charger_fault, and the
    -- second is reachable only from a human-reported fault.
    -- Scoped to charge types on purpose: a staging stall has no charger to fault, and a
    -- wash or service bay is gated by its own status. Heartbeat freshness is NOT checked
    -- here even though HW.002 requires it, because that needs a staleness threshold this
    -- function has no business choosing; every charger on the twin depot currently
    -- reports a heartbeat, so the omission changes nothing today and is named rather
    -- than hidden.
    AND NOT (
          s.stall_type::text IN ('dcfc','l2')
      AND EXISTS (SELECT 1 FROM public.ottoq_ocpp_chargers ch
                   WHERE ch.charger_id   = s.ocpp_charger_id
                     AND ch.station_state = 'Faulted')
    )
    -- 0859: a stall whose charging-hall door is stuck shut is offered to no one until the door is freed.
    AND NOT EXISTS (SELECT 1 FROM public.ottoq_hall_door_faults hf
                     WHERE hf.stall_id = s.id AND hf.cleared_at IS NULL
                       AND hf.sim_run_id IS NOT DISTINCT FROM p_sim_run_id)
    -- ══════════════════ CALENDAR READ — MUST MATCH THE CONSTRAINT ══════════════════
    -- 2026-08-03 (P1): state set aligned to ottoq_stall_bookings_no_overlap_v3:
    -- held / active / done / interrupted. Any divergence between what the picker
    -- treats as busy and what the database refuses to double-book turns straight back
    -- into silent oversubscription (the 2026-08-02 finding: picker read held/active,
    -- which had been emptied every tick, so 22 vehicles were booked into ONE bay).
    -- 'done' and 'interrupted' are REAL past occupancy. Both are safe to include only
    -- because every close path TRUNCATES `during` to the true end of occupancy --
    -- verified 2026-08-03: 40 of 40 interrupted rows have upper(during) <= released_at,
    -- phantom tail 0.00 min -- so neither can block a window the vehicle did not use.
    -- 'released' / 'superseded' mean the occupancy never happened and remain invisible.
    AND NOT EXISTS (
      SELECT 1 FROM public.ottoq_stall_bookings b
      WHERE b.stall_id   = s.id
        AND b.sim_run_id = p_sim_run_id
        AND b.state IN ('held','active','done','interrupted')
        AND b.during && tstzrange(p_from, p_to, '[)')
    )
    -- ============================ OCCUPANCY GUARD ============================
    AND (
      NOT g.guard_on
      OR s.current_vehicle_id IS NULL
      OR NOT (
           tstzrange(
             g.now_sim,
             GREATEST(
               g.now_sim + interval '1 second',
               LEAST(
                 COALESCE(
                   (SELECT min(l.planned_end_sim)
                      FROM public.ottoq_itinerary_legs l
                     WHERE l.sim_run_id       = p_sim_run_id
                       AND l.vehicle_id       = s.current_vehicle_id
                       AND l.to_stall_id      = s.id
                       AND l.status IN ('planned','active','in_progress')
                       AND l.planned_end_sim  > g.now_sim),
                   g.now_sim + make_interval(mins => g.horizon_min::int)),
                 g.now_sim + make_interval(mins => g.horizon_max_min::int))
             ), '[)')
           && tstzrange(p_from, p_to, '[)')
         )
    )
  -- 0865 (G564): among free service bays, the bay whose wheel wall holds no due car's set comes first. A car with
  -- no tire job then leaves the other bay to the car that can be fitted only there. An order, not a gate.
  ORDER BY CASE WHEN s.stall_type::text = 'service_bay' THEN public.ottoq_wheel_wall_sets_due_at(s.id) ELSE 0 END,
           s.distance_from_entrance NULLS LAST, s.stall_code
  LIMIT GREATEST(p_limit, 1)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_agent_charge_queue_board(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  -- 0614: the charge line as the agent needs it to order it, read-only. The head 24 cars in the kernel's own order,
  -- each with what it owes (to rule 9's one target, ottoq_effective_target_soc_at), the minutes that charge takes on
  -- each kind of charger here, its whole wait against its contract's queue limit, its other open work, the kernel's own
  -- rule for its kind, and whether it can plug into each kind at all. Then the chargers: free and down by kind, and the
  -- in-use ones that free soonest. 0620: every minute is the learned clock (0619 charge_time_v1, on the depot's fastest
  -- charger of the kind); 'contention' sets the cars waiting against the chargers free now and freeing within 15
  -- minutes; 'arriving' lists the cars coming home (ottoq_charge_line_inbound); 'check' states the bar an order meets.
  -- 0621: 'track_record' says how the agent's orders did in what actually happened (ottoq_charge_order_track_record).
  -- 0622: every minute is the depot's charge clock (ottoq_charge_clock on ottoq_charge_clock_model, with this run's own
  -- charges): each car's minutes are its own (its class, model and past charges), 'clock' names the levels used, a
  -- charger in use frees by what is left of its charge (ottoq_charge_clock_remaining), and 'check.charge_clock' says
  -- which clock this is and how each class charges against the depot's typical car.
  -- 0640: 'chargers.held' lists the chargers the depot's calendar holds for a named car within the next hour
  -- (ottoq_charge_line_holds, the check's own reading), and each car's 'held' names the charger held for it: while a
  -- hold covers the moment the kernel gives that charger to no other car, whatever an order says.
  -- 0641: each car's 'plan', each arriving car's plan_start_min and plan_kind, and 'kernel_plan' are what the
  -- kernel's own order does from now in the check's expected future (ottoq_charge_line_schedule on
  -- ottoq_charge_line_state, scenario 0): when each car starts, on which kind, when it is ready and how late; and how
  -- many cars the plan makes late, puts under 45% on an L2, or cannot seat within the horizon.
  WITH hl AS (                                                                                      -- 0640
    SELECT (x.value ->> 'c')::uuid AS stall_id, (x.value ->> 'v')::uuid AS vehicle_id, (x.value ->> 'a')::numeric AS a,
           (x.value ->> 'b')::numeric AS b
      FROM jsonb_array_elements(public.ottoq_charge_line_holds(p_sim_run_id, p_clock, 60)) x
  ), ps AS (                                                                                        -- 0641
    SELECT public.ottoq_charge_line_state(p_sim_run_id, p_depot_id, p_clock) AS s
  ), pl AS (
    SELECT y.value ->> 'id' AS id, (y.value ->> 's0')::numeric AS s0, y.value ->> 'k0' AS k0,
           (y.value ->> 'r')::numeric AS r, COALESCE((y.value ->> 'inb')::boolean, false) AS inb,
           (SELECT (c.value ->> 'due')::numeric FROM jsonb_array_elements(COALESCE(ps.s -> 'cars', '[]'::jsonb)) c
             WHERE c.value ->> 'id' = y.value ->> 'id' LIMIT 1) AS due,
           (SELECT (c.value ->> 'soc')::numeric
              FROM jsonb_array_elements(COALESCE(ps.s -> 'cars', '[]'::jsonb) || COALESCE(ps.s -> 'inbound', '[]'::jsonb)) c
             WHERE c.value ->> 'id' = y.value ->> 'id' LIMIT 1) AS soc
      FROM ps
      CROSS JOIN LATERAL jsonb_array_elements(COALESCE(public.ottoq_charge_line_schedule(
                           ps.s, NULL, 0, COALESCE(p_sim_run_id::text, 'board'), true) -> 'seats', '[]'::jsonb)) y
  ), k AS (
    SELECT * FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, p_depot_id, p_clock) WHERE kernel_pos <= 24
  ), kw AS (
    SELECT max(s.connector_max_kw) FILTER (WHERE s.stall_type::text = 'dcfc') AS dcfc_kw,
           max(s.connector_max_kw) FILTER (WHERE s.stall_type::text = 'l2')   AS l2_kw
      FROM stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc','l2')
  ), m AS (
    SELECT public.ottoq_charge_clock_model(p_depot_id) AS ct,
           public.ottoq_return_model(p_depot_id) AS rt
  ), ev AS (
    SELECT public.ottoq_charge_clock_run_evidence((SELECT ct FROM m), p_sim_run_id, p_clock) AS j
  ), cars AS (
    SELECT k.kernel_pos, jsonb_build_object(
             'vehicle_id', v.id, 'name', COALESCE(v.display_name, v.id::text),
             'operator', fo.name,
             'soc', round(k.soc, 1),
             'target', round(public.ottoq_effective_target_soc_at(v.id, p_clock), 0),
             'kwh_owed', round(COALESCE(v.battery_capacity_kwh, 0)
                               * GREATEST(public.ottoq_effective_target_soc_at(v.id, p_clock) - k.soc, 0) / 100.0, 1),
             'min_on_dcfc', round((ck.cd ->> 'm')::numeric, 0),
             'min_on_l2', round((ck.cl ->> 'm')::numeric, 0),
             'clock', ck.cd ->> 'lvl',
             'wait_min', round(k.wait_min, 0),
             'contract_wait_limit_min', sla.max_queue_wait_minutes,
             'over_limit_min', CASE WHEN sla.max_queue_wait_minutes IS NOT NULL
                                    THEN GREATEST(round(k.wait_min - sla.max_queue_wait_minutes, 0), 0) END,
             'urgency', vn.urgency,
             'due_in_min', CASE WHEN vn.dispatch_due_at IS NOT NULL
                                THEN round(extract(epoch FROM (vn.dispatch_due_at - p_clock)) / 60.0, 0) END,
             'other_work', COALESCE((SELECT jsonb_agg(jsonb_build_object(
                                       'svc', a ->> 'svc', 'min', a -> 'est_min',
                                       'where', CASE WHEN a ->> 'concurrency' = 'bay' THEN 'bay' ELSE 'in_place' END)
                                       ORDER BY a ->> 'svc')
                                       FROM jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
                                      WHERE a ->> 'svc' NOT IN ('charge', 'readiness_check')
                                        AND COALESCE(a ->> 'status', 'pending') NOT IN ('done', 'cancelled')), '[]'::jsonb),
             'rule_kind', CASE WHEN k.soc < 45 OR k.immediate THEN 'dcfc' ELSE 'l2' END,
             'dcfc_ok', public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'dcfc'),
             'l2_ok', public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'l2'),
             'holds_charger', k.holds_charger,
             -- 0640: the charger the calendar holds for this car, if any: the kernel seats it there when it opens
             'held', (SELECT jsonb_build_object('kind', hs.stall_type::text, 'stall', COALESCE(hs.display_name, hs.stall_code),
                                                'from_min', round(h.a, 0), 'until_min', round(h.b, 0))
                        FROM hl h JOIN stalls hs ON hs.id = h.stall_id
                       WHERE h.vehicle_id = v.id ORDER BY h.a, hs.stall_code LIMIT 1),
             'kernel_pos', k.kernel_pos,
             -- 0641: what the kernel's own order does with this car from now, in the check's expected future
             'plan', (SELECT jsonb_build_object('start_min', round(pl.s0, 0), 'kind', pl.k0, 'ready_min', round(pl.r, 0),
                                                'late_min', CASE WHEN pl.due IS NOT NULL AND pl.r IS NOT NULL
                                                                 THEN GREATEST(round(pl.r - pl.due, 0), 0) END)
                        FROM pl WHERE pl.id = v.id::text))
             -- 0781 (G501): with the exit key on, the minutes until this car's turn in the bays (the state's bx), and
             -- whether the kernel has it yield its place to its own operator's cars a charge sends home (below the
             -- floor, not an immediate dispatch, and its turn its charge and the margin or more away)
             || COALESCE((SELECT jsonb_build_object(
                                   'bays_in_min', round((c.value ->> 'bx')::numeric, 0),
                                   'yields', NOT COALESCE((c.value ->> 'imm')::boolean, false)
                                             AND NOT (COALESCE((ps.s ->> 'floor_min')::numeric, 0) > 0
                                                      AND (c.value ->> 'w')::numeric >= (ps.s ->> 'floor_min')::numeric)
                                             AND (c.value ->> 'bx')::numeric - (c.value ->> 'om')::numeric
                                                 >= COALESCE((ps.s ->> 'exit_margin_min')::numeric, 30))
                            FROM ps, jsonb_array_elements(COALESCE(ps.s -> 'cars', '[]'::jsonb)) c
                           WHERE c.value ->> 'id' = v.id::text AND c.value ? 'bx' LIMIT 1), '{}'::jsonb) AS j
      FROM k JOIN vehicles v ON v.id = k.vehicle_id
      LEFT JOIN fleet_operators fo ON fo.id = v.fleet_operator_id
      CROSS JOIN LATERAL (SELECT public.ottoq_charge_clock_who(v.id, v.vehicle_class_code, v.make, v.model) AS who) wh
      CROSS JOIN LATERAL (SELECT public.ottoq_charge_clock((SELECT ct FROM m), 'dcfc', wh.who, v.battery_capacity_kwh, k.soc,
                                   public.ottoq_effective_target_soc_at(v.id, p_clock), (SELECT dcfc_kw FROM kw),
                                   v.inlet_max_kw, (SELECT j -> 'dcfc' FROM ev)) AS cd,
                                 public.ottoq_charge_clock((SELECT ct FROM m), 'l2', wh.who, v.battery_capacity_kwh, k.soc,
                                   public.ottoq_effective_target_soc_at(v.id, p_clock), (SELECT l2_kw FROM kw),
                                   v.inlet_max_kw, (SELECT j -> 'l2' FROM ev)) AS cl) ck
      LEFT JOIN LATERAL (SELECT s.max_queue_wait_minutes FROM ottoq_fleet_operator_slas s
                          WHERE s.fleet_operator_id = v.fleet_operator_id AND s.status = 'active'
                            AND s.effective_from <= p_clock AND (s.effective_until IS NULL OR s.effective_until > p_clock)
                          ORDER BY s.version DESC LIMIT 1) sla ON true
      LEFT JOIN LATERAL (SELECT vn.urgency, vn.dispatch_due_at, vn.atoms FROM ottoq_visit_needs vn
                          WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress')
                            AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                              = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                          ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1) vn ON true
  ), st AS (
    SELECT s.id, s.stall_type::text AS kind, COALESCE(s.display_name, s.stall_code) AS name, s.connector_max_kw,
           s.current_vehicle_id,
           COALESCE(c.station_state = 'Faulted', false) AS faulted,
           (s.current_vehicle_id IS NULL
            AND NOT (s.reserved_by IS NOT NULL AND COALESCE(s.reservation_expires_at, 'infinity'::timestamptz) > p_clock)
            AND c.station_state = 'Available' AND c.last_heartbeat_at >= p_clock - interval '90 seconds'
            AND NOT EXISTS (SELECT 1 FROM ottoq_stall_bookings b
                             WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id
                               AND b.state IN ('held','active','done','interrupted') AND b.during @> p_clock)) AS free
      FROM stalls s LEFT JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
     WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc','l2')
  ), soon AS (
    SELECT st.kind, st.name, COALESCE(v.display_name, v.id::text) AS car,
           round((public.ottoq_charge_clock_remaining(
                    (SELECT ct FROM m), st.kind, public.ottoq_charge_clock_who(v.id, v.vehicle_class_code, v.make, v.model),
                    v.battery_capacity_kwh, ses.soc_start, v.current_soc, public.ottoq_effective_target_soc_at(v.id, p_clock),
                    st.connector_max_kw, v.inlet_max_kw, extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
                    (SELECT j FROM ev) -> st.kind) ->> 'm')::numeric, 0) AS in_min
      FROM st JOIN vehicles v ON v.id = st.current_vehicle_id
      LEFT JOIN LATERAL (SELECT os.soc_start, os.started_at FROM ocpp_sessions os
                          WHERE os.stall_id = st.id AND os.status = 'active' AND os.vehicle_id = v.id
                          ORDER BY os.started_at DESC LIMIT 1) ses ON true
     WHERE v.current_state::text IN ('charging_dcfc', 'charging_l2')
  ), inb AS (
    SELECT i.*, COALESCE(v.display_name, v.id::text) AS name
      FROM public.ottoq_charge_line_inbound(p_sim_run_id, p_depot_id, p_clock, 180, (SELECT rt FROM m)) i
      JOIN vehicles v ON v.id = i.vehicle_id
  ), ln AS (
    SELECT count(*) AS waiting FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, p_depot_id, p_clock)
  ), cn AS (
    SELECT (SELECT waiting FROM ln) AS waiting,
           (SELECT count(*) FROM st WHERE st.free) AS free_now,
           (SELECT count(*) FROM soon WHERE soon.in_min <= 15) AS freeing_15
  )
  SELECT jsonb_build_object(
    'pin_wait_min', COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_pin_wait_min', 90), 90),
    'ttl_ticks', COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_ttl_ticks', 15), 15),
    -- 0642 (G384): how the kernel orders its own line after immediate dispatch: a car that has waited floor_min or
    -- longer first, the longest wait first; then by minutes of charge (by = 'charge_minutes') or points ('points')
    'kernel_order', jsonb_build_object(
      'floor_min', GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_wait_floor_min', 90), 90), 0),
      'by', CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_minutes', 1), 1) >= 1
                 THEN 'charge_minutes' ELSE 'points' END)
      -- 0781 (G501): and, with the exit key on, below the floor each operator's cars whose charge is their exit go
      -- before that operator's cars whose turn in the bays is their charge and exit_margin_min or more away, in the
      -- places that operator's cars hold: a car yields only to its own operator's cars
      || CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_first', 0), 0) >= 1
              THEN jsonb_build_object('exit_first', true, 'exit_yields_to', 'own_operator', 'exit_margin_min',
                     GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_margin_min', 30), 30), 0))
              ELSE '{}'::jsonb END,
    'chargers', jsonb_build_object(
      'free', jsonb_build_object('dcfc', (SELECT count(*) FROM st WHERE st.kind = 'dcfc' AND st.free),
                                 'l2',   (SELECT count(*) FROM st WHERE st.kind = 'l2' AND st.free)),
      'down', jsonb_build_object('dcfc', (SELECT count(*) FROM st WHERE st.kind = 'dcfc' AND st.faulted),
                                 'l2',   (SELECT count(*) FROM st WHERE st.kind = 'l2' AND st.faulted)),
      'total', jsonb_build_object('dcfc', (SELECT count(*) FROM st WHERE st.kind = 'dcfc'),
                                  'l2',   (SELECT count(*) FROM st WHERE st.kind = 'l2')),
      'kw', jsonb_build_object('dcfc', (SELECT dcfc_kw FROM kw), 'l2', (SELECT l2_kw FROM kw)),
      'freeing_soonest', COALESCE((SELECT jsonb_agg(jsonb_build_object('kind', x.kind, 'stall', x.name, 'car', x.car,
                                                                       'in_min', x.in_min) ORDER BY x.in_min, x.name)
                                     FROM (SELECT * FROM soon ORDER BY soon.in_min NULLS LAST, soon.name LIMIT 8) x),
                                  '[]'::jsonb),
      -- 0640: the chargers the depot's calendar holds for a named car within the next hour, soonest first
      'held', COALESCE((SELECT jsonb_agg(jsonb_build_object('kind', x.kind, 'stall', x.name, 'car', x.car,
                                                            'from_min', x.a, 'until_min', x.b) ORDER BY x.a, x.name)
                          FROM (SELECT hs.stall_type::text AS kind, COALESCE(hs.display_name, hs.stall_code) AS name,
                                       COALESCE(hv.display_name, hv.id::text) AS car, round(h.a, 0) AS a, round(h.b, 0) AS b
                                  FROM hl h JOIN stalls hs ON hs.id = h.stall_id JOIN vehicles hv ON hv.id = h.vehicle_id
                                 WHERE hs.depot_id = p_depot_id
                                 ORDER BY h.a, hs.stall_code LIMIT 12) x), '[]'::jsonb)),
    'waiting', (SELECT waiting FROM ln),
    -- 0620: how tight the line is: none = every car waiting can plug in now; tight = it can within 15 minutes;
    -- congested = it cannot. The order matters most when the line is congested.
    'contention', (SELECT jsonb_build_object(
                     'waiting', cn.waiting, 'free_now', cn.free_now, 'freeing_15_min', cn.freeing_15,
                     'arriving_60_min', (SELECT count(*) FROM inb WHERE inb.eta_min <= 60),
                     'pressure', CASE WHEN cn.waiting <= cn.free_now THEN 'none'
                                      WHEN cn.waiting <= cn.free_now + cn.freeing_15 THEN 'tight'
                                      ELSE 'congested' END)
                     FROM cn),
    -- 0620: the cars coming home, soonest first: a car driving home (returning) or one the depot forecasts will be
    -- called home for its reserve (forecast)
    'arriving', COALESCE((SELECT jsonb_agg(jsonb_build_object('name', x.name, 'eta_min', round(x.eta_min, 0),
                                                              'soc', round(x.soc_at_arrival, 0), 'source', x.source,
                                                              -- 0641: when and on which kind the kernel's order seats it
                                                              'plan_start_min', (SELECT round(pl.s0, 0) FROM pl
                                                                                  WHERE pl.id = x.vehicle_id::text),
                                                              'plan_kind', (SELECT pl.k0 FROM pl WHERE pl.id = x.vehicle_id::text))
                                           ORDER BY x.eta_min, x.name)
                            FROM (SELECT * FROM inb ORDER BY inb.eta_min, inb.name LIMIT 12) x), '[]'::jsonb),
    -- 0620: the bar the kernel's check sets, and the learned clock it times every charge by
    'check', jsonb_build_object(
      'futures', GREATEST(1, LEAST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_futures', 12), 12), 64))::int,
      'win_frac', LEAST(GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_win_frac', 0.8), 0.8), 0.5), 1),
      'charge_time_factors', (SELECT jsonb_object_agg(c.key, (c.value ->> 'factor')::numeric)
                                FROM m, jsonb_each(COALESCE(m.ct #> '{params,cells}', '{}'::jsonb)) c
                               WHERE (c.value ->> 'usable')::boolean),
      -- 0622: which clock times the line, and each class against the depot's typical charge of the same kind and band
      'charge_clock', (SELECT jsonb_build_object(
                         'model', m.ct ->> 'model', 'estimate_id', m.ct -> 'estimate_id', 'fitted_at', m.ct -> 'fitted_at',
                         'class_vs_typical', (SELECT jsonb_object_agg(x.cls, x.j) FROM (
                             SELECT split_part(c.key, '|', 2) AS cls,
                                    jsonb_object_agg(split_part(c.key, '|', 1), round(exp((c.value ->> 'off')::numeric), 2)) AS j
                               FROM jsonb_each(COALESCE(m.ct #> '{params,class_cells}', '{}'::jsonb)) c
                              WHERE array_length(string_to_array(c.key, '|'), 1) = 2
                              GROUP BY split_part(c.key, '|', 2)) x),
                         'this_run_charges', (SELECT jsonb_object_agg(e.key, e.value -> 'n') FROM ev, jsonb_each(COALESCE(ev.j, '{}'::jsonb)) e))
                         FROM m),
      'return_model', (SELECT jsonb_build_object('reserve_soc', m.rt #> '{params,threshold_soc}',
                                                 'drain_pct_per_min', m.rt #> '{params,drain_pct_per_min}',
                                                 'drive_home_min', m.rt #> '{params,trip_min}',
                                                 'returns_not_forecast', m.rt #> '{params,other_share}')
                         FROM m WHERE COALESCE((m.rt ->> 'usable')::boolean, false)))
      -- 0784 (G504): and, with the owner guard on, that the check refuses an order leaving any operator worse off
      || CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_owner_guard', 0), 0) >= 1
              THEN jsonb_build_object('owner_guard', true) ELSE '{}'::jsonb END
      -- 0795: and, with agent_charge_order_shadow on, that an order it takes is kept as a challenger and never stands
      || CASE WHEN COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_shadow', 0), 0) >= 1
              THEN jsonb_build_object('shadow', true) ELSE '{}'::jsonb END,
    'cars', COALESCE((SELECT jsonb_agg(cars.j ORDER BY cars.kernel_pos) FROM cars), '[]'::jsonb),
    -- 0641: what the kernel's own order does with the whole line from now, in the check's expected future
    'kernel_plan', (SELECT jsonb_build_object(
                      'cars', count(*) FILTER (WHERE NOT pl.inb), 'arriving', count(*) FILTER (WHERE pl.inb),
                      'unseated', count(*) FILTER (WHERE pl.s0 IS NULL),
                      'late', count(*) FILTER (WHERE pl.due IS NOT NULL AND pl.r > pl.due),
                      'late_min', round(COALESCE(sum(pl.r - pl.due) FILTER (WHERE pl.due IS NOT NULL AND pl.r > pl.due), 0), 0),
                      'low_on_l2', count(*) FILTER (WHERE pl.k0 = 'l2' AND pl.soc < 45))
                      FROM pl),
    'last_order', (
      SELECT jsonb_build_object('order_id', x.order_id, 'status', x.status, 'offered', x.n_offered,
                                'accepted', x.n_accepted, 'dropped', x.dropped, 'projection', x.projection - 'per',
                                'age_ticks', COALESCE((SELECT r.tick_count FROM ottoq_sim_runs r
                                                        WHERE r.sim_run_id = p_sim_run_id), x.recorded_tick) - x.recorded_tick)
        FROM ottoq_agent_charge_orders x WHERE x.sim_run_id = p_sim_run_id
       ORDER BY x.order_id DESC LIMIT 1),
    'usage', public.ottoq_agent_charge_order_usage(p_sim_run_id, 3),
    -- 0621: the agent's orders replayed with what actually happened: by outcome, by move, and what made the check wrong
    'track_record', public.ottoq_charge_order_track_record(p_sim_run_id, p_depot_id, 7))
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_arch_found_needs(p_reading jsonb, p_sim_run_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0858: the needs one arch reading finds, in a fixed order, each with what was read and its value. The thresholds
  -- are the engine's own (see 0858 §1). Body damage is returned as found; public.ottoq_arch_raise_needs only marks a
  -- cosmetic repair with it (0858 §2). sensors.health_pct is not read (0858 §3, G559).
  WITH r AS (
    SELECT NULLIF(p_reading #>> '{tires,tread_mm}', '')::numeric             AS tread,
           round(NULLIF(p_reading ->> 'exterior_soil', '')::numeric, 3)      AS soil,
           CASE WHEN jsonb_typeof(p_reading -> 'body_damage') = 'array'
                THEN p_reading -> 'body_damage' ELSE '[]'::jsonb END         AS dmg,
           p_reading -> 'underbody'                                          AS ub)
  SELECT COALESCE(jsonb_agg(x.f ORDER BY x.ord), '[]'::jsonb)
    FROM r CROSS JOIN LATERAL (VALUES
      (1, CASE WHEN r.tread IS NOT NULL AND public.ottoq_tire_replacement_due(r.tread)
               THEN jsonb_build_object('svc', 'tire_replacement', 'read', 'tires.tread_mm', 'value', r.tread) END),
      (2, CASE WHEN r.soil IS NOT NULL
                AND r.soil >= public.ottoq_policy_get(p_sim_run_id, 'sensor_soil_threshold', 0.35)
               THEN jsonb_build_object('svc', 'sensor_clean', 'read', 'exterior_soil', 'value', r.soil) END),
      (3, CASE WHEN r.soil IS NOT NULL
                AND r.soil >= COALESCE((public.ottoq_feed_plan('service_manifest') ->> 'wash_soil_override')::numeric, 0.75)
               THEN jsonb_build_object('svc', 'exterior_wash', 'read', 'exterior_soil', 'value', r.soil) END),
      (4, CASE WHEN jsonb_array_length(r.dmg) > 0
               THEN jsonb_build_object('svc', 'cosmetic_repair', 'read', 'body_damage', 'value', r.dmg) END),
      (5, CASE WHEN (jsonb_typeof(r.ub) = 'string' AND (r.ub #>> '{}') NOT IN ('clear', 'not_modeled'))
                 OR (jsonb_typeof(r.ub) = 'object' AND COALESCE(r.ub ->> 'finding', 'clear') NOT IN ('clear', 'not_modeled'))
               THEN jsonb_build_object('svc', 'fault_repair', 'read', 'underbody', 'value', r.ub) END)
    ) AS x(ord, f)
   WHERE x.f IS NOT NULL
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_arch_raise_needs(p_pass_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
-- 0858: an arrival pass's reading adds the needs it finds to the car's open visit, as required work, and marks a step
-- already there with the pass that found it. It never removes or lowers a need and never moves or releases the car
-- (rule 9). A failure here never fails the pass: it warns and returns.
DECLARE
  g         public.ottoq_gate_passes%ROWTYPE;
  v_atoms   jsonb;
  v_status  text;
  v_found   jsonb;
  f         jsonb;
  v_ord     bigint;
  v_mark    jsonb;
  v_atom    jsonb;
  v_added   jsonb := '[]'::jsonb;
  v_marked  jsonb := '[]'::jsonb;
BEGIN
  SELECT * INTO g FROM public.ottoq_gate_passes WHERE pass_id = p_pass_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'no such pass');
  END IF;
  IF g.direction <> 'in' THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'the exit arch confirms and raises nothing');
  END IF;
  IF NOT public.ottoq_arch_measured_needs(g.sim_run_id) THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'arch_measured_needs is off');
  END IF;
  IF g.visit_id IS NULL THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'no visit');
  END IF;
  SELECT vn.atoms, vn.status INTO v_atoms, v_status
    FROM public.ottoq_visit_needs vn WHERE vn.visit_id = g.visit_id FOR UPDATE;
  IF v_status IS DISTINCT FROM 'open' AND v_status IS DISTINCT FROM 'in_progress' THEN
    RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'the visit is ' || COALESCE(v_status, 'gone'));
  END IF;
  IF jsonb_typeof(v_atoms) IS DISTINCT FROM 'array' THEN v_atoms := '[]'::jsonb; END IF;

  v_found := public.ottoq_arch_found_needs(g.readings, g.sim_run_id);
  FOR f IN SELECT e FROM jsonb_array_elements(v_found) e LOOP
    v_mark := jsonb_build_object('measured_by', jsonb_build_object(
                'pass_id', g.pass_id, 'arch', g.arch, 'read', f -> 'read', 'value', f -> 'value',
                'reading_source', g.reading_source, 'at', g.passed_at));
    SELECT min(x.o) INTO v_ord
      FROM jsonb_array_elements(v_atoms) WITH ORDINALITY x(e, o)
     WHERE x.e ->> 'svc' = f ->> 'svc' AND COALESCE(x.e ->> 'status', 'pending') NOT IN ('done', 'cancelled');
    IF v_ord IS NOT NULL THEN
      -- the step is on the visit: it stays required, and says what found it
      SELECT jsonb_agg(CASE WHEN x.o = v_ord THEN x.e || jsonb_build_object('must_do', true) || v_mark ELSE x.e END
                       ORDER BY x.o)
        INTO v_atoms FROM jsonb_array_elements(v_atoms) WITH ORDINALITY x(e, o);
      v_marked := v_marked || jsonb_build_array(f ->> 'svc');
    ELSIF f ->> 'svc' = 'cosmetic_repair' THEN
      NULL;  -- 0858 §2: body damage marks a cosmetic repair already on the visit and adds none; the owner decides
    ELSE
      -- the step is not on the visit: it is added as required work, in the shape ottoq.ottoq_derive_visit_needs writes it
      v_atom := CASE f ->> 'svc'
        WHEN 'tire_replacement' THEN jsonb_build_object(
          'svc', 'tire_replacement', 'must_do', true, 'deferrable', false,
          'est_min', public.ottoq_tire_job_minutes('tire_replacement'), 'concurrency', 'bay', 'requires_bay', 'service_bay',
          'carryover_eligible', false, 'tread_mm', f -> 'value')
        WHEN 'sensor_clean' THEN jsonb_build_object(
          'svc', 'sensor_clean', 'must_do', true, 'deferrable', false, 'est_min', 5, 'concurrency', 'exterior',
          'confidence', 1.0, 'confirm_required', false)
        WHEN 'exterior_wash' THEN jsonb_build_object(
          'svc', 'exterior_wash', 'must_do', true, 'deferrable', false, 'est_min', 9, 'concurrency', 'bay',
          'requires_bay', 'wash_bay', 'carryover_eligible', true)
        WHEN 'fault_repair' THEN jsonb_build_object(
          'svc', 'fault_repair', 'must_do', true, 'deferrable', false, 'est_min', 60, 'concurrency', 'bay',
          'requires_bay', 'service_bay', 'requires_tech_greenlight', true)
      END;
      IF v_atom IS NULL THEN CONTINUE; END IF;
      v_atom := v_atom || jsonb_build_object(
          'status', 'pending', 'raised_in_depot', true, 'raised_by', 'arrival_arch',
          'why', 'The arrival arch read the car as it came in (' || (f ->> 'read') || ' ' || (f ->> 'value')
                 || ') and found this needed (0858).') || v_mark;
      v_atoms := v_atoms || jsonb_build_array(v_atom);
      v_added := v_added || jsonb_build_array(f ->> 'svc');
      PERFORM public.ottoq_record_event(
        p_actor_type => 'external_sensor', p_event_type => 'gate.need_found', p_entity_type => 'vehicle',
        p_entity_id => g.vehicle_id,
        p_payload => jsonb_build_object('pass_id', g.pass_id, 'visit_id', g.visit_id, 'svc', f ->> 'svc',
                                        'read', f -> 'read', 'value', f -> 'value', 'passed_at', g.passed_at,
                                        'reading_source', g.reading_source),
        p_actor_id => g.arch, p_fleet_operator_id => g.fleet_operator_id, p_depot_id => g.depot_id,
        p_parent_event_id => g.event_id, p_ingest_source => 'kernel', p_signing_key_id => g.signature_key_id,
        p_data_source => g.data_source, p_sim_run_id => g.sim_run_id);
    END IF;
  END LOOP;

  IF jsonb_array_length(v_added) > 0 OR jsonb_array_length(v_marked) > 0 THEN
    UPDATE public.ottoq_visit_needs SET atoms = v_atoms WHERE visit_id = g.visit_id;
  END IF;
  RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', true, 'visit_id', g.visit_id, 'found', v_found,
                            'added', v_added, 'marked', v_marked);
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '0858 arch raise needs for pass %: %', p_pass_id, SQLERRM;
  RETURN jsonb_build_object('pass_id', p_pass_id, 'acted', false, 'why', 'error: ' || SQLERRM);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_cabin_post_stops(p_sim_run_id uuid, p_depot uuid, p_clock timestamp with time zone, p_tick bigint, p_snapshot uuid, p_floor_only boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  r record; v_cycle numeric; v_until timestamptz; v_floor numeric;
  v_stall uuid; v_visit uuid; v_bkg uuid; v_cmd uuid; v_ok boolean;
  v_ctx jsonb; v_prop jsonb; v_blocks int; v_codes text[]; v_rules jsonb;
  v_swept int := 0; v_released int := 0; v_dropped int := 0; v_seated int := 0; v_no_post int := 0; v_refused int := 0;
  v_due_clean boolean := false; v_in_line boolean := false; v_head_key numeric; v_head_first boolean;   -- 0822
BEGIN
  -- 0817. Called twice in a decide tick, and only with the wash bay exterior only.
  --   p_floor_only TRUE, before the charge step (3): the housekeeping (a wash bay held for cabin work is released; a
  --     finished stop frees its post), then a stop for each car that has waited the floor for one.
  --   p_floor_only FALSE, after the charge step and the gate intake: a stop for every other waiting car, on a post
  --     the charge step left free.
  IF p_sim_run_id IS NULL OR p_depot IS NULL OR p_clock IS NULL
     OR NOT public.ottoq_wash_bay_exterior_only(p_sim_run_id) THEN
    RETURN jsonb_build_object('on', false);
  END IF;
  v_cycle := 2 * GREATEST(0, COALESCE(public.ottoq_policy_get(p_sim_run_id, 'cabin_robot_deep_side_min', 5.0), 5.0))
             + GREATEST(0, COALESCE(public.ottoq_policy_get(p_sim_run_id, 'cabin_robot_motion_min', 0.8), 0.8));
  -- the program, and the ticks either side of it: the command is confirmed a tick after it is issued, the arm starts
  -- on the pass after that, and the post is freed on the decide tick after the arm is home
  v_until := p_clock + make_interval(secs => (round((v_cycle + 4) * 60))::double precision);
  v_floor := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_wait_floor_min', 90), 90);
  IF v_floor <= 0 THEN v_floor := 90; END IF;

  -- 0822: read once, in the step's first call of the tick. (a) is a clean that is due done during the charge.
  -- (b) is the head of the charge line as the kernel's own order holds it: with no car on immediate dispatch or at
  -- the floor in it, a waiting cabin car whose ratio is at least the line's highest goes before the charge step.
  IF p_floor_only THEN
    BEGIN
      v_due_clean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'cabin_clean_when_due_at_charge', 0), 0) >= 1;
      IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'cabin_stop_in_charge_line', 0), 0) >= 1 THEN
        SELECT COALESCE(bool_or(o.immediate OR k.floor_key IS NOT NULL), false),
               max(k.minutes_key) FILTER (WHERE NOT o.immediate AND k.floor_key IS NULL)
          INTO v_head_first, v_head_key
          FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, p_depot, p_clock) o
          JOIN public.ottoq_charge_order_keys(p_sim_run_id, p_depot, p_clock) k ON k.vehicle_id = o.vehicle_id
         WHERE NOT COALESCE(o.holds_charger, false);
        v_in_line := NOT COALESCE(v_head_first, false) AND v_head_key IS NOT NULL AND v_cycle > 0;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0822 cabin stop, the charge line''s head: % %', SQLSTATE, SQLERRM;
      v_due_clean := false; v_in_line := false;
    END;
  END IF;

  IF p_floor_only THEN
    -- (c) a wash bay held for cabin work is released
    UPDATE public.ottoq_stall_bookings b
       SET state = 'released', released_at = p_clock, release_reason = 'cabin_work_is_the_posts_arm'
      FROM public.stalls s
     WHERE s.id = b.stall_id AND s.depot_id = p_depot AND s.stall_type::text = 'wash_bay'
       AND b.sim_run_id = p_sim_run_id AND b.purpose = 'detail' AND b.state = 'held';
    GET DIAGNOSTICS v_swept = ROW_COUNT;

    -- (d) a stop that has ended frees its post. A stop is its mark on an atom: done, the arm is home; pending on the
    -- post for 20 minutes, or off the post for 3, the stop did not happen (the command was refused, or the car was
    -- moved), and the atom goes back to waiting for one.
    FOR r IN
      SELECT vn.visit_id, vn.vehicle_id, v.current_stall_id,
             x.e->>'cabin_stop_stall_id' AS stop_stall, COALESCE(x.e->>'status','pending') AS a_status,
             (x.e->>'cabin_stop_at')::timestamptz AS stop_at
        FROM public.ottoq_visit_needs vn
        JOIN public.vehicles v ON v.id = vn.vehicle_id
        CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) x(e)
       WHERE vn.depot_id = p_depot AND vn.sim_run_id = p_sim_run_id
         AND x.e ? 'cabin_stop_stall_id'
       ORDER BY vn.vehicle_id, vn.visit_id
    LOOP
      IF r.a_status = 'in_progress' THEN CONTINUE; END IF;
      IF r.a_status = 'pending' THEN
        IF r.current_stall_id::text = r.stop_stall AND p_clock < r.stop_at + interval '20 minutes' THEN CONTINUE; END IF;
        IF r.current_stall_id::text IS DISTINCT FROM r.stop_stall AND p_clock < r.stop_at + interval '3 minutes' THEN
          CONTINUE;
        END IF;
        v_dropped := v_dropped + 1;
      ELSE
        v_released := v_released + 1;
      END IF;
      PERFORM public.ottoq_cabin_stop_release(p_sim_run_id, r.vehicle_id, r.visit_id, r.stop_stall::uuid, p_clock);
    END LOOP;
  END IF;

  -- 0820 (c): a parked car that still has its charge to do, whose deep clean the needs card raised with no atom on
  -- the visit, gets the atom now. Its charge is then seated only on a fast-charger post
  -- (public.ottoq_charge_needs_cleaning_post), and that post's arm does the clean during the charge.
  -- 0821: in the step's FIRST call of the tick, before the charge cursor and the gate intake, and for a car at the
  -- gate or already charging as well as a parked one. On run 0e3cc3c2 six cars went from the gate straight to a
  -- charger with no atom, and each made a second trip to a post for the clean.
  IF p_floor_only THEN
    FOR r IN
      SELECT c.vehicle_id
        FROM public.ottoq_vehicle_needs_card c
        JOIN public.vehicles v ON v.id = c.vehicle_id
       WHERE c.depot_id = p_depot AND v.home_depot_id = p_depot AND v.category = 'autonomous'
         AND v.current_state::text IN ('staged_awaiting_service', 'arrived_at_gate', 'charging_dcfc')
         AND ('interior_deep_clean' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
              -- 0822 (a): or the clean is due, and the car is going to a post to charge anyway
              OR (v_due_clean AND c.cabin_urgency IN ('due', 'overdue', 'critical')))
         AND v.current_soc < COALESCE((SELECT vn.target_soc FROM public.ottoq_visit_needs vn
                 WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress')
                   AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                       = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                 ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), public.ottoq_default_target_soc()) - 1
         AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                          WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id
                            AND vn.status IN ('open','in_progress') AND a->>'svc' = 'interior_deep_clean'
                            AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))
       ORDER BY c.vehicle_id
       LIMIT 20
    LOOP
      PERFORM public.ottoq_cabin_stop_mark(p_sim_run_id, p_depot, r.vehicle_id, p_clock, NULL);
    END LOOP;
  END IF;

  -- (d), (e) the cars that wait for a stop: parked, fit to move, no charge to do, and an interior deep clean to do
  FOR r IN
    SELECT q.* FROM (
      SELECT v.id AS vehicle_id, v.fleet_operator_id, v.current_stall_id AS prev_stall,
             EXTRACT(epoch FROM (p_clock - v.last_state_change)) / 60.0 AS wait_min, v.last_state_change,
             EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                      WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id AND vn.status IN ('open','in_progress')
                        AND a->>'svc' = 'interior_deep_clean' AND COALESCE(a->>'status','pending') = 'pending'
                        AND NOT COALESCE((a->>'confirm_required')::boolean, false)) AS has_atom
        FROM public.vehicles v
       WHERE v.home_depot_id = p_depot AND v.category = 'autonomous'
         AND v.current_state = 'staged_awaiting_service'
         AND NOT public.ottoq_vehicle_fault_open(v.config)
         AND NOT public.ottoq_vehicle_is_tethered(v.id, p_clock)
         AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
         AND COALESCE(public.ottoq_approach_zone(v.id, p_sim_run_id), 'B') <> 'C'
         -- the charge cursor's own line (0493), so a car is the charge step's or this step's, never both
         AND NOT (v.current_soc < COALESCE((SELECT vn.target_soc FROM public.ottoq_visit_needs vn
                     WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress')
                       AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                           = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                     ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), public.ottoq_default_target_soc()) - 1)
         -- nothing else sent this car to a stall this tick (0493's guard)
         AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc
                          WHERE vc.vehicle_id = v.id AND vc.sim_run_id = p_sim_run_id
                            AND vc.issued_at = p_clock AND vc.status = 'issued' AND vc.payload ? 'stall_id')
         -- no stop already under way for it, and no arm at work in it
         AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                          WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id
                            AND vn.status IN ('open','in_progress')
                            AND (a ? 'cabin_stop_stall_id'
                                 OR (a->>'status' = 'in_progress' AND a->>'performed_by' = 'stall_cabin_robot')))
    ) q
    WHERE (NOT p_floor_only OR q.wait_min >= v_floor
           -- 0822 (b): or it is this car's turn by the charge line's own ratio
           OR (v_in_line AND (q.wait_min + v_cycle) / v_cycle >= v_head_key))
      AND (q.has_atom
           -- the needs card's own finding, with no atom yet on the visit (§1 (a)). Read only on the second call: the
           -- first then finds the atom the second wrote.
           OR (NOT p_floor_only
               AND NOT EXISTS (SELECT 1 FROM public.ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
                                WHERE vn.vehicle_id = q.vehicle_id AND vn.sim_run_id = p_sim_run_id
                                  AND vn.status IN ('open','in_progress') AND a->>'svc' = 'interior_deep_clean'
                                  AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))
               AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_needs_card c
                            WHERE c.depot_id = p_depot AND c.vehicle_id = q.vehicle_id
                              AND 'interior_deep_clean' = ANY (COALESCE(c.must_do_now, '{}'::text[])))))
    ORDER BY q.last_state_change ASC NULLS FIRST, q.vehicle_id
    LIMIT 10
  LOOP
    -- a post free on the floor, on the calendar for the whole stop, its charger fit, and one the command door accepts
    -- 0820: the step reads the floor and the calendar itself, because the shared candidate source leaves out every
    -- post whose charger is Faulted (0372), and a cabin stop does not use the charger (Chase, 2026-11-12). A faulted
    -- post is taken first, so a working charger is left for a car that must charge.
    SELECT s.id INTO v_stall
      FROM public.stalls s
      JOIN public.ottoq_ocpp_chargers ch ON ch.charger_id = s.ocpp_charger_id
     WHERE s.depot_id = p_depot AND s.stall_type::text = 'dcfc'
       AND s.current_vehicle_id IS NULL AND s.status NOT IN ('maintenance','closed')
       AND (s.reserved_by IS NULL OR s.reserved_by = r.vehicle_id OR s.reservation_expires_at <= p_clock)
       AND ch.station_state::text IN ('Available', 'Faulted')
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_stall_bookings b
                        WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id
                          AND b.state IN ('held','active','done','interrupted')
                          AND b.during && tstzrange(p_clock, v_until, '[)'))
       AND COALESCE((ottoq.ottoq_validate_assignment(r.vehicle_id, s.id, 'proceed_to_stall', p_clock, p_sim_run_id)->>'ok')::boolean, false)
     ORDER BY (ch.station_state::text = 'Faulted') DESC, s.stall_code, s.id LIMIT 1;
    IF v_stall IS NULL THEN
      -- no post now. The clean is still written to the visit, so the car is held for it and is found next tick.
      IF NOT r.has_atom THEN PERFORM public.ottoq_cabin_stop_mark(p_sim_run_id, p_depot, r.vehicle_id, p_clock, NULL); END IF;
      v_no_post := v_no_post + 1;
      CONTINUE;
    END IF;

    v_ctx := public.ottoq_build_decision_context('task_start', 'vehicle', r.vehicle_id, p_depot, p_clock)
             || jsonb_build_object('need', 'interior_deep_clean', 'lane', 'detail', 'stall_type', 'dcfc',
                                   'purpose', 'detail', 'service', 'detail', 'requires_charging', 'false',
                                   'cabin_post_stop', true, 'cabin_stop_post', v_stall, 'wait_min', round(r.wait_min::numeric, 1),
                                   -- 0821: the charger of the post, as it reads when the car is seated
                                   'cabin_stop_post_charger',
                                   (SELECT ch.station_state::text FROM public.stalls sp
                                      JOIN public.ottoq_ocpp_chargers ch ON ch.charger_id = sp.ocpp_charger_id
                                     WHERE sp.id = v_stall),
                                   'waited_the_floor', (p_floor_only AND r.wait_min >= v_floor),
                                   'in_its_turn_in_the_charge_line', (p_floor_only AND r.wait_min < v_floor));
    v_prop := jsonb_build_object('abstain', false, 'verb', 'assign_stall', 'resolved_action_context', 'stall_assignment',
                                 'source', 'cabin_post_stop', 'vehicle_id', r.vehicle_id, 'stall_type', 'dcfc',
                                 'stall_id', v_stall, 'purpose', 'detail', 'need', 'interior_deep_clean', 'requested_kw', 0);
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code', rule_code, 'passed', passed, 'reason', reason,
                                        'enforcement_taken', enforcement_taken, 'severity', severity))
      INTO v_blocks, v_codes, v_rules
      FROM public.ottoq_shield_probe('task_start', 'vehicle', r.vehicle_id, v_ctx, r.fleet_operator_id, p_depot);

    v_ok := COALESCE(v_blocks, 0) = 0;
    v_visit := NULL; v_bkg := NULL; v_cmd := NULL;
    IF v_ok THEN
      v_visit := public.ottoq_cabin_stop_mark(p_sim_run_id, p_depot, r.vehicle_id, p_clock, v_stall);
      v_ok := v_visit IS NOT NULL AND public.ottoq_reserve_stall(v_stall, r.vehicle_id, p_clock, 900);
    END IF;
    IF v_ok THEN
      v_bkg := ottoq.ottoq_record_enacted_booking(p_sim_run_id, v_stall, r.vehicle_id, p_clock, NULL, p_clock, v_until,
                                                  'detail', 'needs_card');
      v_ok := v_bkg IS NOT NULL;
    END IF;
    IF v_ok THEN
      v_cmd := ottoq.ottoq_emit_vehicle_command(p_sim_run_id, p_depot, r.vehicle_id, 'proceed_to_stall',
                 jsonb_build_object('stall_id', v_stall, 'new_state', 'charge_complete_holding', 'booking_id', v_bkg,
                                    'purpose', 'detail', 'reason', 'cabin_post_stop', 'need', 'interior_deep_clean'),
                 p_clock);
      v_ok := v_cmd IS NOT NULL
              AND EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc WHERE vc.command_id = v_cmd AND vc.status = 'issued');
    END IF;
    IF v_ok THEN
      -- the staging stall the car leaves: its booking ends now, as every move to a next leg ends one (0197)
      IF r.prev_stall IS NOT NULL AND r.prev_stall <> v_stall THEN
        UPDATE public.ottoq_stall_bookings
           SET state = 'done', released_at = p_clock, release_reason = 'vehicle_moved_to_next_leg',
               during = tstzrange(lower(during),
                                  GREATEST(lower(during) + interval '1 second', LEAST(upper(during), p_clock)), '[)')
         WHERE sim_run_id = p_sim_run_id AND stall_id = r.prev_stall AND vehicle_id = r.vehicle_id
           AND state IN ('held','active') AND lower(during) < p_clock;
      END IF;
      v_seated := v_seated + 1;
    ELSE
      IF v_visit IS NOT NULL THEN
        PERFORM public.ottoq_cabin_stop_release(p_sim_run_id, r.vehicle_id, v_visit, v_stall, p_clock);
      END IF;
      v_refused := v_refused + 1;
    END IF;

    BEGIN
      INSERT INTO public.ottoq_decisions (sim_run_id, tick_seq, sim_clock, depot_id, snapshot_id, action_context,
             resolved_action_context, entity_type, entity_id, context_frame, proposed_action, enacted_action,
             overridden, override_rule_codes, rule_results, safe_default_taken, outcome_status)
      VALUES (p_sim_run_id, p_tick, p_clock, p_depot, p_snapshot, 'task_start', 'task_start', 'vehicle', r.vehicle_id,
              v_ctx, v_prop,
              CASE WHEN v_ok THEN v_prop || jsonb_build_object('booking_id', v_bkg, 'command_id', v_cmd, 'visit_id', v_visit,
                                                               'until', v_until)
                   ELSE jsonb_build_object('verb', 'hold_no_space',
                          'reason', CASE WHEN COALESCE(v_blocks, 0) > 0 THEN 'shield_block' ELSE 'cabin_stop_not_seated' END) END,
              COALESCE(v_blocks, 0) > 0, COALESCE(v_codes, '{}'::text[]), COALESCE(v_rules, '[]'::jsonb),
              COALESCE(v_blocks, 0) > 0,
              CASE WHEN v_ok THEN 'enacted' WHEN COALESCE(v_blocks, 0) > 0 THEN 'overridden_to_default'
                   ELSE 'noop_no_candidate' END);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0817 cabin stop decision row (vehicle %): % %', r.vehicle_id, SQLSTATE, SQLERRM;
    END;
  END LOOP;

  RETURN jsonb_build_object('on', true, 'floor_only', p_floor_only, 'bay_holds_released', v_swept,
                            'stops_ended', v_released, 'stops_dropped', v_dropped, 'seated', v_seated,
                            'no_post', v_no_post, 'not_seated', v_refused);
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_card_work_mark(p_sim_run_id uuid, p_depot uuid, p_vehicle uuid, p_clock timestamp with time zone, p_may_open boolean)
 RETURNS text[]
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_owed text[]; v_visit uuid; v_meta jsonb; v_deep uuid; v_key text; r record;
  v_atoms jsonb := '[]'::jsonb; v_written text[] := '{}'::text[];
BEGIN
  -- 0866 (CLAUDE.md rule 9, G554): what public.ottoq_card_work_owed finds goes on the car's newest open visit of the run
  -- (the one the visit starter and the bay exits read) as must-do, not deferrable atoms, shaped as the depot's own
  -- in-depot atoms (ottoq_add_fault_repair, 0555). An interior deep clean goes on through ottoq_cabin_stop_mark (0817),
  -- so the cleaning arm of a post does it. With no open visit, p_may_open opens one whose whole content is the card's
  -- work; without it nothing is written. A visit read is stamped in meta.card_work, which the departure recheck's
  -- section (0) reads as "checked". Returns the services written.
  v_owed := public.ottoq_card_work_owed(p_vehicle, p_sim_run_id, p_clock);
  SELECT n.visit_id, n.meta INTO v_visit, v_meta
    FROM public.ottoq_visit_needs n
   WHERE n.vehicle_id = p_vehicle AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
   ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1;

  IF cardinality(v_owed) = 0 OR (v_visit IS NULL AND NOT p_may_open) THEN
    IF v_visit IS NOT NULL AND NOT (COALESCE(v_meta, '{}'::jsonb) ? 'card_work') THEN
      UPDATE public.ottoq_visit_needs
         SET meta = COALESCE(meta, '{}'::jsonb) || jsonb_build_object('card_work',
               jsonb_build_object('at', p_clock, 'owed', to_jsonb(v_owed), 'written', '[]'::jsonb))
       WHERE visit_id = v_visit;
    END IF;
    RETURN '{}'::text[];
  END IF;

  FOR r IN SELECT o.svc, cp.lane, GREATEST(1, round(COALESCE(cp.est_min_default, 10)))::int AS est
             FROM unnest(v_owed) AS o(svc)
             JOIN public.service_cadence_policy cp ON cp.svc = o.svc AND cp.is_active
            WHERE o.svc <> 'interior_deep_clean'
            ORDER BY cp.sequence_order, o.svc
  LOOP
    v_atoms := v_atoms || jsonb_build_array(
      jsonb_build_object(
        'svc', r.svc, 'must_do', true, 'deferrable', false, 'est_min', r.est, 'status', 'pending',
        'concurrency', CASE WHEN r.lane IN ('wash_bay', 'detail', 'service_bay') THEN 'bay' ELSE r.lane END,
        'carryover_eligible', false, 'raised_in_depot', true, 'raised_by', 'needs_card',
        'why', format('The needs card grades %s must-do and no open visit carried it, so OTTO-Q put it on the visit. '
                      || 'The car does not leave until it is done (CLAUDE.md rule 9, 0866).', replace(r.svc, '_', ' ')))
      || CASE WHEN r.lane IN ('wash_bay', 'service_bay') THEN jsonb_build_object('requires_bay', r.lane) ELSE '{}'::jsonb END
      || CASE r.svc WHEN 'software_update'    THEN jsonb_build_object('blocks_dispatch_while_running', true)
                    WHEN 'item_retrieval'     THEN jsonb_build_object('confirm_required', false, 'confidence', 1)
                    WHEN 'sensor_calibration' THEN jsonb_build_object('interval_due', true)
                    WHEN 'mechanical_pm'      THEN jsonb_build_object('interval_due', true)
                    ELSE '{}'::jsonb END);
    v_written := v_written || r.svc;
  END LOOP;

  IF jsonb_array_length(v_atoms) > 0 THEN
    IF v_visit IS NOT NULL THEN
      UPDATE public.ottoq_visit_needs SET atoms = COALESCE(atoms, '[]'::jsonb) || v_atoms WHERE visit_id = v_visit;
    ELSE
      -- no open visit in the run (a car on the depot when its run began, or one whose visit has closed): open one
      v_key := p_vehicle::text || ':nc:' || to_char(p_clock AT TIME ZONE 'UTC', 'YYYYMMDDHH24MISS');
      INSERT INTO public.ottoq_visit_needs (vehicle_id, sim_run_id, depot_id, arrived_at, visit_key, archetype, urgency,
                                            atoms, status, source, meta)
      VALUES (p_vehicle, p_sim_run_id, p_depot, p_clock, v_key, 'K_needs_card_work', 'standard', v_atoms, 'open',
              'needs_card_work', jsonb_build_object('generator', 'ottoq_card_work_mark'))
      ON CONFLICT (vehicle_id, visit_key, (COALESCE(sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)))
      DO UPDATE SET atoms = EXCLUDED.atoms, status = 'open', meta = EXCLUDED.meta
      RETURNING visit_id INTO v_visit;
    END IF;
  END IF;

  IF 'interior_deep_clean' = ANY (v_owed) THEN
    v_deep := public.ottoq_cabin_stop_mark(p_sim_run_id, p_depot, p_vehicle, p_clock, NULL);
    IF v_deep IS NOT NULL THEN
      v_written := v_written || 'interior_deep_clean'::text;
      v_visit := COALESCE(v_visit, v_deep);
    END IF;
  END IF;

  IF v_visit IS NOT NULL THEN
    UPDATE public.ottoq_visit_needs
       SET meta = COALESCE(meta, '{}'::jsonb) || jsonb_build_object('card_work',
             jsonb_build_object('at', p_clock, 'owed', to_jsonb(v_owed), 'written', to_jsonb(v_written)))
     WHERE visit_id = v_visit;
  END IF;
  RETURN v_written;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_card_work_owed(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamp with time zone)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  -- 0866 (CLAUDE.md rule 9, G554): the services public.ottoq_vehicle_needs_card grades must-do for the car at p_clock,
  -- of the seven it raises that are neither the charge nor a tire job (0845), read as the card reads them (the profile
  -- row, and the run's wear ledger for calibration hours and maintenance km, 0847), less every service already on an
  -- open visit of the run, in any status. The card view materializes every car; this reads one. 0866 V2 M2 asserts the
  -- two agree on every car at the twin depot. mechanical_pm reads the maintenance cycle and the brakes, as the card does: a
  -- maintenance visit renews worn brakes (0870, G556).
  WITH b AS (
    SELECT p.vehicle_id, p.exterior_soil_level, p.cabin_condition, p.last_wash_at, p.wash_interval_h,
           p.last_deep_clean_at, p.deep_clean_interval_h, p.calib_interval_h, p.last_calibration_at, p.sensor_health_pct,
           p.software_version, p.sw_target_version, p.odometer_km, p.pm_interval_km, p.km_at_last_pm,
           p.worst_fault_severity, p.item_retrieval_pending, p.brake_wear_pct,
           w.drive_hours_total AS w_h, w.hours_at_last_calibration AS w_h_cal,
           w.drive_km_total AS w_km, w.km_at_last_pm AS w_km_pm,
           NULLIF(v.config ->> 'calib_interval_h', '')::numeric AS cfg_calib_h,
           NULLIF(v.config ->> 'pm_interval_km', '')::numeric AS cfg_pm_km
      FROM public.vehicle_need_profile p
      JOIN public.vehicles v ON v.id = p.vehicle_id
      LEFT JOIN public.ottoq_vehicle_wear w ON w.vehicle_id = p.vehicle_id AND w.sim_run_id = p_sim_run_id
     WHERE p.vehicle_id = p_vehicle_id
  ), r AS (
    SELECT b.*,
           round(EXTRACT(epoch FROM p_clock - b.last_wash_at) / 3600.0 / NULLIF(b.wash_interval_h, 0::numeric), 3) AS wash_ratio,
           round(EXTRACT(epoch FROM p_clock - b.last_deep_clean_at) / 3600.0 / NULLIF(b.deep_clean_interval_h, 0::numeric), 3) AS deep_ratio,
           round(CASE WHEN b.w_h IS NOT NULL
                      THEN (b.w_h - COALESCE(b.w_h_cal, 0::numeric)) / NULLIF(COALESCE(b.cfg_calib_h, b.calib_interval_h), 0::numeric)
                      ELSE EXTRACT(epoch FROM p_clock - b.last_calibration_at) / 3600.0 / NULLIF(b.calib_interval_h, 0::numeric) END, 3) AS calib_ratio,
           round(CASE WHEN b.w_km IS NOT NULL
                      THEN (b.w_km - COALESCE(b.w_km_pm, 0::numeric)) / NULLIF(COALESCE(b.cfg_pm_km, b.pm_interval_km), 0::numeric)
                      ELSE GREATEST(0::numeric, b.odometer_km - COALESCE(b.km_at_last_pm, 0::numeric)) / NULLIF(b.pm_interval_km, 0::numeric) END, 3) AS pm_ratio
      FROM b
  ), c AS (
    SELECT x.svc
      FROM r CROSS JOIN LATERAL (VALUES
        ('exterior_wash',
         public.ottoq_urgency_max(public.ottoq_service_urgency('exterior_wash', r.wash_ratio),
           CASE WHEN r.exterior_soil_level >= 0.85 THEN 'overdue' WHEN r.exterior_soil_level >= 0.65 THEN 'due'
                WHEN r.exterior_soil_level >= 0.45 THEN 'due_soon' ELSE 'ok' END), true),
        ('interior_deep_clean',
         public.ottoq_urgency_max(public.ottoq_service_urgency('interior_deep_clean', r.deep_ratio),
           CASE WHEN r.cabin_condition = 'biohazard' THEN 'critical' WHEN r.cabin_condition = 'soiled' THEN 'overdue'
                WHEN r.cabin_condition = 'light_litter' THEN 'due_soon' ELSE 'ok' END), true),
        -- 0869 (G565): calibration on its own interval. Sensor health under 89% grades it due on the card, and nothing
        -- raises sensor health in the twin (G559), so a hold for it would never end; it was never a must-do.
        ('sensor_calibration', public.ottoq_service_urgency('sensor_calibration', r.calib_ratio), true),
        -- 0870 (G556): the maintenance cycle or the brakes, as the card grades them; a maintenance visit renews worn brakes
        ('mechanical_pm', public.ottoq_urgency_max(public.ottoq_service_urgency('mechanical_pm', r.pm_ratio),
                                                   public.ottoq_brake_urgency(r.brake_wear_pct)), true),
        ('fault_repair',
         public.ottoq_service_urgency('fault_repair',
           CASE WHEN r.worst_fault_severity = 1 THEN 2.00 WHEN r.worst_fault_severity <= 3 THEN 1.30
                WHEN r.worst_fault_severity <= 5 THEN 0.80 ELSE 0.00 END),
         COALESCE(r.worst_fault_severity::integer, 99) <= 3),
        ('software_update',
         public.ottoq_service_urgency('software_update',
           CASE WHEN NOT r.software_version IS DISTINCT FROM r.sw_target_version THEN 0.00
                WHEN r.software_version = '2026.26.2' THEN 1.30 ELSE 0.80 END),
         r.software_version IS DISTINCT FROM r.sw_target_version),
        ('item_retrieval', CASE WHEN r.item_retrieval_pending THEN 'due' ELSE 'ok' END, r.item_retrieval_pending)
      ) x(svc, urg, applies)
     WHERE x.applies AND public.ottoq_service_must_do(x.svc, x.urg)
  )
  SELECT COALESCE(array_agg(c.svc ORDER BY c.svc), '{}'::text[])
    FROM c
   WHERE NOT EXISTS (
           SELECT 1
             FROM public.ottoq_visit_needs vn
             CROSS JOIN LATERAL jsonb_array_elements(COALESCE(vn.atoms, '[]'::jsonb)) a
            WHERE vn.vehicle_id = p_vehicle_id AND vn.status IN ('open', 'in_progress')
              AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
              AND a->>'svc' = c.svc)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_challenger_taper_tax(p_run uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  -- 0532: charger-minutes spent on cars at or above the deploy floor (and above 85%) while cars waited for a charger.
  -- Waiting is 0501's definition over the day: a visit that arrived owing a charge waits until its first session before
  -- the car's next dispatch, or to the horizon while still owed. When a session crossed a level is read from the
  -- signed SoC stream. MATERIALIZED where a CTE feeds the per-minute counts (0397 §2).
  WITH r AS MATERIALIZED (SELECT sim_run_id, sim_clock_start, sim_clock_current FROM public.ottoq_sim_runs WHERE sim_run_id = p_run),
  fl AS MATERIALIZED (SELECT public.ottoq_policy_get(p_run, 'deploy_floor_soc', 80) AS v),
  soc AS MATERIALIZED (
    SELECT e.entity_id AS car, e.sim_clock_at AS t, (e.payload->'diff'->'current_soc'->>'to')::numeric AS s
      FROM public.ottoq_events e
     WHERE e.sim_run_id = p_run AND (e.event_type || '') = 'vehicle.state_changed' AND e.payload->'diff' ? 'current_soc'),
  sess AS MATERIALIZED (
    SELECT os.id, os.vehicle_id AS car, st.stall_type::text AS kind, os.started_at AS t0,
           COALESCE(os.ended_at, r.sim_clock_current) AS t1, os.soc_start
      FROM public.ocpp_sessions os JOIN public.stalls st ON st.id = os.stall_id, r
     WHERE os.sim_run_id = p_run AND COALESCE(os.ended_at, r.sim_clock_current) > os.started_at),
  cr AS MATERIALIZED (
    SELECT s.*,
           CASE WHEN s.soc_start >= (SELECT v FROM fl) THEN s.t0
                ELSE (SELECT min(x.t) FROM soc x WHERE x.car = s.car AND x.t >= s.t0 AND x.t < s.t1 AND x.s >= (SELECT v FROM fl)) END AS t80,
           CASE WHEN s.soc_start >= 85 THEN s.t0
                ELSE (SELECT min(x.t) FROM soc x WHERE x.car = s.car AND x.t >= s.t0 AND x.t < s.t1 AND x.s >= 85) END AS t85
      FROM sess s),
  v AS (
    SELECT vn.vehicle_id, vn.arrived_at, (SELECT a FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge' LIMIT 1) AS ca
      FROM public.ottoq_visit_needs vn, r
     WHERE vn.sim_run_id = p_run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= r.sim_clock_current
       AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge')),
  w AS MATERIALIZED (
    SELECT v.vehicle_id AS car, v.arrived_at AS w0,
           COALESCE((SELECT min(o.started_at) FROM public.ocpp_sessions o
                      WHERE o.sim_run_id = p_run AND o.vehicle_id = v.vehicle_id AND o.started_at >= v.arrived_at
                        AND o.started_at < COALESCE((SELECT min(d.dispatched_at) FROM public.ottoq_vehicle_dispatches d
                                                      WHERE d.sim_run_id = p_run AND d.vehicle_id = v.vehicle_id
                                                        AND d.dispatched_at > v.arrived_at), 'infinity')),
                    CASE WHEN COALESCE(v.ca->>'status', 'open') NOT IN ('done', 'skipped', 'cancelled')
                         THEN (SELECT sim_clock_current FROM r) END) AS w1
      FROM v),
  mins AS (SELECT gs AS m FROM r, generate_series(r.sim_clock_start, r.sim_clock_current - interval '1 minute', interval '1 minute') gs),
  pm AS MATERIALIZED (
    SELECT m.m,
           (SELECT count(*) FROM w WHERE w.w1 IS NOT NULL AND w.w0 <= m.m AND w.w1 > m.m) AS waiters,
           (SELECT count(*) FROM cr c WHERE c.kind = 'dcfc' AND c.t0 <= m.m AND c.t1 > m.m) AS dbusy,
           (SELECT count(*) FROM cr c WHERE c.kind = 'dcfc' AND c.t80 <= m.m AND c.t1 > m.m) AS d80,
           (SELECT count(*) FROM cr c WHERE c.kind = 'dcfc' AND c.t85 <= m.m AND c.t1 > m.m) AS d85,
           (SELECT count(*) FROM cr c WHERE c.kind = 'l2' AND c.t0 <= m.m AND c.t1 > m.m) AS lbusy,
           (SELECT count(*) FROM cr c WHERE c.kind = 'l2' AND c.t80 <= m.m AND c.t1 > m.m) AS l80
      FROM mins m)
  SELECT CASE WHEN (SELECT count(*) FROM r) = 0 THEN NULL ELSE jsonb_build_object(
    'sim_run_id', p_run,
    'minutes', (SELECT count(*) FROM pm),
    'deploy_floor', (SELECT v FROM fl),
    'minutes_with_cars_waiting', (SELECT count(*) FROM pm WHERE waiters > 0),
    'mean_cars_waiting', (SELECT round(avg(waiters), 1) FROM pm),
    'max_cars_waiting', (SELECT max(waiters) FROM pm),
    'dcfc_sessions', (SELECT count(*) FROM cr WHERE kind = 'dcfc'),
    'dcfc_busy_min', (SELECT sum(dbusy) FROM pm),
    'dcfc_above_floor_min', (SELECT sum(d80) FROM pm),
    'dcfc_above_floor_while_waiting_min', (SELECT COALESCE(sum(d80) FILTER (WHERE waiters > 0), 0) FROM pm),
    'dcfc_above_85_while_waiting_min', (SELECT COALESCE(sum(d85) FILTER (WHERE waiters > 0), 0) FROM pm),
    'dcfc_mean_session_min', (SELECT round(avg(extract(epoch FROM t1 - t0) / 60.0)::numeric, 1) FROM cr WHERE kind = 'dcfc'),
    'dcfc_mean_min_above_floor', (SELECT round(avg(extract(epoch FROM t1 - t80) / 60.0)::numeric, 1)
                                    FROM cr WHERE kind = 'dcfc' AND t80 IS NOT NULL),
    'l2_sessions', (SELECT count(*) FROM cr WHERE kind = 'l2'),
    'l2_busy_min', (SELECT sum(lbusy) FROM pm),
    'l2_above_floor_while_waiting_min', (SELECT COALESCE(sum(l80) FILTER (WHERE waiters > 0), 0) FROM pm),
    'meaning', 'Charger-minutes spent on cars at or above the deploy floor (and above 85%) in minutes when at least '
               'one car was waiting for a charger (0501''s waiting visit). The crossing of each level is read from '
               'the signed SoC stream. Charger time here bought battery beyond what a car needs to deploy while a car '
               'below the floor waited for the charger: the opportunity the challenger''s Q1 names one session at a '
               'time.')
  END
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_challenger_waiting(p_run uuid, p_now timestamp with time zone)
 RETURNS TABLE(vehicle_id uuid, display_name text, soc numeric, arrived_at timestamp with time zone, waited_min numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  SELECT DISTINCT ON (vn.vehicle_id) vn.vehicle_id, v.display_name, v.current_soc::numeric, vn.arrived_at,
         round((extract(epoch FROM p_now - vn.arrived_at) / 60.0)::numeric, 1)
    FROM public.ottoq_visit_needs vn JOIN public.vehicles v ON v.id = vn.vehicle_id
   WHERE vn.sim_run_id = p_run AND vn.status IN ('open', 'in_progress')
     AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= p_now
     AND v.current_state::text NOT IN ('deployed', 'en_route_to_deployment', 'en_route_to_depot', 'offline')
     AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                  WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'skipped', 'cancelled'))
     AND NOT EXISTS (SELECT 1 FROM public.ocpp_sessions os
                      WHERE os.sim_run_id = p_run AND os.vehicle_id = vn.vehicle_id AND os.status = 'active')
   ORDER BY vn.vehicle_id, vn.arrived_at
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_charge_line_schedule(p_state jsonb, p_order jsonb, p_scenario integer, p_seed text, p_trace boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE PARALLEL SAFE
AS $function$
/* 0621: 0620's ottoq_charge_line_simulate (which is now this with p_trace false), unchanged where it was, plus two things
   that act only when asked. p_trace adds 'seats': for each car its first seat (s0 minutes, k0 kind), its last kind and
   ready time (k, r), its arrival (a), whether it came home in the window (inb) and how many times a fault stopped its
   charge (x). And a charger carrying 'dn', a list of [from, until] minutes, goes down at from and is back at until: a
   car charging on it at from stops there and rejoins the line owing the rest of its charge, on whichever charger it
   takes next (rule 9: a car whose charger faulted is re-queued to finish; the twin's auto_rerouted). No state 0620 builds
   carries 'dn', and with p_trace false the result is 0620's, key for key. Pure: no table is read.
   0623: with an outflow block (ottoq_charge_line_outflow), cars also leave and come back. A car seated for its visit
   now leaves after its dwell once its charge ends and comes back owing its charge (ottoq_charge_line_return_draw); each
   busy charger's car and each parked car leave the same way from the start. A return joins the line as a car coming home
   does, and is the car's last visit: every car is compared over the same two, now and next. A fault that stops a charge
   undoes the car's departure until it is charged. Totals added: returns (inside the horizon and past it), stays,
   flow2_sum (minutes waiting and charging over the two visits; a return past the horizon owes only its charge) and
   out_min (minutes out at work inside the window); with p_trace, 'return_seats'. Without an outflow block, 0621's result,
   key for key.
   0624: with `dwell_by` in the outflow block, each car's dwell is drawn on its class's curve (its `dc` in `ret`; a class
   absent from dwell_by takes the pooled curve) from its class's clock (a parked clear car's `o`), and the expected future
   spreads the dwells evenly within each class, so each class's cars cover their own curve; with p_trace each return
   carries its class (dc). Without dwell_by, 0623's result, key for key.
   0627: with a `recall` block (ottoq_charge_line_state, the run's agent_charge_order_recall_rule dial at 1), a sampled
   future also calls each car at work home on another call, at the depot's rate per minute (lam) and then the drive
   (trip_o), when that comes before its reserve: the car is back with the charge it did not use and owes that much less,
   in proportion, as a returning car's charge is (0623). A car the outflow sends out turns home at its own reserve rung
   (its `thr` in `ret`) and drives trip_o after another call. The expected future keeps each car's median arrival.
   Without the block, a `thr` or a `trip_o`, 0624's result, key for key.
   0628: a car at work carrying its own drain (`dr`, its class's or its model's) gives back what it did not use at that
   drain when another call brings it home first; and a car the outflow sends out carrying `dr` and `dsd` in `ret` works
   down to its rung at its own drain and spread. Without them, 0627's result, key for key.
   0635: with a `faults` block (ottoq_charge_line_state, the run's agent_charge_order_faults dial at 1), each charger down
   at the order (`down`) comes back after the rest of its repair (ottoq_fault_repair_draw on its kind's curve, given the
   minutes it has been down: the conditional median in the expected future, its own draw in a sampled one). And in a
   sampled future each charge the line seats, and each charge under way at the order, faults at its kind's hazard per
   minute of charging (ottoq_fault_draw_minutes; keyed by the charger and its count of seats, so both sides of a
   comparison meet the same faults): the charger goes down at the fault for a drawn repair, and its car rejoins the line
   owing the rest (0621's down window; a car under way rejoins as a car owing the rest on the kind it was on, rule 9).
   The expected future draws no fault. Totals add faults_drawn and requeued. Without the block, 0634's result, key for
   key.
   0639: with a `holds` list (ottoq_charge_line_state, the run's agent_charge_order_holds dial at 1), a charger the
   depot's calendar holds for a named car (c, the car v, from a to b minutes) is not free to any other car inside its
   window, as the kernel's assignment gate refuses it (ottoq.ottoq_validate_assignment); the car it is held for takes
   it as any free charger. A car's holds end when it is seated anywhere (the kernel supersedes them), a hold for a car
   the futures do not model is left out and counted (holds_unmodelled), and a hold's end is a moment the line is read
   again. Totals add holds and holds_unmodelled. Without the list, 0638's result, key for key.
   0642: with the kernel's order keys in the state (order_minutes, floor_min: ottoq_charge_line_state), the line is
   ordered as the kernel's cursor orders it (ottoq_charge_order_keys): after the agent's keys, a car that has waited the
   floor or longer first, the longest wait first, then the response ratio in minutes of charge, by each car's `om` (the
   minutes the kernel orders it by: never a sampled future's draw; scaled with what it owes when that changes); and the
   result adds breach_sum and breach_n (each car's minutes past its contract's queue wait `mw` at its first seat, or at
   the horizon if it gets none; a car with no contract wait is held to none), and with an outflow breach2_sum over the
   next visits too. Without the keys, 0641's result, key for key. */
DECLARE
  v_ttl float8 := COALESCE((p_state ->> 'ttl_min')::float8, 0);
  v_pin float8 := COALESCE((p_state ->> 'pin_min')::float8, 90);
  v_hor float8 := COALESCE((p_state ->> 'horizon_min')::float8, 480);
  v_on  boolean := (p_order IS NOT NULL AND jsonb_typeof(p_order) = 'object' AND p_order <> '{}'::jsonb);
  c_id text[] := '{}'; c_idr int[] := '{}'; c_w0 float8[] := '{}'; c_g float8[] := '{}'; c_imm boolean[] := '{}';
  c_soc float8[] := '{}'; c_due float8[] := '{}'; c_dok boolean[] := '{}'; c_lok boolean[] := '{}';
  c_md float8[] := '{}'; c_ml float8[] := '{}'; c_av float8[] := '{}'; c_inb boolean[] := '{}';
  c_rank int[] := '{}'; c_okind text[] := '{}';
  c_ready float8[]; c_start float8[]; c_kind text[];
  c_gate float8[] := '{}'; c_s0 float8[]; c_k0 text[]; c_x int[];                                   -- 0621
  s_id text[] := '{}'; s_k text[] := '{}'; s_free float8[] := '{}'; s_car int[] := '{}';            -- 0621: s_car
  d_j int[] := '{}'; d_a float8[] := '{}'; d_b float8[] := '{}'; d_done boolean[] := '{}'; nd int := 0;   -- 0621
  n int := 0; m int := 0; i int; j int; best int; t float8 := 0; t_c float8; t_a float8; t_next float8;
  v_seated int := 0; v_any boolean; v_live boolean; v_mode text; v_dur float8; v_want text; z float8; v_free_n int;
  e jsonb; v_inbound boolean; v_rk text; v_order int[]; v_first text[] := '{}';
  v_out jsonb; v_dn float8; w jsonb; v_frac float8; q int;                                          -- 0621
  -- 0623: the outflow
  o_on boolean := COALESCE(jsonb_typeof(p_state -> 'outflow') = 'object', false);
  o_ret jsonb; o_real jsonb; o_cut float8; o_win float8; o_p float8[]; o_q float8[]; o_idr jsonb; o_u jsonb;
  c_vk int[] := '{}'; c_void boolean[] := '{}'; c_ret int[] := '{}'; c_dep float8[] := '{}';
  n0 int; n_live int; v_stays int := 0;
  p_car text[] := '{}'; p_ready float8[] := '{}'; p_e float8[] := '{}'; p_sdep float8[] := '{}'; p_par int[] := '{}';
  np int := 0; pi int := 0; v_r jsonb; v_rr float8[]; v_k int;
  -- 0624: the dwell by class
  o_cls boolean := false; o_qc float8[]; o_qb float8[]; o_qo float8[]; o_qn float8[];
  o_pc float8[]; o_pb float8[]; o_po float8[]; o_pn float8[]; v_qq float8[]; v_pp float8[]; v_dc text;
  p_o float8[] := '{}'; c_dc text[] := '{}';
  -- 0627: the other calls home for a car at work
  r_on boolean := COALESCE(jsonb_typeof(p_state -> 'recall') = 'object', false);
  r_lam float8 := 0; r_to float8 := 0; r_dr float8 := 0; v_te float8; v_e0 float8; v_owe float8;
  -- 0635: the charger faults
  f_on boolean := COALESCE(jsonb_typeof(p_state -> 'faults') = 'object', false);
  f_hd float8 := 0; f_hl float8 := 0; f_qd float8[]; f_ql float8[]; f_n int := 0; f_rq int := 0;
  s_n int[] := '{}'; v_tf float8; v_rp float8;
  -- 0639: the chargers the calendar holds for a named car
  h_j int[] := '{}'; h_v text[] := '{}'; h_a float8[] := '{}'; h_b float8[] := '{}'; h_off boolean[] := '{}';
  nh int := 0; h_un int := 0; s_h0 int[]; s_h1 int[]; v_held boolean; v_hb float8;
  -- 0642: the kernel's order keys, and each car's ordering minutes and contract wait
  v_keys boolean := (p_state ? 'order_minutes');
  v_omon boolean := COALESCE((p_state ->> 'order_minutes')::boolean, false);
  v_floor float8 := GREATEST(COALESCE((p_state ->> 'floor_min')::float8, 0), 0);
  c_om float8[] := '{}'; c_mw float8[] := '{}';
  -- 0781 (G501): the kernel's exit key (exit_first, exit_margin_min: ottoq_charge_line_state), each car's owner (owners)
  -- and each waiting car's turn in the bays, in minutes from the order (bx); a car coming home, or put back in line by a
  -- charger that faults at the order, carries no bx and never yields
  v_xon boolean := COALESCE((p_state ->> 'exit_first')::boolean, false);
  v_xm float8 := GREATEST(COALESCE((p_state ->> 'exit_margin_min')::float8, 30), 0);
  v_own jsonb := COALESCE(p_state -> 'owners', '{}'::jsonb);
  c_bx float8[] := '{}';
BEGIN
  IF r_on THEN                                                                                     -- 0627
    r_lam := GREATEST(COALESCE((p_state #>> '{recall,lam}')::float8, 0), 0);
    r_to := GREATEST(COALESCE((p_state #>> '{recall,trip_o}')::float8, 0), 0);
    r_dr := GREATEST(COALESCE((p_state #>> '{recall,drain}')::float8, 0), 0);
  END IF;
  IF f_on THEN                                                                                     -- 0635
    f_hd := GREATEST(COALESCE((p_state #>> '{faults,dcfc,h}')::float8, 0), 0);
    f_hl := GREATEST(COALESCE((p_state #>> '{faults,l2,h}')::float8, 0), 0);
    SELECT array_agg((x.value #>> '{}')::float8 ORDER BY x.o) INTO f_qd
      FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{faults,dcfc,rq}') = 'array'
                                     THEN p_state #> '{faults,dcfc,rq}' ELSE '[]'::jsonb END) WITH ORDINALITY x(value, o);
    SELECT array_agg((x.value #>> '{}')::float8 ORDER BY x.o) INTO f_ql
      FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{faults,l2,rq}') = 'array'
                                     THEN p_state #> '{faults,l2,rq}' ELSE '[]'::jsonb END) WITH ORDINALITY x(value, o);
    -- a kind with a rate and no repair curve cannot say how long its charger is down: it draws no fault
    IF f_qd IS NULL OR cardinality(f_qd) < 2 THEN f_hd := 0; END IF;
    IF f_ql IS NULL OR cardinality(f_ql) < 2 THEN f_hl := 0; END IF;
  END IF;
  FOR v_inbound IN SELECT unnest(ARRAY[false, true]) LOOP
    FOR e IN SELECT x.value FROM jsonb_array_elements(COALESCE(p_state -> CASE WHEN v_inbound THEN 'inbound' ELSE 'cars' END,
                                                               '[]'::jsonb)) WITH ORDINALITY x(value, o) ORDER BY x.o
    LOOP
      CONTINUE WHEN (e ->> 'md') IS NULL OR (e ->> 'ml') IS NULL OR (e ->> 'id') IS NULL;
      n := n + 1;
      c_id[n] := e ->> 'id';
      c_w0[n] := COALESCE((e ->> 'w')::float8, 0);
      c_g[n] := GREATEST(COALESCE((e ->> 'g')::float8, 1), 1);
      c_imm[n] := COALESCE((e ->> 'imm')::boolean, false);
      c_soc[n] := COALESCE((e ->> 'soc')::float8, 0);
      c_due[n] := (e ->> 'due')::float8;
      c_dok[n] := COALESCE((e ->> 'dok')::boolean, true);
      c_lok[n] := COALESCE((e ->> 'lok')::boolean, true);
      c_md[n] := (e ->> 'md')::float8;
      c_ml[n] := (e ->> 'ml')::float8;
      c_om[n] := (e ->> 'om')::float8; c_mw[n] := (e ->> 'mw')::float8;                          -- 0642
      c_bx[n] := (e ->> 'bx')::float8;                                                             -- 0781
      c_inb[n] := v_inbound;
      c_av[n] := CASE WHEN v_inbound THEN GREATEST(COALESCE((e ->> 'eta')::float8, 0), 0) ELSE 0 END;
      IF COALESCE(p_scenario, 0) > 0 THEN
        z := public.ottoq_hash_normal(COALESCE(p_seed, '') || ':' || p_scenario || ':' || c_id[n] || ':charge');
        c_md[n] := c_md[n] * exp(COALESCE((e ->> 'sd')::float8, 0) * z);
        c_ml[n] := c_ml[n] * exp(COALESCE((e ->> 'sl')::float8, 0) * z);
        IF v_inbound AND e ->> 'src' = 'forecast' THEN
          v_e0 := c_av[n];                                                                         -- 0627: its median
          z := public.ottoq_hash_normal(COALESCE(p_seed, '') || ':' || p_scenario || ':' || c_id[n] || ':arrival');
          c_av[n] := COALESCE((e ->> 'trip')::float8, 0)
                     + GREATEST(c_av[n] - COALESCE((e ->> 'trip')::float8, 0), 0) * exp(COALESCE((e ->> 'esd')::float8, 0) * z);
          -- 0627: or called home first on another call, then the drive: it worked less, so it is back with more charge
          IF r_lam > 0 THEN
            v_te := -ln(1 - LEAST(public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || c_id[n]
                                                            || ':early'), 0.999999)) / r_lam + r_to;
            IF v_te < c_av[n] THEN
              v_owe := GREATEST(c_g[n] - COALESCE((e ->> 'dr')::float8, r_dr) * GREATEST(v_e0 - v_te, 0), 1);   -- 0628
              c_md[n] := c_md[n] * v_owe / c_g[n];
              c_ml[n] := c_ml[n] * v_owe / c_g[n];
              c_om[n] := c_om[n] * v_owe / c_g[n];                                                  -- 0642
              c_soc[n] := c_soc[n] + (c_g[n] - v_owe);
              c_g[n] := v_owe;
              c_av[n] := v_te;
            END IF;
          END IF;
        END IF;
      END IF;
      c_gate[n] := c_av[n];   -- 0621: when the car may take a charger: its arrival, or when a fault put it back in line
      v_rk := CASE WHEN v_on AND p_order ? c_id[n] THEN p_order -> c_id[n] ->> 'rank' END;
      c_rank[n] := CASE WHEN v_rk IS NULL THEN NULL WHEN v_rk ~ '^[0-9]{1,6}$' THEN v_rk::int ELSE 999 END;
      c_okind[n] := CASE WHEN v_on AND p_order ? c_id[n] THEN p_order -> c_id[n] ->> 'kind' END;
      c_vk[n] := 0; c_void[n] := false; c_ret[n] := NULL; c_dep[n] := NULL;                      -- 0623
    END LOOP;
  END LOOP;
  n0 := n;
  n_live := n;

  -- the id's rank, the cursor's last key, computed once (comparing a uuid's text is comparing the uuid). 0623: with an
  -- outflow, over every car it models (a return keeps its car's rank); the order of the cars in the line is the same.
  IF o_on THEN
    o_ret := COALESCE(p_state #> '{outflow,ret}', '{}'::jsonb);
    o_real := p_state #> '{outflow,real}';
    o_cut := (p_state #>> '{outflow,cut}')::float8;
    o_win := COALESCE((p_state #>> '{outflow,window_min}')::float8, 90);
    o_p := ARRAY[(p_state #>> '{outflow,thr}')::float8, (p_state #>> '{outflow,drain}')::float8,
                 (p_state #>> '{outflow,dsd}')::float8, (p_state #>> '{outflow,trip}')::float8,
                 (p_state #>> '{outflow,lam}')::float8, (p_state #>> '{outflow,dwell,f_max}')::float8,
                 (p_state #>> '{outflow,dwell,max_min}')::float8,
                 (p_state #>> '{outflow,trip_o}')::float8];                                      -- 0627: [8], the drive after another call
    SELECT array_agg(CASE WHEN jsonb_typeof(x.value) = 'number' THEN (x.value #>> '{}')::float8 END ORDER BY x.o)
      INTO o_q FROM jsonb_array_elements(COALESCE(p_state #> '{outflow,dwell,q}', '[]'::jsonb)) WITH ORDINALITY x(value, o);
    -- 0624: each class's curve, as o_q and o_p are the pooled one's (a class dwell_by lacks takes the pooled curve)
    o_cls := COALESCE(jsonb_typeof(p_state #> '{outflow,dwell_by}') = 'object', false);
    IF o_cls THEN
      SELECT array_agg(CASE WHEN jsonb_typeof(x.value) = 'number' THEN (x.value #>> '{}')::float8 END ORDER BY x.o)
        INTO o_qc FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{outflow,dwell_by,clear,q}') = 'array'
                                                 THEN p_state #> '{outflow,dwell_by,clear,q}' ELSE '[]'::jsonb END)
                       WITH ORDINALITY x(value, o);
      SELECT array_agg(CASE WHEN jsonb_typeof(x.value) = 'number' THEN (x.value #>> '{}')::float8 END ORDER BY x.o)
        INTO o_qb FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{outflow,dwell_by,bay,q}') = 'array'
                                                 THEN p_state #> '{outflow,dwell_by,bay,q}' ELSE '[]'::jsonb END)
                       WITH ORDINALITY x(value, o);
      SELECT array_agg(CASE WHEN jsonb_typeof(x.value) = 'number' THEN (x.value #>> '{}')::float8 END ORDER BY x.o)
        INTO o_qo FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{outflow,dwell_by,boot,q}') = 'array'
                                                 THEN p_state #> '{outflow,dwell_by,boot,q}' ELSE '[]'::jsonb END)
                       WITH ORDINALITY x(value, o);
      SELECT array_agg(CASE WHEN jsonb_typeof(x.value) = 'number' THEN (x.value #>> '{}')::float8 END ORDER BY x.o)
        INTO o_qn FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_state #> '{outflow,dwell_by,new,q}') = 'array'
                                                 THEN p_state #> '{outflow,dwell_by,new,q}' ELSE '[]'::jsonb END)
                       WITH ORDINALITY x(value, o);
      o_pc := o_p; o_pc[6] := (p_state #>> '{outflow,dwell_by,clear,f_max}')::float8;
      o_pc[7] := (p_state #>> '{outflow,dwell_by,clear,max_min}')::float8;
      o_pb := o_p; o_pb[6] := (p_state #>> '{outflow,dwell_by,bay,f_max}')::float8;
      o_pb[7] := (p_state #>> '{outflow,dwell_by,bay,max_min}')::float8;
      o_po := o_p; o_po[6] := (p_state #>> '{outflow,dwell_by,boot,f_max}')::float8;
      o_po[7] := (p_state #>> '{outflow,dwell_by,boot,max_min}')::float8;
      o_pn := o_p; o_pn[6] := (p_state #>> '{outflow,dwell_by,new,f_max}')::float8;
      o_pn[7] := (p_state #>> '{outflow,dwell_by,new,max_min}')::float8;
    END IF;
    SELECT COALESCE(jsonb_object_agg(r.id, r.rk), '{}'::jsonb) INTO o_idr
      FROM (SELECT u.id, rank() OVER (ORDER BY u.id) AS rk
              FROM (SELECT DISTINCT y.id FROM (SELECT unnest(c_id) AS id
                                               UNION ALL SELECT jsonb_object_keys(o_ret)) y) u) r;
    FOR i IN 1 .. n LOOP c_idr[i] := (o_idr ->> c_id[i])::int; END LOOP;
    -- the expected future's draws, stratified across the cars it models: each car's dwell, call home and drain at its
    -- own probability, evenly spaced over (0, 1) in the order of a hash of the car (the same on both sides of a
    -- comparison), so that together they cover the curves as the cars' futures would; a sampled future draws each by
    -- its own hash. 0624: with dwell_by, the dwells are spread within each class, so each class's cars cover their own
    -- curve (without it every car is one class, and the spread is 0623's)
    IF COALESCE(p_scenario, 0) = 0 THEN
      SELECT COALESCE(jsonb_object_agg(u.id, jsonb_build_array(
               (u.rd - 0.5) / u.nd, (u.ro - 0.5) / u.n, public.ottoq_normal_quantile((u.rz - 0.5) / u.n))), '{}'::jsonb)
        INTO o_u
        FROM (SELECT k.id, count(*) OVER () AS n,
                     count(*) OVER (PARTITION BY CASE WHEN o_cls THEN o_ret -> k.id ->> 'dc' END) AS nd,
                     row_number() OVER (PARTITION BY CASE WHEN o_cls THEN o_ret -> k.id ->> 'dc' END
                                        ORDER BY md5(COALESCE(p_seed, '') || ':' || k.id || ':dwell'), k.id) AS rd,
                     row_number() OVER (ORDER BY md5(COALESCE(p_seed, '') || ':' || k.id || ':other'), k.id) AS ro,
                     row_number() OVER (ORDER BY md5(COALESCE(p_seed, '') || ':' || k.id || ':drain'), k.id) AS rz
                FROM jsonb_object_keys(o_ret) k(id)) u;
    END IF;
  ELSIF n > 0 THEN
    SELECT array_agg(r.rk ORDER BY r.i) INTO c_idr
      FROM (SELECT u.i, rank() OVER (ORDER BY u.id) AS rk FROM unnest(c_id) WITH ORDINALITY AS u(id, i)) r;
  END IF;

  FOR e IN SELECT x.value FROM jsonb_array_elements(COALESCE(p_state -> 'chargers', '[]'::jsonb)) WITH ORDINALITY x(value, o)
            ORDER BY x.o
  LOOP
    CONTINUE WHEN (e ->> 'free') IS NULL OR (e ->> 'k') NOT IN ('dcfc', 'l2');
    m := m + 1;
    s_id[m] := e ->> 'id';
    s_k[m] := e ->> 'k';
    s_free[m] := GREATEST((e ->> 'free')::float8, 0);
    s_car[m] := NULL;
    IF COALESCE(p_scenario, 0) > 0 AND s_free[m] > 0 THEN
      z := public.ottoq_hash_normal(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[m] || ':running');
      s_free[m] := s_free[m] * exp(COALESCE((e ->> 'sd')::float8, 0) * z);
    END IF;
    -- 0621: the windows this charger is down, as given (never drawn)
    IF jsonb_typeof(e -> 'dn') = 'array' THEN
      FOR w IN SELECT x.value FROM jsonb_array_elements(e -> 'dn') WITH ORDINALITY x(value, o) ORDER BY x.o LOOP
        CONTINUE WHEN jsonb_typeof(w) <> 'array' OR (w ->> 0) IS NULL;
        nd := nd + 1;
        d_j[nd] := m;
        d_a[nd] := GREATEST((w ->> 0)::float8, 0);
        d_b[nd] := GREATEST(COALESCE((w ->> 1)::float8, v_hor + 1), d_a[nd]);
        d_done[nd] := false;
      END LOOP;
    END IF;
    s_n[m] := 0;                                                                                   -- 0635
    -- 0635: in a sampled future the charge under way faults at its kind's hazard: the charger goes down at the fault
    -- for a drawn repair, and its car rejoins the line owing the rest on the kind it was on; it leaves once charged
    IF f_on AND COALESCE(p_scenario, 0) > 0 AND s_free[m] > 0 THEN
      v_tf := public.ottoq_fault_draw_minutes(CASE s_k[m] WHEN 'dcfc' THEN f_hd ELSE f_hl END,
                public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[m] || ':fault:0'));
      IF v_tf < s_free[m] AND v_tf <= v_hor THEN
        v_rp := COALESCE(public.ottoq_fault_repair_draw(CASE s_k[m] WHEN 'dcfc' THEN f_qd ELSE f_ql END,
                  public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[m] || ':repair:0'), 0), 0);
        nd := nd + 1; d_j[nd] := m; d_a[nd] := v_tf; d_b[nd] := v_tf + v_rp; d_done[nd] := false;
        f_n := f_n + 1;
        IF (e ->> 'car') IS NOT NULL THEN
          n := n + 1;
          c_id[n] := e ->> 'car'; c_idr[n] := COALESCE((o_idr ->> c_id[n])::int, 0);
          c_w0[n] := 0; c_g[n] := 10; c_imm[n] := false; c_soc[n] := 50; c_due[n] := NULL;
          c_dok[n] := (s_k[m] = 'dcfc'); c_lok[n] := (s_k[m] = 'l2');
          c_md[n] := s_free[m] - v_tf; c_ml[n] := s_free[m] - v_tf;
          c_om[n] := GREATEST(s_free[m] - v_tf, 1); c_mw[n] := NULL;                                -- 0642: what is left
          c_av[n] := v_tf; c_gate[n] := v_tf; c_inb[n] := false;
          c_rank[n] := NULL; c_okind[n] := NULL;
          c_vk[n] := 0; c_void[n] := false; c_ret[n] := NULL; c_dep[n] := NULL;
          n_live := n_live + 1;
          f_rq := f_rq + 1;
        END IF;
        s_free[m] := v_tf;
        CONTINUE;
      END IF;
    END IF;
    -- 0623: the car charging on it leaves when its charge ends
    IF o_on AND s_free[m] > 0 AND (e ->> 'car') IS NOT NULL AND o_ret ? (e ->> 'car') THEN
      np := np + 1; p_car[np] := e ->> 'car'; p_ready[np] := s_free[m]; p_e[np] := 0; p_sdep[np] := NULL; p_par[np] := NULL;
      p_o[np] := 0;                                                                              -- 0624
    END IF;
  END LOOP;

  -- 0635: each charger down at the order comes back after the rest of its repair, on its kind's curve given how long it
  -- has been down: the conditional median in the expected future, its own draw in a sampled one
  IF f_on THEN
    FOR e IN SELECT x.value FROM jsonb_array_elements(COALESCE(p_state #> '{faults,down}', '[]'::jsonb)) WITH ORDINALITY x(value, o)
              ORDER BY x.o
    LOOP
      CONTINUE WHEN (e ->> 'id') IS NULL OR (e ->> 'k') NOT IN ('dcfc', 'l2');
      CONTINUE WHEN (CASE e ->> 'k' WHEN 'dcfc' THEN f_qd ELSE f_ql END) IS NULL;
      m := m + 1;
      s_id[m] := e ->> 'id'; s_k[m] := e ->> 'k'; s_car[m] := NULL; s_n[m] := 0;
      s_free[m] := public.ottoq_fault_repair_draw(CASE s_k[m] WHEN 'dcfc' THEN f_qd ELSE f_ql END,
                     CASE WHEN COALESCE(p_scenario, 0) > 0
                          THEN public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[m] || ':back')
                          ELSE 0.5 END,
                     COALESCE((e ->> 'a')::float8, 0));
    END LOOP;
  END IF;

  -- 0639: the chargers the depot's calendar holds for a named car (the state's `holds`, ottoq_charge_line_state): from
  -- a to b minutes no other car takes one, as the kernel's assignment gate refuses it (ottoq.ottoq_validate_assignment);
  -- a hold for a car the futures do not model is left out and counted, and a car's holds end when it is seated
  IF jsonb_typeof(p_state -> 'holds') = 'array' AND m > 0 THEN
    FOR e IN SELECT x.value FROM jsonb_array_elements(p_state -> 'holds') WITH ORDINALITY x(value, o) ORDER BY x.o LOOP
      j := array_position(s_id, e ->> 'c');
      CONTINUE WHEN j IS NULL OR (e ->> 'v') IS NULL;
      IF array_position(c_id, e ->> 'v') IS NULL THEN h_un := h_un + 1; CONTINUE; END IF;
      nh := nh + 1; h_j[nh] := j; h_v[nh] := e ->> 'v';
      h_a[nh] := GREATEST(COALESCE((e ->> 'a')::float8, 0), 0);
      h_b[nh] := GREATEST(COALESCE((e ->> 'b')::float8, v_hor + 1), h_a[nh]);
    END LOOP;
    IF nh > 0 THEN
      -- indexed by charger: each charger's holds are h_j's run s_h0 .. s_h1
      SELECT array_agg(u.j ORDER BY u.j, u.k), array_agg(u.v ORDER BY u.j, u.k), array_agg(u.a ORDER BY u.j, u.k),
             array_agg(u.b ORDER BY u.j, u.k)
        INTO h_j, h_v, h_a, h_b
        FROM unnest(h_j, h_v, h_a, h_b) WITH ORDINALITY AS u(j, v, a, b, k);
      h_off := array_fill(false, ARRAY[nh]);
      s_h0 := array_fill(1, ARRAY[m]); s_h1 := array_fill(0, ARRAY[m]);
      FOR q IN 1 .. nh LOOP
        IF s_h1[h_j[q]] < s_h0[h_j[q]] THEN s_h0[h_j[q]] := q; END IF;
        s_h1[h_j[q]] := q;
      END LOOP;
    END IF;
  END IF;

  -- 0623: the cars charged and still parked leave from now, on what is left of their dwell
  IF o_on THEN
    FOR e IN SELECT x.value FROM jsonb_array_elements(COALESCE(p_state #> '{outflow,leaving}', '[]'::jsonb)) WITH ORDINALITY x(value, o)
              ORDER BY x.o
    LOOP
      CONTINUE WHEN (e ->> 'id') IS NULL OR NOT (o_ret ? (e ->> 'id'));
      np := np + 1; p_car[np] := e ->> 'id'; p_ready[np] := 0; p_e[np] := COALESCE((e ->> 'e')::float8, 0);
      p_sdep[np] := (e ->> 'sdep')::float8; p_par[np] := NULL;
      p_o[np] := CASE WHEN o_cls THEN GREATEST(COALESCE((e ->> 'o')::float8, 0), 0) ELSE 0 END;   -- 0624: its clock
    END LOOP;
  END IF;

  c_ready := array_fill(NULL::float8, ARRAY[GREATEST(n, 1)]);
  c_start := array_fill(NULL::float8, ARRAY[GREATEST(n, 1)]);
  c_kind  := array_fill(NULL::text, ARRAY[GREATEST(n, 1)]);
  c_s0    := array_fill(NULL::float8, ARRAY[GREATEST(n, 1)]);
  c_k0    := array_fill(NULL::text, ARRAY[GREATEST(n, 1)]);
  c_x     := array_fill(0, ARRAY[GREATEST(n, 1)]);

  LOOP
    -- 0623: the departures since the last pass become returns, each the car's next visit
    WHILE pi < np LOOP
      pi := pi + 1;
      v_r := o_ret -> p_car[pi];
      -- 0624: its class's curve and clock (the pooled curve for a class dwell_by lacks)
      v_dc := CASE WHEN o_cls THEN v_r ->> 'dc' END;
      v_qq := CASE v_dc WHEN 'clear' THEN o_qc WHEN 'bay' THEN o_qb WHEN 'boot' THEN o_qo WHEN 'new' THEN o_qn END;
      v_pp := CASE v_dc WHEN 'clear' THEN o_pc WHEN 'bay' THEN o_pb WHEN 'boot' THEN o_po WHEN 'new' THEN o_pn END;
      IF v_qq IS NULL THEN v_qq := o_q; v_pp := o_p; END IF;
      IF jsonb_typeof(v_r -> 'thr') = 'number' THEN v_pp[1] := (v_r ->> 'thr')::float8; END IF;    -- 0627: its own reserve rung
      IF jsonb_typeof(v_r -> 'dr') = 'number' THEN                                                -- 0628: its own drain
        v_pp[2] := (v_r ->> 'dr')::float8;
        v_pp[3] := COALESCE((v_r ->> 'dsd')::float8, v_pp[3]);
      END IF;
      v_rr := public.ottoq_charge_line_return_draw(
                v_pp, v_qq,
                ARRAY[(v_r ->> 'tg')::float8, (v_r ->> 'rs')::float8, (v_r ->> 'rmd')::float8, (v_r ->> 'rml')::float8,
                      (v_r ->> 'rsd')::float8, (v_r ->> 'rsl')::float8]
                  || CASE WHEN o_cls THEN ARRAY[p_o[pi]] ELSE '{}'::float8[] END,
                p_ready[pi], p_e[pi], p_sdep[pi], p_scenario, p_seed, p_car[pi],
                (o_u #>> ARRAY[p_car[pi], '0'])::float8, (o_u #>> ARRAY[p_car[pi], '1'])::float8,
                (o_u #>> ARRAY[p_car[pi], '2'])::float8,
                CASE WHEN o_real IS NULL THEN NULL ELSE COALESCE(o_real -> p_car[pi], '{}'::jsonb) END, o_cut);
      IF v_rr IS NULL THEN
        v_stays := v_stays + 1;
        CONTINUE;
      END IF;
      CONTINUE WHEN v_rr[4] <= 0.01 AND v_rr[5] <= 0.01;      -- back with nothing owed: no visit
      n := n + 1;
      c_id[n] := p_car[pi]; c_idr[n] := (o_idr ->> p_car[pi])::int;
      c_w0[n] := 0; c_imm[n] := false; c_due[n] := NULL; c_inb[n] := true;
      c_soc[n] := v_rr[3]; c_g[n] := GREATEST(COALESCE((v_r ->> 'tg')::float8, 100) - v_rr[3], 1);
      c_dok[n] := COALESCE((v_r ->> 'dok')::boolean, true); c_lok[n] := COALESCE((v_r ->> 'lok')::boolean, true);
      c_md[n] := v_rr[4]; c_ml[n] := v_rr[5]; c_av[n] := v_rr[2]; c_gate[n] := v_rr[2];
      -- 0642: the minutes the kernel orders the return by: the clock's from its reserve in proportion to what it owes
      -- (ottoq_charge_line_return_draw's own scaling, without a sampled future's draw); its first visit's contract wait
      c_om[n] := GREATEST(CASE WHEN COALESCE((v_r ->> 'tg')::float8, 100) - (v_r ->> 'rs')::float8 > 0.5
                               THEN GREATEST(COALESCE((v_r ->> 'tg')::float8, 100) - v_rr[3], 0)
                                    / (COALESCE((v_r ->> 'tg')::float8, 100) - (v_r ->> 'rs')::float8) ELSE 0 END
                          * CASE WHEN c_dok[n] AND c_lok[n] THEN LEAST((v_r ->> 'rmd')::float8, (v_r ->> 'rml')::float8)
                                 WHEN c_dok[n] THEN (v_r ->> 'rmd')::float8
                                 WHEN c_lok[n] THEN (v_r ->> 'rml')::float8
                                 ELSE LEAST((v_r ->> 'rmd')::float8, (v_r ->> 'rml')::float8) END, 1);
      c_mw[n] := c_mw[array_position(c_id, p_car[pi])];
      c_rank[n] := NULL; c_okind[n] := NULL;
      c_ready[n] := NULL; c_start[n] := NULL; c_kind[n] := NULL; c_s0[n] := NULL; c_k0[n] := NULL; c_x[n] := 0;
      c_vk[n] := CASE WHEN v_rr[2] <= v_hor THEN 1 ELSE 2 END;
      c_void[n] := false; c_ret[n] := NULL; c_dep[n] := v_rr[1];
      c_dc[n] := v_dc;                                                                           -- 0624
      IF c_vk[n] = 1 THEN n_live := n_live + 1; END IF;
      IF p_par[pi] IS NOT NULL THEN c_ret[p_par[pi]] := n; END IF;
    END LOOP;
    -- 0621: the next charger to go down, if one is still to (with no 'dn' this is NULL and the loop is 0620's)
    v_dn := NULL;
    IF nd > 0 THEN
      SELECT min(u.a) INTO v_dn FROM unnest(d_a, d_done) AS u(a, done) WHERE NOT u.done;
    END IF;
    EXIT WHEN m = 0 OR (v_seated >= n_live AND v_dn IS NULL);
    -- the first moment a charger is free and a car is waiting
    SELECT min(f) INTO t_c FROM unnest(s_free) f;
    SELECT min(u.a) INTO t_a FROM unnest(c_gate, c_ready, c_vk, c_void) AS u(a, r, vk, vd)
     WHERE u.r IS NULL AND u.vk < 2 AND NOT u.vd;
    IF v_dn IS NOT NULL AND (t_c IS NULL OR t_a IS NULL OR v_dn <= GREATEST(t, t_c, t_a)) THEN
      -- 0621: a charger goes down before the next seat: the charge on it stops, its car rejoins the line owing the rest
      EXIT WHEN v_dn > v_hor;
      FOR q IN 1 .. nd LOOP
        CONTINUE WHEN d_done[q] OR d_a[q] > v_dn;
        d_done[q] := true;
        j := d_j[q];
        i := s_car[j];
        IF i IS NOT NULL AND c_start[i] IS NOT NULL AND c_start[i] < d_a[q] AND c_ready[i] > d_a[q] THEN
          v_frac := (c_ready[i] - d_a[q]) / GREATEST(c_ready[i] - c_start[i], 0.01);
          c_md[i] := c_md[i] * v_frac;
          c_ml[i] := c_ml[i] * v_frac;
          c_om[i] := c_om[i] * v_frac;                                                                -- 0642
          c_ready[i] := NULL; c_start[i] := NULL; c_kind[i] := NULL;
          c_gate[i] := d_a[q];
          c_x[i] := c_x[i] + 1;
          v_seated := v_seated - 1;
          s_car[j] := NULL;
          s_free[j] := d_b[q];
          -- 0623: its departure is undone until it is charged
          IF c_ret[i] IS NOT NULL THEN
            IF NOT c_void[c_ret[i]] THEN
              c_void[c_ret[i]] := true;
              IF c_vk[c_ret[i]] = 1 THEN n_live := n_live - 1; END IF;
            END IF;
            c_ret[i] := NULL;
          END IF;
        ELSE
          s_free[j] := GREATEST(s_free[j], d_b[q]);
        END IF;
      END LOOP;
      CONTINUE;
    END IF;
    EXIT WHEN t_c IS NULL OR t_a IS NULL;
    t := GREATEST(t, t_c, t_a);
    EXIT WHEN t > v_hor;
    v_live := v_on AND t < v_ttl;
    -- the kinds free at t, read once, as the cursor reads them once a tick
    SELECT CASE WHEN bool_or(z2.k = 'dcfc') AND bool_or(z2.k = 'l2') THEN 'both'
                WHEN bool_or(z2.k = 'dcfc') THEN 'dcfc' ELSE 'l2' END
      INTO v_mode FROM unnest(s_k, s_free) AS z2(k, f) WHERE z2.f <= t;
    -- the cars waiting at t, in the cursor's order at t
    IF v_xon THEN
      -- 0781 (G501): the kernel's own order at t without the exit key (r0), and each car's place in it with its owner's
      -- exchange made (xr): each owner's cars below the floor and not immediate reordered among the places that
      -- owner's cars hold, its cars whose charge is their exit first (xk 0: no turn in the bays, or one its charge and
      -- the margin do not reach by t), each group in r0. Sorted after the agent's keys, as the cursor sorts exit_rank.
      SELECT array_agg(u.i ORDER BY
               u.imm DESC,
               CASE WHEN v_live THEN u.w >= v_pin END DESC NULLS LAST,
               CASE WHEN v_live AND NOT (u.w >= v_pin) THEN
                      CASE WHEN u.rk IS NULL THEN 500
                           ELSE u.rk + CASE WHEN v_mode = 'dcfc' AND u.ok = 'l2' THEN 1000
                                            WHEN v_mode = 'l2' AND u.ok = 'dcfc' THEN 1000 ELSE 0 END END END ASC NULLS LAST,
               u.xr ASC)
        INTO v_order
        FROM (SELECT y.i, y.imm, y.w, y.rk, y.ok,
                     CASE WHEN y.xch
                          THEN (array_agg(y.r0) OVER (PARTITION BY y.xch, y.op ORDER BY y.r0
                                                      ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING))
                                 [row_number() OVER (PARTITION BY y.xch, y.op ORDER BY y.xk, y.r0)]
                          ELSE y.r0 END AS xr
                FROM (SELECT x.*,
                             row_number() OVER (ORDER BY x.imm DESC,
                                                         CASE WHEN v_floor > 0 AND x.w >= v_floor THEN x.w END DESC NULLS LAST,
                                                         CASE WHEN v_omon THEN (x.w + x.om) / x.om END DESC NULLS LAST,
                                                         (x.w + x.g) / x.g DESC, x.soc ASC, x.idr ASC) AS r0,
                             (NOT x.imm AND NOT (v_floor > 0 AND x.w >= v_floor)) AS xch,
                             CASE WHEN x.bx IS NOT NULL AND x.bx - t - x.om >= v_xm THEN 1 ELSE 0 END AS xk
                        FROM (SELECT z3.i, c_imm[z3.i] AS imm,
                                     CASE WHEN c_inb[z3.i] THEN t - c_av[z3.i] ELSE c_w0[z3.i] + t END AS w,
                                     c_g[z3.i] AS g, c_soc[z3.i] AS soc, c_idr[z3.i] AS idr, c_rank[z3.i] AS rk,
                                     c_okind[z3.i] AS ok, v_own ->> c_id[z3.i] AS op, c_bx[z3.i] AS bx,
                                     GREATEST(COALESCE(c_om[z3.i], CASE WHEN c_dok[z3.i] AND NOT c_lok[z3.i] THEN c_md[z3.i]
                                                                        WHEN c_lok[z3.i] AND NOT c_dok[z3.i] THEN c_ml[z3.i]
                                                                        ELSE LEAST(c_md[z3.i], c_ml[z3.i]) END), 1) AS om
                                FROM generate_subscripts(c_ready, 1) AS z3(i)
                               WHERE z3.i <= n AND c_ready[z3.i] IS NULL AND c_gate[z3.i] <= t
                                 AND c_vk[z3.i] < 2 AND NOT c_void[z3.i]) x) y) u;
    ELSE
      -- without the key, the statement before 0781, key for key
      SELECT array_agg(u.i ORDER BY
               u.imm DESC,
               CASE WHEN v_live THEN u.w >= v_pin END DESC NULLS LAST,
               CASE WHEN v_live AND NOT (u.w >= v_pin) THEN
                      CASE WHEN u.rk IS NULL THEN 500
                           ELSE u.rk + CASE WHEN v_mode = 'dcfc' AND u.ok = 'l2' THEN 1000
                                            WHEN v_mode = 'l2' AND u.ok = 'dcfc' THEN 1000 ELSE 0 END END END ASC NULLS LAST,
               -- 0642: the kernel's own keys after the agent's: the longest wait past the floor first, then the response
               -- ratio in minutes of charge (NULL for every car in a state without them: 0641's order, key for key)
               CASE WHEN v_floor > 0 AND u.w >= v_floor THEN u.w END DESC NULLS LAST,
               CASE WHEN v_omon THEN (u.w + u.om) / u.om END DESC NULLS LAST,
               (u.w + u.g) / u.g DESC, u.soc ASC, u.idr ASC)
        INTO v_order
        FROM (SELECT z3.i, c_imm[z3.i] AS imm,
                     CASE WHEN c_inb[z3.i] THEN t - c_av[z3.i] ELSE c_w0[z3.i] + t END AS w,
                     c_g[z3.i] AS g, c_soc[z3.i] AS soc, c_idr[z3.i] AS idr, c_rank[z3.i] AS rk, c_okind[z3.i] AS ok,
                     GREATEST(COALESCE(c_om[z3.i], CASE WHEN c_dok[z3.i] AND NOT c_lok[z3.i] THEN c_md[z3.i]
                                                        WHEN c_lok[z3.i] AND NOT c_dok[z3.i] THEN c_ml[z3.i]
                                                        ELSE LEAST(c_md[z3.i], c_ml[z3.i]) END), 1) AS om      -- 0642
                FROM generate_subscripts(c_ready, 1) AS z3(i)
               WHERE z3.i <= n AND c_ready[z3.i] IS NULL AND c_gate[z3.i] <= t
                 AND c_vk[z3.i] < 2 AND NOT c_void[z3.i]) u;
    END IF;
    v_any := false;
    SELECT count(*) INTO v_free_n FROM unnest(s_free) f WHERE f <= t;
    FOREACH i IN ARRAY COALESCE(v_order, '{}'::int[]) LOOP
      EXIT WHEN v_free_n = 0;     -- every charger free at t is taken: the rest wait for the next one
      v_want := CASE WHEN v_live AND NOT c_imm[i] AND c_okind[i] IN ('dcfc', 'l2') THEN c_okind[i]
                     WHEN c_soc[i] < 45 OR c_imm[i] THEN 'dcfc' ELSE 'l2' END;
      best := NULL;
      FOR j IN 1..m LOOP
        CONTINUE WHEN s_free[j] > t;
        IF nh > 0 AND s_h1[j] >= s_h0[j] THEN                                                    -- 0639
          v_held := false;
          FOR q IN s_h0[j] .. s_h1[j] LOOP
            IF NOT h_off[q] AND h_a[q] <= t AND t < h_b[q] AND h_v[q] <> c_id[i] THEN v_held := true; EXIT; END IF;
          END LOOP;
          CONTINUE WHEN v_held;
        END IF;
        CONTINUE WHEN (s_k[j] = 'dcfc' AND NOT c_dok[i]) OR (s_k[j] = 'l2' AND NOT c_lok[i]);
        IF best IS NULL OR (s_k[j] = v_want AND s_k[best] <> v_want) THEN best := j; END IF;
      END LOOP;
      CONTINUE WHEN best IS NULL;
      v_dur := CASE WHEN s_k[best] = 'dcfc' THEN c_md[i] ELSE c_ml[i] END;
      c_start[i] := t; c_ready[i] := t + v_dur; c_kind[i] := s_k[best];
      IF nh > 0 THEN                                                                             -- 0639: its holds end
        FOR q IN 1 .. nh LOOP
          IF h_v[q] = c_id[i] THEN h_off[q] := true; END IF;
        END LOOP;
      END IF;
      IF c_s0[i] IS NULL THEN c_s0[i] := t; c_k0[i] := s_k[best]; END IF;   -- 0621
      s_free[best] := t + GREATEST(v_dur, 0.01);
      s_car[best] := i;                                                     -- 0621
      -- 0635: in a sampled future this charge faults at its kind's hazard: the charger goes down at the fault for a drawn
      -- repair, and the car rejoins the line owing the rest (0621's down window)
      IF f_on AND COALESCE(p_scenario, 0) > 0 THEN
        s_n[best] := COALESCE(s_n[best], 0) + 1;
        v_tf := public.ottoq_fault_draw_minutes(CASE s_k[best] WHEN 'dcfc' THEN f_hd ELSE f_hl END,
                  public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[best] || ':fault:' || s_n[best]));
        IF v_tf < v_dur AND t + v_tf <= v_hor THEN
          v_rp := COALESCE(public.ottoq_fault_repair_draw(CASE s_k[best] WHEN 'dcfc' THEN f_qd ELSE f_ql END,
                    public.ottoq_hash_uniform(COALESCE(p_seed, '') || ':' || p_scenario || ':' || s_id[best] || ':repair:' || s_n[best]), 0), 0);
          nd := nd + 1; d_j[nd] := best; d_a[nd] := t + v_tf; d_b[nd] := t + v_tf + v_rp; d_done[nd] := false;
          f_n := f_n + 1;
        END IF;
      END IF;
      v_seated := v_seated + 1; v_any := true; v_free_n := v_free_n - 1;
      IF t < v_ttl THEN
        v_first := v_first || (c_id[i] || '@' || s_k[best] || '@' || to_char(t, 'FM99990.00'));
      END IF;
      -- 0623: a car here for its visit now leaves once this charge ends
      IF o_on AND c_vk[i] = 0 AND o_ret ? c_id[i] THEN
        np := np + 1; p_car[np] := c_id[i]; p_ready[np] := c_ready[i]; p_e[np] := 0; p_sdep[np] := NULL; p_par[np] := i;
        p_o[np] := 0;                                                                            -- 0624
      END IF;
    END LOOP;
    IF NOT v_any THEN
      -- no car waiting can use a charger free at t: those chargers wait for the next charger to free, car to arrive,
      -- or (0621) charger to go down
      SELECT min(f) INTO t_c FROM unnest(s_free) f WHERE f > t;
      SELECT min(u.a) INTO t_a FROM unnest(c_gate, c_ready, c_vk, c_void) AS u(a, r, vk, vd)
       WHERE u.r IS NULL AND u.a > t AND u.vk < 2 AND NOT u.vd;
      v_hb := NULL;                                                                              -- 0639: a hold ending
      IF nh > 0 THEN
        SELECT min(u.b) INTO v_hb FROM unnest(h_b, h_off) AS u(b, off) WHERE NOT u.off AND u.b > t;
      END IF;
      t_next := LEAST(t_c, t_a, v_dn, v_hb);
      EXIT WHEN t_next IS NULL;
      FOR j IN 1..m LOOP
        IF s_free[j] <= t THEN s_free[j] := t_next; END IF;
      END LOOP;
    END IF;
  END LOOP;

  -- 0623: no departure is left queued here: every exit above comes after the queue is drained at the loop's top, and a
  -- pass that seats a car always loops again
  SELECT jsonb_build_object(
           'cars', n0,
           'inbound', count(*) FILTER (WHERE c_inb[z.i]),
           'chargers', m,
           'seated', count(*) FILTER (WHERE c_ready[z.i] IS NOT NULL),
           'with_due', count(*) FILTER (WHERE c_due[z.i] IS NOT NULL),
           'on_time', count(*) FILTER (WHERE c_due[z.i] IS NOT NULL AND c_ready[z.i] IS NOT NULL AND c_ready[z.i] <= c_due[z.i]),
           'late_sum', round(COALESCE(sum(GREATEST(COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_due[z.i], 0))
                                        FILTER (WHERE c_due[z.i] IS NOT NULL), 0)::numeric, 2),
           'flow_sum', round(COALESCE(sum(COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_av[z.i]), 0)::numeric, 2),
           'line_flow_sum', round(COALESCE(sum(COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])))
                                             FILTER (WHERE NOT c_inb[z.i]), 0)::numeric, 2),
           'on_dcfc', count(*) FILTER (WHERE c_kind[z.i] = 'dcfc'),
           'on_l2', count(*) FILTER (WHERE c_kind[z.i] = 'l2'),
           -- the seats made in the order's window, as a set: the same seats made in another order are the same seats
           'first', to_jsonb(ARRAY(SELECT f FROM unnest(v_first) f ORDER BY f)))
    INTO v_out
    FROM generate_subscripts(c_ready, 1) AS z(i)
   WHERE z.i <= n0;
  IF o_on THEN
    -- 0623: the second visits
    SELECT v_out || jsonb_build_object(
             'returns', count(*) FILTER (WHERE NOT c_void[z.i]),
             'returns_past_horizon', count(*) FILTER (WHERE NOT c_void[z.i] AND c_vk[z.i] = 2),
             'returns_seated', count(*) FILTER (WHERE NOT c_void[z.i] AND c_vk[z.i] = 1 AND c_ready[z.i] IS NOT NULL),
             'stays', v_stays,
             'flow2_sum', round((v_out ->> 'flow_sum')::numeric + COALESCE(sum(
                            CASE WHEN c_vk[z.i] = 2 THEN LEAST(c_md[z.i], c_ml[z.i])
                                 ELSE COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_av[z.i] END)
                            FILTER (WHERE NOT c_void[z.i]), 0)::numeric, 2),
             'out_min', round(COALESCE(sum(GREATEST(LEAST(c_av[z.i], o_win) - c_dep[z.i], 0))
                                       FILTER (WHERE NOT c_void[z.i] AND c_dep[z.i] < o_win), 0)::numeric, 2),
             'window_min', o_win)
      INTO v_out
      FROM generate_series(n0 + 1, GREATEST(n, n0)) AS z(i)
     WHERE z.i > n0 AND c_vk[z.i] > 0;                                                             -- 0635: returns only
  END IF;
  IF f_on THEN                                                                                     -- 0635
    v_out := v_out || jsonb_build_object('faults_drawn', f_n, 'requeued', f_rq);
  END IF;
  IF v_keys THEN                                                                                   -- 0642
    -- each car's minutes past its contract's queue wait at its first seat (its wait before the order, and since, to its
    -- first charger; to the horizon if it gets none): the cars here now and coming home, then their next visits
    SELECT v_out || jsonb_build_object(
             'breach_sum', round(COALESCE(sum(GREATEST(c_w0[z.i] + COALESCE(c_s0[z.i], v_hor) - c_av[z.i] - c_mw[z.i], 0))
                                          FILTER (WHERE c_mw[z.i] IS NOT NULL), 0)::numeric, 2),
             'breach_n', count(*) FILTER (WHERE c_mw[z.i] IS NOT NULL
                                            AND c_w0[z.i] + COALESCE(c_s0[z.i], v_hor) - c_av[z.i] > c_mw[z.i]))
      INTO v_out
      FROM generate_subscripts(c_ready, 1) AS z(i)
     WHERE z.i <= n0;
    IF o_on THEN
      SELECT v_out || jsonb_build_object(
               'breach2_sum', round((v_out ->> 'breach_sum')::numeric
                                    + COALESCE(sum(GREATEST(COALESCE(c_s0[z.i], v_hor) - c_av[z.i] - c_mw[z.i], 0))
                                               FILTER (WHERE c_mw[z.i] IS NOT NULL AND NOT c_void[z.i] AND c_vk[z.i] = 1), 0)::numeric, 2))
        INTO v_out
        FROM generate_series(n0 + 1, GREATEST(n, n0)) AS z(i)
       WHERE z.i > n0 AND c_vk[z.i] > 0;
    END IF;
  END IF;
  IF COALESCE((p_state ->> 'owner_guard')::boolean, false) THEN                                    -- 0784 (G504)
    -- each owner's cars (the state's owners; 'none' for a car of no fleet), summed exactly as the line is summed above:
    -- the cars here now and coming home, then their next visits. The check judges each owner on its own sums.
    SELECT v_out || jsonb_build_object('by_owner', COALESCE(jsonb_object_agg(q.op, q.j), '{}'::jsonb))
      INTO v_out
      FROM (SELECT COALESCE(f.op, r.op) AS op,
                   jsonb_build_object('on_time', COALESCE(f.on_time, 0),
                                      'late_sum', round(COALESCE(f.late, 0)::numeric, 2),
                                      'flow_sum', round(COALESCE(f.flow, 0)::numeric, 2))
                   || CASE WHEN o_on THEN jsonb_build_object('flow2_sum', round((COALESCE(f.flow, 0) + COALESCE(r.flow, 0))::numeric, 2))
                           ELSE '{}'::jsonb END
                   || CASE WHEN v_keys THEN jsonb_build_object('breach_sum', round(COALESCE(f.breach, 0)::numeric, 2))
                           ELSE '{}'::jsonb END
                   || CASE WHEN v_keys AND o_on
                           THEN jsonb_build_object('breach2_sum', round((COALESCE(f.breach, 0) + COALESCE(r.breach, 0))::numeric, 2))
                           ELSE '{}'::jsonb END AS j
              FROM (SELECT COALESCE(v_own ->> c_id[z.i], 'none') AS op,
                           count(*) FILTER (WHERE c_due[z.i] IS NOT NULL AND c_ready[z.i] IS NOT NULL
                                              AND c_ready[z.i] <= c_due[z.i]) AS on_time,
                           COALESCE(sum(GREATEST(COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_due[z.i], 0))
                                    FILTER (WHERE c_due[z.i] IS NOT NULL), 0) AS late,
                           COALESCE(sum(COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_av[z.i]), 0) AS flow,
                           COALESCE(sum(GREATEST(c_w0[z.i] + COALESCE(c_s0[z.i], v_hor) - c_av[z.i] - c_mw[z.i], 0))
                                    FILTER (WHERE c_mw[z.i] IS NOT NULL), 0) AS breach
                      FROM generate_subscripts(c_ready, 1) AS z(i) WHERE z.i <= n0 GROUP BY 1) f
              FULL JOIN (SELECT COALESCE(v_own ->> c_id[z.i], 'none') AS op,
                                COALESCE(sum(CASE WHEN c_vk[z.i] = 2 THEN LEAST(c_md[z.i], c_ml[z.i])
                                                  ELSE COALESCE(c_ready[z.i], v_hor + LEAST(c_md[z.i], c_ml[z.i])) - c_av[z.i] END)
                                         FILTER (WHERE NOT c_void[z.i]), 0) AS flow,
                                COALESCE(sum(GREATEST(COALESCE(c_s0[z.i], v_hor) - c_av[z.i] - c_mw[z.i], 0))
                                         FILTER (WHERE c_mw[z.i] IS NOT NULL AND NOT c_void[z.i] AND c_vk[z.i] = 1), 0) AS breach
                           FROM generate_series(n0 + 1, GREATEST(n, n0)) AS z(i)
                          WHERE o_on AND z.i > n0 AND c_vk[z.i] > 0 GROUP BY 1) r ON r.op = f.op) q;
  END IF;
  IF jsonb_typeof(p_state -> 'holds') = 'array' THEN                                               -- 0639
    v_out := v_out || jsonb_build_object('holds', nh, 'holds_unmodelled', h_un);
  END IF;
  IF COALESCE(p_trace, false) THEN
    v_out := v_out || jsonb_build_object('seats', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
               'id', c_id[z.i], 's0', round(c_s0[z.i]::numeric, 2), 'k0', c_k0[z.i],
               'r', round(c_ready[z.i]::numeric, 2), 'k', c_kind[z.i], 'a', round(c_av[z.i]::numeric, 2),
               'inb', c_inb[z.i], 'x', c_x[z.i]) ORDER BY z.i)
        FROM generate_subscripts(c_ready, 1) AS z(i) WHERE z.i <= n0), '[]'::jsonb));
    IF o_on THEN
      v_out := v_out || jsonb_build_object('return_seats', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
                 'id', c_id[z.i], 'dep', round(c_dep[z.i]::numeric, 2), 'a', round(c_av[z.i]::numeric, 2),
                 'soc', round(c_soc[z.i]::numeric, 1), 's0', round(c_s0[z.i]::numeric, 2), 'k0', c_k0[z.i],
                 'r', round(c_ready[z.i]::numeric, 2), 'k', c_kind[z.i], 'past', c_vk[z.i] = 2)
                 || CASE WHEN o_cls THEN jsonb_build_object('dc', c_dc[z.i]) ELSE '{}'::jsonb END ORDER BY z.i)
          FROM generate_series(n0 + 1, GREATEST(n, n0)) AS z(i) WHERE z.i > n0 AND NOT c_void[z.i] AND c_vk[z.i] > 0), '[]'::jsonb));
    END IF;
  END IF;
  RETURN v_out;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_charge_line_state(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0620: everything a charge-line rollout reads, once: the line (less a car holding a reserved charger, already
   assigned), the cars coming home within 180 minutes, the chargers (0618's gates), the order's life in minutes and the
   pin, every charge timed and spread by 0619's charge_time_v1. 0622: every charge is timed by the depot's charge clock
   (ottoq_charge_clock on ottoq_charge_clock_model: its charge_time_v2 when it has one, with this run's charges up to
   p_clock), a charge under way by what is left of it (ottoq_charge_clock_remaining); each car carries its class (cls) and
   the levels its clock used (lv). 0623: with the run's agent_charge_order_outflow dial at 1 (its default), the depot's
   outflow (ottoq_charge_line_outflow): the cars that leave and come back. Read-only.
   0627: with the run's agent_charge_order_recall_rule dial at 1 (its default), each car at work carries `thr`, the reserve
   rung the kernel's own recall decision calls it home at (ottoq_charge_line_inbound forecasts from it), and the state
   carries `recall`: the other calls home a car at work can get before its reserve, at the depot's rate per minute (lam),
   with the drive after one (trip_o), the drain, and the drive's own spread (asd). With the dial at 0, 0623's state.
   0628: with the run's agent_charge_order_drain_by_class dial at 1 (its default), each car at work forecast at its
   class's or its model's drain carries it (`dr`): the drain the forecast drained it at, which a sampled future's other
   call home reads to give back the charge it did not use. With the dial at 0, or a fit with no drain by class, 0627's
   state exactly.
   0635: with the run's agent_charge_order_faults dial at 1 (its default) and a usable fault fit
   (ottoq_charge_fault_model), the state carries `faults`: each usable kind's hazard of a fault per minute of charging
   (h) and its repair curve (rq), and `down`, each charger of a usable kind down at the order with the minutes it has
   been down on the run's own clock (a), or, when it went down before the run began, the minutes since the run began,
   which it has been down at least (lb true). The chargers list is untouched. With the dial at 0 or no usable fit,
   0634's state exactly.
   0639: with the run's agent_charge_order_holds dial at 1 (its default), the state carries `holds`: the charge bookings
   the depot's calendar held at p_clock for a named car (ottoq_charge_line_holds), which the simulator gives to no
   other car inside their windows. The chargers list and the line are untouched. With the dial at 0, 0638's state
   exactly.
   0642: each car in the line and each car coming home carries `om`, the minutes the kernel orders it by (the shorter
   of its two clock times on the kinds it can use, ottoq_charge_order_minutes' number) and `mw`, its contract's queue
   wait when it has one (ottoq_contract_queue_wait_min); and the state carries the kernel's order keys as the run's
   dials stand (`order_minutes`, `floor_min`), so the futures order the line as the kernel does. */
DECLARE
  c_horizon constant numeric := 480;
  c_window  constant numeric := 180;
  v_ct jsonb := public.ottoq_charge_clock_model(p_depot_id);
  v_rt jsonb := public.ottoq_return_model(p_depot_id);
  v_ev jsonb;
  v_kw_d numeric; v_kw_l numeric; v_tick numeric; v_ttl numeric; v_pin numeric;
  v_cars jsonb; v_inb jsonb; v_ch jsonb; v_state jsonb;
  v_rule boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_recall_rule', 1), 1) >= 1;   -- 0627
  v_bycls boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_drain_by_class', 1), 1) >= 1;   -- 0628
  v_fm jsonb; v_r0 timestamptz;                                                                     -- 0635
  -- 0781 (G501): the exit key, as this run's dials stand, and each waiting car's turn in the bays
  v_xon boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_first', 0), 0) >= 1;
  v_xm numeric := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_margin_min', 30), 30), 0);
  v_bx jsonb := '{}'::jsonb;
BEGIN
  v_ev := public.ottoq_charge_clock_run_evidence(v_ct, p_sim_run_id, p_clock);
  IF v_xon THEN                                                                                     -- 0781
    SELECT COALESCE(jsonb_object_agg(z.vehicle_id::text, z.eta), '{}'::jsonb) INTO v_bx
      FROM (SELECT l.vehicle_id, max(l.eta_min) AS eta
              FROM public.ottoq_bay_line(p_sim_run_id, p_depot_id, p_clock) l GROUP BY l.vehicle_id) z;
  END IF;
  SELECT max(s.connector_max_kw) FILTER (WHERE s.stall_type::text = 'dcfc'),
         max(s.connector_max_kw) FILTER (WHERE s.stall_type::text = 'l2')
    INTO v_kw_d, v_kw_l
    FROM stalls s WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc', 'l2');
  SELECT CASE WHEN r.tick_count > 0 AND r.sim_clock_start IS NOT NULL AND r.sim_clock_current > r.sim_clock_start
              THEN extract(epoch FROM (r.sim_clock_current - r.sim_clock_start)) / 60.0 / r.tick_count END
    INTO v_tick FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
  v_tick := COALESCE(v_tick, 0.25);
  v_ttl := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_ttl_ticks', 15), 15) * v_tick;
  v_pin := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_pin_wait_min', 90), 90);

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', x.id, 'w', round(x.wait_min, 2), 'g', round(x.gap, 2), 'imm', x.immediate, 'soc', x.soc,
           'due', x.due, 'dok', x.dok, 'lok', x.lok, 'md', (x.cd ->> 'm')::numeric, 'ml', (x.cl ->> 'm')::numeric,
           'sd', (x.cd ->> 'sd')::numeric, 'sl', (x.cl ->> 'sd')::numeric, 'cls', x.who ->> 'cls', 'lv', x.cd ->> 'lvl')
           || jsonb_build_object('om', GREATEST(CASE WHEN x.dok AND x.lok THEN LEAST((x.cd ->> 'm')::numeric, (x.cl ->> 'm')::numeric)
                                                     WHEN x.dok THEN (x.cd ->> 'm')::numeric
                                                     WHEN x.lok THEN (x.cl ->> 'm')::numeric
                                                     ELSE LEAST((x.cd ->> 'm')::numeric, (x.cl ->> 'm')::numeric) END, 1))   -- 0642
           || CASE WHEN x.mw IS NOT NULL THEN jsonb_build_object('mw', x.mw) ELSE '{}'::jsonb END                       -- 0642
           || CASE WHEN x.bx IS NOT NULL THEN jsonb_build_object('bx', x.bx) ELSE '{}'::jsonb END                       -- 0781
           ORDER BY x.kernel_pos), '[]'::jsonb)
    INTO v_cars
    FROM (SELECT k.vehicle_id AS id, k.kernel_pos, k.wait_min, k.gap, k.immediate, k.soc, wh.who,
                 round(extract(epoch FROM (vn.dispatch_due_at - p_clock)) / 60.0, 2) AS due,
                 public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'dcfc') AS dok,
                 public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'l2') AS lok,
                 public.ottoq_contract_queue_wait_min(v.id, p_clock) AS mw,                                     -- 0642
                 (v_bx ->> v.id::text)::numeric AS bx,                                                           -- 0781
                 public.ottoq_charge_clock(v_ct, 'dcfc', wh.who, v.battery_capacity_kwh, k.soc, tg.t, v_kw_d, v.inlet_max_kw,
                                           v_ev -> 'dcfc') AS cd,
                 public.ottoq_charge_clock(v_ct, 'l2', wh.who, v.battery_capacity_kwh, k.soc, tg.t, v_kw_l, v.inlet_max_kw,
                                           v_ev -> 'l2') AS cl
            FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, p_depot_id, p_clock) k
            JOIN vehicles v ON v.id = k.vehicle_id
            CROSS JOIN LATERAL (SELECT public.ottoq_effective_target_soc_at(v.id, p_clock) AS t) tg
            CROSS JOIN LATERAL (SELECT public.ottoq_charge_clock_who(v.id, v.vehicle_class_code, v.make, v.model) AS who) wh
            LEFT JOIN LATERAL (SELECT vn.dispatch_due_at FROM ottoq_visit_needs vn
                                WHERE vn.vehicle_id = v.id AND vn.status IN ('open', 'in_progress')
                                  AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                    = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1) vn ON true
           WHERE NOT k.holds_charger) x
   WHERE (x.cd ->> 'm') IS NOT NULL AND (x.cl ->> 'm') IS NOT NULL;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
           'id', i.vehicle_id, 'eta', i.eta_min, 'src', i.source, 'esd', i.eta_log_sd, 'trip', i.trip_min,
           'soc', i.soc_at_arrival, 'g', round(GREATEST(tg.t - i.soc_at_arrival, 1), 2), 'imm', false, 'w', 0,
           'dok', public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'dcfc'),
           'lok', public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'l2'),
           'md', (ck.cd ->> 'm')::numeric, 'ml', (ck.cl ->> 'm')::numeric,
           'sd', (ck.cd ->> 'sd')::numeric, 'sl', (ck.cl ->> 'sd')::numeric, 'cls', wh.who ->> 'cls', 'lv', ck.cd ->> 'lvl')
           || jsonb_build_object('om', GREATEST(CASE WHEN kc.dok AND kc.lok THEN LEAST((ck.cd ->> 'm')::numeric, (ck.cl ->> 'm')::numeric)
                                                     WHEN kc.dok THEN (ck.cd ->> 'm')::numeric
                                                     WHEN kc.lok THEN (ck.cl ->> 'm')::numeric
                                                     ELSE LEAST((ck.cd ->> 'm')::numeric, (ck.cl ->> 'm')::numeric) END, 1))   -- 0642
           || CASE WHEN kc.mw IS NOT NULL THEN jsonb_build_object('mw', kc.mw) ELSE '{}'::jsonb END                       -- 0642
           || CASE WHEN th.r IS NOT NULL THEN jsonb_build_object('thr', th.r) ELSE '{}'::jsonb END   -- 0627
           || CASE WHEN dk.cd ->> 'lvl' IN ('class', 'model')                                         -- 0628
                   THEN jsonb_build_object('dr', (dk.cd ->> 'dr')::numeric) ELSE '{}'::jsonb END
           ORDER BY i.eta_min, i.vehicle_id), '[]'::jsonb)
    INTO v_inb
    FROM public.ottoq_charge_line_inbound(p_sim_run_id, p_depot_id, p_clock, c_window, v_rt) i
    JOIN vehicles v ON v.id = i.vehicle_id
    -- 0627: the reserve rung the forecast called it home at (ottoq_charge_line_inbound's own)
    CROSS JOIN LATERAL (SELECT CASE WHEN v_rule AND i.source = 'forecast'
                                    THEN COALESCE(public.ottoq_recall_threshold_soc(v.id, p_sim_run_id, p_clock),
                                                  (v_rt #>> '{params,threshold_soc}')::numeric) END AS r) th
    CROSS JOIN LATERAL (SELECT public.ottoq_effective_target_soc_at(v.id, p_clock) AS t) tg
    CROSS JOIN LATERAL (SELECT public.ottoq_charge_clock_who(v.id, v.vehicle_class_code, v.make, v.model) AS who) wh
    -- 0628: the drain the forecast drained a car at work at (its class's or its model's)
    CROSS JOIN LATERAL (SELECT CASE WHEN v_bycls AND i.source = 'forecast'
                                    THEN public.ottoq_return_car_drain(v_rt, wh.who) END AS cd) dk
    CROSS JOIN LATERAL (SELECT public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'dcfc') AS dok,          -- 0642
                               public.ottoq_charge_kind_compatible(v.id, p_depot_id, 'l2') AS lok,
                               public.ottoq_contract_queue_wait_min(v.id, p_clock) AS mw) kc
    CROSS JOIN LATERAL (SELECT public.ottoq_charge_clock(v_ct, 'dcfc', wh.who, v.battery_capacity_kwh, i.soc_at_arrival, tg.t,
                                                         v_kw_d, v.inlet_max_kw, v_ev -> 'dcfc') AS cd,
                               public.ottoq_charge_clock(v_ct, 'l2', wh.who, v.battery_capacity_kwh, i.soc_at_arrival, tg.t,
                                                         v_kw_l, v.inlet_max_kw, v_ev -> 'l2') AS cl) ck
   WHERE i.soc_at_arrival < tg.t - 1 AND v.battery_capacity_kwh IS NOT NULL;

  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', y.id, 'k', y.kind, 'free', y.free_at, 'sd', y.sd)
                            ORDER BY y.kind, y.free_at, y.id), '[]'::jsonb)
    INTO v_ch
    FROM (
      SELECT s.id, s.stall_type::text AS kind,
             CASE WHEN s.current_vehicle_id IS NULL THEN 0::numeric ELSE (rm.c ->> 'm')::numeric END AS free_at,
             CASE WHEN s.current_vehicle_id IS NULL THEN 0::numeric ELSE (rm.c ->> 'sd')::numeric END AS sd
        FROM stalls s
        JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
        LEFT JOIN vehicles cv ON cv.id = s.current_vehicle_id
        LEFT JOIN LATERAL (SELECT os.soc_start, os.started_at FROM ocpp_sessions os
                            WHERE os.stall_id = s.id AND os.status = 'active' AND os.vehicle_id = cv.id
                            ORDER BY os.started_at DESC LIMIT 1) ses ON cv.id IS NOT NULL
        LEFT JOIN LATERAL (SELECT public.ottoq_charge_clock_remaining(
                                    v_ct, s.stall_type::text,
                                    public.ottoq_charge_clock_who(cv.id, cv.vehicle_class_code, cv.make, cv.model),
                                    cv.battery_capacity_kwh, ses.soc_start, cv.current_soc,
                                    public.ottoq_effective_target_soc_at(cv.id, p_clock), s.connector_max_kw, cv.inlet_max_kw,
                                    extract(epoch FROM (p_clock - ses.started_at)) / 60.0,
                                    v_ev -> s.stall_type::text) AS c) rm ON cv.id IS NOT NULL
       WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc', 'l2')
         AND c.station_state IS DISTINCT FROM 'Faulted'
         AND (   (s.current_vehicle_id IS NULL
                  AND NOT (s.reserved_by IS NOT NULL AND COALESCE(s.reservation_expires_at, 'infinity'::timestamptz) > p_clock)
                  AND c.station_state = 'Available' AND c.last_heartbeat_at >= p_clock - interval '90 seconds'
                  AND NOT EXISTS (SELECT 1 FROM ottoq_stall_bookings b
                                   WHERE b.sim_run_id = p_sim_run_id AND b.stall_id = s.id
                                     AND b.state IN ('held', 'active', 'done', 'interrupted') AND b.during @> p_clock))
              OR cv.current_state::text IN ('charging_dcfc', 'charging_l2'))) y
   WHERE y.free_at IS NOT NULL;

  v_state := jsonb_build_object(
    'v', 1, 'clock', p_clock, 'tick_min', round(v_tick, 4), 'ttl_min', round(v_ttl, 3), 'pin_min', v_pin,
    'horizon_min', c_horizon, 'arrival_window_min', c_window,
    'models', jsonb_build_object('charge_time', v_ct -> 'estimate_id', 'charge_time_model', v_ct ->> 'model',
                                 'return', v_rt -> 'estimate_id',
                                 'return_usable', COALESCE((v_rt ->> 'usable')::boolean, false),
                                 'run_evidence', (SELECT jsonb_object_agg(e.key, e.value -> 'n') FROM jsonb_each(COALESCE(v_ev, '{}'::jsonb)) e)),
    'cars', v_cars, 'inbound', v_inb, 'chargers', v_ch,
    -- 0642: the kernel's own order keys, as this run's dials stand (ottoq_charge_order_keys)
    'order_minutes', COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_minutes', 1), 1) >= 1,
    'floor_min', GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_wait_floor_min', 90), 90), 0));
  IF v_xon THEN                                                                                     -- 0781 (G501)
    -- the exit key, its margin, and each of the depot's cars' owner (vehicles.fleet_operator_id; JSON null for a car of
    -- none): the futures exchange places only among one owner's cars, as the keys do
    v_state := v_state || jsonb_build_object('exit_first', true, 'exit_margin_min', v_xm, 'owners',
                 (SELECT COALESCE(jsonb_object_agg(ov.id::text, ov.fleet_operator_id), '{}'::jsonb)
                    FROM vehicles ov WHERE ov.home_depot_id = p_depot_id AND ov.category = 'autonomous'));
  END IF;
  -- 0784 (G504): with agent_charge_order_owner_guard at 1 the check judges each owner on its own cars: the state says so,
  -- and carries every car's owner (as 0781's key does when it is on)
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_owner_guard', 0), 0) >= 1 THEN
    v_state := v_state || jsonb_build_object('owner_guard', true)
               || CASE WHEN v_state ? 'owners' THEN '{}'::jsonb
                       ELSE jsonb_build_object('owners',
                              (SELECT COALESCE(jsonb_object_agg(ov.id::text, ov.fleet_operator_id), '{}'::jsonb)
                                 FROM vehicles ov WHERE ov.home_depot_id = p_depot_id AND ov.category = 'autonomous')) END;
  END IF;
  -- 0627: the other calls home a car at work can get before its reserve, unless a person has turned it off for this run
  IF v_rule AND COALESCE((v_rt ->> 'usable')::boolean, false) AND (v_rt #>> '{params,drain_pct_per_min}') IS NOT NULL THEN
    v_state := v_state || jsonb_build_object('recall', jsonb_build_object(
      'v', 1, 'return_model', v_rt -> 'estimate_id',
      'lam', round(COALESCE((v_rt #>> '{params,other_per_work_hour}')::numeric, 0) / 60.0, 6),
      'trip_o', COALESCE((v_rt #>> '{params,trip_other_min}')::numeric, (v_rt #>> '{params,trip_min}')::numeric, 0),
      'drain', (v_rt #>> '{params,drain_pct_per_min}')::numeric,
      'asd', COALESCE((v_rt #>> '{params,trip_sd_min}')::numeric, 0)));
  END IF;
  -- 0623: the outflow, unless a person has turned it off for this run
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_outflow', 1), 1) >= 1 THEN
    v_state := public.ottoq_charge_line_outflow(p_sim_run_id, p_depot_id, p_clock, v_state, v_ct, v_rt, v_ev);
  END IF;
  -- 0635: the depot's charger faults, and the chargers down at the order, unless a person has turned it off for this run
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_faults', 1), 1) >= 1 THEN
    v_fm := public.ottoq_charge_fault_model(p_depot_id);
    IF COALESCE((v_fm ->> 'usable')::boolean, false) THEN
      SELECT r.sim_clock_start INTO v_r0 FROM ottoq_sim_runs r WHERE r.sim_run_id = p_sim_run_id;
      v_state := v_state || jsonb_build_object('faults',
        jsonb_build_object('v', 1, 'model', v_fm -> 'fit_id')
        || COALESCE((SELECT jsonb_object_agg(k.key, jsonb_build_object('h', k.value -> 'h', 'rq', k.value -> 'rq'))
                       FROM jsonb_each(COALESCE(v_fm #> '{params,by_kind}', '{}'::jsonb)) k
                      WHERE COALESCE((k.value ->> 'usable')::boolean, false)), '{}'::jsonb)
        || jsonb_build_object('down', COALESCE((
             SELECT jsonb_agg(jsonb_build_object(
                      'id', s.id, 'k', s.stall_type::text,
                      'a', round((extract(epoch FROM (p_clock - CASE WHEN c.station_state_changed_at BETWEEN v_r0 AND p_clock
                                                                     THEN c.station_state_changed_at ELSE v_r0 END)) / 60.0)::numeric, 2),
                      'lb', NOT COALESCE(c.station_state_changed_at BETWEEN v_r0 AND p_clock, false))
                    ORDER BY s.stall_type, s.id)
               FROM stalls s
               JOIN ottoq_ocpp_chargers c ON c.charger_id = s.ocpp_charger_id
              WHERE s.depot_id = p_depot_id AND s.stall_type::text IN ('dcfc', 'l2') AND c.station_state = 'Faulted'
                AND COALESCE((v_fm #>> ARRAY['params', 'by_kind', s.stall_type::text, 'usable'])::boolean, false)), '[]'::jsonb)));
    END IF;
  END IF;
  -- 0639: the chargers the depot's calendar holds for a named car, unless a person has turned it off for this run
  IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_holds', 1), 1) >= 1 THEN
    v_state := v_state || jsonb_build_object('holds', public.ottoq_charge_line_holds(p_sim_run_id, p_clock, c_horizon));
  END IF;
  RETURN v_state;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_charge_order_keys(p_sim_run_id uuid, p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS TABLE(vehicle_id uuid, wait_min numeric, minutes numeric, floor_key numeric, minutes_key numeric, exit_key integer, bay_eta_min numeric, exit_rank integer)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
/* 0642 (G384): the two keys OTTO-Q's seat orders its charge line by after immediate dispatch and the agent's keys, and
   before 0545's ratio in points, for each car waiting for a charger at the depot. floor_key: a car that has waited
   charge_wait_floor_min (90) or longer goes ahead of every car that has not, the longest wait first (NULL below the
   floor, and for every car with the floor at 0). minutes_key: then the highest response ratio in minutes, (minutes
   waited + minutes its charge takes) / minutes its charge takes (ottoq_charge_order_minutes), with charge_order_minutes
   at 1 (NULL at 0, and for a car the clock cannot time, which then sorts by 0545's ratio). The wait is the cursor's own
   (ottoq_charge_wait_min). ottoq_decide_tick's cursor, ottoq_charge_queue_kernel_order, ottoq_depot_queue and
   ottoq_run_learning all read the keys here; the check's state carries the same dials (ottoq_charge_line_state).
   0781 (G501): with charge_order_exit_first at 1, three more. exit_key: 1 for a car whose turn in the bays (bay_eta_min:
   ottoq_bay_line's eta_min, the latest of the lanes it owes work in) is its minutes of charge and
   charge_order_exit_margin_min (30) or more away, 0 for every other car the clock times. exit_rank: each car's place in
   the line, which the readers sort by ahead of the floor: the kernel's order without the key (immediate dispatch, the
   floor, minutes, 0545's ratio, battery, car), with each owner's cars below the floor and not immediate reordered among
   the places that owner's cars hold, its cars whose exit_key is 0 first, each group in that order. A car yields only to
   its own owner's cars, and no owner's car is put behind another owner's car by it: we manage cars for their owners,
   and every owner wants its own car first (Chase, 2026-10-24). An owner is vehicles.fleet_operator_id; the cars of no
   operator share one owner's places. All three NULL with the dial at 0, where this returns 0642's keys exactly; a car
   the clock cannot time carries no exit_key, and a car not in the kernel's line carries no rank. */
DECLARE
  v_mon boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_minutes', 1), 1) >= 1;
  v_fl numeric := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_wait_floor_min', 90), 90), 0);
  v_xon boolean := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_first', 0), 0) >= 1;       -- 0781
  v_xm numeric := GREATEST(COALESCE(public.ottoq_policy_get(p_sim_run_id, 'charge_order_exit_margin_min', 30), 30), 0);
BEGIN
  IF NOT v_xon THEN
    IF NOT v_mon AND v_fl = 0 THEN
      RETURN;                                  -- both keys off: no car carries one, and every key sorts nothing
    END IF;
    RETURN QUERY
    WITH m AS (
      SELECT o.vehicle_id, o.minutes FROM public.ottoq_charge_order_minutes(p_sim_run_id, p_depot_id, p_clock) o WHERE v_mon
    )
    SELECT v.id, w.wait_min, m.minutes,
           CASE WHEN v_fl > 0 AND w.wait_min >= v_fl THEN w.wait_min END,
           CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END,
           NULL::integer, NULL::numeric, NULL::integer
      FROM vehicles v
      CROSS JOIN LATERAL (SELECT public.ottoq_charge_wait_min(v.config, v.last_state_change, p_clock, p_sim_run_id)::numeric AS wait_min) w
      LEFT JOIN m ON m.vehicle_id = v.id
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state::text IN ('arrived_at_gate', 'staged_awaiting_service');
    RETURN;
  END IF;
  -- 0781: the exit key reads every waiting car's minutes, whatever charge_order_minutes says; the rank reads the line
  -- as ottoq_charge_queue_kernel_order holds it (not faulted, below its visit target less one) and orders it as that
  -- does before the key
  RETURN QUERY
  WITH m AS (
    SELECT o.vehicle_id, o.minutes FROM public.ottoq_charge_order_minutes(p_sim_run_id, p_depot_id, p_clock) o
  ), b AS (
    SELECT l.vehicle_id, max(l.eta_min) AS eta
      FROM public.ottoq_bay_line(p_sim_run_id, p_depot_id, p_clock) l GROUP BY l.vehicle_id
  ), k AS (
    SELECT v.id, v.fleet_operator_id AS op, v.current_soc AS soc, w.wait_min, m.minutes,
           CASE WHEN v_fl > 0 AND w.wait_min >= v_fl THEN w.wait_min END AS floor_key,
           CASE WHEN v_mon AND m.minutes IS NOT NULL THEN (w.wait_min + m.minutes) / m.minutes END AS minutes_key,
           CASE WHEN m.minutes IS NULL THEN NULL WHEN b.eta - m.minutes >= v_xm THEN 1 ELSE 0 END AS exit_key,
           CASE WHEN m.minutes IS NOT NULL THEN b.eta END AS bay_eta_min,
           vn.immediate, vn.visit_target,
           GREATEST(public.ottoq_effective_target_soc_at(v.id, p_clock) - v.current_soc, 1) AS gap,
           public.ottoq_vehicle_fault_open(v.config) AS fault_open
      FROM vehicles v
      CROSS JOIN LATERAL (SELECT public.ottoq_charge_wait_min(v.config, v.last_state_change, p_clock, p_sim_run_id)::numeric AS wait_min) w
      LEFT JOIN m ON m.vehicle_id = v.id
      LEFT JOIN b ON b.vehicle_id = v.id
      CROSS JOIN LATERAL (
        SELECT COALESCE((SELECT x.urgency = 'immediate_dispatch' FROM ottoq_visit_needs x
                          WHERE x.vehicle_id = v.id AND x.status IN ('open', 'in_progress')
                            AND COALESCE(x.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                              = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                          ORDER BY x.created_at DESC, x.visit_key DESC LIMIT 1), false) AS immediate,
               COALESCE((SELECT x.target_soc FROM ottoq_visit_needs x
                          WHERE x.vehicle_id = v.id AND x.status IN ('open', 'in_progress')
                            AND COALESCE(x.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                              = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                          ORDER BY x.created_at DESC, x.visit_key DESC LIMIT 1), public.ottoq_default_target_soc()) AS visit_target) vn
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state::text IN ('arrived_at_gate', 'staged_awaiting_service')
  ), r AS (
    SELECT k.id, k.op, k.exit_key, (NOT k.immediate AND k.floor_key IS NULL) AS xch,
           row_number() OVER (ORDER BY k.immediate DESC, k.floor_key DESC NULLS LAST, k.minutes_key DESC NULLS LAST,
                                       (k.wait_min + k.gap) / k.gap DESC NULLS LAST, k.soc ASC, k.id) AS r0
      FROM k WHERE NOT k.fault_open AND k.soc < k.visit_target - 1
  ), e AS (
    SELECT r.id,
           (CASE WHEN r.xch
                 THEN (array_agg(r.r0) OVER (PARTITION BY r.xch, r.op ORDER BY r.r0
                                             ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING))
                        [row_number() OVER (PARTITION BY r.xch, r.op ORDER BY COALESCE(r.exit_key, 0), r.r0)]
                 ELSE r.r0 END)::int AS exit_rank
      FROM r
  )
  SELECT k.id, k.wait_min, k.minutes, k.floor_key, k.minutes_key, k.exit_key, k.bay_eta_min, e.exit_rank
    FROM k LEFT JOIN e ON e.id = k.id;
END $function$;

CREATE OR REPLACE FUNCTION public.ottoq_decide_tick(p_sim_run_id uuid)
 RETURNS ottoq_decide_tick_result
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_depot uuid; v_clock timestamptz; v_tick bigint; v_snapshot_id uuid;
  v_seat int; /* 0261 */
  v_ao_order jsonb := '{}'::jsonb; v_ao_on boolean := false; v_ao_pin numeric := 90; v_ao_mode text := 'none';  /* 0614 */
  v_ao_kpos jsonb := '{}'::jsonb; v_ao_order_id bigint; v_ao_wait numeric;                                       /* 0614 */
  v_ok jsonb := '{}'::jsonb;                                                                                     /* 0642 */
  v_open_shop boolean := false;                                                                     /* 0782 (G502) */
  v_req RECORD; v_ctx jsonb; v_proposal jsonb; v_action jsonb;
  v_blocks int; v_block_codes text[]; v_rule_rows jsonb; v_disarm jsonb;
  v_outcome text; v_over boolean; v_safe boolean;
  v_t0 timestamptz; v_prop_ms int; v_shield_ms int; v_enact_ms int;
  v_built int := 0; v_enacted int := 0; v_overc int := 0; v_deferred int := 0; v_errored int := 0; v_disn int := 0;
  v_bess RECORD; v_energy RECORD;
  v_total_fleet int; v_curr_deployed int; v_target_pct numeric; v_demand_target int; v_deploy_budget int;
  v_charge_cap_kw numeric; v_ev_committed_kw numeric := 0; v_stage_stall uuid;
  v_charge_leg RECORD; v_bkg uuid;
  v_cmd_id uuid; v_cmd_status text; v_cmd_code text; v_cmd_detail text; /* 0493 */
  v_stage_leg_id uuid; v_stage_until timestamptz;
  v_bay_leg_id uuid; v_bay_leg_type text; v_bay_dur interval; v_bay_until timestamptz;
  v_bay_bkg uuid; v_bay_purpose text;
  -- P1 (needs-card space routing)
  v_need RECORD; v_space jsonb;
  v_wash_phys int; v_svc_phys int; v_wash_open int; v_svc_open int;
  -- 0003 (bay work recovery): resumption budget per lane per tick.
  v_res_share numeric; v_wash_res_cap int; v_svc_res_cap int;
  v_wash_res_used int := 0; v_svc_res_used int := 0;
BEGIN
  SELECT depot_id, sim_clock_current, tick_count INTO v_depot, v_clock, v_tick
    FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF v_depot IS NULL THEN RETURN ROW(0,NULL,0,0,0,0,0,0,0)::ottoq_decide_tick_result; END IF;
  v_snapshot_id := ottoq_capture_decision_snapshot(p_sim_run_id, v_tick, v_depot, v_clock);
  v_seat := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'proposer_seat', 0), 0)::int; /* 0261 */

  -- P1 BAY RELEASE. twin.ottoq_sim_advance_service_flow STEP 1 moves a vehicle OUT of a bay
  -- back to staged_awaiting_service and never clears stalls.current_vehicle_id or
  -- vehicles.current_stall_id; nothing else clears a bay either. Physical bay occupancy is
  -- switched ON below, so without this sweep the 3 wash / 2 service bays would fill and
  -- NEVER free - a permanent depot deadlock after five vehicles. Release-only: this call can
  -- free a space but can never claim one, and it never touches dcfc/l2 stalls.
  -- BOOKING LIFECYCLE. Promote held -> active for every booking whose vehicle is now
  -- physically standing on its stall, BEFORE the release sweep below. This is what gives
  -- 'active' a meaning, and what lets the sweep close a REAL occupancy as 'done' (with its
  -- window truncated to the true end) instead of lumping it in with forward reservations
  -- that nobody ever used. Release-only and non-fatal, like the sweep itself.
  PERFORM ottoq.ottoq_activate_present_bookings(p_sim_run_id, v_clock);

  -- HONOUR OR RE-PLAN, NEVER LET IT ROT (2026-08-02). Runs BEFORE the release sweep on
  -- purpose: a bay reservation whose vehicle is still bolted to a charger is slid forward
  -- to when the car can actually be there, so the sweep below never sees it as a no-show.
  -- Bounded defers + explicit give-up: it can free a window or move one, never claim one.
  PERFORM ottoq.ottoq_reconcile_bay_reservations(p_sim_run_id, v_depot, v_clock);

  PERFORM ottoq.ottoq_release_vacated_spaces(p_sim_run_id, v_depot, v_clock);

  -- NO BAY ENTRY WITHOUT A BOOKING. twin.ottoq_sim_advance_service_flow STEP 2 admits
  -- vehicles into wash/detail/service bays on STAFF capacity and claims no stall at all,
  -- so those occupancies were invisible to the forward calendar -- which is how 22
  -- vehicles came to be "in" 2 physical service bays. OTTO-Q reconciles here: book what
  -- is physically there, in place, against a real stall. Release-only for chargers,
  -- non-fatal, and it never moves a vehicle that is already standing in a real bay.
  PERFORM ottoq.ottoq_bind_unbooked_bay_occupants(p_sim_run_id, v_depot, v_clock);

  SELECT lmp_usd_per_mwh INTO v_energy FROM ottoq_grid_snapshots WHERE sim_run_id=p_sim_run_id ORDER BY sim_clock_at DESC LIMIT 1;

  -- (1) ENERGY / BESS
  FOR v_bess IN SELECT bess_id, current_soc_pct FROM ottoq_bess_units WHERE depot_id = v_depot ORDER BY bess_id   /* 0054: run-stable cursor order */ LOOP
    v_built := v_built + 1; v_t0 := clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := jsonb_build_object('depot_id',v_depot,'now_ts',v_clock,'sim_run_id',p_sim_run_id,  /* 0136 */'bess_id',v_bess.bess_id,
              'bess_soc_pct',v_bess.current_soc_pct,'lmp_usd_mwh',COALESCE(v_energy.lmp_usd_per_mwh,40));
    v_proposal := ottoq_l2_propose_bess(v_bess.bess_id, v_depot, v_ctx);
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN
      v_deferred := v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'bess_dispatch','bess',v_bess.bess_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE;
    END IF;
    v_ctx := v_ctx || jsonb_build_object('requested_kw', v_proposal->>'requested_kw', 'action', v_proposal->>'action');
    v_t0 := clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('bess_dispatch','bess',v_bess.bess_id,v_ctx,NULL,v_depot);
    v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_bess(v_bess.bess_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1; END IF;
    v_t0 := clock_timestamp();
    IF v_outcome='enacted' THEN PERFORM ottoq_apply_bess_setpoint(v_bess.bess_id, (v_action->>'requested_kw')::numeric, 250, v_clock); END IF;
    v_enact_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'bess_dispatch','bess_dispatch','bess',v_bess.bess_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- (2) DEPLOY-READINESS
  SELECT COUNT(*) INTO v_total_fleet FROM vehicles WHERE category='autonomous' AND home_depot_id=v_depot;
  SELECT COUNT(*) INTO v_curr_deployed FROM vehicles
    WHERE category='autonomous' AND home_depot_id=v_depot AND current_state IN ('deployed','en_route_to_deployment');
  SELECT COALESCE((s.fleet_overrides->>'target_deployed_fraction')::numeric, 0.55) INTO v_target_pct
    FROM ottoq_sim_runs r LEFT JOIN ottoq_sim_scenarios s ON s.scenario_code = COALESCE(r.scenario_code,'normal_day')
   WHERE r.sim_run_id = p_sim_run_id;
  v_demand_target := FLOOR(v_total_fleet * ottoq_deploy_target_fraction(EXTRACT(HOUR FROM (v_clock AT TIME ZONE 'America/Chicago'))::int, public.ottoq_deploy_peak_fraction(p_sim_run_id) /* 0434: the dispatcher's resolution, not this function's 0.55 */));
  v_deploy_budget := GREATEST(v_demand_target - v_curr_deployed, 0);

  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='staged_for_departure'
       AND public.ottoq_departure_clear(v.id, p_sim_run_id, v_clock, true)   /* 0543 (CLAUDE.md rule 9) */
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn, jsonb_array_elements(vn.atoms) a
             WHERE vn.vehicle_id = v.id AND (vn.sim_run_id = p_sim_run_id OR vn.sim_run_id IS NULL) AND vn.status IN ('open','in_progress')
               AND ((a->>'svc' = 'software_update' AND COALESCE(a->>'status','pending') = 'in_progress')
                 OR (COALESCE((a->>'must_do')::boolean,false) AND a->>'svc' <> 'readiness_check'
                     AND COALESCE(a->>'status','pending') IN ('pending','in_progress'))))
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn2 WHERE vn2.vehicle_id = v.id
             AND vn2.status IN ('open','in_progress') AND COALESCE(vn2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */ AND vn2.urgency = 'overnight_hold'
             AND vn2.dispatch_due_at IS NOT NULL AND vn2.dispatch_due_at > v_clock)
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn3, jsonb_array_elements(vn3.atoms) a3
             WHERE vn3.vehicle_id = v.id AND vn3.status IN ('open','in_progress') AND COALESCE(vn3.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
               AND COALESCE((a3->>'requires_tech_greenlight')::boolean,false)
               AND NOT EXISTS (SELECT 1 FROM ottoq_ops_approvals ap
                     WHERE ap.vehicle_id = v.id AND ap.approval_type = 'tech_greenlight'
                       AND ap.status = 'approved' AND ap.created_at >= vn3.created_at))
       AND NOT EXISTS (SELECT 1 FROM ottoq_decisions d
             WHERE d.sim_run_id = p_sim_run_id
               AND d.entity_id = v.id
               AND d.action_context = 'redeployment'
               AND d.outcome_status = 'enacted'
               AND d.sim_clock >= COALESCE(v.last_state_change, '-infinity'::timestamptz))
     ORDER BY v.current_soc DESC, v.id LIMIT GREATEST(v_deploy_budget,0)
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('redeployment','vehicle',v_req.vehicle_id,v_depot,v_clock);
    -- A1: cuOpt/Nemotron may propose the redeploy; heuristic is the safe fallback.
    v_proposal := COALESCE(
      ottoq_l2_external_proposal(p_sim_run_id, 'redeployment', 'vehicle', v_req.vehicle_id),
      ottoq_l2_propose_deploy(v_req.vehicle_id, v_depot, v_ctx));
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'redeployment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE; END IF;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('redeployment','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_deploy(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      -- BRAIN/TWIN SEPARATION: OTTO-Q does NOT mutate vehicle state. It emits the
      -- command below; ottoq_sim_dispatch_vehicle (twin) performs the transition
      -- atomically with the dispatch record. Writing 'en_route_to_deployment'
      -- here created a limbo the rate-limited twin could not drain (task #169).
      -- (0075) The 'dispatch' command was a NO-OP: confirm_commands has no 'dispatch' verb and
      -- nothing consumes it. The twin dispatches via ottoq_sim_auto_dispatch_tick, which ranks by
      -- ottoq_brain_deploy_rank (reading THIS decision). Emitting it 965x against 91 real
      -- dispatches corrupted the audit ledger. The decision row below IS the deploy signal.
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,deploy_readiness,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'redeployment','redeployment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,CASE WHEN v_outcome='enacted' THEN 'ready' ELSE 'held' END,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- P0 (2026-08-03): A REOPENED NEED IS A FIRST-CLASS DEMAND.
  -- ottoq.ottoq_readmit_resumed_visits was unreachable: its emergency_staged /
  -- retrieved_staged pair is produced ONLY by tow retrieval, whose dwell gate compares a
  -- REAL-clock last_state_change (clobbered by the BEFORE UPDATE trigger) against the SIM
  -- clock and is therefore never true. This stage is keyed on the NEED instead, so a
  -- cut-short charge competes for a plug in the SAME tick, through the SAME intake
  -- cursors below, as a fresh arrival. Self-silencing; can never abort the tick.
  PERFORM ottoq.ottoq_readmit_reopened_needs(p_sim_run_id, v_depot, v_clock);

  -- (2c) 0817 CABIN STOPS, the housekeeping and the cars that have waited the floor (public.ottoq_cabin_post_stops)
  IF public.ottoq_wash_bay_exterior_only(p_sim_run_id) THEN
    BEGIN
      PERFORM public.ottoq_cabin_post_stops(p_sim_run_id, v_depot, v_clock, v_tick, v_snapshot_id, true);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0817 cabin stops (floor): % %', SQLSTATE, SQLERRM;
    END;
  END IF;

  -- (3) STALL ASSIGNMENT
  -- P2 RIGHT OF FIRST REFUSAL (2026-08-02). Advance the cuOpt deferral
  -- ledger EXACTLY ONCE per decide tick, before the candidate cursor is opened.
  -- roll() step 1 releases every vehicle that a PREVIOUS tick held, so a hold can
  -- never span two consecutive decide ticks; step 2 then consumes this tick's
  -- freshly armed rows. roll() swallows its own errors: if the ledger is broken
  -- the engine simply behaves exactly as it did before this change.
  PERFORM public.ottoq_cuopt_defer_roll(p_sim_run_id, v_tick);
  v_charge_cap_kw := public.ottoq_ev_charge_allowance_kw(p_sim_run_id, v_depot, v_clock);  /* 0132; 0433: the cap is on grid import, so a DR call admits cap - building + solar + sustainable BESS */
  IF v_charge_cap_kw IS NOT NULL THEN
    IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'site_cap_gate_metered', 0), 0) >= 1 THEN
      /* 0727: a charge under way counts at the power its charger last metered (the field the site meter sums); a car
         not yet metered, at the band estimate below, as before. */
      SELECT COALESCE(SUM(COALESCE((cs.last_meter_value->>'power_kw')::numeric,
               LEAST(COALESCE(st.connector_max_kw,50), COALESCE(vv.inlet_max_kw,250)) * CASE WHEN COALESCE(st.connector_max_kw,50)<=50 THEN 1.0 WHEN COALESCE(vv.current_soc,50)<55 THEN 0.85 WHEN COALESCE(vv.current_soc,50)<75 THEN 0.55 ELSE 0.30 END)),0) INTO v_ev_committed_kw
        FROM vehicles vv JOIN stalls st ON st.id = vv.current_stall_id
        LEFT JOIN ocpp_sessions cs ON cs.stall_id = st.id AND cs.status = 'active' AND cs.vehicle_id = vv.id
       WHERE vv.home_depot_id = v_depot AND vv.current_state IN ('charging_dcfc','charging_l2');
    ELSE
    SELECT COALESCE(SUM(LEAST(COALESCE(st.connector_max_kw,50), COALESCE(vv.inlet_max_kw,250)) * CASE WHEN COALESCE(st.connector_max_kw,50)<=50 THEN 1.0 WHEN COALESCE(vv.current_soc,50)<55 THEN 0.85 WHEN COALESCE(vv.current_soc,50)<75 THEN 0.55 ELSE 0.30 END),0) INTO v_ev_committed_kw
      FROM vehicles vv JOIN stalls st ON st.id = vv.current_stall_id
     WHERE vv.home_depot_id = v_depot AND vv.current_state IN ('charging_dcfc','charging_l2');
    END IF;
  END IF;

  /* 0614: THE AGENT'S CHARGE ORDER, READ ONCE PER TICK. OTTO-Q's seat only, and only when this run's
     agent_charge_order dial is 1 and the agent's latest accepted order is younger than its ttl. Without one every
     variable keeps its default and the cursor's ORDER BY below is the one before 0614, key for key. A failure here is
     swallowed: the tick seats cars in the kernel's own order. */
  IF v_seat = 0 THEN
    BEGIN
      IF COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order', 0), 0) >= 1 THEN
        v_ao_order := COALESCE(public.ottoq_agent_charge_order_live(p_sim_run_id, v_tick), '{}'::jsonb);
        v_ao_on := (v_ao_order <> '{}'::jsonb);
        IF v_ao_on THEN
          v_ao_pin := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'agent_charge_order_pin_wait_min', 90), 90);
          v_ao_mode := COALESCE(public.ottoq_agent_charge_order_mode(p_sim_run_id, v_depot, v_clock), 'none');
          SELECT max((e.value ->> 'order_id')::bigint) INTO v_ao_order_id FROM jsonb_each(v_ao_order) e;
          SELECT COALESCE(jsonb_object_agg(k.vehicle_id::text, k.kernel_pos), '{}'::jsonb) INTO v_ao_kpos
            FROM public.ottoq_charge_queue_kernel_order(p_sim_run_id, v_depot, v_clock) k;
        END IF;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0614 agent charge order read: % %', SQLSTATE, SQLERRM;
      v_ao_order := '{}'::jsonb; v_ao_on := false; v_ao_mode := 'none'; v_ao_kpos := '{}'::jsonb; v_ao_order_id := NULL;
    END;
  END IF;

  /* 0642 (G384): OTTO-Q's seat's own two keys after the agent's, read once per tick (ottoq_charge_order_keys):
     {car: [floor_key, minutes_key]}. Every other seat, the dials at 0, and a failure here leave it empty, and the
     cursor's ORDER BY is the one before 0642, key for key. */
  IF v_seat = 0 THEN
    BEGIN
      /* 0781 (G501): and, with charge_order_exit_first at 1, each car's exit key, its turn in the bays and its place in
         the line with its owner's exchange made: {car: [floor_key, minutes_key, exit_key, bay_eta_min, exit_rank]}. At
         0 every rank is NULL and each car carries 0642's two keys, as before. */
      SELECT COALESCE(jsonb_object_agg(k.vehicle_id::text,
               CASE WHEN k.exit_rank IS NULL THEN jsonb_build_array(k.floor_key, k.minutes_key)
                    ELSE jsonb_build_array(k.floor_key, k.minutes_key, k.exit_key, k.bay_eta_min, k.exit_rank) END),
               '{}'::jsonb)
        INTO v_ok
        FROM public.ottoq_charge_order_keys(p_sim_run_id, v_depot, v_clock) k
       WHERE k.floor_key IS NOT NULL OR k.minutes_key IS NOT NULL OR k.exit_rank IS NOT NULL;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0642 charge order keys: % %', SQLSTATE, SQLERRM;
      v_ok := '{}'::jsonb;
    END;
  END IF;

  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id, v.config AS ao_config, v.last_state_change AS ao_lsc
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       -- P2 RIGHT OF FIRST REFUSAL (2026-08-02). Hold this vehicle out of the local
       -- greedy path for EXACTLY ONE decide tick while a cuOpt solve is in flight,
       -- so the optimizer's answer is not pre-empted by the stall it was solving for.
       -- ottoq_cuopt_defer_hold is READ-ONLY and goes FALSE the moment a usable
       -- proposal exists for this vehicle (right of FIRST REFUSAL, not veto) -- the
       -- vehicle then enters the cursor normally and the proposal is ENACTED here.
       -- It also goes FALSE unconditionally on the next decide tick. No vehicle can
       -- starve: see public.ottoq_cuopt_defer_roll / _arm.
       AND NOT public.ottoq_cuopt_defer_hold(p_sim_run_id, v.id, v_tick)
       -- 0557 (G291, CLAUDE.md rule 9): a car with an open vehicle fault is repaired before it charges. It waits in
       -- staging for the service bay, and this cursor reads a staged car by where it is parked, not what it waits for.
       AND NOT public.ottoq_vehicle_fault_open(v.config)
       AND (v.current_state = 'arrived_at_gate'
            OR (v.current_state = 'staged_awaiting_service' AND EXISTS (
                 SELECT 1 FROM stalls s2
                   JOIN ottoq_ocpp_chargers c2 ON c2.charger_id = s2.ocpp_charger_id
                  WHERE s2.depot_id = v_depot
                    AND s2.stall_type::text IN ('dcfc','l2')
                    AND s2.current_vehicle_id IS NULL
                    AND c2.station_state = 'Available'
                    AND (s2.reserved_by IS NULL OR s2.reserved_by = v.id
                         OR s2.reservation_expires_at <= v_clock))))
       -- 0493 (G210): the deriver's charge rule, below the visit target minus 1 (ottoq_derive_visit_needs and
       -- ottoq_reassess_charge_needs). At the target minus 1 the gate intake (3b) took the car as needing no charge
       -- while this cursor sent it to a charger, in the same tick.
       AND v.current_soc < COALESCE((SELECT vn.target_soc FROM ottoq_visit_needs vn
              WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0123 */
              ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), public.ottoq_default_target_soc()) - 1
     ORDER BY COALESCE((SELECT vn.urgency = 'immediate_dispatch' FROM ottoq_visit_needs vn
                 WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0123 */
                 ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1), false) DESC,
              /* 0614: under a live agent charge order, a car that has waited the pin or longer goes first, in the
                 kernel's own order (the keys below); then the cars the agent ranked, in its order, the ones named for
                 the kind of charger free now first; then every other car, in the kernel's own order. Both keys are
                 NULL for every car without a live order, so they sort nothing. */
              CASE WHEN v_ao_on THEN public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id) >= v_ao_pin END DESC NULLS LAST,
              CASE WHEN v_ao_on AND public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id) < v_ao_pin
                   THEN public.ottoq_agent_charge_order_key(v_ao_order, v.id, v_ao_mode) END ASC NULLS LAST,
              /* 0546 (G271): a car with no open visit is not an immediate dispatch. As NULL it sorted, NULLS LAST,
                 after every car with a visit whatever it had waited: the boot cars G271 found at 91-98%. */
              /* 0261: under a baseline seat the queue order IS the policy: fifo by
                 arrival, greedy by depletion. Both keys are NULL for seat 0 and sort
                 nothing; the immediate_dispatch key above stays first for every seat. */
              CASE WHEN v_seat = 1 THEN v.last_state_change END ASC NULLS FIRST,
              CASE WHEN v_seat = 2 THEN v.current_soc END ASC,
              /* 0642 (G384): OTTO-Q's seat, after the agent's keys: a car that has waited charge_wait_floor_min (90)
                 or longer goes ahead of every car that has not, the longest wait first; then the highest response
                 ratio in minutes of charge, (minutes waited + minutes its charge takes) / minutes its charge takes.
                 Both NULL for every car on a baseline seat or with the dials at 0, and 0545's ratio below orders the
                 line as before; below the floor 0545's ratio breaks only the minutes' ties. */
              /* 0781 (G501): with charge_order_exit_first at 1, each car's place in the kernel's line
                 (ottoq_charge_order_keys' exit_rank): the order below, with each owner's cars below the floor and not
                 immediate reordered among the places that owner's cars hold, its cars whose charge is their exit first.
                 The floor and minutes after it then sort nothing. NULL for every car at 0: 0642's order. */
              (v_ok -> v.id::text ->> 4)::numeric ASC NULLS LAST,
              (v_ok -> v.id::text ->> 0)::numeric DESC NULLS LAST,
              (v_ok -> v.id::text ->> 1)::numeric DESC NULLS LAST,
              /* 0545 (G271, CLAUDE.md rule 9): OTTO-Q's seat takes the highest response ratio first, (minutes
                 waited in this state + points to charge) / points to charge. Lowest charge first starved a car that
                 needed only a top-off to 100%, which rule 9 keeps until it is full: nine cars sat the whole day at
                 91-98% on 9eab647f. The ratio rises for every car the longer it waits, so none starves. NULL for
                 the baseline seats, which keep their own keys above. */
              CASE WHEN v_seat = 0 THEN
                /* 0551 (G279): the wait is the car's whole wait in this run's episode, public.ottoq_charge_wait_min:
                   the minutes in its current waiting state plus those it banked earlier. A charger fault, or a move
                   from the gate to staging or to a bay, used to restart it at zero. */
                (public.ottoq_charge_wait_min(v.config, v.last_state_change, v_clock, p_sim_run_id)
                 + GREATEST(public.ottoq_effective_target_soc_at(v.id, v_clock) - v.current_soc, 1))
                / GREATEST(public.ottoq_effective_target_soc_at(v.id, v_clock) - v.current_soc, 1)
              END DESC NULLS LAST,
              v.current_soc ASC, v.id
     -- charging_staff gate: general techs plug in / unplug and do the interior
     -- clean at the stall, so STAFF (not stalls) cap how many cars can be on
     -- charge at once. Neutral staffing (cap >= the 45 physical charge stalls)
     -- leaves the cursor unbounded, so this is a no-op until the knob moves.
     LIMIT (CASE
              WHEN ottoq_sim_lane_capacity(p_sim_run_id, 'charging_staff', 45) >= 45
                THEN 2147483647
              ELSE GREATEST(0,
                     ottoq_sim_lane_capacity(p_sim_run_id, 'charging_staff', 45)
                     - (SELECT count(*) FROM vehicles vc
                         WHERE vc.home_depot_id = v_depot
                           AND vc.current_state IN ('charging_dcfc','charging_l2')))
            END)
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('stall_assignment','vehicle',v_req.vehicle_id,v_depot,v_clock);
    IF v_ok ? v_req.vehicle_id::text THEN  /* 0642: the keys this car was served by, for the record */
      v_ctx := v_ctx || jsonb_build_object('charge_order', jsonb_build_object(
                 'floor_key', v_ok -> v_req.vehicle_id::text -> 0, 'minutes_key', v_ok -> v_req.vehicle_id::text -> 1));
    END IF;
    IF v_ok -> v_req.vehicle_id::text ->> 4 IS NOT NULL THEN   /* 0781 (G501): its exit key, its turn in the bays, its place */
      v_ctx := jsonb_set(v_ctx, '{charge_order}', (v_ctx -> 'charge_order')
                 || jsonb_build_object('exit_key', v_ok -> v_req.vehicle_id::text -> 2,
                                       'bay_eta_min', v_ok -> v_req.vehicle_id::text -> 3,
                                       'exit_rank', v_ok -> v_req.vehicle_id::text -> 4));
    END IF;
    IF v_ao_on THEN  /* 0614: the order this seat is made under, for the stall pick and for the record */
      v_ao_wait := public.ottoq_charge_wait_min(v_req.ao_config, v_req.ao_lsc, v_clock, p_sim_run_id);
      v_ctx := v_ctx || jsonb_build_object('agent_charge_order', jsonb_build_object(
                 'order_id', v_ao_order_id,
                 'rank', v_ao_order -> v_req.vehicle_id::text -> 'rank',
                 'kind', v_ao_order -> v_req.vehicle_id::text ->> 'kind',
                 'mode', v_ao_mode,
                 'pinned', COALESCE(v_ao_wait >= v_ao_pin, false),
                 'wait_min', round(v_ao_wait, 1),
                 'kernel_pos', v_ao_kpos -> v_req.vehicle_id::text));
    END IF;
    v_proposal := ottoq_honour_reservation_proposal(p_sim_run_id, v_req.vehicle_id, v_depot, v_ctx);
    /* 0820: a car with a charge and a cabin clean to do is seated only on a fast-charger post, so both are done in one
       stop (Chase, 2026-11-12). Any proposer's other answer is declined, as an abstention that says what it declined;
       the car keeps its place in the charge line. */
    IF NOT COALESCE((v_proposal->>'abstain')::boolean, false)
       AND public.ottoq_charge_needs_cleaning_post(p_sim_run_id, v_req.vehicle_id)
       AND NOT EXISTS (SELECT 1 FROM stalls sp WHERE sp.id = NULLIF(v_proposal->>'stall_id', '')::uuid
                                                 AND sp.stall_type::text = 'dcfc') THEN
      v_proposal := jsonb_build_object('abstain', true, 'reason', 'waits_for_a_fast_charger_post_for_its_cabin_clean',
                                       'declined_stall_id', v_proposal->>'stall_id',
                                       'declined_source', v_proposal->>'source');
    END IF;
    /* 0824: a car is plugged in only at a post whose arm stands on its charge-port side (Chase, 2026-11-12). Any
       proposer's other answer is declined, as an abstention that says what it declined; the car keeps its place. */
    IF NOT COALESCE((v_proposal->>'abstain')::boolean, false)
       AND NULLIF(v_proposal->>'stall_id', '') IS NOT NULL
       AND NOT public.ottoq_port_side_fits_stall(p_sim_run_id, v_req.vehicle_id, NULLIF(v_proposal->>'stall_id', '')::uuid) THEN
      /* 0825 (rule 9): the car is not made to wait for that. The kernel's own proposer offers only posts that fit
         (0824 (d)); it is asked now, and its post is taken when it has one. The abstention is left for the case
         where the kernel has no fitting post either: the car then waits for capacity and for nothing else. */
      DECLARE v_own jsonb;
      BEGIN
        v_own := public.ottoq_l2_propose_stall_assignment(v_req.vehicle_id, v_depot, v_ctx);
        IF NOT COALESCE((v_own->>'abstain')::boolean, true)
           AND NULLIF(v_own->>'stall_id', '') IS NOT NULL
           AND public.ottoq_port_side_fits_stall(p_sim_run_id, v_req.vehicle_id, NULLIF(v_own->>'stall_id', '')::uuid) THEN
          v_proposal := v_own || jsonb_build_object('replaced_stall_id', v_proposal->>'stall_id',
                                                    'replaced_source', v_proposal->>'source',
                                                    'replaced_for', 'charge_port_side');
        ELSE
          v_proposal := jsonb_build_object('abstain', true, 'reason', 'waits_for_a_post_on_its_charge_port_side',
                                           'declined_stall_id', v_proposal->>'stall_id',
                                           'declined_source', v_proposal->>'source');
        END IF;
      END;
    END IF;
    v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      IF (SELECT current_stall_id FROM vehicles WHERE id = v_req.vehicle_id) IS NULL THEN
        -- DOCTRINE (Chase 2026-07-28): never a gate queue; temp vs perimeter is chosen by
          -- PURPOSE and duration, not by whichever staging stall sorts first.
          DECLARE v_disp jsonb; v_hold jsonb;
          BEGIN
            v_disp := ottoq_arrival_disposition(p_sim_run_id, v_depot, v_req.vehicle_id, v_clock);
            IF (v_disp->>'action') IN ('perimeter_hold','temp_stage_await_resource','temp_stage_tech_hold','quarantine') THEN
              v_hold := ottoq_book_hold_stall(
                          p_sim_run_id, v_depot, v_req.vehicle_id,
                          COALESCE((v_disp->>'stage_from')::timestamptz, v_clock),
                          COALESCE((v_disp->>'stage_until')::timestamptz, v_clock + interval '30 minutes'));
              IF COALESCE((v_hold->>'booked')::boolean, false) THEN
                SELECT b.stall_id INTO v_stage_stall
                  FROM ottoq_stall_bookings b WHERE b.booking_id = (v_hold->>'booking_id')::uuid;
                IF v_stage_stall IS NOT NULL
                   AND ottoq_reserve_stall(v_stage_stall, v_req.vehicle_id, v_clock, 900) THEN
                  -- 0039: emit command instead of direct UPDATE
                  PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'proceed_to_stall',
                          jsonb_build_object('stall_id', v_stage_stall, 'new_state', 'staged_awaiting_service'), v_clock);
                ELSE
                  -- 0471 (G203): the car is not going to this stall, so the hold is released now instead of keeping
                  -- the stall off the calendar for every other car until its window runs out.
                  UPDATE ottoq_stall_bookings
                     SET state = 'released', released_at = v_clock, release_reason = 'reserve_refused_decide_tick'
                   WHERE booking_id = (v_hold->>'booking_id')::uuid AND state = 'held';
                END IF;
              END IF;
            END IF;
          END;
      END IF;
      CONTINUE; END IF;
    v_ctx := v_ctx || jsonb_build_object('stall_id', v_proposal->>'stall_id', 'requested_kw', v_proposal->>'requested_kw');
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_stall(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal;
      /* 0132: THE SITE POWER CAP IS A CONSTRAINT, NOT A NOTE. Refuse before the stall is
         reserved and before any command is emitted, so a refusal costs nothing and still
         falls through to the decision INSERT with its own reason code. */
      IF v_charge_cap_kw IS NOT NULL
         AND public.ottoq_policy_get(p_sim_run_id, 'enforce_site_charge_cap', 1) >= 1
         AND (COALESCE(v_ev_committed_kw,0) + COALESCE((v_action->>'requested_kw')::numeric,0)) > v_charge_cap_kw THEN
        v_outcome:='deferred_site_power_cap'; v_deferred:=v_deferred+1;
      ELSIF ottoq_reserve_stall((v_action->>'stall_id')::uuid, v_req.vehicle_id, v_clock, 600) THEN
        -- 0039: old-stall cleanup handled by twin on begin_charge confirmation
        -- 0039: emit charge command instead of direct UPDATE
        v_cmd_id := ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'begin_charge',
                jsonb_build_object(
                  'stall_id', (v_action->>'stall_id')::text,
                  'stall_type', v_action->>'stall_type',
                  'new_state', CASE WHEN v_action->>'stall_type'='dcfc' THEN 'charging_dcfc' ELSE 'charging_l2' END,
                  /* 0066: folded in from the duplicate emit removed below, so this one
                     command carries everything both used to. Nothing reads requested_kw
                     off a command -- ottoq_claim_tick_kw takes the real figure from
                     v_action on the next line -- but the record keeps it. */
                  'requested_kw', v_action->>'requested_kw'
                ), v_clock);
      -- 0039: charge stall claim handled by twin on command confirmation
        -- 0493 (G226): THE EMISSION GATE'S ANSWER IS READ. The gate refuses what ottoq_validate_assignment refuses,
        -- most often a live calendar booking held by another car. Everything below used to run anyway: the decision
        -- read enacted, the kW was claimed, and ottoq_record_enacted_booking superseded the other car's booking and
        -- booked this car on a charger it was not going to (57 of 217 on busy_day/171717/48, verdict 383). A refused
        -- command now claims, starts, plans and books nothing, the reservation taken above is released, and the
        -- refusal reactor reroutes it as before.
        SELECT c.status, c.reason_code, c.reason_detail INTO v_cmd_status, v_cmd_code, v_cmd_detail
          FROM public.ottoq_vehicle_commands c WHERE c.command_id = v_cmd_id;
        IF v_cmd_status = 'refused' THEN
          UPDATE public.stalls
             SET reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
           WHERE id = (v_action->>'stall_id')::uuid AND reserved_by = v_req.vehicle_id AND current_vehicle_id IS NULL;
          v_action := jsonb_build_object('verb', 'charger_refused', 'reason', COALESCE(v_cmd_code, 'refused'),
                                         'stall_type', v_action->>'stall_type', 'refused_detail', v_cmd_detail,
                                         'command_id', v_cmd_id);
          v_outcome := 'deferred_stale_entity'; v_deferred := v_deferred + 1;
        ELSE
        PERFORM ottoq_claim_tick_kw(p_sim_run_id, v_tick, v_depot, (v_action->>'requested_kw')::numeric, v_req.vehicle_id);
        PERFORM ottoq_start_concurrent_atoms(v_req.vehicle_id, v_clock);
        PERFORM ottoq_plan_visit_itinerary(p_sim_run_id, v_req.vehicle_id, v_clock);

        -- FORWARD AVAILABILITY / P0: ENACTMENT AND CALENDAR ARE ONE ACT.
        -- Every stall assignment that reaches this line - cuopt, deterministic, greedy and
        -- reservation_honoured all return through v_action above - is now recorded on the
        -- forward calendar in THIS transaction, against the EXACT stall enacted.
        --
        -- Previously the booking sat inside "IF v_charge_leg.leg_id IS NOT NULL", and the planner
        -- emits a charge leg only when the visit-need manifest carries an svc='charge' atom. When
        -- it does not, that branch never ran: 51 enacted charge assignments, 0 charge bookings,
        -- 0% end-to-end coverage. The booking no longer depends on a planned leg existing.
        --
        -- The leg is still PREFERRED when present, for two reasons: it carries the real timed
        -- window, and stamping to_stall_id is the existing sentinel that removes the leg from both
        -- booking cursors (ottoq_book_workflow / ottoq_find_and_book_stall), suppressing the second
        -- independent stall search. The calendar still RECORDS the decision, it never re-derives it.
        SELECT l.leg_id, l.leg_type, l.planned_start_sim, l.planned_end_sim
          INTO v_charge_leg
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id  = p_sim_run_id
           AND l.vehicle_id  = v_req.vehicle_id
           AND l.status      = 'planned'
           AND l.to_stall_id IS NULL
           AND l.leg_type IN ('charge_dcfc','charge_l2')
           AND l.planned_start_sim IS NOT NULL
           AND l.planned_end_sim   IS NOT NULL
           AND l.planned_end_sim   > v_clock
         ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;

        -- p_purpose is left NULL so the purpose is derived from the stall ACTUALLY taken, not from
        -- what the planner intended. The helper supersedes phantom overlaps, is idempotent on
        -- (run, stall, vehicle, purpose, window), and can never abort this tick.
        v_bkg := ottoq.ottoq_record_enacted_booking(
                   p_sim_run_id, (v_action->>'stall_id')::uuid, v_req.vehicle_id, v_clock,
                   v_charge_leg.leg_id, v_charge_leg.planned_start_sim, v_charge_leg.planned_end_sim,
                   NULL, COALESCE(v_action->>'source','deterministic'));

        IF v_bkg IS NOT NULL AND v_charge_leg.leg_id IS NOT NULL THEN
          UPDATE public.ottoq_itinerary_legs
             SET to_stall_id = (v_action->>'stall_id')::uuid
           WHERE leg_id = v_charge_leg.leg_id;
        END IF;

        v_outcome:='enacted'; v_enacted:=v_enacted+1;
        v_ev_committed_kw := v_ev_committed_kw + COALESCE((v_action->>'requested_kw')::numeric,0);
        END IF;  -- 0493 (G226): the refused command's branch opens above the kW claim
        /* ══════════ 0066: THE DUPLICATE begin_charge EMIT IS REMOVED HERE ══════════
           This line used to emit a SECOND begin_charge for the same vehicle, stall and
           tick as the one already emitted at the top of this branch -- same branch, no
           conditional between them, so both always fired. Measured in re-cert #18 arm A:
           589 refusals on the surviving variant, 584 on this one. It halved the refusal
           reactor (LIMIT 20 per tick against an unbounded backlog) by making it re-read
           decisions it had already handled, and it manufactured the byte-tied duplicate
           command rows that broke the supersede ordering in #16 and forced 0062.
           The surviving emit above now carries requested_kw as well. */
      ELSE v_action:=ottoq_l1_safe_default_stall(v_req.vehicle_id,v_ctx); v_outcome:='deferred_stale_entity'; v_deferred:=v_deferred+1; END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','stall_assignment','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- (3b) GATE INTAKE — NO-CHARGE ARRIVALS
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v
     WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
       AND v.current_state = 'arrived_at_gate'
       AND v.current_stall_id IS NULL
       AND EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                    WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' = 'charge' AND COALESCE(a->>'status','pending') <> 'done'))
       -- 0493 (G210): nothing else sent this car to a stall this tick. The charge step (3) runs first, and when both
       -- took a car the door kept one of the two by command type, not by what the car needed. 0472 gave the
       -- inspection seam the same guard.
       AND NOT EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc
                        WHERE vc.vehicle_id = v.id AND vc.sim_run_id = p_sim_run_id
                          AND vc.issued_at = v_clock AND vc.status = 'issued'
                          AND vc.payload ? 'stall_id')
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id   /* 0054: the sibling cursors' own fairness idiom, made explicit here too */
  LOOP
    -- 0467 (G199): take the first stall, in the intake's own order, that the emission gate accepts.
    -- ottoq_emit_vehicle_command refuses pre-flight whatever ottoq_validate_assignment refuses (pointer,
    -- reservation, stall status, and a live calendar booking held by another car at this moment). The pick
    -- asked only the pointer, so 51 of 61 intakes on 317d4331 were refused and rerouted. OFFSET 0 keeps the
    -- validator above the sort, so it runs only until it finds a stall; the outer ORDER BY pins the choice.
    SELECT c.id INTO v_stage_stall
      FROM (SELECT s.id, (s.staging_role = 'temp') AS temp_first, s.distance_from_entrance AS dist
              FROM stalls s
             WHERE s.depot_id = v_depot AND s.stall_type = 'staging'
               AND s.zone IS DISTINCT FROM 'arrival_inspection'
               AND s.current_vehicle_id IS NULL
               AND (s.reserved_by IS NULL OR s.reservation_expires_at <= v_clock)
             ORDER BY (s.staging_role = 'temp') DESC, s.distance_from_entrance NULLS LAST, s.id
            OFFSET 0) c
     WHERE COALESCE((ottoq.ottoq_validate_assignment(v_req.vehicle_id, c.id, 'proceed_to_stall',
                                                     v_clock, p_sim_run_id)->>'ok')::boolean, false)
     ORDER BY c.temp_first DESC, c.dist NULLS LAST, c.id LIMIT 1;
    IF v_stage_stall IS NOT NULL AND ottoq_reserve_stall(v_stage_stall, v_req.vehicle_id, v_clock, 900) THEN
      -- 0039: emit command instead of direct UPDATE — twin owns vehicle state
      PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'proceed_to_stall',
              jsonb_build_object('stall_id', v_stage_stall,
                                 'reason', 'gate_intake',   -- 0467 (G199): from the second command, removed below
                                 'new_state', 'staged_awaiting_service',
                                 'svc_step', CASE WHEN EXISTS (SELECT 1 FROM ottoq_visit_needs vn2, jsonb_array_elements(vn2.atoms) a2
                                                               WHERE vn2.vehicle_id = v_req.vehicle_id AND vn2.status IN ('open','in_progress') AND COALESCE(vn2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                                                                 AND a2->>'svc' IN ('mechanical_pm','fault_repair','sensor_calibration','tire_replacement','tire_rotation') /* 0842 */
                                                                 AND COALESCE((a2->>'must_do')::boolean,false)
                                                                 AND COALESCE(a2->>'status','pending') = 'pending')
                                                THEN 'need_service' ELSE 'need_deploy' END), v_clock);
      -- 0039: stall claim now handled by twin on command confirmation
      PERFORM ottoq_start_concurrent_atoms(v_req.vehicle_id, v_clock);
      v_built := v_built + 1; v_enacted := v_enacted + 1;
      PERFORM ottoq_plan_visit_itinerary(p_sim_run_id, v_req.vehicle_id, v_clock);
      -- CALENDAR (staging). The single biggest gap: the whole service-only intake path
      -- enacted a stall and wrote NOTHING to the forward-occupancy calendar.
      -- We RECORD the stall the intake ALREADY picked above. We must NOT call
      -- ottoq_book_hold_stall here: it runs its OWN independent search, which is exactly
      -- the decision/calendar divergence fixed on 2026-08-01.
      SELECT l.leg_id INTO v_stage_leg_id
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.leg_type = 'stage' AND l.to_stall_id IS NULL
         AND l.planned_end_sim > v_clock
       ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      -- The car holds this staging stall until its itinerary is done: nothing in (4) or (5)
      -- clears stalls.current_vehicle_id, only (3)'s charge branch and redeploy do.
      -- Hard-capped so a runaway itinerary can never reserve a space indefinitely.
      SELECT max(l.planned_end_sim) INTO v_stage_until
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.planned_end_sim > v_clock;
      v_stage_until := GREATEST(
        LEAST(
          COALESCE(v_stage_until,
                   v_clock + make_interval(mins => ottoq_policy_get(p_sim_run_id,'staging_hold_default_min',30)::int)),
          v_clock + make_interval(mins => ottoq_policy_get(p_sim_run_id,'staging_hold_max_min',480)::int)),
        v_clock + interval '1 minute');
      -- 0476 (G206): recorded through the enacted-booking seam on the stall already picked, which runs no search of its
      -- own. A bare ottoq_book_stall collided with the car's own live hold on that stall (the validator exempts it) and
      -- the intake went on with no booking, 3 of 46 on 49c45bd4. The seam supersedes the car's own overlapping booking
      -- and truncates an overlapping done one first, as it does for every other enacted placement.
      v_bkg := ottoq.ottoq_record_enacted_booking(p_sim_run_id, v_stage_stall, v_req.vehicle_id, v_clock,
                 v_stage_leg_id, v_clock, v_stage_until, 'staging', 'gate_intake_staging');
      IF v_bkg IS NOT NULL THEN
        UPDATE public.ottoq_stall_bookings SET source = COALESCE(source, 'gate_intake_staging')
         WHERE booking_id = v_bkg;
      END IF;
      IF v_bkg IS NOT NULL AND v_stage_leg_id IS NOT NULL THEN
        -- same sentinel the charge path uses: a stamped to_stall_id removes the leg from
        -- ottoq_book_workflow's cursor, so no second independent search can re-derive it.
        UPDATE public.ottoq_itinerary_legs SET to_stall_id = v_stage_stall
         WHERE leg_id = v_stage_leg_id;
      END IF;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','gate_intake_no_charge','vehicle',v_req.vehicle_id,
              jsonb_build_object('stall_id',v_stage_stall,'staging_pick','temp_first'),
              jsonb_build_object('verb','gate_intake','stall_id',v_stage_stall),
              jsonb_build_object('verb','gate_intake','stall_id',v_stage_stall,'booking_id',v_bkg),
              'enacted',0,0);
      -- 0467 (G199): a second proceed_to_stall to the same stall used to follow here, carrying only
      -- `reason` (now on the command above). Refused, the two became two reroutes to two stalls; the door kept
      -- one by stall id and the other's hour-long reservation and booking stayed behind (49 on 317d4331).
    END IF;
  END LOOP;

  -- (3c) 0817 CABIN STOPS, on a post the charge step left free (public.ottoq_cabin_post_stops)
  IF public.ottoq_wash_bay_exterior_only(p_sim_run_id) THEN
    BEGIN
      PERFORM public.ottoq_cabin_post_stops(p_sim_run_id, v_depot, v_clock, v_tick, v_snapshot_id, false);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0817 cabin stops: % %', SQLSTATE, SQLERRM;
    END;
  END IF;

  -- (4) CHARGE DISPOSITION
  -- ═══════════ 0011-TETHER: THE IN-DEPOT MOVE DOOR ═══════════
  -- The founder decision is that a mated vehicle is blocked from ALL movement, not
  -- redeployment only. This cursor is the charge-stall -> wash-bay door, and it reads
  -- exactly the state a just-finished DCFC car is in, so without the predicate below a
  -- car would be sent to a wash bay while the arm is still retracting the cable.
  -- ottoq_vehicle_is_tethered is STABLE, NULL-safe and never raises, and fails OPEN, so
  -- it can only remove a candidate from this tick -- never abort the tick.
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.current_soc, v.fleet_operator_id
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='charge_complete_holding'
       AND NOT public.ottoq_vehicle_is_tethered(v.id, v_clock)
       -- 0695: nor a car whose data transfer holds it on its uplink stall (docs/DATA_OFFLOAD.md)
       AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 40
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('task_start','vehicle',v_req.vehicle_id,v_depot,v_clock) || jsonb_build_object('requires_charging','false','service','wash');
    v_proposal := ottoq_l2_propose_charge_disposition(v_req.vehicle_id, v_depot, v_ctx || jsonb_build_object('sim_run_id', p_sim_run_id));
    v_prop_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    IF (v_proposal->>'abstain')::boolean THEN v_deferred:=v_deferred+1;
      INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
      VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,'{}'::jsonb,'noop_no_candidate',v_prop_ms,v_prop_ms);
      CONTINUE; END IF;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('task_start','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_charge_disposition(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      IF COALESCE(v_action->>'verb','admit_wash') = 'skip_wash' THEN
        -- SERVICE-NEED ROUTING (2026-08-01): no wash/detail work outstanding, so do
        -- NOT burn one of the depot's 3 wash bays on a clean car. Advance the vehicle
        -- inside the SAME atomic visit to what it does still need. Nothing is booked
        -- and no stall is claimed, so the calendar cannot over-report.
        -- 0039: emit staging command instead of direct UPDATE
        PERFORM ottoq.ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'stage',
                jsonb_build_object('reason','no_wash_need','next_step',COALESCE(v_action->>'next_step','need_deploy')), v_clock);
        v_action := COALESCE(v_action,'{}'::jsonb) || jsonb_build_object('bay_booked', false, 'bay_stall_type', 'none');
      ELSE
      -- BAY ENTRY MOVED BELOW THE HELPER (Phase 3). It used to happen HERE, before any
      -- bay had been claimed or booked: if ottoq_enact_space_assignment then found no free
      -- bay, the vehicle was already 'in_wash_bay' with no stall and no calendar row --
      -- a bay physically occupied while the calendar showed it free. The state flip and
      -- the enter_wash command are now gated on the booking, exactly as (4b) already was.
      -- CALENDAR (wash/detail bay). CHOOSE + CLAIM + RECORD, one act.
      -- ottoq_enact_space_assignment picks the bay, reserves it, writes
      -- vehicles.current_stall_id and books the window in THIS transaction. The bay entry
      -- below is GATED on that result: no free bay means no entry, and the miss is recorded
      -- on the decision row as verb 'hold_no_bay'. The calendar can under-report a REFUSAL
      -- but it can no longer report a bay as free while a vehicle is standing in it.
      SELECT l.leg_id, l.leg_type, (l.planned_end_sim - l.planned_start_sim)
        INTO v_bay_leg_id, v_bay_leg_type, v_bay_dur
        FROM public.ottoq_itinerary_legs l
       WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
         AND l.status = 'planned' AND l.to_stall_id IS NULL
         AND l.leg_type IN ('wash','detail')
       ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      IF v_bay_leg_id IS NULL THEN
        -- FALLBACK -- THIS IS WHY leg_id WAS NULL ON EVERY ENACTED BOOKING (11 of 11 on
        -- run 4332b898, against 94 of 94 on the planner path). The forward planner
        -- ottoq_book_workflow books the leg AHEAD of time and stamps to_stall_id, so the
        -- cursor above (to_stall_id IS NULL) found nothing and enactment booked a SECOND
        -- row on a possibly different stall with no leg. Adopt the planned leg instead:
        -- ottoq_enact_space_assignment honours its reservation and
        -- ottoq_record_enacted_booking adopts that row rather than duplicating it.
        SELECT l.leg_id, l.leg_type, (l.planned_end_sim - l.planned_start_sim)
          INTO v_bay_leg_id, v_bay_leg_type, v_bay_dur
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
           AND l.status IN ('planned','active')
           AND l.leg_type IN ('wash','detail')
         ORDER BY (l.status = 'active') DESC, l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
      END IF;
      -- TOTAL allow-list leg_type -> purpose. Only the two wash-lane leg types can reach
      -- here; nothing is ever passed through to the CLOSED 9-label purpose CHECK.
      -- (no detail_bay stalls are seeded - detail shares the wash lane, as in ottoq_book_workflow)
      v_bay_purpose := CASE WHEN COALESCE(v_action->>'bay_kind', v_bay_leg_type) = 'detail' THEN 'detail' ELSE 'wash' END;
      v_bay_until := v_clock + GREATEST(
        COALESCE(v_bay_dur,
                 make_interval(mins => ottoq_policy_get(p_sim_run_id,'wash_bay_default_min',25)::int)),
        interval '1 minute');
      v_space := ottoq.ottoq_enact_space_assignment(p_sim_run_id, v_depot, v_req.vehicle_id,
                     'wash_bay', v_bay_purpose, v_clock, v_bay_until,
                     v_bay_leg_id, 'charge_disposition');
      v_bay_bkg := NULLIF(v_space->>'booking_id','')::uuid;
      IF v_bay_bkg IS NOT NULL AND v_bay_leg_id IS NOT NULL THEN
        UPDATE public.ottoq_itinerary_legs
           SET to_stall_id = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                               WHERE b.booking_id = v_bay_bkg)
         WHERE leg_id = v_bay_leg_id;
      END IF;
      IF COALESCE((v_space->>'assigned')::boolean, false) THEN
        -- ENTRY AND CALENDAR ARE ONE ACT. A real wash bay has been claimed AND booked in
        -- this transaction, so the command names the stall, the booking and the leg.
      -- 0039: vehicle state update handled by twin on 'enter_wash' command confirmation
        PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'enter_wash',
                jsonb_build_object('stall_id',   v_space->>'stall_id',
                                   'booking_id', v_space->>'booking_id',
                                   'leg_id',     v_bay_leg_id,
                                   'purpose',    v_bay_purpose), v_clock);
        v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                    || jsonb_build_object('bay_booked', v_bay_bkg IS NOT NULL,
                                          'bay_purpose', v_bay_purpose,
                                          'bay_stall_type', 'wash_bay',
                                          'stall_id', v_space->>'stall_id',
                                          'booking_id', v_space->>'booking_id',
                                          'leg_id', v_bay_leg_id);
      ELSE
        -- NO BAY -> DO NOT ENTER ONE. The vehicle is left exactly where this proposer's own
        -- 'wash_lane_full_hold' abstain leaves it (charge_complete_holding) and is retried
        -- next tick. No state write, no command, no booking. Throughput cannot regress:
        -- this branch is only reachable when there is genuinely no bookable wash bay, and
        -- release step (b) hard-frees stale bay stalls earlier in this same tick.
        v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                    || jsonb_build_object('verb','hold_no_bay', 'bay_booked', false,
                                          'bay_purpose', v_bay_purpose,
                                          'bay_stall_type', 'wash_bay');
        v_outcome := 'noop_no_candidate'; v_enacted := v_enacted - 1; v_deferred := v_deferred + 1;
      END IF;
      END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- ══════════════════════════════════════════════════════════════════════════════════
  -- (4b) NEEDS-CARD SPACE ROUTING  —  P1, 2026-08-01
  --
  -- WHAT THIS CLOSES. Before this block the engine literally could not decide "send this
  -- vehicle to the wash bay". The ONLY door into in_wash_bay/in_detail_bay was section (4),
  -- whose cursor is current_state='charge_complete_holding'. Measured on run c177c1ca over
  -- 573 ticks: ZERO admit_wash decisions, 5 skip_wash — while 371 vehicles were promoted
  -- straight from staged_awaiting_service to staged_for_departure by (5), a state from which
  -- no wash/detail door existed at all. That is the whole reason 51 of 51 (and 209 of 209
  -- before) enacted assignments were charging while 3 wash bays sat 100 pct idle.
  --
  -- WHAT IT DOES. For each vehicle HOLDING in staging, read public.ottoq_vehicle_needs_card,
  -- take the highest-priority must-do need that requires a SPACE, and place the vehicle into
  -- the space that need's lane requires — through ottoq_enact_space_assignment, so choosing
  -- the stall and writing the forward-calendar booking are ONE act against the SAME stall
  -- (the P0 rule, now extended past chargers).
  --
  -- SPACE MAP is read from service_cadence_policy.lane, never hardcoded, and is TOTAL:
  --   lane 'wash_bay'    (exterior_wash)                        -> wash_bay,    purpose 'wash'
  --   lane 'detail'      (interior_deep_clean)                  -> wash_bay,    purpose 'detail'
  --        ^ zero detail_bay stalls are seeded; detail shares the wash lane, exactly as
  --          ottoq_book_workflow and twin STEP 2 already do.
  --   lane 'service_bay' (fault_repair, sensor_calibration,
  --                       mechanical_pm, cosmetic_repair)       -> service_bay, purpose 'service'
  --   lane 'anchor'      (charge)      -> NOT HANDLED HERE, see CHARGE FIREWALL.
  --   lane 'cabin'/'exterior'/'digital'/'gate' -> NO SPACE AT ALL. That work overlaps
  --        charging and is already started at the stall by ottoq_start_concurrent_atoms;
  --        spending one of 3 wash or 2 service bays on it would be a straight loss.
  --   any lane the catalogue gains later -> no space, silently skipped. TOTAL FUNCTION
  --        (the 2026-08-01 leg_type lesson): an unknown lane can never reach a CHECK.
  --
  -- ══ ORDERING / PRIORITY RULE ══
  --   WITHIN a vehicle : lowest service_cadence_policy.sequence_order wins, so the visit is
  --     worked in the catalogue's own order (fault_repair 30 -> wash 40 -> detail 45 ->
  --     calibration 55 -> pm 60 -> cosmetic 70). One space at a time; the vehicle comes back
  --     through this block on a later tick for the next item, inside ONE atomic visit.
  --   ACROSS vehicles  : 1. urgency rank DESC (critical > overdue > due > due_soon > ok)
  --                      2. (0545, G270: fits_window left this ordering. Under rule 9 no car leaves
  --                         unfinished, and a car past its deploy time never "fits", so it sorted
  --                         the latest cars last. Earliest deadline first below.) Was: do not burn a scarce bay on work that
  --                         provably cannot finish before the vehicle is due out
  --                      3. minutes_to_deploy ASC — earliest deadline first (EDF)
  --                      4. open_must_do_min ASC — shortest job first, so a scarce bay
  --                         clears more vehicles per hour
  --                      5. vehicle_id — deterministic, seed-stable tiebreak
  --
  -- ══ CHARGE FIREWALL — five independent reasons this cannot regress charging ══
  --  1. Sections (1),(2),(3),(3b) are byte-for-byte unchanged by this migration, including
  --     Gate B in ottoq_honour_reservation_proposal and the cuOpt 'source' passthrough.
  --  2. This block only ever asks for 'wash_bay' or 'service_bay', and
  --     ottoq_enact_space_assignment REFUSES 'dcfc'/'l2' outright. No path built here can
  --     reserve, occupy or book a charger.
  --  3. Any vehicle whose card still lists 'charge' in must_do_now is SKIPPED and left to
  --     section (3). Charge is the anchor leg (sequence_order 10): energy first, then bays.
  --  4. It runs AFTER (3), so every charge decision this tick is already made and its stalls
  --     already reserved before one bay is considered.
  --  5. Separate staff pools: charging is capped by 'charging_staff', wash by
  --     LEAST(cleaning_staff, wash_supervisor), service by 'service_staff'. Bay work cannot
  --     consume a charging tech.
  --  NET EFFECT ON CHARGING IS POSITIVE: today a vehicle in a bay still holds the l2/dcfc
  --  stall it charged on, because nothing clears it. Occupying the bay moves
  --  vehicles.current_stall_id, which fires trg_sync_stall_occupancy and hands that charger
  --  straight back to section (3). Chargers are freed sooner, never later.
  --
  -- ══ ANTI-STARVATION ══ wash and service headroom are computed with the TWIN'S OWN
  -- capacity formulas, verbatim, so this block can never admit past the lane the twin itself
  -- would allow, and the two lanes are counted separately so neither can starve the other.
  --
  -- ══ IN-DEPOT REASSIGNMENT / ZONES ══ the cursor is restricted to current_state
  -- 'staged_awaiting_service', a HOLDING state. It structurally cannot pick up a vehicle that
  -- is charging, washing or being serviced, so it can never re-route work in progress and
  -- therefore never needs ottoq_indepot_reassignment_guard — this is forward progression to
  -- the next due leg of the same visit, which is exactly what (4) and (5) already do. Zone C
  -- (malfunction / congestion / flag) vehicles are skipped and left to the exception path
  -- that owns them. Zone is NOT required to be 'A' here: ottoq_approach_zone fails closed to
  -- 'B' for any vehicle with no approach-band row, which is every in-depot vehicle, so an
  -- A-only test would silently disable the whole block.
  --
  -- ══ COST ══ ottoq_vehicle_needs_card is a 116-row / ~250 ms view. It is evaluated ONCE per
  -- tick and only after two cheap pre-checks find both a waiting vehicle and lane headroom.
  -- ══════════════════════════════════════════════════════════════════════════════════
  -- 0782 (G502): with bay_open_shop, the 0003 exception below admits any car, not only one owed interrupted bay work
  v_open_shop := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'bay_open_shop', 0), 0) >= 1;
  SELECT count(*) FILTER (WHERE s.stall_type = 'wash_bay'::stall_type),
         count(*) FILTER (WHERE s.stall_type = 'service_bay'::stall_type)
    INTO v_wash_phys, v_svc_phys
    FROM stalls s
   WHERE s.depot_id = v_depot AND s.status NOT IN ('maintenance','closed');

  IF COALESCE(v_wash_phys,0) + COALESCE(v_svc_phys,0) > 0
     AND EXISTS (SELECT 1 FROM vehicles v
                  WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
                    AND v.current_state = 'staged_awaiting_service') THEN

    v_wash_open := GREATEST(0,
      LEAST(ottoq_sim_lane_capacity(p_sim_run_id,'cleaning_staff', GREATEST(COALESCE(v_wash_phys,0),1)),
            public.ottoq_wash_lane_staff_gate(p_sim_run_id, v_depot))   -- 0746: the supervisors, or none for robotic lanes
      - (SELECT count(*) FROM vehicles
          WHERE home_depot_id = v_depot AND current_state IN ('in_wash_bay','in_detail_bay')));
    v_svc_open := GREATEST(0,
      ottoq_sim_lane_capacity(p_sim_run_id,'service_staff', GREATEST(COALESCE(v_svc_phys,0),1))
      - (SELECT count(*) FROM vehicles
          WHERE home_depot_id = v_depot AND current_state = 'in_service_bay'));

    -- ══════════════ 0003 ANTI-STARVATION BUDGET ══════════════
    -- Resumed bay work outranks fresh work at equal urgency (see the cursor below), so
    -- without a ceiling a queue of interrupted vehicles could take an entire lane and
    -- fresh arrivals would wait. This caps how many of THIS TICK'S admissions per lane
    -- may go to resumption -- but ONLY while fresh candidates are actually competing for
    -- that same lane (fresh_waiting_lane > 0 in the loop). With no fresh demand the cap
    -- does not bite and idle bays are never held empty on principle.
    --   GREATEST(1, ...) is load-bearing: the defect being fixed is bay recovery of ZERO,
    --   so resumption must never be budgeted down to nothing.
    --   share 0.5 => at most half a lane's free bays (rounded up) per tick. With the
    --   depot's 3 wash / 2 service bays that is 1-2 per lane per tick, and the loop runs
    --   every tick, so five interrupted vehicles clear in a handful of ticks.
    v_res_share := LEAST(GREATEST(COALESCE(ottoq_policy_get(p_sim_run_id,'bay_resume_share_max',0.5),0.5), 0), 1);
    v_wash_res_cap := GREATEST(1, CEIL(COALESCE(v_wash_open,0) * v_res_share))::int;
    v_svc_res_cap  := GREATEST(1, CEIL(COALESCE(v_svc_open,0)  * v_res_share))::int;

    IF COALESCE(v_wash_open,0) + COALESCE(v_svc_open,0) > 0 THEN
      FOR v_need IN
        WITH card AS (
          SELECT c.vehicle_id, c.overall_urgency, c.must_do_now, c.minutes_to_deploy,
                 c.fits_window, c.open_must_do_min,
                 -- 0003: the ledger detector and the energy grade, read straight off the card.
                 c.owed_bay_svcs, c.rebook_owed, c.energy_urgency, c.soc_deficit_to_target
            FROM public.ottoq_vehicle_needs_card c
           WHERE c.depot_id = v_depot
             -- CHARGE FIRST (full-service visit doctrine, anchor leg): if energy is still a
             -- must-do, this vehicle belongs to section (3), not to a bay.
             --
             -- ══════════════ 0003: ONE NARROW EXCEPTION, AND WHY ══════════════
             -- MEASURED (run 093c20f4, vehicle 0ea2ccfe): its end-of-run card read
             -- must_do_now = {charge, interior_deep_clean, software_update}. The detail bay
             -- it had been pulled out of was still owed AND still must-do, and this single
             -- predicate excluded it anyway -- for the whole rest of the run.
             -- The exception is deliberately the narrowest one that fixes that case:
             --   (a) the vehicle OWES interrupted bay work (ledger, not cadence);
             --   (b) energy is not 'critical' -- a vehicle that will miss its SLA on charge
             --       is still section (3)'s, always;
             --   (c) there is NO free, available, unreserved charger at this depot RIGHT NOW.
             -- (c) is the load-bearing one. Section (3) has already run this tick with the
             -- very same availability predicate; if a plug existed this vehicle would be on
             -- it. So the bay costs the depot no charging whatsoever -- it is time the car
             -- would otherwise spend parked in staging waiting for a plug that does not exist.
             -- The moment a charger frees, the exception stops applying to new vehicles, and
             -- a car already in a bay is finishing an atomic leg, not being held off energy.
             AND ( NOT ('charge' = ANY (COALESCE(c.must_do_now, '{}'::text[]))
                        OR COALESCE(c.soc_pct, 0) < public.ottoq_effective_target_soc_at(c.vehicle_id, v_clock) - 1)   /* 0543: the one charge rule (G244); the card's deficit is to 100 and left a car at 99% to neither */
                   OR ( (COALESCE(c.rebook_owed, false) OR v_open_shop)   /* 0782 (G502): any car, with bay_open_shop */
                        AND COALESCE(c.energy_urgency, 'ok') <> 'critical'
                        AND NOT EXISTS (
                              SELECT 1 FROM stalls s3
                                JOIN ottoq_ocpp_chargers c3 ON c3.charger_id = s3.ocpp_charger_id
                               WHERE s3.depot_id = v_depot
                                 AND s3.stall_type::text IN ('dcfc','l2')
                                 AND s3.current_vehicle_id IS NULL
                                 AND c3.station_state = 'Available'
                                 AND (s3.reserved_by IS NULL OR s3.reserved_by = c.vehicle_id
                                      OR s3.reservation_expires_at <= v_clock)) ) )
        ), spaced AS (
          SELECT k.vehicle_id, k.overall_urgency, k.minutes_to_deploy, k.fits_window,
                 k.open_must_do_min, x.svc, p.lane, p.sequence_order,
                 -- 0003: is THIS pick a resumption of work the depot already took away?
                 COALESCE(x.svc = ANY (COALESCE(k.owed_bay_svcs, '{}'::text[])), false) AS is_resume,
                 -- 0003: EFFECTIVE urgency. A job that was booked, started and then
                 -- interrupted was must-do when it was booked, so it is at least 'due' --
                 -- even if the twin has since reset its cadence clock by crediting a
                 -- 0.46-minute service as finished (run 093c20f4, vehicle 5cee8fb3). Floor
                 -- it at 'due' (rank 3) and no higher: fresh 'overdue'/'critical' work still
                 -- wins outright, so this can never starve a genuinely urgent new arrival.
                 -- overall_urgency itself is NOT touched -- too many readers depend on it.
                 GREATEST(public.ottoq_urgency_rank(k.overall_urgency),
                          CASE WHEN x.svc = ANY (COALESCE(k.owed_bay_svcs, '{}'::text[]))
                               THEN public.ottoq_urgency_rank('due') ELSE 0 END) AS eff_rank,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash_bay'
                             WHEN 'detail'      THEN 'wash_bay'
                             WHEN 'service_bay' THEN 'service_bay' END AS stall_type,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash'
                             WHEN 'detail'      THEN 'detail'
                             WHEN 'service_bay' THEN 'service' END AS purpose,
                 CASE p.lane WHEN 'wash_bay'    THEN 'in_wash_bay'
                             WHEN 'detail'      THEN 'in_detail_bay'
                             WHEN 'service_bay' THEN 'in_service_bay' END AS new_state,
                 CASE p.lane WHEN 'wash_bay'    THEN 'wash_time'
                             WHEN 'detail'      THEN 'detail_time'
                             WHEN 'service_bay' THEN 'maintenance_time' END AS time_key,
                 CASE p.lane WHEN 'wash_bay'    THEN 9
                             WHEN 'detail'      THEN 25
                             ELSE public.ottoq_service_bay_seat_base_min(p_sim_run_id, k.vehicle_id, x.svc, 40) END AS base_min   -- 0842
            FROM card k
            -- 0543 (CLAUDE.md rule 9): the card's must-do list and every wash or detail service still open on the car's
            -- visit. Every service OTTO-Q finds a car to need is required, and a staged car has no other door to those
            -- bays: the service flow's wash lane takes only cars coming off a charger.
            CROSS JOIN LATERAL (SELECT DISTINCT u.svc
                                  FROM unnest(COALESCE(k.must_do_now, '{}'::text[])
                                              || ARRAY(SELECT a->>'svc'
                                                         FROM ottoq_visit_needs vn
                                                         CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
                                                         JOIN public.service_cadence_policy cp
                                                           ON cp.svc = a->>'svc' AND cp.is_active
                                                          AND cp.lane IN ('wash_bay','detail')
                                                        WHERE vn.vehicle_id = k.vehicle_id AND vn.sim_run_id = p_sim_run_id
                                                          AND vn.status IN ('open','in_progress')
                                                          AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))) AS u(svc)) AS x(svc)
            JOIN public.service_cadence_policy p ON p.svc = x.svc AND p.is_active
           WHERE p.lane IN ('wash_bay','detail','service_bay')
             -- 0862 (rule 9): a car whose tire replacement is due and whose wheel set is not in a wall is not sent to a
             -- service bay. It goes once, when its set is there, and all its service-bay work is done in that seat.
             AND NOT (p.lane = 'service_bay' AND public.ottoq_wheel_set_waits(k.vehicle_id))
             -- 0816: a deep clean that waits for the car's post is not routed to a bay
             AND NOT (x.svc = 'interior_deep_clean'
                      AND public.ottoq_deep_clean_waits_for_post(p_sim_run_id, k.vehicle_id))
        ), pick AS (
          -- SEQUENCE inside the visit: the catalogue's own order -- except that 0003 puts
          -- UNFINISHED work first. If a vehicle both owes an interrupted job and has fresh
          -- cadence work due, finish what the depot already started. That is the atomic
          -- full-service visit read literally.
          SELECT DISTINCT ON (s.vehicle_id) s.*
            FROM spaced s
           ORDER BY s.vehicle_id, s.is_resume DESC, s.sequence_order, s.svc
        ), ranked AS (
          SELECT pk.vehicle_id, pk.svc, pk.lane, pk.stall_type, pk.purpose, pk.new_state,
                 pk.time_key, pk.base_min, pk.overall_urgency, pk.minutes_to_deploy,
                 pk.fits_window, pk.open_must_do_min, pk.sequence_order, pk.is_resume,
                 pk.eff_rank, v.fleet_operator_id,
                 -- 0747 (G461): the uptime-first key, NULL with bay_order_uptime_first off (then NULLs tie, and the
                 -- order below is the order before 0747)
                 public.ottoq_bay_uptime_order_key(p_sim_run_id, pk.vehicle_id, pk.svc, pk.is_resume, v_clock) AS upf_key
            FROM pick pk
            JOIN vehicles v ON v.id = pk.vehicle_id
           WHERE v.home_depot_id = v_depot AND v.category = 'autonomous'
             AND v.current_state = 'staged_awaiting_service'
             AND COALESCE(public.ottoq_approach_zone(pk.vehicle_id, p_sim_run_id),'B') <> 'C'
             -- 0817: nor a car this tick's cabin-stop step sent to a post, or marked for one
             AND NOT (public.ottoq_wash_bay_exterior_only(p_sim_run_id)
                      AND (EXISTS (SELECT 1 FROM public.ottoq_vehicle_commands vc
                                    WHERE vc.vehicle_id = pk.vehicle_id AND vc.sim_run_id = p_sim_run_id
                                      AND vc.issued_at = v_clock AND vc.status = 'issued' AND vc.payload ? 'stall_id')
                           OR EXISTS (SELECT 1 FROM ottoq_visit_needs cn, jsonb_array_elements(cn.atoms) ca
                                       WHERE cn.vehicle_id = pk.vehicle_id AND cn.sim_run_id = p_sim_run_id
                                         AND cn.status IN ('open','in_progress') AND ca ? 'cabin_stop_stall_id')))
             -- 0761 (G479): a car its stall's cleaning arm is at work in, or an unfinished data transfer holds on its
             -- uplink stall, is passed over, as section (4) passes it over (0695, 0758). The twin stages a robotic
             -- charger's car in the tick its charge stops, still on the charger. False for every car while no dial
             -- raises such work.
             AND NOT ottoq.ottoq_uplink_transfer_holds(pk.vehicle_id, p_sim_run_id)
             -- 0761 (G472): and with bay_walkin_waits_for_the_arm, a car the charge arm still holds (the interlock's
             -- own test), as section (4) passes it over (0011-TETHER). Asked to move it, the interlock refuses and the
             -- refusal is filed as an exception; the car is read again next tick, once the arm lets go.
             AND NOT (public.ottoq_policy_get(p_sim_run_id, 'bay_walkin_waits_for_the_arm', 0) >= 0.5
                      AND public.ottoq_vehicle_is_tethered(pk.vehicle_id, v_clock))
        )
        SELECT rk.*,
               -- 0003: how many FRESH candidates are competing for this same lane this tick.
               -- Window functions are evaluated over the whole qualifying set BEFORE the
               -- LIMIT, so this is the true competing demand, not just what fits in 20 rows.
               -- The resumption budget below only bites when this is > 0.
               count(*) FILTER (WHERE NOT rk.is_resume) OVER (PARTITION BY rk.stall_type)
                 AS fresh_waiting_lane
               -- 0169: rank over the WHOLE qualifying set so the loop can see the
               -- candidates the tick budget excludes, instead of dropping them
               -- before they are ever named. Same ordering as the LIMIT it replaces.
               , row_number() OVER (ORDER BY rk.upf_key ASC NULLS LAST,   -- 0747
                                             rk.eff_rank DESC,
                                             rk.is_resume DESC,
                                             rk.minutes_to_deploy ASC NULLS LAST,
                                             rk.open_must_do_min ASC NULLS LAST,
                                             rk.vehicle_id) AS seat_rank
               , count(*) OVER () AS seat_qualified
          FROM ranked rk
         ORDER BY rk.upf_key ASC NULLS LAST,   -- 0747
                  rk.eff_rank DESC,
                  rk.is_resume DESC,
                  rk.minutes_to_deploy ASC NULLS LAST,
                  rk.open_must_do_min ASC NULLS LAST,
                  rk.vehicle_id
      LOOP
        -- 0169: the tick budget, recorded rather than silent. A vehicle past the
        -- budget was never considered; noop_no_candidate would be a lie about it.
        IF v_need.seat_rank > public.ottoq_policy_get(p_sim_run_id, 'decide_seat_batch', 20) THEN
          INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
          VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'stall_assignment','vehicle',v_need.vehicle_id,
                  jsonb_build_object('seat_rank',v_need.seat_rank,'seat_qualified',v_need.seat_qualified,
                                     'seat_batch',public.ottoq_policy_get(p_sim_run_id,'decide_seat_batch',20),
                                     'stall_type',v_need.stall_type,'lane',v_need.lane),
                  '{}'::jsonb,'{}'::jsonb,'deferred_tick_budget',0,0);
          CONTINUE;
        END IF;
        IF v_need.stall_type = 'wash_bay'    AND COALESCE(v_wash_open,0) <= 0 THEN CONTINUE; END IF;
        IF v_need.stall_type = 'service_bay' AND COALESCE(v_svc_open,0)  <= 0 THEN CONTINUE; END IF;
        -- 0003 ANTI-STARVATION: hold resumption to its per-lane share of THIS tick's
        -- admissions, and only while fresh work is actually queued for the same lane.
        -- Skipping here is a pure CONTINUE: the vehicle keeps its place in the next tick's
        -- cursor with its 'due' floor intact, so nothing is dropped, only sequenced.
        IF COALESCE(v_need.is_resume,false) AND COALESCE(v_need.fresh_waiting_lane,0) > 0 THEN
          IF v_need.stall_type = 'wash_bay'    AND v_wash_res_used >= COALESCE(v_wash_res_cap,1) THEN CONTINUE; END IF;
          IF v_need.stall_type = 'service_bay' AND v_svc_res_used  >= COALESCE(v_svc_res_cap,1)  THEN CONTINUE; END IF;
        END IF;

        v_built := v_built + 1; v_t0 := clock_timestamp();
        v_over := false; v_safe := false; v_block_codes := '{}'; v_rule_rows := NULL;
        v_ctx := ottoq_build_decision_context('task_start','vehicle',v_need.vehicle_id,v_depot,v_clock)
                 || jsonb_build_object('need', v_need.svc, 'lane', v_need.lane,
                      'stall_type', v_need.stall_type, 'purpose', v_need.purpose,
                      'overall_urgency', v_need.overall_urgency,
                      'minutes_to_deploy', v_need.minutes_to_deploy,
                      'fits_window', v_need.fits_window,
                      'open_must_do_min', v_need.open_must_do_min,
                      'sequence_order', v_need.sequence_order,
                      -- 0003: make bay RECOVERY countable straight off the decision row.
                      'is_resume', COALESCE(v_need.is_resume,false),
                      'eff_urgency_rank', v_need.eff_rank,
                      'fresh_waiting_lane', v_need.fresh_waiting_lane,
                      'resume_cap_lane', CASE WHEN v_need.stall_type = 'wash_bay'
                                              THEN v_wash_res_cap ELSE v_svc_res_cap END,
                      'requires_charging','false','service', v_need.purpose)
                 || CASE WHEN v_need.upf_key IS NULL THEN '{}'::jsonb
                         ELSE jsonb_build_object('uptime_key', to_jsonb(v_need.upf_key)) END   -- 0747
                 || CASE WHEN v_open_shop AND ottoq.ottoq_vehicle_owes_charge_now(v_need.vehicle_id, v_clock)
                         THEN jsonb_build_object('bay_before_charge', true) ELSE '{}'::jsonb END;   -- 0782 (G502)
        v_proposal := jsonb_build_object('abstain', false, 'verb','assign_stall',
                        'resolved_action_context','stall_assignment', 'source','needs_card',
                        'vehicle_id', v_need.vehicle_id, 'stall_type', v_need.stall_type,
                        'purpose', v_need.purpose, 'need', v_need.svc, 'requested_kw', 0,
                        -- 0003: recorded on the PROPOSAL, not on the booking. p_source of
                        -- ottoq.ottoq_enact_space_assignment is deliberately left at the
                        -- existing literal 'needs_card' -- inventing a new vocabulary value
                        -- for a downstream writer is exactly the 2026-08-01 leg_type trap.
                        'is_resume', COALESCE(v_need.is_resume,false));
        v_prop_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;

        v_t0 := clock_timestamp();
        SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
               jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
          INTO v_blocks, v_block_codes, v_rule_rows
          FROM ottoq_shield_probe('task_start','vehicle',v_need.vehicle_id,v_ctx,v_need.fleet_operator_id,v_depot);
        v_shield_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;

        v_t0 := clock_timestamp();
        IF COALESCE(v_blocks,0) > 0 THEN
          -- SHIELD BLOCKS => take NO space. The vehicle stays in staging and section (5)
          -- handles it exactly as today. Bays are ADDITIVE, so a refusal here can only ever
          -- return the engine to its pre-P1 behaviour - never worse.
          v_action := jsonb_build_object('verb','hold_no_space','reason','shield_block');
          v_safe := true; v_over := true; v_outcome := 'overridden_to_default'; v_overc := v_overc + 1;
        ELSE
          -- TIMING BELONGS TO THE TWIN. ottoq_sim_service_minutes is the exact function
          -- twin STEP 2 uses for its own admissions, so routing a car here cannot invent a
          -- new dwell regime. The planner's timed leg is preferred whenever one exists.
          -- 0549 (G278): the leg's length from now, not its planned end. A car seated now is
          -- served now; asking for the bay until a leg planned hours later held the bay until then.
          SELECT l.leg_id, v_clock + (l.planned_end_sim - l.planned_start_sim) INTO v_bay_leg_id, v_bay_until
            FROM public.ottoq_itinerary_legs l
           WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_need.vehicle_id
             AND l.status = 'planned' AND l.to_stall_id IS NULL
             AND l.leg_type = public.ottoq_svc_to_leg_type(v_need.svc)
             AND l.planned_end_sim IS NOT NULL AND l.planned_end_sim > v_clock
           ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
          v_bay_until := GREATEST(
            COALESCE(v_bay_until,
                     v_clock + make_interval(mins => GREATEST(
                       ottoq_sim_service_minutes(p_sim_run_id, v_need.time_key, v_need.base_min)::int, 1))),
            v_clock + interval '1 minute');

          v_space := ottoq.ottoq_enact_space_assignment(
                       p_sim_run_id, v_depot, v_need.vehicle_id, v_need.stall_type,
                       v_need.purpose, v_clock, v_bay_until, v_bay_leg_id, 'needs_card');
          -- 0553 (G283): a bay held for a car that cannot be here before this one would finish gives way to it.
          -- ottoq_yield_bay_holds moves those holds to their car's ETA; then the assignment is tried once more.
          IF NOT COALESCE((v_space->>'assigned')::boolean, false)
             AND COALESCE(v_space->>'reason', '') = 'no_free_space' THEN
            IF ottoq.ottoq_yield_bay_holds(p_sim_run_id, v_depot, v_need.stall_type, v_clock, v_bay_until,
                                           v_need.vehicle_id) > 0 THEN
              v_space := ottoq.ottoq_enact_space_assignment(
                           p_sim_run_id, v_depot, v_need.vehicle_id, v_need.stall_type,
                           v_need.purpose, v_clock, v_bay_until, v_bay_leg_id, 'needs_card')
                         || jsonb_build_object('yielded_holds', true);
            END IF;
          END IF;

          IF COALESCE((v_space->>'assigned')::boolean, false) THEN
               -- 0039: bay entry handled by twin on command confirmation below
            -- 0846: the seat names the work it is for. ottoq_booking_why reads the need from the car's open visit; a car
            -- on the depot when its run began has none, so a service seat read "need 'service_due'
            -- (inferred_from_purpose)" while this block had chosen it for one service. Record that service, and why.
            IF v_need.purpose = 'service' AND (v_space->>'booking_id') IS NOT NULL THEN
              UPDATE public.ottoq_stall_bookings b
                 SET need_atom = v_need.svc,
                     why = replace(b.why, 'need ''service_due'' (inferred_from_purpose)',
                                   format('need %L (needs card: %s)', v_need.svc,
                                          COALESCE(public.ottoq_service_reason(v_need.vehicle_id, v_need.svc, v_clock),
                                                   'must-do now')))
               WHERE b.booking_id = (v_space->>'booking_id')::uuid AND b.need_atom IS NULL;
            END IF;
            IF v_need.stall_type = 'wash_bay' THEN
              v_wash_open := v_wash_open - 1;
              IF COALESCE(v_need.is_resume,false) THEN v_wash_res_used := v_wash_res_used + 1; END IF;
            ELSE
              v_svc_open := v_svc_open - 1;
              IF COALESCE(v_need.is_resume,false) THEN v_svc_res_used := v_svc_res_used + 1; END IF;
            END IF;
            v_action := v_proposal || v_space
                        || jsonb_build_object('verb','assign_stall',
                             'stall_id', v_space->>'stall_id',
                             'bay_booked', (v_space->>'booking_id') IS NOT NULL,
                             -- 0003: THE P0 NUMERATOR. A true here is one unit of
                             -- "cut-short bay work re-booked into a space it holds".
                             'resumed_bay_work', COALESCE(v_need.is_resume,false),
                             'resumed_need', CASE WHEN COALESCE(v_need.is_resume,false)
                                                  THEN v_need.svc ELSE NULL END);
            v_outcome := 'enacted'; v_enacted := v_enacted + 1;
            -- 0081: a bay assignment must SEAT the vehicle. proceed_to_stall only moves
            -- current_stall_id and leaves current_state unchanged, so the wash/service never
            -- started, section (5) yanked the still-staged vehicle back out, and the booking
            -- died 'bay_exit_before_planned_end' -- measured 28x in one run. enter_wash /
            -- enter_service carry the state transition (in_wash_bay / in_detail_bay /
            -- in_service_bay) exactly like sections (4) and (5) already emit for their bays.
            PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_need.vehicle_id,
              CASE WHEN v_need.stall_type = 'service_bay' THEN 'enter_service' ELSE 'enter_wash' END,
              jsonb_build_object('stall_id',   v_space->>'stall_id',
                                 'booking_id', v_space->>'booking_id',
                                 'leg_id',     v_bay_leg_id,
                                 'purpose',    v_need.purpose,
                                 'reason',     'needs_card_' || v_need.purpose,
                                 'need',       v_need.svc), v_clock);
          ELSE
            v_action := v_proposal || COALESCE(v_space,'{}'::jsonb)
                        || jsonb_build_object('verb','hold_no_space',
                             'resumed_bay_work', COALESCE(v_need.is_resume,false));
            v_outcome := 'noop_no_candidate'; v_deferred := v_deferred + 1;
          END IF;
        END IF;
        v_enact_ms := EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
        -- action_context 'task_start' matches the probe context used by (4) and (5) for bay
        -- admissions; resolved_action_context 'stall_assignment' is the HONEST classification
        -- because a space really was claimed AND booked - which is also what makes bays
        -- finally countable in the enacted_stall_by_space_type metric that read 51/51 charging.
        INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
        VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','stall_assignment','vehicle',v_need.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
      END LOOP;
    END IF;
  END IF;

  -- (5) SERVICE SEQUENCING
  -- 0081: SERVICE SEQUENCING must not promote a vehicle that still owes must-do WASH or
  -- DETAIL work. That work belongs to (4b), which routes it to the wash lane. Before this guard,
  -- ottoq_l2_propose_service saw no service_bay atom on a wash-due vehicle, returned
  -- 'promote_ready', and emitted stage(ready:true) in the SAME tick (4b) routed it to the wash
  -- bay -- the vehicle oscillated and the wash never ran. Skip wash/detail-must-do vehicles here;
  -- (4b) seats them, and this loop re-sees them on a later tick once the wash is done.
  FOR v_req IN
    SELECT v.id AS vehicle_id, v.fleet_operator_id, v.config->>'svc_step' AS svc_step
      FROM vehicles v WHERE v.home_depot_id=v_depot AND v.category='autonomous'
       AND v.current_state='staged_awaiting_service'
       -- 0761 (G479, G472): passed over while the cleaning arm or a data transfer holds the car, and with
       -- bay_walkin_waits_for_the_arm while the charge arm does, as in (4b) above.
       AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
       AND NOT (public.ottoq_policy_get(p_sim_run_id, 'bay_walkin_waits_for_the_arm', 0) >= 0.5
                AND public.ottoq_vehicle_is_tethered(v.id, v_clock))
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
                        WHERE n.vehicle_id = v.id AND n.status IN ('open','in_progress') AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                          AND a->>'svc' IN ('exterior_wash','interior_deep_clean')
                          AND COALESCE(a->>'must_do','false') = 'true'
                          AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))
       -- 0844: nor a car this tick has already sent to a stall ((4b) above). Admitting it again released (4b)'s booking
       -- to its first second, and the car was seated for a minute (run 0dc17f83). It is seen again next tick.
       AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_commands vc
                        WHERE vc.vehicle_id = v.id AND vc.sim_run_id = p_sim_run_id
                          AND vc.issued_at = v_clock AND vc.status = 'issued' AND vc.payload ? 'stall_id')
       -- 0845: nor a car that owes a tire job its visit does not carry (it is on the needs card alone: a car on the depot
       -- when its run began has no visit). (4b) above seats it and names the job. Admitted here, its command named no
       -- job the visit carries, and the bay exit would have credited nothing. It is seen again once the job is done.
       AND NOT public.ottoq_wheel_set_waits(v.id)   -- 0862: nor a car that waits for its wheel set (see (4b))
       AND NOT (public.ottoq_tire_job_owed(v.id, v_clock)
                AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n2, jsonb_array_elements(n2.atoms) a2
                                 WHERE n2.vehicle_id = v.id AND n2.status IN ('open','in_progress')
                                   AND COALESCE(n2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                     = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
                                   AND a2->>'svc' IN ('tire_replacement','tire_rotation')
                                   AND COALESCE(a2->>'status','pending') NOT IN ('done','cancelled','skipped')))
     ORDER BY v.last_state_change ASC NULLS FIRST, v.id LIMIT 40
  LOOP
    v_built:=v_built+1; v_t0:=clock_timestamp(); v_over:=false; v_safe:=false; v_block_codes:='{}'; v_disarm:='[]'::jsonb;
    v_ctx := ottoq_build_decision_context('task_start','vehicle',v_req.vehicle_id,v_depot,v_clock) || jsonb_build_object('svc_step', v_req.svc_step, 'requires_charging','false','service','service');
    -- A1: cuOpt/Nemotron may propose the service order; heuristic is the fallback.
    -- 0848 (G558): an outside admit_service is taken only when this block's own heuristic would admit the car now. A
    -- proposal outlives its reason (ottoq_l2_external_proposal keeps it at least 35 real minutes, 4.7 sim-hours at 8x):
    -- made while a car's cabin clean ran at its charger post, it seated the car in a service bay for 45 minutes after the
    -- clean was done, with no service-bay work and its step need_deploy (run 02fca960, twice in 95 sim-minutes). Any other
    -- outside verb, and an outside admit the heuristic agrees with, is taken as before.
    v_proposal := ottoq_l2_external_proposal(p_sim_run_id, 'service_sequencing', 'vehicle', v_req.vehicle_id);
    IF v_proposal IS NULL
       OR (v_proposal->>'verb' = 'admit_service'
           AND (ottoq_l2_propose_service(v_req.vehicle_id, v_depot, v_ctx))->>'verb' IS DISTINCT FROM 'admit_service') THEN
      v_proposal := ottoq_l2_propose_service(v_req.vehicle_id, v_depot, v_ctx);
    END IF;
    v_prop_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    SELECT count(*) FILTER (WHERE would_block), array_agg(rule_code) FILTER (WHERE would_block),
           jsonb_agg(jsonb_build_object('rule_code',rule_code,'passed',passed,'reason',reason,'enforcement_taken',enforcement_taken,'severity',severity))
      INTO v_blocks, v_block_codes, v_rule_rows
      FROM ottoq_shield_probe('task_start','vehicle',v_req.vehicle_id,v_ctx,v_req.fleet_operator_id,v_depot);
    v_shield_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    v_t0:=clock_timestamp();
    IF COALESCE(v_blocks,0)>0 THEN v_action:=ottoq_l1_safe_default_service(v_req.vehicle_id,v_ctx); v_safe:=true; v_over:=true; v_outcome:='overridden_to_default'; v_overc:=v_overc+1;
    ELSE
      v_action:=v_proposal; v_outcome:='enacted'; v_enacted:=v_enacted+1;
      IF v_action->>'verb'='admit_service' THEN
        -- BAY ENTRY MOVED BELOW THE HELPER (Phase 3) -- same defect and same fix as (4).
        -- CALENDAR (service bay). CHOOSE + RECORD ONLY, never gating - same contract as (4).
        SELECT l.leg_id, (l.planned_end_sim - l.planned_start_sim)
          INTO v_bay_leg_id, v_bay_dur
          FROM public.ottoq_itinerary_legs l
         WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
           AND l.status = 'planned' AND l.to_stall_id IS NULL
           AND l.leg_type IN ('service','mechanical_pm','fault_repair','sensor_calibration','cosmetic_repair')
         ORDER BY l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
        IF v_bay_leg_id IS NULL THEN
          -- FALLBACK: adopt the leg the forward planner already booked (see section (4)).
          SELECT l.leg_id, (l.planned_end_sim - l.planned_start_sim)
            INTO v_bay_leg_id, v_bay_dur
            FROM public.ottoq_itinerary_legs l
           WHERE l.sim_run_id = p_sim_run_id AND l.vehicle_id = v_req.vehicle_id
             AND l.status IN ('planned','active')
             AND l.leg_type IN ('service','mechanical_pm','fault_repair','sensor_calibration','cosmetic_repair')
           ORDER BY (l.status = 'active') DESC, l.seq, l.planned_start_sim, l.planned_end_sim, l.leg_id /* 0129 */ LIMIT 1;
        END IF;
        -- TOTAL allow-list: all five of those leg types collapse to the single legal
        -- purpose 'service'. The leg_type itself is NEVER passed through.
        v_bay_until := v_clock + GREATEST(
          COALESCE(v_bay_dur,
                   make_interval(mins => public.ottoq_service_bay_seat_base_min(p_sim_run_id, v_req.vehicle_id, NULL,
                                              ottoq_policy_get(p_sim_run_id,'service_bay_default_min',45))::int)),   -- 0842
          interval '1 minute');
        v_space := ottoq.ottoq_enact_space_assignment(p_sim_run_id, v_depot, v_req.vehicle_id,
                       'service_bay', 'service', v_clock, v_bay_until,
                       v_bay_leg_id, 'service_sequencing');
        v_bay_bkg := NULLIF(v_space->>'booking_id','')::uuid;
        IF v_bay_bkg IS NOT NULL AND v_bay_leg_id IS NOT NULL THEN
          UPDATE public.ottoq_itinerary_legs
             SET to_stall_id = (SELECT b.stall_id FROM public.ottoq_stall_bookings b
                                 WHERE b.booking_id = v_bay_bkg)
           WHERE leg_id = v_bay_leg_id;
        END IF;
        IF COALESCE((v_space->>'assigned')::boolean, false) THEN
      -- 0039: vehicle state update handled by twin on 'enter_service' command confirmation
          PERFORM ottoq_emit_vehicle_command(p_sim_run_id, v_depot, v_req.vehicle_id, 'enter_service',
                  jsonb_build_object('stall_id',   v_space->>'stall_id',
                                     'booking_id', v_space->>'booking_id',
                                     'leg_id',     v_bay_leg_id,
                                     'purpose',    'service'), v_clock);
          v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                      || jsonb_build_object('bay_booked', v_bay_bkg IS NOT NULL,
                                            'bay_purpose', 'service',
                                            'bay_stall_type', 'service_bay',
                                            'stall_id', v_space->>'stall_id',
                                            'booking_id', v_space->>'booking_id',
                                            'leg_id', v_bay_leg_id);
        ELSE
          -- NO BAY -> DO NOT ENTER ONE. Identical in effect to this proposer's own
          -- 'hold_in_queue': the vehicle stays in staged_awaiting_service and is retried.
          v_action := COALESCE(v_action,'{}'::jsonb) || COALESCE(v_space,'{}'::jsonb)
                      || jsonb_build_object('verb','hold_no_bay', 'bay_booked', false,
                                            'bay_purpose', 'service',
                                            'bay_stall_type', 'service_bay');
          v_outcome := 'noop_no_candidate'; v_enacted := v_enacted - 1; v_deferred := v_deferred + 1;
        END IF;
      ELSIF v_action->>'verb' = 'hold_in_queue' THEN
        -- SERVICE-NEED HOLD: must-do bay work outstanding and no free bay (or the
        -- shield blocked). Leave the vehicle in staged_awaiting_service - no state
        -- write at all - so the service queue keeps it instead of redeploying a
        -- vehicle with mandatory work open. The proposer bounds this with a
        -- patience threshold, so a hold can never strand a vehicle.
        NULL;
      ELSE
      -- 0469 (G200): no command. This emitted stage {ready: true} every tick for every ready car (7,686 on
        -- 317d4331) and the door maps stage to no transition; the release happens in the service flow's
        -- readiness gate, which reads the car's step. The decision row below still records the verdict.
        NULL;
      END IF;
    END IF;
    v_enact_ms:=EXTRACT(MILLISECOND FROM (clock_timestamp()-v_t0))::int;
    INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,snapshot_id,action_context,resolved_action_context,entity_type,entity_id,context_frame,proposed_action,enacted_action,overridden,override_rule_codes,rule_results,safe_default_taken,outcome_status,propose_latency_ms,shield_latency_ms,enact_latency_ms,total_latency_ms)
    VALUES (p_sim_run_id,v_tick,v_clock,v_depot,v_snapshot_id,'task_start','task_start','vehicle',v_req.vehicle_id,v_ctx,v_proposal,v_action,v_over,v_block_codes,COALESCE(v_rule_rows,'[]'::jsonb),v_safe,v_outcome,v_prop_ms,v_shield_ms,v_enact_ms,COALESCE(v_prop_ms,0)+COALESCE(v_shield_ms,0)+COALESCE(v_enact_ms,0));
  END LOOP;

  -- A3: close the external-proposal lifecycle for this tick — consumed
  -- (entity got an enacted decision) → 'enacted'; past-freshness → 'expired'.
  UPDATE ottoq_external_proposals p
     SET status='enacted', disposition_reason='enacted_by_kernel',
         disposed_at=clock_timestamp(), disposed_tick=v_tick
   WHERE p.sim_run_id=p_sim_run_id AND p.status='pending'
     AND EXISTS (SELECT 1 FROM ottoq_decisions d
                  WHERE d.sim_run_id=p_sim_run_id AND d.tick_seq=v_tick
                    AND d.entity_id=p.entity_id AND d.outcome_status='enacted'
                    AND d.enacted_action->>'source' = p.source);
  -- honest pre-emption: the entity was decided this tick, but NOT by this proposal
  UPDATE ottoq_external_proposals p
     SET status='superseded', disposition_reason='entity_decided_by_other_proposal',
         disposed_at=clock_timestamp(), disposed_tick=v_tick
   WHERE p.sim_run_id=p_sim_run_id AND p.status='pending'
     AND EXISTS (SELECT 1 FROM ottoq_decisions d
                  WHERE d.sim_run_id=p_sim_run_id AND d.tick_seq=v_tick
                    AND d.entity_id=p.entity_id AND d.outcome_status='enacted');
  PERFORM public.ottoq_dispose_external_proposals(p_sim_run_id, v_tick, v_clock, false);

  -- ══════════════════ BUILD 3: THE INSPECT SEAM (ADDITIVE) ══════════════════
  -- 177 inspect legs ended the prior run still 'planned' across 110 arriving vehicles
  -- while 14 inspection stalls per depot sat idle, because (1) the needs card never
  -- emits 'interior_inspection', (2) this tick's bay loop filters to lanes
  -- wash_bay/detail/service_bay and inspection is lane 'cabin', and (3) inspection
  -- stalls are stall_type='staging' so no caller could address them.
  -- Placed HERE, last, on purpose: charging (3), the bay loop and service sequencing
  -- (5) have all already run, so the seam can only take vehicles nothing else claimed.
  -- It never raises (see the handler inside) -- the 2026-08-01 leg_type lesson.
  v_enacted := v_enacted + COALESCE(
    ottoq.ottoq_enact_inspection_seam(p_sim_run_id, v_depot, v_tick, v_snapshot_id, v_clock), 0);

  PERFORM ottoq.ottoq_link_bookings_to_decisions(p_sim_run_id, v_tick);

  RETURN ROW(v_tick, v_clock, v_built, v_enacted, v_overc, v_deferred, v_errored, v_disn,
             (SELECT COALESCE(SUM(total_latency_ms),0) FROM ottoq_decisions WHERE sim_run_id=p_sim_run_id AND tick_seq=v_tick))::ottoq_decide_tick_result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_kpi_charge_wait(p_run uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  -- 0501 (G233): the wait for a charger, beside KPI 5 and not inside it. A visit counts when it
  -- arrived owing a charge. Its wait runs from its arrival to its first charging session before the
  -- car's next dispatch. A visit still owed at the run's clock is waiting, and its wait so far is a
  -- floor, never a finished wait.
  WITH h AS (
    SELECT r.sim_run_id AS run, r.sim_clock_current AS horizon
      FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_run),
  v AS (
    SELECT vn.visit_id, vn.vehicle_id, vn.arrived_at,
           (SELECT a FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge' LIMIT 1) AS ca
      FROM public.ottoq_visit_needs vn, h
     WHERE vn.sim_run_id = h.run AND vn.arrived_at IS NOT NULL AND vn.arrived_at <= h.horizon
       AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a WHERE a->>'svc' = 'charge')),
  w AS (
    SELECT v.*, h.horizon,
           (SELECT min(o.started_at) FROM public.ocpp_sessions o
             WHERE o.sim_run_id = h.run AND o.vehicle_id = v.vehicle_id AND o.started_at >= v.arrived_at
               AND o.started_at < COALESCE((SELECT min(d.dispatched_at) FROM public.ottoq_vehicle_dispatches d
                                             WHERE d.sim_run_id = h.run AND d.vehicle_id = v.vehicle_id
                                               AND d.dispatched_at > v.arrived_at), 'infinity')) AS first_plug
      FROM v, h),
  x AS (
    SELECT w.*,
           CASE WHEN w.first_plug IS NOT NULL THEN 'charged'
                WHEN COALESCE(w.ca->>'status', 'open') NOT IN ('done','skipped','cancelled') THEN 'waiting'
                ELSE 'closed_without_a_session' END AS outcome,
           EXTRACT(epoch FROM COALESCE(w.first_plug, w.horizon) - w.arrived_at) / 60.0 AS m
      FROM w)
  SELECT jsonb_build_object(
    'sim_run_id',               p_run,
    'horizon',                  (SELECT horizon FROM h),
    'visits_owing_a_charge',    count(*),
    'charged',                  count(*) FILTER (WHERE outcome = 'charged'),
    'waiting_at_horizon',       count(*) FILTER (WHERE outcome = 'waiting'),
    'closed_without_a_session', count(*) FILTER (WHERE outcome = 'closed_without_a_session'),
    'p50_wait_min',             round(percentile_cont(0.5)  WITHIN GROUP (ORDER BY m) FILTER (WHERE outcome = 'charged')::numeric, 1),
    'p95_wait_min',             round(percentile_cont(0.95) WITHIN GROUP (ORDER BY m) FILTER (WHERE outcome = 'charged')::numeric, 1),
    'max_wait_min',             round((max(m) FILTER (WHERE outcome = 'charged'))::numeric, 1),
    'waiting_p50_so_far_min',   round(percentile_cont(0.5)  WITHIN GROUP (ORDER BY m) FILTER (WHERE outcome = 'waiting')::numeric, 1),
    'waiting_max_so_far_min',   round((max(m) FILTER (WHERE outcome = 'waiting'))::numeric, 1),
    'p95_wait_floor_min',       round(percentile_cont(0.95) WITHIN GROUP (ORDER BY m) FILTER (WHERE outcome <> 'closed_without_a_session')::numeric, 1),
    'meaning', 'Minutes from a visit''s arrival to its first charging session, for visits that arrived owing a '
               'charge. The p50/p95/max are over visits that charged. A visit still owed at the horizon is waiting: '
               'its minutes so far are a floor on its wait, and p95_wait_floor_min, which counts them at that floor, '
               'is a floor on the true p95. A companion to KPI 5 (p95_time_to_service), whose definition is unchanged.')
    FROM x;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_recall_naive_threshold_v1(p_vehicle_id uuid, p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_horizon_min numeric DEFAULT 30, p_soc_pct numeric DEFAULT NULL::numeric)
 RETURNS TABLE(should_return boolean, return_trigger text, urgency text, rung smallint, is_deferrable boolean, lead_ticks smallint, projected_eta_min numeric, evidence jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_v RECORD; v_pkt RECORD; v_w RECORD;
  v_soc numeric; v_reserve numeric; v_floor numeric; v_eta_min numeric;
  v_hour int; v_depot uuid;
  v_burn_per_min numeric; v_burn_guard numeric; v_reserve_margin numeric;
  v_dtc_debt int; v_comms_stale int; v_wait_cap int; v_backstop_ticks int;
  v_wash_soil numeric; v_sensor_soil numeric; v_pm_km numeric; v_calib_h numeric;
  v_free_chargers int; v_inbound int; v_wait_ticks int; v_max_wait_min numeric;
  v_in_window boolean; v_slot int; v_slot_open boolean; v_holdout boolean;
  v_wave_start int; v_wave_end int; v_wave_bands int; v_hours_in int;
  v_pkt_age_min numeric; v_has_service_need boolean; v_overnight_need boolean;
  v_ev jsonb;
  v_rf RECORD;   -- 0018
BEGIN
  IF p_sim_run_id IS NULL THEN
    RAISE EXCEPTION 'ottoq_evaluate_return_need requires a run scope';
  END IF;

  SELECT d.dispatch_id, d.scheduled_return_at, d.dispatched_at, v.home_depot_id, v.config,
         v.current_soc, v.min_soc_threshold
    INTO v_v
    FROM ottoq_vehicle_dispatches d JOIN vehicles v ON v.id = d.vehicle_id
   WHERE d.vehicle_id = p_vehicle_id AND d.sim_run_id = p_sim_run_id AND d.status = 'active'
   ORDER BY d.dispatched_at DESC LIMIT 1;
  IF NOT FOUND THEN
    RETURN QUERY SELECT false, NULL::text, 'none', 10::smallint, NULL::boolean,
                        NULL::smallint, NULL::numeric,
                        jsonb_build_object('reason','no active dispatch in run');
    RETURN;
  END IF;
  v_depot := v_v.home_depot_id;

  SELECT tp.soc_pct, tp.sim_clock_at
    INTO v_pkt
    FROM ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id AND tp.sim_run_id = p_sim_run_id
     AND tp.sim_clock_at <= p_sim_clock_now AND tp.soc_pct IS NOT NULL
   ORDER BY tp.sim_clock_at DESC, tp.packet_seq DESC LIMIT 1;

  SELECT w.worst_open_dtc_rank, w.open_dtc_count, w.soil_index,
         w.drive_km_total, w.km_at_last_pm, w.drive_hours_total,
         w.hours_at_last_calibration, w.calibrated_at
    INTO v_w
    FROM ottoq_vehicle_wear w
   WHERE w.vehicle_id = p_vehicle_id AND w.sim_run_id = p_sim_run_id;

  v_soc     := COALESCE(p_soc_pct, v_pkt.soc_pct, v_v.current_soc);
  v_reserve := ottoq_effective_reserve_soc(p_vehicle_id, p_sim_clock_now);
  v_floor   := ottoq_effective_deploy_floor_at(p_vehicle_id, p_sim_clock_now);
  v_eta_min := ottoq_return_eta_minutes(p_vehicle_id, v_depot, p_sim_run_id);
  v_hour    := EXTRACT(HOUR FROM p_sim_clock_now AT TIME ZONE 'America/Chicago')::int;

  -- 0313: the vehicle's OWN measured burn, with the p99 dial as a FLOOR.
  -- GREATEST, never LEAST: the guard may only grow, so no vehicle ever gets
  -- a smaller safety margin than it had before 0313. NULL (unmeasurable)
  -- collapses to the dial via COALESCE.
  v_burn_per_min   := GREATEST(
    COALESCE(public.ottoq_measured_burn_pct_per_min(p_vehicle_id, p_sim_run_id, p_sim_clock_now), 0),
    ottoq_policy_get(p_sim_run_id,'p99_burn_pct_per_min',0.25));
  v_reserve_margin := ottoq_policy_get(p_sim_run_id,'reserve_margin_pct',15);
  v_dtc_debt       := ottoq_policy_get(p_sim_run_id,'dtc_debt_threshold',3)::int;
  v_comms_stale    := ottoq_policy_get(p_sim_run_id,'comms_stale_ticks',3)::int;
  v_wait_cap       := ottoq_policy_get(p_sim_run_id,'contention_wait_cap_min',
                        ottoq_policy_get(p_sim_run_id,'contention_wait_cap_ticks',4) * 30)::int;
  v_backstop_ticks := ottoq_policy_get(p_sim_run_id,'timer_backstop_min',
                        ottoq_policy_get(p_sim_run_id,'timer_backstop_ticks',48) * 30)::int;
  v_wash_soil      := ottoq_policy_get(p_sim_run_id,'wash_soil_threshold',0.50);
  v_sensor_soil    := ottoq_policy_get(p_sim_run_id,'sensor_soil_threshold',0.35);
  v_pm_km          := COALESCE((v_v.config->>'pm_interval_km')::numeric, ottoq_policy_get(p_sim_run_id,'pm_interval_km',8000));
  v_calib_h        := COALESCE((v_v.config->>'calib_interval_h')::numeric, ottoq_policy_get(p_sim_run_id,'calib_interval_h',250));

  v_burn_guard := v_burn_per_min * (v_eta_min + p_horizon_min);

  SELECT count(*) INTO v_free_chargers FROM stalls s
   WHERE s.depot_id = v_depot AND s.stall_kind = 'charging'
     AND s.status = 'available' AND s.current_vehicle_id IS NULL;
  SELECT count(*) INTO v_inbound FROM vehicles vv
   WHERE vv.home_depot_id = v_depot AND vv.category='autonomous'
     AND vv.current_state IN ('en_route_to_depot','arrived_at_gate');

  v_wait_ticks := CASE WHEN v_free_chargers >= v_inbound + 1 THEN 0
         ELSE CEIL((v_inbound + 1 - v_free_chargers)/GREATEST(v_free_chargers,1)::numeric) END;
  v_max_wait_min := COALESCE((SELECT s.max_queue_wait_minutes FROM ottoq_fleet_operator_slas s
     JOIN vehicles vv ON vv.id=p_vehicle_id AND vv.fleet_operator_id=s.fleet_operator_id
     WHERE s.status='active' ORDER BY s.version DESC LIMIT 1), 30);

  v_pkt_age_min := CASE WHEN v_pkt.sim_clock_at IS NULL THEN NULL
                        ELSE EXTRACT(EPOCH FROM (p_sim_clock_now - v_pkt.sim_clock_at))/60.0 END;

  v_has_service_need := COALESCE(v_w.soil_index,0) >= v_sensor_soil
     OR COALESCE(v_w.drive_km_total,0) - COALESCE(v_w.km_at_last_pm,0) >= v_pm_km
     OR (COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3));
  v_overnight_need := v_has_service_need OR v_soc < v_floor;

  -- 0018: the rider flag, read (never drawn) from the run-start draw. Read-only on
  -- the hot path. NULL-safe: a vehicle with no flag row simply has no flag.
  --
  -- ═════════ 0019: READ THE LIFECYCLE, NOT THE DRAW ═════════
  -- 0018 read public.vehicle_need_profile.rider_flag_pending, which is written ONCE
  -- at run start and never cleared. That made the rung re-triggerable: one raise
  -- recalled the same vehicle twice over 16 sim-hours before it was served.
  -- public.ottoq_rider_cleaning_flags.status is the lifecycle -- pending -> recalled
  -- (a visit has taken the atom) -> served -- so reading it makes the rung fire
  -- exactly once per raise. Ownership of the work does not lapse at that moment: it
  -- transfers to the must_do atom on the visit, which the ALWAYS HOLD clauses in
  -- ottoq_decide_tick (2) and ottoq.ottoq_plan_dispatch_tick already enforce.
  -- Shape kept identical so the rung below is unchanged.
  SELECT (f.status = 'pending')  AS rider_flag_pending,
         f.flag_kind             AS rider_flag_kind,
         f.raised_at_sim_clock   AS rider_flag_due_at
    INTO v_rf
    FROM public.ottoq_rider_cleaning_flags f
   WHERE f.vehicle_id = p_vehicle_id
     AND f.sim_run_id = p_sim_run_id;

  v_ev := jsonb_build_object(
    'soc', v_soc, 'reserve', v_reserve, 'deploy_floor', v_floor, 'target_absent_from_loop', true,
    'burn_guard', round(v_burn_guard,2), 'reserve_margin', v_reserve_margin,
    'eta_min', v_eta_min, 'free_chargers', v_free_chargers, 'inbound', v_inbound,
    'wait_ticks', v_wait_ticks, 'reserved_by_bias', 'supply overcounted (reserved_by not consulted)',
    'worst_dtc_rank', v_w.worst_open_dtc_rank, 'soil', v_w.soil_index, 'hour_local', v_hour);

  IF v_soc <= v_reserve + v_burn_guard THEN
    RETURN QUERY SELECT true,'critical_reserve','critical',0::smallint,false,0::smallint,v_eta_min,v_ev; RETURN;
  END IF;
  IF COALESCE(v_w.worst_open_dtc_rank,99) = 0 THEN
    RETURN QUERY SELECT true,'fault_safety_critical','critical',1::smallint,false,0::smallint,v_eta_min,v_ev; RETURN;
  END IF;
  IF COALESCE(v_w.worst_open_dtc_rank,99) = 1 OR COALESCE(v_w.open_dtc_count,0) >= v_dtc_debt THEN
    RETURN QUERY SELECT true,'fault_major','urgent',2::smallint,false,1::smallint,v_eta_min,v_ev; RETURN;
  END IF;
  IF v_soc <= v_reserve + v_reserve_margin THEN
    RETURN QUERY SELECT true,'low_soc_reserve','urgent',3::smallint,false,1::smallint,v_eta_min,v_ev; RETURN;
  END IF;

  -- ===== 0018: RIDER-FLAGGED CLEANING RECALL =====
  -- Below safety and reserve, above everything routine, and NOT behind the
  -- contention gate. is_deferrable = false, lead_ticks = 0: the vehicle turns for
  -- the depot on this tick.
  IF COALESCE(v_rf.rider_flag_pending, false)
     AND v_rf.rider_flag_due_at IS NOT NULL
     AND p_sim_clock_now >= v_rf.rider_flag_due_at THEN
    RETURN QUERY SELECT true,'rider_flag_cleaning','urgent',4::smallint,false,0::smallint,v_eta_min,
                        v_ev || jsonb_build_object(
                          'rider_flag_kind', COALESCE(v_rf.rider_flag_kind,'interior'),
                          'rider_flag_raised_at', v_rf.rider_flag_due_at,
                          'why', 'A ridehail rider reported a '
                                 || COALESCE(v_rf.rider_flag_kind,'interior')
                                 || ' cleanliness issue. Recalled to depot now rather '
                                 || 'than at its next natural return.'); RETURN;
  END IF;

  IF (v_pkt_age_min IS NULL
        AND EXTRACT(EPOCH FROM (p_sim_clock_now - v_v.dispatched_at))/60.0 >= v_comms_stale * p_horizon_min)
     OR (v_pkt_age_min IS NOT NULL AND v_pkt_age_min >= v_comms_stale * p_horizon_min) THEN
    RETURN QUERY SELECT true,'comms_stale','urgent',8::smallint,false,0::smallint,v_eta_min,
                        v_ev || jsonb_build_object('pkt_age_min', v_pkt_age_min); RETURN;
  END IF;
  IF v_v.scheduled_return_at IS NOT NULL
     AND p_sim_clock_now >= v_v.scheduled_return_at + (v_backstop_ticks || ' minutes')::interval THEN
    RETURN QUERY SELECT true,'timer_backstop','anomaly',9::smallint,false,0::smallint,v_eta_min,v_ev; RETURN;
  END IF;

  IF LEAST(v_wait_ticks * 30.0, v_wait_cap) <= v_max_wait_min THEN
    IF COALESCE(v_w.drive_km_total,0) - COALESCE(v_w.km_at_last_pm,0) >= v_pm_km
       OR COALESCE(v_w.drive_hours_total,0) - COALESCE(v_w.hours_at_last_calibration,0) >= v_calib_h THEN
      RETURN QUERY SELECT true,'service_interval_due','routine',4::smallint,true,2::smallint,v_eta_min,v_ev; RETURN;
    END IF;
    IF COALESCE(v_w.soil_index,0) >= v_sensor_soil THEN
      RETURN QUERY SELECT true,'sensor_soil','routine',5::smallint,true,1::smallint,v_eta_min,v_ev; RETURN;
    END IF;
    -- NIGHT WAVES. Window and band count are policy, not literals.
    v_wave_start := ottoq_policy_get(p_sim_run_id, 'night_wave_start_hour', 23)::int;
    v_wave_end   := ottoq_policy_get(p_sim_run_id, 'night_wave_end_hour',    6)::int;
    v_wave_bands := GREATEST(1, ottoq_policy_get(p_sim_run_id, 'night_wave_bands', 3)::int);
    v_in_window := CASE WHEN v_wave_start <= v_wave_end
                        THEN v_hour >= v_wave_start AND v_hour < v_wave_end
                        ELSE v_hour >= v_wave_start OR  v_hour < v_wave_end END;
    -- EMPTIEST FIRST. width_bucket puts the lowest SoC in band 1, and band N
    -- is not released until N-1 hours into the window, so the emptiest cars
    -- turn for the depot first and the fullest wait.
    v_slot      := LEAST(v_wave_bands, width_bucket(v_soc, 0, 100, v_wave_bands));
    -- ELAPSED HOURS ACROSS THE MIDNIGHT WRAP. The previous form ORed in a bare
    -- (v_hour < end), which threw every band open the moment the hour wrapped
    -- past midnight -- one staggered hour and then a flood, not a wave.
    v_hours_in  := CASE WHEN v_hour >= v_wave_start THEN v_hour - v_wave_start
                        ELSE v_hour + 24 - v_wave_start END;
    v_slot_open := v_in_window AND v_hours_in >= v_slot - 1;
    v_holdout := ottoq_is_overnight_holdout(p_vehicle_id, p_sim_run_id, p_sim_clock_now, ottoq_policy_get(p_sim_run_id, 'overnight_holdout_pct', 1)::int);
    IF v_in_window AND v_slot_open AND v_overnight_need AND (NOT v_holdout OR (v_hour >= 3 AND v_hour < 22)) THEN
      RETURN QUERY SELECT true,'overnight_prestage','scheduled',6::smallint,true,1::smallint,v_eta_min,
                          v_ev || jsonb_build_object('slot', v_slot); RETURN;
    END IF;
    IF (COALESCE(v_w.soil_index,0) >= v_wash_soil
        OR COALESCE((v_v.config->>'wash_group')::int,
                    (abs(hashtextextended(p_vehicle_id::text, 77)) % 3))
                = ((p_sim_clock_now::date - DATE '2020-01-01') % 3))
       AND (v_hour < 7 OR v_hour >= 21) THEN
      RETURN QUERY SELECT true,'wash_cadence','routine',7::smallint,true,2::smallint,v_eta_min,v_ev; RETURN;
    END IF;
  END IF;

  RETURN QUERY SELECT false, NULL::text, 'none', 10::smallint, NULL::boolean, NULL::smallint, NULL::numeric,
                      v_ev || jsonb_build_object('decision','no need; stay deployed');
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_run_boot_draw(p_sim_run_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_run   ottoq_sim_runs%ROWTYPE;
  v_seed  bigint;
  v_n     int := 0;
  v_world jsonb := '{}'::jsonb;
  v_key   text;
  v_manifest jsonb;
  v_t0    timestamptz := clock_timestamp();
  v_profiles jsonb := jsonb_build_object('ok', false, 'skipped', true);
  v_anchored int := 0;   -- 0005: how many odometer watermarks were anchored at boot
  -- 0018
  v_rf_rate      numeric;
  v_rf_int_share numeric;
  v_rf_window_h  numeric;
  v_rf_days      numeric;
  v_rf_p         numeric;
  v_rf_n         int := 0;
  v_rf_int       int := 0;
  v_rf_ext       int := 0;
  v_rf jsonb := jsonb_build_object('ok', false, 'skipped', true);
BEGIN
  SELECT * INTO v_run FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'run not found'); END IF;
  v_seed := COALESCE(v_run.random_seed, 42);

  -- ---- 1. PER-VEHICLE CONDITION DRAW (config = hot-loop truth; cards = provenance)
  WITH fleet AS (
    SELECT v.id
      FROM vehicles v
     WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous' AND v.is_active
  ), draws AS (
    SELECT id,
      round((88 + 12 * (1 - power(ottoq_sim_seeded_random(v_seed, 'veh_soh:'    || id::text), 2)))::numeric, 1) AS soh,
      round((0.88 + 0.30 * ottoq_sim_seeded_random(v_seed, 'veh_cons:'          || id::text))::numeric, 3)      AS cons,
      round((0.85 + 0.25 * ottoq_sim_seeded_random(v_seed, 'veh_curve:'         || id::text))::numeric, 3)      AS curve,
      round((0.5 + 1.5 * power(ottoq_sim_seeded_random(v_seed, 'veh_soil:'      || id::text), 2))::numeric, 3)  AS soil,
      round((6500 + 3000 * ottoq_sim_seeded_random(v_seed, 'veh_pm:'            || id::text))::numeric, 0)      AS pm_km,
      round((180 + 140 * ottoq_sim_seeded_random(v_seed, 'veh_calib:'           || id::text))::numeric, 0)      AS calib_h,
      round((0.80 + 0.45 * ottoq_sim_seeded_random(v_seed, 'veh_svcspd:'        || id::text))::numeric, 3)      AS svcspd,
      (2 + floor(3 * ottoq_sim_seeded_random(v_seed, 'veh_washcad:'             || id::text)))::int             AS washcad,
      ottoq_sim_seeded_random(v_seed, 'veh_washphase:' || id::text)                                             AS washphase,
      -- 0018 PATH 1: the every-third-night wash GROUP, drawn per run from the run
      -- seed. Previously config.wash_group was written once and never redrawn, and
      -- the fallback was a pure hash of vehicle_id -- so the "randomised each run"
      -- rotation was in fact frozen for all time. floor(3*r) is a clean uniform
      -- third; the gate that consumes it is untouched.
      floor(3 * ottoq_sim_seeded_random(v_seed, 'washgrp:' || id::text))::int         AS washgrp
    FROM fleet
  ), cfg AS (
    UPDATE vehicles v SET config = COALESCE(v.config, '{}'::jsonb) || jsonb_build_object(
        'battery_soh_pct',      d.soh,
        'consumption_scalar',   d.cons,
        'charge_curve_scalar',  d.curve,
        'soil_rate',            d.soil,
        'pm_interval_km',       d.pm_km,
        'calib_interval_h',     d.calib_h,
        'service_speed_scalar', d.svcspd,
        'wash_cadence_cycles',  d.washcad,
        'cycles_since_wash',    floor(d.washcad * d.washphase)::int,
        'wash_group',           d.washgrp,
        'condition_drawn_run',  p_sim_run_id::text)
      FROM draws d WHERE v.id = d.id
      RETURNING v.id, d.soh, d.cons, d.curve, d.soil, d.pm_km, d.calib_h, d.svcspd,
                d.washcad, d.washgrp
  ), cards AS (
    INSERT INTO ottoq_variability_cards
      (sim_run_id, var_key, scope_instance, lifespan, bucket_key, value, drawn_at_clock, drawn_at_tick)
    SELECT p_sim_run_id, x.k, c.id::text, 'run', 'run', x.val, v_run.sim_clock_start, 0
      FROM cfg c CROSS JOIN LATERAL (VALUES
        ('veh_battery_soh_pct',      c.soh),
        ('veh_consumption_scalar',   c.cons),
        ('veh_charge_curve_scalar',  c.curve),
        ('veh_soil_rate',            c.soil),
        ('veh_pm_interval_km',       c.pm_km),
        ('veh_calib_interval_h',     c.calib_h),
        ('veh_service_speed_scalar', c.svcspd),
        ('veh_wash_cadence_cycles',  c.washcad::numeric),
        ('veh_wash_group',           c.washgrp::numeric)) AS x(k, val)
    ON CONFLICT (sim_run_id, var_key, scope_instance, bucket_key) DO NOTHING
    RETURNING 1
  )
  SELECT count(*) INTO v_n FROM cfg;

  -- ---- 1b. RICH PER-VEHICLE NEED PROFILE (energy / cleanliness / sensor+software /
  --          mechanical / operational commitment / items). Runs AFTER the condition draw
  --          so it inherits soh / soil_rate / pm_interval_km / calib_interval_h.
  --          Wrapped: a profile failure must NEVER abort a run boot.
  BEGIN
    v_profiles := ottoq_seed_vehicle_need_profiles(p_sim_run_id);
  EXCEPTION WHEN OTHERS THEN
    v_profiles := jsonb_build_object('ok', false, 'error', SQLERRM);
    RAISE WARNING 'boot_draw: need-profile seeding failed: %', SQLERRM;
  END;

  -- ---- 1c. 0005: ANCHOR THE ODOMETER WATERMARK AT BOOT.
  BEGIN
    UPDATE public.vehicle_need_profile p
       SET wear_km_applied     = COALESCE(w.drive_km_total, 0),
           wear_km_applied_run = p_sim_run_id
      FROM public.ottoq_vehicle_wear w
     WHERE w.vehicle_id = p.vehicle_id
       AND w.sim_run_id = p_sim_run_id;
    GET DIAGNOSTICS v_anchored = ROW_COUNT;
    -- 0109: a watermark the anchor could not reach is the PREVIOUS run's -- clear it
    -- so the start state is a function of the seed alone, not of run history.
    /* 0180: ONLY THIS DEPOT. Unscoped, this swept vehicle_need_profile
       across every depot, so any two concurrent runs collided on these
       rows and serialised behind one another - the actual reason the
       two-lane cadence never worked, and why a cert pair also stalled
       ottoq_start_demo_run. Other depots the rows belong to are not this
       run's history. Fifth of the 0145/0053/0054/0177 class and the
       first that is a WRITE. */
    UPDATE public.vehicle_need_profile p
       SET wear_km_applied = NULL, wear_km_applied_run = NULL
      FROM public.vehicles v
     WHERE v.id = p.vehicle_id
       AND v.home_depot_id = v_run.depot_id
       AND p.wear_km_applied_run IS DISTINCT FROM p_sim_run_id
       AND (p.wear_km_applied IS NOT NULL OR p.wear_km_applied_run IS NOT NULL);
  EXCEPTION WHEN OTHERS THEN
    v_anchored := -1;
    RAISE WARNING 'boot_draw: odometer watermark anchoring failed SAFELY: % %', SQLSTATE, SQLERRM;
  END;

  -- ---- 1d. 0018 PATH 2: RIDER-FLAGGED CLEANING RECALL.
  --      Runs AFTER the profile seeder so it writes onto rows that exist. Own
  --      handler: a flag failure must never abort a run boot, exactly like 1b/1c.
  --
  --      RATE. rider_flag_daily_pct is a percentage of the fleet PER SIM-DAY, so a
  --      2-day run must flag roughly twice as many vehicles as a 1-day run. The
  --      per-vehicle probability is therefore rate/100 * run_days, clamped to 1.
  --
  --      TIME. The flag is raised at a seeded moment inside the first
  --      rider_flag_window_h hours of the run -- the daytime deployment window.
  --      The salt carries no clock, so the moment is a property of (seed, vehicle),
  --      not of when the vehicle happened to be looked at.
  BEGIN
    v_rf_rate      := ottoq_policy_get(p_sim_run_id, 'rider_flag_daily_pct',      3.0);
    v_rf_int_share := ottoq_policy_get(p_sim_run_id, 'rider_flag_interior_share', 0.70);
    v_rf_window_h  := ottoq_policy_get(p_sim_run_id, 'rider_flag_window_h',       14);
    v_rf_days := GREATEST(0.25, LEAST(7.0,
      EXTRACT(epoch FROM (COALESCE(v_run.sim_clock_end, v_run.sim_clock_start + interval '1 day')
                          - v_run.sim_clock_start)) / 86400.0));
    v_rf_p := LEAST(1.0, GREATEST(0.0, (v_rf_rate / 100.0) * v_rf_days));

    WITH fleet AS (
      SELECT v.id, v.home_depot_id
        FROM vehicles v
       WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous' AND v.is_active
    ), drawn AS (
      SELECT f.id, f.home_depot_id,
             (ottoq_sim_seeded_random(v_seed, 'rflag:' || f.id::text) < v_rf_p) AS flagged,
             CASE WHEN ottoq_sim_seeded_random(v_seed, 'rflagkind:' || f.id::text) < v_rf_int_share
                  THEN 'interior' ELSE 'exterior' END AS kind,
             v_run.sim_clock_start
               + make_interval(mins => floor(v_rf_window_h * 60
                   * ottoq_sim_seeded_random(v_seed, 'rflagwhen:' || f.id::text))::int) AS due_at
        FROM fleet f
    ), upd AS (
      UPDATE public.vehicle_need_profile p
         SET rider_flag_pending = d.flagged,
             rider_flag_kind    = CASE WHEN d.flagged THEN d.kind END,
             rider_flag_due_at  = CASE WHEN d.flagged THEN d.due_at END
        FROM drawn d
       WHERE p.vehicle_id = d.id
      RETURNING p.vehicle_id
    ), ins AS (
      INSERT INTO public.ottoq_rider_cleaning_flags
        (sim_run_id, vehicle_id, depot_id, flag_kind, status, why, return_trigger,
         service_atom, stall_type_required, raised_at_sim_clock, drawn_seed)
      SELECT p_sim_run_id, d.id, d.home_depot_id, d.kind, 'pending',
             CASE WHEN d.kind = 'interior'
                  THEN 'Ridehail rider reported an interior cleanliness issue mid-trip '
                       || '(spill / trash / odour). Vehicle recalled to depot for an '
                       || 'interior detail before it carries another passenger.'
                  ELSE 'Ridehail rider reported an exterior cleanliness issue mid-trip. '
                       || 'Vehicle recalled to depot for a wash before it carries '
                       || 'another passenger.' END,
             'rider_flag_cleaning',
             CASE WHEN d.kind = 'interior' THEN 'interior_deep_clean' ELSE 'exterior_wash' END,
             -- Resolved NOW, through the same total mapping the booker uses, so a
             -- draw that demands an unbookable stall type is impossible rather than
             -- discovered at booking time. Both atoms resolve to 'wash_bay':
             -- interior_deep_clean's lane is 'detail', and there are ZERO detail_bay
             -- stalls in this depot, so ottoq_svc_to_stall_type folds detail onto the
             -- wash lane. An interior flag and an exterior flag compete for the SAME
             -- three bays. That is a real constraint, not an accident.
             ottoq.ottoq_svc_to_stall_type(
               CASE WHEN d.kind = 'interior' THEN 'interior_deep_clean' ELSE 'exterior_wash' END,
               d.home_depot_id),
             d.due_at, v_seed
        FROM drawn d
       WHERE d.flagged
      ON CONFLICT (sim_run_id, vehicle_id) DO NOTHING
      RETURNING flag_kind
    )
    SELECT count(*)::int,
           count(*) FILTER (WHERE flag_kind = 'interior')::int,
           count(*) FILTER (WHERE flag_kind = 'exterior')::int
      INTO v_rf_n, v_rf_int, v_rf_ext
      FROM ins;

    v_rf := jsonb_build_object(
      'ok', true, 'flagged', v_rf_n, 'interior', v_rf_int, 'exterior', v_rf_ext,
      'daily_pct', v_rf_rate, 'interior_share', v_rf_int_share,
      'run_days', round(v_rf_days, 3), 'per_vehicle_p', round(v_rf_p, 5),
      'window_h', v_rf_window_h);
  EXCEPTION WHEN OTHERS THEN
    v_rf := jsonb_build_object('ok', false, 'error', SQLERRM);
    RAISE WARNING 'boot_draw: rider cleaning flag draw failed SAFELY: % %', SQLSTATE, SQLERRM;
  END;

  -- ---- 1e. 0115: THE SOC STATE BELONGS TO THE RUN (pair-17 fork, db/checks/0046).
  --      0539 (G266): this set target_soc = NULL on a NOT NULL column. It raised 23502, caught below as a WARNING,
  --      so the whole reset failed on every boot from 0115 to 0539 and a run started with the last run's targets.
  --      It rests each car at its own target now (public.ottoq_effective_target_soc_at), and the reset succeeds.
  --      target_soc / current_soc_source / current_soc_updated_at are in-run state that
  --      survived teardown outside both this draw and the world fingerprint. Reset to
  --      pure functions of the run. Production sessions never call this draw (0111).
  BEGIN
    UPDATE vehicles v
       SET target_soc = public.ottoq_effective_target_soc_at(v.id, v_run.sim_clock_start),
           current_soc_source = 'estimated',
           current_soc_updated_at = v_run.sim_clock_start
     WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous' AND v.is_active
       AND (v.target_soc IS DISTINCT FROM public.ottoq_effective_target_soc_at(v.id, v_run.sim_clock_start)
            OR v.current_soc_source IS DISTINCT FROM 'estimated'
            OR v.current_soc_updated_at IS DISTINCT FROM v_run.sim_clock_start);
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'boot_draw: soc-state reset failed SAFELY: % %', SQLSTATE, SQLERRM;
  END;

  -- ---- 1f. 0118: THE CLOCK OF RECORD IS THE RUN'S (pair-23 fork, db/checks/0046).
  --      Teardown wall-stamps only stood-down vehicles; mid-run offline vehicles keep
  --      sim-domain values -- so the OFFLINE fleet's relative order under
  --      ORDER BY last_state_change is a function of HOW MANY teardowns shaped the
  --      lineage. One uniform run-pure stamp gives every boot one tier (v.id breaks
  --      ties) and watchdogs a run-anchored staleness origin.
  BEGIN
    UPDATE vehicles v
       SET last_state_change = v_run.sim_clock_start
     WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous' AND v.is_active
       AND v.last_state_change IS DISTINCT FROM v_run.sim_clock_start;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'boot_draw: state-clock stamp failed SAFELY: % %', SQLSTATE, SQLERRM;
  END;

  -- ---- 2. WORLD DAY-0 DRAW (every run/day/block world card dealt before tick 1)
  FOR v_key IN
    SELECT var_key FROM ottoq_variability_catalog
     WHERE lifespan IN ('run','day','block') AND COALESCE(scope,'') <> 'vehicle'
  LOOP
    BEGIN
      v_world := v_world || jsonb_build_object(v_key,
        ottoq_twin_deal(p_sim_run_id, v_key, 'global', v_run.sim_clock_start,
                        (v_run.sim_clock_start::date - DATE '2020-01-01'), 0,
                        -- 0510 (G242): the day's temperature card is dealt from the month of the run's start, the
                        -- question the weather tick asks; a card dealt here is the one the weather tick then holds.
                        CASE WHEN v_key = 'ambient_temp_c'
                             THEN 'month:' || to_char(v_run.sim_clock_start AT TIME ZONE 'America/Chicago', 'MM')
                             ELSE 'global' END));
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  -- ---- 3. THE BOOT MANIFEST (loading-screen + Black Box content)
  SELECT jsonb_build_object(
    'ok', true, 'drawn_at', now(), 'seed', v_seed, 'vehicles_drawn', v_n,
    'draw_ms', round(EXTRACT(epoch FROM (clock_timestamp() - v_t0)) * 1000),
    'need_profiles', v_profiles,
    'odometer_watermarks_anchored', v_anchored,
    'rider_cleaning_flags', v_rf,
    -- 0018: was the seed CHOSEN by the caller or drawn fresh? The founder's rule is
    -- "randomized each time", and the only thing that can break it is a caller that
    -- pins p_seed. Recording it here makes the pin visible instead of invisible.
    'seed_was_explicit', (v_run.notes IS NOT NULL AND v_seed IS NOT NULL
                          AND v_seed < 100000000),
    'wash_rotation', jsonb_build_object(
      'source', 'per-run seeded draw (salt washgrp:) -- 0018',
      'groups', (SELECT jsonb_object_agg(g::text, n) FROM (
                   SELECT (v.config->>'wash_group')::int AS g, count(*) AS n
                     FROM vehicles v
                    WHERE v.home_depot_id = v_run.depot_id
                      AND v.category = 'autonomous' AND v.is_active
                      AND v.config ? 'wash_group'
                    GROUP BY 1) s)),
    'world_day0', v_world,
    'fleet_condition', (
      SELECT jsonb_object_agg(k, jsonb_build_object('min', mn, 'avg', av, 'max', mx))
      FROM (
        SELECT var_key AS k, round(min(value),2) AS mn, round(avg(value),2) AS av, round(max(value),2) AS mx
          FROM ottoq_variability_cards
         WHERE sim_run_id = p_sim_run_id AND var_key LIKE 'veh\_%' ESCAPE '\'
         GROUP BY var_key) s))
  INTO v_manifest;

  UPDATE ottoq_sim_runs
     SET payload = COALESCE(payload, '{}'::jsonb) || jsonb_build_object('boot_draw', v_manifest)
   WHERE sim_run_id = p_sim_run_id;

  RETURN v_manifest;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_sim_advance_tick_world(p_sim_run_id uuid)
 RETURNS TABLE(out_sim_clock_after timestamp with time zone, out_tick_minutes numeric, out_telemetry_emitted integer, out_charge_advanced integer, out_completed boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_wear_ids uuid[];
  v_wear_written int;
  v_run ottoq_sim_runs%ROWTYPE;
  v_tick_minutes numeric; v_new_sim_clock timestamptz; v_completed boolean := FALSE;
  v_telemetry_count int; v_tick_t0 timestamptz; v_charge_adv int; v_feed_sim boolean := true;
BEGIN
  v_tick_t0 := clock_timestamp();   -- T0 instrument: whole-tick wall clock
  SELECT * INTO v_run FROM ottoq_sim_runs WHERE sim_run_id=p_sim_run_id FOR UPDATE;
  IF NOT FOUND OR v_run.status NOT IN ('running') THEN out_completed:=TRUE; RETURN NEXT; RETURN; END IF;

  SELECT COALESCE(d.feed_mode, 'sim') = 'sim' INTO v_feed_sim FROM depots d WHERE d.id = v_run.depot_id;
  v_feed_sim := COALESCE(v_feed_sim, true);
  -- PLAYBACK CLOCK. 'live' = TRUE 1:1 (sim advances by REAL elapsed x speed_x, so
  -- one real second is one sim second at 1x). 'fixed' (default) keeps the historical
  -- tick_interval_seconds * time_scale behaviour so certs/benchmarks stay deterministic.
  -- The 0.05..10 clamp keeps a stalled metronome or a long GC pause from teleporting
  -- the world; it never applies in fixed mode.
  /* 0258: THE COMMENT ABOVE STATES THE INVARIANT AND NOTHING HELD IT. In 'live' mode
     v_tick_minutes is REAL ELAPSED TIME, so the sim clock itself -- not merely a stamp --
     would differ between two arms of one pair, and every duration, deadline, booking and
     charge interval downstream with it. A cert run got 'fixed' only because
     twin.ottoq_sim_start_run never writes the key: held shut by a NULL. The key is read
     EVERY tick, so it can also be set on a run already in flight, which is why the guard
     is here at the point of use rather than in the pair's pre-flight (and why a
     pre-flight read of the SCENARIO would have asserted nothing -- ottoq_scenarios has
     no such column). It REFUSES rather than coercing: a certification whose clock is not
     the clock its payload claims must not produce a verdict. Scope is exactly the two run
     classes the comment names; production and demo keep 'live' untouched.
     db/checks/0182 section 5. Measured: 0 of 980 cert/benchmark runs have ever carried it. */
  IF COALESCE(v_run.payload->>'playback_mode','fixed') = 'live'
     AND COALESCE(v_run.run_by,'') IN ('cert_harness','benchmark') THEN
    RAISE EXCEPTION 'ottoq_sim_advance_tick_world: run % is run_by=% with '
                    'playback_mode=live. A cert or benchmark run may not advance on the '
                    'wall clock -- the tick SIZE would be real elapsed time and the two '
                    'arms of a pair could never agree. Refused rather than coerced to '
                    'fixed, so the run cannot disagree with its own payload. 0258.',
                    p_sim_run_id, v_run.run_by USING ERRCODE = 'P0001';
  END IF;
  IF COALESCE(v_run.payload->>'playback_mode','fixed') = 'live' THEN
    -- TRUE 1:1. clock_timestamp() (NOT now(), which is transaction time and does
    -- not advance inside a transaction). Floor 0 -- a zero advance is correct when
    -- no real time has elapsed. The 10-minute ceiling stays as the anti-teleport guard.
    v_tick_minutes := LEAST(10.0, GREATEST(0.0,
      (EXTRACT(EPOCH FROM (clock_timestamp() - COALESCE(v_run.last_tick_at, clock_timestamp())))
       * COALESCE((v_run.payload->>'speed_x')::numeric, 1.0)) / 60.0));
  ELSE
    v_tick_minutes := (v_run.tick_interval_seconds::numeric * v_run.time_scale) / 60.0;
  END IF;
  v_new_sim_clock := v_run.sim_clock_current + (v_tick_minutes || ' minutes')::interval;
  IF v_new_sim_clock >= v_run.sim_clock_end THEN v_new_sim_clock := v_run.sim_clock_end; v_completed := TRUE; END IF;
  PERFORM set_config('ottoq.sim_clock', p_sim_run_id::text || '|' || v_new_sim_clock::text, true);  /* 0204: publish the tick's clock for ottoq.ottoq_run_now() */


  -- 0605: WHAT AN OWNER'S AGENT SET FOR ITS OWN CARS, applied at the tick (charge targets, service orders, holds),
  -- before the visit atoms advance and the charges advance. Inert on a run no owner touched: one index probe.
  PERFORM ottoq.ottoq_owner_orders_tick(p_sim_run_id, v_new_sim_clock);
  -- 0814: an item the stall's cleaning arm finds in a cabin (the stop, and the twin's attendant), before the visit atoms
  -- advance. Inert at cabin_found_item_rate 0: one dial read. A failure here never stops the tick.
  BEGIN PERFORM twin.ottoq_sim_cabin_found_items_tick(p_sim_run_id, v_new_sim_clock);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'advance_tick_world cabin_found_items: %', SQLERRM; END;
  PERFORM ottoq_sim_advance_visit_atoms(p_sim_run_id, v_new_sim_clock);
  PERFORM ottoq_opportunistic_scan(p_sim_run_id, v_new_sim_clock);
  PERFORM ottoq_sim_advance_flow_contract(p_sim_run_id, v_new_sim_clock);
  IF v_feed_sim THEN
    PERFORM ottoq_sim_prearrival_contracts(p_sim_run_id, v_new_sim_clock);
    -- 0654: with twin_operator_door on, the twin's operators carry out OTTO-Q's directives in their own step before
    -- this tick (twin.ottoq_twin_operator_step) and answer through the v2 door, so the walk does not run here.
    IF ottoq_policy_get(p_sim_run_id, 'twin_operator_door', 0) < 1 THEN
      PERFORM ottoq_sim_confirm_commands(p_sim_run_id, v_new_sim_clock);
    END IF;
  END IF;
  -- 0445 (G178): the battery is dispatched below, after reconciliation starts this tick's sessions

  IF v_feed_sim THEN
    -- THE ARM MOVES — AND IT MOVES FIRST. This ran after the charge block until
    -- the live run of 2026-08-12 showed why that cannot work: a mate opened in the
    -- previous tick is only walkable in this one, and the charge block below can
    -- stop the session and open a demate over the top of it before the advancer
    -- ever sees it. The mate was clobbered every time, 'align' was never reached,
    -- and no registration was ever recorded. Walking the arm first settles any
    -- pending mate — writing its registration — before anything can end the charge
    -- underneath it. Physics, so it belongs in the world half; wrapped because the
    -- tick must survive anything the robot does.
    BEGIN PERFORM twin.ottoq_arm_advance_cycles(p_sim_run_id, v_new_sim_clock);
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'arm advance: %', SQLERRM; END;
    UPDATE ottoq_ocpp_chargers SET last_heartbeat_at = v_new_sim_clock
     WHERE depot_id = v_run.depot_id AND station_state <> 'Faulted';
    PERFORM ottoq_sim_reconcile_charge_sessions(p_sim_run_id, v_new_sim_clock);
  END IF;
  /* 0445 (G178): THE BATTERY ANSWERS THE LOAD IT WILL SEE. The orchestrator sums the ACTIVE sessions' rates,
     so it must run after reconciliation has started this tick's sessions and before energy is delivered;
     above the charge block it answered one tick late (a whole billing interval at 30 sim-min per tick). */
  IF (v_run.policy IS NULL OR v_run.policy = 'otto_q') AND ottoq_policy_get(p_sim_run_id,'energy_orchestration_enabled',1) > 0 THEN
    PERFORM ottoq_energy_orchestrate(p_sim_run_id, v_run.depot_id, v_new_sim_clock, v_run.tick_count + 1);
  END IF;
  IF v_feed_sim THEN
    PERFORM ottoq_sim_energy_controller(p_sim_run_id, v_run.depot_id, v_new_sim_clock);
  END IF;
  IF v_feed_sim THEN
    SELECT COUNT(*) INTO v_charge_adv FROM ottoq_sim_advance_charge_sessions(p_sim_run_id, v_new_sim_clock);
    PERFORM ottoq_sim_advance_all_energy(v_run.depot_id, p_sim_run_id, v_new_sim_clock, v_tick_minutes);
  ELSE
    v_charge_adv := 0;
  END IF;
  IF v_feed_sim THEN
  -- AP-2 R1: snapshot the in-flight dispatch set BEFORE telemetry mutates it
  SELECT array_agg(d.dispatch_id) INTO v_wear_ids
    FROM ottoq_vehicle_dispatches d
   WHERE d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning');
  SELECT COUNT(*) INTO v_telemetry_count FROM ottoq_sim_advance_deployed_telemetry(p_sim_run_id, v_new_sim_clock, v_tick_minutes);
  v_wear_written := -1;
  BEGIN
    v_wear_written := ottoq_sim_advance_wear_counters(
      p_sim_run_id, v_new_sim_clock, v_tick_minutes, v_run.tick_count + 1, COALESCE(v_wear_ids, ARRAY[]::uuid[]));
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'wear_counters: %', SQLERRM; END;
  BEGIN
    INSERT INTO ottoq_wear_tick_status (sim_run_id, tick_seq, sim_clock, attempted, written, note)
    VALUES (p_sim_run_id, v_run.tick_count + 1, v_new_sim_clock,
            COALESCE(array_length(v_wear_ids,1),0), GREATEST(v_wear_written,0),
            CASE WHEN v_wear_written < 0 THEN 'advancer raised' ELSE NULL END)
    ON CONFLICT (sim_run_id, tick_seq) DO NOTHING;
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ELSE
    v_telemetry_count := 0;
  END IF;
  BEGIN PERFORM ottoq_comms_advance(p_sim_run_id, v_new_sim_clock); EXCEPTION WHEN OTHERS THEN RAISE WARNING 'comms_advance: %', SQLERRM; END;
  PERFORM ottoq_sim_advance_service_flow(p_sim_run_id, v_new_sim_clock, v_tick_minutes, v_run.depot_id);
  IF v_feed_sim THEN PERFORM ottoq_sim_overnight_service_drain(v_run.depot_id, v_new_sim_clock, p_sim_run_id); END IF;

  UPDATE ottoq_sim_runs SET sim_clock_current=v_new_sim_clock, last_tick_at=v_tick_t0,
         -- LIVE-CLOCK COUPLING FIX 2026-08-01: publish the ACTUAL elapsed sim-minutes
         -- so every per-tick RATE cap downstream scales with the real tick size.
         -- Fixed mode writes exactly 30 = the historical fallback (no behaviour change).
         payload = COALESCE(payload,'{}'::jsonb) || jsonb_build_object('tick_minutes_actual', v_tick_minutes),  -- anchor at tick START so the tick's own compute is inside the next elapsed
         next_tick_due_at=clock_timestamp()+(v_run.tick_interval_seconds||' seconds')::interval,
         tick_count=tick_count+1, status=CASE WHEN v_completed THEN 'completed' ELSE status END,
         ended_at=CASE WHEN v_completed THEN NOW() ELSE ended_at END
   WHERE sim_run_id=p_sim_run_id;

  IF v_feed_sim THEN
    PERFORM ottoq_sim_emit_depot_heartbeats(v_run.depot_id, v_new_sim_clock);
    UPDATE ottoq_ocpp_chargers SET last_heartbeat_at = v_new_sim_clock WHERE depot_id = v_run.depot_id AND station_state <> 'Faulted';
    PERFORM ottoq_sim_recover_chargers(v_run.depot_id, v_new_sim_clock, 50);
  END IF;
  -- 0859: the charging halls' stall doors (dial hall_door_faults): a stuck door's repair, the twin's draw, and what a
  -- stuck door holds. Before the tether release, so a door freed this tick lets its car leave this tick. v_run is the
  -- row read at the tick's start, so its clock is the tick's old clock.
  BEGIN PERFORM public.ottoq_hall_doors_tick(p_sim_run_id, v_run.sim_clock_current, v_new_sim_clock);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'hall doors: %', SQLERRM; END;
  -- ═══════════ 0011-TETHER: THE ROBOT HAS FINISHED DEMATING ═══════════
  -- Single releaser for the robotic tether: clears the deadline AND frees the stall the
  -- arm was holding. Deliberately placed BEFORE the charger reconcile so a plug freed
  -- here is healed to Available in the SAME tick instead of lagging one behind. Called
  -- from the world tick, not the decide tick, because it is physics, not a decision --
  -- and because the world tick runs every metronome beat while decide runs on alternate
  -- beats. Self-contained: the sweep never raises, and this wrapper is belt-and-braces.
  BEGIN PERFORM public.ottoq_release_expired_tethers(v_new_sim_clock);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'tether release: %', SQLERRM; END;
  BEGIN PERFORM ottoq_reconcile_charger_states(v_run.depot_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'charger reconcile: %', SQLERRM; END;
  BEGIN PERFORM ottoq_oem_webhook_collect_responses();
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'webhook reconcile: %', SQLERRM; END;
  BEGIN PERFORM ottoq_admit_stranded_vehicles(v_run.depot_id, p_sim_run_id, v_new_sim_clock, 80, 12);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'admit stranded: %', SQLERRM; END;

  UPDATE vehicles SET current_state='charge_complete_holding'::vehicle_state, last_state_change=v_new_sim_clock
   WHERE home_depot_id=v_run.depot_id AND category='autonomous'
     AND current_state='arrived_at_gate' AND current_soc>=85;

  IF v_feed_sim THEN
    PERFORM ottoq_sim_generate_arrival_manifests(v_run.depot_id, p_sim_run_id);
  END IF;
  PERFORM ottoq_sim_wash_triage(v_run.depot_id, v_new_sim_clock);
  IF v_feed_sim THEN
    PERFORM ottoq_sim_vehicle_exception_handler(v_run.depot_id, v_new_sim_clock, p_sim_run_id);
    PERFORM ottoq_sim_bay_fault_handler(v_run.depot_id, v_new_sim_clock, p_sim_run_id);
  END IF;

  -- T0 instrument: authoritative wall-clock + compute cost, one row per tick.
  -- clock_timestamp() (not now()) so batch-stepped ticks are individually timed.
  BEGIN
    INSERT INTO ottoq_tick_clock_log (
      sim_run_id, tick_seq, real_started_at, real_ended_at,
      sim_clock_before, sim_clock_after, tick_compute_ms, sim_advance_s,
      playback_mode, speed_x)
    VALUES (
      p_sim_run_id, COALESCE(v_run.tick_count,0) + 1, v_tick_t0, clock_timestamp(),
      v_run.sim_clock_current, v_new_sim_clock,
      round(EXTRACT(EPOCH FROM (clock_timestamp() - v_tick_t0))::numeric * 1000, 1),
      round(EXTRACT(EPOCH FROM (v_new_sim_clock - v_run.sim_clock_current))::numeric, 1),
      COALESCE(v_run.payload->>'playback_mode','fixed'),
      COALESCE((v_run.payload->>'speed_x')::numeric, 1.0))
    ON CONFLICT (sim_run_id, tick_seq) DO UPDATE
      SET real_ended_at   = EXCLUDED.real_ended_at,
          tick_compute_ms = EXCLUDED.tick_compute_ms;
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'tick clock log: %', SQLERRM;
  END;

  out_sim_clock_after:=v_new_sim_clock; out_tick_minutes:=v_tick_minutes;
  out_telemetry_emitted:=v_telemetry_count; out_charge_advanced:=v_charge_adv; out_completed:=v_completed;
  RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_vehicle_fault_open(p_config jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE PARALLEL SAFE
AS $function$
  -- 0555 (G290): a car carries a vehicle fault that has not been repaired while config.exception is an object. The fault
  -- handler writes it when the fault is raised; the service bay's repair (fault_repair credited) removes it, and a run's
  -- seed strips it at the start of a run. Nothing else removes it.
  SELECT COALESCE(jsonb_typeof(p_config->'exception') = 'object', false)
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_visit_outcomes(p_run uuid)
 RETURNS TABLE(visit_id uuid, vehicle_id uuid, archetype text, tier_group text, arrived_at timestamp with time zone, due_at timestamp with time zone, departed_at timestamp with time zone, door_min numeric, on_time boolean, late_min numeric, soc_out numeric, target_soc numeric, needed_open_at_departure integer, cleared_by_triage integer, done_without_time integer, in_depot_at_horizon boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
  WITH v AS (
    SELECT vn.visit_id, vn.vehicle_id, vn.archetype, vn.arrived_at, vn.dispatch_due_at, vn.target_soc, vn.atoms,
           lead(vn.arrived_at) OVER (PARTITION BY vn.vehicle_id ORDER BY vn.arrived_at, vn.visit_id) AS next_arrival
      FROM public.ottoq_visit_needs vn
     WHERE vn.sim_run_id = p_run
  ), d AS (
    SELECT v.visit_id, x.dispatched_at, x.soc_at_dispatch_pct
      FROM v
      LEFT JOIN LATERAL (
        SELECT dd.dispatched_at, dd.soc_at_dispatch_pct
          FROM public.ottoq_vehicle_dispatches dd
         WHERE dd.sim_run_id = p_run
           AND dd.vehicle_id = v.vehicle_id
           AND dd.dispatched_at >= v.arrived_at
           AND (v.next_arrival IS NULL OR dd.dispatched_at <= v.next_arrival)
         ORDER BY dd.dispatched_at, dd.dispatch_id
         LIMIT 1) x ON true
  ), a AS (
    SELECT v.visit_id,
           count(*) FILTER (
             WHERE COALESCE((e->>'must_do')::boolean, false)
               AND NOT (e->>'status' = 'cancelled' AND COALESCE((e->>'cleared_by_triage')::boolean, false))
               -- 0796 (G514): a cancelled copy of a service the visit then did, before the car left, is not open
               -- (the post's cleaning arm, interrupted when the car leaves it, begins the routine again: 0764, 0767)
               AND NOT (e->>'status' = 'cancelled'
                        AND EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(v.atoms, '[]'::jsonb)) e2
                                     WHERE e2->>'svc' = e->>'svc' AND e2->>'status' = 'done'
                                       AND COALESCE((e2->>'closed_at')::timestamptz, (e2->>'done_at')::timestamptz,
                                                    (e2->>'ends_at')::timestamptz, 'infinity'::timestamptz)
                                           <= d.dispatched_at))
               -- 0800 (G521): the post's arm's routine clean is a promise to every charging car (0764), not a need the
               -- triage found; cut short, or waived for an owner's immediate turnaround (0765), it is not work left open
               AND NOT (e->>'status' = 'cancelled' AND COALESCE((e->>'arm_routine')::boolean, false))
               AND NOT (e->>'status' = 'done'
                        AND COALESCE((e->>'closed_at')::timestamptz, (e->>'done_at')::timestamptz,
                                     (e->>'ends_at')::timestamptz, '-infinity'::timestamptz) <= d.dispatched_at)
           ) AS open_n,
           count(*) FILTER (WHERE e->>'status' = 'cancelled'
                              AND COALESCE((e->>'cleared_by_triage')::boolean, false)) AS triage_n,
           count(*) FILTER (WHERE e->>'status' = 'done' AND e->>'closed_at' IS NULL
                              AND e->>'done_at' IS NULL AND e->>'ends_at' IS NULL) AS untimed_n
      FROM v
      JOIN d USING (visit_id)
      CROSS JOIN LATERAL jsonb_array_elements(COALESCE(v.atoms, '[]'::jsonb)) e
     GROUP BY v.visit_id
  )
  SELECT v.visit_id,
         v.vehicle_id,
         v.archetype,
         CASE WHEN v.archetype IN ('D_charge_and_go', 'A_charge_clean_go', 'M_pass_through_or_P_triage',
                                   'R_rider_flag_cleaning') THEN 'pass_through'
              WHEN v.archetype IN ('C_overnight', 'B_full_service', 'std_mixed') THEN 'full_service'
              WHEN v.archetype = 'E_tech_hold_fault' THEN 'fault'
              ELSE 'unclassified' END,
         v.arrived_at,
         v.dispatch_due_at,
         d.dispatched_at,
         round((extract(epoch FROM (d.dispatched_at - v.arrived_at)) / 60.0)::numeric, 1),
         CASE WHEN v.dispatch_due_at IS NULL OR d.dispatched_at IS NULL THEN NULL
              ELSE d.dispatched_at <= v.dispatch_due_at END,
         CASE WHEN v.dispatch_due_at IS NOT NULL AND d.dispatched_at > v.dispatch_due_at
              THEN round((extract(epoch FROM (d.dispatched_at - v.dispatch_due_at)) / 60.0)::numeric, 1) END,
         d.soc_at_dispatch_pct,
         v.target_soc,
         CASE WHEN d.dispatched_at IS NULL THEN NULL ELSE COALESCE(a.open_n, 0)::int END,
         COALESCE(a.triage_n, 0)::int,
         COALESCE(a.untimed_n, 0)::int,
         (d.dispatched_at IS NULL)
    FROM v
    JOIN d USING (visit_id)
    LEFT JOIN a USING (visit_id)
   ORDER BY v.arrived_at, v.visit_id;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_wear_mark_serviced(p_vehicle_id uuid, p_sim_run_id uuid, p_service text, p_clock timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_wear_found boolean;
  v_drive_km   numeric;   -- ottoq_vehicle_wear.drive_km_total for this vehicle+run
  v_soil       numeric;   -- 0005: ottoq_vehicle_wear.soil_index, read AFTER part 1
BEGIN
  -- ══════════════ PART 1 — THE WEAR LEDGER (UNCHANGED, BYTE-FOR-BYTE) ══════════════
  UPDATE ottoq_vehicle_wear w SET
    soil_index = CASE WHEN p_service IN ('exterior_wash','sensor_clean','interior_deep_clean')
                      THEN 0 ELSE w.soil_index END,
    cabin_litter_events = CASE WHEN p_service IN ('interior_tidy','interior_deep_clean')
                      THEN 0 ELSE w.cabin_litter_events END,
    km_at_last_pm = CASE WHEN p_service = 'mechanical_pm'
                      THEN w.drive_km_total ELSE w.km_at_last_pm END,
    hours_at_last_calibration = CASE WHEN p_service = 'sensor_calibration'
                      THEN w.drive_hours_total ELSE w.hours_at_last_calibration END,
    calibrated_at = CASE WHEN p_service = 'sensor_calibration'
                      THEN p_clock ELSE w.calibrated_at END,
    open_dtc_count = CASE WHEN p_service IN ('fault_repair','mechanical_pm')
                      THEN 0 ELSE w.open_dtc_count END,
    worst_open_dtc_rank = CASE WHEN p_service IN ('fault_repair','mechanical_pm')
                      THEN 99 ELSE w.worst_open_dtc_rank END,
    updated_at = now()
  WHERE w.vehicle_id = p_vehicle_id AND w.sim_run_id = p_sim_run_id;

  -- Captured HERE, before anything else can move FOUND. See the header note.
  v_wear_found := FOUND;

  -- ══════════════ PART 2 — 0004: THE SAME TRUTH, IN THE LEDGER THAT IS READ ══════════════
  -- ══════════════          0005: ...INCLUDING THE CONDITION IT IS GRADED ON ══════════════
  -- ══════════════          0008: ...BUT ONLY WHAT THE JOB ACTUALLY DID      ══════════════
  -- Self-silencing by design: a failure here warns by name and leaves PART 1 standing.
  BEGIN
    -- The run-scoped counters. NULL in production (no run, no wear row), which the
    -- arithmetic below treats as "credit nothing / change nothing" rather than an error.
    -- 0005: soil_index is read HERE, i.e. AFTER part 1, so it is already 0 for the three
    -- services that clean the vehicle and is the live accrued value for every other.
    SELECT w.drive_km_total, w.soil_index
      INTO v_drive_km, v_soil
      FROM ottoq_vehicle_wear w
     WHERE w.vehicle_id = p_vehicle_id
       AND w.sim_run_id = p_sim_run_id
     LIMIT 1;

    UPDATE public.vehicle_need_profile p SET
      -- ── scope (b) of 0004: ODOMETER, ADVANCED IDEMPOTENTLY ────────────────
      -- Credit only the part of drive_km_total not already credited. A watermark from
      -- a different run (or none) means "unknown" -> credit 0 and re-anchor. 0005 §4
      -- anchors it at boot so the FIRST completion of a run credits real km.
      odometer_km = COALESCE(p.odometer_km, 0) + GREATEST(0,
                      COALESCE(v_drive_km, 0)
                      - CASE WHEN p.wear_km_applied_run IS NOT DISTINCT FROM p_sim_run_id
                             THEN COALESCE(p.wear_km_applied, COALESCE(v_drive_km, 0))
                             ELSE COALESCE(v_drive_km, 0) END),

      -- ── scope (a) of 0004: LAST-DONE, PER SERVICE ─────────────────────────
      -- Every branch is an absolute assignment of an observed clock. No accumulator,
      -- no chosen constant, no interval arithmetic. Unmapped codes fall through the
      -- ELSE and change nothing.
      last_wash_at = CASE WHEN p_service = 'exterior_wash'
                          THEN p_clock ELSE p.last_wash_at END,
      last_deep_clean_at = CASE WHEN p_service = 'interior_deep_clean'
                          THEN p_clock ELSE p.last_deep_clean_at END,
      last_calibration_at = CASE WHEN p_service = 'sensor_calibration'
                          THEN p_clock ELSE p.last_calibration_at END,
      last_pm_at = CASE WHEN p_service = 'mechanical_pm'
                          THEN p_clock ELSE p.last_pm_at END,
      -- 0842: the tire robot's two jobs. A replacement fits a new set (8.0 mm, the shallow end of a new car tire's
      -- 10/32 to 11/32 in) and restarts the rotation quarter; a rotation restarts the quarter and keeps the tread.
      tire_tread_mm = CASE WHEN p_service = 'tire_replacement'
                          THEN 8.0 ELSE p.tire_tread_mm END,
      last_tire_rotation_at = CASE WHEN p_service IN ('tire_rotation', 'tire_replacement')
                          THEN p_clock ELSE p.last_tire_rotation_at END,
      -- 0870 (G556): a maintenance visit renews worn brakes. A technician fits new pads on both axles in the service
      -- bay, with the tire robot's arms parked (Chase, 2026-12-06), when the brakes are at or over 65% (the card's
      -- due_soon line): wear goes back to 0. Under that line the brakes are left as they are.
      brake_wear_pct = CASE WHEN p_service = 'mechanical_pm' AND public.ottoq_brake_renewal_due(p.brake_wear_pct)
                          THEN 0 ELSE p.brake_wear_pct END,

      -- PM mileage mark. Takes the POST-advance lifetime odometer -- recomputing the
      -- same advance expression inline, because SET clauses all read the row's OLD
      -- values and p.odometer_km above is not visible here. NOT wear.km_at_last_pm:
      -- that column is run-scoped and would read as ~zero lifetime km. See 0004.
      km_at_last_pm = CASE WHEN p_service = 'mechanical_pm'
                          THEN COALESCE(p.odometer_km, 0) + GREATEST(0,
                                 COALESCE(v_drive_km, 0)
                                 - CASE WHEN p.wear_km_applied_run IS NOT DISTINCT FROM p_sim_run_id
                                        THEN COALESCE(p.wear_km_applied, COALESCE(v_drive_km, 0))
                                        ELSE COALESCE(v_drive_km, 0) END)
                          ELSE p.km_at_last_pm END,

      -- ══════════ 0005 scope (b): THE CONDITION COLUMNS THE CARD ALSO GRADES ON ══════════

      -- ⭐ 0008 FIX (1a) — EXTERIOR SOIL. GATED TO A GENUINE WASH.
      -- WAS (0005): an UNGATED copy of the rounded wear soil_index into this column.
      -- (The exact pre-image line is quoted in this file's header, not here -- §5's
      --  POST check greps the live body for it, so it must not appear inside it.)
      -- i.e. every completion of any kind overwrote the card's BODY-soil grade with a
      -- SENSOR-soil counter. Both are clamped 0..1, so they are different quantities
      -- sharing a range, not one quantity in two places. Measured 2026-08-05: source
      -- max 0.3303 across 207 wear rows, against a 0.45 band floor -- so in practice
      -- it grades cars clean, and it did, on 11 of 11 vehicles it touched. It can also
      -- run the other way (0005's applied-commit smoke: an inspection moving this
      -- column 0.199 -> 0.480, inventing a wash). Direction depends on rain and km.
      -- NOW: only an exterior wash may clear body soil, because only an exterior wash
      -- removes it. In the sim PART 1 has already zeroed soil_index for this service, so
      -- the value still comes from the ledger; in production there is no wear row and the
      -- COALESCE supplies 0, the column's own clean floor -- an OEM reporting
      -- "exterior_wash complete" is asserting the body is clean. Every other service,
      -- including every inspection, leaves the column untouched: observing a car is not
      -- washing it. Still an absolute assignment, so still idempotent.
      exterior_soil_level = CASE WHEN p_service = 'exterior_wash'
                          THEN COALESCE(round(v_soil, 3), 0)
                          ELSE p.exterior_soil_level END,

      -- CABIN. Only what the completed work can honestly claim. A deep clean restores the
      -- cabin outright; a tidy clears litter and therefore may only lift 'light_litter'.
      -- Labels are the seeder's own vocabulary -- none invented. Self-extinguishing, so
      -- re-running is a no-op and a cabin can never be walked backwards.
      cabin_condition = CASE
                          WHEN p_service = 'interior_deep_clean' THEN 'clean'
                          WHEN p_service = 'interior_tidy'
                               AND p.cabin_condition = 'light_litter' THEN 'clean'
                          ELSE p.cabin_condition END,

      -- ⭐ 0008 FIX (1b) — FAULTS. A PM IS NOT A REPAIR.
      -- WAS (0005): both columns cleared for p_service IN ('fault_repair','mechanical_pm').
      -- Clearing them says "this vehicle has nothing wrong with it" -- 99 lands on the
      -- card's ELSE 0.00 branch = fault_urgency `ok`. A fault_repair has earned that.
      -- A scheduled preventive-maintenance job has not: it is booked on mileage, it runs
      -- whether or not a DTC is open, and it fixes the PM sheet, not the fault. Letting it
      -- wipe the fault list is the same defect as the soil copy -- a job reporting work it
      -- did not do -- and it hides outstanding work instead of completing it.
      -- 99 (not 0) is retained for the one service that still clears: severity is a rank
      -- where LOWER is worse, so 0 would grade a repaired vehicle overdue forever.
      -- KNOWN DIVERGENCE, DELIBERATE: PART 1 still zeroes the run-scoped wear ledger's
      -- open_dtc_count / worst_open_dtc_rank on mechanical_pm. That is certified pre-0005
      -- behaviour and is not retuned here. The profile -- the PRODUCTION surface the card
      -- reads -- now errs toward reporting the fault. See GAP 3.
      open_fault_codes = CASE WHEN p_service = 'fault_repair'
                          THEN '{}'::text[] ELSE p.open_fault_codes END,
      worst_fault_severity = CASE WHEN p_service = 'fault_repair'
                          THEN 99 ELSE p.worst_fault_severity END,

      -- SOFTWARE. Copies a column already on this row; sw_behind is defined as the
      -- inequality of these two. COALESCE so a NULL target cannot blank a real version.
      software_version = CASE WHEN p_service = 'software_update'
                          THEN COALESCE(p.sw_target_version, p.software_version)
                          ELSE p.software_version END,

      -- ITEMS. The retrieval IS the reset. item_reported_at / item_description are left
      -- alone deliberately: they are the record that it was reported, not the open flag.
      item_retrieval_pending = CASE WHEN p_service = 'item_retrieval'
                          THEN false ELSE p.item_retrieval_pending END,

      -- ── the watermark itself (0004, unchanged) ────────────────────────────
      -- Monotone within a run; re-anchored on a run change.
      wear_km_applied = CASE WHEN p.wear_km_applied_run IS NOT DISTINCT FROM p_sim_run_id
                             THEN GREATEST(COALESCE(p.wear_km_applied, 0), COALESCE(v_drive_km, 0))
                             ELSE COALESCE(v_drive_km, 0) END,
      wear_km_applied_run = p_sim_run_id,

      updated_at = now()
    WHERE p.vehicle_id = p_vehicle_id;

  EXCEPTION WHEN OTHERS THEN
    -- House rule 4. Loud, named, non-fatal. The wear ledger write above survives.
    RAISE WARNING 'ottoq_wear_mark_serviced: vehicle_need_profile reset FAILED SAFELY for vehicle % service %: % %',
                  p_vehicle_id, p_service, SQLSTATE, SQLERRM;
  END;

  RETURN v_wear_found;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_wheel_wall_load(p_depot_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
-- 0862: sets on site go into a wall with a free cell: the most worn car's first, into the wall with the most free
-- cells (then by stall code). The order does not depend on the order rows were written in.
DECLARE s record; v_stall uuid; n integer := 0;
BEGIN
  FOR s IN SELECT ws.set_id, ws.depot_id FROM public.ottoq_wheel_sets ws
            WHERE ws.kind = 'new' AND ws.state = 'on_site' AND (p_depot_id IS NULL OR ws.depot_id = p_depot_id)
            ORDER BY ws.tread_mm_at_order NULLS LAST, ws.vehicle_id
  LOOP
    SELECT w.stall_id INTO v_stall
      FROM public.ottoq_wheel_walls w JOIN public.stalls st ON st.id = w.stall_id
      CROSS JOIN LATERAL (SELECT count(*)::int AS held FROM public.ottoq_wheel_sets x
                           WHERE x.wall_stall_id = w.stall_id AND x.kind = 'new' AND x.state = 'in_wall') c
     WHERE w.depot_id = s.depot_id AND c.held < w.new_set_cells
     ORDER BY (w.new_set_cells - c.held) DESC, st.stall_code LIMIT 1;
    CONTINUE WHEN v_stall IS NULL;
    UPDATE public.ottoq_wheel_sets SET state = 'in_wall', wall_stall_id = v_stall, loaded_at = COALESCE(p_clock, on_site_at, now())
     WHERE set_id = s.set_id;
    n := n + 1;
  END LOOP;
  RETURN n;
END $function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_deployed_telemetry(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_tick_minutes numeric)
 RETURNS TABLE(out_vehicle_id uuid, out_action text, out_new_soc numeric, out_new_state text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_ret_should boolean; v_ret_trigger text; v_ret_urgency text; v_ret_ev jsonb;
  v_ret_deferrable boolean; v_book jsonb; v_eta_min numeric;
  v_eta_computed numeric;   -- 0318: NULL means the computation refused
  v_dispatch        RECORD;
  v_active_frac     NUMERIC;
  v_avg_speed       NUMERIC;
  v_discharge_kw    NUMERIC;
  v_kwh_consumed    NUMERIC;
  v_miles           NUMERIC;
  v_new_soc         NUMERIC;
  v_seed            BIGINT;
  v_salt            TEXT;
  v_dtc             TEXT;
  v_incident        RECORD;
  v_ambient         NUMERIC;
  v_battery_temp    NUMERIC;
  v_should_return   BOOLEAN;
  v_min_soc_thresh  NUMERIC;
  v_incident_id     UUID;
  v_webhook_id      UUID;
  v_eta_card       JSONB;
  v_progress       NUMERIC;
  v_ws             RECORD;    -- 0212: the work side's answer
  v_recall_id      UUID;      -- 0212: the decision a refusal names
  v_out_drain_pct_h NUMERIC;  -- 0486: SoC points per hour a car is out, beyond what it drives
  v_publish BOOLEAN;  -- 0692: the run's twin_operator_publish flag
BEGIN
  v_seed := abs(hashtextextended(COALESCE((SELECT random_seed::text FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id), '42') || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now), 42));
  -- 0486 (G219): THE DRAIN IS DRIVEN, NOT STAMPED. The scenario's arrival drain (a negative soc_on_arrival shift,
  -- never a positive one, since driving refills nothing) and the climate drain used to land in one step at the
  -- gate, so every reading before the gate was about 33 points high on busy_day. They are now SoC points per
  -- hour the car is out, drawn as power below, so the battery falls while the car drives.
  v_out_drain_pct_h := GREATEST(0, -COALESCE((SELECT (vp.knobs #>> '{soc_on_arrival,shift}')::numeric
                                                FROM ottoq_variability_profiles vp
                                               WHERE vp.sim_run_id = p_sim_run_id), 0))
                       + GREATEST(0, COALESCE(ottoq_twin_arrival_soc_drain(p_sim_run_id, p_sim_clock_now), 0));

  -- 0692: at twin_operator_publish 1 each car's operator sends its telemetry through the v2 door
  v_publish := ottoq_policy_get(p_sim_run_id, 'twin_operator_publish', 0) >= 1;

  FOR v_dispatch IN
    SELECT d.*, v.battery_capacity_kwh, v.current_soc AS v_soc,
           v.min_soc_threshold, v.current_state AS v_state,
           v.display_name, v.fleet_operator_id AS v_fleet_op,
           (v.config->>'consumption_scalar')::numeric AS v_cons_scalar
      FROM ottoq_vehicle_dispatches d
      JOIN vehicles v ON v.id = d.vehicle_id
     WHERE d.status IN ('active','returning')
       AND (p_sim_run_id IS NULL OR d.sim_run_id = p_sim_run_id)
     ORDER BY d.vehicle_id   -- 0050: run-stable cursor order (fleet/stall identity, never heap order)
  LOOP
    v_salt := v_dispatch.vehicle_id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now);
    v_min_soc_thresh := COALESCE(v_dispatch.min_soc_threshold, 20);

    v_active_frac := LEAST(1.0, (0.40 + ottoq_sim_seeded_random(v_seed, 'active:' || v_salt) * 0.45)
                     * ottoq_profile_rate_mult(p_sim_run_id, 'idle_fraction'));
    v_avg_speed   := 20 + ottoq_sim_seeded_random(v_seed, 'speed:' || v_salt) * 70;

    v_ambient := COALESCE(
      twin.ottoq_sim_site_ambient_c(p_sim_run_id, p_sim_clock_now),   -- 0510 (G241): the depot's air, not a per-car draw
      22);

    v_discharge_kw := ottoq_sim_compute_discharge_rate(
      v_avg_speed, v_ambient, v_dispatch.battery_capacity_kwh,
      v_active_frac, NULL, v_seed, 'disch:'||v_salt);
    v_discharge_kw := ottoq_apply_profile(p_sim_run_id, 'soh_spread', v_discharge_kw, v_discharge_kw * 0.85);
    -- per-vehicle consumption scalar (condition card drawn at run boot)
    v_discharge_kw := v_discharge_kw * COALESCE(v_dispatch.v_cons_scalar, 1.0);
    -- 0486 (G219): the out-drain as power, so it lands in the cumulative energy the SoC below is derived from.
    v_discharge_kw := v_discharge_kw + (v_out_drain_pct_h / 100.0) * COALESCE(v_dispatch.battery_capacity_kwh, 0);
    v_kwh_consumed := v_discharge_kw * (p_tick_minutes / 60.0);
    v_miles := (v_avg_speed * v_active_frac * p_tick_minutes / 60.0) * 0.621371;

    -- ═══════ DRAIN IS DERIVED FROM CUMULATIVE ENERGY, NOT DECREMENTED ═══════
    -- SAME DEFECT AS THE CHARGE SIDE, AND MORE DAMAGING. This read
    -- `v_dispatch.v_soc - ...`, i.e. it decremented the value STORED on the vehicle,
    -- and public.vehicles.current_soc is an INTEGER. At the live tick rate a deployed
    -- car burns well under half a SoC point per tick, so ROUND() wrote the same whole
    -- number back every time and the vehicle never lost any charge at all.
    -- MEASURED on run 128c12f6: over 94 sim-seconds, five deployed vehicles had
    -- current_soc_updated_at advancing every tick -- the code was running and writing --
    -- while current_soc sat unchanged at 97/95/90/89/97.
    -- CONSEQUENCE: robotaxis that never discharge never need to come back, so the depot
    -- receives no organic return demand. That silently contradicts the whole point of
    -- unscripted arrivals.
    -- FIX: derive from the dispatch's own cumulative energy against soc_at_dispatch_pct
    -- (both already exist and are numeric). Monotonic, so it crosses each whole point no
    -- matter how thin the per-tick slice is. Falls back to the old expression when the
    -- dispatch has no recorded starting SoC, so nothing regresses.
    IF v_dispatch.soc_at_dispatch_pct IS NOT NULL
       AND COALESCE(v_dispatch.battery_capacity_kwh, 0) > 0 THEN
      v_new_soc := GREATEST(0,
        v_dispatch.soc_at_dispatch_pct
          - ((COALESCE(v_dispatch.energy_consumed_kwh, 0) + v_kwh_consumed)
             / v_dispatch.battery_capacity_kwh) * 100.0);
    ELSE
      v_new_soc := GREATEST(0,
        v_dispatch.v_soc - (v_kwh_consumed / v_dispatch.battery_capacity_kwh) * 100.0);
    END IF;

    v_battery_temp := v_ambient + 4 + v_active_frac * 6
      + ottoq_sim_seeded_random(v_seed, 'btemp:'||v_salt) * 4;

    v_dtc := ottoq_sim_maybe_spawn_dtc(v_seed, v_salt, p_tick_minutes, v_active_frac,
                                       ottoq_profile_rate_mult(p_sim_run_id, 'dtc'));

    v_incident := NULL;
    IF v_miles > 0 THEN
      SELECT * INTO v_incident FROM ottoq_sim_maybe_incident(v_seed, v_salt, v_miles,
                                       ottoq_profile_rate_mult(p_sim_run_id, 'incident') * ottoq_twin_incident_weather_mult(p_sim_run_id, p_sim_clock_now),
                                       ottoq_apply_profile(p_sim_run_id, 'incident_severity', 0, 0),
                                       ottoq_profile_rate_mult(p_sim_run_id, 'breakdown_rate'));
    END IF;

    IF v_incident.out_kind IS NOT NULL THEN
      v_incident_id := gen_random_uuid();
      INSERT INTO ottoq_vehicle_incidents (
        incident_id, vehicle_id, sim_run_id, occurred_at,
        incident_type, severity,
        speed_kmh_at_event, soc_pct_at_event,
        description, requires_tow, resolution_status
      ) VALUES (
        v_incident_id, v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now,
        v_incident.out_kind, v_incident.out_sev,
        v_avg_speed, v_new_soc,
        'Auto-generated by deployment simulator (DMV-calibrated rate)',
        v_incident.out_requires_tow, 'open');

      PERFORM ottoq_record_event(
        p_actor_type    := 'av_vehicle',
        p_actor_id      := v_dispatch.vehicle_id::text,
        p_event_type    := CASE WHEN v_incident.out_sev IN ('major','safety_critical')
                                THEN 'anomaly.critical_detected'
                                ELSE 'anomaly.detected' END,
        p_entity_type   := 'vehicle',
        p_entity_id     := v_dispatch.vehicle_id,
        p_fleet_operator_id := v_dispatch.v_fleet_op,
        p_payload       := jsonb_build_object(
          'incident_type', v_incident.out_kind,
          'severity', v_incident.out_sev,
          'requires_tow', v_incident.out_requires_tow,
          'soc_at_event', v_new_soc,
          'speed_at_event', v_avg_speed),
        p_severity      := CASE
                             WHEN v_incident.out_sev = 'major' THEN 'critical'
                             WHEN v_incident.out_sev = 'moderate' THEN 'warning'
                             ELSE 'info' END,
        p_ingest_source := 'twin',
        p_data_source   := 'twin',
        p_sim_run_id    := p_sim_run_id);

      IF v_incident.out_requires_tow THEN
        UPDATE vehicles SET current_state = 'tow_requested'::vehicle_state,
                            last_state_change = p_sim_clock_now,
                            current_soc = ROUND(v_new_soc::numeric,1),
                            current_soc_updated_at = p_sim_clock_now
         WHERE id = v_dispatch.vehicle_id;
        UPDATE ottoq_vehicle_dispatches SET status = 'aborted',
                                            actual_return_at = p_sim_clock_now
         WHERE dispatch_id = v_dispatch.dispatch_id;
        out_vehicle_id := v_dispatch.vehicle_id;
        out_action := 'incident:' || v_incident.out_kind;
        out_new_soc := v_new_soc; out_new_state := 'tow_requested';
        RETURN NEXT;
        CONTINUE;
      END IF;
    END IF;

    IF v_dispatch.status = 'active' THEN
      v_eta_card := ottoq_twin_deal_eta_card(p_sim_run_id, v_dispatch.dispatch_id, (p_sim_clock_now::date - DATE '2020-01-01')::int);
      IF (v_eta_card->>'will_delay')::boolean AND NOT COALESCE((v_eta_card->>'applied')::boolean, false) THEN
        v_progress := CASE WHEN v_dispatch.scheduled_return_at > v_dispatch.dispatched_at
          THEN EXTRACT(EPOCH FROM (p_sim_clock_now - v_dispatch.dispatched_at))
               / NULLIF(EXTRACT(EPOCH FROM (v_dispatch.scheduled_return_at - v_dispatch.dispatched_at)),0)
          ELSE 1 END;
        IF v_progress >= (v_eta_card->>'trigger_progress')::numeric THEN
          -- 0009 (DEFECT 2a). This is the FIRST of the two writers that move
          -- scheduled_return_at away from the dispatch-time plan, and until now it moved it
          -- SILENTLY -- from the row alone you could not tell the column had stopped being
          -- the plan. The move itself is legitimate (a real modelled delay) and is left
          -- byte-for-byte; what is added is the RECORD of it. The plan itself is now safe in
          -- its own generated column, planned_return_at, which nothing may overwrite.
          -- CLOCK DOMAIN: p_sim_clock_now is the SIM clock. So is scheduled_return_at.
          UPDATE ottoq_vehicle_dispatches
             SET scheduled_return_at = scheduled_return_at + ((v_eta_card->>'delay_min') || ' minutes')::interval,
                 eta_refreshed_at    = p_sim_clock_now,
                 eta_source          = 'twin_eta_delay_card:' || COALESCE(v_eta_card->>'cause','unknown')
           WHERE dispatch_id = v_dispatch.dispatch_id;
          v_dispatch.scheduled_return_at := v_dispatch.scheduled_return_at + ((v_eta_card->>'delay_min') || ' minutes')::interval;
          UPDATE ottoq_variability_cards SET meta = meta || '{"applied":true}'::jsonb
           WHERE sim_run_id=p_sim_run_id AND var_key='eta_delay' AND scope_instance=v_dispatch.dispatch_id::text;
          BEGIN
            PERFORM ottoq_record_event(
              p_actor_type:='av_vehicle', p_actor_id:=v_dispatch.vehicle_id::text,
              p_event_type:='fleet.arrival_delayed', p_entity_type:='vehicle', p_entity_id:=v_dispatch.vehicle_id,
              p_fleet_operator_id:=v_dispatch.v_fleet_op,
              p_payload:=jsonb_build_object('cause', v_eta_card->>'cause', 'delay_min', (v_eta_card->>'delay_min')::numeric,
                'new_eta', v_dispatch.scheduled_return_at),
              p_severity:='warning', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
          EXCEPTION WHEN OTHERS THEN NULL; END;
        END IF;
      END IF;
    END IF;

    -- Persist the running total the SoC above is derived from. energy_consumed_kwh is an
    -- existing numeric column that NOTHING else assigns (verified across this function
    -- and the whole schema), so this introduces no double counting.
    UPDATE ottoq_vehicle_dispatches
       SET energy_consumed_kwh = COALESCE(energy_consumed_kwh, 0) + v_kwh_consumed,
           -- 0690 (G406): the tick's miles accrue beside its energy, the v_miles the incident roll reads. The close
           -- used to count each telemetry packet as one minute of driving, and a car sends one packet a tick.
           miles_driven        = COALESCE(miles_driven, 0) + v_miles
     WHERE dispatch_id = v_dispatch.dispatch_id;

    UPDATE vehicles
       SET current_soc = ROUND(v_new_soc::numeric, 1),
           current_soc_updated_at = p_sim_clock_now,
           current_soc_source = 'estimated',
           last_state_change = p_sim_clock_now
     WHERE id = v_dispatch.vehicle_id;

    IF v_publish THEN
      PERFORM twin.ottoq_twin_operator_publish(
        p_sim_run_id, p_sim_clock_now, v_dispatch.vehicle_id,
        v_new_soc, v_battery_temp, v_avg_speed * v_active_frac,
        v_discharge_kw, v_dispatch.v_state::text, v_dtc);
    ELSE
    PERFORM ottoq_sim_emit_telemetry(
      v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now,
      v_new_soc, v_battery_temp, v_avg_speed * v_active_frac,
      v_discharge_kw, v_dispatch.v_state::text,
      CASE WHEN v_dtc IS NOT NULL THEN ARRAY[v_dtc] ELSE NULL END);
    END IF;

    -- AP-3: need-driven return decision (evaluator scoped to the real run)
    SELECT er.should_return, er.return_trigger, er.urgency, er.is_deferrable, er.evidence
      INTO v_ret_should, v_ret_trigger, v_ret_urgency, v_ret_deferrable, v_ret_ev
      FROM ottoq_evaluate_return_need(
             v_dispatch.vehicle_id, v_dispatch.sim_run_id, p_sim_clock_now,
             p_tick_minutes, v_new_soc) er;
    -- 0321 (DEFECT 1, db/checks/0240 SecA): refresh the forecast for a vehicle
    -- that is STILL WORKING. Before this, 36 of 36 `active` dispatches carried a
    -- NULL ETA because the only write lived in the branch that also flips status
    -- to 'returning' -- so the forecast could not exist before the decision it is
    -- meant to inform (CLAUDE.md 2.7 asks for a recall_time).
    -- PLACED HERE, not in the 'active' block at L156, because this is AFTER the
    -- tick emitted its own telemetry packet: ottoq_computed_eta_minutes averages
    -- speed over packets with sim_clock_at <= the clock, and at L156 the newest
    -- observation does not exist yet.
    IF v_dispatch.status = 'active' THEN
      PERFORM public.ottoq_refresh_return_eta(
                v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now);
    END IF;
    v_should_return := COALESCE(v_ret_should, false);

    -- 0212 (G7): ASK THE WORK SIDE BEFORE THE HANDSHAKE.
    -- CLAUDE.md 2.7: refusal is first-class and triggers re-solve, never an
    -- error. A non-deferrable recall is not offered for refusal.
    IF v_should_return AND v_dispatch.status = 'active' THEN
      SELECT * INTO v_ws FROM public.ottoq_work_side_accepts(
        v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now,
        v_ret_trigger, v_ret_urgency, COALESCE(v_ret_deferrable, false));

      IF NOT v_ws.accepted THEN
        IF v_ws.is_new THEN
          SELECT rd.recall_id INTO v_recall_id
            FROM public.ottoq_recall_decisions rd
           WHERE rd.sim_run_id = p_sim_run_id
             AND rd.vehicle_id = v_dispatch.vehicle_id
             AND rd.decided_at_sim = p_sim_clock_now
           ORDER BY rd.decision_seq DESC LIMIT 1;

          -- A refusal that cannot name the decision it refuses is not evidence,
          -- so it is not written and the recall proceeds. Reachable only under
          -- ottoq.dryrun, where the wrapper writes no decision row.
          IF v_recall_id IS NOT NULL THEN
            INSERT INTO public.ottoq_recall_refusals
              (recall_id, sim_run_id, vehicle_id, depot_id, refused_at_sim,
               refused_by, reason_code, retry_after_min, recall_trigger,
               recall_urgency, was_deferrable, evidence, content_hash, data_source)
            VALUES
              (v_recall_id, p_sim_run_id, v_dispatch.vehicle_id,
               (SELECT v.home_depot_id FROM public.vehicles v WHERE v.id = v_dispatch.vehicle_id),
               p_sim_clock_now, 'ottow_dispatcher', v_ws.reason_code,
               v_ws.retry_after_min, v_ret_trigger, v_ret_urgency,
               COALESCE(v_ret_deferrable, false),
               jsonb_build_object('soc', v_new_soc, 'recall_evidence', v_ret_ev),
               md5(v_dispatch.vehicle_id::text || '|'
                   || to_char(p_sim_clock_now AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI:SS.US') || '|'
                   || v_ws.reason_code || '|' || COALESCE(v_ret_trigger, '-') || '|'
                   || COALESCE(v_ret_urgency, '-') || '|' || v_ws.retry_after_min::text),
               CASE WHEN (SELECT r.run_by FROM public.ottoq_sim_runs r
                           WHERE r.sim_run_id = p_sim_run_id) = 'production_live'
                    THEN 'production' ELSE 'twin' END);

            PERFORM ottoq_record_event(
              p_actor_type    := 'ottow_dispatcher',
              p_actor_id      := 'work_side',
              p_event_type    := 'recall_refused',
              p_entity_type   := 'vehicle',
              p_entity_id     := v_dispatch.vehicle_id,
              p_fleet_operator_id := v_dispatch.v_fleet_op,
              p_depot_id      := (SELECT v.home_depot_id FROM public.vehicles v
                                   WHERE v.id = v_dispatch.vehicle_id),
              p_severity      := 'warning',
              p_payload       := jsonb_build_object(
                                   'reason_code', v_ws.reason_code,
                                   'retry_after_min', v_ws.retry_after_min,
                                   'recall_trigger', v_ret_trigger,
                                   'recall_urgency', v_ret_urgency,
                                   'deferrable', COALESCE(v_ret_deferrable, false)),
              p_sim_run_id    := p_sim_run_id);

            v_should_return := false;
          END IF;
        ELSE
          -- still inside a standing refusal's hold: suppress without a new row
          v_should_return := false;
        END IF;
      END IF;
    END IF;

    IF v_should_return AND v_dispatch.status = 'active' THEN
      -- AP-4: THE RETURN HANDSHAKE. Telemetry was just emitted (the vehicle's "return to
      -- depot" notification). OTTO-Q now books the appointment BEFORE the state flip:
      -- builds the workflow, reserves the stall, communicates the selection back.
      -- 0318: compute ONCE, then label honestly from the same value. The
      -- fallback inlines the dial rather than calling ottoq_return_eta_minutes,
      -- which would re-run the computation that just returned NULL.
      v_eta_computed := public.ottoq_computed_eta_minutes(
                          v_dispatch.vehicle_id,
                          (SELECT COALESCE(vv.home_depot_id, rr.depot_id)
                             FROM public.ottoq_sim_runs rr
                             LEFT JOIN public.vehicles vv ON vv.id = v_dispatch.vehicle_id
                            WHERE rr.sim_run_id = p_sim_run_id),
                          p_sim_run_id, p_sim_clock_now);
      v_eta_min := COALESCE(v_eta_computed,
                            GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,'return_eta_minutes',30), 30)));
      BEGIN
        v_book := ottoq_book_appointment(
                  v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now,
                  v_ret_trigger, v_ret_urgency, COALESCE(v_ret_deferrable, false),
                  v_eta_min, v_new_soc, NULL);
      EXCEPTION WHEN OTHERS THEN
        -- one bad vehicle must never abort the whole telemetry step (tick hot path)
        v_book := jsonb_build_object('secured', false, 'reason', 'booking_error');
      END;

      -- Gate departure on securing a resource. Non-deferrable needs (reserve breach, fault)
      -- depart immediately regardless; a deferrable need with no free stall keeps the car
      -- deployed and earning, retrying next tick. That deferral is bounded by the SoC ladder:
      -- as charge drains, the trigger escalates to a non-deferrable low_soc_reserve return
      -- before any safety margin is at risk.
      IF COALESCE((v_book->>'secured')::boolean, false) OR NOT COALESCE(v_ret_deferrable, false) THEN
        UPDATE ottoq_vehicle_dispatches
           SET status = 'returning',
               return_trigger = COALESCE(v_ret_trigger, 'need_unspecified'),
               returning_started_at = p_sim_clock_now,
               return_eta_minutes   = v_eta_min,
               scheduled_return_at  = p_sim_clock_now + (v_eta_min || ' minutes')::interval,
               -- 0009 (DEFECT 2a). The SECOND writer, and the destructive one: it does not
               -- adjust the plan, it REPLACES it. Measured 2026-08-05 on live data: 116 of 116
               -- dispatch rows that reached this branch ended with
               -- scheduled_return_at = returning_started_at + EXACTLY 30 min, one distinct
               -- ETA value across the whole table. Grading that against the arrival it itself
               -- caused is circular; there was no training signal. The write is left standing
               -- (twelve other live functions READ this column as "current best arrival
               -- estimate"), but the plan is now preserved independently in planned_return_at,
               -- and the refresh is stamped, so plan / live-ETA / actual are three separate
               -- observable facts. CLOCK DOMAIN: every timestamp written here is the SIM
               -- clock. created_at is the ONLY wall-clock column on this table.
               eta_refreshed_at     = p_sim_clock_now,
               eta_source           = CASE WHEN v_eta_computed IS NOT NULL
                                      THEN 'computed:distance_over_speed'
                                      ELSE 'policy_constant:return_eta_minutes' END,
               return_evidence = COALESCE(v_ret_ev, '{}'::jsonb) || jsonb_build_object(
                 'decided_at', p_sim_clock_now,
                 'soc_at_decision', v_new_soc,
                 'reserve', v_min_soc_thresh,
                 'eta_minutes_is_a_parameter', (v_eta_computed IS NULL),
                 -- 0009: the divergence, computed at the exact moment of the refresh, so a
                 -- later reader never has to reconstruct what the plan had been.
                 'eta_source', CASE WHEN v_eta_computed IS NOT NULL
                                 THEN 'computed:distance_over_speed'
                                 ELSE 'policy_constant:return_eta_minutes' END,
                 'planned_return_at', planned_return_at,
                 'live_return_at', p_sim_clock_now + (v_eta_min || ' minutes')::interval,
                 'plan_minus_live_min', ROUND((EXTRACT(EPOCH FROM (planned_return_at
                     - (p_sim_clock_now + (v_eta_min || ' minutes')::interval))) / 60.0)::numeric, 1),
                 'appointment', v_book)
         WHERE dispatch_id = v_dispatch.dispatch_id;
        UPDATE vehicles SET current_state = 'en_route_to_depot'::vehicle_state,
                            last_state_change = p_sim_clock_now
         WHERE id = v_dispatch.vehicle_id;
        out_action := CASE WHEN COALESCE((v_book->>'secured')::boolean, false)
                           THEN 'returning:booked=' || COALESCE(v_book->>'stall_type','?')
                           ELSE 'returning:unbooked_nondeferrable' END;
      ELSE
        out_action := 'deferred:no_capacity';
      END IF;
    ELSIF v_dispatch.status = 'returning'
          AND p_sim_clock_now >= COALESCE(
                v_dispatch.returning_started_at
                  + (COALESCE(v_dispatch.return_eta_minutes, 30) || ' minutes')::interval,
                v_dispatch.scheduled_return_at + INTERVAL '5 minutes') THEN
      v_webhook_id := ottoq_sim_emit_arrival_webhook(
        v_dispatch.vehicle_id, p_sim_run_id, p_sim_clock_now,
        v_dispatch.dispatch_id, v_new_soc);

      UPDATE ottoq_vehicle_dispatches
         SET status = 'completed',
             actual_return_at = p_sim_clock_now,
             actual_duration_min = EXTRACT(EPOCH FROM (p_sim_clock_now - dispatched_at)) / 60.0,
             arrival_jitter_min = EXTRACT(EPOCH FROM (p_sim_clock_now - COALESCE(
                 returning_started_at + (COALESCE(return_eta_minutes,30) || ' minutes')::interval,
                 scheduled_return_at))) / 60.0,
             soc_at_return_pct = v_new_soc,
             miles_driven = COALESCE(miles_driven, 0)  -- 0690 (G406): the miles accrued tick by tick
       WHERE dispatch_id = v_dispatch.dispatch_id;
      UPDATE vehicles SET current_state = 'arrived_at_gate'::vehicle_state,
                          current_soc = GREATEST(2, LEAST(100, v_new_soc)),  -- 0486 (G219): the drain landed on the way in
                          last_state_change = p_sim_clock_now
       WHERE id = v_dispatch.vehicle_id;
      out_action := 'arrived:webhook=' || COALESCE(LEFT(v_webhook_id::text, 8), 'null');
    ELSE
      out_action := 'advancing';
    END IF;

    out_vehicle_id := v_dispatch.vehicle_id;
    out_new_soc := v_new_soc;
    out_new_state := (SELECT current_state::text FROM vehicles WHERE id = v_dispatch.vehicle_id);
    RETURN NEXT;
  END LOOP;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_service_flow(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_tick_minutes numeric, p_depot_id uuid DEFAULT '11111111-1111-1111-1111-111111111111'::uuid)
 RETURNS TABLE(out_washing integer, out_servicing integer, out_staged integer, out_ready integer, out_overflow integer)
 LANGUAGE plpgsql
AS $function$
DECLARE
  v_wash_cap    INT;  v_svc_cap     INT;  v_deploy_cap  INT;
  v_wash_dur    NUMERIC; v_detail_dur NUMERIC; v_svc_dur NUMERIC;
  v_in_wash     INT;  v_in_svc      INT;  v_admitted    INT;
  v_order       TEXT;  v_rec         RECORD;  v_needs_svc   BOOLEAN;  v_overflow    INT := 0;
  v_hour        INT;  v_fleet       INT;  v_deployed    INT;  v_target      INT;
  v_pressure    BOOLEAN := FALSE;  v_fasttracked INT := 0;  v_recharged   INT := 0;
  v_floor       NUMERIC;  v_end_ts      TIMESTAMPTZ;  v_feed_sim BOOLEAN := TRUE;
  -- DEPARTURE READINESS GATE (2026-08-02)
  v_ncand       INT := 0;  v_gate_on BOOLEAN := TRUE;
  v_patience_dep NUMERIC;  v_hardcap NUMERIC;  v_relcap INT;
  v_held        INT := 0;  v_esc_gate INT := 0;  v_override INT := 0;
  -- 0009 (DEFECT 1) HONEST COMPLETION CREDIT. Four working sets and three counters.
  -- v_bay_caps    = what this bay is PHYSICALLY ABLE to do (unchanged from the pre-image).
  -- v_outstanding = what THIS VEHICLE actually still had open on THIS visit, read before
  --                 the atoms are marked done.
  -- v_flag_svcs   = the technician flag that admitted it, where the flag names the work.
  -- v_credit      = v_bay_caps INTERSECT (v_outstanding UNION v_flag_svcs)  <-- the fix.
  v_bay_caps    TEXT[];  v_outstanding TEXT[];  v_flag_svcs TEXT[];  v_credit TEXT[];
  v_credited    INT := 0;  v_suppressed  INT := 0;  v_credit_none INT := 0;
BEGIN
  v_wash_cap   := ottoq_sim_lane_capacity(p_sim_run_id, 'cleaning_staff', 3);
  v_svc_cap    := ottoq_sim_lane_capacity(p_sim_run_id, 'service_staff', 2);
  v_deploy_cap := ottoq_sim_lane_capacity(p_sim_run_id, 'deploy_staff', 20);
  v_wash_dur   := ottoq_sim_service_minutes(p_sim_run_id, 'wash_time', 9);
  v_detail_dur := ottoq_sim_service_minutes(p_sim_run_id, 'detail_time', 25);
  v_svc_dur    := ottoq_sim_service_minutes(p_sim_run_id, 'maintenance_time', 40);
  v_floor      := ottoq_policy_get(p_sim_run_id, 'deploy_floor_soc', 80);
  SELECT COALESCE(d.feed_mode,'sim')='sim' INTO v_feed_sim FROM depots d WHERE d.id = p_depot_id;
  v_feed_sim := COALESCE(v_feed_sim, TRUE);

  SELECT COALESCE((knobs #>> ARRAY['_policy','scheduling_algorithm']), 'calibrated')
    INTO v_order FROM ottoq_variability_profiles WHERE sim_run_id = p_sim_run_id;
  v_order := COALESCE(v_order, 'calibrated');

  -- ───── STEP 0: re-charge stranded under-floor vehicles (deadlock breaker) ─────
  FOR v_rec IN
    SELECT v.id FROM vehicles v
     WHERE v.home_depot_id = p_depot_id AND v.category='autonomous'
       AND v.current_state IN ('charge_complete_holding','staged_awaiting_service','staged_for_departure')
       AND v.current_soc < v_floor
       -- 0557 (G291): not a car with an open vehicle fault. It is staged for its repair, and relabelling it need_charge
       -- would put it in the charge line first.
       AND NOT public.ottoq_vehicle_fault_open(v.config)
       AND EXISTS (SELECT 1 FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
              WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id
                AND a->>'svc' = 'charge' AND COALESCE(a->>'status','open') <> 'done')
       AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_dispatches d
              WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning'))
     ORDER BY v.id   -- 0050: run-stable cursor order (fleet/stall identity, never heap order)
  LOOP
    -- DOCTRINE (Chase 2026-07-28): never bounce a vehicle to the gate.
    -- SPLIT 2026-07-29: the CHOICE (re-queue for charge + pick/hold/reserve the temp
    -- stall) moved to ottoq_replan_stranded_undercharge. The twin only executes the
    -- returned plan: the flag write and the physical occupancy write.
    DECLARE v_dec jsonb; v_s uuid;
    BEGIN
      v_dec := ottoq_replan_stranded_undercharge(v_rec.id, p_sim_run_id, p_depot_id, p_sim_clock_now);

      UPDATE vehicles
         SET current_state = 'staged_awaiting_service'::vehicle_state,
             -- 0546 (G272): stamp the clock only for a car this moves INTO staging. A car already staged keeps
             -- its stamp, so the stamp says when it began to wait. Re-stamping it every tick made every waiting
             -- car below the floor read as just arrived to each queue that orders by it (the charge cursor,
             -- FIFO, the depot queue, the in-place starter).
             last_state_change = CASE WHEN current_state = 'staged_awaiting_service'::vehicle_state
                                      THEN last_state_change ELSE p_sim_clock_now END,
             config = jsonb_set(config, '{svc_step}',
                                to_jsonb(COALESCE(v_dec->>'svc_step', 'need_charge')))
       WHERE id = v_rec.id;

      v_s := NULLIF(v_dec->>'stall_id', '')::uuid;
      -- ASK THE ARM FIRST. 'charge_complete_holding' is one of this loop's
      -- candidate states and it is also the demate window, so a car can be
      -- re-placed here with the arm still attached to it.
      IF v_s IS NOT NULL
         AND twin.ottoq_arm_refuse_move(v_rec.id, 'service_flow.stranded_recharge',
                                        v_s, p_sim_run_id, p_sim_clock_now) THEN
        v_s := NULL;
      END IF;
      IF v_s IS NOT NULL THEN
        -- ONE STALL PER VEHICLE, RELEASE BEFORE CLAIM. See the migration header.
        UPDATE stalls SET current_vehicle_id = NULL,
               status = CASE WHEN status = 'occupied' THEN 'available' ELSE status END
         WHERE current_vehicle_id = v_rec.id AND id <> v_s;
        UPDATE vehicles SET current_stall_id = v_s WHERE id = v_rec.id;
        UPDATE stalls SET current_vehicle_id = v_rec.id, status = 'occupied'
         WHERE id = v_s;
      END IF;
    END;
    v_recharged := v_recharged + 1;
  END LOOP;
  IF v_recharged > 0 THEN
    PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'service_flow', p_event_type := 'twin.recharge_stranded',
      p_entity_type := 'depot', p_entity_id := p_depot_id,
      p_payload := jsonb_build_object('recharged', v_recharged, 'floor', v_floor),
      p_severity := 'warning', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
  END IF;

  -- 0746 (G460): with wash_lane_physics on, the world times each new wash or detail seat by the work, from the
  -- minute the car entered the bay, before STEP 1 reads its timer. Off, this returns at once and nothing changes.
  IF v_feed_sim THEN PERFORM twin.ottoq_sim_time_bay_work(p_sim_run_id, p_depot_id, p_sim_clock_now); END IF;
  -- ───── STEP 1: complete in-progress services (elapsed timer OR null-timer stuck) ─────
  FOR v_rec IN
    SELECT id, current_state, config,
           last_state_change AS bay_seat_at, current_stall_id AS bay_stall_id   -- 0750 (G464): the seat, for its leg
      FROM vehicles
     WHERE home_depot_id = p_depot_id
       AND current_state IN ('in_wash_bay','in_detail_bay','in_service_bay')
       AND ( COALESCE((config->>'service_done')::boolean, FALSE)
          OR ( v_feed_sim AND (
                 (config->>'service_ends_at') IS NULL
              OR (config->>'service_ends_at')::timestamptz <= p_sim_clock_now ) ) )
     ORDER BY id   -- 0050: run-stable cursor order (fleet/stall identity, never heap order)
  LOOP
    v_end_ts := COALESCE((v_rec.config->>'service_ends_at')::timestamptz, p_sim_clock_now);
    -- T3 RENDER CONTRACT: the drive OUT of the bay to staging. Origin left NULL so the
    -- emitter resolves it from leg history to the bay the entry leg targeted, closing
    -- the route. Destination is a render target only; staged_awaiting_service holds no
    -- stall. Never allowed to abort the transition.
    BEGIN
      PERFORM ottoq_itin_travel_leg(p_sim_run_id, p_depot_id, v_rec.id, NULL,
        (SELECT s.id FROM stalls s
          WHERE s.depot_id = p_depot_id AND s.stall_type = 'staging'::stall_type
          ORDER BY (s.current_vehicle_id IS NOT NULL), s.stall_code
          OFFSET (abs(hashtext(v_rec.id::text)) % 20) LIMIT 1),
        p_sim_clock_now,
        CASE WHEN v_rec.current_state IN ('in_wash_bay','in_detail_bay')
             THEN 'exit_wash_to_staging' ELSE 'exit_service_to_staging' END,
        'twin_service_flow');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'travel leg (bay exit): %', SQLERRM;
    END;
    IF v_rec.current_state IN ('in_wash_bay','in_detail_bay') THEN
      v_needs_svc := public.ottoq_flag_needs_service(v_rec.config);   -- 0556 (G289): the gate's own flag is a note, not work
      UPDATE vehicles SET current_state = 'staged_awaiting_service'::vehicle_state, last_state_change = p_sim_clock_now,
             config = jsonb_set(jsonb_set(config, '{svc_step}', to_jsonb(CASE WHEN v_needs_svc THEN 'need_service' ELSE 'need_deploy' END)), '{service_ends_at}', 'null'::jsonb) - 'service_done' - 'awaiting_external_completion' - 'bay_need'
                    -- 0556 (G289): the bay did the work the gate held the car for, so the gate's flag goes too (0546 (b))
                    - (CASE WHEN config->>'flagged_issue_type' IN ('deploy_gate_stuck', 'deploy_gate_hard_cap')
                            THEN ARRAY['flagged_issue', 'flagged_issue_type'] ELSE ARRAY[]::text[] END)
       WHERE id = v_rec.id;
    ELSE
      UPDATE vehicles SET current_state = 'staged_awaiting_service'::vehicle_state, last_state_change = p_sim_clock_now,
             config = jsonb_set(jsonb_set(config, '{svc_step}', to_jsonb('need_deploy'::text)), '{service_ends_at}', 'null'::jsonb) - 'service_done' - 'awaiting_external_completion' - 'bay_need'
                    -- 0475 (G208): the technician seat is what the flag asked for, and the gate raises it again if the car is stuck again
                    - 'flagged_issue' - 'flagged_issue_type'
       WHERE id = v_rec.id;
    END IF;
    PERFORM ottoq_itin_leg_close(p_sim_run_id, v_rec.id, ARRAY['wash','detail','service'], v_end_ts);

    -- ═══════ 0009 FIX (DEFECT 1) — CREDIT ONLY THE WORK THIS VEHICLE ACTUALLY HAD ═══════
    -- WAS: every bay exit credited a FIXED array regardless of why the car was in the bay,
    -- so a vehicle in for ONE job was recorded as having had up to FOUR. The exact pre-image
    -- line is quoted in this file's header, not here, so §POST can grep the live body for it.
    -- Registered as GAP 5 by 0005 and left open; this is that pass.
    --
    -- STEP A — the bay's CAPABILITY set. Byte-for-byte the three arrays from the pre-image.
    -- 0009 does not retune what a bay can do; it only stops claiming the bay did all of it.
    v_bay_caps := CASE WHEN v_rec.current_state = 'in_wash_bay' THEN ARRAY['exterior_wash','sensor_clean']
                       WHEN v_rec.current_state = 'in_detail_bay' THEN ARRAY['interior_deep_clean','exterior_wash','interior_tidy']
                       ELSE ARRAY['mechanical_pm','sensor_calibration','fault_repair','cosmetic_repair',
                                  'tire_replacement','tire_rotation'] END;   -- 0842

    -- STEP B — what the vehicle ACTUALLY had outstanding, from its own visit record.
    -- ORDER IS LOAD-BEARING: this must be read BEFORE ottoq_mark_visit_atoms_done below,
    -- which flips these same atoms to 'done'. Read it after and the answer is always empty.
    -- The visit selector is IDENTICAL to ottoq_mark_visit_atoms_done's own (vehicle +
    -- status open/in_progress + newest created_at), so the wear ledger and the visit ledger
    -- can never disagree about WHICH visit they are discussing. "Outstanding" uses the
    -- depot's own existing definition, already live in STEP 2 of this same function:
    --     COALESCE(status,'pending') NOT IN ('done','cancelled','skipped')
    -- No new vocabulary is invented anywhere in this block.
    SELECT COALESCE(array_agg(DISTINCT a->>'svc'), ARRAY[]::text[])
      INTO v_outstanding
      FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
     WHERE n.visit_id = (SELECT n2.visit_id FROM ottoq_visit_needs n2
                          WHERE n2.vehicle_id = v_rec.id
                            AND n2.status IN ('open','in_progress') AND COALESCE(n2.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0123 */
                          ORDER BY n2.created_at DESC, n2.visit_key DESC LIMIT 1)
       AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped');
    v_outstanding := COALESCE(v_outstanding, ARRAY[]::text[]);

    -- STEP C — THE TECHNICIAN FLAG IS REAL WORK TOO, AND IGNORING IT WOULD BE A NEW LIE.
    -- STEP 2 of this function admits a vehicle to the wash/detail lane on
    -- `flagged_issue_type` ALONE, with no atom required. Atoms-only credit would leave that
    -- car's body soil never reset -- and post-0008 ONLY an exterior_wash may reset it -- so
    -- the depot would wash it, still grade it dirty, and wash it again, forever. ONE mapping,
    -- and only where the flag NAMES the work: 'wash_due' -> exterior_wash.
    -- 'minor_cosmetic' is deliberately NOT mapped (GAP 1): a detail does not repair cosmetic
    -- damage, and inventing that equivalence would be the same disease this file removes.
    v_flag_svcs := CASE WHEN v_rec.config->>'flagged_issue_type' = 'wash_due'
                        THEN ARRAY['exterior_wash'] ELSE ARRAY[]::text[] END;
    -- 0458 (G191): THE NEED A CAR WAS SEATED FOR IS REAL WORK TOO, for the same reason the
    -- technician flag is. The needs card seats a car for a need read from its live condition,
    -- which can arise after the visit was derived and so be on no manifest: 736406cf's AV-062
    -- was seated 462 times for an overdue wash its visit never listed, credited nothing each
    -- time, and was re-seated. Credited only while bound to the timer this car is exiting on,
    -- so a stale need from an earlier seat cannot ride on a later one; the bay's own
    -- capability set still decides what can be credited at all.
    IF NULLIF(v_rec.config->'bay_need'->>'svc', '') IS NOT NULL
       AND v_rec.config->'bay_need'->>'ends_at' IS NOT DISTINCT FROM v_rec.config->>'service_ends_at' THEN
      v_flag_svcs := v_flag_svcs || ARRAY[v_rec.config->'bay_need'->>'svc'];
    END IF;

    -- STEP D — THE CREDIT SET: what this bay CAN do  ∩  what this vehicle ACTUALLY had.
    -- If a vehicle genuinely had all four due it still gets all four: the bug being fixed is
    -- unconditionality, not breadth.
    v_credit := ARRAY(SELECT t.svc FROM unnest(v_bay_caps) AS t(svc)
                       WHERE t.svc = ANY(v_outstanding || v_flag_svcs));
    -- 0750 (G464): with bay_exit_closes_its_leg on, a seat that closed no active leg above closes the planned bay leg of
    -- each service it credited, or records one, so it ends in a done leg and its service record. Off, this returns at
    -- once. A failure is a warning, never the tick's.
    BEGIN
      PERFORM public.ottoq_close_bay_seat_legs(p_sim_run_id, p_depot_id, v_rec.id, v_rec.current_state::text,
                                               v_rec.bay_seat_at, v_end_ts, v_rec.bay_stall_id, v_credit);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '0750 bay exit leg (vehicle %): % %', v_rec.id, SQLSTATE, SQLERRM;
    END;

    PERFORM ottoq_mark_visit_atoms_done(v_rec.id,
      CASE WHEN v_rec.current_state = 'in_wash_bay' THEN ARRAY['exterior_wash','sensor_clean']
           WHEN v_rec.current_state = 'in_detail_bay' THEN ARRAY['interior_deep_clean','exterior_wash','interior_tidy']
           ELSE ARRAY['mechanical_pm','sensor_calibration','fault_repair','cosmetic_repair',
                       'tire_replacement','tire_rotation'] END, v_end_ts);   -- 0842
    -- wear truth follows completion (mark_serviced was dead: soil/PM/calibration never reset)
    -- 0009: the fixed array is gone. One call per service the vehicle REALLY had -- the same
    -- one-real-atom-per-call shape 0005 §3 uses on the non-bay path, and the same shape the
    -- real-telemetry seam public.ottoq_ingest_service_complete uses (FOREACH over the codes
    -- the OEM actually reported). An empty credit set yields zero rows from unnest, so the
    -- PERFORM makes NO call at all: total, never an error, never able to abort decide_tick.
    -- ottoq_mark_visit_atoms_done above is left BYTE-FOR-BYTE UNCHANGED on purpose. It is
    -- already correctly intersected -- it only touches atoms that exist on the visit -- so it
    -- was never part of this defect, and narrowing it would be scope creep.
    PERFORM ottoq_wear_mark_serviced(v_rec.id, p_sim_run_id, s, v_end_ts)
      FROM unnest(v_credit) AS s;
    -- 0555 (G290): the repair closes the car's vehicle fault. Only a service-bay exit that credits fault_repair does this,
    -- so an open fault cannot be lost any other way (a run's seed aside), and the departure test holds the car until then.
    IF 'fault_repair' = ANY (v_credit) AND public.ottoq_vehicle_fault_open(v_rec.config) THEN
      UPDATE vehicles SET config = config - 'exception' WHERE id = v_rec.id;
    END IF;
    v_credited    := v_credited + COALESCE(array_length(v_credit, 1), 0);
    v_suppressed  := v_suppressed + COALESCE(array_length(v_bay_caps, 1), 0)
                                  - COALESCE(array_length(v_credit, 1), 0);
    IF COALESCE(array_length(v_credit, 1), 0) = 0 THEN v_credit_none := v_credit_none + 1; END IF;
    PERFORM ottoq_record_event(p_actor_type := 'av_vehicle', p_actor_id := v_rec.id::text, p_event_type := 'twin.service_completed',
      p_entity_type := 'vehicle', p_entity_id := v_rec.id, p_payload := jsonb_build_object('from', v_rec.current_state, 'self_healed', (v_rec.config->>'service_ends_at') IS NULL,
        -- 0009 RUNTIME PROOF, carried on an event that was already being written, so the
        -- write-rate budget (~852-960 B/event) is not disturbed by a new event type.
        'bay_capable', to_jsonb(v_bay_caps), 'credited', to_jsonb(v_credit),
        'suppressed_n', COALESCE(array_length(v_bay_caps,1),0) - COALESCE(array_length(v_credit,1),0),
        -- 0475 (G208): the technician flag this service-bay seat cleared, if any
        'flag_cleared', CASE WHEN v_rec.current_state = 'in_service_bay' AND COALESCE((v_rec.config->>'flagged_issue')::boolean, false)
                             THEN COALESCE(v_rec.config->>'flagged_issue_type', 'untyped') END,
        -- 0555 (G290): the vehicle fault this repair closed, if any
        'fault_repaired', CASE WHEN 'fault_repair' = ANY (v_credit) AND public.ottoq_vehicle_fault_open(v_rec.config)
                               THEN v_rec.config->'exception' END),
      p_severity := 'debug', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
  END LOOP;

  -- 0009: ONE summary event per CALL, and only when a bay exit credited NOTHING -- i.e. a
  -- vehicle sat in a bay yet no outstanding work and no naming flag could be found for it.
  -- That is a gap a human should see, not something to paper over with a false credit.
  -- Silent in the normal case, so the event budget is unchanged on the happy path.
  IF v_credit_none > 0 THEN
    PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'service_flow',
      p_event_type := 'twin.bay_credit_none', p_entity_type := 'depot', p_entity_id := p_depot_id,
      p_payload := jsonb_build_object('exits_crediting_nothing', v_credit_none,
        'services_credited', v_credited, 'services_suppressed', v_suppressed,
        'note', 'a bay exit found no outstanding work and no naming flag; nothing was credited, which is the honest answer -- investigate why the car was admitted'),
      p_severity := 'warning', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
  END IF;

  -- ───── STEP 1.5: deploy-pressure fast-track past OPTIONAL wash ─────
  v_hour     := EXTRACT(HOUR FROM p_sim_clock_now AT TIME ZONE 'America/Chicago')::int;
  v_fleet    := (SELECT COUNT(*) FROM vehicles WHERE category='autonomous' AND home_depot_id=p_depot_id);
  v_deployed := (SELECT COUNT(*) FROM ottoq_vehicle_dispatches WHERE sim_run_id=p_sim_run_id AND status IN ('active','returning'));
  v_target   := public.ottoq_deploy_target_now(p_sim_run_id, p_depot_id, p_sim_clock_now);  -- 0434: the dispatcher's target, not a fixed 0.90
  v_pressure := v_deployed < v_target;
  IF v_pressure THEN
    FOR v_rec IN
      SELECT v.id FROM vehicles v
       WHERE v.home_depot_id = p_depot_id AND v.category='autonomous'
         AND v.current_state = 'charge_complete_holding' AND v.current_soc >= v_floor
         AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
             WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id
               AND (a->>'must_do')::boolean = TRUE AND a->>'svc' NOT IN ('charge','readiness_check')
               AND COALESCE(a->>'status','open') <> 'done')
     ORDER BY v.id   -- 0050: run-stable cursor order (fleet/stall identity, never heap order)
    LOOP
      UPDATE vehicles SET current_state = 'staged_awaiting_service'::vehicle_state, last_state_change = p_sim_clock_now,
             config = jsonb_set(config, '{svc_step}', to_jsonb('need_deploy'::text)) WHERE id = v_rec.id;
      v_fasttracked := v_fasttracked + 1;
    END LOOP;
    IF v_fasttracked > 0 THEN
      PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'service_flow', p_event_type := 'twin.deploy_pressure_fasttrack',
        p_entity_type := 'depot', p_entity_id := p_depot_id,
        p_payload := jsonb_build_object('fasttracked', v_fasttracked, 'deployed', v_deployed, 'target', v_target, 'hour_cst', v_hour),
        p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    END IF;
  END IF;

  -- ───── STEP 2: admit waiting vehicles into lanes (capacity-gated, ordered) ─────
  SELECT COUNT(*) INTO v_in_wash FROM vehicles WHERE home_depot_id = p_depot_id AND current_state IN ('in_wash_bay','in_detail_bay');
  v_admitted := 0;
  FOR v_rec IN
    -- M1_need_gated_wash: admit ONLY vehicles that actually have wash/detail
    -- work outstanding. Previously any holding vehicle was admitted to fill capacity.
    -- BOOKING-AWARE (2026-08-02), same reasoning as the service cursor below: the wash
    -- lane also ignored the forward calendar and picked a bay by OFFSET n % 3. The need
    -- gate and the ordering expression are preserved EXACTLY; a booking-holder key is
    -- prepended, and the vehicle's own reserved bay is surfaced for the travel leg.
    SELECT q.id, q.config, q.booked_stall FROM (
      SELECT v.id, v.config,
             (SELECT b2.stall_id
                FROM ottoq_stall_bookings b2 JOIN stalls sb ON sb.id = b2.stall_id
               WHERE b2.sim_run_id = p_sim_run_id AND b2.vehicle_id = v.id
                 AND b2.state = 'held' AND b2.purpose IN ('wash','detail')
                 AND sb.depot_id = p_depot_id AND sb.stall_type = 'wash_bay'::stall_type
                 AND sb.status NOT IN ('maintenance','closed')
                 AND lower(b2.during) <= p_sim_clock_now AND upper(b2.during) > p_sim_clock_now
               ORDER BY lower(b2.during), b2.stall_id, b2.booking_id DESC /* 0129 */ LIMIT 1) AS booked_stall,
             CASE v_order WHEN 'soc_optimized' THEN v.current_soc WHEN 'priority_weighted' THEN -COALESCE((v.config->>'seed_idx')::numeric, 0) ELSE EXTRACT(EPOCH FROM v.last_state_change) END AS ord
        FROM vehicles v
       WHERE v.home_depot_id = p_depot_id AND v.current_state = 'charge_complete_holding'
         -- 0695: a car whose data transfer holds it on its charger goes to the wash after the transfer
         AND NOT ottoq.ottoq_uplink_transfer_holds(v.id, p_sim_run_id)
         AND (EXISTS (SELECT 1 FROM ottoq_visit_needs n, jsonb_array_elements(n.atoms) a
                       WHERE n.vehicle_id = v.id AND n.status IN ('open','in_progress') AND COALESCE(n.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
                         AND a->>'svc' IN ('exterior_wash','interior_deep_clean')
                         AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped')
                         -- 0816: a deep clean that waits for the car's post is not a reason to seat it
                         AND NOT (a->>'svc' = 'interior_deep_clean'
                                  AND public.ottoq_deep_clean_waits_for_post(p_sim_run_id, v.id)))
              OR public.ottoq_flag_wants_wash_bay(p_sim_run_id, v.config))   -- 0817
    ) q
     -- 0554 (G286): only a car whose bay is booked for now can be seated here. The rest are seated by OTTO-Q's
     -- needs card, in a bay free on the floor and on the calendar.
     WHERE q.booked_stall IS NOT NULL
     -- 0100: run-stable tiebreak; ord ties on same-tick last_state_change (heap below).
     ORDER BY (q.booked_stall IS NULL), q.ord, q.id
     -- wash_supervisor_pool: the 8-10 min exterior wash needs a supervisor as well
     -- as a free lane (founder spec: "a couple of wash bay supervisors").
     LIMIT GREATEST(0, LEAST(v_wash_cap, public.ottoq_wash_lane_staff_gate(p_sim_run_id, p_depot_id)) - v_in_wash)   -- 0746
  LOOP
    -- T3 RENDER CONTRACT: the drive to the wash building. Render-only; picks a
    -- door for the leg, claims nothing. Origin left NULL on purpose (it is NULL on
    -- every path into charge_complete_holding) so the emitter resolves it from leg history.
    BEGIN
      PERFORM ottoq_itin_travel_leg(p_sim_run_id, p_depot_id, v_rec.id, NULL,
        COALESCE(v_rec.booked_stall,
        (SELECT s.id FROM stalls s WHERE s.depot_id = p_depot_id
          AND s.stall_type = 'wash_bay'::stall_type
          ORDER BY (s.status IN ('maintenance','closed')), (s.current_vehicle_id IS NOT NULL), (EXISTS (SELECT 1 FROM ottoq_stall_bookings b3 WHERE b3.stall_id = s.id AND b3.sim_run_id = p_sim_run_id AND b3.state IN ('held','active','done') AND b3.during && tstzrange(p_sim_clock_now, p_sim_clock_now + make_interval(mins => GREATEST(v_wash_dur, v_detail_dur)::int), '[)'))), s.stall_code LIMIT 1)),
        p_sim_clock_now, 'taxi_to_wash', 'twin_service_flow');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'travel leg (wash): %', SQLERRM;
    END;
    -- 0048 REORDER: PHYSICAL TRUTH BEFORE THE STATE FLIP. This vehicle-state
    -- UPDATE used to run BEFORE the stall handoff below. That made
    -- trg_reassignment_guard (BEFORE UPDATE ON stalls) see the vehicle already
    -- in a protected in-bay state while it was still standing on its OLD stall,
    -- so the guard vetoed the release, silently restored the old pointer, and
    -- the very next place-statement violated idx_stalls_one_vehicle_per_stall
    -- and killed the whole tick (measured: cert arm 44252690, vehicle a6e9c009,
    -- charge_complete_holding on a wash bay, admitted to its booked service
    -- bay). Handoff first -- while the state is still a holding state the guard
    -- does not protect -- then the state write. Both statements byte-identical
    -- to the pre-image; only their order changed.

    IF v_rec.booked_stall IS NOT NULL
       AND NOT twin.ottoq_arm_refuse_move(v_rec.id, 'service_flow.bay_admit',
                                          v_rec.booked_stall, p_sim_run_id, p_sim_clock_now) THEN
      -- CLAIMABILITY IS CHECKED BEFORE THE RELEASE, not after. The original guard
      -- below defends the TARGET bay from a second vehicle, which is the opposite
      -- direction from idx_stalls_one_vehicle_per_stall -- that index is
      -- UNIQUE(current_vehicle_id), i.e. one STALL per VEHICLE. Both directions now
      -- hold: the bay cannot be stolen, and the car cannot be in two places.
      -- Hoisted ahead of the release so a bay we cannot claim never leaves the car
      -- standing in no stall at all.
      IF EXISTS (SELECT 1 FROM stalls s
                  WHERE s.id = v_rec.booked_stall
                    AND (s.current_vehicle_id IS NULL OR s.current_vehicle_id = v_rec.id)) THEN
        UPDATE stalls SET current_vehicle_id = NULL,
               status = CASE WHEN status = 'occupied' THEN 'available' ELSE status END
         WHERE current_vehicle_id = v_rec.id AND id <> v_rec.booked_stall;
        UPDATE stalls SET current_vehicle_id = v_rec.id, status = 'occupied'
         WHERE id = v_rec.booked_stall
           AND (current_vehicle_id IS NULL OR current_vehicle_id = v_rec.id);
        IF FOUND THEN
          UPDATE vehicles SET current_stall_id = v_rec.booked_stall WHERE id = v_rec.id;
        END IF;
      END IF;
    END IF;
    -- 0554 (G286): the bay state only for a car standing in its bay. The claim above fails when another car stands
    -- in the bay or the charge arm still holds this one; the car then stays as it is, and this tick's wash triage
    -- routes it.
    CONTINUE WHEN NOT EXISTS (SELECT 1 FROM vehicles vb
                               WHERE vb.id = v_rec.id AND vb.current_stall_id = v_rec.booked_stall);
    UPDATE vehicles
       SET current_state = (CASE WHEN (ottoq_visit_wants_detail(v_rec.id) OR public.ottoq_flag_wants_detail_seat(p_sim_run_id, v_rec.config) /* 0817 */) THEN 'in_detail_bay' ELSE 'in_wash_bay' END)::vehicle_state,
           last_state_change = p_sim_clock_now,
           config = jsonb_set(jsonb_set(config, '{svc_step}', to_jsonb('washing'::text)), '{service_ends_at}', to_jsonb((p_sim_clock_now +
               ((CASE WHEN (ottoq_visit_wants_detail(v_rec.id) OR public.ottoq_flag_wants_detail_seat(p_sim_run_id, v_rec.config) /* 0817 */)
                      THEN v_detail_dur * COALESCE(ottoq_twin_deal(p_sim_run_id, 'detail_time', v_rec.id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now), p_sim_clock_now, (p_sim_clock_now::date - DATE '2020-01-01'), 0), 1.0)
                      ELSE v_wash_dur * COALESCE(ottoq_twin_deal(p_sim_run_id, 'wash_time', v_rec.id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now), p_sim_clock_now, (p_sim_clock_now::date - DATE '2020-01-01'), 0), 1.0) END) || ' minutes')::interval)::text))
     WHERE id = v_rec.id;
    PERFORM ottoq_itin_leg_open(p_sim_run_id, p_depot_id, v_rec.id, p_sim_clock_now,
      CASE WHEN (ottoq_visit_wants_detail(v_rec.id) OR public.ottoq_flag_wants_detail_seat(p_sim_run_id, v_rec.config) /* 0817 */) THEN 'detail' ELSE 'wash' END,
      NULL, (SELECT (config->>'service_ends_at')::timestamptz FROM vehicles WHERE id = v_rec.id),
      jsonb_build_object('kind', 'distribution', 'corpus', 'service_ops', 'base_min', CASE WHEN (ottoq_visit_wants_detail(v_rec.id) OR public.ottoq_flag_wants_detail_seat(p_sim_run_id, v_rec.config) /* 0817 */) THEN v_detail_dur ELSE v_wash_dur END),
      'service_flow');
    v_admitted := v_admitted + 1;
  END LOOP;

  -- ══════ 0468 (G201): THE SERVICE LANE IS NEED-GATED, LIKE THE WASH LANE ABOVE ══════
  -- This cursor admitted any car whose step said need_service. The seeder's boot cohort and the readmit paths write
  -- that step without service-bay work, so 4 of 5 boot seats on 317d4331 were 40 minutes on the scarcest bay that
  -- credited nothing. A car with no outstanding service-bay atom (the bay's own credit rule, by
  -- service_cadence_policy.lane, the lane 0464's gate reads), no technician flag and no live service booking goes
  -- to the deploy gate below in this same pass. The gate asks for need_service only when service-bay work is open,
  -- so this cannot loop.
  UPDATE vehicles v
     SET config = jsonb_set(COALESCE(v.config, '{}'::jsonb), '{svc_step}', to_jsonb('need_deploy'::text))
   WHERE v.home_depot_id = p_depot_id AND v.current_state = 'staged_awaiting_service'
     AND v.config->>'svc_step' = 'need_service'
     -- a technician flag is its own reason to see the service bay: STEP 1 sends a flagged car here from the
     -- wash and detail bays on the flag alone, with no atom, and that path is kept as it is
     AND NOT public.ottoq_flag_needs_service(v.config)   -- 0556 (G289): but not the readiness gate's own flag
     -- 0845 (rule 9): nor a car that owes a tire job (0842), which may be on its needs card alone. It waits here for
     -- the needs card's seat, as a flagged car does. On need_deploy the gate below released it with the job open, and
     -- the departure recheck sent it back, every tick the service bays were busy.
     AND NOT public.ottoq_tire_job_owed(v.id, p_sim_clock_now)
     AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs n
                       CROSS JOIN LATERAL jsonb_array_elements(n.atoms) a
                       JOIN service_cadence_policy cp ON cp.svc = a->>'svc' AND cp.is_active AND cp.lane = 'service_bay'
                      WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id
                        AND n.status IN ('open','in_progress')
                        AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled','skipped'))
     AND NOT EXISTS (SELECT 1 FROM ottoq_stall_bookings b
                      WHERE b.sim_run_id = p_sim_run_id AND b.vehicle_id = v.id
                        AND b.state = 'held' AND b.purpose = 'service'
                        AND lower(b.during) <= p_sim_clock_now AND upper(b.during) > p_sim_clock_now);

  SELECT COUNT(*) INTO v_in_svc FROM vehicles WHERE home_depot_id = p_depot_id AND current_state = 'in_service_bay';
  -- BOOKING-AWARE ADMISSION (2026-08-02). This cursor was blind to the forward calendar:
  -- it ordered purely by last_state_change and sent the car to an ARBITRARY bay
  -- (OFFSET n % 2), so a vehicle holding a live reservation got no priority and was often
  -- not even routed to the bay it had been promised. Reservations then rotted to
  -- no_show_grace_elapsed (37.3% of bay bookings). It now surfaces the vehicle's own open
  -- booking and admits booking-holders FIRST. Capacity is still staff-gated byte-for-byte:
  -- this changes WHO gets the slot and WHICH bay, never HOW MANY.
  FOR v_rec IN
    SELECT * FROM (
      SELECT v.id,
             (SELECT b2.stall_id
                FROM ottoq_stall_bookings b2 JOIN stalls sb ON sb.id = b2.stall_id
               WHERE b2.sim_run_id = p_sim_run_id AND b2.vehicle_id = v.id
                 AND b2.state = 'held' AND b2.purpose = 'service'
                 AND sb.depot_id = p_depot_id AND sb.stall_type = 'service_bay'::stall_type
                 AND sb.status NOT IN ('maintenance','closed')
                 AND lower(b2.during) <= p_sim_clock_now AND upper(b2.during) > p_sim_clock_now
               ORDER BY lower(b2.during), b2.stall_id, b2.booking_id DESC /* 0129 */ LIMIT 1) AS booked_stall,
             v.last_state_change AS lsc
        FROM vehicles v
       WHERE v.home_depot_id = p_depot_id AND v.current_state = 'staged_awaiting_service'
         AND v.config->>'svc_step' = 'need_service'
    ) q
     -- 0554 (G286): only a car whose bay is booked for now can be seated here. The rest are seated by OTTO-Q's
     -- needs card, in a bay free on the floor and on the calendar.
     WHERE q.booked_stall IS NOT NULL
     -- 0100: run-stable tiebreak; lsc ties on same-tick transitions (heap below).
     ORDER BY (q.booked_stall IS NULL), q.lsc, q.id LIMIT GREATEST(0, v_svc_cap - v_in_svc)
  LOOP
    -- T3 RENDER CONTRACT: the drive to the service bays (OFFICE-01 complex, far west).
    -- Render-only; claims no bay. Capacity remains staff-gated exactly as before.
    BEGIN
      PERFORM ottoq_itin_travel_leg(p_sim_run_id, p_depot_id, v_rec.id, NULL,
        COALESCE(v_rec.booked_stall,
        (SELECT s.id FROM stalls s WHERE s.depot_id = p_depot_id
          AND s.stall_type = 'service_bay'::stall_type
          ORDER BY (s.status IN ('maintenance','closed')), (s.current_vehicle_id IS NOT NULL), (EXISTS (SELECT 1 FROM ottoq_stall_bookings b3 WHERE b3.stall_id = s.id AND b3.sim_run_id = p_sim_run_id AND b3.state IN ('held','active','done') AND b3.during && tstzrange(p_sim_clock_now, p_sim_clock_now + make_interval(mins => v_svc_dur::int), '[)'))), s.stall_code LIMIT 1)),
        p_sim_clock_now, 'taxi_to_service', 'twin_service_flow');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'travel leg (service): %', SQLERRM;
    END;
    -- 0048 REORDER: PHYSICAL TRUTH BEFORE THE STATE FLIP. This vehicle-state
    -- UPDATE used to run BEFORE the stall handoff below. That made
    -- trg_reassignment_guard (BEFORE UPDATE ON stalls) see the vehicle already
    -- in a protected in-bay state while it was still standing on its OLD stall,
    -- so the guard vetoed the release, silently restored the old pointer, and
    -- the very next place-statement violated idx_stalls_one_vehicle_per_stall
    -- and killed the whole tick (measured: cert arm 44252690, vehicle a6e9c009,
    -- charge_complete_holding on a wash bay, admitted to its booked service
    -- bay). Handoff first -- while the state is still a holding state the guard
    -- does not protect -- then the state write. Both statements byte-identical
    -- to the pre-image; only their order changed.

    -- HONOUR THE RESERVATION PHYSICALLY. Claiming the booked bay is what lets
    -- ottoq.ottoq_activate_present_bookings flip the row held -> active next tick -- the
    -- RUNTIME proof the reservation was kept rather than silently expired. Guarded so it
    -- can never steal a bay another vehicle is standing in, so it cannot double-book.
    IF v_rec.booked_stall IS NOT NULL
       AND NOT twin.ottoq_arm_refuse_move(v_rec.id, 'service_flow.bay_admit',
                                          v_rec.booked_stall, p_sim_run_id, p_sim_clock_now) THEN
      -- CLAIMABILITY IS CHECKED BEFORE THE RELEASE, not after. The original guard
      -- below defends the TARGET bay from a second vehicle, which is the opposite
      -- direction from idx_stalls_one_vehicle_per_stall -- that index is
      -- UNIQUE(current_vehicle_id), i.e. one STALL per VEHICLE. Both directions now
      -- hold: the bay cannot be stolen, and the car cannot be in two places.
      -- Hoisted ahead of the release so a bay we cannot claim never leaves the car
      -- standing in no stall at all.
      IF EXISTS (SELECT 1 FROM stalls s
                  WHERE s.id = v_rec.booked_stall
                    AND (s.current_vehicle_id IS NULL OR s.current_vehicle_id = v_rec.id)) THEN
        UPDATE stalls SET current_vehicle_id = NULL,
               status = CASE WHEN status = 'occupied' THEN 'available' ELSE status END
         WHERE current_vehicle_id = v_rec.id AND id <> v_rec.booked_stall;
        UPDATE stalls SET current_vehicle_id = v_rec.id, status = 'occupied'
         WHERE id = v_rec.booked_stall
           AND (current_vehicle_id IS NULL OR current_vehicle_id = v_rec.id);
        IF FOUND THEN
          UPDATE vehicles SET current_stall_id = v_rec.booked_stall WHERE id = v_rec.id;
        END IF;
      END IF;
    END IF;
    -- 0554 (G286): the bay state only for a car standing in its bay (see the wash lane).
    CONTINUE WHEN NOT EXISTS (SELECT 1 FROM vehicles vb
                               WHERE vb.id = v_rec.id AND vb.current_stall_id = v_rec.booked_stall);
    UPDATE vehicles SET current_state = 'in_service_bay'::vehicle_state, last_state_change = p_sim_clock_now,
           config = jsonb_set(jsonb_set(config, '{svc_step}', to_jsonb('servicing'::text)), '{service_ends_at}', to_jsonb((p_sim_clock_now + ((ottoq_sim_service_minutes(p_sim_run_id, 'maintenance_time', public.ottoq_service_bay_seat_base_min(p_sim_run_id, v_rec.id, NULL, 40)) * COALESCE(ottoq_twin_deal(p_sim_run_id, 'maintenance_time', v_rec.id::text || ':' || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now), p_sim_clock_now, (p_sim_clock_now::date - DATE '2020-01-01'), 0), 1.0)) || ' minutes')::interval)::text))
     WHERE id = v_rec.id;
    PERFORM ottoq_itin_leg_open(p_sim_run_id, p_depot_id, v_rec.id, p_sim_clock_now, 'service', NULL,
      (SELECT (config->>'service_ends_at')::timestamptz FROM vehicles WHERE id = v_rec.id),
      jsonb_build_object('kind', 'distribution', 'corpus', 'service_ops', 'base_min', v_svc_dur), 'service_flow');
  END LOOP;

  -- ═════ STEP 3: RELEASE TO DEPARTURE — READINESS GATE (2026-08-02) ═════
  -- DOCTRINE (full-service visit): a visit is ATOMIC. 'staged_for_departure' must mean
  -- "this vehicle would be dispatched if asked" — nothing weaker. Before this gate the
  -- transition was UNCONDITIONAL, so vehicles at 28-29% SoC were staged as READY.
  -- That is not merely cosmetic: 'staged_for_departure' is NOT in ottoq_decide_tick's
  -- charging cursor (which reads 'arrived_at_gate' and 'staged_awaiting_service'), so
  -- staging an undercharged car REMOVED IT FROM THE CHARGE QUEUE, while
  -- ottoq_plan_dispatch_tick(deploy_plan) would refuse it anyway (soc >= 80 + no open
  -- must-do work). Dead inventory that could never leave and could never be fixed.
  --
  -- THE GATE IS THE DISPATCHER'S OWN ADMISSION PREDICATE, MOVED ONE STEP EARLIER.
  -- It is therefore never stricter than what the dispatcher accepts, so it cannot
  -- create a new deadlock class:
  --     soc >= ready_soc   AND   no open must-do work left in this run's visit
  -- ready_soc comes from the NEEDS CARD (ottoq_vehicle_needs_card.min_ready_soc_pct),
  -- not a bare SoC literal, so it follows the per-vehicle need profile; it falls back
  -- to the deploy_floor_soc policy when the card has no row for the vehicle — a TOTAL
  -- function: a missing card must never block a vehicle. The card also supplies
  -- must_do_now / fits_window / minutes_to_deploy as EVIDENCE on the hold receipt.
  -- The card is read ONCE per call for the whole candidate set: the view materialises
  -- the entire fleet regardless of its WHERE clause (measured 192 ms for a
  -- single-vehicle probe), so a per-vehicle read would cost seconds per tick.
  --
  -- NOT AN ENERGY GATE. Vehicle-first doctrine is untouched — nothing is held back for
  -- price or grid reasons. This is READINESS only: the vehicle is not finished.
  --
  -- ESCAPE HATCHES — nothing sits unseen:
  --   0. policy deploy_ready_gate_enabled = 0  → gate off, pre-2026-08-02 behaviour.
  --   1. a held vehicle is ROUTED TO THE REMEDY, never parked: svc_step := 'need_charge'
  --      (ottoq_decide_tick's charge cursor consumes staged_awaiting_service on SoC
  --      alone — no atom required) or 'need_service' (STEP 2 above consumes it).
  --      Both consumers verified in live source. The loop closes: charge →
  --      charge_complete_holding → STEP 1.5/STEP 2 → need_deploy → re-gated.
  --   2. deploy_gate_patience_min (default 45 sim-min) → config.flagged_issue +
  --      flagged_issue_type='deploy_gate_stuck' so a technician sees it, counted in a
  --      WARNING summary event.
  --   3. deploy_gate_hard_cap_min (default 240 sim-min — longer than any bounded demo)
  --      → 0542 (CLAUDE.md rule 9): NOT released. The car stays held on its remedy, flagged
  --      deploy_gate_hard_cap, with one CRITICAL twin.deploy_gate_escalated event for a
  --      person. Hatch 3 used to release it with its needs open; no path does that now.
  -- Event budget: ONE summary event per call (plus one per rare override), not one per
  -- vehicle — event-write amplification is the known tick-cost driver.
  -- 0543 (CLAUDE.md rule 9): a car staged to leave that is not finished goes back to what it needs first, and a car
  -- waiting for a charger it no longer needs comes back to this gate.
  PERFORM twin.ottoq_sim_departure_recheck(p_sim_run_id, p_sim_clock_now, p_depot_id);
  v_gate_on      := COALESCE(ottoq_policy_get(p_sim_run_id,'deploy_ready_gate_enabled',1),1) > 0;
  v_patience_dep := COALESCE(ottoq_policy_get(p_sim_run_id,'deploy_gate_patience_min',45),45);
  v_hardcap      := COALESCE(ottoq_policy_get(p_sim_run_id,'deploy_gate_hard_cap_min',240),240);
  v_relcap       := GREATEST(1, CEIL(v_deploy_cap * COALESCE(p_tick_minutes, 30) / 30.0))::int;
  v_admitted := 0;

  SELECT COUNT(*) INTO v_ncand FROM vehicles v
   WHERE v.home_depot_id = p_depot_id AND v.current_state = 'staged_awaiting_service'
     AND v.config->>'svc_step' = 'need_deploy';

  IF v_ncand > 0 THEN
    FOR v_rec IN
      WITH cand AS (
        SELECT v.id, v.current_soc, v.config, v.last_state_change
          FROM vehicles v
         WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
           AND v.current_state = 'staged_awaiting_service'
           AND v.config->>'svc_step' = 'need_deploy'
      ), card AS (
        SELECT c.vehicle_id, c.min_ready_soc_pct, c.must_do_now, c.fits_window, c.minutes_to_deploy
          FROM ottoq_vehicle_needs_card c
         WHERE v_gate_on
      ), ev AS (
        SELECT cd.id, cd.current_soc, cd.config, cd.last_state_change,
               GREATEST(v_floor, COALESCE(k.min_ready_soc_pct, v_floor),
                        public.ottoq_effective_target_soc_at(cd.id, p_sim_clock_now) - 1) AS ready_soc,   /* 0543 */
               COALESCE(k.must_do_now, '{}'::text[])                     AS card_must,
               k.fits_window, k.minutes_to_deploy,
               -- IDENTICAL predicate to ottoq_plan_dispatch_tick(deploy_plan)
               EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                        WHERE vn.vehicle_id = cd.id AND vn.sim_run_id = p_sim_run_id
                          AND vn.status IN ('open','in_progress')
                          AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                                       WHERE a->>'svc' <> 'readiness_check'   /* 0543 (CLAUDE.md rule 9): every open service, as the dispatchers ask */
                                         AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled')))
                                                                          AS work_open
          FROM cand cd LEFT JOIN card k ON k.vehicle_id = cd.id
      )
      SELECT ev.*,
             ((NOT v_gate_on) OR (ev.current_soc >= ev.ready_soc AND NOT ev.work_open)) AS ready
        FROM ev
       ORDER BY (CASE WHEN (NOT v_gate_on) OR (ev.current_soc >= ev.ready_soc AND NOT ev.work_open) THEN 0 ELSE 1 END),
                ev.last_state_change, ev.id
    LOOP
      IF v_rec.ready THEN
        -- deploy_cap_per_minute: v_deploy_cap is calibrated as releases per 30-MINUTE
        -- tick; rescale to the real tick length so throughput cannot change with tick size.
        IF v_admitted < v_relcap THEN
          UPDATE vehicles SET current_state = 'staged_for_departure'::vehicle_state, last_state_change = p_sim_clock_now,
                 -- 0546 (G273): the release drops the flag this gate raised with its own stamp. A finished car
                 -- flagged "stuck" told every cockpit it needed a person, and the next bay exit sent it to the
                 -- service bay. A flag anything else raised is kept.
                 config = jsonb_set(config, '{svc_step}', to_jsonb('ready'::text)) - 'deploy_gate'
                          - (CASE WHEN config->>'flagged_issue_type' IN ('deploy_gate_stuck', 'deploy_gate_hard_cap')
                                  THEN ARRAY['flagged_issue', 'flagged_issue_type'] ELSE ARRAY[]::text[] END)
           WHERE id = v_rec.id;
          v_admitted := v_admitted + 1;
        END IF;   -- over cap: stays need_deploy, retried next tick (unchanged behaviour)
      ELSE
        DECLARE
          v_since TIMESTAMPTZ; v_reason TEXT; v_missing TEXT[]; v_held_min NUMERIC; v_remedy TEXT;
          v_open TEXT[]; v_open_svc_bay BOOLEAN; v_open_charge BOOLEAN;   -- 0464 (G196b)
        BEGIN
          /* 0447 (G182): a hold stamp is this run's or it is absent. An earlier run's stamp made a fresh hold
             read three weeks old and released the vehicle past the gate on its first tick. */
          v_since    := CASE WHEN (v_rec.config #>> '{deploy_gate,run}') = p_sim_run_id::text
                             -- 0545 (G269): from the later of the stamp and the car's last state change. A car that
                             -- went to its charger or bay and came back is timed from its return, not from its first
                             -- hold: time being served is not time held. The gate never moves last_state_change.
                             THEN GREATEST(COALESCE((v_rec.config #>> '{deploy_gate,held_since}')::timestamptz, p_sim_clock_now),
                                           COALESCE(v_rec.last_state_change, '-infinity'::timestamptz))
                             ELSE p_sim_clock_now END;
          v_held_min := GREATEST(0, EXTRACT(EPOCH FROM (p_sim_clock_now - v_since))/60.0);
          -- ══════ 0464 (G196b): THE REMEDY FOLLOWS THE WORK, AND `missing` NAMES IT ══════
          -- Any open must-do atom at a ready SoC used to mean need_service, and need_service admits to the
          -- SERVICE BAY only: 8 of 11 service-bay exits on 317d4331 credited nothing (a charge, detail and
          -- wash work). service_cadence_policy.lane already says what each bay can do. Service-bay work ->
          -- need_service; an open charge -> need_charge; anything else -> need_deploy, held here and re-read
          -- next tick (cabin, exterior and digital work runs in place; wash and detail are admitted from
          -- staging by the needs card), bounded as before by this gate's patience flag and hard cap.
          -- `missing` is the atoms that hold the gate; the card's list stays as card_must_do_now.
          SELECT COALESCE(array_agg(DISTINCT a->>'svc' ORDER BY a->>'svc'), ARRAY[]::text[]),
                 COALESCE(bool_or(cp.lane = 'service_bay'), false),
                 COALESCE(bool_or(a->>'svc' = 'charge'), false)
            INTO v_open, v_open_svc_bay, v_open_charge
            FROM ottoq_visit_needs vn
            CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
            LEFT JOIN service_cadence_policy cp ON cp.svc = a->>'svc' AND cp.is_active
           WHERE vn.vehicle_id = v_rec.id AND vn.sim_run_id = p_sim_run_id
             AND vn.status IN ('open','in_progress')
             AND a->>'svc' <> 'readiness_check'   /* 0543: the remedy follows every open service */
             AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled');
          v_reason   := CASE WHEN v_rec.current_soc < v_rec.ready_soc THEN 'soc_below_ready' ELSE 'must_do_work_open' END;
          v_remedy   := CASE WHEN v_rec.current_soc < v_rec.ready_soc THEN 'need_charge'
                             WHEN v_open_svc_bay                     THEN 'need_service'
                             WHEN v_open_charge                      THEN 'need_charge'
                             ELSE 'need_deploy' END;
          v_missing  := (CASE WHEN v_rec.current_soc < v_rec.ready_soc AND NOT ('charge' = ANY (v_open))
                              THEN ARRAY['charge'] ELSE ARRAY[]::text[] END) || v_open;

          IF v_held_min >= v_hardcap THEN
            -- 0542 (G265 (a), CLAUDE.md rule 9): hatch 3 no longer releases. Past the hard cap the car stays held on its
            -- remedy like any other hold, and the first tick past the cap escalates it to a person: one critical event,
            -- kept to one by `escalated_at` on this run's hold stamp. A car the depot cannot finish is a capacity or
            -- defect finding, never a reason to send it out with its needs open. v_override counts these cars now.
            v_override := v_override + 1;
            IF NOT ((v_rec.config #>> '{deploy_gate,run}') = p_sim_run_id::text
                    AND (v_rec.config #>> '{deploy_gate,escalated_at}') IS NOT NULL) THEN
              PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'deploy_ready_gate',
                p_event_type := 'twin.deploy_gate_escalated', p_entity_type := 'vehicle', p_entity_id := v_rec.id,
                p_payload := jsonb_build_object('held_min', round(v_held_min,1), 'hard_cap_min', v_hardcap,
                  'reason', v_reason, 'remedy', v_remedy, 'soc', v_rec.current_soc, 'ready_soc', v_rec.ready_soc,
                  'missing', to_jsonb(v_missing),
                  'note', 'held past the hard cap with its needs open: a person must look. The car is not released (CLAUDE.md rule 9)'),
                p_severity := 'critical', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
            END IF;
          END IF;
          UPDATE vehicles
             SET config = jsonb_set(config, '{svc_step}', to_jsonb(v_remedy))
                        || jsonb_build_object('deploy_gate', jsonb_build_object(
                             'held_since', v_since, 'run', p_sim_run_id, 'held_min', round(v_held_min,1),   /* 0447 */
                             'reason', v_reason, 'remedy', v_remedy,
                             'soc', v_rec.current_soc, 'ready_soc', v_rec.ready_soc,
                             'missing', to_jsonb(v_missing),
                             'card_must_do_now', to_jsonb(COALESCE(v_rec.card_must, ARRAY[]::text[])),
                             'fits_window', v_rec.fits_window,
                             'minutes_to_deploy', v_rec.minutes_to_deploy)
                           || CASE WHEN v_held_min >= v_hardcap   /* 0542 */
                                   THEN jsonb_build_object('escalated_at',
                                          COALESCE(CASE WHEN (v_rec.config #>> '{deploy_gate,run}') = p_sim_run_id::text
                                                        THEN v_rec.config #> '{deploy_gate,escalated_at}' END,
                                                   to_jsonb(p_sim_clock_now)))
                                   ELSE '{}'::jsonb END)
                        || CASE WHEN v_held_min >= v_hardcap
                                THEN jsonb_build_object('flagged_issue', true,
                                                        'flagged_issue_type', 'deploy_gate_hard_cap')
                                WHEN v_held_min >= v_patience_dep
                                THEN jsonb_build_object('flagged_issue', true,
                                                        'flagged_issue_type', 'deploy_gate_stuck')
                                ELSE '{}'::jsonb END
           WHERE id = v_rec.id;   -- last_state_change deliberately UNTOUCHED (queue order + patience metric)
          v_held := v_held + 1;
          IF v_held_min >= v_patience_dep THEN v_esc_gate := v_esc_gate + 1; END IF;
        END;
      END IF;
    END LOOP;

    IF v_held > 0 OR v_override > 0 THEN
      PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'deploy_ready_gate',
        p_event_type := 'twin.deploy_gate_summary', p_entity_type := 'depot', p_entity_id := p_depot_id,
        p_payload := jsonb_build_object('candidates', v_ncand, 'released', v_admitted,
          'held', v_held, 'escalated', v_esc_gate, 'held_past_hard_cap', v_override,
          'floor', v_floor, 'patience_min', v_patience_dep, 'hard_cap_min', v_hardcap,
          'gate_enabled', v_gate_on),
        p_severity := CASE WHEN v_override > 0 THEN 'critical'
                           WHEN v_esc_gate > 0 THEN 'warning' ELSE 'info' END,
        p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    END IF;
  END IF;

  -- 0546 (G274, CLAUDE.md rule 9): a car held on its remedy (a charger or the service bay) past the hard cap is
  -- escalated to a person as a car held at the gate is: one critical twin.deploy_gate_escalated per wait, stamped
  -- remedy_wait {run, since}. The gate judges only need_deploy cars, so a car could wait all day for a charger with no
  -- one told. The car is not moved or released: its wait is a capacity finding.
  -- 0551 (G282, G279): every car the charge cursor reads is waiting for a charger, at the gate as well as in staging, and a
  -- charge wait is read on the cursor's clock (public.ottoq_charge_wait_min), so a fault or a move does not restart it.
  -- One escalation per episode: remedy_wait.since is the episode's start (public.ottoq_charge_wait_since). A wait for the
  -- service bay is timed as before, from the car's last state change.
  DECLARE v_w RECORD; v_w_missing TEXT[];
  BEGIN
    FOR v_w IN
      SELECT q.* FROM (
        SELECT v.id, v.current_soc, v.config, v.current_state::text AS state,
               CASE WHEN v.current_state = 'arrived_at_gate' THEN 'need_charge' ELSE v.config->>'svc_step' END AS step,
               CASE WHEN v.current_state = 'arrived_at_gate' OR v.config->>'svc_step' = 'need_charge'
                    THEN public.ottoq_charge_wait_min(v.config, v.last_state_change, p_sim_clock_now, p_sim_run_id)
                    ELSE GREATEST(EXTRACT(EPOCH FROM (p_sim_clock_now - v.last_state_change)) / 60.0, 0) END AS wait_min,
               CASE WHEN v.current_state = 'arrived_at_gate' OR v.config->>'svc_step' = 'need_charge'
                    THEN public.ottoq_charge_wait_since(v.config, v.last_state_change, p_sim_run_id)
                    ELSE v.last_state_change END AS since
          FROM vehicles v
         WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
           AND ((v.current_state = 'staged_awaiting_service' AND v.config->>'svc_step' IN ('need_charge', 'need_service'))
                OR (v.current_state = 'arrived_at_gate'
                    AND v.current_soc < COALESCE((SELECT vn.target_soc FROM ottoq_visit_needs vn
                                                   WHERE vn.vehicle_id = v.id AND vn.status IN ('open','in_progress')
                                                     AND vn.sim_run_id = p_sim_run_id
                                                   ORDER BY vn.created_at DESC, vn.visit_key DESC LIMIT 1),
                                                 public.ottoq_default_target_soc()) - 1))
      ) q
       WHERE q.wait_min >= v_hardcap
         AND NOT (COALESCE(q.config #>> '{remedy_wait,run}', '') = p_sim_run_id::text
                  AND (q.config #>> '{remedy_wait,since}')::timestamptz IS NOT DISTINCT FROM q.since)
       ORDER BY q.since, q.id
    LOOP
      SELECT COALESCE(array_agg(DISTINCT a->>'svc' ORDER BY a->>'svc'), ARRAY[]::text[]) INTO v_w_missing
        FROM ottoq_visit_needs vn CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
       WHERE vn.vehicle_id = v_w.id AND vn.sim_run_id = p_sim_run_id AND vn.status IN ('open','in_progress')
         AND a->>'svc' <> 'readiness_check' AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled');
      IF v_w.step = 'need_charge' AND NOT ('charge' = ANY (v_w_missing)) THEN
        v_w_missing := ARRAY['charge'] || v_w_missing;
      END IF;
      PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'deploy_ready_gate',
        p_event_type := 'twin.deploy_gate_escalated', p_entity_type := 'vehicle', p_entity_id := v_w.id,
        p_payload := jsonb_build_object('held_min', round(v_w.wait_min, 1), 'hard_cap_min', v_hardcap,
          'reason', CASE WHEN v_w.step = 'need_charge' THEN 'waiting_for_a_charger' ELSE 'waiting_for_the_service_bay' END,
          'remedy', v_w.step, 'soc', v_w.current_soc, 'missing', to_jsonb(v_w_missing),
          'at', CASE WHEN v_w.state = 'arrived_at_gate' THEN 'gate' ELSE 'staging' END, 'waiting_since', v_w.since,
          'note', 'waited past the hard cap for its remedy: a person must look. The car is not released (CLAUDE.md rule 9)'),
        p_severity := 'critical', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
      UPDATE vehicles
         SET config = COALESCE(config, '{}'::jsonb) || jsonb_build_object('remedy_wait', jsonb_build_object(
               'run', p_sim_run_id, 'since', v_w.since, 'escalated_at', p_sim_clock_now))
       WHERE id = v_w.id;   -- last_state_change deliberately UNTOUCHED
    END LOOP;
  END;

  -- overflow now counts need_charge too: a vehicle held by the readiness gate is still
  -- waiting in staging and must not vanish from the queue telemetry.
  SELECT COUNT(*) INTO v_overflow FROM vehicles WHERE home_depot_id = p_depot_id AND current_state = 'staged_awaiting_service' AND config->>'svc_step' IN ('need_service','need_deploy','need_charge');
  IF v_overflow > 0 THEN
    DECLARE v_patience NUMERIC := GREATEST(1, 10 + ottoq_apply_profile(p_sim_run_id, 'queue_patience', 0, 0)); v_escalated INT;
    BEGIN
      SELECT COUNT(*) INTO v_escalated FROM vehicles WHERE home_depot_id = p_depot_id AND current_state = 'staged_awaiting_service'
         AND config->>'svc_step' IN ('need_service','need_deploy','need_charge') AND EXTRACT(EPOCH FROM (p_sim_clock_now - last_state_change))/60.0 > v_patience;
      PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'service_flow', p_event_type := 'twin.staging_overflow',
        p_entity_type := 'depot', p_entity_id := p_depot_id,
        p_payload := jsonb_build_object('overflow', v_overflow, 'escalated', v_escalated, 'patience_min', ROUND(v_patience,1), 'wash_cap', v_wash_cap, 'svc_cap', v_svc_cap, 'deploy_cap', v_deploy_cap, 'gate_held', v_held),
        p_severity := CASE WHEN v_escalated > 0 THEN 'warning' ELSE 'info' END, p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    END;
  END IF;

  out_washing   := (SELECT COUNT(*) FROM vehicles WHERE home_depot_id=p_depot_id AND current_state IN ('in_wash_bay','in_detail_bay'));
  out_servicing := (SELECT COUNT(*) FROM vehicles WHERE home_depot_id=p_depot_id AND current_state='in_service_bay');
  out_staged    := (SELECT COUNT(*) FROM vehicles WHERE home_depot_id=p_depot_id AND current_state='staged_awaiting_service');
  out_ready     := (SELECT COUNT(*) FROM vehicles WHERE home_depot_id=p_depot_id AND current_state='staged_for_departure');
  out_overflow  := v_overflow;
  RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_visit_atoms(p_sim_run_id uuid, p_clock timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_depot uuid; v_seed bigint; v_rec RECORD; v_new jsonb; v_a jsonb; v_b jsonb;
  v_changed boolean; v_total int := 0;
  v_triage_done boolean; v_conf numeric; v_roll numeric; v_verdict text;
  v_escalations jsonb; v_tick bigint; v_feed_sim boolean := true;
  v_arm_every boolean := false;   -- 0764: stall_cabin_robot at 2, the arm cleans every car that charges on its post
  v_deep_arm boolean := false;    -- 0815: cabin_robot_deep_clean, the arm does the interior deep clean
BEGIN
  SELECT depot_id, COALESCE(random_seed,42), tick_count INTO v_depot, v_seed, v_tick
    FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF v_depot IS NULL THEN RETURN 0; END IF;
  SELECT COALESCE(d.feed_mode,'sim')='sim' INTO v_feed_sim FROM depots d WHERE d.id = v_depot;
  v_feed_sim := COALESCE(v_feed_sim, true);
  v_arm_every := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'stall_cabin_robot', 0), 0) >= 2;   -- 0764
  v_deep_arm := COALESCE(public.ottoq_policy_get(p_sim_run_id, 'cabin_robot_deep_clean', 0), 0) >= 1;   -- 0815

  -- 0798 (G516): the arm's routine clean of a car no longer on the routine's post is cancelled now, whatever its
  -- planned end, before the starter runs, so 0767's starter can begin it at the car's current post in this same pass.
  -- As 0764's completion branch cancels it: the interruption recorded with the post, its leg skipped, nothing credited.
  IF v_feed_sim AND v_arm_every THEN
    FOR v_rec IN
      SELECT vn.visit_id, vn.atoms, v.current_stall_id
        FROM ottoq_visit_needs vn JOIN vehicles v ON v.id = vn.vehicle_id
       WHERE vn.depot_id = v_depot AND vn.status IN ('open','in_progress')
         AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
             = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                      WHERE a->>'status' = 'in_progress' AND a->>'performed_by' = 'stall_cabin_robot'
                        AND COALESCE((a->>'arm_routine')::boolean, false) AND a->>'robot_stall_id' IS NOT NULL
                        AND v.current_stall_id::text IS DISTINCT FROM a->>'robot_stall_id')
       ORDER BY vn.vehicle_id
    LOOP
      v_new := '[]'::jsonb;
      FOR v_a IN SELECT x.e FROM jsonb_array_elements(v_rec.atoms) WITH ORDINALITY AS x(e, o) ORDER BY x.o LOOP
        IF v_a->>'status' = 'in_progress' AND v_a->>'performed_by' = 'stall_cabin_robot'
           AND COALESCE((v_a->>'arm_routine')::boolean, false) AND v_a->>'robot_stall_id' IS NOT NULL
           AND v_rec.current_stall_id::text IS DISTINCT FROM v_a->>'robot_stall_id' THEN
          v_a := v_a || jsonb_build_object('status', 'cancelled',
                   'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                       'at', p_clock, 'reason', 'left_the_cabin_robot',
                       'started_at', v_a->'started_at', 'stall_id', v_a->'robot_stall_id')));
          UPDATE ottoq_itinerary_legs SET status = 'skipped', actual_end_sim = p_clock
           WHERE leg_id = (v_a->>'robot_leg_id')::uuid AND status IN ('planned', 'active');
        END IF;
        v_new := v_new || jsonb_build_array(v_a);
      END LOOP;
      UPDATE ottoq_visit_needs SET atoms = v_new WHERE visit_id = v_rec.visit_id;
    END LOOP;
  END IF;

  -- 0839: an arm routine cut short whose car is not charging again is owed: it goes back on the visit as a needed
  -- tidy here, after the cancel above and before the starter, so the car is cleaned before it leaves
  IF v_feed_sim AND v_arm_every THEN
    PERFORM public.ottoq_reopen_cut_short_arm_cleans(p_sim_run_id, p_clock);
  END IF;

  -- 0816: the arm's deep program (0815), and the tidy it covers, of a car no longer on the program's post goes back
  -- to pending now, whatever its planned end, before the starter runs, so the starter can give it to the arm of the
  -- car's current post in this same pass. It is written as the completion loop writes it at the planned end: the
  -- interruption recorded with the post, the detail leg back to planned, nothing credited.
  IF v_feed_sim AND v_deep_arm THEN
    FOR v_rec IN
      SELECT vn.visit_id, vn.atoms, v.current_stall_id
        FROM ottoq_visit_needs vn JOIN vehicles v ON v.id = vn.vehicle_id
       WHERE vn.depot_id = v_depot AND vn.status IN ('open','in_progress')
         AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
             = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                      WHERE a->>'status' = 'in_progress' AND a->>'performed_by' = 'stall_cabin_robot'
                        AND (COALESCE((a->>'deep_program')::boolean, false) OR COALESCE((a->>'with_deep_clean')::boolean, false))
                        AND a->>'robot_stall_id' IS NOT NULL
                        AND v.current_stall_id::text IS DISTINCT FROM a->>'robot_stall_id')
       ORDER BY vn.vehicle_id
    LOOP
      v_new := '[]'::jsonb;
      FOR v_a IN SELECT x.e FROM jsonb_array_elements(v_rec.atoms) WITH ORDINALITY AS x(e, o) ORDER BY x.o LOOP
        IF v_a->>'status' = 'in_progress' AND v_a->>'performed_by' = 'stall_cabin_robot'
           AND (COALESCE((v_a->>'deep_program')::boolean, false) OR COALESCE((v_a->>'with_deep_clean')::boolean, false))
           AND v_a->>'robot_stall_id' IS NOT NULL
           AND v_rec.current_stall_id::text IS DISTINCT FROM v_a->>'robot_stall_id' THEN
          IF v_a->>'robot_leg_id' IS NOT NULL THEN
            UPDATE ottoq_itinerary_legs SET status = 'planned', actual_start_sim = NULL, to_stall_id = NULL
             WHERE leg_id = (v_a->>'robot_leg_id')::uuid AND status = 'active';
          END IF;
          v_a := (v_a - 'started_at' - 'ends_at' - 'performed_by' - 'robot_stall_id' - 'robot_cycle_min'
                      - 'robot_leg_id' - 'deep_program' - 'with_deep_clean')
                 || jsonb_build_object('status', 'pending',
                      'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                          'at', p_clock, 'reason', 'left_the_cabin_robot',
                          'started_at', v_a->'started_at', 'stall_id', v_a->'robot_stall_id')));
        END IF;
        v_new := v_new || jsonb_build_array(v_a);
      END LOOP;
      UPDATE ottoq_visit_needs SET atoms = v_new WHERE visit_id = v_rec.visit_id;
    END LOOP;
  END IF;

  FOR v_rec IN
    SELECT vn.vehicle_id
      FROM ottoq_visit_needs vn JOIN vehicles v ON v.id = vn.vehicle_id
     WHERE vn.depot_id = v_depot AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
       AND v.current_state IN ('charging_dcfc','charging_l2','charge_complete_holding',
                               'staged_awaiting_service','staged_for_departure','arrived_at_gate')
       -- M3_cabin_at_charger: cabin work (interior tidy) is performed BY A
       -- TECHNICIAN AT THE CHARGER during the session, so it may only start while the
       -- vehicle is plugged in. Previously it could start in any of six states —
       -- including at the gate and while staged for departure — which is why only 5.8%
       -- of interior cleans actually overlapped a charge. charge_complete_holding is
       -- kept ONLY as a catch-up: without it a vehicle whose charge finished before the
       -- tech arrived would never be cleaned and SLA.004 would block its deploy forever.
       AND (EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                    WHERE COALESCE(a->>'status','pending') = 'pending'
                      AND a->>'svc' <> 'readiness_check'
                      AND ( (a->>'concurrency' = 'cabin'
                               AND v.current_state IN ('charging_dcfc','charging_l2',
                                                       'charge_complete_holding',
                                                       -- 0385: the second catch-up. The
                                                       -- comment above added
                                                       -- charge_complete_holding for
                                                       -- exactly this failure and stopped
                                                       -- one state short.
                                                       'staged_for_departure'))
                         -- 0526 (G251): a visit with no charge left to do has no charger to wait for. Its car, parked
                         -- for its bay work, has its cabin work done where it stands, by a technician (the starter's
                         -- hold binds only a charging visit, and its sensors only a car on a charger). Without this the
                         -- work waited for the deploy gate's 240-minute escape hatch.
                         OR (a->>'concurrency' = 'cabin' AND v.current_state = 'staged_awaiting_service'
                             AND v.current_stall_id IS NOT NULL
                             AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) c
                                              WHERE c->>'svc' = 'charge'
                                                AND COALESCE(c->>'status','pending') NOT IN ('done','cancelled')))
                         OR (a->>'concurrency' IN ('exterior','digital')
                             -- 0695: a data transfer waits for its car to stand on an uplink stall, and until then
                             -- takes none of this pass's thirty places
                             AND NOT (COALESCE((a->>'needs_uplink')::boolean, false)
                                      AND NOT EXISTS (SELECT 1 FROM stalls su
                                                       WHERE su.id = v.current_stall_id
                                                         AND su.stall_type::text IN ('dcfc','l2','service_bay')))) ))
            -- 0815: a car charging on a fast-charger post with an interior deep clean to do and its arm free, so
            -- the starter can give the clean to the post's arm
            -- 0817: a car on its cabin stop, standing on the post it was sent to
            OR (v_deep_arm AND v.current_state = 'charge_complete_holding'
                AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) cs
                             WHERE cs->>'svc' = 'interior_deep_clean' AND COALESCE(cs->>'status','pending') = 'pending'
                               AND cs->>'cabin_stop_stall_id' = v.current_stall_id::text))
            OR (v_deep_arm AND v.current_state = 'charging_dcfc'
                AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) dc
                             WHERE dc->>'svc' = 'interior_deep_clean' AND COALESCE(dc->>'status','pending') = 'pending'
                               AND NOT COALESCE((dc->>'confirm_required')::boolean, false))
                AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) db
                                 WHERE db->>'status' = 'in_progress' AND db->>'performed_by' = 'stall_cabin_robot')
                AND EXISTS (SELECT 1 FROM stalls sdc
                             WHERE sdc.id = v.current_stall_id AND sdc.stall_type::text = 'dcfc'))
            -- 0764: with stall_cabin_robot at 2, a car charging on a fast-charger post whose visit has no interior
            -- tidy to do, under way or done, and no routine decided, so the starter can have the post's arm clean it
            OR (v_arm_every AND v.current_state = 'charging_dcfc'
                AND (NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'arm_routine')
                     -- 0767 (G486): or a routine the arm began whose car left the post before the arm was home (the
                     -- 0764 branch below cancels it), so the starter decides it again at the car's next post
                     OR (vn.meta -> 'arm_routine' ->> 'outcome' = 'cleaned'
                         AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) r
                                      WHERE r->>'svc' = 'interior_tidy' AND COALESCE((r->>'arm_routine')::boolean, false)
                                        AND r->>'status' = 'cancelled' AND r ? 'interrupted')))
                AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) t
                                 WHERE t->>'svc' = 'interior_tidy'
                                   AND COALESCE(t->>'status', 'pending') IN ('pending', 'in_progress', 'done'))
                AND EXISTS (SELECT 1 FROM stalls sd
                             WHERE sd.id = v.current_stall_id AND sd.stall_type::text = 'dcfc'))
            -- 0828: or a car cleaned AFTER its charge (0827) that stands on its post under its demate tether with
            -- the arm's decision still to take: the starter is asked for it, where before only a charging car was
            OR public.ottoq_awaits_arm_after_charge(v.id))
     ORDER BY (vn.urgency = 'immediate_dispatch') DESC,
              (v.current_state IN ('charging_dcfc','charging_l2')) DESC,
              v.last_state_change ASC,
              vn.vehicle_id   /* 0108: run-stable tail; same-tick transitions tie */
     LIMIT 30
  LOOP
    PERFORM ottoq_start_concurrent_atoms(v_rec.vehicle_id, p_clock);
  END LOOP;

  FOR v_rec IN
    SELECT vn.visit_id, vn.vehicle_id, vn.atoms, v.current_state, v.current_stall_id,   /* 0519 */
           COALESCE(v.config->>'svc_step','ready') AS svc_step   /* 0437 */
      FROM ottoq_visit_needs vn JOIN vehicles v ON v.id = vn.vehicle_id
     WHERE vn.depot_id = v_depot AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
       AND (EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                    WHERE a->>'status' = 'in_progress' AND (a->>'ends_at')::timestamptz <= p_clock)
         OR ((v.current_state = 'staged_for_departure'
              /* 0437: the dispatcher's second door, by its own predicate */
              OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step','ready') IN ('ready')))
             AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                          WHERE a->>'svc' = 'readiness_check' AND COALESCE(a->>'status','pending') = 'pending')))
     ORDER BY vn.vehicle_id   /* 0054: run-stable cursor order */
  LOOP
    v_new := '[]'::jsonb; v_changed := false; v_triage_done := false; v_escalations := '[]'::jsonb;
    FOR v_a IN SELECT * FROM jsonb_array_elements(v_rec.atoms) LOOP
      IF v_feed_sim AND v_a->>'status' = 'in_progress' AND (v_a->>'ends_at')::timestamptz <= p_clock
         AND v_a->>'performed_by' = 'stall_uplink' AND v_a->>'uplink_stall_id' IS NOT NULL
         AND v_rec.current_stall_id IS DISTINCT FROM (v_a->>'uplink_stall_id')::uuid THEN
        -- 0695: a data transfer runs over its stall's wired uplink. This car left that stall before the minutes ran out
        -- (only a path the transfer's hold does not cover moves it), so the data did not all come off: back to pending
        -- for its next uplink stall, the interruption recorded and nothing credited, as 0519 does for the sensors.
        v_a := (v_a - 'started_at' - 'ends_at' - 'performed_by' - 'uplink_stall_id')
               || jsonb_build_object('status', 'pending',
                    'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                        'at', p_clock, 'reason', 'left_the_uplink',
                        'started_at', v_a->'started_at', 'stall_id', v_a->'uplink_stall_id')));
        v_changed := true;
      ELSIF v_feed_sim AND v_a->>'status' = 'in_progress' AND (v_a->>'ends_at')::timestamptz <= p_clock
         AND v_a->>'performed_by' = 'stall_cabin_robot' AND v_a->>'robot_stall_id' IS NOT NULL
         AND COALESCE((v_a->>'arm_routine')::boolean, false)
         AND v_rec.current_stall_id::text IS DISTINCT FROM v_a->>'robot_stall_id' THEN
        -- 0764: the arm's routine clean of a car that left the post before the cycle ended (a charger fault, an
        -- emergency). It was not a need, so it is cancelled rather than sent to a technician: its leg skipped, the
        -- interruption recorded, nothing credited.
        v_a := v_a || jsonb_build_object('status', 'cancelled',
                 'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                     'at', p_clock, 'reason', 'left_the_cabin_robot',
                     'started_at', v_a->'started_at', 'stall_id', v_a->'robot_stall_id')));
        UPDATE ottoq_itinerary_legs SET status = 'skipped', actual_end_sim = p_clock
         WHERE leg_id = (v_a->>'robot_leg_id')::uuid AND status IN ('planned', 'active');
        v_changed := true;
      ELSIF v_feed_sim AND v_a->>'status' = 'in_progress' AND (v_a->>'ends_at')::timestamptz <= p_clock
         AND v_a->>'performed_by' = 'stall_cabin_robot' AND v_a->>'robot_stall_id' IS NOT NULL
         AND v_rec.current_stall_id::text IS DISTINCT FROM v_a->>'robot_stall_id' THEN
        -- 0758: a fast-charger stall's cleaning arm cleans only the car on its stall. This car left it before the arm's
        -- cycle ran out (only a path the hold does not cover moves it: a charger fault, an emergency), so the cabin was
        -- not cleaned: back to pending, for a technician or another stall's arm, the interruption recorded and nothing
        -- credited, as 0519 does for the charger's sensors.
        -- 0815: the deep program's leg goes back to planned, for the next post's arm or the detail seat
        IF v_a->>'robot_leg_id' IS NOT NULL THEN
          UPDATE ottoq_itinerary_legs SET status = 'planned', actual_start_sim = NULL, to_stall_id = NULL
           WHERE leg_id = (v_a->>'robot_leg_id')::uuid AND status = 'active';
        END IF;
        v_a := (v_a - 'started_at' - 'ends_at' - 'performed_by' - 'robot_stall_id' - 'robot_cycle_min'
                    - 'robot_leg_id' - 'deep_program' - 'with_deep_clean')
               || jsonb_build_object('status', 'pending',
                    'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                        'at', p_clock, 'reason', 'left_the_cabin_robot',
                        'started_at', v_a->'started_at', 'stall_id', v_a->'robot_stall_id')));
        v_changed := true;
      ELSIF v_feed_sim AND v_a->>'status' = 'in_progress' AND (v_a->>'ends_at')::timestamptz <= p_clock
         AND v_a->>'performed_by' = 'charger_sensors' AND v_a->>'sensor_stall_id' IS NOT NULL
         AND v_rec.current_stall_id IS DISTINCT FROM (v_a->>'sensor_stall_id')::uuid THEN
        -- 0519 (G245): the charger's sensors see only a car on their stall. This car left it (a charge cut by a fault
        -- sends it to staging or another charger) before the work's minutes ran out, so the work was not done: it
        -- goes back to pending, the interruption recorded, and nothing is credited, closed or probed for it.
        v_a := (v_a - 'started_at' - 'ends_at' - 'performed_by' - 'sensor_stall_id')
               || jsonb_build_object('status', 'pending',
                    'interrupted', COALESCE(v_a->'interrupted', '[]'::jsonb) || jsonb_build_array(jsonb_build_object(
                        'at', p_clock, 'reason', 'left_the_charger',
                        'started_at', v_a->'started_at', 'stall_id', v_a->'sensor_stall_id')));
        v_changed := true;
      ELSIF v_feed_sim AND v_a->>'status' = 'in_progress' AND (v_a->>'ends_at')::timestamptz <= p_clock THEN
        v_a := v_a || jsonb_build_object('status','done','done_at', v_a->'ends_at');
        v_changed := true; v_total := v_total + 1;
        -- N2/M4c: close the matching flow-contract leg with real times
        IF (COALESCE((v_a->>'arm_routine')::boolean, false) OR COALESCE((v_a->>'deep_program')::boolean, false))   -- 0815
           AND v_a->>'robot_leg_id' IS NOT NULL THEN
          -- 0764: the arm's routine clean closes its own leg, by its id, with real times, as ottoq_close_atom_leg would
          UPDATE ottoq_itinerary_legs
             SET status = 'done', to_stall_id = COALESCE(to_stall_id, v_rec.current_stall_id),
                 actual_start_sim = COALESCE(actual_start_sim, (v_a->>'started_at')::timestamptz),
                 actual_end_sim = (v_a->>'ends_at')::timestamptz,
                 deviation_s = CASE WHEN planned_end_sim IS NULL THEN NULL
                                    ELSE EXTRACT(EPOCH FROM ((v_a->>'ends_at')::timestamptz - planned_end_sim))::int END
           WHERE leg_id = (v_a->>'robot_leg_id')::uuid AND status IN ('planned', 'active');
        ELSE
        PERFORM ottoq_close_atom_leg(p_sim_run_id, v_rec.vehicle_id, v_a->>'svc',
                (v_a->>'started_at')::timestamptz, (v_a->>'ends_at')::timestamptz);
        END IF;

        -- ══════════ 0005: CREDIT THE LEDGER THE DEPOT ACTUALLY READS ══════════
        -- This is the line whose absence meant 90 inspections, 26 cabin tidies, 5 sensor
        -- cleans and 5 item retrievals in run 909 moved nothing at all. Shared function,
        -- shared with the real-telemetry seam -- see §3 header. Fully qualified so
        -- search_path can never resolve it somewhere else. Own handler: a ledger failure
        -- must never unwind the atom close, the leg close, or the tick.
        BEGIN
          PERFORM public.ottoq_wear_mark_serviced(
                    v_rec.vehicle_id, p_sim_run_id, v_a->>'svc',
                    COALESCE((v_a->>'ends_at')::timestamptz, p_clock));
        EXCEPTION WHEN OTHERS THEN
          RAISE WARNING 'ottoq_sim_advance_visit_atoms: need-ledger credit FAILED SAFELY vehicle=% svc=% %: %',
            v_rec.vehicle_id, v_a->>'svc', SQLSTATE, SQLERRM;
        END;

        -- 0422: PROBE task_completion -- the one unprobed context the engine actually performs.
        -- 0418 built and proved this probe and left it unwired because `rules` is one of the fourteen
        -- determinism atoms. This is that line. Own handler, exactly like the ledger credit above: a
        -- shield READ must never unwind the atom close. ottoq_shield_probe does not block -- it returns
        -- would_block and leaves enforcement to its caller, and this caller enforces nothing.
        BEGIN
          PERFORM public.ottoq_probe_task_completion(
                    p_sim_run_id, v_depot, v_rec.vehicle_id, v_a->>'svc',
                    (v_a->>'started_at')::timestamptz,
                    COALESCE((v_a->>'ends_at')::timestamptz, p_clock));
        EXCEPTION WHEN OTHERS THEN
          RAISE WARNING 'ottoq_sim_advance_visit_atoms: task_completion probe FAILED SAFELY vehicle=% svc=% %: %',
            v_rec.vehicle_id, v_a->>'svc', SQLSTATE, SQLERRM;
        END;

        IF v_a->>'svc' = 'triage_check' THEN v_triage_done := true; END IF;
        IF COALESCE((v_a->>'requires_tech_greenlight')::boolean,false) THEN
          INSERT INTO ottoq_ops_approvals (approval_type, vehicle_id, visit_id, sim_run_id, depot_id,
                 payload, requested_at, decide_after, expires_at, priority)
          SELECT 'tech_greenlight', v_rec.vehicle_id, v_rec.visit_id, p_sim_run_id, v_depot,
                 jsonb_build_object('svc', v_a->>'svc', 'est_min', v_a->>'est_min'),
                 p_clock,
                 p_clock + ((15 + floor(ottoq_sim_seeded_random(v_seed, v_rec.vehicle_id::text || ':glDelay') * 45))::text || ' minutes')::interval,
                 p_clock + interval '120 minutes', 'high'
          WHERE NOT EXISTS (SELECT 1 FROM ottoq_ops_approvals ap
                             WHERE ap.vehicle_id = v_rec.vehicle_id AND ap.approval_type = 'tech_greenlight'
                               AND ap.sim_run_id = p_sim_run_id  /* 0108: a prior run's approval must not suppress this run's raise */
                               AND (ap.status = 'pending' OR ap.decided_at > p_clock - interval '60 minutes'));
        END IF;
      ELSIF v_a->>'svc' = 'readiness_check' AND COALESCE(v_a->>'status','pending') = 'pending'
         AND (v_rec.current_state = 'staged_for_departure'
              OR (v_rec.current_state = 'staged_awaiting_service' AND v_rec.svc_step IN ('ready')))   /* 0437 */
         -- 0657 (G398): the readiness check is the LAST atom of its visit. Every other atom is done or cancelled, as
         -- ottoq_departure_clear reads them, or finishes in this very pass by the branch above (read off the visit as
         -- the pass began; a triage check that finishes now is waited for, since what it finds is added after this
         -- loop). A car staged before its work is done, or with no svc_step yet, no longer has its check closed for it.
         AND NOT EXISTS (
               SELECT 1 FROM jsonb_array_elements(v_rec.atoms) o
                WHERE o->>'svc' <> 'readiness_check'
                  AND COALESCE(o->>'status','pending') NOT IN ('done','cancelled')
                  AND NOT COALESCE(v_feed_sim AND o->>'svc' <> 'triage_check'
                                   AND o->>'status' = 'in_progress' AND (o->>'ends_at')::timestamptz <= p_clock
                                   AND NOT (COALESCE(o->>'performed_by','') = 'charger_sensors'
                                            AND o->>'sensor_stall_id' IS NOT NULL
                                            AND v_rec.current_stall_id IS DISTINCT FROM (o->>'sensor_stall_id')::uuid)
                                   -- 0695: nor a transfer whose car left its uplink stall, which goes back to pending
                                   AND NOT (COALESCE(o->>'performed_by','') = 'stall_uplink'
                                            AND o->>'uplink_stall_id' IS NOT NULL
                                            AND v_rec.current_stall_id IS DISTINCT FROM (o->>'uplink_stall_id')::uuid)
                                   -- 0758: nor a cabin clean whose car left its cleaning arm's stall
                                   AND NOT (COALESCE(o->>'performed_by','') = 'stall_cabin_robot'
                                            AND o->>'robot_stall_id' IS NOT NULL
                                            AND v_rec.current_stall_id::text IS DISTINCT FROM o->>'robot_stall_id'),
                                   false)) THEN
        -- 0005 NOTE: deliberately NOT credited. A readiness check confirms the vehicle is
        -- fit to leave; it restores nothing, and there is no column it may honestly move.
        v_a := v_a || jsonb_build_object('status','done','done_at', to_jsonb(p_clock));
        v_changed := true; v_total := v_total + 1;
        -- 0504 (G232): its own leg, by its atom. 'inspect' took whichever inspect leg came first, which
        -- was the interior inspection's whenever that one was still open.
        PERFORM ottoq_close_atom_leg(p_sim_run_id, v_rec.vehicle_id, 'readiness_check',
                p_clock - interval '3 minutes', p_clock);
      END IF;
      v_new := v_new || jsonb_build_array(v_a);
    END LOOP;

    IF v_triage_done AND v_feed_sim THEN
      v_b := v_new; v_new := '[]'::jsonb;
      FOR v_a IN SELECT * FROM jsonb_array_elements(v_b) LOOP
        IF COALESCE((v_a->>'confirm_required')::boolean,false)
           AND COALESCE(v_a->>'status','pending') = 'pending' THEN
          v_conf := COALESCE((v_a->>'confidence')::numeric, 0.6);
          v_roll := ottoq_sim_seeded_random(v_seed, v_rec.vehicle_id::text || ':' || (v_a->>'svc') || ':verdict');
          v_verdict := CASE WHEN v_roll < v_conf THEN 'confirm'
                            WHEN v_roll < v_conf + (1 - v_conf) * 0.7 THEN 'clear'
                            ELSE 'escalate' END;
          IF v_verdict = 'confirm' THEN
            v_a := v_a || jsonb_build_object('confirm_required', false, 'triage_verdict', 'confirm');
          ELSIF v_verdict = 'clear' THEN
            -- 0005 NOTE: deliberately NOT credited. Cleared by triage means the work was
            -- never performed, so no ledger column may move. Cancellation is not completion.
            v_a := v_a || jsonb_build_object('status','cancelled','confirm_required',false,
                     'triage_verdict','clear','cleared_by_triage',true);
            PERFORM ottoq_close_atom_leg(p_sim_run_id, v_rec.vehicle_id, v_a->>'svc', p_clock, p_clock);
          ELSE
            v_a := v_a || jsonb_build_object('confirm_required', false, 'triage_verdict', 'escalate');
            IF v_a->>'svc' = 'interior_tidy' THEN
              v_escalations := v_escalations || jsonb_build_array(jsonb_build_object(
                'svc','interior_deep_clean','must_do',true,'deferrable',true,'est_min',20,
                'concurrency','bay','requires_bay','detail','carryover_eligible',true,'from_escalation',true));
            ELSIF v_a->>'svc' = 'sensor_clean' THEN
              v_escalations := v_escalations || jsonb_build_array(jsonb_build_object(
                'svc','sensor_calibration','must_do',true,'deferrable',true,'est_min',30,
                'concurrency','bay','requires_bay','service_bay','carryover_eligible',true,'from_escalation',true));
            ELSIF v_a->>'svc' = 'cosmetic_repair' THEN
              v_a := v_a || jsonb_build_object('requires_tech_greenlight', true);
            END IF;
          END IF;
          INSERT INTO ottoq_decisions (sim_run_id,tick_seq,sim_clock,depot_id,action_context,resolved_action_context,
                 entity_type,entity_id,context_frame,proposed_action,enacted_action,outcome_status,propose_latency_ms,total_latency_ms)
          VALUES (p_sim_run_id, v_tick, p_clock, v_depot, 'task_start', 'triage_verdict',
                 'vehicle', v_rec.vehicle_id,
                 jsonb_build_object('svc', v_a->>'svc', 'confidence', v_conf),
                 jsonb_build_object('verb','triage'),
                 jsonb_build_object('verb','triage_' || v_verdict, 'svc', v_a->>'svc'),
                 'enacted', 0, 0);
        END IF;
        v_new := v_new || jsonb_build_array(v_a);
      END LOOP;
      IF jsonb_array_length(v_escalations) > 0 THEN
        FOR v_a IN SELECT * FROM jsonb_array_elements(v_escalations) LOOP
          IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v_new) e WHERE e->>'svc' = v_a->>'svc') THEN
            v_new := v_new || jsonb_build_array(v_a);
          END IF;
        END LOOP;
      END IF;
      v_changed := true;
    END IF;

    IF v_changed THEN UPDATE ottoq_visit_needs SET atoms = v_new WHERE visit_id = v_rec.visit_id; END IF;
  END LOOP;

  -- 0798 (G516): after this pass's completions, the cars still charging on a fast-charger post that the completions
  -- made eligible for the arm's routine (a triage that cleared the tidy, a routine cancelled because its car left the
  -- post) are offered to the starter again, by the predicate the top of the pass uses for 0764's branch, so a short
  -- charge does not end before the next pass.
  IF v_feed_sim AND v_arm_every THEN
    FOR v_rec IN
      SELECT vn.vehicle_id
        FROM ottoq_visit_needs vn JOIN vehicles v ON v.id = vn.vehicle_id
       WHERE vn.depot_id = v_depot AND vn.status IN ('open','in_progress')
         AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
             = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid)
         AND v.current_state = 'charging_dcfc'
         AND (NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'arm_routine')
              OR (vn.meta -> 'arm_routine' ->> 'outcome' = 'cleaned'
                  AND EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) r
                               WHERE r->>'svc' = 'interior_tidy' AND COALESCE((r->>'arm_routine')::boolean, false)
                                 AND r->>'status' = 'cancelled' AND r ? 'interrupted')))
         AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) t
                          WHERE t->>'svc' = 'interior_tidy'
                            AND COALESCE(t->>'status', 'pending') IN ('pending', 'in_progress', 'done'))
         AND EXISTS (SELECT 1 FROM stalls sd WHERE sd.id = v.current_stall_id AND sd.stall_type::text = 'dcfc')
       ORDER BY vn.vehicle_id
    LOOP
      PERFORM ottoq_start_concurrent_atoms(v_rec.vehicle_id, p_clock);
    END LOOP;
  END IF;

  UPDATE ottoq_visit_needs vn SET status =
    CASE WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(vn.atoms) a
                       WHERE COALESCE((a->>'carryover_eligible')::boolean,false)
                         AND COALESCE(a->>'status','pending') NOT IN ('done','cancelled'))
         THEN 'carried_over' ELSE 'complete' END
  FROM vehicles v
  WHERE v.id = vn.vehicle_id AND vn.depot_id = v_depot
    AND vn.status IN ('open','in_progress') AND COALESCE(vn.sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) = COALESCE(p_sim_run_id, '00000000-0000-0000-0000-000000000000'::uuid) /* 0124 */
    AND v.current_state IN ('deployed','en_route_to_deployment');
  RETURN v_total;
END; $function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_advance_wear_counters(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_tick_minutes numeric, p_tick_seq bigint, p_dispatch_ids uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_depot        uuid;
  v_precip       numeric := 0;
  v_day          text;
  v_soil_rate    numeric;  v_soil_decay numeric;  v_litter_p numeric;
  v_precip_coup  numeric;
  v_attempted    int := 0;  v_written int := 0; v_nseed bigint;
  v_publish      boolean;  -- 0692: the run's twin_operator_publish flag
BEGIN
  SELECT depot_id, COALESCE(random_seed, 42) INTO v_depot, v_nseed FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF v_depot IS NULL THEN RETURN 0; END IF;
  -- 0692: at twin_operator_publish 1 the world reads its own drive log, not what reached OTTO-Q
  v_publish := ottoq_policy_get(p_sim_run_id, 'twin_operator_publish', 0) >= 1;

  -- R2: NO CARD DEALING. A prior design called ottoq_twin_climate_stress at the
  -- top of every tick, which transitively INSERTs a precip_mm row into
  -- ottoq_variability_cards on a cache miss. On an idle tick the substrate would
  -- become the first caller of the sim-day and deal a card the control arm never
  -- creates — and because the generator branches on YESTERDAY's card, the day can
  -- flip wet/dry, which scales the ETA card, which writes scheduled_return_at.
  -- A substrate claiming byte-identity must not deal cards. Pure read; absent = 0.
  v_day := to_char(p_sim_clock_now, 'YYYY-MM-DD');
  BEGIN
    SELECT (value)::numeric INTO v_precip
      FROM ottoq_variability_cards
     WHERE sim_run_id = p_sim_run_id AND var_key = 'precip_mm'
       AND bucket_key = 'day:' || v_day
     LIMIT 1;
  EXCEPTION WHEN OTHERS THEN v_precip := 0; END;
  v_precip := COALESCE(v_precip, 0);

  -- versioned parameters, not COALESCE literals buried in un-versioned source
  v_soil_rate   := COALESCE(ottoq_policy_get(p_sim_run_id,'soil_rate_per_km',        0.0016), 0.0016);
  v_soil_decay  := COALESCE(ottoq_policy_get(p_sim_run_id,'soil_decay_per_tick',     0.010),  0.010);
  v_litter_p    := COALESCE(ottoq_policy_get(p_sim_run_id,'litter_p_per_active_min', 0.004),  0.004);
  v_precip_coup := COALESCE(ottoq_policy_get(p_sim_run_id,'precip_soil_coupling',    0.5),    0.5);

  SELECT COALESCE(array_length(p_dispatch_ids,1),0) INTO v_attempted;

  -- R1: operate on the dispatch ids SNAPSHOTTED BY THE CALLER BEFORE telemetry
  -- ran. ottoq_sim_advance_deployed_telemetry flips returning->completed inside
  -- its own loop, so a fresh SELECT ... WHERE status IN ('active','returning')
  -- here would miss the final tick of every dispatch — mean trip 4.86 ticks, so
  -- ~20.6% of drive-ticks dropped, biased toward the leg home, making PM and
  -- calibration come due LATE while the substrate audits itself as correct.
  WITH moving AS (
    SELECT d.vehicle_id,
           CASE WHEN v_publish THEN COALESCE((
             SELECT dl.speed_kmh FROM twin.ottoq_twin_drive_log dl
              WHERE dl.sim_run_id = p_sim_run_id AND dl.vehicle_id = d.vehicle_id
                AND dl.sim_clock_at <= p_sim_clock_now
              ORDER BY dl.sim_clock_at DESC LIMIT 1), 0)
           ELSE
           COALESCE((
             SELECT tp.speed_kmh FROM ottoq_telemetry_packets tp
              WHERE tp.sim_run_id = p_sim_run_id AND tp.vehicle_id = d.vehicle_id
                AND tp.sim_clock_at <= p_sim_clock_now
              ORDER BY tp.sim_clock_at DESC LIMIT 1), 0) END AS speed_kmh,
           CASE WHEN v_publish THEN COALESCE((
             SELECT ottoq_dtc_severity_rank(dc.severity)
               FROM twin.ottoq_twin_drive_log dl
               JOIN ottoq_dtc_catalog dc ON dc.dtc_code = dl.dtc_code
              WHERE dl.sim_run_id = p_sim_run_id AND dl.vehicle_id = d.vehicle_id
                AND dl.sim_clock_at <= p_sim_clock_now
                AND dl.sim_clock_at > p_sim_clock_now - (p_tick_minutes || ' minutes')::interval
              ORDER BY 1 ASC LIMIT 1), 99)
           ELSE
           COALESCE((
             SELECT ottoq_dtc_severity_rank(dc.severity)
               FROM ottoq_telemetry_packets tp
               CROSS JOIN LATERAL unnest(COALESCE(tp.dtc_codes, ARRAY[]::text[])) AS code
               JOIN ottoq_dtc_catalog dc ON dc.dtc_code = code
              WHERE tp.sim_run_id = p_sim_run_id AND tp.vehicle_id = d.vehicle_id
                AND tp.sim_clock_at <= p_sim_clock_now
                AND tp.sim_clock_at > p_sim_clock_now - (p_tick_minutes || ' minutes')::interval
              ORDER BY 1 ASC LIMIT 1), 99) END AS tick_worst_rank,
           CASE WHEN v_publish THEN COALESCE((
             SELECT count(*) FROM twin.ottoq_twin_drive_log dl
              WHERE dl.sim_run_id = p_sim_run_id AND dl.vehicle_id = d.vehicle_id
                AND dl.sim_clock_at <= p_sim_clock_now
                AND dl.sim_clock_at > p_sim_clock_now - (p_tick_minutes || ' minutes')::interval
                AND dl.dtc_code IS NOT NULL), 0)
           ELSE
           COALESCE((
             SELECT count(*) FROM ottoq_telemetry_packets tp
              WHERE tp.sim_run_id = p_sim_run_id AND tp.vehicle_id = d.vehicle_id
                AND tp.sim_clock_at <= p_sim_clock_now
                AND tp.sim_clock_at > p_sim_clock_now - (p_tick_minutes || ' minutes')::interval
                AND COALESCE(array_length(tp.dtc_codes,1),0) > 0), 0) END AS tick_dtc_rows,
           COALESCE((SELECT (vv.config->>'soil_rate')::numeric FROM vehicles vv WHERE vv.id = d.vehicle_id), 1.0) AS veh_soil_scalar
      FROM ottoq_vehicle_dispatches d
     WHERE d.dispatch_id = ANY(p_dispatch_ids)
  ), calc AS (
    SELECT m.vehicle_id,
           (m.speed_kmh * p_tick_minutes / 60.0) AS km_tick,
           CASE WHEN m.speed_kmh > 0 THEN p_tick_minutes / 60.0 ELSE 0 END AS hours_tick,
           m.tick_worst_rank, m.tick_dtc_rows, m.veh_soil_scalar
      FROM moving m
  ), upsert AS (
    INSERT INTO ottoq_vehicle_wear AS w (
      vehicle_id, sim_run_id, drive_km_total, drive_hours_total,
      soil_index, cabin_litter_events, open_dtc_count, worst_open_dtc_rank,
      last_advanced_tick, last_advanced_sim_clock, km_per_tick_ema, drive_ticks_observed)
    SELECT c.vehicle_id, p_sim_run_id, c.km_tick, c.hours_tick,
           LEAST(1.0, GREATEST(0, c.km_tick * v_soil_rate * c.veh_soil_scalar * (1 + v_precip * v_precip_coup))),
           CASE WHEN c.hours_tick > 0
                  AND ottoq_sim_seeded_random(
                        abs(hashtextextended(v_nseed::text || c.vehicle_id::text, 7)),
                        'litter:' || p_tick_seq::text)
                      < LEAST(0.95, v_litter_p * p_tick_minutes * (1 + v_precip * v_precip_coup))
                THEN 1 ELSE 0 END,
           c.tick_dtc_rows, c.tick_worst_rank,
           p_tick_seq, p_sim_clock_now, c.km_tick, CASE WHEN c.hours_tick > 0 THEN 1 ELSE 0 END
      FROM calc c
    ON CONFLICT (vehicle_id, sim_run_id) DO UPDATE SET
      -- R3: COMPOSITE IDEMPOTENCY FENCE. A prior design fenced on
      -- last_advanced_tick alone against a vehicle-only key; p_tick_seq is a
      -- PER-RUN counter restarting at 1, so the second soak run matched
      -- tick-for-tick and updated ZERO rows silently. Keyed per run, the fence is
      -- exact: re-running the same tick of the same run is a no-op, a different
      -- run is a different row.
      drive_km_total    = w.drive_km_total    + EXCLUDED.drive_km_total,
      drive_hours_total = w.drive_hours_total + EXCLUDED.drive_hours_total,
      -- R4: soil DECAYS. Measured 17.1 km/tick at the default rate saturates the
      -- index at 1.0 in ~37 ticks = 0.76 sim-days — INSIDE the 48-tick soak meant
      -- to calibrate it. Once pinned, both wash thresholds are permanently
      -- exceeded and non-deferrable sensor_clean fires for every arrival.
      soil_index = LEAST(1.0, GREATEST(0,
                     w.soil_index
                     + EXCLUDED.soil_index
                     -- soil_decay_tick_invariant: the policy value is calibrated
                     -- PER 30-MINUTE TICK; rescale to the actual tick length so
                     -- changing tick size cannot change how dirty the fleet gets.
                     - (v_soil_decay * COALESCE(p_tick_minutes, 30) / 30.0))),
      cabin_litter_events = w.cabin_litter_events + EXCLUDED.cabin_litter_events,
      open_dtc_count      = w.open_dtc_count      + EXCLUDED.open_dtc_count,
      -- R5: LEAST is monotone toward severity, so a later 'info' can never
      -- overwrite a stored 'safety_critical'. Cleared only via mark_serviced.
      worst_open_dtc_rank = LEAST(w.worst_open_dtc_rank, EXCLUDED.worst_open_dtc_rank),
      last_advanced_tick      = EXCLUDED.last_advanced_tick,
      last_advanced_sim_clock = EXCLUDED.last_advanced_sim_clock,
      km_per_tick_ema  = (w.km_per_tick_ema * 0.7) + (EXCLUDED.km_per_tick_ema * 0.3),
      drive_ticks_observed = w.drive_ticks_observed + EXCLUDED.drive_ticks_observed,
      updated_at = now()
    WHERE w.last_advanced_tick IS DISTINCT FROM p_tick_seq
    RETURNING 1
  )
  SELECT count(*) INTO v_written FROM upsert;

  RETURN COALESCE(v_written,0);
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_auto_dispatch_tick(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_tick_minutes numeric)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_run ottoq_sim_runs%ROWTYPE; v_scenario ottoq_sim_scenarios%ROWTYPE;
  v_hour INTEGER; v_dispatch_mult NUMERIC := 1.0; v_target_deployed_pct NUMERIC := 0.90;
  v_total_fleet INTEGER; v_currently_deployed INTEGER; v_desired_deployed INTEGER;
  v_to_dispatch INTEGER; v_vehicle RECORD; v_count INTEGER := 0; v_seed BIGINT;
  v_recall_on boolean; v_win_start int; v_win_end int; v_hyst int; v_holdout_pct int;
  v_to_recall int; v_cap int; v_recalled int := 0;
  v_sec RECORD; v_eta numeric;
  v_release_cap int; v_valved int := 0; v_forced boolean;
  v_plan jsonb;
  -- 2026-08-11: the tick's OWN elapsed sim-minutes, resolved once and handed to BOTH
  -- phases of ottoq_plan_dispatch_tick. The recall phase already received it; the
  -- deploy phase did not, so the callee fell back to its 30-minute DEFAULT and any
  -- tick-length scaling on the release cap was inert by construction.
  v_tick_min numeric;
BEGIN
  SELECT * INTO v_run FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF NOT FOUND THEN RETURN 0; END IF;

  -- Byte-for-byte the expression the recall call below already used. Kept as one
  -- variable so the two phases can never disagree about how long this tick was.
  v_tick_min := COALESCE((v_run.payload->>'tick_minutes_actual')::numeric,
                         (v_run.tick_interval_seconds::numeric * COALESCE(v_run.time_scale,1))/60.0,
                         30);

  -- ══════════════ 0019: THE IN-DEPOT PATH FOR A RIDER FLAG ══════════════
  -- A flag that comes due while the car is PARKED can never reach
  -- public.ottoq_evaluate_return_need, because that function reads an ACTIVE
  -- dispatch and returns should_return=false when there is none. A parked car
  -- does not need recalling -- it needs the atom put on the visit it is already
  -- having. This runs BEFORE the deploy cursor below, so a flag that matures
  -- this tick becomes must_do work this tick and the same tick's dispatcher
  -- then declines to send the car out. Self-silencing: it must never cost the
  -- depot a dispatch.
  BEGIN
    PERFORM ottoq.ottoq_rider_flag_indepot_sweep(p_sim_run_id, v_run.depot_id, p_sim_clock_now);
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'rider flag in-depot sweep failed safely: % %', SQLSTATE, SQLERRM;
  END;

  SELECT s.* INTO v_scenario FROM ottoq_sim_scenarios s
   WHERE s.scenario_code = COALESCE(v_run.scenario_code, 'normal_day') LIMIT 1;
  IF v_scenario.scenario_code IS NULL THEN
    SELECT * INTO v_scenario FROM ottoq_sim_scenarios WHERE scenario_code = 'normal_day';
  END IF;
  v_dispatch_mult       := COALESCE((v_scenario.fleet_overrides->>'dispatch_rate_multiplier')::numeric, 1.0);
  v_target_deployed_pct := COALESCE((v_scenario.fleet_overrides->>'target_deployed_fraction')::numeric, 0.90);

  v_hour := EXTRACT(HOUR FROM p_sim_clock_now AT TIME ZONE 'America/Chicago')::int;
  v_seed := abs(hashtextextended(COALESCE(v_run.random_seed, 42)::text || twin.ottoq_sim_clock_salt(p_sim_run_id, p_sim_clock_now) || 'disp', 7));   -- 0051: run-relative salt, never the absolute clock

  SELECT COUNT(*) INTO v_total_fleet FROM vehicles
   WHERE category = 'autonomous' AND home_depot_id = v_run.depot_id;
  SELECT COUNT(*) INTO v_currently_deployed
    FROM ottoq_vehicle_dispatches
   WHERE sim_run_id = p_sim_run_id AND status IN ('active', 'returning');

  v_desired_deployed := FLOOR(v_total_fleet * ottoq_deploy_target_fraction(
      v_hour, ottoq_policy_get(p_sim_run_id,'deploy_peak_fraction', v_target_deployed_pct)) * v_dispatch_mult);

  v_to_dispatch := GREATEST(0, v_desired_deployed - v_currently_deployed);

  -- (1) DEPLOY toward the target. OTTO-Q ranks and paces; the twin departs them.
  IF v_to_dispatch > 0 THEN
    v_plan := ottoq_plan_dispatch_tick(
                'deploy_plan', p_sim_run_id, v_run.depot_id, p_sim_clock_now,
                p_hour := v_hour, p_seed := v_seed, p_to_dispatch := v_to_dispatch,
                p_tick_minutes_actual := v_tick_min);
    v_release_cap := COALESCE((v_plan->>'cap')::int, 1);
    v_forced      := COALESCE((v_plan->>'forced')::boolean, false);

    FOR v_vehicle IN
      SELECT t.value::uuid AS id
        FROM jsonb_array_elements_text(COALESCE(v_plan->'release','[]'::jsonb)) WITH ORDINALITY AS t(value, ord)
       ORDER BY t.ord
    LOOP
      -- 0019: count a dispatch only when one actually happened. The refusal in
      -- twin.ottoq_sim_dispatch_vehicle returns NULL, and an emit event that
      -- counted refusals as departures would be a false number.
      IF ottoq_sim_dispatch_vehicle(v_vehicle.id, p_sim_run_id, p_sim_clock_now) IS NOT NULL THEN
        v_count := v_count + 1;
      END IF;
    END LOOP;

    IF jsonb_array_length(COALESCE(v_plan->'hold','[]'::jsonb)) > 0 THEN
      v_valved := COALESCE((ottoq_plan_dispatch_tick(
                    'deploy_hold', p_sim_run_id, v_run.depot_id, p_sim_clock_now,
                    p_vehicles := v_plan->'hold', p_forced := v_forced)->>'held')::int, 0);
    END IF;

    IF v_valved > 0 THEN
      PERFORM ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'rush_valve',
        p_event_type := 'twin.rush_valve_hold', p_entity_type := 'system',
        p_payload := jsonb_build_object('held', v_valved, 'released', v_count,
          'cap', v_release_cap, 'forced', v_forced, 'hour_cst', v_hour),
        p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin',
        p_sim_run_id := p_sim_run_id);
    END IF;

    IF v_count > 0 THEN
      PERFORM ottoq_record_event(
        p_actor_type := 'ottoq_engine', p_actor_id := 'twin_auto_dispatcher',
        p_event_type := 'twin.auto_dispatch_emit', p_entity_type := 'system',
        p_payload := jsonb_build_object('count', v_count, 'hour_cst', v_hour, 'scenario', v_scenario.scenario_code,
          'total_fleet', v_total_fleet, 'desired', v_desired_deployed, 'deployed', v_currently_deployed),
        p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
    END IF;
  END IF;

  -- (2) OVERNIGHT SURPLUS RECALL. Twin measures the surplus (a demand fact) and
  -- applies the world writes; OTTO-Q ranks it and secures the appointments.
  v_recall_on   := ottoq_policy_get(p_sim_run_id,'overnight_recall_enabled',1) > 0;
  v_win_start   := ottoq_policy_get(p_sim_run_id,'overnight_recall_start_hour',22)::int;
  v_win_end     := ottoq_policy_get(p_sim_run_id,'overnight_recall_end_hour',3)::int;
  v_hyst        := ottoq_policy_get(p_sim_run_id,'overnight_recall_hysteresis',2)::int;
  v_holdout_pct := ottoq_policy_get(p_sim_run_id,'overnight_holdout_pct',1)::int;

  IF v_recall_on AND (v_hour >= v_win_start OR v_hour < 6) THEN
    v_to_recall := GREATEST(0, v_currently_deployed - v_desired_deployed - v_hyst);
    IF v_to_recall > 0 THEN
      v_plan := ottoq_plan_dispatch_tick(
                  'recall', p_sim_run_id, v_run.depot_id, p_sim_clock_now,
                  p_hour := v_hour, p_to_recall := v_to_recall, p_holdout_pct := v_holdout_pct,
                  p_win_start := v_win_start, p_win_end := v_win_end,
                  p_tick_minutes_actual := v_tick_min);
      v_cap := COALESCE((v_plan->>'cap')::int, 0);

      FOR v_sec IN
        SELECT t.value AS d
          FROM jsonb_array_elements(COALESCE(v_plan->'secured','[]'::jsonb)) WITH ORDINALITY AS t(value, ord)
         ORDER BY t.ord
      LOOP
        v_eta := (v_sec.d->>'eta_minutes')::numeric;
        UPDATE ottoq_vehicle_dispatches
           SET status='returning', return_trigger='surplus_to_demand',
               returning_started_at = p_sim_clock_now,
               return_eta_minutes = v_eta,
               -- 0321: this ETA came from the SECURED BOOKING
               -- (v_plan->'secured'->>'eta_minutes'), not from a recompute. It is
               -- what the stall was actually held for, so it is recorded rather
               -- than overruled -- and now it says so.
               eta_refreshed_at = p_sim_clock_now,
               eta_source = 'booking_plan:secured',
               scheduled_return_at = p_sim_clock_now + (v_eta || ' minutes')::interval,
               return_evidence = jsonb_build_object('decided_at',p_sim_clock_now,
                 'soc_at_decision',(v_sec.d->>'soc_at_decision')::int,'hour_cst',v_hour,
                 'reason','overnight_surplus_to_demand','appointment',v_sec.d->'appointment',
                 'desired_deployed',v_desired_deployed,'currently_deployed',v_currently_deployed)
         WHERE dispatch_id = (v_sec.d->>'dispatch_id')::uuid;
        UPDATE vehicles SET current_state='en_route_to_depot'::vehicle_state, last_state_change=p_sim_clock_now
         WHERE id = (v_sec.d->>'vehicle_id')::uuid;
        v_recalled := v_recalled + 1;
      END LOOP;

      IF v_recalled > 0 THEN
        PERFORM ottoq_record_event(
          p_actor_type:='ottoq_engine', p_actor_id:='overnight_recall',
          p_event_type:='twin.overnight_surplus_recall', p_entity_type:='system',
          p_payload:=jsonb_build_object('recalled',v_recalled,'hour_cst',v_hour,
            'desired',v_desired_deployed,'deployed_before',v_currently_deployed,'cap',v_cap,
            'holdout_active', NOT (v_hour >= v_win_end AND v_hour < v_win_start)),
          p_severity:='info', p_ingest_source:='twin', p_data_source:='twin', p_sim_run_id:=p_sim_run_id);
      END IF;
    END IF;
  END IF;

  RETURN v_count;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_observe_asset(p_vehicle_id uuid, p_sim_run_id uuid, p_run uuid, p_seed bigint, p_clock timestamp with time zone, p_depot_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_salt text; v_sim_day int; v_hour int; v_plan jsonb; v_probs jsonb;
  v_clamp_lo numeric := 0.005; v_clamp_hi numeric := 0.90; v_tail_scale numeric;
  v_precip_stress numeric := 0; v_boost numeric := 0;
  v_wear RECORD; v_soil numeric := 0; v_pm_int numeric; v_calib_int numeric;
  v_pm_prog numeric := 0; v_calib_prog numeric := 0;
  v_urg text; v_is_night boolean; v_night_start int; v_night_end int; v_insp_p numeric;
  v_deal_wash numeric; v_deal_detail numeric; v_deal_maint numeric; v_rate numeric;
BEGIN
  -- the 0055 salt: whole minutes since the run's own sim_clock_start; absolute clock when there is no run
  v_salt := p_vehicle_id::text || ':' ||
            COALESCE((SELECT GREATEST(0, floor(EXTRACT(EPOCH FROM (p_clock - r.sim_clock_start)) / 60.0))::text
                        FROM public.ottoq_sim_runs r WHERE r.sim_run_id = p_run),
                     to_char(p_clock, 'YYYYMMDDHH24MISS'));
  v_sim_day := (p_clock::date - DATE '2020-01-01');
  v_hour    := EXTRACT(HOUR FROM (p_clock AT TIME ZONE 'America/Chicago'))::int;
  v_plan    := ottoq_feed_plan('service_manifest');

  SELECT (config->>'pm_interval_km')::numeric, (config->>'calib_interval_h')::numeric
    INTO v_pm_int, v_calib_int FROM vehicles WHERE id = p_vehicle_id;
  SELECT w.soil_index,
         w.drive_km_total    - COALESCE(w.km_at_last_pm,0)             AS km_since_pm,
         w.drive_hours_total - COALESCE(w.hours_at_last_calibration,0) AS h_since_calib
    INTO v_wear FROM ottoq_vehicle_wear w
   WHERE w.vehicle_id = p_vehicle_id AND (p_sim_run_id IS NULL OR w.sim_run_id = p_sim_run_id)   -- the caller's scope, as the old body read it
   ORDER BY w.updated_at DESC LIMIT 1;
  v_soil := COALESCE(v_wear.soil_index, 0);

  IF p_run IS NOT NULL AND v_plan IS NOT NULL THEN
    v_precip_stress := COALESCE((ottoq_twin_climate_stress(p_run, v_sim_day)->>'precip_stress')::numeric, 0);
    v_boost := v_precip_stress * COALESCE((v_plan->>'precip_soil_coupling')::numeric, 0.6);
  END IF;

  v_probs := COALESCE(v_plan->'probabilities', jsonb_build_object(
    'interior_tidy',0.35,'sensor_clean',0.20,'interior_deep_clean',0.10,
    'exterior_wash',0.20,'sensor_calibration',0.04,'mechanical_pm',0.05,'cosmetic_repair',0.02));
  v_tail_scale := GREATEST(0, COALESCE((v_plan->>'long_tail_scale')::numeric, 0.5));
  v_probs := v_probs || jsonb_build_object(
    'sensor_clean',        COALESCE((v_probs->>'sensor_clean')::numeric,0.20)        * v_tail_scale,
    'interior_deep_clean', COALESCE((v_probs->>'interior_deep_clean')::numeric,0.10) * v_tail_scale,
    'sensor_calibration',  COALESCE((v_probs->>'sensor_calibration')::numeric,0.04)  * v_tail_scale,
    'mechanical_pm',       COALESCE((v_probs->>'mechanical_pm')::numeric,0.05)       * v_tail_scale,
    'cosmetic_repair',     COALESCE((v_probs->>'cosmetic_repair')::numeric,0.02)     * v_tail_scale);
  IF v_plan IS NOT NULL THEN
    v_clamp_lo := COALESCE((v_plan->'probability_clamp'->>0)::numeric, 0.005);
    v_clamp_hi := COALESCE((v_plan->'probability_clamp'->>1)::numeric, 0.90);
  END IF;

  IF v_hour >= 22 OR v_hour < 4 THEN
    v_urg := CASE WHEN ottoq_sim_seeded_random(p_seed, v_salt || ':urg')
                    < COALESCE((v_plan->>'overnight_hold_p_night')::numeric, 0.75)
             THEN 'overnight_hold' ELSE 'standard' END;
  ELSE
    v_urg := CASE WHEN ottoq_sim_seeded_random(p_seed, v_salt || ':urg')
                    < COALESCE((v_plan->>'immediate_dispatch_p_day')::numeric, 0.30)
             THEN 'immediate_dispatch' ELSE 'standard' END;
  END IF;

  v_pm_prog    := CASE WHEN COALESCE(v_pm_int,0)    > 0 THEN COALESCE(v_wear.km_since_pm,0)   / v_pm_int    ELSE 0 END;
  v_calib_prog := CASE WHEN COALESCE(v_calib_int,0) > 0 THEN COALESCE(v_wear.h_since_calib,0) / v_calib_int ELSE 0 END;

  -- the three cards, dealt in the order the old body dealt them (each call may write a card row)
  v_deal_wash   := CASE WHEN p_run IS NOT NULL THEN ottoq_twin_deal(p_run,'wash_time',        v_salt, p_clock, v_sim_day, 0, 'global') END;
  v_deal_detail := CASE WHEN p_run IS NOT NULL THEN ottoq_twin_deal(p_run,'detail_time',      v_salt, p_clock, v_sim_day, 0, 'global') END;
  v_deal_maint  := CASE WHEN p_run IS NOT NULL THEN ottoq_twin_deal(p_run,'maintenance_time', v_salt, p_clock, v_sim_day, 0, 'global') END;
  v_rate        := CASE WHEN p_run IS NULL THEN 1.0 ELSE ottoq_profile_rate_mult(p_run,'charge_time') END;

  v_night_start := COALESCE((v_plan->>'night_start_hour')::int, 20);
  v_night_end   := COALESCE((v_plan->>'night_end_hour')::int, 6);
  v_is_night    := (v_hour >= v_night_start OR v_hour < v_night_end);
  v_insp_p := CASE WHEN v_is_night
                   THEN COALESCE((v_plan->>'night_interior_inspection_p')::numeric, 0.95)
                   ELSE COALESCE((v_plan->>'day_interior_inspection_p')::numeric, 0.93) END;

  RETURN jsonb_build_object(
    'observer', 'twin.ottoq_sim_observe_asset', 'generator', 'v4_condition',
    'precip_stress', v_precip_stress, 'wet_boost', v_boost,
    'fault', ottoq_sim_seeded_random(p_seed, v_salt || ':fault') < COALESCE((v_plan->>'fault_repair_p')::numeric, 0.02),
    'urgency_intent', v_urg,
    'interior_inspection', ottoq_sim_seeded_random(p_seed, v_salt || ':insp') < v_insp_p,
    'interior_inspection_min', (3 + round(2 * ottoq_sim_seeded_random(p_seed, v_salt || ':inspmin')))::int,
    'interior_tidy', ottoq_sim_seeded_random(p_seed, v_salt || ':tidy')
                     < LEAST(v_clamp_hi, GREATEST(v_clamp_lo, (v_probs->>'interior_tidy')::numeric * (1 + v_boost) * (0.6 + 1.6 * v_soil))),
    'interior_tidy_confidence', round((0.30 + 0.70 * ottoq_sim_seeded_random(p_seed, v_salt || ':tidyconf'))::numeric, 2),
    'interior_tidy_min', (3 + round(2 * ottoq_sim_seeded_random(p_seed, v_salt || ':tidymin')))::int,
    'item_retrieval', ottoq_sim_seeded_random(p_seed, v_salt || ':item') < COALESCE((v_plan->>'item_retrieval_p')::numeric, 0.06),
    'sensor_clean', ottoq_sim_seeded_random(p_seed, v_salt || ':sclean')
                    < LEAST(v_clamp_hi, GREATEST(v_clamp_lo, (v_probs->>'sensor_clean')::numeric * (1 + v_boost) * (0.6 + 1.6 * v_soil))),
    'sensor_clean_confidence', round((0.30 + 0.70 * ottoq_sim_seeded_random(p_seed, v_salt || ':scleanconf'))::numeric, 2),
    'remote_diagnostics', ottoq_sim_seeded_random(p_seed, v_salt || ':diag') < COALESCE((v_plan->>'remote_diagnostics_p')::numeric, 0.05),
    -- 0869 (G565): the car's own version against its target, as ottoq.ottoq_observe_asset reads it, not a fleet-wide
    -- daily wave (p 0.08) that was the same for every car on a day
    'ota_pending', COALESCE((SELECT np.sw_target_version IS NOT NULL AND np.sw_target_version IS DISTINCT FROM np.software_version
                               FROM public.vehicle_need_profile np WHERE np.vehicle_id = p_vehicle_id), false),
    'ota_min', 15 + floor(ottoq_sim_seeded_random(p_seed, v_salt || ':otamin') * 30)::int,
    'deep_clean_drawn', ottoq_sim_seeded_random(p_seed, v_salt || ':deep')
                        < LEAST(v_clamp_hi, GREATEST(v_clamp_lo, (v_probs->>'interior_deep_clean')::numeric * (1 + v_boost * 0.5))),
    'perimeter_walkaround', ottoq_sim_seeded_random(p_seed, v_salt || ':walkaround') < COALESCE((v_plan->>'night_walkaround_p')::numeric, 0.90),
    'perimeter_walkaround_min', (10 + round(5 * ottoq_sim_seeded_random(p_seed, v_salt || ':walkmin')))::int,
    'sensor_calibration', ottoq_sim_seeded_random(p_seed, v_salt || ':calib') < LEAST(0.95, (v_probs->>'sensor_calibration')::numeric
                          * CASE WHEN v_calib_prog >= 1.0 THEN 12 WHEN v_calib_prog >= 0.8 THEN 4 ELSE 0.5 END),
    'mechanical_pm', ottoq_sim_seeded_random(p_seed, v_salt || ':pm') < LEAST(0.95, (v_probs->>'mechanical_pm')::numeric
                     * CASE WHEN v_pm_prog >= 1.0 THEN 12 WHEN v_pm_prog >= 0.8 THEN 4 ELSE 0.5 END),
    'cosmetic_repair', ottoq_sim_seeded_random(p_seed, v_salt || ':cosmetic') < (v_probs->>'cosmetic_repair')::numeric,
    'cosmetic_confidence', round((0.30 + 0.70 * ottoq_sim_seeded_random(p_seed, v_salt || ':cosconf'))::numeric, 2),
    'fault_repair_min', 30 + floor(ottoq_sim_seeded_random(p_seed, v_salt || ':faultmin') * 90)::int,
    'deal_wash_time', v_deal_wash, 'deal_detail_time', v_deal_detail, 'deal_maintenance_time', v_deal_maint,
    'charge_rate_mult', v_rate)
    -- 0695: at twin_data_offload 1, how many hours of driving the car's logged data covers (docs/DATA_OFFLOAD.md)
    || CASE WHEN p_run IS NOT NULL AND COALESCE(ottoq_policy_get(p_run, 'twin_data_offload', 0), 0) >= 1
            THEN jsonb_build_object('data_offload_hours', twin.ottoq_twin_offload_hours(p_vehicle_id, p_run, p_clock))
            ELSE '{}'::jsonb END;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_world_advance()
 RETURNS TABLE(run_id uuid, sim_clock timestamp with time zone, tick_minutes numeric, telemetry_emitted integer, charge_advanced integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_run ottoq_sim_runs%ROWTYPE;
  v_now timestamptz := now();
  v_tick_minutes numeric;
  v_tel int := 0; v_chg int := 0;
  v_wear_ids uuid[]; v_feed_sim boolean := true;
BEGIN
  SELECT * INTO v_run FROM ottoq_sim_runs
   WHERE run_by = 'production_live' AND status = 'running'
   ORDER BY started_at DESC LIMIT 1;
  IF NOT FOUND THEN RAISE WARNING 'ottoq_world_advance: no running production run'; RETURN; END IF;
  SELECT COALESCE(d.feed_mode,'sim')='sim' INTO v_feed_sim FROM depots d WHERE d.id=v_run.depot_id;
  v_feed_sim := COALESCE(v_feed_sim, true);

  v_tick_minutes := GREATEST(0.25, LEAST(10,
    EXTRACT(EPOCH FROM (v_now - COALESCE(v_run.last_tick_at, v_now - interval '2 minutes'))) / 60.0));

  -- 0718 (G436): what an owner set for its own cars (charge limits, service orders, holds), applied before the
  -- visit atoms and the charges advance, as the certified world does (0605). Inert on a run no owner touched.
  BEGIN PERFORM ottoq.ottoq_owner_orders_tick(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance owner_orders: %', SQLERRM; END;
  -- 0814: an item the stall's cleaning arm finds in a cabin, before the visit atoms advance. Inert at rate 0.
  BEGIN PERFORM twin.ottoq_sim_cabin_found_items_tick(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance cabin_found_items: %', SQLERRM; END;

  -- ===== PRE-TELEMETRY ORCHESTRATION (mirror of advance_tick_world) =====
  BEGIN PERFORM ottoq_sim_advance_visit_atoms(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance visit_atoms: %', SQLERRM; END;
  BEGIN PERFORM ottoq_opportunistic_scan(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance opportunistic: %', SQLERRM; END;
  BEGIN PERFORM ottoq_sim_advance_flow_contract(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance flow_contract: %', SQLERRM; END;
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_prearrival_contracts(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance prearrival: %', SQLERRM; END;
  -- 0654: with twin_operator_door on, the twin's operators answer in their own job (twin.ottoq_twin_operators_beat)
  IF ottoq_policy_get(v_run.sim_run_id, 'twin_operator_door', 0) < 1 THEN
  BEGIN PERFORM ottoq_sim_confirm_commands(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance confirm_commands: %', SQLERRM; END;
  END IF;
  END IF;

  -- 0445 (G178): the battery is dispatched below, after reconciliation starts this tick's sessions

  IF v_feed_sim THEN
  -- 0718 (G436): the arm moves first, as in the certified world, so a mate opened last tick settles (and writes its
  -- registration) before the charge block below can end the session under it.
  BEGIN PERFORM twin.ottoq_arm_advance_cycles(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance arm: %', SQLERRM; END;
  BEGIN UPDATE ottoq_ocpp_chargers SET last_heartbeat_at = v_now
          WHERE depot_id = v_run.depot_id AND station_state <> 'Faulted';
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance early heartbeat: %', SQLERRM; END;
  END IF;
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_reconcile_charge_sessions(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance reconcile_charge: %', SQLERRM; END;
  END IF;
  /* 0445 (G178): the battery answers the load it will see -- after reconciliation, before delivery. */
  -- OTTO-Q ENERGY ORCHESTRATION (the #1 demand-shave edge) — gated + defensive
  IF (v_run.policy IS NULL OR v_run.policy = 'otto_q')
     AND ottoq_policy_get(v_run.sim_run_id,'energy_orchestration_enabled',1) > 0 THEN
    BEGIN PERFORM ottoq_energy_orchestrate(v_run.sim_run_id, v_run.depot_id, v_now, v_run.tick_count + 1);
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance energy_orchestrate: %', SQLERRM; END;
  END IF;
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_energy_controller(v_run.sim_run_id, v_run.depot_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance energy_controller: %', SQLERRM; END;
  END IF;
  IF v_feed_sim THEN
  BEGIN SELECT COUNT(*) INTO v_chg FROM ottoq_sim_advance_charge_sessions(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN v_chg := -1; RAISE WARNING 'world_advance charge: %', SQLERRM; END;
  BEGIN PERFORM ottoq_sim_advance_all_energy(v_run.depot_id, v_run.sim_run_id, v_now, v_tick_minutes);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance energy: %', SQLERRM; END;
  ELSE v_chg := 0;
  END IF;

  -- TELEMETRY (carries the AP-3/AP-4 return handshake + booking at need-fire)
  SELECT array_agg(d.dispatch_id) INTO v_wear_ids
    FROM ottoq_vehicle_dispatches d
   WHERE d.sim_run_id = v_run.sim_run_id AND d.status IN ('active','returning');
  IF v_feed_sim THEN
  BEGIN SELECT COUNT(*) INTO v_tel FROM ottoq_sim_advance_deployed_telemetry(v_run.sim_run_id, v_now, v_tick_minutes);
  EXCEPTION WHEN OTHERS THEN v_tel := -1; RAISE WARNING 'world_advance telemetry: %', SQLERRM; END;
  BEGIN PERFORM ottoq_sim_advance_wear_counters(v_run.sim_run_id, v_now, v_tick_minutes, v_run.tick_count + 1,
                                                COALESCE(v_wear_ids, ARRAY[]::uuid[]));
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance wear: %', SQLERRM; END;
  ELSE v_tel := 0;
  END IF;
  BEGIN PERFORM ottoq_comms_advance(v_run.sim_run_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance comms: %', SQLERRM; END;

  -- SERVICE PIPELINE + OVERNIGHT
  BEGIN PERFORM ottoq_sim_advance_service_flow(v_run.sim_run_id, v_now, v_tick_minutes, v_run.depot_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance service_flow: %', SQLERRM; END;
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_overnight_service_drain(v_run.depot_id, v_now, v_run.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance overnight_drain: %', SQLERRM; END;
  END IF;

  -- CLOCK ADVANCE
  UPDATE ottoq_sim_runs
     SET sim_clock_current = v_now, last_tick_at = v_now,
         next_tick_due_at = v_now + (tick_interval_seconds || ' seconds')::interval,
         tick_count = tick_count + 1
   WHERE sim_run_id = v_run.sim_run_id;

  -- INFRA RECONCILE
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_emit_depot_heartbeats(v_run.depot_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance heartbeats: %', SQLERRM; END;
  UPDATE ottoq_ocpp_chargers SET last_heartbeat_at = v_now
   WHERE depot_id = v_run.depot_id AND station_state <> 'Faulted';
  BEGIN PERFORM ottoq_sim_recover_chargers(v_run.depot_id, v_now, 50);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance recover_chargers: %', SQLERRM; END;
  END IF;
  -- 0859: the charging halls' stall doors (dial hall_door_faults), before the tether release, as in the demo tick.
  BEGIN PERFORM public.ottoq_hall_doors_tick(v_run.sim_run_id, v_run.sim_clock_current, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance hall doors: %', SQLERRM; END;
  -- 0718 (G436): the single releaser of a fast charger's demate tether. Without it a DCFC stall stays held by a car
  -- that has left it (sync_stall_occupancy will not free a stall a tether still names). Before the charger reconcile,
  -- so a plug freed here is Available in the same tick, as in the certified world.
  BEGIN PERFORM public.ottoq_release_expired_tethers(v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance tether release: %', SQLERRM; END;
  BEGIN PERFORM ottoq_reconcile_charger_states(v_run.depot_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance charger reconcile: %', SQLERRM; END;
  BEGIN PERFORM ottoq_oem_webhook_collect_responses();
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance webhook reconcile: %', SQLERRM; END;
  BEGIN PERFORM ottoq_admit_stranded_vehicles(v_run.depot_id, v_run.sim_run_id, v_now, 80, 12);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance admit_stranded: %', SQLERRM; END;

  -- GATE + SERVICE INTAKE HANDLERS
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_generate_arrival_manifests(v_run.depot_id, v_run.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance arrival_manifests: %', SQLERRM; END;
  END IF;
  BEGIN PERFORM ottoq_sim_wash_triage(v_run.depot_id, v_now);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance wash_triage: %', SQLERRM; END;
  IF v_feed_sim THEN
  BEGIN PERFORM ottoq_sim_vehicle_exception_handler(v_run.depot_id, v_now, v_run.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance exception_handler: %', SQLERRM; END;
  BEGIN PERFORM ottoq_sim_bay_fault_handler(v_run.depot_id, v_now, v_run.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance bay_fault: %', SQLERRM; END;
  END IF;

  -- gate disposition (target-aware): an arrival already at/above its OWN charge
  -- target needs no charge -> hold for onward disposition (wash/deploy).
  BEGIN
    UPDATE vehicles vv SET current_state='charge_complete_holding'::vehicle_state, last_state_change=v_now
     WHERE vv.home_depot_id=v_run.depot_id AND vv.category='autonomous'
       AND vv.current_state='arrived_at_gate' AND vv.current_stall_id IS NULL
       AND vv.current_soc >= COALESCE(vv.target_soc, public.ottoq_default_target_soc());
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance gate_holding: %', SQLERRM; END;

  -- PRODUCTION BRAIN: same decider as the demo path (decide_tick + auto_dispatch recall,
  -- cuOpt + Nemotron, every effect shield-gated). Defensive: a hiccup never aborts the tick.
  -- hand the decider the SAME elapsed time the physics just used (was recomputed
  -- from tick_interval_seconds * time_scale = 30 min, vs ~2 min of real elapsed time).
  UPDATE ottoq_sim_runs
     SET payload = COALESCE(payload,'{}'::jsonb) || jsonb_build_object('tick_minutes_actual', v_tick_minutes)
   WHERE sim_run_id = v_run.sim_run_id;
  BEGIN PERFORM ottoq_sim_decide_and_dispatch(v_run.sim_run_id);
  EXCEPTION WHEN OTHERS THEN RAISE WARNING 'world_advance decider: %', SQLERRM; END;

  run_id := v_run.sim_run_id; sim_clock := v_now; tick_minutes := v_tick_minutes;
  telemetry_emitted := v_tel; charge_advanced := v_chg;
  RETURN NEXT;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_seed_fleet(p_depot_id uuid, p_seed bigint, p_hour integer, p_as_of timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  -- 0531 (G256): the deal on a named clock. NULL is the wall clock, as the three-argument form always was.
  v_as_of TIMESTAMPTZ := COALESCE(p_as_of, NOW());
  v_seed BIGINT := COALESCE(p_seed, 42);
  v_hour INT := COALESCE(p_hour, EXTRACT(HOUR FROM (v_as_of AT TIME ZONE 'America/Chicago'))::int);
  v_deploy_frac NUMERIC := ottoq_deploy_target_fraction(v_hour, 0.90);
BEGIN
  -- superseded-run leftovers never actually returned: abort, don't "complete"
  -- (completed requires return_trigger + feeds turnaround metrics)
  /* 0181: two corrections to a statement whose STATUS was always right.
     (1) sim-domain guard. 0066 section 5: this had no twin guard while
     the ocpp reset beside it is twin-only by token convention, so a
     depot reseed would abort a PRODUCTION dispatch (sim_run_id IS NULL)
     for any vehicle homed here. 0 such rows exist today, so this is a
     guard placed before the exposure, not after it.
     (2) actual_return_at left alone - NOW() is a wall clock on a column
     every reader treats as sim clock, and an aborted dispatch has no
     return to timestamp. */
  UPDATE ottoq_vehicle_dispatches d
     SET status = 'aborted',
         return_trigger = COALESCE(return_trigger, 'run_reseed_abort')
    FROM vehicles v
   WHERE d.vehicle_id = v.id AND v.home_depot_id = p_depot_id
     AND d.sim_run_id IS NOT NULL
     AND d.status IN ('active','returning');

  UPDATE ocpp_sessions cs
     -- 0524 (G249): closed as the release door closes a run's charges -- cancelled, `sim_reset`, on the charge's
     -- OWN run's last clock. Was `completed` at NOW(): a wall clock in a sim column, the fallback 0357 removed from
     -- ottoq_sim_release_depot, on a charge that did not complete.
     SET status = 'cancelled',
         ended_at = COALESCE(cs.ended_at,
                             (SELECT COALESCE(r.sim_clock_current, r.sim_clock_start) FROM ottoq_sim_runs r
                               WHERE r.sim_run_id = cs.sim_run_id),
                             cs.started_at),
         stopped_reason = COALESCE(cs.stopped_reason, 'sim_reset')
   WHERE cs.depot_id = p_depot_id AND cs.status = 'active'::ocpp_session_status
     AND cs.id_token LIKE 'TWIN-%';

  -- 0524 (G249): LET GO OF THE ARMS FIRST, as ottoq_sim_release_depot does (hoisted there 2026-08-13). A tether is a
  -- deadline on the clock of the run that set it, and the interlock judges it on the newest running run's clock -- at
  -- seed time, the new run's own start. 11f15672 ended without the release door and left one on Waymo-AV-031 until
  -- 16:32 sim; 929e323c started at 13:00 sim, the interlock refused the move below, and the whole seed rolled back
  -- (db/checks/0392). A seed deals a new day: no arm of the old one is holding anything in it. Sim feed only, as in
  -- the release door: on an external feed a tether mirrors a real latch.
  IF COALESCE((SELECT d.feed_mode FROM depots d WHERE d.id = p_depot_id), 'sim') = 'sim' THEN
    UPDATE vehicles
       SET robotic_tether_until = NULL, robotic_tether_stall_id = NULL,
           robotic_tether_direction = NULL, robotic_tether_phase = NULL
     WHERE home_depot_id = p_depot_id AND category = 'autonomous'
       AND (robotic_tether_until IS NOT NULL OR robotic_tether_stall_id IS NOT NULL);
  END IF;

  UPDATE vehicles v
     SET current_state = CASE
           WHEN r.rn <= FLOOR(r.total * v_deploy_frac) THEN 'staged_for_departure'::vehicle_state
           -- ═══ THE DEPOT MUST HAVE FAST-CHARGE DEMAND FROM MINUTE ONE ═══
           -- Was 0.20 ("thin gate trickle ... avoids the t0 entrance stack"), which left
           -- roughly 2% of the fleet arriving low. MEASURED on run 8779146b: 72 sim-minutes
           -- in, ZERO DCFC sessions had ever opened, every charging car was on L2, and the
           -- lowest deployed SoC was 78%. The OTTO-CHARGE ARMs are mounted on DCFC stalls
           -- only, so they had no car to connect to and could not move even once.
           -- Doctrine (founder, 2026-08-11): ~90% of depot returns are a quick DCFC charge
           -- and turnaround. A seed that produces no fast-charge demand cannot show that.
           -- 0.55 restores the original share; the entrance stack it was thinned to avoid
           -- is now handled by the gate backpressure metering in TwinMotionDriver, which
           -- did not exist when that comment was written.
           WHEN r.svcroll < 0.55 THEN 'arrived_at_gate'::vehicle_state
           WHEN r.svcroll < 0.75 THEN 'charge_complete_holding'::vehicle_state
           ELSE 'staged_awaiting_service'::vehicle_state
         END,
         current_soc = CASE
           WHEN r.rn <= FLOOR(r.total * v_deploy_frac) THEN ROUND(86 + r.socroll * 13)::int
           WHEN r.svcroll < 0.55 THEN ROUND(12 + r.socroll * 35)::int   -- gate: LOW, charge-first
           WHEN r.svcroll < 0.75 THEN ROUND(88 + r.socroll * 11)::int   -- holding: high
           ELSE ROUND(78 + r.socroll * 20)::int                          -- awaiting: mid/high
         END,
         current_stall_id = NULL, current_soc_updated_at = v_as_of, current_soc_source = 'oem_telemetry',
         last_state_change = v_as_of - ((r.stagger * 90)::text || ' minutes')::interval,
         config = CASE
           WHEN r.rn > FLOOR(r.total * v_deploy_frac) AND r.svcroll >= 0.65
             THEN jsonb_set(COALESCE(v.config,'{}'::jsonb) - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'draining_item',
                            '{svc_step}', to_jsonb('need_service'::text))
           ELSE COALESCE(v.config,'{}'::jsonb) - 'svc_step' - 'service_ends_at' - 'flagged_issue' - 'flagged_issue_type' - 'exception' - 'draining_item'
         END
    FROM (
      SELECT id,
             row_number() OVER (ORDER BY ottoq_sim_seeded_random(v_seed, 'lane:'||id::text)) AS rn,
             count(*) OVER () AS total,
             ottoq_sim_seeded_random(v_seed, 'soc:'||id::text)     AS socroll,
             ottoq_sim_seeded_random(v_seed, 'stagger:'||id::text) AS stagger,
             ottoq_sim_seeded_random(v_seed, 'svc:'||id::text)     AS svcroll
        FROM vehicles WHERE home_depot_id = p_depot_id AND category = 'autonomous'
    ) r
   WHERE v.id = r.id;

  UPDATE ottoq_ocpp_chargers SET station_state = 'Available', last_heartbeat_at = v_as_of, last_fault_code = NULL
   WHERE depot_id = p_depot_id;
  UPDATE stalls SET status = 'available', current_vehicle_id = NULL, reserved_by = NULL, reserved_at = NULL, reservation_expires_at = NULL
   WHERE depot_id = p_depot_id;
  RETURN;
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_recall_threshold_soc(p_vehicle_id uuid, p_sim_run_id uuid, p_clock timestamp with time zone)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  /* 0627: the battery at which the kernel's own recall decision turns a working car home on its reserve rung, as the
     run's recall implementation reads it (ottoq_evaluate_return_need): the car's reserve (ottoq_effective_reserve_soc,
     its operator's contract or its own floor) plus the run's reserve_margin_pct. NULL when the run's implementation has
     no such rung or decides no recall (retired), so a caller falls back to the reserve the depot's returns show.
     Read-only. */
  SELECT CASE WHEN i.status <> 'retired' AND i.implementation IN ('naive_threshold_v1', 'interval_scheduled_v1')
              THEN public.ottoq_effective_reserve_soc(p_vehicle_id, p_clock)
                   + COALESCE(public.ottoq_policy_get(p_sim_run_id, 'reserve_margin_pct', 15), 15) END
    FROM public.ottoq_recall_implementations i
   WHERE i.impl_id = COALESCE(public.ottoq_policy_get(p_sim_run_id, 'recall_implementation_id', 1), 1)::int
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_hw_vehicle_status(p_vehicle_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_veh     vehicles%ROWTYPE;
  v_run     uuid;
  v_pkt     RECORD;
  v_pending int;
  v_disp    RECORD;
  v_margin  numeric;
BEGIN
  SELECT * INTO v_veh FROM vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'vehicle_not_found'); END IF;

  SELECT sim_run_id INTO v_run FROM ottoq_sim_runs
   WHERE depot_id = v_veh.home_depot_id AND status = 'running' AND run_by = 'production_live'
   ORDER BY started_at DESC LIMIT 1;

  SELECT tp.packet_at, tp.soc_pct, tp.vehicle_state, tp.data_source
    INTO v_pkt
    FROM ottoq_telemetry_packets tp
   WHERE tp.vehicle_id = p_vehicle_id
   ORDER BY tp.packet_at DESC LIMIT 1;

  SELECT count(*) INTO v_pending FROM ottoq_vehicle_commands
   WHERE vehicle_id = p_vehicle_id AND status = 'issued';

  SELECT d.dispatch_id, d.status, d.dispatched_at, d.return_trigger
    INTO v_disp
    FROM ottoq_vehicle_dispatches d
   WHERE d.vehicle_id = p_vehicle_id AND d.status IN ('active','returning')
   ORDER BY d.dispatched_at DESC LIMIT 1;

  v_margin := ottoq_policy_get(NULL, 'reserve_margin_pct', 15);

  RETURN jsonb_build_object(
    'ok', true,
    'vehicle_id', p_vehicle_id,
    'display_name', v_veh.display_name,
    'make', v_veh.make, 'model', v_veh.model,
    'is_hardware', COALESCE((v_veh.config->>'hardware')::boolean, false),
    'current_soc', v_veh.current_soc,
    'current_state', v_veh.current_state::text,
    'target_soc', v_veh.target_soc,
    'threshold_pct', v_veh.min_soc_threshold,
    'effective_reserve_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()),
    'reserve_margin_pct', v_margin,
    'effective_recall_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin,
    'live_run_armed', v_run IS NOT NULL,
    'live_run_id', v_run,
    'pending_commands', v_pending,
    'queue', public.ottoq_vehicle_queue_position(p_vehicle_id, v_run),
    'dispatch_status', v_disp.status,
    'dispatch_since', v_disp.dispatched_at,
    'return_trigger', v_disp.return_trigger,
    'last_packet_at', v_pkt.packet_at,
    'last_packet_age_s', CASE WHEN v_pkt.packet_at IS NULL THEN NULL
                              ELSE EXTRACT(EPOCH FROM (now() - v_pkt.packet_at))::int END,
    'last_packet_source', v_pkt.data_source,
    'bridge_live', v_pkt.packet_at IS NOT NULL
                   AND v_pkt.packet_at > now() - interval '90 seconds'
                   AND v_pkt.data_source = 'production');
END;
$function$;

CREATE OR REPLACE FUNCTION public.ottoq_hw_set_return_threshold(p_vehicle_id uuid, p_threshold integer, p_actor text DEFAULT 'cockpit'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_veh    vehicles%ROWTYPE;
  v_margin numeric;
  v_sla    numeric;
  v_prev   int;
BEGIN
  SELECT * INTO v_veh FROM vehicles WHERE id = p_vehicle_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'vehicle_not_found');
  END IF;

  IF p_threshold IS NULL OR p_threshold < 5 OR p_threshold > 95 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'threshold must be between 5 and 95');
  END IF;
  IF p_threshold >= COALESCE(v_veh.target_soc, 100) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'threshold must be below target_soc',
                              'target_soc', v_veh.target_soc);
  END IF;

  v_prev := v_veh.min_soc_threshold;
  UPDATE vehicles SET min_soc_threshold = p_threshold, updated_at = now()
   WHERE id = p_vehicle_id;

  v_margin := ottoq_policy_get(NULL, 'reserve_margin_pct', 15);

  -- Surface the SLA when one is in force, so the operator can see that the fleet
  -- floor is what will actually bind rather than wondering why their number did
  -- not take effect.
  SELECT s.return_reserve_soc_pct INTO v_sla
    FROM ottoq_fleet_operator_slas s
   WHERE s.fleet_operator_id = v_veh.fleet_operator_id AND s.status = 'active'
     AND s.effective_from <= now()
     AND (s.effective_until IS NULL OR s.effective_until > now())
   ORDER BY s.version DESC LIMIT 1;

  BEGIN
    PERFORM ottoq_record_event(
      p_actor_type := 'operator', p_actor_id := p_actor,
      p_event_type := 'vehicle.reserve_changed', p_entity_type := 'vehicle',
      p_entity_id := p_vehicle_id, p_depot_id := v_veh.home_depot_id,
      p_payload := jsonb_build_object('from', v_prev, 'to', p_threshold),
      p_severity := 'info', p_ingest_source := 'production', p_data_source := 'production');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object(
    'ok', true,
    'vehicle', v_veh.display_name,
    'threshold_pct', p_threshold,
    'previous_pct', v_prev,
    'effective_reserve_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()),
    'reserve_margin_pct', v_margin,
    'effective_recall_pct', ottoq_effective_reserve_soc(p_vehicle_id, now()) + v_margin,
    'fleet_sla_reserve_pct', v_sla);
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_prime_deployment(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_fraction numeric DEFAULT 0.92)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE
  v_run ottoq_sim_runs%ROWTYPE; v_total INTEGER; v_count INTEGER := 0; v_vehicle RECORD;
  v_seed BIGINT; v_planned NUMERIC; v_elapsed NUMERIC; v_remaining NUMERIC;
  v_dispatched TIMESTAMPTZ; v_return TIMESTAMPTZ; v_did UUID;
  v_limit INTEGER; v_pool INTEGER;
  -- STAGGER (2026-08-02)
  v_frac NUMERIC; v_inbound_frac NUMERIC; v_k INTEGER := 0; v_eta NUMERIC;
  v_lead NUMERIC; v_inbound INTEGER := 0; v_j INTEGER := 0; v_is_inbound BOOLEAN;
  v_fp_src TEXT := ''; v_fp TEXT; v_off NUMERIC;
BEGIN
  SELECT * INTO v_run FROM ottoq_sim_runs WHERE sim_run_id = p_sim_run_id;
  IF NOT FOUND THEN RETURN 0; END IF;
  v_seed := abs(hashtextextended(COALESCE(v_run.random_seed, 42)::text || 'prime', 11));
  PERFORM set_config('ottoq.skip_wash_bump', '1', true); -- boot prime <> a deploy cycle
  SELECT COUNT(*) INTO v_total FROM vehicles WHERE home_depot_id = v_run.depot_id AND category = 'autonomous';

  -- the target IS the cap now, not just a sizing hint for the seed
  v_limit := GREATEST(0, LEAST(v_total, CEIL(v_total * COALESCE(p_fraction, 0.92))::int));

  -- ─────────────────────────────────────────────────────────────────────────────
  -- BOOT-PRIME STAGGER (2026-08-02). WHY, precisely:
  --
  --  (1) Returns in this world are NEED-driven, not timer-driven -- the trigger that
  --      actually fires is 'service_interval_due' in ottoq_evaluate_return_need
  --      (measured: 22 of 23 real returns on run 55206b42, 50 of 51 on b3755871).
  --      So spreading scheduled_return_at alone does nothing for arrivals.
  --  (2) THE DEAD FRONT IS STRUCTURAL, NOT STOCHASTIC. Every primed vehicle booted
  --      'active'. A vehicle can only arrive return_eta_minutes (policy, 30) AFTER it
  --      decides to return, and nothing boots already inbound -- so the first ~30
  --      sim-min of every run were arrival-free BY CONSTRUCTION, which is exactly the
  --      2 of 10 empty buckets on the cert run.
  --
  -- THE FIX, in two deterministic parts:
  --  A. STRATIFIED TRIP MATURITY. Each primed vehicle gets a low-discrepancy position
  --     frac = ((rank-1) + jitter)/n through its own trip, instead of two unrelated
  --     i.i.d. draws. elapsed = planned*frac and remaining = planned*(1-frac), so the
  --     dispatch record is internally COHERENT for the first time (elapsed + remaining
  --     = planned; previously remaining was an independent 0.3x-3.0x draw off planned).
  --  B. INBOUND SLICE. The most-mature tail of the cohort (prime_inbound_fraction,
  --     default 0.30) boots as status='returning' / en_route_to_depot with its
  --     returning_started_at back-dated by a STRATIFIED lead across [0, eta), so their
  --     arrivals land uniformly across the first eta sim-minutes. This is what fills
  --     the structural dead front: at 08:00 a real depot has cars already driving home.
  --
  -- DETERMINISM: every draw is ottoq_sim_seeded_random(v_seed, <stable key>); rank is
  -- row_number() over that same seeded order with vehicle id as an absolute tiebreak;
  -- the fingerprint below is built from RELATIVE minute offsets (never wall-clock), so
  -- two runs of the same seed must produce byte-identical fingerprints.
  -- ─────────────────────────────────────────────────────────────────────────────
  SELECT COUNT(*) INTO v_pool
    FROM vehicles v
   WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous'
     AND v.current_soc >= 80
     AND v.current_state IN ('staged_for_departure','en_route_to_deployment','offline')
     AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_dispatches d
                      WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning'));
  v_limit := LEAST(v_limit, COALESCE(v_pool,0));
  IF v_limit = 0 THEN RETURN 0; END IF;

  v_inbound_frac := LEAST(0.60, GREATEST(0, COALESCE(ottoq_policy_get(p_sim_run_id,'prime_inbound_fraction',0.30), 0.30)));
  v_eta          := GREATEST(1, COALESCE(ottoq_policy_get(p_sim_run_id,'return_eta_minutes',30), 30));
  v_k            := LEAST(v_limit, FLOOR(v_limit * v_inbound_frac)::int);

  FOR v_vehicle IN
    SELECT q.id, q.current_soc, q.fleet_operator_id, q.rn,
           ((q.rn - 1)::numeric + q.jit) / v_limit AS frac
      FROM (
        SELECT v.id, v.current_soc, v.fleet_operator_id,
               row_number() OVER (ORDER BY ottoq_sim_seeded_random(v_seed, 'prime:' || v.id::text), v.id) AS rn,
               ottoq_sim_seeded_random(v_seed, 'pf:' || v.id::text) AS jit
          FROM vehicles v
         WHERE v.home_depot_id = v_run.depot_id AND v.category = 'autonomous'
           AND v.current_soc >= 80
           AND v.current_state IN ('staged_for_departure','en_route_to_deployment','offline')
           AND NOT EXISTS (SELECT 1 FROM ottoq_vehicle_dispatches d
                            WHERE d.vehicle_id = v.id AND d.sim_run_id = p_sim_run_id AND d.status IN ('active','returning'))
      ) q
     WHERE q.rn <= v_limit
     ORDER BY q.rn
  LOOP
    v_planned := GREATEST(1,
        COALESCE(ottoq_sample_calibrated('trip_duration_minutes','global', v_seed, 'pt:'||v_vehicle.id::text), 30)
      * (2 + ottoq_sim_seeded_random(v_seed, 'pm:'||v_vehicle.id::text) * 6)
      * ottoq_profile_rate_mult(p_sim_run_id, 'trip_duration'));

    v_frac      := LEAST(0.999, GREATEST(0, v_vehicle.frac));
    v_elapsed   := v_planned * v_frac;
    v_remaining := v_planned * (1 - v_frac);
    v_is_inbound := (v_vehicle.rn > v_limit - v_k);
    v_did := gen_random_uuid();

    IF v_is_inbound THEN
      v_j    := v_j + 1;
      -- stratified lead so the slice's arrivals tile [now, now + eta) evenly
      v_lead := v_eta * ((v_j - 1)::numeric + ottoq_sim_seeded_random(v_seed, 'pl:'||v_vehicle.id::text)) / GREATEST(v_k,1);
      -- a car cannot have started driving home before it was dispatched
      v_elapsed    := GREATEST(v_elapsed, v_lead + 1);
      v_dispatched := p_sim_clock_now - (v_elapsed || ' minutes')::interval;
      v_return     := p_sim_clock_now + ((v_eta - v_lead) || ' minutes')::interval;

      INSERT INTO ottoq_vehicle_dispatches (dispatch_id, vehicle_id, sim_run_id, fleet_operator_id,
        dispatched_at, scheduled_return_at, planned_duration_min, soc_at_dispatch_pct, status,
        returning_started_at, return_eta_minutes, eta_refreshed_at, eta_source,
        return_trigger, return_evidence)
      VALUES (v_did, v_vehicle.id, p_sim_run_id, v_vehicle.fleet_operator_id,
        v_dispatched, v_return, v_planned, v_vehicle.current_soc, 'returning',
        p_sim_clock_now - (v_lead || ' minutes')::interval, v_eta,
        -- 0321: the t=0 fixture, which was never a forecast. Labelled so a
        -- reader can tell "the fixture put 30 here" from "the computation
        -- returned 30" -- db/checks/0240 found 38 rows where they could not.
        p_sim_clock_now, 'fixture:prime_deployment', 'prime_inbound',
        jsonb_build_object('boot_prime', true, 'stratum', v_j, 'strata', v_k,
                           'lead_min', round(v_lead,3), 'eta_min', v_eta,
                           'arrives_in_min', round(v_eta - v_lead, 3)));

      UPDATE vehicles SET current_state = 'en_route_to_depot'::vehicle_state,
             config = (COALESCE(config, '{}'::jsonb) - 'service_manifest' - 'service_manifest_meta'),
             last_state_change = p_sim_clock_now, current_stall_id = NULL
       WHERE id = v_vehicle.id;
      v_inbound := v_inbound + 1;
    ELSE
      v_dispatched := p_sim_clock_now - (v_elapsed   || ' minutes')::interval;
      v_return     := p_sim_clock_now + (v_remaining || ' minutes')::interval;

      INSERT INTO ottoq_vehicle_dispatches (dispatch_id, vehicle_id, sim_run_id, fleet_operator_id,
        dispatched_at, scheduled_return_at, planned_duration_min, soc_at_dispatch_pct, status)
      VALUES (v_did, v_vehicle.id, p_sim_run_id, v_vehicle.fleet_operator_id,
        v_dispatched, v_return, v_planned, v_vehicle.current_soc, 'active');

      UPDATE vehicles SET current_state = 'deployed'::vehicle_state,
             config = (COALESCE(config, '{}'::jsonb) - 'service_manifest' - 'service_manifest_meta'),
             last_state_change = p_sim_clock_now, current_stall_id = NULL
       WHERE id = v_vehicle.id;
    END IF;

    -- SEED-DETERMINISM FINGERPRINT: relative minute offsets only, never wall clock.
    v_off   := round(EXTRACT(EPOCH FROM (v_return - p_sim_clock_now))/60.0, 3);
    v_fp_src := v_fp_src || v_vehicle.id::text || ':'
                || CASE WHEN v_is_inbound THEN 'R' ELSE 'A' END || ':' || v_off::text || '|';
    v_count := v_count + 1;
  END LOOP;

  v_fp := md5(v_fp_src);

  IF v_count > 0 THEN
    UPDATE ottoq_sim_runs
       SET payload = COALESCE(payload,'{}'::jsonb) || jsonb_build_object('boot_prime_stagger',
             jsonb_build_object('ok', true, 'primed', v_count, 'inbound', v_inbound,
               'inbound_fraction', v_inbound_frac, 'eta_min', v_eta, 'pool', v_pool,
               'cap', v_limit, 'seed', v_run.random_seed, 'prime_fingerprint', v_fp))
     WHERE sim_run_id = p_sim_run_id;

    PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'twin_prime_deployment',
      p_event_type := 'twin.deployment_primed', p_entity_type := 'system',
      p_payload := jsonb_build_object('count', v_count, 'fleet', v_total, 'fraction', p_fraction,
        'cap', v_limit, 'inbound', v_inbound, 'inbound_fraction', v_inbound_frac,
        'eta_min', v_eta, 'prime_fingerprint', v_fp, 'stagger', 'stratified_v1'),
      p_severity := 'info', p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
  END IF;
  RETURN v_count;
END;
$function$;

CREATE OR REPLACE FUNCTION twin.ottoq_sim_departure_recheck(p_sim_run_id uuid, p_sim_clock_now timestamp with time zone, p_depot_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'twin', 'ottoq', 'public', 'extensions'
AS $function$
DECLARE v_rec record; v_remedy text; v_n int := 0; v_back int := 0;
        v_rec0 record; v_card text[]; v_card_n int := 0; v_early int := 0; v_card_cars jsonb := '[]'::jsonb;   -- 0866
        v_moved jsonb := '[]'::jsonb; v_back_cars jsonb := '[]'::jsonb;
BEGIN
  -- 0866 (CLAUDE.md rule 9, G554). (0) Once a visit, when its car is charging, the needs card's must-do work that the
  -- visit does not carry goes on it (public.ottoq_card_work_mark, opening no visit), so a software update or an item
  -- retrieval runs during the charge, as the visit's own digital and cabin work does, and the visit holds the car until
  -- it is done. A visit read is stamped in meta.card_work and not read here again. The departure test reads the card as
  -- well, so a must-do the card raises later in the visit, or for a car with no visit, still holds the car, and (1) below
  -- puts that work on a visit.
  FOR v_rec0 IN
    SELECT v.id
      FROM vehicles v
      JOIN LATERAL (SELECT n.meta FROM ottoq_visit_needs n
                     WHERE n.vehicle_id = v.id AND n.sim_run_id = p_sim_run_id AND n.status IN ('open', 'in_progress')
                     ORDER BY n.created_at DESC, n.visit_key DESC LIMIT 1) vn ON true
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state IN ('charging_dcfc', 'charging_l2')
       AND NOT (COALESCE(vn.meta, '{}'::jsonb) ? 'card_work')
     ORDER BY v.id
  LOOP
    v_card := public.ottoq_card_work_mark(p_sim_run_id, p_depot_id, v_rec0.id, p_sim_clock_now, false);
    IF cardinality(v_card) > 0 THEN
      v_early := v_early + 1;
      v_card_cars := v_card_cars || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec0.id,
                       'svcs', to_jsonb(v_card), 'when', 'charging'));
    END IF;
  END LOOP;

  -- 0543 (CLAUDE.md rule 9). (1) A car in staged_for_departure (or staged and 'ready') that is not departure-clear
  -- was staged to leave too early. It goes back to what it needs. Below its charge target - 1: need_charge, and the
  -- charge cursor takes it to the next free charger. Service-bay work: need_service. Wash or detail work: need_deploy,
  -- where the readiness gate holds it and the bay admission takes it from staging. Until then it stays where it is
  -- parked, which is the temporary parking. In-place work (cabin, exterior, digital) is left to finish where the car
  -- is, and a charge step at target - 1 is the flow contract's to close; the dispatchers wait for both.
  FOR v_rec IN
    SELECT v.id, v.current_soc, v.config, public.ottoq_effective_target_soc_at(v.id, p_sim_clock_now) AS tgt,
           o.open_svcs, o.open_svc_bay, o.open_wash_detail
      FROM vehicles v
      CROSS JOIN LATERAL (
        SELECT COALESCE(array_agg(DISTINCT a->>'svc' ORDER BY a->>'svc'), ARRAY[]::text[]) AS open_svcs,
               COALESCE(bool_or(cp.lane = 'service_bay'), false)           AS open_svc_bay,
               COALESCE(bool_or(cp.lane IN ('wash_bay', 'detail')), false) AS open_wash_detail
          FROM ottoq_visit_needs vn
          CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
          LEFT JOIN service_cadence_policy cp ON cp.svc = a->>'svc' AND cp.is_active
         WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id AND vn.status IN ('open', 'in_progress')
           AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled')
           AND a->>'svc' <> 'readiness_check') o
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND (v.current_state = 'staged_for_departure'
            OR (v.current_state = 'staged_awaiting_service' AND COALESCE(v.config->>'svc_step', 'ready') = 'ready'))
       AND NOT public.ottoq_departure_clear(v.id, p_sim_run_id, p_sim_clock_now, false)
     ORDER BY v.id
  LOOP
    -- 0866 (rule 9, G554): the needs card's must-do work that no open visit carries goes on the visit first (a visit is
    -- opened for a car with none), so the visit machinery does it and the visit holds the car: in-place work (a software
    -- update, an item retrieval) where the car stands, as below; bay work through the remedies below.
    v_card := public.ottoq_card_work_mark(p_sim_run_id, p_depot_id, v_rec.id, p_sim_clock_now, true);
    IF cardinality(v_card) > 0 THEN
      v_card_n := v_card_n + 1;
      v_card_cars := v_card_cars || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec.id,
                       'svcs', to_jsonb(v_card), 'when', 'staged'));
    END IF;
    v_remedy := CASE
                  -- 0555 (G290): an open vehicle fault first. The repair comes before the charge.
                  WHEN public.ottoq_vehicle_fault_open(v_rec.config)                 THEN 'need_service'
                  WHEN v_rec.current_soc IS NULL OR v_rec.current_soc < v_rec.tgt - 1 THEN 'need_charge'
                  WHEN v_rec.open_svc_bay                                           THEN 'need_service'
                  WHEN v_rec.open_wash_detail                                       THEN 'need_deploy'
                  -- 0845 (rule 9): a tire job owed that no visit carries, only the needs card. The card's seat, section (4b)
                  -- of the decide tick, takes a car only from staged_awaiting_service: without this the car stood
                  -- here, refused at departure and never seated.
                  WHEN public.ottoq_tire_job_owed(v_rec.id, p_sim_clock_now)        THEN 'need_service'
                  -- 0866 (G554): the needs card's bay work just put on the visit, as the visit's own bay work above
                  WHEN EXISTS (SELECT 1 FROM service_cadence_policy cp
                                WHERE cp.svc = ANY (v_card) AND cp.is_active AND cp.lane = 'service_bay')
                                                                                    THEN 'need_service'
                  WHEN EXISTS (SELECT 1 FROM service_cadence_policy cp
                                WHERE cp.svc = ANY (v_card) AND cp.is_active AND cp.lane IN ('wash_bay', 'detail'))
                                                                                    THEN 'need_deploy'
                  ELSE NULL END;
    CONTINUE WHEN v_remedy IS NULL;
    -- 0555 (G290): the repair goes on the card before the car is staged for the service bay, so the bay has the work to
    -- do and to credit.
    IF public.ottoq_vehicle_fault_open(v_rec.config) THEN
      PERFORM ottoq.ottoq_add_fault_repair(p_sim_run_id, p_depot_id, v_rec.id, p_sim_clock_now);
    END IF;
    UPDATE vehicles
       SET current_state = 'staged_awaiting_service'::vehicle_state, last_state_change = p_sim_clock_now,
           config = jsonb_set(COALESCE(config, '{}'::jsonb), '{svc_step}', to_jsonb(v_remedy))
                    || jsonb_build_object('departure_hold', jsonb_build_object(
                         'at', p_sim_clock_now, 'run', p_sim_run_id, 'remedy', v_remedy,
                         'card_work', to_jsonb(v_card),
                         'soc', v_rec.current_soc, 'target_soc', v_rec.tgt, 'open', to_jsonb(v_rec.open_svcs)))
     WHERE id = v_rec.id;
    v_n := v_n + 1;
    v_moved := v_moved || jsonb_build_array(jsonb_build_object('vehicle_id', v_rec.id, 'remedy', v_remedy,
                 'card_work', to_jsonb(v_card),
                 'soc', v_rec.current_soc, 'target_soc', v_rec.tgt, 'open', to_jsonb(v_rec.open_svcs)));
  END LOOP;

  -- (2) A car waiting for a charger it no longer needs (at its target - 1, no charge step open) goes back to the
  -- readiness gate, which routes it to what it needs next or releases it. The charge cursor takes a car only below
  -- its target - 1, and nothing else takes a car off need_charge.
  WITH back AS (
    UPDATE vehicles v
       SET config = jsonb_set(COALESCE(v.config, '{}'::jsonb), '{svc_step}', to_jsonb('need_deploy'::text))
     WHERE v.home_depot_id = p_depot_id AND v.category = 'autonomous'
       AND v.current_state = 'staged_awaiting_service' AND v.config->>'svc_step' = 'need_charge'
       AND COALESCE(v.current_soc >= public.ottoq_effective_target_soc_at(v.id, p_sim_clock_now) - 1, false)
       AND NOT EXISTS (SELECT 1 FROM ottoq_visit_needs vn
                         CROSS JOIN LATERAL jsonb_array_elements(vn.atoms) a
                        WHERE vn.vehicle_id = v.id AND vn.sim_run_id = p_sim_run_id
                          AND vn.status IN ('open', 'in_progress')
                          AND a->>'svc' = 'charge' AND COALESCE(a->>'status', 'pending') NOT IN ('done', 'cancelled'))
    RETURNING v.id, v.current_soc)
  SELECT count(*), COALESCE(jsonb_agg(jsonb_build_object('vehicle_id', b.id, 'soc', b.current_soc) ORDER BY b.id), '[]'::jsonb)
    INTO v_back, v_back_cars FROM back b;

  IF v_n + v_back + v_card_n + v_early > 0 THEN
    PERFORM ottoq_record_event(p_actor_type := 'ottoq_engine', p_actor_id := 'departure_recheck',
      p_event_type := 'twin.departure_recheck', p_entity_type := 'depot', p_entity_id := p_depot_id,
      p_payload := jsonb_build_object('rerouted', v_n, 'cars', v_moved,
        'card_work_staged', v_card_n, 'card_work_charging', v_early, 'card_work_cars', v_card_cars,
        'back_to_gate', v_back, 'back_cars', v_back_cars,
        'note', 'a car staged to leave that is not finished goes back to its charge or bay; a car that no longer needs '
                || 'a charge goes back to the gate (CLAUDE.md rule 9)'),
      p_severity := CASE WHEN v_n > 0 THEN 'warning' ELSE 'info' END,
      p_ingest_source := 'twin', p_data_source := 'twin', p_sim_run_id := p_sim_run_id);
  END IF;
  RETURN v_n + v_back;
END;
$function$;


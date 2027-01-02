-- ============================================================================
-- check-drift.sql  —  THE SMOKE ALARM
-- ============================================================================
-- Question this answers, in one sentence:
--   "Has anything been applied to the live OTTO-Q brain that is NOT represented
--    by a committed migration file in this repo?"
--
-- READ-ONLY. This script never writes, never creates, never drops. It is safe
-- to run at any time, including during a live demo.
-- It does NOT touch ottoq_events (9 GB of an 11 GB database).
--
-- ---------------------------------------------------------------------------
-- HOW TO RUN IT
-- ---------------------------------------------------------------------------
--   1. Open the Supabase SQL editor for project gxdrcyphqjzjsuhxuqtg
--      ("otto-q-core"), paste this whole file, and run it.
--   OR run it through the Supabase MCP `execute_sql` tool.
--   2. Read the RESULT column top to bottom. Row 1 is the verdict.
--
-- ---------------------------------------------------------------------------
-- WHY THE MANIFEST IS EMBEDDED IN THIS FILE (the design decision)
-- ---------------------------------------------------------------------------
-- SQL cannot read the filesystem, so it cannot see db/migrations/ by itself.
-- Two options were considered:
--
--   (a) Keep a separate committed manifest (APPLIED.tsv) and paste it in.
--       Rejected: two places to update = they drift from each other, and the
--       drift checker drifting is the worst possible failure.
--
--   (b) THE FILES ARE THE SOURCE OF TRUTH. Every migration file declares its
--       own applied version in its header:
--           -- migration-version: 20260804153000
--           -- migration-name:    p3_short_name
--       `scripts/gen-drift-sql.sh` scrapes those headers straight out of
--       db/migrations/*.sql and rewrites the GENERATED MANIFEST block below,
--       in place. You then commit this file along with the migration.
--
-- (b) was chosen. One source of truth (the migration files), one command to
-- refresh, and the refreshed file is committed — so the manifest itself is
-- reviewable in a diff.
--
--   To refresh:  bash scripts/gen-drift-sql.sh
--
-- Do not hand-edit the GENERATED MANIFEST block. If you do, the generator will
-- overwrite you on the next run, and for one commit the smoke alarm will have
-- been lying.
--
-- ---------------------------------------------------------------------------
-- WHAT THIS CHECK CANNOT SEE — read this, it matters
-- ---------------------------------------------------------------------------
-- Sections A/B/C compare the repo against the LEDGER
-- (supabase_migrations.schema_migrations). The ledger is only written when a
-- change is applied AS a migration (Supabase CLI, the MCP apply_migration tool,
-- or the dashboard's migration path).
--
-- A CREATE OR REPLACE typed straight into the SQL editor changes the brain and
-- writes NO ledger row at all. Sections A/B/C are blind to that by construction.
-- Section D is the backstop for it: it compares the live count of user-defined
-- routines against the counts this repo's baseline recorded. If A and B are
-- clean but D disagrees, somebody edited the brain outside the migration path.
--
-- Section D is a coarse detector — it counts routines, it does not compare their
-- bodies. A same-count body edit still slips past it. The real fix for that is
-- re-exporting db/baseline/ periodically and diffing. Stated plainly so nobody
-- mistakes a green Section D for a guarantee.
--
-- Edge functions are not in Postgres and cannot be checked from SQL at all.
-- See scripts/APPLYING.md for the edge-function procedure.
-- ============================================================================

WITH
-- ---------------------------------------------------------------------------
-- The baseline cut. Everything applied at or before this ledger version is
-- represented by db/baseline/ (the 2026-08-04 snapshot), NOT by a migration
-- file, and is therefore not drift. This is the 621st and newest row that
-- existed when the baseline was taken.
-- Only change this line when db/baseline/ is genuinely re-exported.
-- ---------------------------------------------------------------------------
cut(baseline_through, baseline_rows) AS (
  VALUES ('20260803210034'::text, 621)
),

-- ---------------------------------------------------------------------------
-- The repo's migration files. Generated — see the header.
-- ---------------------------------------------------------------------------
repo_manifest(version, name, file) AS (
  VALUES
-- >>> BEGIN GENERATED MANIFEST — do not edit by hand; run scripts/gen-drift-sql.sh
    ('20260804140958'::text, 'approval_gate_decider'::text, '0002_approval_gate_decider.sql'::text),
    ('20260804183836'::text, 'bay_work_recovery'::text, '0003_bay_work_recovery.sql'::text),
    ('20260804232058'::text, 'close_ledger_loop'::text, '0004_close_ledger_loop.sql'::text),
    ('20260805020029'::text, 'inspection_and_condition_resets'::text, '0005_inspection_and_condition_resets.sql'::text),
    ('20260805142711'::text, 'slim_writes_and_arm_retention'::text, '0006_slim_writes_and_arm_retention.sql'::text),
    ('20260805032907'::text, 'add_site_energy_snapshots_created_at_idx'::text, '0007_add_site_energy_snapshots_created_at_idx.sql'::text),
    ('20260805230731'::text, 'soil_gate_and_retention_walk'::text, '0008_soil_gate_and_retention_walk.sql'::text),
    ('20260806030248'::text, 'honest_completion_and_eta'::text, '0009_honest_completion_and_eta.sql'::text),
    ('20260806223619'::text, 'unify_depot_layout'::text, '0010_unify_depot_layout.sql'::text),
    ('20260806231121'::text, 'forward_bay_reservation_at_return_signal'::text, '0011_forward_bay_reservation_at_return_signal.sql'::text),
    ('20260807001645'::text, 'tick_cost_and_metronome_ceiling'::text, '0012_tick_cost_and_metronome_ceiling.sql'::text),
    ('20260807002716'::text, 'metronome_guard_reads_the_real_timeout'::text, '0013_metronome_guard_reads_the_real_timeout.sql'::text),
    ('20260807005437'::text, 'bay_binding_witness'::text, '0014_bay_binding_witness.sql'::text),
    ('20260807013120'::text, 'early_activation_and_untagged_event_flood'::text, '0015_early_activation_and_untagged_event_flood.sql'::text),
    ('20260807015854'::text, 'bay_seat_writes_the_twin_service_timer'::text, '0016_bay_seat_writes_the_twin_service_timer.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'stop_is_two_phase_so_a_run_can_always_be_stopped'::text, '0017_stop_is_two_phase_so_a_run_can_always_be_stopped.sql'::text),
    ('20260808041455'::text, 'rider_flagged_cleaning_recall'::text, '0018_rider_flagged_cleaning_recall.sql'::text),
    ('20260808153457'::text, 'rider_flag_holds_the_vehicle'::text, '0019_rider_flag_holds_the_vehicle.sql'::text),
    ('20260808165323'::text, 'rider_flag_consume_and_place_is_atomic'::text, '0020_rider_flag_consume_and_place_is_atomic.sql'::text),
    ('20260808170813'::text, 'one_vehicle_one_stall'::text, '0021_one_vehicle_one_stall.sql'::text),
    ('20260808182226'::text, 'a_run_owns_its_rows'::text, '0022_a_run_owns_its_rows.sql'::text),
    ('20260808193142'::text, 'a_finished_run_is_read_only'::text, '0023_a_finished_run_is_read_only.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'run_governor_auto_stop'::text, '0025_run_governor_auto_stop.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'fix_staging_sort'::text, '0026_fix_staging_sort.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'shift_east_column'::text, '0027_shift_east_column.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'wash_monte_carlo'::text, '0028_wash_monte_carlo.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'reassignment_guard'::text, '0029_reassignment_guard.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'geometry_guard_db'::text, '0030_geometry_guard_db.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'geometry_guard_minimal'::text, '0031_geometry_guard_minimal.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'cuopt_batch_enactment'::text, '0032_cuopt_batch_enactment.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'reservation_gc'::text, '0033_reservation_gc.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'revert_0005_condition_resets_part2'::text, '0034_revert_0005_condition_resets_part2.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'drop_decorative_column'::text, '0035_drop_decorative_column.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'refusal_path'::text, '0036_refusal_path.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'purge_orphans'::text, '0037_purge_orphans.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'drop_ottoq_recommendations'::text, '0038_drop_ottoq_recommendations.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'ottoq_boundary'::text, '0039_ottoq_boundary.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'restore_tick_pipeline'::text, '0040_restore_tick_pipeline.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'fix_metronome_ceiling'::text, '0041_fix_metronome_ceiling.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'cleanup_orphan_data'::text, '0042_cleanup_orphan_data.sql'::text),
    ('20260819161838'::text, 'schema_v2_service_objects'::text, '0043_schema_v2_service_objects.sql'::text),
    ('20260819161926'::text, 'canonical_kpis'::text, '0044_canonical_kpis.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819185342'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819185611'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819185759'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819190050'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819190142'::text, 'twin_determinism_and_playback'::text, '0045_twin_determinism_and_playback.sql'::text),
    ('20260819190226'::text, 'site_alpha_pack_classes'::text, '0046_site_alpha_pack_classes.sql'::text),
    ('20260819192606'::text, 'twin_determinism_charge_session_salts'::text, '0047_twin_determinism_charge_session_salts.sql'::text),
    ('20260819210107'::text, 'twin_service_flow_admit_order_and_deal_salts'::text, '0048_twin_service_flow_admit_order_and_deal_salts.sql'::text),
    ('20260819211753'::text, 'twin_arm_refuse_move_clock_domain'::text, '0049_twin_arm_refuse_move_clock_domain.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('20260819221057'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('20260819221205'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('20260819221507'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('20260819221603'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('20260819221809'::text, 'twin_deterministic_cursor_order'::text, '0050_twin_deterministic_cursor_order.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'twin_assigner_salt_and_tiebreak'::text, '0051_twin_assigner_salt_and_tiebreak.sql'::text),
    ('20260819231755'::text, 'twin_assigner_salt_and_tiebreak'::text, '0051_twin_assigner_salt_and_tiebreak.sql'::text),
    ('20260819231841'::text, 'twin_assigner_salt_and_tiebreak'::text, '0051_twin_assigner_salt_and_tiebreak.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'twin_holdout_and_comms_run_relative_salts'::text, '0052_twin_holdout_and_comms_run_relative_salts.sql'::text),
    ('20260819233610'::text, 'twin_holdout_and_comms_run_relative_salts'::text, '0052_twin_holdout_and_comms_run_relative_salts.sql'::text),
    ('20260819233630'::text, 'twin_holdout_and_comms_run_relative_salts'::text, '0052_twin_holdout_and_comms_run_relative_salts.sql'::text),
    ('20260820014345'::text, 'benchmark_reset_config_residue'::text, '0053_benchmark_reset_config_residue.sql'::text),
    ('20260820031245'::text, 'run_stable_cursor_order_full_sweep'::text, '0054_run_stable_cursor_order_full_sweep.sql'::text),
    ('20260820040308'::text, 'manifest_run_relative_draw_salt'::text, '0055_manifest_run_relative_draw_salt.sql'::text),
    ('20260820042552'::text, 'cuopt_propose_enabled_cert_quiesce'::text, '0056_cuopt_propose_enabled_cert_quiesce.sql'::text),
    ('20260820121029'::text, 'vehicle_state_trigger_preserve_caller_clock'::text, '0057_vehicle_state_trigger_preserve_caller_clock.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'variability_card_run_stable_draw_scope'::text, '0058_variability_card_run_stable_draw_scope.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'refusal_reactor_run_stable_order'::text, '0059_refusal_reactor_run_stable_order.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'confirm_and_selection_run_stable_order'::text, '0060_confirm_and_selection_run_stable_order.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'state_stamp_default_is_sim_domain'::text, '0061_state_stamp_default_is_sim_domain.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'confirm_supersede_total_order'::text, '0062_confirm_supersede_total_order.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'booking_pick_total_order'::text, '0063_booking_pick_total_order.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'hold_outlives_its_command'::text, '0064_hold_outlives_its_command.sql'::text),
    ('20260822004802'::text, 'cert_arm_pinned_sim_start'::text, '0065_cert_arm_pinned_sim_start.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'one_begin_charge_per_enactment'::text, '0066_one_begin_charge_per_enactment.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'greedy_stall_pick_total_order_and_sim_domain'::text, '0067_greedy_stall_pick_total_order_and_sim_domain.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'proposer_never_reuses_another_vehicles_hold'::text, '0068_proposer_never_reuses_another_vehicles_hold.sql'::text),
    ('20260822200504'::text, 'cert_arm_finish_releases_tethers'::text, '0069_cert_arm_finish_releases_tethers.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'cert_arm_start_pins_the_world'::text, '0070_cert_arm_start_pins_the_world.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'cert_arm_step_raises_on_short_advance'::text, '0071_cert_arm_step_raises_on_short_advance.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'cert_arm_step_null_safe_run_guard'::text, '0072_cert_arm_step_null_safe_run_guard.sql'::text),
    ('20260829160154'::text, 'provenance_says_what_it_is'::text, '0073_provenance_says_what_it_is.sql'::text),
    ('20260829160215'::text, 'the_archive_carries_its_key'::text, '0074_the_archive_carries_its_key.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'deploy_decision_idempotency'::text, '0075_deploy_decision_idempotency.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'command_reason_codes'::text, '0076_command_reason_codes.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'revert_reason_code_on_commands'::text, '0078_revert_reason_code_on_commands.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'activity_feed'::text, '0079_activity_feed.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'charge_first_mutual_exclusion'::text, '0080_charge_first_mutual_exclusion.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'bay_routing_seats_the_vehicle'::text, '0081_bay_routing_seats_the_vehicle.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'wash_hours_clock_backstop'::text, '0082_wash_hours_clock_backstop.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'deep_clean_cabin_condition'::text, '0083_deep_clean_cabin_condition.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'deep_clean_flag_ordering'::text, '0084_deep_clean_flag_ordering.sql'::text),
    ('UNVERIFIED-NO-LEDGER-ROW'::text, 'wash_must_do_flag_reconciliation'::text, '0085_wash_must_do_flag_reconciliation.sql'::text),
    ('20260829162450'::text, 'refusals_carry_their_reason'::text, '0086_refusals_carry_their_reason.sql'::text),
    ('20260829162640'::text, 'no_command_left_dangling'::text, '0087_no_command_left_dangling.sql'::text),
    ('20260829162810'::text, 'occupied_refusals_reach_the_conflict_ledger'::text, '0088_occupied_refusals_reach_the_conflict_ledger.sql'::text),
    ('20260829164021'::text, 'a_leg_closes_with_its_work'::text, '0089_a_leg_closes_with_its_work.sql'::text),
    ('20260829164858'::text, 'cuopt_enactments_carry_their_verb'::text, '0090_cuopt_enactments_carry_their_verb.sql'::text),
    ('20260829165759'::text, 'the_kernel_defends_the_verb'::text, '0091_the_kernel_defends_the_verb.sql'::text),
    ('20260829171141'::text, 'events_carry_their_run'::text, '0092_events_carry_their_run.sql'::text),
    ('20260829171749'::text, 'a_run_leaves_no_plan_residue'::text, '0093_a_run_leaves_no_plan_residue.sql'::text),
    ('20260829171855'::text, 'canonical_means_constant_not_null'::text, '0094_canonical_means_constant_not_null.sql'::text),
    ('20260829172404'::text, 'the_reset_keeps_a_whitelist_not_a_blacklist'::text, '0095_the_reset_keeps_a_whitelist_not_a_blacklist.sql'::text),
    ('20260829172453'::text, 'target_soc_pins_to_the_seeded_constant'::text, '0096_target_soc_pins_to_the_seeded_constant.sql'::text),
    ('20260829173602'::text, 'no_approval_outlives_its_run'::text, '0097_no_approval_outlives_its_run.sql'::text),
    ('20260829214014'::text, 'the_drain_admission_is_not_a_coin_flip'::text, '0098_the_drain_admission_is_not_a_coin_flip.sql'::text),
    ('20260829214918'::text, 'the_latest_need_is_not_a_heap_order'::text, '0099_the_latest_need_is_not_a_heap_order.sql'::text),
    ('20260829215922'::text, 'service_flow_admissions_close_their_order'::text, '0100_service_flow_admissions_close_their_order.sql'::text),
    ('20260829222635'::text, 'natural_completion_finalizes'::text, '0101_natural_completion_finalizes.sql'::text),
    ('20260829222909'::text, 'finalize_at_the_driver_not_mid_world'::text, '0102_finalize_at_the_driver_not_mid_world.sql'::text),
    ('20260829223107'::text, 'the_live_completion_seam'::text, '0103_the_live_completion_seam.sql'::text),
    ('20260829230116'::text, 'the_tech_verdict_is_not_a_coin_from_another_run'::text, '0104_the_tech_verdict_is_not_a_coin_from_another_run.sql'::text),
    ('20260829230554'::text, 'the_cert_run_quiesces_the_llm_proposer'::text, '0105_the_cert_run_quiesces_the_llm_proposer.sql'::text),
    ('20260829231202'::text, 'the_production_brain_stands_off_a_cert_run'::text, '0106_the_production_brain_stands_off_a_cert_run.sql'::text),
    ('20260830034718'::text, 'the_run_draws_its_own_world'::text, '0107_the_run_draws_its_own_world.sql'::text),
    ('20260830035542'::text, 'the_atom_admission_closes_its_order'::text, '0108_the_atom_admission_closes_its_order.sql'::text),
    ('20260830040601'::text, 'the_watermark_does_not_outlive_its_run'::text, '0109_the_watermark_does_not_outlive_its_run.sql'::text),
    ('20260830042119'::text, 'the_one_command_determinism_check'::text, '0110_the_one_command_determinism_check.sql'::text),
    ('20260830042328'::text, '0110b_pair_verdict_within_status_vocabulary'::text, '0110b_pair_verdict_within_status_vocabulary.sql'::text),
    ('20260830043106'::text, 'the_production_session_lifecycle'::text, '0111_the_production_session_lifecycle.sql'::text),
    ('20260830043153'::text, 'the_agent_gate_is_a_policy'::text, '0112_the_agent_gate_is_a_policy.sql'::text),
    ('20260830044116'::text, 'the_switch_must_exist_before_it_can_be_off'::text, '0113_the_switch_must_exist_before_it_can_be_off.sql'::text),
    ('20260830050414'::text, 'the_release_takes_its_shape_from_the_feed'::text, '0114_the_release_takes_its_shape_from_the_feed.sql'::text),
    ('20260830052403'::text, 'the_soc_state_belongs_to_the_run'::text, '0115_the_soc_state_belongs_to_the_run.sql'::text),
    ('20260830053720'::text, 'the_reservations_timestamp_dies_with_it'::text, '0116_the_reservations_timestamp_dies_with_it.sql'::text),
    ('20260830055459'::text, 'the_runs_claims_die_with_it'::text, '0117_the_runs_claims_die_with_it.sql'::text),
    ('20260830131520'::text, 'the_clock_of_record_is_the_runs'::text, '0118_the_clock_of_record_is_the_runs.sql'::text),
    ('20260830134026'::text, 'the_coin_had_two_holds'::text, '0119_the_coin_had_two_holds.sql'::text),
    ('20260830135956'::text, 'the_whitelist_kept_a_moving_part'::text, '0120_the_whitelist_kept_a_moving_part.sql'::text),
    ('20260830141928'::text, 'the_odometer_is_dealt_not_inherited'::text, '0121_the_odometer_is_dealt_not_inherited.sql'::text),
    ('20260830142542'::text, 'the_odometer_draw_calls_the_twin'::text, '0121b_the_odometer_draw_calls_the_twin.sql'::text),
    ('20260830165520'::text, 'the_sweep_reads_the_clock_the_stamp_was_written_in'::text, '0122_the_sweep_reads_the_clock_the_stamp_was_written_in.sql'::text),
    ('20260830182110'::text, 'the_latest_need_belongs_to_the_run'::text, '0123_the_latest_need_belongs_to_the_run.sql'::text),
    ('20260830185547'::text, 'the_visit_ledger_belongs_to_the_run'::text, '0124_the_visit_ledger_belongs_to_the_run.sql'::text),
    ('20260830213611'::text, 'the_pair_reads_its_own_boot_state'::text, '0125_the_pair_reads_its_own_boot_state.sql'::text),
    ('20260830213715'::text, 'the_dead_enactor_is_archived'::text, '0126_the_dead_enactor_is_archived.sql'::text),
    ('20260830214923'::text, 'the_teardown_retires_the_interrupted'::text, '0127_the_teardown_retires_the_interrupted.sql'::text),
    ('20260830221659'::text, 'the_adoption_pick_gains_its_content_keys'::text, '0128_the_adoption_pick_gains_its_content_keys.sql'::text),
    ('20260831000801'::text, 'every_pick_orders_itself_completely'::text, '0129_every_pick_orders_itself_completely.sql'::text),
    ('20260831012206'::text, 'the_deferral_queue_orders_itself_completely'::text, '0130_the_deferral_queue_orders_itself_completely.sql'::text),
    ('20260831020239'::text, 'the_matrix_reads_itself_from_the_ledger'::text, '0131_the_matrix_reads_itself_from_the_ledger.sql'::text),
    ('20260831133729'::text, 'the_power_cap_is_a_constraint'::text, '0132_the_power_cap_is_a_constraint.sql'::text),
    ('20260831150515'::text, 'the_energy_path_joins_the_certification'::text, '0133_the_energy_path_joins_the_certification.sql'::text),
    ('20260831182816'::text, 'the_energy_path_reads_only_its_own_run'::text, '0134_the_energy_path_reads_only_its_own_run.sql'::text),
    ('20260831185034'::text, 'the_battery_starts_cold_and_the_fingerprint_sees_it'::text, '0135_the_battery_starts_cold_and_the_fingerprint_sees_it.sql'::text),
    ('20260831202425'::text, 'the_site_limit_is_an_input'::text, '0136_the_site_limit_is_an_input.sql'::text),
    ('20260831231230'::text, 'the_fingerprint_stops_hashing_a_write_timestamp'::text, '0137_the_fingerprint_stops_hashing_a_write_timestamp.sql'::text),
    ('20260901002249'::text, 'the_demand_we_cause_carries_the_run_id'::text, '0138_the_demand_we_cause_carries_the_run_id.sql'::text),
    ('20260901011004'::text, 'the_end_state_is_part_of_the_verdict'::text, '0139_the_end_state_is_part_of_the_verdict.sql'::text),
    ('20260901005506'::text, 'the_matrix_knows_when_it_went_stale'::text, '0140_the_matrix_knows_when_it_went_stale.sql'::text),
    ('20260901010048'::text, 'the_floor_reads_the_ledger_for_every_caller'::text, '0141_the_floor_reads_the_ledger_for_every_caller.sql'::text),
    ('20260901010305'::text, 'a_migration_classifies_itself'::text, '0142_a_migration_classifies_itself.sql'::text),
    ('20260901011644'::text, 'a_short_arm_is_inconclusive_and_a_streak_starts_at_the_floor'::text, '0143_a_short_arm_is_inconclusive_and_a_streak_starts_at_the_floor.sql'::text),
    ('20260901075119'::text, 'the_reset_stamp_leaves_the_wall_clock'::text, '0144_the_reset_stamp_leaves_the_wall_clock.sql'::text),
    ('20260901135321'::text, 'the_preflight_validator_reads_only_its_own_run'::text, '0145_the_preflight_validator_reads_only_its_own_run.sql'::text),
    ('20260901172745'::text, 'the_load_sum_reads_only_its_own_run_and_depot'::text, '0146_the_load_sum_reads_only_its_own_run_and_depot.sql'::text),
    ('20260901182823'::text, 'the_noise_salt_is_not_a_random_id'::text, '0147_the_noise_salt_is_not_a_random_id.sql'::text),
    ('20260901234940'::text, 'the_verdict_sorts_by_every_field_it_hashes_and_hears_the_energy_stream'::text, '0148_the_verdict_sorts_by_every_field_it_hashes_and_hears_the_energy_stream.sql'::text),
    ('20260901235044'::text, 'the_matrix_is_keyed_by_depot_and_reads_the_energy_canon'::text, '0149_the_matrix_is_keyed_by_depot_and_reads_the_energy_canon.sql'::text),
    ('20260902121232'::text, 'the_odometer_sums_only_its_own_run'::text, '0150_the_odometer_sums_only_its_own_run.sql'::text),
    ('20260902121253'::text, 'the_fleet_api_returns_only_production_commands'::text, '0151_the_fleet_api_returns_only_production_commands.sql'::text),
    ('20260902121334'::text, 'the_certification_runs_the_deterministic_core_alone'::text, '0152_the_certification_runs_the_deterministic_core_alone.sql'::text),
    ('20260902124926'::text, 'a_grid_fixture_the_engine_cannot_tell_from_a_depot'::text, '0153_a_grid_fixture_the_engine_cannot_tell_from_a_depot.sql'::text),
    ('20260902125859'::text, 'the_assertion_matched_a_key_only_one_verb_carries'::text, '0154_the_assertion_matched_a_key_only_one_verb_carries.sql'::text),
    ('20260902190425'::text, 'the_site_meter_reports_the_power_that_flowed'::text, '0155_the_site_meter_reports_the_power_that_flowed.sql'::text),
    ('20260902191145'::text, 'a_point_that_fits_beats_a_point_that_starves'::text, '0156_a_point_that_fits_beats_a_point_that_starves.sql'::text),
    ('20260902191331'::text, 'the_assertions_state_the_rule_the_engine_actually_has'::text, '0157_the_assertions_state_the_rule_the_engine_actually_has.sql'::text),
    ('20260902194149'::text, 'the_sixth_kpi_did_the_asset_make_its_due_time'::text, '0158_the_sixth_kpi_did_the_asset_make_its_due_time.sql'::text),
    ('20260902194751'::text, 'wait_or_take_what_fits_is_a_policy_not_a_constant'::text, '0159_wait_or_take_what_fits_is_a_policy_not_a_constant.sql'::text),
    ('20260902195045'::text, 'the_need_check_learns_about_holds_and_reservations'::text, '0160_the_need_check_learns_about_holds_and_reservations.sql'::text),
    ('20260902195148'::text, 'repair_0160_the_anchor_must_be_unique_not_merely_present'::text, '0160r_repair_the_anchor_must_be_unique_not_merely_present.sql'::text),
    ('20260902195819'::text, 'the_grid_can_be_broken_on_purpose_and_must_prove_it'::text, '0161_the_grid_can_be_broken_on_purpose_and_must_prove_it.sql'::text),
    ('20260902200201'::text, 'a_declared_fault_is_part_of_the_seeded_world'::text, '0162_a_declared_fault_is_part_of_the_seeded_world.sql'::text),
    ('20260902200406'::text, 'a_fault_needs_a_clock_and_a_repair_time'::text, '0163_a_fault_needs_a_clock_and_a_repair_time.sql'::text),
    ('20260902200433'::text, 'drop_the_two_arg_grid_fault_overload'::text, '0164_drop_the_two_arg_grid_fault_overload.sql'::text),
    ('20260902200851'::text, 'the_fault_assertion_learns_that_faults_end'::text, '0165_the_fault_assertion_learns_that_faults_end.sql'::text),
    ('20260902201059'::text, 'starved_means_below_its_own_target_not_below_ninety'::text, '0166_starved_means_below_its_own_target_not_below_ninety.sql'::text),
    ('20260902205647'::text, 'the_run_key_hashed_the_outcome_and_the_wait_was_always_zero'::text, '0167_the_run_key_hashed_the_outcome_and_the_wait_was_always_zero.sql'::text),
    ('20260902234153'::text, 'the_kpi_view_recomputed_every_run_to_answer_about_one'::text, '0168_the_kpi_view_recomputed_every_run_to_answer_about_one.sql'::text),
    ('20260903025526'::text, 'the_engine_can_say_it_found_nothing_but_not_that_it_never_looked'::text, '0169_the_engine_can_say_it_found_nothing_but_not_that_it_never_looked.sql'::text),
    ('20260902235023'::text, 'unserved_counted_the_horizon_not_the_engine'::text, '0170_unserved_counted_the_horizon_not_the_engine.sql'::text),
    ('20260902235218'::text, 'the_plan_lookup_reached_back_past_its_own_return'::text, '0171_the_plan_lookup_reached_back_past_its_own_return.sql'::text),
    ('20260903003438'::text, 'a_return_stamped_after_the_run_ended_never_happened'::text, '0172_a_return_stamped_after_the_run_ended_never_happened.sql'::text),
    ('20260903023713'::text, 'the_overnight_planner_had_nashville_baked_in'::text, '0173_the_overnight_planner_had_nashville_baked_in.sql'::text),
    ('20260903024009'::text, 'a_rule_that_cannot_fire_should_not_look_like_one_that_enforces'::text, '0174_a_rule_that_cannot_fire_should_not_look_like_one_that_enforces.sql'::text),
    ('20260903031500'::text, 'the_pair_and_the_scenario_must_name_the_same_world'::text, '0175_the_pair_and_the_scenario_must_name_the_same_world.sql'::text),
    ('20260903034836'::text, 'a_deadline_past_the_end_of_the_run_was_never_missed'::text, '0176_a_deadline_past_the_end_of_the_run_was_never_missed.sql'::text),
    ('20260903113902'::text, 'the_cold_start_guard_looked_at_every_depot'::text, '0177_the_cold_start_guard_looked_at_every_depot.sql'::text),
    ('20260903035049'::text, 'an_asset_that_arrived_on_the_last_tick_never_had_a_turn'::text, '0178_an_asset_that_arrived_on_the_last_tick_never_had_a_turn.sql'::text),
    ('20260903075250'::text, 'the_recorder_wrote_a_status_the_table_refused'::text, '0179_the_recorder_wrote_a_status_the_table_refused.sql'::text),
    ('20260903171637'::text, 'the_watermark_sweep_cleared_every_depot'::text, '0180_the_watermark_sweep_cleared_every_depot.sql'::text),
    ('20260903225200'::text, 'the_teardown_recorded_a_return_that_never_happened'::text, '0181_the_teardown_recorded_a_return_that_never_happened.sql'::text),
    ('20260903225512'::text, 'kpi_one_reported_more_hours_than_the_window_could_hold'::text, '0182_kpi_one_reported_more_hours_than_the_window_could_hold.sql'::text),
    ('20260903230222'::text, 'kpi_two_counted_a_booking_nobody_kept_as_a_turn'::text, '0183_kpi_two_counted_a_booking_nobody_kept_as_a_turn.sql'::text),
    ('20260903230800'::text, 'kpi_four_divided_by_the_same_bad_denominator'::text, '0184_kpi_four_divided_by_the_same_bad_denominator.sql'::text),
    ('20260904013402'::text, 'the_correction_nobody_could_see_from_the_one_command'::text, '0185_the_correction_nobody_could_see_from_the_one_command.sql'::text),
    ('20260904013840'::text, 'the_hours_were_filed_under_a_day_they_did_not_happen_on'::text, '0186_the_hours_were_filed_under_a_day_they_did_not_happen_on.sql'::text),
    ('20260904014708'::text, 'the_kpi_that_scanned_two_and_a_half_million_rows_per_call'::text, '0187_the_kpi_that_scanned_two_and_a_half_million_rows_per_call.sql'::text),
    ('20260904015708'::text, 'the_percentile_that_dropped_its_worst_cases'::text, '0188_the_percentile_that_dropped_its_worst_cases.sql'::text),
    ('20260904015843'::text, 'the_population_reaches_the_command_that_ships_the_number'::text, '0189_the_population_reaches_the_command_that_ships_the_number.sql'::text),
    ('20260904020600'::text, 'the_index_that_closed_the_unattributed_five_seconds'::text, '0190_the_index_that_closed_the_unattributed_five_seconds.sql'::text),
    ('20260904140914'::text, 'a_baseline_to_measure_ourselves_against'::text, '0191_a_baseline_to_measure_ourselves_against.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'an_atom_that_can_be_required_must_be_retirable'::text, '0192_an_atom_that_can_be_required_must_be_retirable.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_eta_was_read_from_every_run_that_ever_dispatched_the_car'::text, '0193_the_eta_was_read_from_every_run_that_ever_dispatched_the_car.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'three_wall_clocks_in_the_world_the_fingerprint_hashes'::text, '0194_three_wall_clocks_in_the_world_the_fingerprint_hashes.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_bay_queue_was_ordered_by_a_number_drawn_fresh_each_run'::text, '0195_the_bay_queue_was_ordered_by_a_number_drawn_fresh_each_run.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'two_flags_that_die_with_the_transaction_and_the_pair_is_one_transaction'::text, '0196_two_flags_that_die_with_the_transaction_and_the_pair_is_one_transaction.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'an_assignment_the_calendar_refused_is_not_an_assignment'::text, '0197_an_assignment_the_calendar_refused_is_not_an_assignment.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'nobody_anonymous_changes_the_world_and_identity_is_the_servers_to_assign'::text, '0198_nobody_anonymous_changes_the_world_and_identity_is_the_servers_to_assign.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_verdict_hears_the_proposers_and_the_floor_hears_every_recert'::text, '0199_the_verdict_hears_the_proposers_and_the_floor_hears_every_recert.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_twin_observes_the_kernel_derives_and_a_real_vehicle_stops_rolling_dice'::text, '0200_the_twin_observes_the_kernel_derives_and_a_real_vehicle_stops_rolling_dice.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_priors_are_part_of_the_world_and_the_verdict_now_names_them'::text, '0201_the_priors_are_part_of_the_world_and_the_verdict_now_names_them.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'every_evaluation_names_its_run_and_a_pair_stops_sharing_one_clock'::text, '0202_every_evaluation_names_its_run_and_a_pair_stops_sharing_one_clock.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_verdict_hears_the_shield_measured_before_it_may_fail_a_pair'::text, '0203_the_verdict_hears_the_shield_measured_before_it_may_fail_a_pair.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_run_has_one_clock_and_the_shield_and_the_events_read_it'::text, '0204_the_run_has_one_clock_and_the_shield_and_the_events_read_it.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'h_rule_may_now_fail_a_pair'::text, '0205_h_rule_may_now_fail_a_pair.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'every_recall_decision_is_a_ledger_row_and_the_implementation_is_a_name'::text, '0206_every_recall_decision_is_a_ledger_row_and_the_implementation_is_a_name.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_tie_in_the_command_walk_is_settled_by_the_issuance_sequence_not_the_heap'::text, '0207_a_tie_in_the_command_walk_is_settled_by_the_issuance_sequence_not_the_heap.sql'::text),
    ('20260907213653'::text, 'the_verdict_sees_what_the_shield_read'::text, '0208_the_verdict_sees_what_the_shield_read.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_frame_carries_the_join_key_and_the_plug'::text, '0209_the_frame_carries_the_join_key_and_the_plug.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_production_run_does_not_recall_on_a_parked_implementation'::text, '0210_a_production_run_does_not_recall_on_a_parked_implementation.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_work_side_can_refuse_a_recall_and_the_refusal_is_a_ledger_row'::text, '0211_the_work_side_can_refuse_a_recall_and_the_refusal_is_a_ledger_row.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_tick_asks_the_work_side_before_it_books_the_stall'::text, '0212_the_tick_asks_the_work_side_before_it_books_the_stall.sql'::text),
    ('20260908111702'::text, 'kpi_four_counted_seven_actor_types_that_cannot_exist'::text, '0213_kpi_four_counted_seven_actor_types_that_cannot_exist.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_cheap_answer_costs_eight_queries_because_i_asked_last'::text, '0214_the_cheap_answer_costs_eight_queries_because_i_asked_last.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_standing_refusal_stands_whatever_the_rate_is_now'::text, '0215_a_standing_refusal_stands_whatever_the_rate_is_now.sql'::text),
    ('20260908081848'::text, 'the_settlement_record_binds_to_whichever_booking_the_heap_returned_first'::text, '0216_the_settlement_record_binds_to_whichever_booking_the_heap_returned_first.sql'::text),
    ('20260908082227'::text, 'the_verdict_sees_the_settlement_record_and_h_rcl_may_now_fail_a_pair'::text, '0217_the_verdict_sees_the_settlement_record_and_h_rcl_may_now_fail_a_pair.sql'::text),
    ('20260908084304'::text, 'h_sdr_hashed_a_signature_computed_over_a_run_scoped_id'::text, '0218_h_sdr_hashed_a_signature_computed_over_a_run_scoped_id.sql'::text),
    ('20260908111547'::text, 'h_sdr_may_now_fail_a_pair'::text, '0219_h_sdr_may_now_fail_a_pair.sql'::text),
    ('20260908111846'::text, 'the_schedule_task_emitter_asks_the_stall_what_kind_of_charge_it_was'::text, '0220_the_schedule_task_emitter_asks_the_stall_what_kind_of_charge_it_was.sql'::text),
    ('20260908111950'::text, 'the_run_scope_predicate_no_index_can_read'::text, '0221_the_run_scope_predicate_no_index_can_read.sql'::text),
    ('20260908112038'::text, 'the_fingerprint_hashed_a_million_rows_to_report_thirteen'::text, '0222_the_fingerprint_hashed_a_million_rows_to_report_thirteen.sql'::text),
    ('20260908133954'::text, 'the_load_meter_asks_which_run_is_running_once_per_row'::text, '0223_the_load_meter_asks_which_run_is_running_once_per_row.sql'::text),
    ('20260908134109'::text, 'the_refusal_reactor_says_production_and_hands_you_a_sim_run_id'::text, '0224_the_refusal_reactor_says_production_and_hands_you_a_sim_run_id.sql'::text),
    ('20260908161615'::text, 'the_canon_comparison_sees_every_atom_the_pair_enforces'::text, '0225_the_canon_comparison_sees_every_atom_the_pair_enforces.sql'::text),
    ('20260908161239'::text, 'the_recert_floor_reads_a_name_the_ledger_never_writes'::text, '0226_the_recert_floor_reads_a_name_the_ledger_never_writes.sql'::text),
    ('20260908161809'::text, 'the_load_meter_scans_forty_five_thousand_rows_to_sum_three_hundred'::text, '0227_the_load_meter_scans_forty_five_thousand_rows_to_sum_three_hundred.sql'::text),
    ('20260908162004'::text, 'provenance_asks_the_depot_not_the_run_id'::text, '0228_provenance_asks_the_depot_not_the_run_id.sql'::text),
    ('20260908204137'::text, 'the_approach_band_scans_every_run_to_answer_about_one'::text, '0229_the_approach_band_scans_every_run_to_answer_about_one.sql'::text),
    ('20260908220518'::text, 'a_score_that_cannot_be_gamed_by_not_checking'::text, '0230_a_score_that_cannot_be_gamed_by_not_checking.sql'::text),
    ('20260908222953'::text, 'a_comparative_score_may_read_only_what_every_arm_writes'::text, '0231_a_comparative_score_may_read_only_what_every_arm_writes.sql'::text),
    ('20260908224618'::text, 'a_vehicle_the_arm_is_holding_is_not_a_candidate'::text, '0232_a_vehicle_the_arm_is_holding_is_not_a_candidate.sql'::text),
    ('20260909003956'::text, 'a_session_may_only_be_closed_on_its_own_timeline'::text, '0233_a_session_may_only_be_closed_on_its_own_timeline.sql'::text),
    ('20260909004734'::text, 'the_tether_is_run_written_residue_too'::text, '0234_the_tether_is_run_written_residue_too.sql'::text),
    ('20260909015606'::text, 'the_ab_rig_takes_a_clock_anchor_and_ignores_it'::text, '0235_the_ab_rig_takes_a_clock_anchor_and_ignores_it.sql'::text),
    ('20260909021833'::text, 'a_proposal_must_know_which_tick_it_was_made_in'::text, '0236_a_proposal_must_know_which_tick_it_was_made_in.sql'::text),
    ('20260909022308'::text, 'record_and_replay_an_agent_proposal_stream'::text, '0237_record_and_replay_an_agent_proposal_stream.sql'::text),
    ('20260909031507'::text, 'the_proposal_selector_orders_by_a_clock_that_does_not_tick'::text, '0238_the_proposal_selector_orders_by_a_clock_that_does_not_tick.sql'::text),
    ('20260909032347'::text, 'a_certification_that_replays_a_recorded_agent_stream'::text, '0239_a_certification_that_replays_a_recorded_agent_stream.sql'::text),
    ('20260909051802'::text, 'the_gate_that_opens_the_nvidia_door_leaves_a_ledger_row_v2'::text, '0240_the_gate_that_opens_the_nvidia_door_leaves_a_ledger_row.sql'::text),
    ('20260909051917'::text, 'a_certification_hears_only_the_proposers_it_certified'::text, '0241_a_certification_hears_only_the_proposers_it_certified.sql'::text),
    ('20260909052026'::text, 'a_capture_records_only_what_the_run_cannot_regenerate'::text, '0242_a_capture_records_only_what_the_run_cannot_regenerate.sql'::text),
    ('20260909060909'::text, '0243_the_start_of_run_world_hash_cannot_see_a_vehicle_mid_tether'::text, '0243_the_start_of_run_world_hash_cannot_see_a_vehicle_mid_tether.sql'::text),
    ('20260909075534'::text, '0244_the_end_state_fingerprint_cannot_see_the_assets_either'::text, '0244_the_end_state_fingerprint_cannot_see_the_assets_either.sql'::text),
    ('20260909075605'::text, '0245_current_depot_id_is_written_in_the_tick_and_cleared_by_nothing'::text, '0245_current_depot_id_is_written_in_the_tick_and_cleared_by_nothing.sql'::text),
    ('20260909094627'::text, '0246_the_world_hash_is_id_blind_everywhere_except_inside_config'::text, '0246_the_world_hash_is_id_blind_everywhere_except_inside_config.sql'::text),
    ('20260909133254'::text, '0247_a_dead_runs_working_rows_outlive_it_because_nothing_deletes_them'::text, '0247_a_dead_runs_working_rows_outlive_it_because_nothing_deletes_them.sql'::text),
    ('20260909133442'::text, '0248_the_refusal_ledger_was_registered_engine_without_the_key_that_makes_it_true'::text, '0248_the_refusal_ledger_was_registered_engine_without_the_key_that_makes_it_true.sql'::text),
    ('20260909133615'::text, '0249_the_purge_loop_variable_shadowed_the_table_it_was_selecting_from'::text, '0249_the_purge_loop_variable_shadowed_the_table_it_was_selecting_from.sql'::text),
    ('20260909134546'::text, '0250_the_engine_class_is_not_a_delete_list_and_it_holds_the_moat'::text, '0250_the_engine_class_is_not_a_delete_list_and_it_holds_the_moat.sql'::text),
    ('20260912034252'::text, '0251_a_purged_run_must_say_gone_not_zero'::text, '0251_a_purged_run_must_say_gone_not_zero.sql'::text),
    ('20260912033615'::text, '0252_a_certification_column_nobody_schedules_is_invisible'::text, '0252_a_certification_column_nobody_schedules_is_invisible.sql'::text),
    ('20260912033843'::text, '0253_sm006_points_at_a_five_argument_evaluator_and_the_dispatcher_passes_four'::text, '0253_sm006_points_at_a_five_argument_evaluator_and_the_dispatcher_passes_four.sql'::text),
    ('20260912035032'::text, '0254_the_world_hash_moved_and_could_not_say_where'::text, '0254_the_world_hash_moved_and_could_not_say_where.sql'::text),
    ('20260912130622'::text, '0255_the_teardown_stamps_the_wall_clock_into_a_hashed_column'::text, '0255_the_teardown_stamps_the_wall_clock_into_a_hashed_column.sql'::text),
    ('20260912165023'::text, '0256_the_trigger_restamps_what_the_teardown_fixed'::text, '0256_the_trigger_restamps_what_the_teardown_fixed.sql'::text),
    ('20260912165137'::text, '0257_the_second_floor_ships_as_a_count_with_its_own_limits_attached'::text, '0257_the_second_floor_ships_as_a_count_with_its_own_limits_attached.sql'::text),
    ('20260912165243'::text, '0258_the_comment_states_the_invariant_and_no_code_holds_it'::text, '0258_the_comment_states_the_invariant_and_no_code_holds_it.sql'::text),
    ('20260912205202'::text, '0259_the_proposer_seat_is_declared_data_not_three_literals'::text, '0259_the_proposer_seat_is_declared_data_not_three_literals.sql'::text),
    ('20260912205301'::text, '0260_every_proposer_fire_is_a_ledger_row'::text, '0260_every_proposer_fire_is_a_ledger_row.sql'::text),
    ('20260912233647'::text, '0261_the_policy_is_what_proposes_the_kernel_disposes'::text, '0261_the_policy_is_what_proposes_the_kernel_disposes.sql'::text),
    ('20260913011239'::text, '0262_the_hold_key_the_setter_refused'::text, '0262_the_hold_key_the_setter_refused.sql'::text),
    ('20260913122605'::text, '0265_the_frame_carries_what_the_selector_filters_on'::text, '0265_the_frame_carries_what_the_selector_filters_on.sql'::text),
    ('20260913135634'::text, '0266_the_canon_stops_being_hostage_to_another_runs_leftovers'::text, '0266_the_canon_stops_being_hostage_to_another_runs_leftovers.sql'::text),
    ('20260913141438'::text, '0267_the_fire_log_registered_a_stamp_and_never_bound_it_to_a_run'::text, '0267_the_fire_log_registered_a_stamp_and_never_bound_it_to_a_run.sql'::text),
    ('20260913142959'::text, '0268_0267_never_classified_itself_and_the_floor_swallowed_every_column'::text, '0268_0267_never_classified_itself_and_the_floor_swallowed_every_column.sql'::text),
    ('20260913205636'::text, '0269_the_purge_cannot_see_a_scheduled_round_only_a_running_pair'::text, '0269_the_purge_cannot_see_a_scheduled_round_only_a_running_pair.sql'::text),
    ('20260913225716'::text, '0270_the_only_queue_depth_rule_crashes_on_two_states_that_do_not_exist'::text, '0270_the_only_queue_depth_rule_crashes_on_two_states_that_do_not_exist.sql'::text),
    ('20260913231758'::text, '0271_the_outbound_command_stream_is_the_only_stream_without_provenance'::text, '0271_the_outbound_command_stream_is_the_only_stream_without_provenance.sql'::text),
    ('20260913232252'::text, '0272_0271_never_classified_itself_and_the_floor_swallowed_every_column'::text, '0272_0271_never_classified_itself_and_the_floor_swallowed_every_column.sql'::text),
    ('20260913233201'::text, '0273_the_uplink_is_written_by_the_same_transaction_as_the_downlink'::text, '0273_the_uplink_is_written_by_the_same_transaction_as_the_downlink.sql'::text),
    ('20260913234605'::text, '0274_there_is_no_queue_so_the_asset_cannot_be_told_its_place_in_one'::text, '0274_there_is_no_queue_so_the_asset_cannot_be_told_its_place_in_one.sql'::text),
    ('20260914001937'::text, '0275_no_single_place_says_which_intelligence_sources_are_actually_on'::text, '0275_no_single_place_says_which_intelligence_sources_are_actually_on.sql'::text),
    ('20260914005147'::text, '0276_cpsat_enacted_three_times_and_the_scoreboard_called_it_a_stranger'::text, '0276_cpsat_enacted_three_times_and_the_scoreboard_called_it_a_stranger.sql'::text),
    ('20260914012023'::text, '0277_a_source_that_has_proposed_and_one_that_has_never_existed_read_the_same'::text, '0277_a_source_that_has_proposed_and_one_that_has_never_existed_read_the_same.sql'::text),
    ('20260914040338'::text, '0278_arming_the_agentic_layer_is_a_five_key_hand_ritual_and_the_demo_got_four'::text, '0278_arming_the_agentic_layer_is_a_five_key_hand_ritual_and_the_demo_got_four.sql'::text),
    ('20260914040837'::text, '0279_the_dial_that_can_kill_a_certification_arm_is_not_in_the_catalog'::text, '0279_the_dial_that_can_kill_a_certification_arm_is_not_in_the_catalog.sql'::text),
    ('20260914043322'::text, '0280_a_tamper_check_that_cannot_tell_tampering_from_a_fresh_uuid'::text, '0280_a_tamper_check_that_cannot_tell_tampering_from_a_fresh_uuid.sql'::text),
    ('20260914054506'::text, '0281_the_setter_refuses_ninety_two_of_the_keys_the_engine_reads'::text, '0281_the_setter_refuses_ninety_two_of_the_keys_the_engine_reads.sql'::text),
    ('20260914061049'::text, '0282_two_dials_whose_ranges_the_database_already_declares'::text, '0282_two_dials_whose_ranges_the_database_already_declares.sql'::text),
    ('20260914062112'::text, '0283_five_floors_the_engine_already_writes_down_and_two_ceilings_it_does_not'::text, '0283_five_floors_the_engine_already_writes_down_and_two_ceilings_it_does_not.sql'::text),
    ('20260914064710'::text, '0284_a_hold_whose_outcome_is_invisible_can_only_be_argued_about'::text, '0284_a_hold_whose_outcome_is_invisible_can_only_be_argued_about.sql'::text),
    ('20260914065559'::text, '0285_nine_more_dials_and_two_ceilings_the_rng_declares'::text, '0285_nine_more_dials_and_two_ceilings_the_rng_declares.sql'::text),
    ('20260914071810'::text, '0286_eleven_dials_and_the_ceiling_a_check_constraint_hands_you'::text, '0286_eleven_dials_and_the_ceiling_a_check_constraint_hands_you.sql'::text),
    ('20260914073900'::text, '0287_the_two_halves_disagree_about_what_already_placed_means'::text, '0287_the_two_halves_disagree_about_what_already_placed_means.sql'::text),
    ('PENDING'::text, '0288_a_seat_is_only_worth_holding_if_there_is_something_to_offer'::text, '0288_a_seat_is_only_worth_holding_if_there_is_something_to_offer.sql'::text),
    ('20260914081939'::text, '0289_five_gates_and_the_one_that_tests_a_different_threshold'::text, '0289_five_gates_and_the_one_that_tests_a_different_threshold.sql'::text),
    ('20260914083734'::text, '0290_three_geometry_dials_and_one_the_catalog_cannot_express'::text, '0290_three_geometry_dials_and_one_the_catalog_cannot_express.sql'::text),
    ('20260914085632'::text, '0291_eighteen_dials_whose_consumer_already_wrote_the_range'::text, '0291_eighteen_dials_whose_consumer_already_wrote_the_range.sql'::text),
    ('20260914090954'::text, '0292_the_proposer_cannot_see_its_own_pending_plans'::text, '0292_the_proposer_cannot_see_its_own_pending_plans.sql'::text),
    ('20260914093107'::text, '0293_the_nightly_run_purge_has_never_once_run'::text, '0293_the_nightly_run_purge_has_never_once_run.sql'::text),
    ('20260914094551'::text, '0294_the_purge_commits_inside_a_cursor_loop'::text, '0294_the_purge_commits_inside_a_cursor_loop.sql'::text),
    ('20260914095529'::text, '0295_a_procedure_with_a_set_clause_cannot_commit'::text, '0295_a_procedure_with_a_set_clause_cannot_commit.sql'::text),
    ('20260914101744'::text, '0296_the_gap_view_cannot_see_five_of_its_own_call_sites'::text, '0296_the_gap_view_cannot_see_five_of_its_own_call_sites.sql'::text),
    ('20260914102812'::text, '0297_seven_gates_whose_range_is_the_comparison_itself'::text, '0297_seven_gates_whose_range_is_the_comparison_itself.sql'::text),
    ('20260914103801'::text, '0298_four_hours_three_probabilities_and_a_dial_that_is_half_wired'::text, '0298_four_hours_three_probabilities_and_a_dial_that_is_half_wired.sql'::text),
    ('20260914104618'::text, '0299_a_dial_that_defaults_for_a_checked_column_inherits_the_check'::text, '0299_a_dial_that_defaults_for_a_checked_column_inherits_the_check.sql'::text),
    ('20260914105135'::text, '0300_three_dials_whose_floor_is_on_the_other_side_of_the_assignment'::text, '0300_three_dials_whose_floor_is_on_the_other_side_of_the_assignment.sql'::text),
    ('20260914105943'::text, '0301_five_files_never_classified_themselves_and_the_floor_swallowed_every_column'::text, '0301_five_files_never_classified_themselves_and_the_floor_swallowed_every_column.sql'::text),
    ('20260914121021'::text, '0302_the_only_agent_that_tunes_dials_is_the_one_that_bypasses_the_catalog'::text, '0302_the_only_agent_that_tunes_dials_is_the_one_that_bypasses_the_catalog.sql'::text),
    ('20260914122818'::text, '0303_a_bound_that_cannot_be_clamped_must_refuse'::text, '0303_a_bound_that_cannot_be_clamped_must_refuse.sql'::text),
    ('20260914124522'::text, '0304_five_more_floors_and_six_dials_admitted_without_a_clamp'::text, '0304_five_more_floors_and_six_dials_admitted_without_a_clamp.sql'::text),
    ('20260914125444'::text, '0305_the_catalog_becomes_the_allow_list_for_every_writer'::text, '0305_the_catalog_becomes_the_allow_list_for_every_writer.sql'::text),
    ('20260914131308'::text, '0306_a_null_dial_value_silently_wrote_the_maximum'::text, '0306_a_null_dial_value_silently_wrote_the_maximum.sql'::text),
    ('20260914134225'::text, '0307_the_dial_audit_reads_functions_and_never_looked_at_a_view'::text, '0307_the_dial_audit_reads_functions_and_never_looked_at_a_view.sql'::text),
    ('20260914144046'::text, '0308_the_loop_may_not_tune_a_depot_the_harness_certifies_on'::text, '0308_the_loop_may_not_tune_a_depot_the_harness_certifies_on.sql'::text),
    ('20260914144547'::text, '0309_benchmark_had_everything_except_a_scenario'::text, '0309_benchmark_had_everything_except_a_scenario.sql'::text),
    ('20260914150516'::text, '0310_two_migrations_argued_forces_recert_false_and_never_wrote_the_row'::text, '0310_two_migrations_argued_forces_recert_false_and_never_wrote_the_row.sql'::text),
    ('20260914153500'::text, '0311_a_column_that_looks_like_the_price_and_is_not'::text, '0311_a_column_that_looks_like_the_price_and_is_not.sql'::text),
    ('20260914161504'::text, '0312_the_forward_curve_reads_the_soc_the_twin_already_tracks'::text, '0312_the_forward_curve_reads_the_soc_the_twin_already_tracks.sql'::text),
    ('20260914163515'::text, '0313_the_predictive_recall_rung_takes_eight_values_and_none_of_them_is_the_vehicle'::text, '0313_the_predictive_recall_rung_takes_eight_values_and_none_of_them_is_the_vehicle.sql'::text),
    ('20260914164237'::text, '0314_vehicles_get_a_position_and_the_eta_stops_being_a_constant'::text, '0314_vehicles_get_a_position_and_the_eta_stops_being_a_constant.sql'::text),
    ('20260914164649'::text, '0315_the_speed_cancelled_out_of_my_own_eta'::text, '0315_the_speed_cancelled_out_of_my_own_eta.sql'::text),
    ('20260914165752'::text, '0316_the_eta_function_starts_answering_its_own_arguments'::text, '0316_the_eta_function_starts_answering_its_own_arguments.sql'::text),
    ('20260914170416'::text, '0317_the_twin_writes_where_each_asset_is_not_only_how_charged'::text, '0317_the_twin_writes_where_each_asset_is_not_only_how_charged.sql'::text),
    ('20260914170807'::text, '0318_the_engine_stopped_guessing_and_the_label_kept_saying_guess'::text, '0318_the_engine_stopped_guessing_and_the_label_kept_saying_guess.sql'::text),
    ('20260914171845'::text, '0319_i_seeded_a_deterministic_draw_on_a_random_uuid'::text, '0319_i_seeded_a_deterministic_draw_on_a_random_uuid.sql'::text),
    ('20260914192115'::text, '0320_one_function_writes_the_return_eta_and_writes_its_label_with_it'::text, '0320_one_function_writes_the_return_eta_and_writes_its_label_with_it.sql'::text),
    ('20260914192306'::text, '0321_each_writer_of_the_eta_states_its_own_provenance_and_active_vehicles_get_a_forecast'::text, '0321_each_writer_of_the_eta_states_its_own_provenance_and_active_vehicles_get_a_forecast.sql'::text),
    ('20260914192410'::text, '0322_the_eta_and_its_provenance_move_together_or_the_write_is_refused'::text, '0322_the_eta_and_its_provenance_move_together_or_the_write_is_refused.sql'::text),
    ('20260914192648'::text, '0323_nothing_that_starts_a_run_ever_armed_the_agentic_layer'::text, '0323_nothing_that_starts_a_run_ever_armed_the_agentic_layer.sql'::text),
    ('20260914192738'::text, '0324_the_one_world_guard_says_this_depot_and_has_no_depot_predicate'::text, '0324_the_one_world_guard_says_this_depot_and_has_no_depot_predicate.sql'::text),
    ('20260914214010'::text, '0325_energy_commands_get_the_dock_that_vehicle_commands_already_have'::text, '0325_energy_commands_get_the_dock_that_vehicle_commands_already_have.sql'::text),
    ('20260914193928'::text, '0326_the_stamp_must_be_present_and_not_older_not_different'::text, '0326_the_stamp_must_be_present_and_not_older_not_different.sql'::text),
    ('20260914214102'::text, '0327_the_ledger_comment_claims_a_protection_that_has_never_existed'::text, '0327_the_ledger_comment_claims_a_protection_that_has_never_existed.sql'::text),
    ('20260914235653'::text, '0328_the_conflict_ledger_records_who_was_there_and_not_what_they_were_doing'::text, '0328_the_conflict_ledger_records_who_was_there_and_not_what_they_were_doing.sql'::text),
    ('20260915001355'::text, '0329_the_departure_release_covers_five_of_the_flagships_one_hundred_and_fifty_eight_stalls'::text, '0329_the_departure_release_covers_five_of_the_flagships_one_hundred_and_fifty_eight_stalls.sql'::text),
    ('20260919161129'::text, '0330_sweep_two_asks_if_the_vehicle_is_in_the_stall_and_never_if_it_is_coming'::text, '0330_sweep_two_asks_if_the_vehicle_is_in_the_stall_and_never_if_it_is_coming.sql'::text),
    ('20260916000638'::text, 'the_agent_hands_one_solver_request_to_the_kernel'::text, '0331_the_agent_hands_one_solver_request_to_the_kernel.sql'::text),
    ('20260916002025'::text, 'one_agent_claim_per_run_tick'::text, '0332_one_agent_claim_per_run_tick.sql'::text),
    ('20260916144203'::text, 'every_solver_proposal_gets_a_deterministic_disposition'::text, '0333_every_solver_proposal_gets_a_deterministic_disposition.sql'::text),
    ('20260916180920'::text, 'a_newer_solver_packet_explains_what_it_superseded'::text, '0334_a_newer_solver_packet_explains_what_it_superseded.sql'::text),
    ('20260916194021'::text, 'cp_sat_becomes_the_primary_agent_solver'::text, '0335_cp_sat_becomes_the_primary_agent_solver.sql'::text),
    ('20260917122803'::text, 'the_proposal_finalizer_accepts_the_kernel_tick_type'::text, '0336_the_proposal_finalizer_accepts_the_kernel_tick_type.sql'::text),
    ('20260917123453'::text, 'the_agent_chain_gets_first_refusal_before_greedy_dispatch'::text, '0337_the_agent_chain_gets_first_refusal_before_greedy_dispatch.sql'::text),
    ('20260917124150'::text, 'one_inflight_agent_gets_a_bounded_solver_window'::text, '0338_one_inflight_agent_gets_a_bounded_solver_window.sql'::text),
    ('20260919042514'::text, 'the_charge_stall_was_reserved_before_any_solver_could_see_it'::text, '0339_the_charge_stall_was_reserved_before_any_solver_could_see_it.sql'::text),
    ('20260919045051'::text, 'every_external_model_call_gets_a_ledger_that_outlives_its_run'::text, '0340_every_external_model_call_gets_a_ledger_that_outlives_its_run.sql'::text),
    ('20260919045936'::text, 'the_intelligence_view_dropped_two_thirds_of_its_own_rows'::text, '0341_the_intelligence_view_dropped_two_thirds_of_its_own_rows.sql'::text),
    ('20260919052746'::text, 'the_agent_never_learns_what_the_kernel_did_with_its_objective'::text, '0342_the_agent_never_learns_what_the_kernel_did_with_its_objective.sql'::text),
    ('20260919053350'::text, 'the_review_joined_on_the_tick_and_the_chain_crosses_ticks'::text, '0343_the_review_joined_on_the_tick_and_the_chain_crosses_ticks.sql'::text),
    ('20260919154650'::text, 'the_purge_cannot_complete_and_the_twin_start_door_has_no_handler'::text, '0344_the_purge_cannot_complete_and_the_twin_start_door_has_no_handler.sql'::text),
    ('20260919155936'::text, 'the_purge_deletes_engine_tables_alphabetically_not_by_dependency'::text, '0345_the_purge_deletes_engine_tables_alphabetically_not_by_dependency.sql'::text),
    ('20260919161259'::text, 'the_cockpits_solver_join_has_never_matched_a_row'::text, '0346_the_cockpits_solver_join_has_never_matched_a_row.sql'::text),
    ('20260919163943'::text, 'one_missing_index_made_the_twin_start_door_cost_six_thousand_gigabytes'::text, '0347_one_missing_index_made_the_twin_start_door_cost_six_thousand_gigabytes.sql'::text),
    ('20260919170057'::text, 'a_six_row_table_held_the_twin_start_door_shut_because_its_guard_never_learned_the_purge_protocol'::text, '0348_a_six_row_table_held_the_twin_start_door_shut_because_its_guard_never_learned_the_purge_protocol.sql'::text),
    ('20260919173442'::text, 'a_run_reads_armed_while_its_rank_zero_proposer_is_unreachable'::text, '0349_a_run_reads_armed_while_its_rank_zero_proposer_is_unreachable.sql'::text),
    ('20260919191701'::text, 'the_agent_orchestrates_a_depot_from_eleven_hundred_characters_of_counters'::text, '0350_the_agent_orchestrates_a_depot_from_eleven_hundred_characters_of_counters.sql'::text),
    ('20260919195941'::text, 'the_intelligence_layers_are_real_and_nothing_assembles_them_into_a_stack'::text, '0351_the_intelligence_layers_are_real_and_nothing_assembles_them_into_a_stack.sql'::text),
    ('20260919205659'::text, 'the_agents_dial_limits_live_in_edge_typescript_and_not_in_this_database'::text, '0352_the_agents_dial_limits_live_in_edge_typescript_and_not_in_this_database.sql'::text),
    ('20260919210336'::text, 'the_shield_gains_a_fifth_probe_point_and_the_ai_write_path_finally_lands_in_its_ledger'::text, '0353_the_shield_gains_a_fifth_probe_point_and_the_ai_write_path_finally_lands_in_its_ledger.sql'::text),
    ('20260919224417'::text, 'the_review_judged_the_whole_run_from_three_chains_and_a_ledger_that_never_held_cuopt'::text, '0354_the_review_judged_the_whole_run_from_three_chains_and_a_ledger_that_never_held_cuopt.sql'::text),
    ('20260919235525'::text, 'the_energy_shield_declared_five_block_rules_at_the_moment_power_flows_and_none_had_ever_run'::text, '0355_the_energy_shield_declared_five_block_rules_at_the_moment_power_flows_and_none_had_ever_run.sql'::text),
    ('20260919235738'::text, 'the_shield_finally_sees_the_moment_power_begins'::text, '0356_the_shield_finally_sees_the_moment_power_begins.sql'::text),
    ('20260920004021'::text, 'the_booking_calendar_keeps_three_timestamps_on_two_clocks_and_says_so_nowhere'::text, '0357_the_booking_calendar_keeps_three_timestamps_on_two_clocks_and_says_so_nowhere.sql'::text),
    ('20260920005644'::text, 'a_single_stall_proposal_gives_the_disposer_nothing_to_dispose_over'::text, '0358_a_single_stall_proposal_gives_the_disposer_nothing_to_dispose_over.sql'::text),
    ('20260920010111'::text, 'a_promoted_candidate_must_carry_its_own_kilowatts_or_the_shield_judges_the_wrong_load'::text, '0359_a_promoted_candidate_must_carry_its_own_kilowatts_or_the_shield_judges_the_wrong_load.sql'::text),
    ('20260920022145'::text, 'a_stall_reservation_outlives_the_vehicle_that_can_no_longer_use_it'::text, '0360_a_stall_reservation_outlives_the_vehicle_that_can_no_longer_use_it.sql'::text),
    ('20260920023610'::text, 'a_proposer_that_declines_is_not_a_proposer_that_named_a_bad_stall'::text, '0361_a_proposer_that_declines_is_not_a_proposer_that_named_a_bad_stall.sql'::text),
    ('20260920024530'::text, 'a_worse_ranked_proposer_removes_a_better_one_from_the_pool_before_rank_is_read'::text, '0362_a_worse_ranked_proposer_removes_a_better_one_from_the_pool_before_rank_is_read.sql'::text),
    ('20260920025230'::text, 'the_gate_0362_installed_could_never_be_opened'::text, '0363_the_gate_0362_installed_could_never_be_opened.sql'::text),
    ('20260920035200'::text, 'a_proposers_hit_rate_is_deleted_by_the_next_run_that_starts'::text, '0364_a_proposers_hit_rate_is_deleted_by_the_next_run_that_starts.sql'::text),
    ('20260920033500'::text, 'the_overstay_has_a_name_and_no_reader_so_give_it_one'::text, '0365_the_overstay_has_a_name_and_no_reader_so_give_it_one.sql'::text),
    ('20260920034500'::text, 'the_frame_now_says_which_vehicles_are_overstaying_a_charge_stall'::text, '0366_the_frame_now_says_which_vehicles_are_overstaying_a_charge_stall.sql'::text),
    ('20260920041500'::text, 'the_reclaimer_0360_installed_has_never_run_on_the_live_metronome_path'::text, '0367_the_reclaimer_0360_installed_has_never_run_on_the_live_metronome_path.sql'::text),
    ('20260920041236'::text, 'the_reroute_hunted_the_scarcest_stall_type_for_vehicles_that_wanted_the_most_plentiful'::text, '0368_the_reroute_hunted_the_scarcest_stall_type_for_vehicles_that_wanted_the_most_plentiful.sql'::text),
    ('20260920041750'::text, 'a_vehicle_parked_in_one_stall_was_still_holding_another'::text, '0369_a_vehicle_parked_in_one_stall_was_still_holding_another.sql'::text),
    ('20260920042835'::text, 'fifty_nine_calendar_claims_were_already_overruled_and_the_ledger_held_none_of_them'::text, '0370_fifty_nine_calendar_claims_were_already_overruled_and_the_ledger_held_none_of_them.sql'::text),
    ('20260920043723'::text, 'i_put_a_nondeterminism_source_inside_the_tick_path_taking_it_back_out'::text, '0371_i_put_a_nondeterminism_source_inside_the_tick_path_taking_it_back_out.sql'::text),
    ('20260920045844'::text, 'the_shared_candidate_source_offered_charge_stalls_whose_charger_was_faulted'::text, '0372_the_shared_candidate_source_offered_charge_stalls_whose_charger_was_faulted.sql'::text),
    ('20260920050351'::text, 'three_comments_that_stop_the_next_person_repeating_tonight'::text, '0373_three_comments_that_stop_the_next_person_repeating_tonight.sql'::text),
    ('20260920123000'::text, 'two_legal_decisions_summed_past_the_service_contract_and_the_meter_that_would_have_seen_it_is_not_read'::text, '0374_two_legal_decisions_summed_past_the_service_contract_and_the_meter_that_would_have_seen_it_is_not_read.sql'::text),
    ('20260920124500'::text, 'my_own_new_column_says_throttle_the_vehicles_when_the_answer_is_defer_the_battery'::text, '0375_my_own_new_column_says_throttle_the_vehicles_when_the_answer_is_defer_the_battery.sql'::text),
    ('20260920131500'::text, 'i_built_a_detector_whose_silence_cannot_be_told_from_absence_which_is_the_defect_i_spent_tonight_fixing'::text, '0376_i_built_a_detector_whose_silence_cannot_be_told_from_absence_which_is_the_defect_i_spent_tonight_fixing.sql'::text),
    ('20260920132500'::text, 'removing_the_one_row_my_own_path_test_left_in_an_evidence_table'::text, '0377_removing_the_one_row_my_own_path_test_left_in_an_evidence_table.sql'::text),
    ('20260920134500'::text, 'the_entire_causal_record_of_the_excursion_is_class_engine_and_dies_with_the_next_demo_run'::text, '0378_the_entire_causal_record_of_the_excursion_is_class_engine_and_dies_with_the_next_demo_run.sql'::text),
    ('20260920132449'::text, 'the_engine_exceeding_its_own_published_budget_is_only_observable_at_tick_time'::text, '0379_the_engine_exceeding_its_own_published_budget_is_only_observable_at_tick_time.sql'::text),
    ('20260920135731'::text, 'joining_an_evidence_table_to_sim_runs_silently_undoes_the_reason_it_is_evidence'::text, '0380_joining_an_evidence_table_to_sim_runs_silently_undoes_the_reason_it_is_evidence.sql'::text),
    ('20260920141533'::text, 'the_published_reliability_field_names_an_action_that_never_happened_and_undercounts_the_one_that_did'::text, '0381_the_published_reliability_field_names_an_action_that_never_happened_and_undercounts_the_one_that_did.sql'::text),
    ('20260920155947'::text, 'a_column_named_for_a_fifteen_minute_quantity_that_is_a_running_peak_in_sim_and_not_even_that_in_production'::text, '0382_a_column_named_for_a_fifteen_minute_quantity_that_is_a_running_peak_in_sim_and_not_even_that_in_production.sql'::text),
    ('20260920161631'::text, 'the_whole_of_g86_is_one_concurrency_class_that_no_executor_admits_and_the_walkaround_is_its_only_member'::text, '0383_the_whole_of_g86_is_one_concurrency_class_that_no_executor_admits_and_the_walkaround_is_its_only_member.sql'::text),
    ('20260920162559'::text, 'my_own_new_detector_raises_on_the_malformed_data_it_exists_to_find'::text, '0384_my_own_new_detector_raises_on_the_malformed_data_it_exists_to_find.sql'::text),
    ('20260920172340'::text, 'the_catch_up_that_stopped_one_state_short_strands_a_vehicle_for_the_whole_run'::text, '0385_the_catch_up_that_stopped_one_state_short_strands_a_vehicle_for_the_whole_run.sql'::text),
    ('20260920173700'::text, 'the_fourteen_atom_verdict_is_the_one_thing_the_permanent_run_record_does_not_keep'::text, '0386_the_fourteen_atom_verdict_is_the_one_thing_the_permanent_run_record_does_not_keep.sql'::text),
    ('20260920185425'::text, 'two_critical_state_machine_rules_had_a_caller_shaped_hole_and_the_input_they_need_did_not_exist'::text, '0387_two_critical_state_machine_rules_had_a_caller_shaped_hole_and_the_input_they_need_did_not_exist.sql'::text),
    ('20260920185739'::text, 'my_own_new_probe_writes_blocked_into_a_log_where_that_word_means_something_it_did_not_do'::text, '0388_my_own_new_probe_writes_blocked_into_a_log_where_that_word_means_something_it_did_not_do.sql'::text),
    ('20260920194102'::text, 'cp_sat_was_told_the_site_could_draw_2500_kw_while_the_engine_was_enforcing_795'::text, '0389_cp_sat_was_told_the_site_could_draw_2500_kw_while_the_engine_was_enforcing_795.sql'::text),
    ('20260921000517'::text, 'an_abstention_is_not_a_claim_and_two_predicates_counted_it_as_one'::text, '0390_an_abstention_is_not_a_claim_and_two_predicates_counted_it_as_one.sql'::text),
    ('20260921001618'::text, 'kpi_four_stops_counting_the_shields_own_safe_defaults_as_human_labour'::text, '0391_kpi_four_stops_counting_the_shields_own_safe_defaults_as_human_labour.sql'::text),
    ('20260921002608'::text, 'the_shields_coverage_was_only_ever_counted_from_the_rules_side_so_two_enacting_branches_were_invisible'::text, '0392_the_shields_coverage_was_only_ever_counted_from_the_rules_side_so_two_enacting_branches_were_invisible.sql'::text),
    ('20260921004457'::text, 'the_branch_i_led_0392_with_is_gated_at_a_probe_point_i_did_not_look_for'::text, '0393_the_branch_i_led_0392_with_is_gated_at_a_probe_point_i_did_not_look_for.sql'::text),
    ('20260921005249'::text, 'shield_expected_was_the_wrong_question_an_hour_after_i_shipped_it_ask_which_effects_are_gated_where'::text, '0394_shield_expected_was_the_wrong_question_an_hour_after_i_shipped_it_ask_which_effects_are_gated_where.sql'::text),
    ('20260921012521'::text, 'my_one_shot_cron_guard_read_before_it_wrote_and_started_two_runs_fourteen_seconds_apart'::text, '0395_my_one_shot_cron_guard_read_before_it_wrote_and_started_two_runs_fourteen_seconds_apart.sql'::text),
    ('20260921025959'::text, 'choose_the_clock_before_you_build_the_world_g107'::text, '0396_choose_the_clock_before_you_build_the_world_g107.sql'::text),
    ('20260921031935'::text, 'one_word_for_rest_and_the_dwell_that_lived_in_two_missing_rows_g96'::text, '0397_one_word_for_rest_and_the_dwell_that_lived_in_two_missing_rows_g96.sql'::text),
    ('20260921073824'::text, 'the_address_of_a_service_that_moves_belongs_in_data_g108'::text, '0398_the_address_of_a_service_that_moves_belongs_in_data_g108.sql'::text),
    ('20260921122812'::text, 'the_bess_state_machine_gets_its_caller_and_the_table_gets_its_first_trigger_g96'::text, '0399_the_bess_state_machine_gets_its_caller_and_the_table_gets_its_first_trigger_g96.sql'::text),
    ('20260921191243'::text, 'the_fault_reroute_gets_the_gate_it_was_missing_and_hears_its_own_gate_say_no_g114'::text, '0400_the_fault_reroute_gets_the_gate_it_was_missing_and_hears_its_own_gate_say_no_g114.sql'::text),
    ('20260921192817'::text, 'the_deploy_dial_gets_one_value_and_the_pointer_gate_gets_switched_on_g114'::text, '0401_the_deploy_dial_gets_one_value_and_the_pointer_gate_gets_switched_on_g114.sql'::text),
    ('20260921165330'::text, 'a_determinism_verdict_can_finally_state_the_clock_it_was_earned_at_g112'::text, '0402_a_determinism_verdict_can_finally_state_the_clock_it_was_earned_at_g112.sql'::text),
    ('20260921172038'::text, 'the_dials_outlive_their_run_so_reanalysis_becomes_possible_g116'::text, '0403_the_dials_outlive_their_run_so_reanalysis_becomes_possible_g116.sql'::text),
    ('20260921174317'::text, 'the_reward_function_and_dial_promotion_behind_hard_evidence_gates_g116'::text, '0404_the_reward_function_and_dial_promotion_behind_hard_evidence_gates_g116.sql'::text),
    ('20260921190250'::text, 'the_cockpit_gets_its_reads_back_after_0198_revoked_them_on_a_grep_over_the_wrong_repo'::text, '0405_the_cockpit_gets_its_reads_back_after_0198_revoked_them_on_a_grep_over_the_wrong_repo.sql'::text),
    ('20260921190457'::text, 'thirteen_writers_were_reachable_with_the_browser_key_including_three_i_shipped_this_afternoon'::text, '0406_thirteen_writers_were_reachable_with_the_browser_key_including_three_i_shipped_this_afternoon.sql'::text),
    ('20260921193848'::text, 'a_busy_day_demo_starts_at_a_uniformly_random_hour_so_a_third_of_them_open_in_the_overnight_trough'::text, '0407_a_busy_day_demo_starts_at_a_uniformly_random_hour_so_a_third_of_them_open_in_the_overnight_trough.sql'::text),
    ('20260921203327'::text, 'the_registry_gate_that_catches_unclassified_run_tables_cannot_see_the_twin_schema_and_one_evidence_check_has_been_dead_since_this_afternoon'::text, '0408_the_registry_gate_that_catches_unclassified_run_tables_cannot_see_the_twin_schema_and_one_evidence_check_has_been_dead_since_this_afternoon.sql'::text),
    ('20260921203917'::text, 'the_evidence_ledgers_look_98_percent_unattributable_and_95_percent_of_that_is_recoverable_from_the_archive'::text, '0409_the_evidence_ledgers_look_98_percent_unattributable_and_95_percent_of_that_is_recoverable_from_the_archive.sql'::text),
    ('20260921204952'::text, 'the_fourth_time_a_header_argued_forces_recert_false_at_length_and_did_not_write_the_row_the_floor_reads'::text, '0410_the_fourth_time_a_header_argued_forces_recert_false_at_length_and_did_not_write_the_row_the_floor_reads.sql'::text),
    ('20260921210548'::text, 'the_purge_hardcodes_public_so_the_two_twin_tables_it_was_meant_to_clear_would_have_shut_the_start_door'::text, '0411_the_purge_hardcodes_public_so_the_two_twin_tables_it_was_meant_to_clear_would_have_shut_the_start_door.sql'::text),
    ('20260922042212'::text, 'the_state_machine_never_learned_that_a_vehicle_can_break_while_parked'::text, '0412_the_state_machine_never_learned_that_a_vehicle_can_break_while_parked.sql'::text),
    ('20260922043506'::text, 'a_fault_hazard_denominated_in_scheduler_ticks_is_not_a_fault_rate'::text, '0413_a_fault_hazard_denominated_in_scheduler_ticks_is_not_a_fault_rate.sql'::text),
    ('20260922050100'::text, 'the_agent_envelope_was_advertised_and_judged_and_enforced_by_nobody'::text, '0414_the_agent_envelope_was_advertised_and_judged_and_enforced_by_nobody.sql'::text),
    ('20260922053000'::text, 'the_ledger_called_an_empty_frame_an_abstention_and_a_decision_a_call'::text, '0415_the_ledger_called_an_empty_frame_an_abstention_and_a_decision_a_call.sql'::text),
    ('20260922065233'::text, 'the_drift_cap_was_a_fraction_in_a_percent_column_so_it_froze_the_dial_it_was_meant_to_bound'::text, '0416_the_drift_cap_was_a_fraction_in_a_percent_column_so_it_froze_the_dial_it_was_meant_to_bound.sql'::text),
    ('20260922070445'::text, 'the_agents_advice_carries_the_tick_it_was_computed_from_and_the_tick_it_was_applied_at_and_nobody_had_ever_subtracted_them'::text, '0417_the_agents_advice_carries_the_tick_it_was_computed_from_and_the_tick_it_was_applied_at_and_nobody_had_ever_subtracted_them.sql'::text),
    ('20260922073820'::text, 'the_probe_for_the_one_unprobed_context_the_engine_actually_exercises_built_and_proven_but_not_wired'::text, '0418_the_probe_for_the_one_unprobed_context_the_engine_actually_exercises_built_and_proven_but_not_wired.sql'::text),
    ('20260922074145'::text, 'my_own_abstention_counter_counted_two_of_the_four_abstentions_as_real_verdicts'::text, '0419_my_own_abstention_counter_counted_two_of_the_four_abstentions_as_real_verdicts.sql'::text),
    ('20260922080856'::text, 'i_converted_the_hazard_with_the_metronome_cadence_instead_of_the_sim_time_the_tick_actually_advances'::text, '0420_i_converted_the_hazard_with_the_metronome_cadence_instead_of_the_sim_time_the_tick_actually_advances.sql'::text),
    ('20260922125637'::text, 'a_certified_arms_evidence_is_rewritten_by_the_next_arms_fleet_reset'::text, '0421_a_certified_arms_evidence_is_rewritten_by_the_next_arms_fleet_reset.sql'::text),
    ('20260922134041'::text, 'wiring_the_task_completion_probe_so_the_rule_that_names_g121_can_finally_fire'::text, '0422_wiring_the_task_completion_probe_so_the_rule_that_names_g121_can_finally_fire.sql'::text),
    ('20260922134203'::text, 'a_vehicle_can_power_down_from_any_state_and_the_catalog_never_knew_it'::text, '0423_a_vehicle_can_power_down_from_any_state_and_the_catalog_never_knew_it.sql'::text),
    ('20260922150552'::text, 'a_charger_heartbeat_written_after_the_charge_starts_is_a_liveness_check_that_cannot_pass'::text, '0424_a_charger_heartbeat_written_after_the_charge_starts_is_a_liveness_check_that_cannot_pass.sql'::text),
    ('20260922155332'::text, 'the_walkaround_claims_a_service_bay_because_its_leg_type_falls_through_and_the_one_line_fix_would_have_broken_the_planner'::text, '0425_the_walkaround_claims_a_service_bay_because_its_leg_type_falls_through_and_the_one_line_fix_would_have_broken_the_planner.sql'::text),
    ('20260922155423'::text, 'a_charge_only_rule_fails_every_walkaround_because_my_probe_spells_the_service_key_svc_and_it_reads_service'::text, '0426_a_charge_only_rule_fails_every_walkaround_because_my_probe_spells_the_service_key_svc_and_it_reads_service.sql'::text),
    ('20260922163008'::text, 'the_presence_rule_finally_gets_a_stall_by_probing_where_a_charge_actually_ends'::text, '0427_the_presence_rule_finally_gets_a_stall_by_probing_where_a_charge_actually_ends.sql'::text),
    ('20260922170157'::text, '0428_the_first_advisory_checkpoint_becomes_enforcing_and_refusing_by_raise_would_have_erased_its_own_evidence'::text, '0428_the_first_advisory_checkpoint_becomes_enforcing_and_refusing_by_raise_would_have_erased_its_own_evidence.sql'::text),
    ('20260922171450'::text, 'the_depot_is_in_entity_id_and_every_query_written_to_this_repos_own_mandated_predicate_reads_zero'::text, '0429_the_depot_is_in_entity_id_and_every_query_written_to_this_repos_own_mandated_predicate_reads_zero.sql'::text),
    ('20260922172845'::text, 'the_ledger_says_blocked_and_cannot_say_whether_anything_was_blocked_so_it_learns_to_say_both'::text, '0430_the_ledger_says_blocked_and_cannot_say_whether_anything_was_blocked_so_it_learns_to_say_both.sql'::text),
    ('20260922224038'::text, 'a_quarter_of_departures_skipped_the_readiness_check_because_it_runs_before_the_vehicle_is_staged'::text, '0431_a_quarter_of_departures_skipped_the_readiness_check_because_it_runs_before_the_vehicle_is_staged.sql'::text),
    ('20260922231738'::text, 'the_agent_could_rewrite_the_simulated_demand_it_is_measured_against_and_could_not_see_its_own_clamps'::text, '0432_the_agent_could_rewrite_the_simulated_demand_it_is_measured_against_and_could_not_see_its_own_clamps.sql'::text),
    ('20260923012038'::text, 'a_demand_response_reduction_was_read_as_the_depots_whole_charging_ceiling_and_the_gate_forgot_the_battery'::text, '0433_a_demand_response_reduction_was_read_as_the_depots_whole_charging_ceiling_and_the_gate_forgot_the_battery.sql'::text),
    ('20260923012128'::text, 'three_consumers_of_the_deploy_demand_defaulted_it_three_ways_and_one_saw_double'::text, '0434_three_consumers_of_the_deploy_demand_defaulted_it_three_ways_and_one_saw_double.sql'::text),
    ('20260923012432'::text, 'the_battery_planned_eight_hours_ahead_on_a_forecast_where_charging_stops_and_was_empty_before_the_expensive_afternoon'::text, '0435_the_battery_planned_eight_hours_ahead_on_a_forecast_where_charging_stops_and_was_empty_before_the_expensive_afternoon.sql'::text),
    ('20260923012457'::text, 'the_twins_afternoon_peaked_at_eight_pm_because_a_sine_was_written_where_its_comment_meant_a_cosine'::text, '0436_the_twins_afternoon_peaked_at_eight_pm_because_a_sine_was_written_where_its_comment_meant_a_cosine.sql'::text),
    ('20260923012530'::text, 'the_readiness_check_had_a_second_door_out_of_the_depot_and_0431_only_guarded_one'::text, '0437_the_readiness_check_had_a_second_door_out_of_the_depot_and_0431_only_guarded_one.sql'::text),
    ('20260923012821'::text, 'three_of_the_agents_five_dials_did_nothing_and_its_board_never_said_so'::text, '0438_three_of_the_agents_five_dials_did_nothing_and_its_board_never_said_so.sql'::text),
    ('20260923020808'::text, 'the_learning_loop_had_nothing_to_compare_so_it_now_runs_its_own_experiments'::text, '0439_the_learning_loop_had_nothing_to_compare_so_it_now_runs_its_own_experiments.sql'::text),
    ('20260923021253'::text, 'the_dial_runner_lost_its_lock_to_the_recert_heartbeat_on_every_minute_they_share'::text, '0440_the_dial_runner_lost_its_lock_to_the_recert_heartbeat_on_every_minute_they_share.sql'::text),
    ('20260923023300'::text, 'the_physical_pointer_defect_is_safety_evidence_and_it_evaporates_on_the_next_demo_run'::text, '0441_the_physical_pointer_defect_is_safety_evidence_and_it_evaporates_on_the_next_demo_run.sql'::text),
    ('20260923042027'::text, 'the_sites_forward_schedule_was_computed_every_tick_and_published_nowhere'::text, '0442_the_sites_forward_schedule_was_computed_every_tick_and_published_nowhere.sql'::text),
    ('20260923042056'::text, 'the_ab_pair_filed_its_second_arms_fleet_reset_as_the_first_arms_evidence'::text, '0443_the_ab_pair_filed_its_second_arms_fleet_reset_as_the_first_arms_evidence.sql'::text),
    ('20260923042223'::text, 'the_day_plan_could_not_see_the_fleet_waiting_to_charge_so_the_boot_surge_set_the_billed_peak'::text, '0444_the_day_plan_could_not_see_the_fleet_waiting_to_charge_so_the_boot_surge_set_the_billed_peak.sql'::text),
    ('20260923042310'::text, 'the_battery_was_dispatched_before_the_ticks_new_sessions_started_so_it_answered_one_tick_late'::text, '0445_the_battery_was_dispatched_before_the_ticks_new_sessions_started_so_it_answered_one_tick_late.sql'::text),
    ('20260923042353'::text, 'two_fast_chargers_looped_on_vehicles_already_at_their_daytime_cap_delivering_nothing'::text, '0446_two_fast_chargers_looped_on_vehicles_already_at_their_daytime_cap_delivering_nothing.sql'::text),
    ('20260923042423'::text, 'the_readiness_gates_hold_clock_lived_on_the_vehicle_so_an_old_runs_stamp_released_fresh_holds'::text, '0447_the_readiness_gates_hold_clock_lived_on_the_vehicle_so_an_old_runs_stamp_released_fresh_holds.sql'::text),
    ('20260923042526'::text, 'the_recall_policy_and_the_visit_planner_disagreed_about_maintenance_so_vehicles_looped'::text, '0448_the_recall_policy_and_the_visit_planner_disagreed_about_maintenance_so_vehicles_looped.sql'::text),
    ('20260923042610'::text, 'the_twins_september_afternoon_was_hotter_than_nashvilles_record_because_it_widened_around_the_yearly_mean'::text, '0449_the_twins_september_afternoon_was_hotter_than_nashvilles_record_because_it_widened_around_the_yearly_mean.sql'::text),
    ('20260923042708'::text, 'the_twins_battery_paid_for_a_cooling_system_it_never_got_so_it_sat_out_a_demand_response_call'::text, '0450_the_twins_battery_paid_for_a_cooling_system_it_never_got_so_it_sat_out_a_demand_response_call.sql'::text),
    ('20260923053740'::text, 'the_intelligence_panel_counted_failures_as_refusals_and_showed_every_runs_solver_calls_as_this_ones'::text, '0451_the_intelligence_panel_counted_failures_as_refusals_and_showed_every_runs_solver_calls_as_this_ones.sql'::text),
    ('20260923060345'::text, 'the_decisions_stream_restated_every_waiting_vehicle_every_tick_and_the_ledger_never_saw_a_failed_agent_call'::text, '0452_the_decisions_stream_restated_every_waiting_vehicle_every_tick_and_the_ledger_never_saw_a_failed_agent_call.sql'::text),
    ('20260923060733'::text, 'a_repeat_is_the_next_decide_tick_and_standing_is_per_action'::text, '0453_a_repeat_is_the_next_decide_tick_and_standing_is_per_action.sql'::text),
    ('20260923061135'::text, 'events_are_their_own_rows_and_a_waiting_vehicle_is_one_row'::text, '0454_events_are_their_own_rows_and_a_waiting_vehicle_is_one_row.sql'::text),
    ('20260923061500'::text, 'every_decision_in_the_stream_says_what_it_decided_and_why'::text, '0455_every_decision_in_the_stream_says_what_it_decided_and_why.sql'::text),
    ('20260923062252'::text, 'the_kernel_card_counted_abstentions_as_refused_proposals'::text, '0456_the_kernel_card_counted_abstentions_as_refused_proposals.sql'::text),
    ('20260923063827'::text, 'a_held_deploy_is_a_state_not_an_event'::text, '0457_a_held_deploy_is_a_state_not_an_event.sql'::text),
    ('20260926033237'::text, 'a_bay_door_seated_cars_for_no_time_and_the_bay_could_not_credit_the_need_it_was_seated_for'::text, '0458_a_bay_door_seated_cars_for_no_time_and_the_bay_could_not_credit_the_need_it_was_seated_for.sql'::text),
    ('20260926033252'::text, 'stopping_a_run_relabelled_every_interrupted_bay_booking_so_the_interruption_record_vanished'::text, '0459_stopping_a_run_relabelled_every_interrupted_bay_booking_so_the_interruption_record_vanished.sql'::text),
    ('20260925200000'::text, 'the_cockpits_could_not_read_the_card_they_were_built_on_and_it_never_said_where_a_vehicle_was_booked'::text, '0460_the_cockpits_could_not_read_the_card_they_were_built_on_and_it_never_said_where_a_vehicle_was_booked.sql'::text),
    ('20260926032129'::text, 'the_depot_card_migration_never_classified_itself_so_the_recert_floor_restarted_every_column'::text, '0461_the_depot_card_migration_never_classified_itself_so_the_recert_floor_restarted_every_column.sql'::text),
    ('20260926040843'::text, '0462_the_events_feed_printed_real_time_painted_passing_rules_critical_and_restated_every_tick'::text, '0462_the_events_feed_printed_real_time_painted_passing_rules_critical_and_restated_every_tick.sql'::text),
    ('20260926045517'::text, '0463_a_charge_that_completed_below_its_visit_target_stayed_open_and_the_deploy_gate_looped_the_car_through_the_service_bay'::text, '0463_a_charge_that_completed_below_its_visit_target_stayed_open_and_the_deploy_gate_looped_the_car_through_the_service_bay.sql'::text),
    ('20260926045544'::text, '0464_the_deploy_gate_sent_every_kind_of_open_work_to_the_service_bay_and_named_the_wrong_work_as_missing'::text, '0464_the_deploy_gate_sent_every_kind_of_open_work_to_the_service_bay_and_named_the_wrong_work_as_missing.sql'::text),
    ('20260926045604'::text, '0465_the_command_door_dropped_the_step_a_gate_intake_carried_so_the_car_was_never_moved_again'::text, '0465_the_command_door_dropped_the_step_a_gate_intake_carried_so_the_car_was_never_moved_again.sql'::text),
    ('20260926045441'::text, '0466_the_run_list_counted_no_charge_sessions_for_any_run_and_printed_its_row_cap_as_a_count'::text, '0466_the_run_list_counted_no_charge_sessions_for_any_run_and_printed_its_row_cap_as_a_count.sql'::text),
    ('20260926052522'::text, 'the_gate_intake_picked_a_stall_its_own_gate_refused_and_each_refusal_left_a_phantom_hold'::text, '0467_the_gate_intake_picked_a_stall_its_own_gate_refused_and_each_refusal_left_a_phantom_hold.sql'::text),
    ('20260926055955'::text, 'the_service_bay_admitted_cars_on_their_step_alone_and_seated_the_boot_cohort_for_work_that_did_not_exist'::text, '0468_the_service_bay_admitted_cars_on_their_step_alone_and_seated_the_boot_cohort_for_work_that_did_not_exist.sql'::text),
    ('20260926060017'::text, 'the_service_sequencer_sent_every_ready_car_a_stage_command_every_tick_that_the_door_executed_as_nothing'::text, '0469_the_service_sequencer_sent_every_ready_car_a_stage_command_every_tick_that_the_door_executed_as_nothing.sql'::text),
    ('20260926062937'::text, 'the_run_list_showed_certification_arms_and_pushed_the_operators_own_runs_off_it'::text, '0470_the_run_list_showed_certification_arms_and_pushed_the_operators_own_runs_off_it.sql'::text),
    ('20260926063850'::text, 'the_staging_hold_booked_stalls_promised_to_another_car_and_left_each_refused_booking_held'::text, '0471_the_staging_hold_booked_stalls_promised_to_another_car_and_left_each_refused_booking_held.sql'::text),
    ('20260926070905'::text, 'the_inspection_seam_sent_cars_the_gate_intake_had_already_sent_and_the_door_kept_one_by_stall_id'::text, '0472_the_inspection_seam_sent_cars_the_gate_intake_had_already_sent_and_the_door_kept_one_by_stall_id.sql'::text),
    ('20260926070924'::text, 'the_inspection_seam_served_the_readiness_leg_as_a_second_interior_inspection'::text, '0473_the_inspection_seam_served_the_readiness_leg_as_a_second_interior_inspection.sql'::text),
    ('20260926112238'::text, 'a_car_moved_off_a_faulted_charger_was_staged_with_no_step_so_no_gate_read_it'::text, '0474_a_car_moved_off_a_faulted_charger_was_staged_with_no_step_so_no_gate_read_it.sql'::text),
    ('20260926112312'::text, 'the_deploy_gates_technician_flag_was_never_cleared_and_took_service_bay_seats_in_later_runs'::text, '0475_the_deploy_gates_technician_flag_was_never_cleared_and_took_service_bay_seats_in_later_runs.sql'::text),
    ('20260926112337'::text, 'the_gate_intake_booked_over_the_cars_own_hold_and_ran_with_no_booking'::text, '0476_the_gate_intake_booked_over_the_cars_own_hold_and_ran_with_no_booking.sql'::text),
    ('20260926112403'::text, 'the_energy_command_hashed_the_day_plans_solve_time_so_a_reserve_shaving_depot_could_not_certify'::text, '0477_the_energy_command_hashed_the_day_plans_solve_time_so_a_reserve_shaving_depot_could_not_certify.sql'::text),
    ('20260926115337'::text, 'the_dial_setter_kept_a_rows_first_writer_so_a_dial_named_who_created_it_not_who_set_it'::text, '0478_the_dial_setter_kept_a_rows_first_writer_so_a_dial_named_who_created_it_not_who_set_it.sql'::text),
    ('20260926115429'::text, 'the_solar_canopies_soiling_was_shared_by_every_run_so_an_arm_inherited_the_panels_the_last_run_left'::text, '0479_the_solar_canopies_soiling_was_shared_by_every_run_so_an_arm_inherited_the_panels_the_last_run_left.sql'::text),
    ('20260926115449'::text, 'the_reserve_shave_promotion_is_measured_again_on_arms_that_start_on_the_same_panels'::text, '0480_the_reserve_shave_promotion_is_measured_again_on_arms_that_start_on_the_same_panels.sql'::text),
    ('20260926122216'::text, 'a_dial_promotion_the_canon_keeps_failing_under_now_rolls_itself_back'::text, '0481_a_dial_promotion_the_canon_keeps_failing_under_now_rolls_itself_back.sql'::text),
    ('20260926122233'::text, 'the_dial_runner_opens_and_closes_its_own_overnight_window'::text, '0482_the_dial_runner_opens_and_closes_its_own_overnight_window.sql'::text),
    ('20260926132036'::text, 'a_recalled_cars_charge_was_closed_on_the_soc_it_left_with_before_the_arrival_drain'::text, '0483_a_recalled_cars_charge_was_closed_on_the_soc_it_left_with_before_the_arrival_drain.sql'::text),
    ('20260926132059'::text, 'a_finished_charge_kept_its_charger_booked_and_reserved_so_the_car_held_it_from_staging'::text, '0484_a_finished_charge_kept_its_charger_booked_and_reserved_so_the_car_held_it_from_staging.sql'::text),
    ('20260926143555'::text, 'the_dial_window_stays_closed_while_the_build_is_still_moving'::text, '0485_the_dial_window_stays_closed_while_the_build_is_still_moving.sql'::text),
    ('20260926145308'::text, 'the_battery_drains_while_the_car_is_out_and_otto_q_rereads_its_charge_need_every_tick'::text, '0486_the_battery_drains_while_the_car_is_out_and_otto_q_rereads_its_charge_need_every_tick.sql'::text),
    ('20260926152610'::text, 'the_crew_decides_first_and_the_engine_applies_it'::text, '0487_the_crew_decides_first_and_the_engine_applies_it.sql'::text),
    ('20260926160930'::text, 'the_wave_admission_edge_function_stops_moving_cars_under_the_live_tick'::text, '0488_the_wave_admission_edge_function_stops_moving_cars_under_the_live_tick.sql'::text),
    ('20260926161825'::text, 'the_completion_probe_reads_the_stall_the_work_was_done_in'::text, '0489_the_completion_probe_reads_the_stall_the_work_was_done_in.sql'::text),
    ('20260926161853'::text, 'the_refusal_reactor_leaves_a_car_the_decide_path_has_already_replanned'::text, '0490_the_refusal_reactor_leaves_a_car_the_decide_path_has_already_replanned.sql'::text),
    ('20260926170743'::text, 'an_ops_action_outside_the_whitelist_is_refused_and_says_so'::text, '0491_an_ops_action_outside_the_whitelist_is_refused_and_says_so.sql'::text),
    ('20260926170804'::text, 'the_orphan_sweep_ends_a_twin_session_on_its_runs_clock'::text, '0492_the_orphan_sweep_ends_a_twin_session_on_its_runs_clock.sql'::text),
    ('20260926183701'::text, 'a_refused_charge_books_nothing_and_a_charging_car_holds_no_other_charger'::text, '0493_a_refused_charge_books_nothing_and_a_charging_car_holds_no_other_charger.sql'::text),
    ('20260926190651'::text, 'the_charge_proposer_offers_only_a_charger_the_gate_accepts'::text, '0494_the_charge_proposer_offers_only_a_charger_the_gate_accepts.sql'::text),
    ('20260926201658'::text, 'the_greedy_optimizer_offers_only_a_charger_the_gate_accepts'::text, '0495_the_greedy_optimizer_offers_only_a_charger_the_gate_accepts.sql'::text),
    ('20260926200223'::text, 'the_intelligence_card_reads_the_playback_speed_the_run_is_paced_by'::text, '0496_the_intelligence_card_reads_the_playback_speed_the_run_is_paced_by.sql'::text),
    ('20260926204519'::text, 'a_run_seed_goes_to_the_cockpit_as_text'::text, '0497_a_run_seed_goes_to_the_cockpit_as_text.sql'::text),
    ('20260926210609'::text, 'the_cp_sat_frame_reads_the_calendar_the_gate_refuses_on'::text, '0498_the_cp_sat_frame_reads_the_calendar_the_gate_refuses_on.sql'::text),
    ('20260926210943'::text, 'the_proposal_selector_asks_the_calendar_the_gate_refuses_on'::text, '0499_the_proposal_selector_asks_the_calendar_the_gate_refuses_on.sql'::text),
    ('20260926214200'::text, 'a_parking_hold_lasts_as_long_as_its_car_is_parked'::text, '0500_a_parking_hold_lasts_as_long_as_its_car_is_parked.sql'::text),
    ('20260926221345'::text, 'the_wait_for_a_charger_is_measured_beside_kpi_5'::text, '0501_the_wait_for_a_charger_is_measured_beside_kpi_5.sql'::text),
    ('20260926232454'::text, 'the_recall_appointment_picks_a_staging_stall_the_gate_accepts'::text, '0502_the_recall_appointment_picks_a_staging_stall_the_gate_accepts.sql'::text),
    ('20260926232527'::text, 'the_refusal_reactor_leaves_a_refused_staging_appointment_to_the_cars_arrival'::text, '0503_the_refusal_reactor_leaves_a_refused_staging_appointment_to_the_cars_arrival.sql'::text),
    ('20260926235621'::text, 'an_inspection_closes_its_own_leg_not_the_readiness_check'::text, '0504_an_inspection_closes_its_own_leg_not_the_readiness_check.sql'::text),
    ('20260927002850'::text, 'a_twin_command_records_when_it_executed'::text, '0505_a_twin_command_records_when_it_executed.sql'::text),
    ('20260927004648'::text, 'a_vehicle_card_names_its_steps_and_says_when_one_is_overdue'::text, '0506_a_vehicle_card_names_its_steps_and_says_when_one_is_overdue.sql'::text),
    ('20260927005114'::text, 'a_vehicle_card_ends_the_current_step_when_it_will_end'::text, '0507_a_vehicle_card_ends_the_current_step_when_it_will_end.sql'::text),
    ('20260927012721'::text, 'a_charge_is_recorded_when_its_session_ends_with_the_energy_it_delivered'::text, '0508_a_charge_is_recorded_when_its_session_ends_with_the_energy_it_delivered.sql'::text),
    ('20260927020531'::text, 'a_charging_card_ends_when_the_charge_physics_says_it_will'::text, '0509_a_charging_card_ends_when_the_charge_physics_says_it_will.sql'::text),
    ('20260927030227'::text, 'one_air_temperature_for_the_whole_depot'::text, '0510_one_air_temperature_for_the_whole_depot.sql'::text),
    ('20260927034307'::text, 'the_interior_inspection_happens_during_the_charge'::text, '0511_the_interior_inspection_happens_during_the_charge.sql'::text),
    ('20260927050956'::text, 'the_cards_say_who_did_the_work'::text, '0512_the_cards_say_who_did_the_work.sql'::text),
    ('20260927050506'::text, 'the_weekly_refit_could_not_see_the_recert_runner_and_wrote_the_priors_under_a_pair'::text, '0513_the_weekly_refit_could_not_see_the_recert_runner_and_wrote_the_priors_under_a_pair.sql'::text),
    ('20260927052757'::text, 'the_charges_that_teach_the_booking_window_are_purged_with_their_run'::text, '0514_the_charges_that_teach_the_booking_window_are_purged_with_their_run.sql'::text),
    ('20260927060333'::text, 'the_ledger_records_what_the_charge_was_booked_for_and_aimed_at'::text, '0515_the_ledger_records_what_the_charge_was_booked_for_and_aimed_at.sql'::text),
    ('20260927061451'::text, 'the_booking_window_is_fitted_from_the_charges_with_the_run_s_stop_counted'::text, '0516_the_booking_window_is_fitted_from_the_charges_with_the_run_s_stop_counted.sql'::text),
    ('20260927062217'::text, 'a_calibrated_charge_window_behind_a_dial'::text, '0517_a_calibrated_charge_window_behind_a_dial.sql'::text),
    ('20260927074142'::text, 'one_rule_for_whether_a_car_needs_its_charge'::text, '0518_one_rule_for_whether_a_car_needs_its_charge.sql'::text),
    ('20260927074236'::text, 'the_charger_s_sensors_cannot_finish_an_inspection_on_a_car_that_has_left'::text, '0519_the_charger_s_sensors_cannot_finish_an_inspection_on_a_car_that_has_left.sql'::text),
    ('20260927081719'::text, 'a_paired_experiment_can_judge_the_booking_window_at_a_charge_s_own_cadence'::text, '0520_a_paired_experiment_can_judge_the_booking_window_at_a_charge_s_own_cadence.sql'::text),
    ('20260927085218'::text, 'the_charger_s_sensors_see_only_a_car_on_a_charger'::text, '0521_the_charger_s_sensors_see_only_a_car_on_a_charger.sql'::text),
    ('20260927111501'::text, 'the_dial_window_closes_before_its_last_pair_could_outlast_it'::text, '0522_the_dial_window_closes_before_its_last_pair_could_outlast_it.sql'::text),
    ('20260927122408'::text, 'a_dial_experiment_restarts_only_for_a_change_that_can_move_an_arm'::text, '0523_a_dial_experiment_restarts_only_for_a_change_that_can_move_an_arm.sql'::text),
    ('20260927131711'::text, 'a_start_stops_the_live_run_and_a_failed_seed_starts_nothing'::text, '0524_a_start_stops_the_live_run_and_a_failed_seed_starts_nothing.sql'::text),
    ('20260927131932'::text, 'the_charge_evidence_records_the_cadence_it_was_observed_at'::text, '0525_the_charge_evidence_records_the_cadence_it_was_observed_at.sql'::text),
    ('20260927140637'::text, 'a_visit_with_no_charge_does_its_cabin_work_where_the_car_is_parked'::text, '0526_a_visit_with_no_charge_does_its_cabin_work_where_the_car_is_parked.sql'::text),
    ('20260927140742'::text, 'kpi_two_counts_a_turn_when_a_car_leaves_a_service_point'::text, '0527_kpi_two_counts_a_turn_when_a_car_leaves_a_service_point.sql'::text),
    ('20260927150822'::text, 'kpi_four_counts_the_technicians_and_divides_by_the_cars_that_came_in'::text, '0528_kpi_four_counts_the_technicians_and_divides_by_the_cars_that_came_in.sql'::text),
    ('20260927151819'::text, 'a_guardrail_that_moves_off_zero_is_judged_and_the_verdict_names_the_unmeasured'::text, '0529_a_guardrail_that_moves_off_zero_is_judged_and_the_verdict_names_the_unmeasured.sql'::text),
    ('20260927153902'::text, 'unmet_demand_is_measured_from_the_cars_actually_out'::text, '0530_unmet_demand_is_measured_from_the_cars_actually_out.sql'::text),
    ('20260927161230'::text, 'the_learners_arms_start_through_the_operators_door'::text, '0531_the_learners_arms_start_through_the_operators_door.sql'::text),
    ('20260927164827'::text, 'the_challenger_asks_whether_the_chargers_could_do_more_while_cars_wait'::text, '0532_the_challenger_asks_whether_the_chargers_could_do_more_while_cars_wait.sql'::text),
    ('20260927171208'::text, 'the_charge_target_an_arm_is_given_is_the_one_it_charges_to'::text, '0533_the_charge_target_an_arm_is_given_is_the_one_it_charges_to.sql'::text),
    ('20260927173711'::text, 'an_experiment_can_wait_its_turn'::text, '0534_an_experiment_can_wait_its_turn.sql'::text),
    ('20260927175201'::text, 'a_top_off_is_offered_to_a_car_still_waiting_for_one'::text, '0535_a_top_off_is_offered_to_a_car_still_waiting_for_one.sql'::text),
    ('20260927180246'::text, 'the_cockpits_see_what_the_brain_questions_and_what_it_learns'::text, '0536_the_cockpits_see_what_the_brain_questions_and_what_it_learns.sql'::text),
    ('20260927194349'::text, 'a_question_is_one_the_next_scan_still_sees'::text, '0537_a_question_is_one_the_next_scan_still_sees.sql'::text),
    ('20260927210230'::text, 'a_challenger_grade_says_what_it_measures_and_what_tests_its_lever'::text, '0538_a_challenger_grade_says_what_it_measures_and_what_tests_its_lever.sql'::text),
    ('20260927223621'::text, 'a_car_charges_to_full_and_nothing_the_depot_decides_lowers_it'::text, '0539_a_car_charges_to_full_and_nothing_the_depot_decides_lowers_it.sql'::text),
    ('20260927230739'::text, 'every_result_the_learner_reaches_is_a_recommendation_a_person_ships'::text, '0540_every_result_the_learner_reaches_is_a_recommendation_a_person_ships.sql'::text),
    ('20260927230859'::text, 'a_car_charging_to_its_target_is_never_a_question'::text, '0541_a_car_charging_to_its_target_is_never_a_question.sql'::text),
    ('20260928003702'::text, 'a_car_that_owes_its_charge_goes_to_the_charger_and_no_gate_sends_a_car_out_unfinished'::text, '0542_a_car_that_owes_its_charge_goes_to_the_charger_and_no_gate_sends_a_car_out_unfinished.sql'::text),
    ('20260928013804'::text, 'no_car_leaves_the_depot_with_a_service_still_needed'::text, '0543_no_car_leaves_the_depot_with_a_service_still_needed.sql'::text),
    ('20260928033602'::text, 'a_car_that_is_not_finished_cannot_be_dispatched'::text, '0544_a_car_that_is_not_finished_cannot_be_dispatched.sql'::text),
    ('20260928034458'::text, 'no_queue_starves_a_car_that_cannot_leave_until_it_is_finished'::text, '0545_no_queue_starves_a_car_that_cannot_leave_until_it_is_finished.sql'::text),
    ('20260928053318'::text, 'a_car_waiting_for_a_charger_keeps_its_place_in_line'::text, '0546_a_car_waiting_for_a_charger_keeps_its_place_in_line.sql'::text),
    ('20260928074913'::text, 'a_charger_its_car_has_left_for_a_bay_is_free'::text, '0547_a_charger_its_car_has_left_for_a_bay_is_free.sql'::text),
    ('20260928093601'::text, 'a_paired_test_can_keep_a_fast_charger_for_a_car_that_wants_one'::text, '0548_a_paired_test_can_keep_a_fast_charger_for_a_car_that_wants_one.sql'::text),
    ('20260928111517'::text, 'a_car_seated_in_a_bay_early_is_served_now'::text, '0549_a_car_seated_in_a_bay_early_is_served_now.sql'::text),
    ('20260928163347'::text, 'a_charger_fault_from_the_cockpit_stops_the_charge'::text, '0550_a_charger_fault_from_the_cockpit_stops_the_charge.sql'::text),
    ('20260928180804'::text, 'a_car_keeps_its_place_in_the_charge_line_through_a_fault'::text, '0551_a_car_keeps_its_place_in_the_charge_line_through_a_fault.sql'::text),
    ('20260928170009'::text, 'the_fault_door_waits_for_the_tick_instead_of_deadlocking_with_it'::text, '0552_the_fault_door_waits_for_the_tick_instead_of_deadlocking_with_it.sql'::text),
    ('20260928184413'::text, 'a_hold_gives_way_and_a_car_is_in_a_bay_only_when_it_stands_in_one'::text, '0553_a_hold_for_a_car_that_cannot_come_gives_way_to_a_car_waiting_now.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_car_is_in_a_bay_only_when_it_stands_in_one'::text, '0554_a_car_is_in_a_bay_only_when_it_stands_in_one.sql'::text),
    ('20260928212503'::text, 'a_faulted_car_is_repaired_and_the_gate_flag_is_a_note'::text, '0555_a_faulted_car_is_repaired_before_it_goes_back_to_work.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_gates_patience_flag_is_a_note_for_a_person_not_service_work'::text, '0556_the_gates_patience_flag_is_a_note_for_a_person_not_service_work.sql'::text),
    ('20260928220015'::text, 'a_faulted_car_is_repaired_before_it_charges'::text, '0557_a_faulted_car_is_repaired_before_it_charges.sql'::text),
    ('20260928235524'::text, 'a_faulted_cars_repair_goes_first_in_its_plan'::text, '0558_a_faulted_cars_repair_goes_first_in_its_plan.sql'::text),
    ('20261004111417'::text, 'an_outside_agent_asks_through_one_door_and_a_person_decides'::text, '0559_an_outside_agent_asks_through_one_door_and_a_person_decides.sql'::text),
    ('20261004111501'::text, 'the_fleet_owner_cockpit_reads_its_own_agent_requests'::text, '0560_the_fleet_owner_cockpit_reads_its_own_agent_requests.sql'::text),
    ('20260929014318'::text, 'every_charger_stall_is_angled_and_the_database_says_so'::text, '0561_every_charger_stall_is_angled_and_the_database_says_so.sql'::text),
    ('20261013191424'::text, 'a_charger_is_not_held_for_a_car_still_on_its_way_back'::text, '0562_a_charger_is_not_held_for_a_car_still_on_its_way_back.sql'::text),
    ('20260929024700'::text, 'a_manual_start_interrupts_a_running_check'::text, '0564_a_manual_start_interrupts_a_running_check.sql'::text),
    ('20260929183923'::text, 'a_scorecard_that_counts_cars_served'::text, '0565_a_scorecard_that_counts_cars_served.sql'::text),
    ('20260929184316'::text, 'the_scorecard_reads_the_step_a_run_actually_took'::text, '0566_the_scorecard_reads_the_step_a_run_actually_took.sql'::text),
    ('20260929191451'::text, 'a_charger_build_out_lives_only_inside_a_test_day'::text, '0567_a_charger_build_out_lives_only_inside_a_test_day.sql'::text),
    ('20260929193249'::text, 'an_overnight_sweep_scores_one_test_day_at_a_time'::text, '0568_an_overnight_sweep_scores_one_test_day_at_a_time.sql'::text),
    ('20260929200104'::text, 'a_margin_ledger_prices_what_the_twin_measured'::text, '0569_a_margin_ledger_prices_what_the_twin_measured.sql'::text),
    ('20260930113817'::text, 'the_batch_optimizer_can_serve_cars_in_the_order_the_cursor_does'::text, '0570_the_batch_optimizer_can_serve_cars_in_the_order_the_cursor_does.sql'::text),
    ('20260930114255'::text, 'a_sweep_measures_a_dial_against_its_own_control'::text, '0571_a_sweep_measures_a_dial_against_its_own_control.sql'::text),
    ('20260930114616'::text, 'a_fleet_build_out_borrows_cars_for_one_test_day'::text, '0572_a_fleet_build_out_borrows_cars_for_one_test_day.sql'::text),
    ('20260930115308'::text, 'every_charge_and_service_takes_the_time_public_data_says'::text, '0573_every_charge_and_service_takes_the_time_public_data_says.sql'::text),
    ('20260930115405'::text, 'the_twin_prices_power_at_nashvilles_published_rate'::text, '0574_the_twin_prices_power_at_nashvilles_published_rate.sql'::text),
    ('20260930115452'::text, 'night_two_measures_what_a_customer_is_paying_for'::text, '0575_night_two_measures_what_a_customer_is_paying_for.sql'::text),
    ('20260930115650'::text, 'the_value_tab_reads_what_night_two_measured'::text, '0576_the_value_tab_reads_what_night_two_measured.sql'::text),
    ('20260930115753'::text, 'a_test_days_opening_surge_is_not_the_depots_peak'::text, '0577_a_test_days_opening_surge_is_not_the_depots_peak.sql'::text),
    ('20260930114742'::text, 'a_replicate_is_judged_on_what_it_did_not_on_its_own_run_id'::text, '0578_a_replicate_is_judged_on_what_it_did_not_on_its_own_run_id.sql'::text),
    ('20261002194411'::text, 'the_in_flight_probe_sees_an_overnight_sweep_arm'::text, '0579_the_in_flight_probe_sees_an_overnight_sweep_arm.sql'::text),
    ('20261002194524'::text, 'the_overnight_sweep_keeps_its_own_window_and_starts_no_arm_it_cannot_finish'::text, '0580_the_overnight_sweep_keeps_its_own_window_and_starts_no_arm_it_cannot_finish.sql'::text),
    ('20261002195422'::text, 'the_value_tab_names_the_test_a_charger_claim_failed'::text, '0581_the_value_tab_names_the_test_a_charger_claim_failed.sql'::text),
    ('20261002195507'::text, 'a_run_that_has_ended_dispatches_no_car'::text, '0582_a_run_that_has_ended_dispatches_no_car.sql'::text),
    ('20260929192241'::text, 'each_charger_choice_says_what_it_chose_from'::text, '0590_each_charger_choice_says_what_it_chose_from.sql'::text),
    ('20261001232134'::text, 'the_staging_stall_beside_the_gate_fills_last'::text, '0591_the_staging_stall_beside_the_gate_fills_last.sql'::text),
    ('20261001233144'::text, 'a_vehicle_card_names_each_steps_station_and_the_plan_it_replaced'::text, '0592_a_vehicle_card_names_each_steps_station_and_the_plan_it_replaced.sql'::text),
    ('20261002014128'::text, 'the_entrance_sign_stands_outside_the_fence_where_the_twin_draws_it'::text, '0593_the_entrance_sign_stands_outside_the_fence_where_the_twin_draws_it.sql'::text),
    ('20261002195616'::text, 'the_battery_never_charges_itself_into_the_billed_half_hour'::text, '0600_the_battery_never_charges_itself_into_the_billed_half_hour.sql'::text),
    ('20261002200039'::text, 'the_battery_forecast_charges_a_waiting_car_at_the_rate_its_battery_accepts'::text, '0601_the_battery_forecast_charges_a_waiting_car_at_the_rate_its_battery_accepts.sql'::text),
    ('PENDING'::text, 'the_calendar_keeps_the_exclusion_that_binds_and_sheds_the_one_it_subsumes'::text, '0602_the_calendar_keeps_the_exclusion_that_binds_and_sheds_the_one_it_subsumes.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_legacy_task_from_june_no_longer_strands_a_car_on_every_otto_q_test_day'::text, '0603_a_legacy_task_from_june_no_longer_strands_a_car_on_every_otto_q_test_day.sql'::text),
    ('20261002200316'::text, 'every_test_day_can_say_whether_its_fast_chargers_went_to_the_cars_that_needed_them'::text, '0604_every_test_day_can_say_whether_its_fast_chargers_went_to_the_cars_that_needed_them.sql'::text),
    ('20261004112442'::text, 'an_owners_agent_sets_what_its_own_cars_need_and_the_runs_end_puts_it_back'::text, '0605_an_owners_agent_sets_what_its_own_cars_need_and_the_runs_end_puts_it_back.sql'::text),
    ('20261004112719'::text, 'the_fleet_owner_cockpit_reads_what_its_agent_set'::text, '0606_the_fleet_owner_cockpit_reads_what_its_agent_set.sql'::text),
    ('20261004113110'::text, 'any_agent_is_welcomed_and_the_demo_passcode_opens_the_fleet_until_the_run_ends'::text, '0607_any_agent_is_welcomed_and_the_demo_passcode_opens_the_fleet_until_the_run_ends.sql'::text),
    ('20261004113230'::text, 'the_crew_and_the_twin_see_what_every_owners_agent_set_with_its_confirmation_code'::text, '0608_the_crew_and_the_twin_see_what_every_owners_agent_set_with_its_confirmation_code.sql'::text),
    ('20261007024116'::text, 'the_kpi_tab_reads_uptime_turnaround_service_and_energy'::text, '0609_the_kpi_tab_reads_uptime_turnaround_service_and_energy.sql'::text),
    ('20261007024824'::text, 'the_kpi_boards_turnaround_in_one_pass'::text, '0610_the_kpi_boards_turnaround_in_one_pass.sql'::text),
    ('20261007031040'::text, 'the_kpi_board_prices_the_demand_charge'::text, '0611_the_kpi_board_prices_the_demand_charge.sql'::text),
    ('20261007131113'::text, 'the_twin_sees_a_faulted_charger_and_when_it_comes_back'::text, '0612_the_twin_sees_a_faulted_charger_and_when_it_comes_back.sql'::text),
    ('20261007135127'::text, 'the_planners_learn_inside_the_run_where_their_offers_went'::text, '0613_the_planners_learn_inside_the_run_where_their_offers_went.sql'::text),
    ('20261007181946'::text, 'the_agent_can_order_the_charge_line_and_the_decide_path_disposes'::text, '0614_the_agent_can_order_the_charge_line_and_the_decide_path_disposes.sql'::text),
    ('20261007183516'::text, 'an_operators_demo_run_takes_the_agents_charge_order'::text, '0615_an_operators_demo_run_takes_the_agents_charge_order.sql'::text),
    ('20261007184459'::text, 'the_order_usage_counts_the_orders_that_seated_cars'::text, '0616_the_order_usage_counts_the_orders_that_seated_cars.sql'::text),
    ('20261007202316'::text, 'a_car_named_for_the_kind_not_free_waits_behind_the_cars_not_named'::text, '0617_a_car_named_for_the_kind_not_free_waits_behind_the_cars_not_named.sql'::text),
    ('20261007203510'::text, 'the_kernel_checks_the_agents_charge_order_against_its_own_before_taking_it'::text, '0618_the_kernel_checks_the_agents_charge_order_against_its_own_before_taking_it.sql'::text),
    ('20261008132327'::text, 'the_kernel_learns_how_long_a_charge_takes_and_when_a_car_comes_back'::text, '0619_the_kernel_learns_how_long_a_charge_takes_and_when_a_car_comes_back.sql'::text),
    ('20261008134303'::text, 'the_kernel_takes_an_agent_order_only_when_it_wins_most_futures'::text, '0620_the_kernel_takes_an_agent_order_only_when_it_wins_most_futures.sql'::text),
    ('20261008144612'::text, 'the_kernel_grades_its_own_check_in_hindsight'::text, '0621_the_kernel_grades_its_own_check_in_hindsight.sql'::text),
    ('20261008162412'::text, 'the_kernel_learns_each_cars_charge_clock_from_its_own_charges'::text, '0622_the_kernel_learns_each_cars_charge_clock_from_its_own_charges.sql'::text),
    ('20261008191129'::text, 'the_check_sees_cars_leave_and_come_back'::text, '0623_the_check_sees_cars_leave_and_come_back.sql'::text),
    ('20261008204412'::text, 'the_check_reads_each_cars_open_work'::text, '0624_the_check_reads_each_cars_open_work.sql'::text),
    ('20261008214932'::text, 'a_learned_model_knows_when_its_world_changed'::text, '0625_a_learned_model_knows_when_its_world_changed.sql'::text),
    ('20261008225037'::text, 'the_self_review_judges_the_clock_within_runs_and_ranks_what_to_build'::text, '0626_the_self_review_judges_the_clock_within_runs_and_ranks_what_to_build.sql'::text),
    ('20261009002205'::text, 'the_futures_call_cars_home_the_way_the_kernel_does'::text, '0627_the_futures_call_cars_home_the_way_the_kernel_does.sql'::text),
    ('20261009021006'::text, 'the_futures_drain_each_car_at_its_own_rate'::text, '0628_the_futures_drain_each_car_at_its_own_rate.sql'::text),
    ('20261009033733'::text, 'a_production_session_is_armed_and_no_agent_write_reaches_it'::text, '0629_a_production_session_is_armed_and_no_agent_write_reaches_it.sql'::text),
    ('20261009100905'::text, 'the_grader_reads_a_runs_stop_as_the_stop'::text, '0630_the_grader_reads_a_runs_stop_as_the_stop.sql'::text),
    ('20261009101257'::text, 'a_fault_owns_the_charge_it_cut'::text, '0631_a_fault_owns_the_charge_it_cut.sql'::text),
    ('20261009101743'::text, 'the_charge_clock_reads_the_air'::text, '0632_the_charge_clock_reads_the_air.sql'::text),
    ('20261009102050'::text, 'the_futures_spread_each_arrival_as_the_returns_show'::text, '0633_the_futures_spread_each_arrival_as_the_returns_show.sql'::text),
    ('20261009102518'::text, 'a_drain_is_timed_only_from_a_dispatch_the_depot_saw_begin'::text, '0634_a_drain_is_timed_only_from_a_dispatch_the_depot_saw_begin.sql'::text),
    ('20261009103141'::text, 'the_futures_take_chargers_down_as_the_depots_chargers_fail'::text, '0635_the_futures_take_chargers_down_as_the_depots_chargers_fail.sql'::text),
    ('20261009103417'::text, 'the_charge_clocks_spread_is_what_its_charges_show'::text, '0636_the_charge_clocks_spread_is_what_its_charges_show.sql'::text),
    ('20261009103821'::text, 'the_futures_read_the_latest_return_model_that_was_usable'::text, '0637_the_futures_read_the_latest_return_model_that_was_usable.sql'::text),
    ('20261009104044'::text, 'the_self_review_remembers_what_it_found'::text, '0638_the_self_review_remembers_what_it_found.sql'::text),
    ('20261009104324'::text, 'the_futures_hold_a_charger_for_the_car_the_calendar_names'::text, '0639_the_futures_hold_a_charger_for_the_car_the_calendar_names.sql'::text),
    ('20261009104502'::text, 'the_agent_sees_the_chargers_the_calendar_holds'::text, '0640_the_agent_sees_the_chargers_the_calendar_holds.sql'::text),
    ('20261009104632'::text, 'the_agent_sees_the_kernels_own_plan'::text, '0641_the_agent_sees_the_kernels_own_plan.sql'::text),
    ('20261009123213'::text, 'the_kernel_serves_a_long_wait_first_and_times_its_line_in_minutes'::text, '0642_the_kernel_serves_a_long_wait_first_and_times_its_line_in_minutes.sql'::text),
    ('20261009132013'::text, 'the_research_wing_tests_0642s_two_keys_in_the_twin'::text, '0643_the_research_wing_tests_0642s_two_keys_in_the_twin.sql'::text),
    ('20261009174701'::text, 'the_research_safety_check_judges_cars_not_served_across_a_look'::text, '0644_the_research_safety_check_judges_cars_not_served_across_a_look.sql'::text),
    ('PENDING'::text, 'the_nightly_run_purge_runs_again_and_never_takes_what_the_learning_reads'::text, '0645_the_nightly_run_purge_runs_again_and_never_takes_what_the_learning_reads.sql'::text),
    ('PENDING'::text, 'the_wall_clock_retention_never_takes_a_production_runs_shield_log'::text, '0646_the_wall_clock_retention_never_takes_a_production_runs_shield_log.sql'::text),
    ('20261009232411'::text, 'the_public_key_reads_no_vehicle_and_no_command'::text, '0647_the_public_key_reads_no_vehicle_and_no_command.sql'::text),
    ('20261009232737'::text, 'the_command_dock_answers_only_the_platform'::text, '0648_the_command_dock_answers_only_the_platform.sql'::text),
    ('20261009233223'::text, 'source_keys_are_issued_by_the_platform_and_bind_a_depot_and_a_data_source'::text, '0649_source_keys_are_issued_by_the_platform_and_bind_a_depot_and_a_data_source.sql'::text),
    ('20261010005456'::text, 'the_v2_door_takes_cloudevents_keeps_their_time_drops_duplicates_and_orders_them'::text, '0650_the_v2_door_takes_cloudevents_keeps_their_time_drops_duplicates_and_orders_them.sql'::text),
    ('20261010005934'::text, 'a_directive_leaves_with_an_id_a_version_an_expiry_and_the_depots_signing_key'::text, '0651_a_directive_leaves_with_an_id_a_version_an_expiry_and_the_depots_signing_key.sql'::text),
    ('20261010010118'::text, 'the_twin_applies_the_directives_it_is_handed_and_answers_each_with_an_ack'::text, '0652_the_twin_applies_the_directives_it_is_handed_and_answers_each_with_an_ack.sql'::text),
    ('20261010013631'::text, 'the_twin_speaks_to_otto_q_as_two_operators'::text, '0653_the_twin_speaks_to_otto_q_as_two_operators.sql'::text),
    ('20261010014628'::text, 'the_walk_reports_to_the_twin_and_the_ticks_let_its_operators_answer_first'::text, '0654_the_walk_reports_to_the_twin_and_the_ticks_let_its_operators_answer_first.sql'::text),
    ('20261010031137'::text, 'the_finalizer_leaves_a_directive_its_operator_answered_as_it_was_answered'::text, '0655_the_finalizer_leaves_a_directive_its_operator_answered_as_it_was_answered.sql'::text),
    ('20261010031436'::text, 'the_research_wing_measures_the_operator_door_in_the_twin'::text, '0656_the_research_wing_measures_the_operator_door_in_the_twin.sql'::text),
    ('20261010112938'::text, 'the_readiness_check_is_the_last_thing_a_visit_does'::text, '0657_the_readiness_check_is_the_last_thing_a_visit_does.sql'::text),
    ('20261010110559'::text, 'the_public_key_reads_only_what_a_cockpit_shows'::text, '0658_the_public_key_reads_only_what_a_cockpit_shows.sql'::text),
    ('20261010110931'::text, 'the_twins_chargers_can_be_depot_grade_and_the_research_wing_measures_it'::text, '0659_the_twins_chargers_can_be_depot_grade_and_the_research_wing_measures_it.sql'::text),
    ('20261010111333'::text, 'the_dispatch_ledger_counts_the_miles_the_car_drove'::text, '0690_the_dispatch_ledger_counts_the_miles_the_car_drove.sql'::text),
    ('20261010111503'::text, 'a_twin_operators_fault_report_goes_with_its_run'::text, '0691_a_twin_operators_fault_report_goes_with_its_run.sql'::text),
    ('20261010111739'::text, 'the_twins_operators_send_telemetry_and_faults_through_the_door'::text, '0692_the_twins_operators_send_telemetry_and_faults_through_the_door.sql'::text),
    ('20261010112022'::text, 'a_car_leaving_the_depot_is_reported_through_the_door'::text, '0693_a_car_leaving_the_depot_is_reported_through_the_door.sql'::text),
    ('20261010112739'::text, 'the_twins_chargers_speak_ocpp_2_0_1'::text, '0694_the_twins_chargers_speak_ocpp_2_0_1.sql'::text),
    ('20261010113609'::text, 'an_autonomous_cars_data_comes_off_while_it_charges'::text, '0695_an_autonomous_cars_data_comes_off_while_it_charges.sql'::text),
    ('20261010113746'::text, 'the_twins_roads_crash_at_the_filed_rate_and_the_cold_is_counted_once'::text, '0696_the_twins_roads_crash_at_the_filed_rate_and_the_cold_is_counted_once.sql'::text),
    ('PENDING'::text, 'the_charger_back_end_hears_the_twins_chargers_through_a_relay'::text, '0697_the_charger_back_end_hears_the_twins_chargers_through_a_relay.sql'::text),
    ('20261010113923'::text, 'a_new_visit_carries_the_work_the_visit_it_replaces_still_owes'::text, '0698_a_new_visit_carries_the_work_the_visit_it_replaces_still_owes.sql'::text),
    ('20261010110724'::text, 'the_twin_apps_determinism_canon_card_reads_again'::text, '0699_the_twin_apps_determinism_canon_card_reads_again.sql'::text),
    ('20261010111411'::text, 'an_owner_signs_in_and_connects_their_own_agent'::text, '0700_an_owner_signs_in_and_connects_their_own_agent.sql'::text),
    ('20261107060134'::text, 'a_signed_in_user_cannot_read_the_signing_key_or_call_the_signers_or_purge'::text, '0701_a_signed_in_user_cannot_read_the_signing_key_or_call_the_signers_or_purge.sql'::text),
    ('PENDING'::text, 'the_production_guard_knows_every_agent_by_name'::text, '0702_the_production_guard_knows_every_agent_by_name.sql'::text),
    ('20261013150710'::text, 'every_agent_pass_keeps_what_it_saw_and_what_it_changed'::text, '0703_every_agent_pass_keeps_what_it_saw_and_what_it_changed.sql'::text),
    ('20261013151002'::text, 'every_car_has_a_deterministic_scout_and_the_agent_reads_what_they_find'::text, '0704_every_car_has_a_deterministic_scout_and_the_agent_reads_what_they_find.sql'::text),
    ('20261013151112'::text, 'the_agent_is_consulted_when_something_changes_not_on_every_beat'::text, '0705_the_agent_is_consulted_when_something_changes_not_on_every_beat.sql'::text),
    ('20261013210919'::text, 'the_order_built_from_the_newest_board_stands_and_an_outranked_order_never_does'::text, '0706_the_order_built_from_the_newest_board_stands_and_an_outranked_order_never_does.sql'::text),
    ('20261013193522'::text, 'the_engine_notices_when_a_channel_goes_dark'::text, '0707_the_engine_notices_when_a_channel_goes_dark.sql'::text),
    ('20261013195202'::text, 'the_promotion_gate_can_ask_whether_the_check_tells_a_winning_order_from_a_losing_one'::text, '0708_the_promotion_gate_can_ask_whether_the_check_tells_a_winning_order_from_a_losing_one.sql'::text),
    ('20261013152102'::text, 'the_agents_return_wave_counts_this_runs_cars_not_every_run_ever'::text, '0709_the_agents_return_wave_counts_this_runs_cars_not_every_run_ever.sql'::text),
    ('20261013180020'::text, 'the_wake_gate_reads_the_record_the_claim_reads'::text, '0710_the_wake_gate_reads_the_record_the_claim_reads.sql'::text),
    ('20261013180804'::text, 'the_wake_gate_wakes_on_a_change_that_matters_not_on_every_wobble'::text, '0711_the_wake_gate_wakes_on_a_change_that_matters_not_on_every_wobble.sql'::text),
    ('20261013181932'::text, 'the_checks_futures_are_drawn_from_the_world_not_from_the_runs_minted_id'::text, '0712_the_checks_futures_are_drawn_from_the_world_not_from_the_runs_minted_id.sql'::text),
    ('20261013182717'::text, 'one_agent_pass_holds_its_claim_for_as_long_as_a_pass_can_take'::text, '0713_one_agent_pass_holds_its_claim_for_as_long_as_a_pass_can_take.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_lease_catalog_row_says_what_the_claim_does'::text, '0714_the_lease_catalog_row_says_what_the_claim_does.sql'::text),
    ('20261014144327'::text, 'a_car_with_maintenance_or_calibration_due_gets_it_before_it_leaves'::text, '0715_a_car_with_maintenance_or_calibration_due_gets_it_before_it_leaves.sql'::text),
    ('20261013184608'::text, 'the_feed_agents_propose_the_twins_world_and_a_person_promotes_it'::text, '0716_the_feed_agents_propose_the_twins_world_and_a_person_promotes_it.sql'::text),
    ('20261013201139'::text, 'the_board_calls_eighty_percent_a_priority_band_not_a_floor'::text, '0717_the_board_calls_eighty_percent_a_priority_band_not_a_floor.sql'::text),
    ('20261013210801'::text, 'production_runs_the_world_phases_the_twin_certifies'::text, '0718_production_runs_the_world_phases_the_twin_certifies.sql'::text),
    ('20261013211005'::text, 'production_start_takes_the_world_as_the_operator_door_does'::text, '0719_production_start_takes_the_world_as_the_operator_door_does.sql'::text),
    ('20261107060329'::text, 'a_signed_in_user_cannot_call_the_black_box_export_functions'::text, '0720_a_signed_in_user_cannot_call_the_black_box_export_functions.sql'::text),
    ('PENDING'::text, 'a_signed_in_owner_changes_production_under_their_own_name'::text, '0721_a_signed_in_owner_changes_production_under_their_own_name.sql'::text),
    ('PENDING'::text, 'the_engine_signs_with_a_new_key_and_every_old_signature_still_verifies'::text, '0722_the_engine_signs_with_a_new_key_and_every_old_signature_still_verifies.sql'::text),
    ('PENDING'::text, 'a_charges_closing_frames_name_the_charger_that_sent_them'::text, '0723_a_charges_closing_frames_name_the_charger_that_sent_them.sql'::text),
    ('20261017060928'::text, 'forty_robotic_fast_chargers_are_a_test_day_before_they_are_the_depot'::text, '0724_forty_robotic_fast_chargers_are_a_test_day_before_they_are_the_depot.sql'::text),
    ('20261017063328'::text, 'forty_fast_chargers_on_a_normal_day_where_the_service_bays_are_not_the_wall'::text, '0725_forty_fast_chargers_on_a_normal_day_where_the_service_bays_are_not_the_wall.sql'::text),
    ('20261017072652'::text, 'a_shared_power_cabinet_divides_its_power_and_the_twin_can_model_one'::text, '0726_a_shared_power_cabinet_divides_its_power_and_the_twin_can_model_one.sql'::text),
    ('20261017072928'::text, 'the_site_power_gate_can_read_the_meter_instead_of_guessing'::text, '0727_the_site_power_gate_can_read_the_meter_instead_of_guessing.sql'::text),
    ('20261017073142'::text, 'forty_robotic_chargers_on_todays_service_through_shared_cabinets'::text, '0728_forty_robotic_chargers_on_todays_service_through_shared_cabinets.sql'::text),
    ('20261017081553'::text, 'a_site_that_divides_its_power_is_judged_by_the_limit_it_holds'::text, '0729_a_site_that_divides_its_power_is_judged_by_the_limit_it_holds.sql'::text),
    ('20261017082241'::text, 'twenty_fast_chargers_on_the_same_normal_day_to_find_the_knee'::text, '0730_twenty_fast_chargers_on_the_same_normal_day_to_find_the_knee.sql'::text),
    ('20261017083042'::text, 'the_battery_plans_for_the_bill_the_value_view_reads'::text, '0731_the_battery_plans_for_the_bill_the_value_view_reads.sql'::text),
    ('20261017105250'::text, 'two_more_seeds_for_the_four_cells_the_recommendation_rests_on'::text, '0732_two_more_seeds_for_the_four_cells_the_recommendation_rests_on.sql'::text),
    ('20261017110658'::text, 'a_shared_pool_gives_a_new_car_what_it_has_spare'::text, '0733_a_shared_pool_gives_a_new_car_what_it_has_spare.sql'::text),
    ('20261017111846'::text, 'the_same_morning_at_half_the_tick_to_measure_what_the_tick_costs'::text, '0734_the_same_morning_at_half_the_tick_to_measure_what_the_tick_costs.sql'::text),
    ('20261017161641'::text, 'a_car_answers_a_command_in_the_tick_it_is_given'::text, '0735_a_car_answers_a_command_in_the_tick_it_is_given.sql'::text),
    ('20261017163802'::text, 'a_realistic_promise_at_arrival_and_its_grade'::text, '0736_a_realistic_promise_at_arrival_and_its_grade.sql'::text),
    ('20261017164907'::text, 'a_held_site_powers_the_cars_due_first'::text, '0737_a_held_site_powers_the_cars_due_first.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_nightly_charge_clock_refit_gets_the_time_it_needs'::text, '0738_the_nightly_charge_clock_refit_gets_the_time_it_needs.sql'::text),
    ('20261017173306'::text, 'a_promise_counts_the_cars_still_waiting'::text, '0739_a_promise_counts_the_cars_still_waiting.sql'::text),
    ('20261017174210'::text, 'a_promise_on_the_busy_day'::text, '0740_a_promise_on_the_busy_day.sql'::text),
    ('20261017182220'::text, 'the_promise_is_graded_beside_what_the_owner_app_says'::text, '0741_the_promise_is_graded_beside_what_the_owner_app_says.sql'::text),
    ('20261017185512'::text, 'a_promise_stays_honest_while_the_car_waits'::text, '0742_a_promise_stays_honest_while_the_car_waits.sql'::text),
    ('20261018110944'::text, 'the_bay_calendar_seats_each_car_on_its_own'::text, '0743_the_bay_calendar_seats_each_car_on_its_own.sql'::text),
    ('20261018111140'::text, 'a_bay_hold_follows_a_charge_that_runs_past_its_plan'::text, '0744_a_bay_hold_follows_a_charge_that_runs_past_its_plan.sql'::text),
    ('20261018111301'::text, 'the_itinerary_plans_each_charge_on_a_charger_the_depot_has'::text, '0745_the_itinerary_plans_each_charge_on_a_charger_the_depot_has.sql'::text),
    ('20261018111429'::text, 'robotic_wash_lanes_and_bay_work_timed_by_the_work'::text, '0746_robotic_wash_lanes_and_bay_work_timed_by_the_work.sql'::text),
    ('20261018111537'::text, 'the_bay_line_serves_the_car_that_rejoins_service_soonest'::text, '0747_the_bay_line_serves_the_car_that_rejoins_service_soonest.sql'::text),
    ('20261018111650'::text, 'an_evidence_table_refuses_truncate_and_only_a_migration_says_what_is_evidence'::text, '0748_an_evidence_table_refuses_truncate_and_only_a_migration_says_what_is_evidence.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'an_evidence_table_is_not_dropped_by_accident'::text, '0749_an_evidence_table_is_not_dropped_by_accident.sql'::text),
    ('20261018112027'::text, 'every_bay_seat_ends_in_its_leg_and_its_service_record'::text, '0750_every_bay_seat_ends_in_its_leg_and_its_service_record.sql'::text),
    ('20261018112154'::text, 'in_production_only_a_person_answers_a_technician_question'::text, '0751_in_production_only_a_person_answers_a_technician_question.sql'::text),
    ('20261018112438'::text, 'a_service_reported_done_ends_in_its_leg_and_its_service_record'::text, '0752_a_service_reported_done_ends_in_its_leg_and_its_service_record.sql'::text),
    ('20261018112725'::text, 'a_repair_waits_for_its_green_light_at_every_door'::text, '0753_a_repair_waits_for_its_green_light_at_every_door.sql'::text),
    ('20261018112908'::text, 'a_billed_half_hour_holds_thirty_minutes'::text, '0754_a_billed_half_hour_holds_thirty_minutes.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_parked_car_leaves_its_stall_before_the_calendar_seats_it'::text, '0755_a_parked_car_leaves_its_stall_before_the_calendar_seats_it.sql'::text),
    ('20261018113339'::text, 'a_proposal_ages_on_the_clock_it_was_stamped_in'::text, '0756_a_proposal_ages_on_the_clock_it_was_stamped_in.sql'::text),
    ('20261018113640'::text, 'a_bay_seat_that_finished_early_is_done'::text, '0757_a_bay_seat_that_finished_early_is_done.sql'::text),
    ('20261019134637'::text, 'a_fast_chargers_cleaning_arm_cleans_the_cabin_while_the_car_charges'::text, '0758_a_fast_chargers_cleaning_arm_cleans_the_cabin_while_the_car_charges.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'canopy_b_is_restriped_for_ten_more_robotic_fast_chargers'::text, '0759_canopy_b_is_restriped_for_ten_more_robotic_fast_chargers.sql'::text),
    ('20261020213742'::text, 'a_car_the_cleaning_arm_is_cleaning_keeps_its_stall_when_the_charge_arm_lets_go'::text, '0760_a_car_the_cleaning_arm_is_cleaning_keeps_its_stall_when_the_charge_arm_lets_go.sql'::text),
    ('20261020225005'::text, 'a_car_held_at_its_charger_is_passed_over_by_the_bay_doors'::text, '0761_a_car_held_at_its_charger_is_passed_over_by_the_bay_doors.sql'::text),
    ('20261021022543'::text, 'the_snapshot_says_when_each_cars_bay_work_started_and_ends'::text, '0762_the_snapshot_says_when_each_cars_bay_work_started_and_ends.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'canopy_c_is_restriped_and_the_twin_depot_has_no_standard_chargers'::text, '0763_canopy_c_is_restriped_and_the_twin_depot_has_no_standard_chargers.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'every_car_that_charges_gets_the_overhead_arms_cabin_clean'::text, '0764_every_car_that_charges_gets_the_overhead_arms_cabin_clean.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'every_charge_is_cleaned_however_short_and_a_topped_off_car_has_its_visit_as_it_plugs_in'::text, '0765_every_charge_is_cleaned_however_short_and_a_topped_off_car_has_its_visit_as_it_plugs_in.sql'::text),
    ('20261024044503'::text, 'the_agents_board_reads_the_arrival_forecast_without_writing_it'::text, '0766_the_agents_board_reads_the_arrival_forecast_without_writing_it.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'a_cabin_clean_a_charger_fault_cut_short_is_done_at_the_cars_next_post'::text, '0767_a_cabin_clean_a_charger_fault_cut_short_is_done_at_the_cars_next_post.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_demo_metronome_ticks_through_the_whole_minute'::text, '0768_the_demo_metronome_ticks_through_the_whole_minute.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_agent_wakes_when_a_charger_is_free_or_a_car_in_line_is_due'::text, '0769_the_agent_wakes_when_a_charger_is_free_or_a_car_in_line_is_due.sql'::text),
    ('20261024163830'::text, 'a_car_that_owes_no_charge_is_ready_for_its_bay_whatever_its_plan_says'::text, '0780_a_car_that_owes_no_charge_is_ready_for_its_bay_whatever_its_plan_says.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_charge_line_serves_first_the_cars_a_charge_sends_home'::text, '0781_the_charge_line_serves_first_the_cars_a_charge_sends_home.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'when_every_post_is_taken_a_car_takes_a_free_bay_first'::text, '0782_when_every_post_is_taken_a_car_takes_a_free_bay_first.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_agents_board_says_where_the_depots_wall_is'::text, '0783_the_agents_board_says_where_the_depots_wall_is.sql'::text),
    ('APPLIED-NO-LEDGER-ROW'::text, 'the_check_takes_an_agents_order_only_when_no_owner_is_worse_off'::text, '0784_the_check_takes_an_agents_order_only_when_no_owner_is_worse_off.sql'::text),
    ('20261102140211'::text, 'a_car_on_a_charger_comes_to_its_bay_when_the_charge_it_is_on_ends'::text, '0785_a_car_on_a_charger_comes_to_its_bay_when_the_charge_it_is_on_ends.sql'::text),
    ('PENDING'::text, 'the_stop_door_takes_the_runs_row_before_the_proposals'::text, '0790_the_stop_door_takes_the_runs_row_before_the_proposals.sql'::text),
    ('20261107060711'::text, 'a_signed_in_user_cannot_pause_resume_start_or_stop_a_run_and_a_pause_or_resume_never_writes_over_a_stopped_run'::text, '0791_a_signed_in_user_cannot_pause_resume_start_or_stop_a_run_and_a_pause_or_resume_never_writes_over_a_stopped_run.sql'::text),
    ('20261103041827'::text, 'a_faulted_post_lets_its_car_go_whatever_the_cleaning_arm_is_doing'::text, '0792_a_faulted_post_lets_its_car_go_whatever_the_cleaning_arm_is_doing.sql'::text),
    ('20261103155140'::text, 'the_research_wing_writes_its_findings_where_the_twin_can_read_them'::text, '0793_the_research_wing_writes_its_findings_where_the_twin_can_read_them.sql'::text),
    ('20261105210912'::text, 'the_end_state_fingerprint_sets_aside_the_leg_id_the_cleaning_arm_mints'::text, '0794_the_end_state_fingerprint_sets_aside_the_leg_id_the_cleaning_arm_mints.sql'::text),
    ('20261105213348'::text, 'the_agents_charge_order_becomes_a_background_challenger_and_the_agent_wakes_for_exceptions'::text, '0795_the_agents_charge_order_becomes_a_background_challenger_and_the_agent_wakes_for_exceptions.sql'::text),
    ('20261106012557'::text, 'the_scorecard_does_not_count_a_service_done_on_a_second_try_as_left_open'::text, '0796_the_scorecard_does_not_count_a_service_done_on_a_second_try_as_left_open.sql'::text),
    ('20261106025354'::text, 'the_battery_holds_its_call_reserve_only_as_the_window_nears_and_its_floor_can_stop_rising_at_a_surge'::text, '0797_the_battery_holds_its_call_reserve_only_as_the_window_nears_and_its_floor_can_stop_rising_at_a_surge.sql'::text),
    ('20261106132144'::text, 'the_arm_is_offered_a_car_again_after_the_ticks_completions_and_a_car_off_its_post_is_let_go_at_once'::text, '0798_the_arm_is_offered_a_car_again_after_the_ticks_completions_and_a_car_off_its_post_is_let_go_at_once.sql'::text),
    ('20261106174023'::text, 'plan_follow_yields_to_a_live_grid_call_and_follows_a_plan_only_while_it_is_fresh'::text, '0799_plan_follow_yields_to_a_live_grid_call_and_follows_a_plan_only_while_it_is_fresh.sql'::text),
    ('20261106174158'::text, 'the_scorecard_does_not_count_the_arms_routine_clean_as_needed_work_left_open'::text, '0800_the_scorecard_does_not_count_the_arms_routine_clean_as_needed_work_left_open.sql'::text),
    ('20261106174327'::text, 'the_arms_registration_draw_is_keyed_on_what_a_run_reproduces_not_on_the_cycles_minted_id'::text, '0801_the_arms_registration_draw_is_keyed_on_what_a_run_reproduces_not_on_the_cycles_minted_id.sql'::text),
    ('20261106174427'::text, 'a_recall_deferred_for_want_of_a_stall_opens_no_visit'::text, '0802_a_recall_deferred_for_want_of_a_stall_opens_no_visit.sql'::text),
    ('20261106174749'::text, 'the_battery_learns_its_load_forecast_from_the_depots_own_days'::text, '0803_the_battery_learns_its_load_forecast_from_the_depots_own_days.sql'::text),
    ('20261106175051'::text, 'the_battery_plans_its_day_on_the_learned_forecast_and_the_planner_answers_from_outside'::text, '0804_the_battery_plans_its_day_on_the_learned_forecast_and_the_planner_answers_from_outside.sql'::text),
    ('20261106175321'::text, 'the_battery_grades_its_day_against_perfect_foresight'::text, '0805_the_battery_grades_its_day_against_perfect_foresight.sql'::text),
    ('20261106183952'::text, 'the_battery_planner_keeps_time_on_a_tick_shorter_than_its_step'::text, '0806_the_battery_planner_keeps_time_on_a_tick_shorter_than_its_step.sql'::text),
    ('20261106184139'::text, 'the_battery_grade_reads_its_day_in_five_minute_steps_whatever_the_tick'::text, '0807_the_battery_grade_reads_its_day_in_five_minute_steps_whatever_the_tick.sql'::text),
    ('20261107054553'::text, 'the_battery_forecast_is_usable_only_where_its_band_was_measured'::text, '0808_the_battery_forecast_is_usable_only_where_its_band_was_measured.sql'::text),
    ('PENDING'::text, 'the_battery_forecast_is_shrunk_as_far_as_its_own_misses_say_and_defers_to_the_day_plan_where_that_misses_less'::text, '0809_the_battery_forecast_is_shrunk_as_far_as_its_own_misses_say_and_defers_to_the_day_plan_where_that_misses_less.sql'::text),
    ('20261111151626'::text, 'the_twin_depot_has_an_electrical_one_line_and_every_transformer_is_measured'::text, '0810_the_twin_depot_has_an_electrical_one_line_and_every_transformer_is_measured.sql'::text),
    ('20261111151643'::text, 'five_standard_chargers_no_stall_names_are_decommissioned'::text, '0811_five_standard_chargers_no_stall_names_are_decommissioned.sql'::text),
    ('20261111153741'::text, 'the_right_size_reading_also_carries_the_busiest_half_hour'::text, '0812_the_right_size_reading_also_carries_the_busiest_half_hour.sql'::text),
    ('20261111180445'::text, 'the_electrical_yard_is_on_the_site_record_and_the_fourth_solar_array_is_the_carports'::text, '0813_the_electrical_yard_is_on_the_site_record_and_the_fourth_solar_array_is_the_carports.sql'::text),
    ('20261112024432'::text, 'the_cleaning_arm_stops_for_an_item_left_in_the_cabin_and_an_attendant_secures_it'::text, '0814_the_cleaning_arm_stops_for_an_item_left_in_the_cabin_and_an_attendant_secures_it.sql'::text),
    ('20261112030415'::text, '0815_the_fast_chargers_arm_does_the_interior_deep_clean_so_no_door_opens_in_the_wash_bay'::text, '0815_the_fast_chargers_arm_does_the_interior_deep_clean_so_no_door_opens_in_the_wash_bay.sql'::text),
    ('20261112060812'::text, '0816_a_car_still_to_charge_keeps_its_deep_clean_for_its_posts_arm'::text, '0816_a_car_still_to_charge_keeps_its_deep_clean_for_its_posts_arm.sql'::text),
    ('20261112140245'::text, '0817_the_wash_bay_is_exterior_only_and_cabin_work_is_done_at_a_fast_charger_post'::text, '0817_the_wash_bay_is_exterior_only_and_cabin_work_is_done_at_a_fast_charger_post.sql'::text),
    ('20261112140612'::text, '0818_the_twin_snapshot_names_the_post_of_a_cabin_stop'::text, '0818_the_twin_snapshot_names_the_post_of_a_cabin_stop.sql'::text),
    ('20261112141807'::text, '0819_the_wash_triage_leaves_a_car_on_its_cabin_stop'::text, '0819_the_wash_triage_leaves_a_car_on_its_cabin_stop.sql'::text),
    ('20261112163417'::text, '0820_a_cabin_stop_may_use_a_post_whose_charger_is_faulted_and_a_car_to_charge_and_clean_waits_for_a_fast_charger'::text, '0820_a_cabin_stop_may_use_a_post_whose_charger_is_faulted_and_a_car_to_charge_and_clean_waits_for_a_fast_charger.sql'::text),
    ('20261112202531'::text, '0821_a_car_to_charge_has_its_cabin_clean_on_its_visit_before_it_is_seated_and_a_cabin_stop_records_its_posts_charger'::text, '0821_a_car_to_charge_has_its_cabin_clean_on_its_visit_before_it_is_seated_and_a_cabin_stop_records_its_posts_charger.sql'::text),
    ('20261113003556'::text, '0822_a_due_cabin_clean_is_done_during_the_charge_and_a_cabin_stop_takes_its_turn_in_the_charge_line'::text, '0822_a_due_cabin_clean_is_done_during_the_charge_and_a_cabin_stop_takes_its_turn_in_the_charge_line.sql'::text),
    ('20261113030227'::text, '0823_the_agent_is_told_why_it_was_woken_and_what_it_said_last'::text, '0823_the_agent_is_told_why_it_was_woken_and_what_it_said_last.sql'::text),
    ('20261113044222'::text, '0824_a_car_is_charged_only_at_a_post_whose_arm_stands_on_its_charge_port_side'::text, '0824_a_car_is_charged_only_at_a_post_whose_arm_stands_on_its_charge_port_side.sql'::text),
    ('20261113054256'::text, '0825_a_car_declined_for_its_charge_port_side_takes_the_kernels_own_post'::text, '0825_a_car_declined_for_its_charge_port_side_takes_the_kernels_own_post.sql'::text),
    ('20261114160047'::text, '0826_every_fast_charger_arm_stands_on_the_cars_left'::text, '0826_every_fast_charger_arm_stands_on_the_cars_left.sql'::text),
    ('20261113195431'::text, '0827_a_car_whose_open_door_meets_its_connector_is_cleaned_after_its_charge'::text, '0827_a_car_whose_open_door_meets_its_connector_is_cleaned_after_its_charge.sql'::text),
    ('20261113210428'::text, '0828_the_arm_is_asked_about_a_car_cleaned_after_its_charge_before_the_car_is_released'::text, '0828_the_arm_is_asked_about_a_car_cleaned_after_its_charge_before_the_car_is_released.sql'::text),
    ('20261114004743'::text, '0829_a_car_whose_cabin_clean_is_done_at_a_post_is_in_no_bays_line'::text, '0829_a_car_whose_cabin_clean_is_done_at_a_post_is_in_no_bays_line.sql'::text),
    ('20261114005209'::text, '0830_the_arm_of_a_car_cleaned_after_its_charge_starts_where_the_charge_is_stopped'::text, '0830_the_arm_of_a_car_cleaned_after_its_charge_starts_where_the_charge_is_stopped.sql'::text),
    ('20261114031206'::text, '0831_a_car_cleaned_after_its_charge_is_cleaned_on_an_immediate_turnaround_too'::text, '0831_a_car_cleaned_after_its_charge_is_cleaned_on_an_immediate_turnaround_too.sql'::text),
    ('20261114034649'::text, '0832_a_clean_cut_short_by_a_charger_fault_is_asked_for_again_where_the_next_charge_is_stopped'::text, '0832_a_clean_cut_short_by_a_charger_fault_is_asked_for_again_where_the_next_charge_is_stopped.sql'::text),
    ('20261114055208'::text, '0833_the_twin_depots_fleet_carries_24_ojais_and_6_lucid_gravities'::text, '0833_the_twin_depots_fleet_carries_24_ojais_and_6_lucid_gravities.sql'::text),
    ('20261114062710'::text, '0834_an_agents_directive_is_graded_against_the_brief_it_answered'::text, '0834_an_agents_directive_is_graded_against_the_brief_it_answered.sql'::text),
    ('20261114062842'::text, '0835_the_grades_view_drops_a_mark_a_stored_answer_never_carries'::text, '0835_the_grades_view_drops_a_mark_a_stored_answer_never_carries.sql'::text),
    ('20261114072352'::text, '0836_a_bay_held_for_a_car_on_its_way_in_is_not_idle_with_a_car_ready'::text, '0836_a_bay_held_for_a_car_on_its_way_in_is_not_idle_with_a_car_ready.sql'::text),
    ('20261114153539'::text, '0837_a_busy_day_no_longer_shortens_every_cars_maintenance_interval'::text, '0837_a_busy_day_no_longer_shortens_every_cars_maintenance_interval.sql'::text),
    ('20261114154052'::text, '0838_scheduled_service_comes_from_a_cars_own_interval_and_a_fault_is_rare'::text, '0838_scheduled_service_comes_from_a_cars_own_interval_and_a_fault_is_rare.sql'::text),
    ('20261114182421'::text, '0839_an_arm_clean_cut_short_is_owed_and_is_finished_before_the_car_leaves'::text, '0839_an_arm_clean_cut_short_is_owed_and_is_finished_before_the_car_leaves.sql'::text),
    ('20261116145457'::text, '0840_each_canopy_board_is_on_the_one_line_and_is_measured_from_its_working_arms'::text, '0840_each_canopy_board_is_on_the_one_line_and_is_measured_from_its_working_arms.sql'::text),
    ('20261116163709'::text, '0841_a_visit_made_with_no_run_id_carries_what_the_visit_it_replaces_still_owes'::text, '0841_a_visit_made_with_no_run_id_carries_what_the_visit_it_replaces_still_owes.sql'::text),
    ('20261117233648'::text, '0842_the_service_bays_tire_robot_replaces_worn_tires_and_rotates_them_each_quarter'::text, '0842_the_service_bays_tire_robot_replaces_worn_tires_and_rotates_them_each_quarter.sql'::text),
    ('20261117235604'::text, '0843_a_bay_seat_in_the_twin_snapshot_names_the_work_it_is_doing'::text, '0843_a_bay_seat_in_the_twin_snapshot_names_the_work_it_is_doing.sql'::text),
    ('20261117235645'::text, '0844_a_car_the_needs_card_sends_to_a_bay_is_not_admitted_again_in_the_same_tick'::text, '0844_a_car_the_needs_card_sends_to_a_bay_is_not_admitted_again_in_the_same_tick.sql'::text),
    ('20261118010216'::text, '0845_a_car_that_owes_its_tire_job_does_not_leave_before_the_robot_has_done_it'::text, '0845_a_car_that_owes_its_tire_job_does_not_leave_before_the_robot_has_done_it.sql'::text),
    ('20261118040158'::text, '0846_a_service_bay_seat_says_why_the_car_is_there_and_its_booking_names_the_work'::text, '0846_a_service_bay_seat_says_why_the_car_is_there_and_its_booking_names_the_work.sql'::text),
    ('20261118181246'::text, '0847_a_run_starts_with_service_bay_work_rare_and_the_needs_card_counts_a_cars_service_cycles_as_its_wear_does'::text, '0847_a_run_starts_with_service_bay_work_rare_and_the_needs_card_counts_a_cars_service_cycles_as_its_wear_does.sql'::text),
    ('20261118184018'::text, '0848_a_service_bay_seat_proposed_from_outside_is_taken_only_while_the_car_still_owes_the_bay'::text, '0848_a_service_bay_seat_proposed_from_outside_is_taken_only_while_the_car_still_owes_the_bay.sql'::text),
    ('20261123030919'::text, '0849_a_demo_run_opens_on_a_yard_already_at_work_and_otto_q_decides_before_the_first_frame'::text, '0849_a_demo_run_opens_on_a_yard_already_at_work_and_otto_q_decides_before_the_first_frame.sql'::text),
    ('20261130183150'::text, '0850_the_twin_says_whether_the_charging_halls_doors_work_or_stand_open'::text, '0850_the_twin_says_whether_the_charging_halls_doors_work_or_stand_open.sql'::text),
    ('20261201195635'::text, '0851_the_arrival_arch_does_the_walkaround_as_the_car_drives_through'::text, '0851_the_arrival_arch_does_the_walkaround_as_the_car_drives_through.sql'::text),
    ('20261201201109'::text, '0852_a_perimeter_walkaround_leaves_its_service_detail_record'::text, '0852_a_perimeter_walkaround_leaves_its_service_detail_record.sql'::text),
    ('20261204001054'::text, '0853_the_charging_canopies_stand_twice_as_far_apart_and_the_database_says_so'::text, '0853_the_charging_canopies_stand_twice_as_far_apart_and_the_database_says_so.sql'::text),
    ('20261204033341'::text, '0854_the_light_poles_stand_clear_of_every_car_and_outside_the_halls'::text, '0854_the_light_poles_stand_clear_of_every_car_and_outside_the_halls.sql'::text),
    ('20261204044253'::text, '0855_the_gate_arches_confirm_each_car_in_and_out_and_each_visit_leaves_a_custody_record'::text, '0855_the_gate_arches_confirm_each_car_in_and_out_and_each_visit_leaves_a_custody_record.sql'::text),
    ('20261204050253'::text, '0856_a_visit_still_open_has_no_verdict_and_a_car_on_site_before_the_run_still_leaves_a_custody_record'::text, '0856_a_visit_still_open_has_no_verdict_and_a_car_on_site_before_the_run_still_leaves_a_custody_record.sql'::text),
    ('20261204050950'::text, '0857_the_gate_arch_reads_a_cars_soil_where_the_engine_does_from_the_runs_wear_ledger'::text, '0857_the_gate_arch_reads_a_cars_soil_where_the_engine_does_from_the_runs_wear_ledger.sql'::text),
    ('20261204063930'::text, '0858_an_arrival_arch_reading_adds_the_needs_it_finds_to_the_cars_visit'::text, '0858_an_arrival_arch_reading_adds_the_needs_it_finds_to_the_cars_visit.sql'::text),
    ('20261204074309'::text, '0859_a_stuck_hall_door_blocks_its_post_and_never_ends_a_charge'::text, '0859_a_stuck_hall_door_blocks_its_post_and_never_ends_a_charge.sql'::text),
    ('20261204080828'::text, '0860_a_car_in_a_stuck_hall_door_post_cannot_be_moved'::text, '0860_a_car_in_a_stuck_hall_door_post_cannot_be_moved.sql'::text),
    ('20261204082718'::text, '0861_a_car_is_not_driven_into_a_post_whose_hall_door_is_stuck'::text, '0861_a_car_is_not_driven_into_a_post_whose_hall_door_is_stuck.sql'::text),
    ('20261204221916'::text, '0862_otto_q_reads_the_wheel_walls_stock_before_it_seats_a_tire_replacement'::text, '0862_otto_q_reads_the_wheel_walls_stock_before_it_seats_a_tire_replacement.sql'::text),
    ('20261204222700'::text, '0863_a_bay_held_ahead_for_a_tire_replacement_is_the_bay_whose_wall_holds_the_set'::text, '0863_a_bay_held_ahead_for_a_tire_replacement_is_the_bay_whose_wall_holds_the_set.sql'::text),
    ('20261205014648'::text, '0864_the_twin_snapshot_carries_each_wheel_walls_sets_and_the_cell_each_stands_in'::text, '0864_the_twin_snapshot_carries_each_wheel_walls_sets_and_the_cell_each_stands_in.sql'::text),
    ('20261206165143'::text, '0865_a_free_service_bay_no_waiting_wheel_set_needs_is_offered_first'::text, '0865_a_free_service_bay_no_waiting_wheel_set_needs_is_offered_first.sql'::text),
    ('20261206051547'::text, '0866_no_car_leaves_with_work_the_needs_card_found_and_the_work_goes_onto_its_visit'::text, '0866_no_car_leaves_with_work_the_needs_card_found_and_the_work_goes_onto_its_visit.sql'::text),
    ('20261206054033'::text, '0867_one_cabin_one_worker_the_arm_runs_one_program_and_no_technician_works_beside_it'::text, '0867_one_cabin_one_worker_the_arm_runs_one_program_and_no_technician_works_beside_it.sql'::text),
    ('20261206060109'::text, '0868_work_under_way_takes_the_place_of_the_new_visits_own_atom_and_the_car_stays_on_its_post'::text, '0868_work_under_way_takes_the_place_of_the_new_visits_own_atom_and_the_car_stays_on_its_post.sql'::text),
    ('20261206172304'::text, '0869_a_car_leaves_only_when_every_need_it_has_is_met_and_a_newer_software_version_is_a_need'::text, '0869_a_car_leaves_only_when_every_need_it_has_is_met_and_a_newer_software_version_is_a_need.sql'::text),
    ('20261206191317'::text, '0870_a_technician_renews_worn_brakes_on_a_maintenance_visit_with_the_tire_robot_parked'::text, '0870_a_technician_renews_worn_brakes_on_a_maintenance_visit_with_the_tire_robot_parked.sql'::text),
    ('20270102053552'::text, '0871_a_wait_for_a_charger_is_timed_from_the_gate_and_not_from_the_call_home'::text, '0871_a_wait_for_a_charger_is_timed_from_the_gate_and_not_from_the_call_home.sql'::text),
    ('20270102053611'::text, '0872_a_car_with_an_open_fault_does_not_work_and_does_not_leave_with_it'::text, '0872_a_car_with_an_open_fault_does_not_work_and_does_not_leave_with_it.sql'::text),
    ('20270102053631'::text, '0873_a_car_that_had_a_collision_comes_home_and_is_repaired_before_it_works_again'::text, '0873_a_car_that_had_a_collision_comes_home_and_is_repaired_before_it_works_again.sql'::text),
    ('20270102053645'::text, '0874_a_scheduled_wash_waits_for_the_next_visit'::text, '0874_a_scheduled_wash_waits_for_the_next_visit.sql'::text),
    ('20270102053657'::text, '0875_a_mess_the_cabin_camera_sees_calls_the_car_home'::text, '0875_a_mess_the_cabin_camera_sees_calls_the_car_home.sql'::text),
    ('20270102053709'::text, '0876_no_random_mark_puts_a_car_first_or_last_in_a_line'::text, '0876_no_random_mark_puts_a_car_first_or_last_in_a_line.sql'::text),
    ('20270102053722'::text, '0877_a_car_driving_home_is_not_counted_as_out_with_riders'::text, '0877_a_car_driving_home_is_not_counted_as_out_with_riders.sql'::text),
    ('20270102053738'::text, '0878_a_car_stays_in_a_service_bay_as_long_as_its_work_takes'::text, '0878_a_car_stays_in_a_service_bay_as_long_as_its_work_takes.sql'::text),
    ('20270102053754'::text, '0879_a_riders_report_on_a_parked_car_asks_for_work_of_its_own'::text, '0879_a_riders_report_on_a_parked_car_asks_for_work_of_its_own.sql'::text),
    ('20270102053803'::text, '0880_a_sensor_clean_the_arch_measured_needs_no_second_look'::text, '0880_a_sensor_clean_the_arch_measured_needs_no_second_look.sql'::text),
    ('20270102053816'::text, '0881_a_parking_stall_held_for_a_car_that_is_elsewhere_is_given_back'::text, '0881_a_parking_stall_held_for_a_car_that_is_elsewhere_is_given_back.sql'::text),
    ('20270102053828'::text, '0882_one_lost_message_does_not_call_a_car_home'::text, '0882_one_lost_message_does_not_call_a_car_home.sql'::text),
    ('20270102053846'::text, '0883_the_yard_never_holds_more_cars_than_it_has_places'::text, '0883_the_yard_never_holds_more_cars_than_it_has_places.sql'::text),
    ('20270102053905'::text, '0884_sensors_are_cleaned_on_every_visit_while_the_car_charges'::text, '0884_sensors_are_cleaned_on_every_visit_while_the_car_charges.sql'::text),
    ('20270102053917'::text, '0885_a_car_whose_sensors_are_due_is_called_in_that_tick'::text, '0885_a_car_whose_sensors_are_due_is_called_in_that_tick.sql'::text),
    ('20270102055247'::text, '0886_a_car_comes_home_by_appointment'::text, '0886_a_car_comes_home_by_appointment.sql'::text),
    ('20270102055304'::text, '0887_a_wash_goes_by_the_cars_own_clock_on_a_visit_it_makes_anyway'::text, '0887_a_wash_goes_by_the_cars_own_clock_on_a_visit_it_makes_anyway.sql'::text),
    ('20270102055316'::text, '0888_a_calibration_is_not_added_by_a_draw'::text, '0888_a_calibration_is_not_added_by_a_draw.sql'::text),
    ('20270102055329'::text, '0889_upkeep_goes_into_an_empty_service_bay_when_no_car_would_wait_for_it'::text, '0889_upkeep_goes_into_an_empty_service_bay_when_no_car_would_wait_for_it.sql'::text),
    ('20270102055343'::text, '0890_a_wash_does_not_wait_for_the_technicians_signature'::text, '0890_a_wash_does_not_wait_for_the_technicians_signature.sql'::text),
    ('20270102055354'::text, '0891_a_car_that_needs_a_service_bay_takes_an_empty_one_before_its_charge'::text, '0891_a_car_that_needs_a_service_bay_takes_an_empty_one_before_its_charge.sql'::text),
    ('20270102055416'::text, '0892_the_service_step_looks_at_every_waiting_car'::text, '0892_the_service_step_looks_at_every_waiting_car.sql'::text),
    ('20270102055432'::text, '0893_the_wheel_racks_hold_the_wheels_of_the_cars_that_are_here'::text, '0893_the_wheel_racks_hold_the_wheels_of_the_cars_that_are_here.sql'::text),
    ('20270102055445'::text, '0894_the_charge_line_is_first_come_first_served'::text, '0894_the_charge_line_is_first_come_first_served.sql'::text),
    ('20270102055500'::text, '0895_a_car_with_a_battery_or_power_fault_is_repaired_before_it_charges'::text, '0895_a_car_with_a_battery_or_power_fault_is_repaired_before_it_charges.sql'::text),
    ('20270102055521'::text, '0896_the_rule_that_no_car_goes_out_with_an_open_fault_stands_in_the_register'::text, '0896_the_rule_that_no_car_goes_out_with_an_open_fault_stands_in_the_register.sql'::text),
    ('20270102055533'::text, '0897_a_car_comes_home_to_charge_between_15_and_20_percent'::text, '0897_a_car_comes_home_to_charge_between_15_and_20_percent.sql'::text),
    ('20270102055550'::text, '0898_a_run_opens_on_a_fleet_that_has_been_at_work'::text, '0898_a_run_opens_on_a_fleet_that_has_been_at_work.sql'::text),
    ('PENDING'::text, '0899_riders_ask_by_the_hour_and_the_day_of_the_week'::text, '0899_riders_ask_by_the_hour_and_the_day_of_the_week.sql'::text),
    ('PENDING'::text, '0900_a_car_on_the_road_drives_when_a_rider_asks'::text, '0900_a_car_on_the_road_drives_when_a_rider_asks.sql'::text),
    ('PENDING'::text, '0901_a_battery_is_cooled_while_it_fast_charges'::text, '0901_a_battery_is_cooled_while_it_fast_charges.sql'::text),
    ('PENDING'::text, '0902_power_flows_when_the_car_is_connected'::text, '0902_power_flows_when_the_car_is_connected.sql'::text),
    ('PENDING'::text, '0903_a_car_can_be_late_on_its_way_home'::text, '0903_a_car_can_be_late_on_its_way_home.sql'::text),
    ('PENDING'::text, '0904_a_start_with_many_cars_gets_the_time_it_needs'::text, '0904_a_start_with_many_cars_gets_the_time_it_needs.sql'::text),
    ('PENDING'::text, '0905_simulated_cars_for_a_bigger_demo_are_added_and_put_away_by_one_call'::text, '0905_simulated_cars_for_a_bigger_demo_are_added_and_put_away_by_one_call.sql'::text),
    ('PENDING'::text, '0906_every_repair_gets_its_own_signature'::text, '0906_every_repair_gets_its_own_signature.sql'::text),
    ('PENDING'::text, '0907_a_run_opens_on_a_depot_that_has_been_at_work'::text, '0907_a_run_opens_on_a_depot_that_has_been_at_work.sql'::text)
-- <<< END GENERATED MANIFEST
),

-- Three header values mean "there is no ledger version to compare against",
-- and each means something different. Keeping them apart is the whole point:
-- calling an applied migration PENDING would have been a comfortable lie.
--
--   PENDING                   written, deliberately not yet applied
--   APPLIED-NO-LEDGER-ROW     applied through execute_sql or the dashboard SQL
--                             editor, neither of which writes a
--                             supabase_migrations row. The file's own APPLIED
--                             footer is the only record that it is live.
--   UNVERIFIED-NO-LEDGER-ROW  no ledger row AND nothing in the file saying it
--                             was applied. Live-or-not is genuinely unknown.
--
-- Only real timestamps can join the ledger, so mf excludes all three. Sections
-- A/B/C therefore say nothing about them — Section E does, out loud, so they
-- cannot quietly become permanent.
no_version AS (
  SELECT version, name, file FROM repo_manifest
   WHERE version IN ('PENDING','APPLIED-NO-LEDGER-ROW','UNVERIFIED-NO-LEDGER-ROW')
),
mf AS (
  SELECT version, name, file FROM repo_manifest
   WHERE version IS NOT NULL
     AND version NOT IN ('PENDING','APPLIED-NO-LEDGER-ROW','UNVERIFIED-NO-LEDGER-ROW')
),
led AS (
  SELECT version, name FROM supabase_migrations.schema_migrations
),

-- A. Applied to the database, no file in this repo.  ← THIS IS THE ALARM
drift AS (
  SELECT d.version, d.name
  FROM led d CROSS JOIN cut c
  WHERE d.version > c.baseline_through
    AND NOT EXISTS (SELECT 1 FROM mf m WHERE m.version = d.version)
),

-- B. File in this repo, never applied to the database.
pending AS (
  SELECT m.version, m.name, m.file
  FROM mf m
  WHERE NOT EXISTS (SELECT 1 FROM led d WHERE d.version = m.version)
),

-- B2. Files still marked PENDING (written but not yet applied). Informational.
unapplied AS (
  SELECT m.name, m.file FROM no_version m WHERE m.version = 'PENDING'
),

-- E. Applied, or possibly applied, with no ledger row to prove it either way.
--    Not drift and not pending — a third state the ledger simply cannot see.
unledgered AS (
  SELECT m.version, m.name, m.file FROM no_version m WHERE m.version <> 'PENDING'
),

-- C. Same version, different name — the file and the ledger disagree.
mismatch AS (
  SELECT m.version, m.name AS file_says, d.name AS db_says, m.file
  FROM mf m JOIN led d ON d.version = m.version
  WHERE d.name IS DISTINCT FROM m.name
),

-- D. Backstop: live routine counts vs the counts db/baseline/ recorded.
--
-- These are EXPECTED counts, not frozen ones. A migration that legitimately adds
-- or removes a routine must move the number here in the same commit, or the smoke
-- alarm cries wolf forever and people learn to ignore it.
--
-- Change log for this line — every edit needs a reason and a committed file:
--   2026-08-04  public 336 -> 337.  db/migrations/0002_approval_gate_decider.sql
--               (ledger version 20260804140958) added exactly one routine,
--               public.ottoq_decide_indepot_approvals. VERIFIED by diffing the live
--               public routine list against db/baseline/functions_public.sql: one
--               name added, zero names removed. The other five functions that
--               migration replaced were CREATE OR REPLACE, so they do not move a count.
--   2026-08-05  public 337 -> 339.  db/migrations/0006_slim_writes_and_arm_retention.sql
--               (ledger version 20260805142711) added exactly two routines:
--                 public.ottoq_events_slim_new_state  -- the BEFORE INSERT trigger fn
--                                                        that stops re-writing new_state
--                 public.ottoq_event_new_state(uuid)  -- the rebuild-on-read reader
--               VERIFIED BY NAME, not by arithmetic. The live public routine list was
--               diffed against db/baseline/functions_public.sql (332 distinct names):
--               live 335, ADDED = {ottoq_decide_indepot_approvals (0002),
--               ottoq_event_new_state, ottoq_events_slim_new_state}, REMOVED = {} .
--               Zero names removed is the load-bearing half of that check -- 0006
--               drops nothing, and this proves it rather than asserting it.
--               The three routines 0006 REPLACED (ottoq_purge_prior_runs,
--               ottoq_retention_purge_worker 4-arg, ottoq_events_block_mutation) were
--               CREATE OR REPLACE and do not move a count. The 3-arg overload of
--               ottoq_retention_purge_worker was deliberately left in place (never
--               drop), so the procedure count is unchanged at 2 overloads.
--   2026-08-07  ottoq 48 -> 51.  db/migrations/0011_forward_bay_reservation_at_return_signal.sql
--               (ledger version 20260806231121) added exactly three routines, all in the
--               ottoq schema:
--                 ottoq.ottoq_book_workflow_legs(uuid,uuid,uuid,timestamptz,int,int,text[],timestamptz,text)
--                 ottoq.ottoq_reserve_inbound_bays(uuid,uuid,uuid,timestamptz,timestamptz)
--                 ottoq.ottoq_svc_to_stall_type(text,uuid)
--               VERIFIED BY NAME. The 6-arg ottoq_book_workflow was NOT dropped — 0011
--               turned it into a thin delegate via CREATE OR REPLACE, so it does not move
--               a count. Everything else 0011 touched was CREATE OR REPLACE.
--   2026-08-07  no count change.  db/migrations/0012_tick_cost_and_metronome_ceiling.sql
--               (20260807001645) adds one INDEX and CREATE OR REPLACEs one procedure, and
--               db/migrations/0013_metronome_guard_reads_the_real_timeout.sql
--               (20260807002716) CREATE OR REPLACEs that same procedure again. Neither
--               adds or removes a routine, so public stays 339 and twin stays 71.
--   2026-08-07  ottoq 51 -> 52.  db/migrations/0014_bay_binding_witness.sql
--               (20260807005437) adds exactly ONE routine to the ottoq schema:
--                 ottoq.ottoq_witness_booking_transition()   -- AFTER UPDATE trigger fn
--               VERIFIED BY NAME against the live catalogue, not inferred from a count.
--               0014 is purely additive: it also creates one table
--               (public.ottoq_bay_binding_witness), two indexes on it, and one trigger
--               (ottoq_witness_booking_transition_trg on public.ottoq_stall_bookings).
--               Tables, indexes and triggers are not routines, so ONLY the ottoq count
--               moves. Nothing was dropped or replaced, so public stays 339 and twin
--               stays 71.
--   2026-08-07  ottoq 52 -> 54.  db/migrations/0015_early_activation_and_untagged_event_flood.sql
--               (20260807013120) adds exactly TWO routines, both in the ottoq schema:
--                 ottoq.ottoq_vehicle_bay_ready(uuid,uuid,timestamptz)  -- is the car
--                       physically free to be seated in a bay right now (no unfinished
--                       charge leg). This is what narrows the activation window gate.
--                 ottoq.ottoq_active_sim_run_id()                       -- the live run,
--                       memoised transaction-locally, so the row triggers can tag their
--                       events with the run instead of writing them as production.
--               VERIFIED BY NAME against the live catalogue, not inferred from a count:
--               the live ottoq name list is 54 long, ADDED = {ottoq_active_sim_run_id,
--               ottoq_vehicle_bay_ready}, REMOVED = {} — all 52 prior names are still
--               present, including ottoq_svc_to_stall_type. The five functions 0015
--               replaced (ottoq_activate_due_bay_reservations,
--               ottoq_reconcile_bay_reservations, public.ottoq_vehicles_state_change,
--               public.ottoq_stalls_state_change, public.ottoq_evaluate_rule_core) were
--               CREATE OR REPLACE and do not move a count, so public stays 339 and twin
--               stays 71. Nothing was dropped.
--   2026-08-08  ottoq 54 -> 55, public 339 -> 340.
--               db/migrations/0019_rider_flag_holds_the_vehicle.sql (20260808153457)
--               adds exactly TWO routines, one in each schema:
--                 public.ottoq_rider_flag_due(uuid,uuid,timestamptz)  -- the shared,
--                       TOTAL predicate both dispatch gates consult: is this vehicle
--                       carrying a rider cleaning flag that is pending AND due?
--                 ottoq.ottoq_rider_flag_indepot_sweep(uuid,uuid,timestamptz) -- gives a
--                       flag maturing on a PARKED car a path, by appending the cleaning
--                       atom to the visit it is already having.
--               VERIFIED BY NAME against the live catalogue, not inferred from a count.
--               The four functions 0019 replaced (ottoq.ottoq_plan_dispatch_tick,
--               twin.ottoq_sim_dispatch_vehicle, twin.ottoq_sim_auto_dispatch_tick,
--               public.ottoq_evaluate_return_need) were CREATE OR REPLACE and do not move
--               a count, so twin stays 71. Nothing was dropped.
--               Until this bump, Section D read INVESTIGATE at +1/+1 on every run.
--
--               0020 and 0021 then move `public` again -- see below.
--
--               db/migrations/0020_rider_flag_consume_and_place_is_atomic.sql
--               (20260808165323) adds exactly THREE routines, all trigger functions
--               in public (public 340 -> 343):
--                 public.ottoq_rider_flag_placement_guard
--                 public.ottoq_rider_flag_mark_served
--                 public.ottoq_reanchor_rider_flags_on_clock_rebase
--
--               0020 also REPLACES twin.ottoq_sim_generate_service_manifest and
--               ottoq.ottoq_rider_flag_indepot_sweep by CREATE OR REPLACE, which does
--               not move a count, so twin stays 71.  Nothing was dropped.  The one
--               object 0020 removes is a CONSTRAINT
--               (ottoq_visit_needs_vehicle_id_visit_key_key, replaced by the
--               run-scoped unique index ottoq_visit_needs_vehicle_visit_run_uk);
--               constraints are not routines, so no count moves for it, and its exact
--               definition is preserved in public.mig0020_prestate.
--   2026-08-08  public 343 -> 344.  db/migrations/0021_one_vehicle_one_stall.sql
--               (20260808170813) adds exactly ONE routine, a trigger function in
--               public: public.ottoq_stall_seat_is_exclusive. VERIFIED BY NAME.
--               It replaces nothing and drops nothing, so ottoq stays 55 and twin
--               stays 71. The trigger it installs is not a routine.
--   2026-08-08  public 344 -> 346.  db/migrations/0022_a_run_owns_its_rows.sql
--               (20260808182226) adds exactly TWO routines, both in public:
--                 public.ottoq_check_run_scope_registry()  -- the run-scope drift guard:
--                       one row per defect (unclassified run-scoped column, engine/stamp
--                       table missing its FK, or an FK that has become ON DELETE CASCADE),
--                       graded 'block' vs 'warn'.
--                 public.ottoq_current_sim_run_id()        -- the run a run-blind reader
--                       must scope to: the running run, else the most recently started.
--               VERIFIED BY NAME against the live catalogue, not inferred from a count:
--               live public is 346, ADDED = {ottoq_check_run_scope_registry,
--               ottoq_current_sim_run_id}, REMOVED = {}.
--               The three routines 0022 REPLACED (public.ottoq_purge_prior_runs,
--               public.ottoq_build_decision_frame, public.ottoq_twin_snapshot) were all
--               CREATE OR REPLACE and do not move a count — all three are still present.
--               Their pre-images are in ottoq_schema_snapshots under label '0022_pre'.
--               So ottoq stays 55 and twin stays 71. Nothing was dropped.
--               0022 also adds 45 FOREIGN KEY constraints, 2 tables
--               (ottoq_run_scope_registry, p0022_orphan_quarantine) and 2 indexes;
--               none of those are routines, so they move no count.
--   2026-08-08  public 346 -> 349.  db/migrations/0023_a_finished_run_is_read_only.sql
--               (20260808193142) adds exactly THREE routines, all in public:
--                 public.ottoq_close_run_needs(uuid, text)  -- closes ONE run's own
--                       still-open visit needs, scoped to the run named. This is the
--                       write that replaces the old depot-wide cross-run supersede.
--                 public.ottoq_tg_close_run_needs_on_terminal()  -- the trigger function
--                       behind trigger ottoq_sim_runs_close_needs: a run's needs close
--                       when the RUN ends, on every path out of a live status.
--                 public.ottoq_build_decision_frame(uuid, uuid)  -- an OVERLOAD, not a
--                       replacement. The 1-arg form is kept and now delegates to it with
--                       ottoq_current_sim_run_id(), so run-blind callers are unchanged.
--               VERIFIED BY NAME against the live catalogue, not inferred from a count:
--               live public is 349, ADDED = {ottoq_close_run_needs,
--               ottoq_tg_close_run_needs_on_terminal,
--               ottoq_build_decision_frame(uuid,uuid)}, REMOVED = {}.
--               The five routines 0023 REPLACED in place (ottoq_sim_run_scenario,
--               ottoq_build_decision_frame(uuid), ottoq_capture_decision_snapshot,
--               ottoq_api_twin_get_state, ottoq_score_run, ottoq_energy_cost_for_run)
--               were all CREATE OR REPLACE under an md5 guard and move no count; their
--               pre-images are in ottoq_schema_snapshots under label '0023_pre'.
--               So ottoq stays 55 and twin stays 71. NOTHING WAS DROPPED.
--               0023 also adds 1 trigger (ottoq_sim_runs_close_needs on
--               public.ottoq_sim_runs); a trigger is not a routine and moves no count.
baseline_counts(sch, n) AS (
  VALUES ('public', 349), ('ottoq', 55), ('twin', 71)
),
live_counts AS (
  SELECT n.nspname::text AS sch, count(*)::int AS n
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname IN ('public', 'ottoq', 'twin')
    AND NOT EXISTS (
      SELECT 1 FROM pg_depend dd
      WHERE dd.objid = p.oid AND dd.deptype = 'e'   -- exclude extension-owned (PostGIS etc.)
    )
  GROUP BY 1
),
counts AS (
  SELECT b.sch, b.n AS baseline_n, COALESCE(l.n, 0) AS live_n
  FROM baseline_counts b LEFT JOIN live_counts l ON l.sch = b.sch
),

-- Totals used by the verdict line.
tally AS (
  SELECT
    (SELECT count(*) FROM drift)     AS n_drift,
    (SELECT count(*) FROM pending)   AS n_pending,
    (SELECT count(*) FROM mismatch)  AS n_mismatch,
    (SELECT count(*) FROM unapplied) AS n_unapplied,
    (SELECT count(*) FROM unledgered WHERE version = 'APPLIED-NO-LEDGER-ROW')    AS n_unledgered_applied,
    (SELECT count(*) FROM unledgered WHERE version = 'UNVERIFIED-NO-LEDGER-ROW') AS n_unledgered_unknown,
    (SELECT count(*) FROM counts WHERE live_n <> baseline_n) AS n_countdiff,
    (SELECT count(*) FROM led)       AS n_ledger,
    (SELECT count(*) FROM mf)        AS n_files
)

-- ===========================================================================
-- OUTPUT
-- ===========================================================================
SELECT ord, severity, check_name, detail FROM (

  -- ---- verdict -------------------------------------------------------------
  SELECT 0 AS ord,
         CASE WHEN t.n_drift > 0 OR t.n_mismatch > 0 THEN 'DRIFT'
              WHEN t.n_countdiff > 0
                OR t.n_unledgered_unknown > 0        THEN 'INVESTIGATE'
              ELSE 'CLEAN' END AS severity,
         'VERDICT' AS check_name,
         CASE WHEN t.n_drift > 0 OR t.n_mismatch > 0
              THEN t.n_drift || ' migration(s) applied with no file in this repo, '
                   || t.n_mismatch || ' name mismatch(es). The repo is NOT the source of truth right now.'
              WHEN t.n_countdiff > 0 OR t.n_unledgered_unknown > 0
              THEN 'Ledger and repo agree on everything the ledger can see. '
                   || t.n_unledgered_unknown || ' file(s) have no ledger row and no APPLIED note (Section E2); '
                   || t.n_countdiff || ' schema(s) differ from the baseline routine count (Section D).'
              ELSE 'Every applied migration is accounted for. Repo is the source of truth.'
         END AS detail
  FROM tally t

  UNION ALL
  SELECT 1, 'INFO', 'SCOPE',
         'Ledger rows: ' || t.n_ledger || '. Baseline covers everything up to version '
         || (SELECT baseline_through FROM cut) || ' (' || (SELECT baseline_rows FROM cut)
         || ' rows). Migration files in repo: ' || t.n_files
         || '. Files written but not yet applied: ' || t.n_unapplied
         || '. Files with no ledger row at all: ' || t.n_unledgered_applied || ' applied, '
         || t.n_unledgered_unknown || ' unverified (Section E).'
  FROM tally t

  -- ---- A. drift ------------------------------------------------------------
  UNION ALL
  SELECT 10, 'CRITICAL', 'A. IN DATABASE, NOT IN REPO',
         d.version || '  ' || COALESCE(d.name, '(unnamed)')
         || '   -> write db/migrations/NNNN_' || COALESCE(d.name, 'unnamed') || '.sql TODAY'
  FROM drift d

  UNION ALL
  SELECT 11, 'OK', 'A. IN DATABASE, NOT IN REPO',
         'none — nothing has been applied past the baseline without a file'
  FROM tally t WHERE t.n_drift = 0

  -- ---- B. pending ----------------------------------------------------------
  UNION ALL
  SELECT 20, 'WARN', 'B. IN REPO, NOT IN DATABASE',
         p.file || '  (claims version ' || p.version || ', name ' || COALESCE(p.name, '?') || ')'
         || '   -> either apply it, or fix its header if it was never applied'
  FROM pending p

  UNION ALL
  SELECT 21, 'OK', 'B. IN REPO, NOT IN DATABASE',
         'none — every committed migration file is applied'
  FROM tally t WHERE t.n_pending = 0

  UNION ALL
  SELECT 25, 'INFO', 'B2. WRITTEN, NOT YET APPLIED',
         u.file || '  (header says PENDING — expected while the change is in flight)'
  FROM unapplied u

  -- ---- C. mismatch ---------------------------------------------------------
  UNION ALL
  SELECT 30, 'CRITICAL', 'C. NAME MISMATCH',
         m.version || '  file says "' || COALESCE(m.file_says, '?')
         || '", database says "' || COALESCE(m.db_says, '?') || '"  (' || m.file || ')'
  FROM mismatch m

  UNION ALL
  SELECT 31, 'OK', 'C. NAME MISMATCH',
         'none — file names and ledger names agree'
  FROM tally t WHERE t.n_mismatch = 0

  -- ---- E. no ledger row at all ---------------------------------------------
  -- These cannot appear in A, B or C: there is no version to join on. They are
  -- reported so the gap stays visible instead of becoming the normal state.
  UNION ALL
  SELECT 34, 'WARN', 'E. APPLIED WITH NO LEDGER ROW',
         e.file || '  (its own APPLIED footer is the only record — applied through a path '
         || 'that writes no supabase_migrations row)'
  FROM unledgered e WHERE e.version = 'APPLIED-NO-LEDGER-ROW'

  UNION ALL
  SELECT 35, 'CRITICAL', 'E2. LIVE STATE UNKNOWN',
         e.file || '  (no ledger row AND no APPLIED note in the file — nothing anywhere '
         || 'records whether this is in the database)'
  FROM unledgered e WHERE e.version = 'UNVERIFIED-NO-LEDGER-ROW'

  UNION ALL
  SELECT 36, 'OK', 'E. APPLIED WITH NO LEDGER ROW',
         'none — every file either carries a real ledger version or is honestly PENDING'
  FROM tally t WHERE t.n_unledgered_applied = 0 AND t.n_unledgered_unknown = 0

  -- ---- D. counts backstop --------------------------------------------------
  UNION ALL
  SELECT 40,
         CASE WHEN c.live_n = c.baseline_n THEN 'OK' ELSE 'INVESTIGATE' END,
         'D. ROUTINE COUNT vs BASELINE',
         'schema ' || rpad(c.sch, 7) || ' baseline ' || c.baseline_n
         || ', live ' || c.live_n
         || CASE WHEN c.live_n = c.baseline_n THEN '  (match)'
                 ELSE '  (differs by ' || (c.live_n - c.baseline_n)
                      || ' — expected if a migration added/removed routines; '
                      || 'if Sections A and B are clean, this means the brain was '
                      || 'edited OUTSIDE the migration path)' END
  FROM counts c

) AS report
ORDER BY ord, detail;

#!/bin/bash
# One P4 lab day in the real engine: a fleet that has already settled into its cycle, 12 hours to find its feet, then the 24 hours
# that count (6 AM to 6 AM Central). Leaves the replica ottoq_cap_normal_day_<fleet>_<seed>_<tag> for score_day.py.
#   run_p4.sh <fleet> <seed> <tag> [--day mild|january|july|saturday] [--target 100|90|80] [--rule ahead|checkin|strict]
#             [--heat cooled|engine] [--checkin HOURS] [--step MINUTES] [--ticks N] [--lab key=value ...] [-- harness args]
#     --day     mild: a 20 C weekday. january, july: a weekday at that month's average air. saturday: 20 C, a Saturday's riders
#     --rule    strict: a car comes home for its battery only, near 10%. checkin: also once every 24 hours for its clean and
#               check, and at night when no rider needs it. ahead: also early when the posts will be full later
#     --heat    cooled: a car cools its battery while it fast-charges, so warm air does not slow the charge (p4_cooled_pack.sql has the
#               measurements). engine: the twin's present rule, 2% slower for each degree of battery above 35 (open finding G186)
#     --step    minutes a tick, 5 by default. At 1 the robots keep the depot's own times (a 6.5 minute wash, the arm's real
#               release, the cabin clean's own lead); at 5 those are cut so that each still fits the ticks it needs. A post takes
#               about 5 minutes to change over at 1 and up to 10 at 5, so near the limit a 5-minute day waits longer than it should:
#               the figures that count come from 1
#     --lab     a dial of the lab files (lab_checkin_h=12 ...); the engine's own dials go after -- as --dial key=value
#   OUT: the results file (results.jsonl here)
set -eu
cd "$(dirname "$0")/../../.."; D=lab/research/p4_max_throughput
F=$1; S=$2; T=$3; shift 3; DAY=mild; TARGET=100; RULE=ahead; HEAT=cooled; STEP=5; TICKS=; MORE=(); CHECKIN=
while [ $# -gt 0 ]; do case $1 in
  --day) DAY=$2; shift 2;; --target) TARGET=$2; shift 2;; --rule) RULE=$2; shift 2;; --heat) HEAT=$2; shift 2;; --step) STEP=$2; shift 2;; --ticks) TICKS=$2; shift 2;; --lab) MORE+=("$2"); shift 2;; --checkin) CHECKIN=$2; shift 2;; --) shift; break;; *) echo "unknown: $1" >&2; exit 2;; esac; done
SET=(target=$TARGET); DIAL=(); LAB=(); SQL=()
[ -n "$TICKS" ] || TICKS=$((36 * 60 / STEP))
if [ "$STEP" -ge 5 ]; then DIAL+=(--dial robotic_demate_seconds=0 --dial cabin_robot_after_charge_lead_min=10 --dial robotic_wash_min=4.74)
else DIAL+=(--dial comms_stale_ticks=$((15 / STEP)) --dial deploy_release_per_tick_cap=$((4 * STEP))); fi   # these two count ticks: 15 minutes without a message, 4 cars a minute out of the gate
case $DAY in
  mild)     AT='2026-09-01 23:00:00+00'; AIR=19.8;;
  january)  AT='2027-01-13 00:00:00+00'; AIR=4.2; SET+=(plan_burn_kw=9); LAB+=(lab_plan_burn_kw=9);;
  july)     AT='2027-07-13 23:00:00+00'; AIR=27.1;;
  saturday) AT='2026-09-04 23:00:00+00'; AIR=19.8; SET+=(demand=friday); SQL+=(--lab-sql $D/demand_saturday.sql);;
  *) echo "unknown day: $DAY" >&2; exit 2;; esac
SET+=(air_mean=$AIR); LAB+=(lab_air_mean_c=$AIR)
case $HEAT in cooled) SQL_HEAT=(--lab-sql $D/p4_cooled_pack.sql);; engine) SQL_HEAT=(); SET+=(cooled_pack=false);; *) echo "unknown heat rule: $HEAT" >&2; exit 2;; esac
case $RULE in
  ahead)   SET+=(look_ahead_h=24 ahead_max_battery=35); LAB+=(lab_look_ahead_h=24);;
  checkin) ;;
  strict)  SET+=(timer_h=0 night_surplus=false); LAB+=(lab_checkin_h=0 lab_night_calls=0); DIAL+=(--dial timer_backstop_min=100000);;
  *) echo "unknown rule: $RULE" >&2; exit 2;; esac
if [ -n "$CHECKIN" ]; then SET+=(timer_h=$CHECKIN); LAB+=(lab_checkin_h=$CHECKIN); fi
case $TARGET in 100) ;; 90|80) SQL+=(--lab-sql $D/whatif_charge_target_$TARGET.sql); if [ $TARGET = 80 ]; then SQL+=(--lab-sql $D/p4_floor_75.sql); fi;; *) echo "unknown target: $TARGET" >&2; exit 2;; esac
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; START=$TMP/start_$F.sql
# the lab files' dials: the harness sets its own before those files have said what they are, so these follow them
{ echo "INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)"
  echo "SELECT 'run', r.sim_run_id, q.k, q.v, 'run_p4.sh' FROM public.ottoq_sim_runs r, (VALUES"
  printf "%s\n" "${LAB[@]}" ${MORE[@]+"${MORE[@]}"} | awk -F= '{v[$1] = $2} END {for (k in v) {printf "%s  (\x27%s\x27, %s)", (n++ ? ",\n" : ""), k, v[k]}; print ""}'
  echo ") q(k, v) WHERE r.run_by = 'ab_harness' AND r.status = 'running'"
  echo "ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value, updated_by = EXCLUDED.updated_by;"; } > "$TMP/lab_dials.sql"
python3 $D/settle.py $F $S "${SET[@]}" > "$START"
/var/tmp/ottoq_lab_venv/bin/python -I lab/research/p2_capacity/capacity_day.py --scenario normal_day --fleet $F --seed $S --tag $T --step $STEP --ticks $TICKS --run-hours 36 \
  --sim-start "$AT" --keep --out "${OUT:-$D/results.jsonl}" \
  --dial deploy_release_per_tick_cap=20 --dial reserve_margin_pct=5 --dial twin_charger_fault_regime=1 --dial overnight_recall_enabled=0 \
  --dial p99_burn_pct_per_min=0.11 --dial timer_backstop_min=1800 \
  --dial soil_decay_per_tick=0.005 --dial decide_seat_batch=1000 ${DIAL[@]+"${DIAL[@]}"} \
  --lab-sql $D/p4_traps.sql --lab-sql $D/p4_fair.sql --lab-sql $D/p4_upkeep.sql --lab-sql $D/p4_plug_in.sql --lab-sql $D/ridehail_v1.sql ${SQL[@]+"${SQL[@]}"} --lab-sql $D/p4_road.sql --lab-sql $D/p4_washes.sql --lab-sql $D/p4_appointments.sql ${SQL_HEAT[@]+"${SQL_HEAT[@]}"} \
  --lab-sql $D/p4_yard.sql --lab-sql $D/p4_speed.sql --lab-sql $D/p4_flags.sql --lab-sql $D/p4_asked.sql --lab-sql "$TMP/lab_dials.sql" --lab-sql $D/p4_air.sql --lab-sql "$START" "$@"

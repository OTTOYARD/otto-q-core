#!/bin/bash
# One P4 lab day in the real engine: a fleet that has already settled into its cycle, 12 hours to find its feet, then the 24 hours
# that count (6 AM to 6 AM Central). Leaves the replica ottoq_cap_normal_day_<fleet>_<seed>_<tag> for score_day.py.
#   run_p4.sh <fleet> <seed> <tag> [--day mild|january|july|WEEKDAY|january_WEEKDAY|july_WEEKDAY|weekend] [--air C] [--target 100|90|80] [--rule ahead|hour|wide|checkin|strict]
#             [--latest PCT] [--early PCT] [--heat cooled|engine] [--checkin HOURS] [--miles N] [--what-if NAME ...] [--step MINUTES] [--ticks N]
#             [--lab key=value ...] [-- harness args]
#     --day     monday ... sunday: that day's riders and the ones around it (p4_week.sql), at 20 C; january_saturday, july_friday and so on: the same at that
#               month's AVERAGE air (4.2 and 27.1 C; one January day in six is 6 C colder or worse and holds far fewer cars). weekend: Friday 6 AM to Monday
#               6 AM without a break, 84 hours with the evening before. mild, january, july: the average of a Tuesday, a Wednesday and a Thursday, every day alike
#     --air     another average air for that day
#     --rule    ahead: a car comes home to charge between 20 and 15% of battery (Chase, 2026-12-31). From 20% down OTTO-Q picks the minute, when the day's plan
#               moved its charge forward; at 15% the car is called at once, whatever the chargers do. Any
#               other need (any open fault, a mess that a rider or a camera reports, sensors that are due) calls it at any battery; a scheduled wash waits for the next visit. Before such a rush a car
#               whose sensors will be due before its battery may come a little early for that clean (from 0.25 of dirt; due at 0.35). strict: at
#               15% only, and nothing early.
#               hour, wide and checkin call a car near 10%, as until rules 11. hour: rules 8's rule: also up to an hour early when a post is open, at 25% at most. wide: hour, but early at 35% at most, once every 24
#               hours for its clean and check, and at night when no rider needs it. checkin: wide without the early calls
#     --latest  the return percentage: the battery at which a car is called home at the latest (15 for ahead and strict). 0: the rule until rules 11, near 10%
#               for the next opening, planned an hour ahead with 3 posts kept free
#     --early   the most battery a car may have when it is called early (20 for ahead, 25 for hour, 35 for wide)
#     --heat    cooled: a car cools its battery while it fast-charges, so warm air hardly slows the charge (p4_cooled_pack.sql has the
#               measurements: eight cars took 1.04 times as long at 40 C as at 23 C). engine: the twin's present rule, 2% slower for each
#               degree of battery above 35: 1.21 times as long at 23 C, 2.07 times at 40 C (open finding G186)
#     --miles   miles a car on a Tuesday to Thursday (143). Friday and Saturday have more riders and so more miles: 150 a day over the week
#     --what-if whatif_<NAME>.sql: all_waymo, ipace_slow, computer_15. The run's record names it (dial lab_whatif_<NAME>)
#               The two controls for the planner: no_planning (with --rule strict: a car comes home at 15% whatever the posts are doing) and
#               todays_calls (with --rule checkin: the engine's own calls and night wave, at a 10% line)
#     --step    minutes a tick, 5 by default. At 1 the robots keep the depot's own times (a 6.5 minute wash, the arm's real
#               release, the cabin clean's own lead); at 5 those are cut so that each still fits the ticks it needs. A post takes
#               about 5 minutes to change over at 1 and up to 10 at 5, so near the limit a 5-minute day waits longer than it should:
#               the figures that count come from 1
#     --lab     a dial of the lab files (lab_checkin_h=12 ...); the engine's own dials go after -- as --dial key=value
#   OUT: the results file (results.jsonl here)
set -eu
RULES=12  # the number of these files' rules. Raise it with every change that can change a day's figures: capacity_table.py counts only the days of the newest
cd "$(dirname "$0")/../../.."; D=lab/research/p4_max_throughput
F=$1; S=$2; T=$3; shift 3; DAY=mild; TARGET=100; RULE=ahead; HEAT=cooled; STEP=5; TICKS=; MORE=(); CHECKIN=; AIR_SET=; MILES=; EARLY=; LATEST=15; WHATIF=()
while [ $# -gt 0 ]; do case $1 in
  --day) DAY=$2; shift 2;; --air) AIR_SET=$2; shift 2;; --target) TARGET=$2; shift 2;; --rule) RULE=$2; shift 2;; --early) EARLY=$2; shift 2;; --latest) LATEST=$2; shift 2;; --heat) HEAT=$2; shift 2;;
  --miles) MILES=$2; shift 2;; --what-if) WHATIF+=("$2"); shift 2;; --step) STEP=$2; shift 2;; --ticks) TICKS=$2; shift 2;; --lab) MORE+=("$2"); shift 2;; --checkin) CHECKIN=$2; shift 2;;
  --) shift; break;; *) echo "unknown: $1" >&2; exit 2;; esac; done
SET=(target=$TARGET); DIAL=(); LAB=(); SQL=(); FIRST=(); LAST=()
BURN=6.5      # kW a car draws on its way home, at most, for the plan. January: 7.2 on average, one car in ten over 8.9; at 9 one car reached the gate empty
HOURS=36; WEEKDAY=; case $DAY in weekend) HOURS=84; WEEKDAY=friday;; january_*|july_*) WEEKDAY=${DAY#*_};; mild|january|july) ;; *) WEEKDAY=$DAY;; esac
[ -n "$TICKS" ] || TICKS=$((HOURS * 60 / STEP))
if [ "$STEP" -ge 5 ]; then DIAL+=(--dial robotic_demate_seconds=0 --dial cabin_robot_after_charge_lead_min=10 --dial robotic_wash_min=4.74)
else DIAL+=(--dial comms_stale_ticks=$((15 / STEP)) --dial deploy_release_per_tick_cap=$((4 * STEP)))         # these two count ticks: 15 minutes without a message, 4 cars a minute out of the gate (the service flow's own release door rounds up to a car a minute; it binds only before the measured day)
     LAB+=(lab_change_before_min=2 lab_change_after_min=3); fi      # the plan's change-over. The posts take 5.7 with a car at the gate (328 changes), but a plan that allows all of it calls cars too late (fast model); 7.5 is a 5-minute day's
case $DAY in
  mild)     AT='2026-09-01 23:00:00+00'; AIR=19.8;;
  january)  AT='2027-01-13 00:00:00+00'; AIR=4.2; BURN=11;;
  july)     AT='2027-07-13 23:00:00+00'; AIR=27.1;;
  january_*) AT='2027-01-10 00:00:00+00'; AIR=4.2; BURN=11;;       # Sundays; the day named begins that many days later, and the run at 6 PM the evening before
  july_*)    AT='2027-07-10 23:00:00+00'; AIR=27.1;;
  *)         AT='2026-09-12 23:00:00+00'; AIR=19.8;; esac
WEEK=()
if [ -n "$WEEKDAY" ]; then
  NAMES=(sunday monday tuesday wednesday thursday friday saturday sunday); K=
  for i in 1 2 3 4 5 6 7; do [ "${NAMES[$i]}" = "$WEEKDAY" ] && K=$i; done
  [ -n "$K" ] || { echo "unknown day: $DAY" >&2; exit 2; }
  AT=$(date -u -d "$AT $K days" '+%Y-%m-%d %H:%M:%S+00'); SET+=(demand=${NAMES[$((K - 1))]}); WEEK=(--lab-sql $D/p4_week.sql)
fi
AIR=${AIR_SET:-$AIR}
[ -z "$AIR_SET" ] || BURN=$(awk "BEGIN {b = 6.5 + 0.33 * (18 - $AIR); print (b < 6.5 ? 6.5 : b > 13 ? 13 : b)}")      # another air: the plan's kW follow it, by the fast model's rule (sweep.py, calendar); it gives 11 at January's average
SET+=(air_mean=$AIR); LAB+=(lab_air_mean_c=$AIR lab_rules=$RULES)
case $HEAT in cooled) SQL_HEAT=(--lab-sql $D/p4_cooled_pack.sql);; engine) SQL_HEAT=(); SET+=(cooled_pack=false);; *) echo "unknown heat rule: $HEAT" >&2; exit 2;; esac
BY=(); BY_LAB=(); if [ "$LATEST" != 0 ]; then BY=(call_by=$LATEST); BY_LAB=(lab_return_by_pct=$LATEST); [ $RULE != ahead ] || { BY+=(ahead_slack_min=240 ahead_spare_posts=0); BY_LAB+=(lab_ahead_slack_min=240 lab_ahead_spare_posts=0); }; fi
case $RULE in
  ahead)   SET+=(${BY[@]+"${BY[@]}"} look_ahead_h=24 ahead_max_battery=${EARLY:-20} soil_early=0.25 timer_h=0 night_surplus=false); LAB+=(${BY_LAB[@]+"${BY_LAB[@]}"} lab_look_ahead_h=24 lab_ahead_max_pct=${EARLY:-20} lab_sensor_early=0.25 lab_checkin_h=0 lab_night_calls=0);;
  hour)    SET+=(look_ahead_h=24 ahead_max_battery=${EARLY:-25} soil_early=0.25 ahead_rush_only=false timer_h=0 night_surplus=false); LAB+=(lab_look_ahead_h=24 lab_ahead_max_pct=${EARLY:-25} lab_sensor_early=0.25 lab_ahead_rush_only=0 lab_checkin_h=0 lab_night_calls=0);;
  wide)    SET+=(look_ahead_h=24 ahead_max_battery=${EARLY:-35} soil_early=0.25 ahead_rush_only=false); LAB+=(lab_look_ahead_h=24 lab_ahead_max_pct=${EARLY:-35} lab_sensor_early=0.25 lab_ahead_rush_only=0);;
  checkin) ;;
  strict)  SET+=(${BY[@]+"${BY[@]}"} timer_h=0 night_surplus=false); LAB+=(${BY_LAB[@]+"${BY_LAB[@]}"} lab_checkin_h=0 lab_night_calls=0); DIAL+=(--dial timer_backstop_min=100000);;
  *) echo "unknown rule: $RULE" >&2; exit 2;; esac
if [ -n "$CHECKIN" ]; then SET+=(timer_h=$CHECKIN); LAB+=(lab_checkin_h=$CHECKIN); fi
if [ -n "$MILES" ]; then SET+=(miles_a_day=$MILES home_kmh=$(awk "BEGIN {printf \"%.2f\", 17.64 * $MILES / 143}")); LAB+=(lab_work_kmh=$(awk "BEGIN {printf \"%.2f\", 16.8 * $MILES / 143}")); fi
for w in ${WHATIF[@]+"${WHATIF[@]}"}; do
  case $w in
    all_waymo)   SET+=(mix=waymo); FIRST+=(--lab-sql $D/whatif_all_waymo.sql);;
    ipace_slow)  SET+=(mix=lab_slowest_ipace); LAST+=(--lab-sql $D/whatif_ipace_slow.sql);;
    computer_15) SET+=(accessory_kw=1.5); BURN=$(awk "BEGIN {print $BURN + 0.5}"); LAST+=(--lab-sql $D/whatif_computer_15.sql);;
    no_planning)  [ $RULE = strict ] || { echo "no_planning goes with --rule strict" >&2; exit 2; }
                  SET+=(timing_appointment=false); LAB+=(lab_early_min=100000); LAST+=(--lab-sql $D/whatif_no_planning.sql);;
    todays_calls) [ $RULE = checkin ] || { echo "todays_calls goes with --rule checkin" >&2; exit 2; }
                  SET+=(timing_appointment=false own_drive=false call_at=10 timer_h=25); DIAL+=(--dial overnight_recall_enabled=1 --dial timer_backstop_min=1440); LAST+=(--lab-sql $D/whatif_todays_calls.sql);;
    *) echo "unknown what-if: $w" >&2; exit 2;; esac
  LAB+=(lab_whatif_$w=1); done
SET+=(plan_burn_kw=$BURN); LAB+=(lab_plan_burn_kw=$BURN)
case $TARGET in 100) ;; 90|80) SQL+=(--lab-sql $D/whatif_charge_target_$TARGET.sql); if [ $TARGET = 80 ]; then SQL+=(--lab-sql $D/p4_floor_75.sql); fi;; *) echo "unknown target: $TARGET" >&2; exit 2;; esac
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT; START=$TMP/start_$F.sql
# the lab files' dials: the harness sets its own before those files have said what they are, so these follow them
{ for w in ${WHATIF[@]+"${WHATIF[@]}"}; do
    echo "INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES ('lab_whatif_$w', 'LAB: whatif_$w.sql changed this run.', 0, 0, 1, 'whatif_$w.sql') ON CONFLICT (param_key) DO NOTHING;"; done
  echo "INSERT INTO public.ottoq_policy_param_catalog (param_key, description, default_value, min_value, max_value, affects) VALUES ('lab_rules', 'LAB: the number of the P4 files'' rules this run had (RULES in run_p4.sh).', 0, 0, 1000, 'run_p4.sh') ON CONFLICT (param_key) DO NOTHING;"
  echo "INSERT INTO public.ottoq_policy_params (scope_type, scope_id, param_key, param_value, updated_by)"
  echo "SELECT 'run', r.sim_run_id, q.k, q.v, 'run_p4.sh' FROM public.ottoq_sim_runs r, (VALUES"
  printf "%s\n" "${LAB[@]}" ${MORE[@]+"${MORE[@]}"} | awk -F= '{v[$1] = $2} END {for (k in v) {printf "%s  (\x27%s\x27, %s)", (n++ ? ",\n" : ""), k, v[k]}; print ""}'
  echo ") q(k, v) WHERE r.run_by = 'ab_harness' AND r.status = 'running'"
  echo "ON CONFLICT (scope_type, scope_id, param_key) DO UPDATE SET param_value = EXCLUDED.param_value, updated_by = EXCLUDED.updated_by;"; } > "$TMP/lab_dials.sql"
python3 $D/settle.py $F $S "${SET[@]}" > "$START"
/var/tmp/ottoq_lab_venv/bin/python -I lab/research/p2_capacity/capacity_day.py --scenario normal_day --fleet $F --seed $S --tag $T --step $STEP --ticks $TICKS --run-hours $HOURS \
  --sim-start "$AT" --keep --out "${OUT:-$D/results.jsonl}" \
  --dial deploy_release_per_tick_cap=20 --dial reserve_margin_pct=5 --dial twin_charger_fault_regime=1 --dial overnight_recall_enabled=0 \
  --dial p99_burn_pct_per_min=0.11 --dial timer_backstop_min=2880 \
  --dial soil_decay_per_tick=0.005 --dial decide_seat_batch=1000 ${DIAL[@]+"${DIAL[@]}"} \
  ${FIRST[@]+"${FIRST[@]}"} --lab-sql $D/p4_traps.sql --lab-sql $D/p4_fair.sql --lab-sql $D/p4_upkeep.sql --lab-sql $D/p4_bays.sql --lab-sql $D/p4_codes.sql --lab-sql $D/p4_battery.sql --lab-sql $D/p4_plug_in.sql --lab-sql $D/ridehail_v1.sql ${SQL[@]+"${SQL[@]}"} --lab-sql $D/p4_road.sql ${WEEK[@]+"${WEEK[@]}"} --lab-sql $D/p4_washes.sql --lab-sql $D/p4_appointments.sql --lab-sql $D/p4_racks.sql --lab-sql $D/p4_late.sql ${SQL_HEAT[@]+"${SQL_HEAT[@]}"} \
  --lab-sql $D/p4_yard.sql --lab-sql $D/p4_speed.sql --lab-sql $D/p4_flags.sql --lab-sql $D/p4_asked.sql ${LAST[@]+"${LAST[@]}"} --lab-sql $D/p4_quick.sql --lab-sql "$TMP/lab_dials.sql" --lab-sql $D/p4_air.sql --lab-sql "$START" "$@"

// P4, the two service bays alone, minute by minute over thousands of days. LAB ONLY. It answers two questions the engine's days are too short for:
// what share of the cars that need a bay unplanned (repairs, worn tires, body work, upkeep that fell due) wait over 30 minutes at each size of
// fleet, and how much upkeep a settled depot still has to come (the start table in p4_upkeep.sql).
//
// gcc -O2 -o bays_alone bays_alone.c -lm && ./bays_alone cars=600 [days=2000 seed=1 miles=143 codes=1 ...]        all of them: bays_alone.sh, sweeps/bays_alone.txt
//
//   debt=1   one open fault calls its car home (the rules here, rules 11: Chase, 2026-12-30). debt=3  the third small code does, as in the engine today (rules 10)
//   small=0.0097  the small faults a car a day that need a service bay, by the sorting of p4_codes.sql: lidar, steering motor, brake pads. small=0.0281  every small fault is put
//            right in a bay: also a covered camera, a restart, a blocked door. small=0.0444  every small code is, the messages too ("a software update is waiting", "heavy rain")
//   codes=0  the call comes at once. codes=1  the car goes on driving until a bay will be empty when it arrives, at most `limit` (240) minutes (rules 6 to 9)
//   tires=1  a worn set is renewed ahead, by the timetable, in the last tenth of its life. tires=0 (the rules here)  when it is worn
//   rule=2   the timetable: a job goes ahead in an empty bay when no car already known to need a bay would start later because of it. rule=0  upkeep only
//            when it is due. rule=1  only while no car anywhere has service-bay work open (rules 4)
//   first=1  a car that needs a bay and finds one empty at the gate takes it and charges after. first=0  it charges first, as the engine does now
//   hold=0   the share of the repairs that may not charge first (a battery or power fault: the proposed rule of 2026-12-31). Such a car stands in the line for a bay from the
//            gate on, and its wait counts from there. hold=1  no car whose fault needs a service bay charges before its repair. The charge after the repair is not played.
//            The twin never draws a battery or power fault, so 0 is the rules here
//   keep=0   this many bays must stay empty beside the job that goes ahead
//   week=1   each day of the week drives its own hours (Friday and Saturday a quarter more than a Wednesday, p4_week.sql). week=0  every day alike. only=5: only Saturdays counted
//   change=3 minutes a bay stands empty between two cars. An assumption; the twin gave it no time until rules 8
//   hours=24 technicians at work day and night. hours=16  from 6 AM to 10 PM
//   blind=1  a repair's length is not known to the timetable before it ends
//   long=1   three lines more: late by kind of job, days by number of late jobs, and the upkeep still to do (the start table)
// The rules of p4_bays.sql are the defaults.
//
// Where the figures come from (independent checkers rebuilt this program twice on 2026-12-30: the first corrected four figures, marked *; the second added the collisions, the
// minutes between two cars and the days of the week, which together take the size at which 5 jobs in 100 start late from 680 cars to about 600 by rules 6 to 9. By rules 10 it is about 480, by the rules here about 470):
//   visits     1.02 trips home a car a day at 143 miles, half of them for the battery (more miles, more trips): the quick model's week with 450 cars. A finished car then stands
//              2 hours on average (`stand`; the 475-car Friday and Saturday, runs c9a67dcb and 8b5e7104, 1.7 to 2.2)
//   lead       minutes from the call home to being ready for a bay after a charge: 24 tire jobs and 35 repairs of the four one-minute days that began at
//              00:36 UTC on 2026-12-30. The timetable knows them with an error of lead_error minutes (one standard deviation). The gate comes 20 minutes
//              after the call (7 to 32), and `late` of the cars come 5 to 90 minutes later than that (p4_late.sql)
//   repair   * 0.0066 serious trouble codes a car a day and 0.0444 small ones, of which 0.0097 need a bay (p4_codes.sql), by the engine's own formula: 0.0001 for each minute a car DRIVES. So they
//              come when the cars drive, few at night (`DRIVE`, cars driving by the hour, 650-car day), and more miles in the same hours bring no
//              more of them. 0.0030 more repairs a car a day come with the trips home: 0.2% of arrivals, and breakdowns inside the depot. Four days
//              counted 16 repairs in 2,150 car-days
//            * a repair takes 30 to 119 minutes, any of them as likely (twin.ottoq_sim_observe_asset)
//            * 8 repairs in 100 are not passed by the technician, who looks 15 to 59 minutes after the stay. The engine then opens the whole job again
//              (ottoq_ask_repair_green_light, ottoq_reopen_declined_repair)
//   coll       0.00147 collisions a car a day: 10.3 in a million miles, the twin's own rate, from what Waymo filed. Each needs a repair like any other (rules 8). Nobody has
//              measured for us how long a car stands after one
//   codes      with debt=3 they stay open until a repair or the maintenance, and the third calls the car (dtc_debt_threshold)
//   tire       28,000 miles a set, AN ASSUMPTION between two published figures (p4_upkeep.sql), 12 minutes. A set stands in the rack of one bay and that
//              bay's arm alone reaches it, so its car can take only that bay (0862). carry=10: when that bay is taken and the other is empty, a
//              technician rolls the set over and the stay is 10 minutes longer (p4_racks.sql; the 10 minutes are an assumption). carry=-1: never
//   body       0.0005 a car a day. Upkeep once in 90 days (CLAUDE.md rule 15): calibration 60 minutes, maintenance 40, 1 in 5 with brakes, 90 more
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef unsigned long long u64;
static u64 s0, s1;
static u64 nx(void) { u64 a = s0, b = s1; s0 = b; a ^= a << 23; s1 = a ^ b ^ (a >> 17) ^ (b >> 26); return s1 + b; }
static double U(void) { return (nx() >> 11) * (1.0 / 9007199254740992.0); }
static double Z(void) { return sqrt(-2 * log(U() + 1e-300)) * cos(6.283185307179586 * U()); }
static double gap6(double mean) { double p = 1; for (int i = 0; i < 6; i++) p *= U() + 1e-300; return -log(p) * mean / 6; }
static int pois(double l) { double L = exp(-l), p = 1; int k = 0; do { k++; p *= U(); } while (p > L); return k - 1; }
static double LT[] = {17, 19, 25, 63, 65, 67, 67, 77, 79, 80, 84, 85, 87, 90, 103, 107, 107, 111, 113, 114, 118, 121, 135, 136};
static double LF[] = {16, 17, 32, 41, 51, 55, 64, 64, 70, 70, 75, 76, 78, 79, 81, 82, 85, 86, 86, 89, 90, 92, 92, 95, 96, 105, 107, 109, 111, 112, 114, 115, 152, 164, 208};
static double DRIVE[24] = {154, 86, 64, 56, 96, 163, 282, 401, 514, 500, 427, 429, 442, 453, 468, 479, 493, 539, 571, 547, 471, 452, 402, 298};
static double SAT[24] = {490, 388, 284, 191, 144, 130, 183, 218, 282, 355, 415, 438, 461, 477, 488, 490, 490, 491, 488, 489, 487, 489, 487, 489}, WK[7] = {.88, 1, 1, 1, 1.24, 1.25, .94};
#define PICK(a) a[(int)(U() * (sizeof(a) / sizeof(a[0])))]
enum { REPAIR, THIRD_CODE, TIRE, BODY, DUE, AHEAD };
typedef struct { double gate, ready, est, work, base; int car, kind, cal, pm, tire, seen, rack, hold; } Job;      // rack: the bay that holds the car's wheels, -1 none
static int B, nq, m, first, blind; static double carry, slack, change, began[8], end[8]; static Job *q, in[8];
static int isrep(const Job *j) { return j->kind == REPAIR || j->kind == THIRD_CODE; }
static double known(const Job *j) { return (blind && isrep(j) ? 75 : j->work) + change; }                 // minutes a waiting job is taken to need
static double known_end(int b) { if (!(blind && isrep(&in[b]))) return end[b]; double e = m - began[b]; if (e < 30) e = 30; if (e > 119) return m + 15; return began[b] + (e + 120) / 2 + change; }

static double arg(int c, char **v, const char *k, double d) { size_t n = strlen(k); for (int i = 1; i < c; i++) if (!strncmp(v[i], k, n) && v[i][n] == '=') return atof(v[i] + n + 1); return d; }
// the empty bay a car can take. Without wheels of its own: the one with the fewest waiting sets, then the one nearer the entrance (0865)
static int bay_for(const Job *j) {
  if (j && j->rack >= 0) {
    if (end[j->rack] < 0) return j->rack;
    if (carry < 0) return -1;
    for (int b = 0; b < B; b++) if (end[b] < 0) return b;
    return -1;
  }
  int best = -1, few = 9999;
  for (int b = B - 1; b >= 0; b--) if (end[b] < 0) { int k = 0; for (int x = 0; x < nq; x++) k += q[x].rack == b; if (k < few) { few = k; best = b; } }
  return best;
}
static int empty_bays(void) { int k = 0; for (int b = 0; b < B; b++) k += end[b] < 0; return k; }
static void seat(Job j, int b) { if (j.rack >= 0 && j.rack != b) j.work += carry; end[b] = m + j.work + change; began[b] = m; in[b] = j; }
// would a job of `work` minutes that is ready at `at` start at once, and make no car already known to need a bay start later? The known cars are taken in the
// order they will be ready, with this job and without it
static int fits(double at, double work) {
  double with[8], without[8], when[4096]; char used[4096]; int placed = 0; memset(used, 0, nq);
  for (int n = 0; n < nq; n++) { when[n] = first && !q[n].seen ? q[n].gate : q[n].est; if (when[n] < m) when[n] = m; }
  for (int b = 0; b < B; b++) with[b] = without[b] = end[b] < 0 ? m : known_end(b);
  for (int n = 0; n <= nq; n++) {
    int k = -1, a = 0, o = 0;
    for (int z = 0; z < nq; z++) if (!used[z] && (k < 0 || when[z] < when[k])) k = z;
    if (!placed && (k < 0 || when[k] >= at)) {
      for (int b = 1; b < B; b++) if (with[b] < with[a]) a = b;
      if (with[a] > at + slack) return 0;
      with[a] = (with[a] > at ? with[a] : at) + work + change; placed = 1; n--; continue;
    }
    if (k < 0) break;
    used[k] = 1;
    for (int b = 1; b < B; b++) { if (with[b] < with[a]) a = b; if (without[b] < without[o]) o = b; }
    if (carry < 0 && q[k].rack >= 0) a = o = q[k].rack;
    double sa = with[a] > when[k] ? with[a] : when[k], so = without[o] > when[k] ? without[o] : when[k];
    if (sa > so + slack) return 0;
    with[a] = sa + known(&q[k]); without[o] = so + known(&q[k]);
  }
  return 1;
}

int main(int c, char **v) {
#define A(k, d) arg(c, v, k, d)
  int N = A("cars", 600), days = A("days", 2000), rule = A("rule", 2), codes = A("codes", 0), tires = A("tires", 0), keep = A("keep", 0), debt = A("debt", 1);
  B = A("bays", 2); carry = A("carry", 10); slack = A("slack", 1); first = A("first", 1);
  double more = A("miles", 143) / 143, visits = A("visits", 1.02) * (0.5 + 0.5 * more), Q = A("quarter", 90) * 1440, Qc = A("calib_days", Q / 1440) * 1440, L = 28000 / A("miles", 143) * A("tire_life", 1) * 1440;
  double serious = A("serious", 0.0066), small = A("small", 0.0097), others = A("repair", 0.0030), body = A("body", 0.0005), brakes = A("brakes", 0.2), longer = A("longer", 1), slow = A("slow_repair", 0), rep = A("repair_longer", 1);
  double redo = A("redo", 0.08), window = A("window", 0.10), err = A("lead_error", 20), late = A("late", 0.18), limit = A("limit", 240), flat = A("flat", 0), coll = A("coll", 0.00147) * more, hours = A("hours", 24), ds = 0;
  int week = A("week", 1), only = A("only", -1); double hold = A("hold", 0); long held_n = 0, held_over = 0; double held_wait = 0; long counted = 0; double rest = A("stand", 2);
  blind = A("blind", 0); change = A("change", 3); for (int h = 0; h < 24; h++) ds += SAT[h] / 24;
  long over_of[6] = {0}, late_days[40] = {0}, jobs_days = 0, road30 = 0, gate30 = 0, gate60 = 0; double work_of[6] = {0}; int today = 0, came_today = 0, okday = 0; double longest_sum = 0, longest = 0;
  s0 = (u64)(A("seed", 1) * 7919) + 12345; s1 = 88172645463325252ULL; for (int i = 0; i < 20; i++) nx();
  double *cal = malloc(N * 8), *pm = malloc(N * 8), *tw = malloc(N * 8), *next = malloc(N * 8), *till = malloc(N * 8), *from = malloc(N * 8), *pend = malloc(N * 8), still[20] = {0}, dm = 0;
  int *open = calloc(N, 4), *why = calloc(N, 4), *todo = calloc(N, 4); q = malloc(sizeof(Job) * 4096);
  static Job back[512]; static double when_back[512]; int nb = 0;
  for (int h = 0; h < 24; h++) dm += DRIVE[h] / 24;
  for (int b = 0; b < B; b++) end[b] = -1;
  for (int i = 0; i < N; i++) {                                              // every car at its own point of the quarter, with the codes it has gathered since
    double p = U(), lam = small * p * Q / 1440, k = exp(-lam), q1 = k, r = U(); int n = 0;
    while (r > k && n < 30) { n++; q1 *= lam / n; k += q1; }
    cal[i] = -p * Qc; pm[i] = -p * Q; tw[i] = -U() * L; open[i] = n % debt; next[i] = (U() * 2 - 1) * 1440; till[i] = pend[i] = -1; from[i] = 1e18;
  }
  int T = days * 1440, warm = 120 * 1440; if (warm > T / 2) warm = T / 2;
  long came = 0, over = 0, over60 = 0, ahead = 0, due = 0, n_of[6] = {0}, called = 0, forced = 0; double wait = 0, busy = 0, held = 0;
  for (m = 0; m < T; m++) {
    int dow = m / 1440 % 7, count = m >= warm && (only < 0 || dow == only); counted += count;
    double now_rate = !week ? DRIVE[m / 60 % 24] / dm : (dow == 4 || dow == 5 ? SAT[m / 60 % 24] / ds : DRIVE[m / 60 % 24] / dm) * WK[dow];
    if (m > warm && m % 1440 == 0 && (only < 0 || (dow + 6) % 7 == only)) { late_days[today > 39 ? 39 : today]++; jobs_days++; okday += came_today == 0 || today <= .05 * came_today; longest_sum += longest; today = came_today = 0; longest = 0; }
    if (nq > 150) { printf("%4d cars  the bays cannot keep up: on day %d there were 150 cars waiting\n", N, m / 1440); return 0; }
#define HERE(i, y) int y = why[i]; for (int x = 0; x < nq; x++) y |= q[x].car == (i); for (int b = 0; b < B; b++) y |= end[b] >= 0 && in[b].car == (i);
    // trouble codes, while the cars drive
    for (int kind = 1; kind <= 2; kind++) for (int k = pois(N * (kind == 1 ? serious : small) * (flat ? 1 : now_rate) / 1440); k > 0; k--) {
      int i = U() * N; HERE(i, here)
      if (here) continue;
      if (kind == 1) { why[i] = 1; next[i] = m; }
      else if (++open[i] >= debt && codes < 2) { if (codes == 0) { why[i] = 2; next[i] = m; } else if (pend[i] < 0) pend[i] = m; }
    }
    if (coll > 0) for (int k = pois(N * coll * now_rate / 1440); k > 0; k--) { int i = U() * N; HERE(i, here) if (!here) { why[i] = 1; next[i] = m; } }
    // the cars with a small code that calls, the one that has waited longest first: one call a minute, when a bay will be empty at its gate
    if (codes == 1) {
      int k = -1; for (int i = 0; i < N; i++) if (pend[i] >= 0 && next[i] > m && (k < 0 || pend[i] < pend[k])) k = i;
      if (k >= 0) { int must = m - pend[k] >= limit; int hh = (m + 20) / 60 % 24, on2 = hours >= 24 || (hh >= 6 && hh < 6 + hours); if (must || (on2 && fits(m + 20, 75 * longer * rep))) { why[k] = 2; next[k] = m; if (count) { called++; forced += must; held += m - pend[k]; road30 += m - pend[k] > 30; } } }
    }
    for (int i = 0; i < N; i++) while (next[i] <= m) {                       // a trip home, at the minute of the call
      double t = next[i], gap = 1 / visits, stand = exp(log(rest * 60) - .9 * .9 / 2 + .9 * Z()); next[i] += gap6(1440 / visits);
      Job j; memset(&j, 0, sizeof j); j.car = i; j.rack = -1; int has = 0, y = why[i]; why[i] = 0;
      if (y == 1 || (y != 2 && U() < others * gap)) j.kind = REPAIR, has = 1;
      else if (y == 2 || pend[i] >= 0 || todo[i]) j.kind = THIRD_CODE, has = 1;
      if (has) { j.base = (30 + (int)(U() * 90)) * rep; j.work = j.base * longer + (U() < slow ? 360 : 0); j.ready = t + PICK(LF); open[i] = todo[i] = 0; pend[i] = -1; }
      if (U() < body * gap) { if (!has) { j.kind = BODY; j.ready = t + PICK(LT); } j.work += 60 * longer; has = 1; }
      if (t - cal[i] >= Qc || t - pm[i] >= Q) {                              // due: done on this visit, and with it what is within a tenth of due
        if (!has) { j.kind = DUE; j.ready = t + 85; } has = 1;
        if (t - cal[i] >= .9 * Qc) { j.cal = 1; j.work += 60 * longer; }
        if (t - pm[i] >= .9 * Q) { j.pm = 1; j.work += 40 * longer + (U() < brakes ? 90 : 0); }
      }
      if (t - tw[i] >= L) {
        int k[8] = {0}, w = 0; for (int x = 0; x < nq; x++) if (q[x].rack >= 0) k[q[x].rack]++;
        for (int b = 1; b < B; b++) if (k[b] < k[w]) w = b;
        j.rack = w; j.tire = 1; if (!has) { j.kind = TIRE; j.ready = t + PICK(LT); has = 1; } if (j.work < 12) j.work = 12;
      }
      if (has) {
        double x = U(), delay = U() < late ? (x < .65 ? 5 + x / .65 * 15 : x < .9 ? 20 + (x - .65) / .25 * 25 : 45 + (x - .9) / .1 * 45) : 0;
        j.gate = t + 20 + 6 * Z(); if (j.gate < t + 5) j.gate = t + 5; j.gate += delay; j.ready += delay; if (j.gate > j.ready) j.gate = j.ready;
        if (hold > 0 && isrep(&j) && U() < hold) { j.hold = 1; j.ready = j.gate; }
        j.est = j.ready + err * Z(); if (nq < 4096) q[nq++] = j; from[i] = 1e18; till[i] = -1;
      } else { from[i] = t + 85; till[i] = t + 85 + stand; }
    }
    for (int b = 0; b < B; b++) if (end[b] >= 0 && end[b] <= m) {            // a stay ends. The technician looks later, and may send the car back for the whole job
      end[b] = -1; int i = in[b].car;
      if ((in[b].kind == REPAIR || in[b].kind == THIRD_CODE) && U() < redo * (in[b].kind == REPAIR ? .875 : 1) && nb < 500) { back[nb] = in[b]; when_back[nb++] = m + 15 + (int)(U() * 45); }
      if (in[b].cal) cal[i] = m;
      if (in[b].pm) { pm[i] = m; open[i] = 0; }
      if (in[b].tire) tw[i] = m;
    }
    for (int x = 0; x < nb; x++) if (when_back[x] <= m) {
      Job j; memset(&j, 0, sizeof j); j.car = back[x].car; j.kind = back[x].kind; j.base = back[x].base; j.work = j.base * longer; j.rack = -1; j.seen = 1; j.gate = j.ready = j.est = m;
      q[nq++] = j; back[x] = back[--nb]; when_back[x--] = when_back[nb];
    }
    int staffed = hours >= 24 || (m / 60 % 24 >= 6 && m / 60 % 24 < 6 + hours);
    if (first) for (int x = 0; x < nq; x++) if (!q[x].seen && q[x].gate <= m && q[x].ready > m) {      // at the gate: an empty bay that nobody ready waits for
      q[x].seen = 1; int b = bay_for(&q[x]), line = 0; for (int y = 0; y < nq; y++) if (y != x && q[y].ready <= m) line = 1;
      if (staffed && b >= 0 && !line) { Job j = q[x]; q[x--] = q[--nq]; seat(j, b); if (count) { came++; came_today++; n_of[j.kind]++; work_of[j.kind] += in[b].work; busy += in[b].work; held_n += j.hold; if (j.kind == DUE) due += j.cal + j.pm; } }
    }
    if (staffed) for (;;) {                                                  // the first ready car takes the first free bay
      int k = -1; for (int x = 0; x < nq; x++) if (q[x].ready <= m && (k < 0 || q[x].ready < q[k].ready) && bay_for(&q[x]) >= 0) k = x;
      if (k < 0) break;
      int b = bay_for(&q[k]); Job j = q[k]; q[k] = q[--nq]; seat(j, b); double w = m - j.ready; if (w < 1) w = 0;
      if (count) { gate30 += m - j.gate > 30; gate60 += m - j.gate > 60;  came++; came_today++; wait += w; held_n += j.hold; held_over += j.hold && w > 30; held_wait += j.hold * w; n_of[j.kind]++; work_of[j.kind] += in[b].work; busy += in[b].work; over += w > 30; over_of[j.kind] += w > 30; today += w > 30; if (w > longest) longest = w; over60 += w > 60; if (j.kind == DUE) due += j.cal + j.pm; }
    }
    int free_bay = bay_for(0);
    if (!staffed) free_bay = -1;
    if (rule && free_bay >= 0 && empty_bays() > keep && !(rule == 1 && (empty_bays() < B || nq))) {      // upkeep ahead, on a car that stands finished
      int best = -1, what = 0; double at = 1 - window;
      for (int i = 0; i < N; i++) if (from[i] <= m && till[i] > m) {
        double z[3] = {(m - cal[i]) / Qc, (m - pm[i]) / Q, tires ? (m - tw[i]) / L : 0}; int w = 0; for (int k = 1; k < 3; k++) if (z[k] > z[w]) w = k;
        if (z[w] < at) continue;
        int now = 0; for (int b = 0; b < B; b++) if (end[b] >= 0 && in[b].car == i) now = 1;
        if (!now) { at = z[w]; best = i; what = w; }
      }
      if (best >= 0) {
        Job j; memset(&j, 0, sizeof j); j.car = best; j.rack = -1; j.kind = AHEAD;
        if (what == 0) { j.cal = 1; j.work = 60 * longer; } else if (what == 1) { j.pm = 1; j.work = 40 * longer + (U() < brakes ? 90 : 0); } else { j.tire = 1; j.work = 12; }
        if (rule == 1 || fits(m, j.work)) { seat(j, free_bay); if (till[best] < m + j.work + 3) till[best] = m + j.work + 3; if (count) { ahead++; work_of[AHEAD] += j.work; n_of[AHEAD]++; busy += j.work; } }
      }
    }
    if (count && m % 720 == 0) for (int i = 0; i < N; i++) { double z[2] = {(m - cal[i]) / Qc, (m - pm[i]) / Q}; for (int k = 0; k < 2; k++) if (z[k] >= .9) { int p = (z[k] - .9) * 100; still[p > 19 ? 19 : p]++; } }
  }
  double D = counted / 1440.0, full = 2.0 * N * .01 * ((T - warm) / 720);
  printf("%4d cars  came by themselves %5.1f a day, %4.1f%% over 30 min (%4.1f%% over 60), %4.1f min on average, %.2f a day late | upkeep a day: ahead %4.1f, fell due %4.1f | bays busy %2.0f%% | repairs %.1f, small codes %.1f, tires %.1f, body %.1f, due %.1f a day",
         N, came / D, 100.0 * over / came, 100.0 * over60 / came, wait / came, over / D, ahead / D, due / D, 100 * busy / (B * (double)counted), n_of[REPAIR] / D, n_of[THIRD_CODE] / D, n_of[TIRE] / D, n_of[BODY] / D, n_of[DUE] / D);
  if (called) printf(" | a third code waits %.0f min on the road for its call, %.1f%% of them the full %.0f", held / called, 100.0 * forced / called, limit);
  if (held_n) printf(" | %.1f a day may not charge first: %.0f min on average from the gate to the bay, %.1f%% over 30", held_n / D, held_wait / held_n, 100.0 * held_over / held_n);
  if (!A("long", 0)) { printf("\n"); return 0; }
  printf("\n      late by kind: repair %.1f%%, small code %.1f%%, tires %.1f%%, body %.1f%%, due %.1f%% ; all but small codes %.1f%% | minutes a job: repair %.0f, small code %.0f, tires %.0f, body %.0f, ahead %.0f | small codes over 30 min on the road for the call: %.0f%%",
         100. * over_of[0] / (n_of[0] + 1e-9), 100. * over_of[1] / (n_of[1] + 1e-9), 100. * over_of[2] / (n_of[2] + 1e-9), 100. * over_of[3] / (n_of[3] + 1e-9), 100. * over_of[4] / (n_of[4] + 1e-9), 100. * (over - over_of[1]) / (came - n_of[1] + 1e-9),
         work_of[0] / (n_of[0] + 1e-9), work_of[1] / (n_of[1] + 1e-9), work_of[2] / (n_of[2] + 1e-9), work_of[3] / (n_of[3] + 1e-9), work_of[5] / (n_of[5] + 1e-9), 100. * road30 / (called + 1e-9));
  printf("\n      days with no late job %.1f%%, one %.1f%%, two %.1f%%, three or more %.1f%% ; days with 95 in 100 within 30: %.1f%% ; the longest wait of the average day %.0f min ; from the gate: %.1f%% over 30, %.1f%% over 60\n",
         100. * late_days[0] / jobs_days, 100. * late_days[1] / jobs_days, 100. * late_days[2] / jobs_days, 100. * (jobs_days - late_days[0] - late_days[1] - late_days[2]) / jobs_days, 100. * okday / jobs_days, longest_sum / jobs_days, 100. * gate30 / came, 100. * gate60 / came);
  printf("      upkeep still to do, by hundredth of the last tenth:");
  for (int p = 0; p < 12; p++) printf(" %.2f", still[p] / full);
  printf("\n"); return 0;
}

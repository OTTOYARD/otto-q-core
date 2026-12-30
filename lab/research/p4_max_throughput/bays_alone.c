// P4, the two service bays alone, minute by minute over thousands of days. LAB ONLY. It answers two questions the engine's days are too short for:
// what share of the cars that need a bay unplanned (repairs, worn tires, body work, upkeep that fell due) wait over 30 minutes at each size of
// fleet, and how much upkeep a settled depot still has to come (the start table in p4_upkeep.sql).
//
// gcc -O2 -o bays_alone bays_alone.c -lm && ./bays_alone cars=650 [days=2000 seed=1 rule=2 first=1 ...]        all of them: bays_alone.sh, sweeps/bays_alone.txt
//
//   rule=0   upkeep only when it is due
//   rule=1   one job at a time, only while no car anywhere has service-bay work open (rules 4 of run_p4.sh; a checker showed it shuts too long)
//   rule=2   a timetable: a job goes ahead in an empty bay when no car already known to need a bay would start later because of it (p4_bays.sql)
//   first=1  a car that needs a bay and finds one empty at the gate takes it and charges after; first=0  it charges first, as the engine does now
//
// Where the figures come from:
//   visits     0.88 trips home a car a day; a finished car then stands 3.4 hours on average (650-car day, run e7c980c3)
//   lead       minutes from the call home to being ready for a bay: 24 tire jobs and 35 repairs of the four one-minute days that began at 00:36 UTC
//              on 2026-12-30, every one of which charged first. The timetable knows them with an error of lead_error minutes (one standard
//              deviation). The gate comes 20 minutes after the call (7 to 32), and the timetable knows that minute: every planned call was on time
//   repair     0.0096 a car a day, by the engine's own formulas at what these cars drive and stand: serious trouble codes 0.0066, 0.2% of arrivals, and
//              breakdowns inside the depot 0.0010 to 0.0014. The four days counted 16 in 2,150 car-days (0.0074); chance allows 0.0042 to 0.0121. The
//              minutes are the ones the engine drew there. One repair in eight is not passed by its technician and takes 45 minutes more in the bay
//   codes      0.0444 minor trouble codes a car a day by the same formulas (141 counted in 3,225 car-days: 0.0437). They stay open until a repair or the
//              maintenance, and the engine calls a car in for a repair at the third (dtc_debt_threshold). No lab day showed this before rules 5: every
//              car's record started empty
//   tire       0.0051 sets a car a day: 28,000 miles a set at 143 miles a day, AN ASSUMPTION. A set stands in the rack of one bay and that bay's arm alone
//              reaches it, so its car can take only that bay (0862). carry=10: when that bay is taken and the other is empty, a technician rolls
//              the set over and the stay is 10 minutes longer (p4_racks.sql; the 10 minutes are an assumption). carry=-1: never
//   body       0.0005 a car a day, upkeep once in 90 days (CLAUDE.md rule 15), 1 maintenance in 5 with brakes, 90 minutes more
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
typedef unsigned long long u64;
static u64 s0, s1;
static u64 nx(void) { u64 a = s0, b = s1; s0 = b; a ^= a << 23; s1 = a ^ b ^ (a >> 17) ^ (b >> 26); return s1 + b; }
static double U(void) { return (nx() >> 11) * (1.0 / 9007199254740992.0); }
static double Z(void) { return sqrt(-2 * log(U() + 1e-300)) * cos(6.283185307179586 * U()); }
static double gap6(double mean) { double p = 1; for (int i = 0; i < 6; i++) p *= U() + 1e-300; return -log(p) * mean / 6; }
static double LT[] = {17, 19, 25, 63, 65, 67, 67, 77, 79, 80, 84, 85, 87, 90, 103, 107, 107, 111, 113, 114, 118, 121, 135, 136};
static double LF[] = {16, 17, 32, 41, 51, 55, 64, 64, 70, 70, 75, 76, 78, 79, 81, 82, 85, 86, 86, 89, 90, 92, 92, 95, 96, 105, 107, 109, 111, 112, 114, 115, 152, 164, 208};
static double FD[] = {32, 55, 60, 60, 76, 76, 76, 76, 90, 107};
#define PICK(a) a[(int)(U() * (sizeof(a) / sizeof(a[0])))]
enum { REPAIR, THIRD_CODE, TIRE, BODY, DUE, AHEAD };
typedef struct { double gate, ready, est, work; int car, kind, cal, pm, seen, rack; } Job;                                  // rack: the bay that holds the car's wheels, -1 none
static int B; static double carry, end[8];
// the empty bay a car can take. Without wheels of its own: the one with the fewest waiting sets, then the one nearer the entrance (0865)
static int bay_for(Job *j, Job *q, int nq) {
  if (j && j->rack >= 0) { if (end[j->rack] < 0) return j->rack; if (carry < 0) return -1; for (int b = 0; b < B; b++) if (end[b] < 0) return b; return -1; }
  int best = -1, few = 9999; for (int b = B - 1; b >= 0; b--) if (end[b] < 0) { int k = 0; for (int x = 0; x < nq; x++) k += q[x].rack == b; if (k < few) { few = k; best = b; } }
  return best;
}
static double arg(int c, char **v, const char *k, double d) { size_t n = strlen(k); for (int i = 1; i < c; i++) if (!strncmp(v[i], k, n) && v[i][n] == '=') return atof(v[i] + n + 1); return d; }

int main(int c, char **v) {
  int N = arg(c, v, "cars", 650), days = arg(c, v, "days", 2000), rule = arg(c, v, "rule", 2), first = arg(c, v, "first", 1); B = arg(c, v, "bays", 2); carry = arg(c, v, "carry", 10);
  double visits = arg(c, v, "visits", 0.88), Q = arg(c, v, "quarter", 90) * 1440, Qc = arg(c, v, "calib_days", Q / 1440) * 1440, repair = arg(c, v, "repair", 0.0096), minor = arg(c, v, "codes", 0.0444), again = arg(c, v, "again", 0.125);
  double tire = arg(c, v, "tire", 0.0051), body = arg(c, v, "body", 0.0005), brakes = arg(c, v, "brakes", 0.2), longer = arg(c, v, "longer", 1), slow_repair = arg(c, v, "slow_repair", 0);
  double window = arg(c, v, "window", 0.10), err = arg(c, v, "lead_error", 20), slack = arg(c, v, "slack", 1);
  s0 = (u64)(arg(c, v, "seed", 1) * 7919) + 12345; s1 = 88172645463325252ULL; for (int i = 0; i < 20; i++) nx();
  double *cal = malloc(N * 8), *pm = malloc(N * 8), *next = malloc(N * 8), *till = malloc(N * 8), *from = malloc(N * 8), still[20] = {0}; int *open = calloc(N, 4); Job *q = malloc(sizeof(Job) * 4096), in[8]; int nq = 0;
  for (int b = 0; b < B; b++) end[b] = -1;
  for (int i = 0; i < N; i++) {                                              // every car at its own point of the quarter, with the codes it has gathered since
    double p = U(), lam = minor * p * Q / 1440, k = exp(-lam), q1 = k, r = U(); int n = 0; while (r > k && n < 30) { n++; q1 *= lam / n; k += q1; }
    cal[i] = -p * Qc; pm[i] = -p * Q; open[i] = n % 3; next[i] = (U() * 2 - 1) * 1440; till[i] = -1; from[i] = 1e18;
  }
  int T = days * 1440, warm = 120 * 1440; if (warm > T / 2) warm = T / 2;
  long came = 0, late = 0, late60 = 0, ahead = 0, due = 0, n_of[6] = {0}, late_of[6] = {0}; double wait = 0, busy = 0;
  for (int m = 0; m < T; m++) {
    int count = m >= warm;
    if (nq > 150) { printf("%4d cars  the bays cannot keep up: on day %d there were 150 cars waiting\n", N, m / 1440); return 0; }
    for (int i = 0; i < N; i++) while (next[i] <= m) {                       // a trip home, at the minute of the call
      double t = next[i], gap = 1 / visits; next[i] += gap6(1440 / visits); Job j; memset(&j, 0, sizeof j); j.car = i; j.rack = -1; int has = 0;
      if (U() < repair * gap) { j.kind = REPAIR; j.work += PICK(FD) * longer + (U() < slow_repair ? 360 : 0) + (U() < again ? 45 : 0); j.ready = t + PICK(LF); has = 1; open[i] = 0; }
      if (!has && U() < minor * gap && ++open[i] >= 3) { j.kind = THIRD_CODE; j.work += 76 * longer; j.ready = t + PICK(LF); has = 1; open[i] = 0; }
      if (U() < body * gap) { if (!has) { j.kind = BODY; j.ready = t + PICK(LT); } j.work += 60 * longer; has = 1; }
      if (t - cal[i] >= Qc || t - pm[i] >= Q) {                              // due: done on this visit, and with it what is within a tenth of due
        if (!has) { j.kind = DUE; j.ready = t + 85; } has = 1;
        if (t - cal[i] >= .9 * Qc) { j.cal = 1; j.work += 60 * longer; }
        if (t - pm[i] >= .9 * Q) { j.pm = 1; j.work += 40 * longer + (U() < brakes ? 90 : 0); }
      }
      if (U() < tire * gap) {
        int k[8] = {0}, w = 0; for (int x = 0; x < nq; x++) if (q[x].rack >= 0) k[q[x].rack]++; for (int b = 1; b < B; b++) if (k[b] < k[w]) w = b; j.rack = w;
        if (!has) { j.kind = TIRE; j.ready = t + PICK(LT); j.work = 12; has = 1; } else if (j.work < 12) j.work = 12;
      }
      double stand = exp(log(3.4 * 60) - .9 * .9 / 2 + .9 * Z());
      if (has) { j.gate = t + 20 + 6 * Z(); if (j.gate < t + 5) j.gate = t + 5; if (j.gate > j.ready) j.gate = j.ready; j.est = j.ready + err * Z(); if (nq < 4096) q[nq++] = j; from[i] = 1e18; till[i] = -1; } else { from[i] = t + 95; till[i] = from[i] + stand; }
    }
    for (int b = 0; b < B; b++) if (end[b] >= 0 && end[b] <= m) { end[b] = -1; int i = in[b].car; if (in[b].cal) cal[i] = m; if (in[b].pm) { pm[i] = m; open[i] = 0; } }
    if (first) for (int x = 0; x < nq; x++) if (!q[x].seen && q[x].gate <= m && q[x].ready > m) {      // at the gate: an empty bay that nobody ready waits for
      q[x].seen = 1; int b = bay_for(&q[x], q, nq), line = 0;
      for (int y = 0; y < nq; y++) if (y != x && q[y].ready <= m) line = 1;
      if (b >= 0 && !line) { Job j = q[x]; q[x--] = q[--nq]; if (j.rack >= 0 && j.rack != b) j.work += carry; end[b] = m + j.work; in[b] = j; if (count) { came++; n_of[j.kind]++; busy += j.work; if (j.kind == DUE) due += j.cal + j.pm; } }
    }
    for (;;) {                                                               // the first ready car takes the first free bay
      int k = -1; for (int x = 0; x < nq; x++) if (q[x].ready <= m && (k < 0 || q[x].ready < q[k].ready) && bay_for(&q[x], q, nq) >= 0) k = x;
      if (k < 0) break;
      int b = bay_for(&q[k], q, nq); Job j = q[k]; q[k] = q[--nq]; if (j.rack >= 0 && j.rack != b) j.work += carry; end[b] = m + j.work; in[b] = j; double w = m - j.ready; if (w < 1) w = 0;
      if (count) { came++; wait += w; n_of[j.kind]++; busy += j.work; if (w > 30) { late++; late_of[j.kind]++; } if (w > 60) late60++; if (j.kind == DUE) due += j.cal + j.pm; }
    }
    int free_bay = bay_for(0, q, nq), taken = 0; for (int x = 0; x < B; x++) taken += end[x] >= 0;
    if (rule && free_bay >= 0 && !(rule == 1 && (taken || nq))) {
      int best = -1; double at = 1 - window;
      for (int i = 0; i < N; i++) if (from[i] <= m && till[i] > m) {
        double x = (m - cal[i]) / Qc, y = (m - pm[i]) / Q, z = x > y ? x : y; if (z < at) continue;
        int busy_now = 0; for (int b = 0; b < B; b++) if (end[b] >= 0 && in[b].car == i) busy_now = 1;
        if (!busy_now) { at = z; best = i; }
      }
      if (best >= 0) {
        double x = (m - cal[best]) / Qc, y = (m - pm[best]) / Q; Job j; memset(&j, 0, sizeof j); j.car = best; j.rack = -1; j.kind = AHEAD; int ok = 1;
        if (x >= y) { j.cal = 1; j.work = 60 * longer; } else { j.pm = 1; j.work = 40 * longer + (U() < brakes ? 90 : 0); }
        if (rule == 2) {                                                     // the cars already known, in the order they will be ready, with this job in the free bay and without it
          double with[8], without[8], when[4096]; char used[4096]; memset(used, 0, nq);
          for (int n = 0; n < nq; n++) { when[n] = first && !q[n].seen ? q[n].gate : q[n].est; if (when[n] < m) when[n] = m; }
          for (int b = 0; b < B; b++) with[b] = without[b] = end[b] < 0 ? m : end[b];
          with[free_bay] = m + j.work;
          for (int n = 0; n < nq && ok; n++) {
            int k = -1, a = 0, o = 0; for (int z = 0; z < nq; z++) if (!used[z] && (k < 0 || when[z] < when[k])) k = z;
            used[k] = 1; for (int b = 1; b < B; b++) { if (with[b] < with[a]) a = b; if (without[b] < without[o]) o = b; } if (carry < 0 && q[k].rack >= 0) a = o = q[k].rack;
            double sa = with[a] > when[k] ? with[a] : when[k], so = without[o] > when[k] ? without[o] : when[k]; if (sa > so + slack) ok = 0;
            with[a] = sa + q[k].work; without[o] = so + q[k].work;
          }
        }
        if (ok) { end[free_bay] = m + j.work; in[free_bay] = j; if (till[best] < m + j.work + 3) till[best] = m + j.work + 3; if (count) { ahead++; busy += j.work; } }
      }
    }
    if (count && m % 720 == 0) for (int i = 0; i < N; i++) { double z[2] = {(m - cal[i]) / Qc, (m - pm[i]) / Q}; for (int k = 0; k < 2; k++) if (z[k] >= .9) { int p = (z[k] - .9) * 100; still[p > 19 ? 19 : p]++; } }
  }
  double D = (T - warm) / 1440.0, full = 2.0 * N * .01 * ((T - warm) / 720);
  printf("%4d cars  came by themselves %5.1f a day, %4.1f%% over 30 min (%4.1f%% over 60), %4.1f min on average, %.2f a day late | upkeep a day: ahead %4.1f, fell due %4.1f | bays busy %2.0f%% | repairs %.1f, third codes %.1f, tires %.1f, body %.1f, due %.1f a day | still to do by hundredth of the last tenth:",
         N, came / D, 100.0 * late / came, 100.0 * late60 / came, wait / came, late / D, ahead / D, due / D, 100 * busy / (B * (double)(T - warm)), n_of[REPAIR] / D, n_of[THIRD_CODE] / D, n_of[TIRE] / D, n_of[BODY] / D, n_of[DUE] / D);
  for (int p = 0; p < 12; p++) printf(" %.2f", still[p] / full);
  printf("\n"); return 0;
}

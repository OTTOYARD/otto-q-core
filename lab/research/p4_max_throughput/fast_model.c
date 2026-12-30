/* The core of fast_model.py: one depot, one ride-hail fleet, minute by minute. fast_model.py puts a line of
 * "enum { P_... }" for the inputs in front of this file, compiles it and explains what is copied from the engine. */
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum { OUT, HOME, WAIT_POST, PLUG, CHARGE, UNPLUG, WAIT_WASH, WASH, WAIT_BAY, BAY, READY, NSTATE };
enum { W_BATTERY, W_NIGHT, W_LULL, W_TIMER, W_FAULT, W_SENSOR, W_WASH, W_STALE, W_SURGE, W_BEFORE, W_FLAG, W_AHEAD };
enum { V_WHY, V_SOC_CALLED, V_CALLED, V_GATE, V_SOC_IN, V_ASKED_POST, V_PLUG, V_WASH_WAIT, V_BAY_WAIT, V_DONE, V_LEFT, V_SOC_OUT, V_CAR, V_AGAIN, NV };
enum { H_OUT, H_ASKED, H_MET, H_INSIDE, H_PARKED_OUT, H_WAITING, H_CHARGING, H_HELD, NH };
#define DAY 1440

typedef struct { uint64_t s[4]; } Rng;
static uint64_t rotl(uint64_t x, int k) { return (x << k) | (x >> (64 - k)); }
static uint64_t next(Rng *r) {
  uint64_t *s = r->s, out = rotl(s[1] * 5, 7) * 9, t = s[1] << 17;
  s[2] ^= s[0]; s[3] ^= s[1]; s[1] ^= s[2]; s[0] ^= s[3]; s[2] ^= t; s[3] = rotl(s[3], 45);
  return out;
}
static double U(Rng *r) { return (next(r) >> 11) * 0x1.0p-53; }
static void seed(Rng *r, uint64_t x) {
  for (int i = 0; i < 4; i++) {
    x += 0x9e3779b97f4a7c15ULL; uint64_t z = x;
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL; z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL; r->s[i] = z ^ (z >> 31);
  }
}

typedef struct { double key; int i; } Item;
static int by_key(const void *a, const void *b) {
  const Item *x = a, *y = b;
  return x->key < y->key ? -1 : x->key > y->key ? 1 : x->i - y->i;
}

typedef struct {
  const double *p, *table, *cap; const int *model;
  int n, posts, t; double *soc, *ends, *gate, *left, *washed, *work_end; uint8_t *st, *want_wash, *want_bay, *early;
  int *visit; double *visits; int nvisits, maxvisits, down; Rng rng; int hour; double guess; double *km, *ride_left, *rate; const double *slow, *warm; double used[25];
  double *strike, *late_min, *stands, *code_at;                             /* a delay on the way home: when it strikes, its minutes, until when the car stands; the minute of a third small trouble code */
  double stand_kw;                                                          /* what a car draws that stands in traffic in this hour's weather: cabin and computer */
} Sim;
#define P(x) (S->p[P_##x])

static double at_pct(const double *T, double soc) {
  if (soc <= 0) return T[0]; if (soc >= 100) return T[100];
  int k = (int)soc; return T[k] + (soc - k) * (T[k + 1] - T[k]);
}
static double minutes_in(const Sim *S, int i, double a, double b, int h) {       /* a charge that starts in hour h; the car may have to stay longer (post_min) */
  const double *T = S->table + 101 * S->model[i]; double m = (at_pct(T, b) - at_pct(T, a)) * S->slow[h]; if (m < 0) m = 0; return m < P(post_min) ? P(post_min) : m;
}
static double post_minutes(const Sim *S, int i, double a, double b) { return minutes_in(S, i, a, b, S->hour); }
static double minutes_at(const Sim *S, int i, double a, double b, double at) {   /* the same, for a charge that starts at another hour */
  int h = (6 + (int)(at / 60)) % 24; return minutes_in(S, i, a, b, h < 0 ? h + 24 : h);
}
static double pct_after(const Sim *S, int i, double minutes) {            /* the battery reached that many minutes from empty */
  const double *T = S->table + 101 * S->model[i]; int k = 0;
  while (k < 100 && T[k + 1] < minutes) k++;
  return k >= 100 ? 100.0 : k + (minutes - T[k]) / (T[k + 1] - T[k]);
}
static int count(const Sim *S, int a, int b) { int c = 0; for (int i = 0; i < S->n; i++) c += S->st[i] >= a && S->st[i] <= b; return c; }
static int posts_free(const Sim *S) { return S->posts - S->down - count(S, PLUG, UNPLUG); }

static double *visit(Sim *S, int i) { return S->visit[i] >= 0 ? S->visits + NV * S->visit[i] : NULL; }
static void open_visit(Sim *S, int i, int why, double called) {
  if (S->nvisits >= S->maxvisits) { S->visit[i] = -1; return; }
  double *v = S->visits + NV * S->nvisits; for (int k = 0; k < NV; k++) v[k] = -1;
  v[V_WHY] = why; v[V_SOC_CALLED] = S->soc[i]; v[V_CALLED] = called; v[V_CAR] = i; S->visit[i] = S->nvisits++;
}
/* Minutes from where this car is now to the gate, its rider dropped off first. OTTO-Q knows both: the car reports them. */
static double way_home(const Sim *S, int i) {
  double jam = (S->hour == 7 || S->hour == 8 || S->hour == 16 || S->hour == 17) ? 1.4 : 1.0, m = S->km[i] / P(home_kmh) * 60.0 * jam;
  return (m < 5 ? 5 : m) + (S->work_end[i] > S->t ? S->ride_left[i] : 0);
}
/* What a car keeps when it reaches the gate: the floor, or more, so that the longest delay on the way does not empty it. The line at which it may be
 * called moves up with it. */
static double keeps(const Sim *S, int i) { double r = 1 + P(delay_reserve_min) / 60 * S->stand_kw / S->cap[i] * 100; return P(delay_reserve_min) > 0 && r > P(floor) ? r : P(floor); }
static double line_at(const Sim *S, int i) { return P(call_at) + keeps(S, i) - P(floor); }
static void turn_home(Sim *S, int i, int why) {
  double drive;
  if (P(own_drive) > 0 && P(home_radius_km) > 0) {
    double way = way_home(S, i);
    S->st[i] = HOME; S->ends[i] = S->t + way; open_visit(S, i, why, S->t); S->soc[i] -= S->warm[S->hour]; if (S->soc[i] < 0) S->soc[i] = 0;
    if (P(late_trips) > 0 && U(&S->rng) < P(late_trips) * P(weather)) {                  /* nobody knows of it until it strikes, 30 to 90% of the way home */
      double u = U(&S->rng); u += (P(weather) - 1) * 0.12; if (u > 1) u = 1; S->strike[i] = S->t + way * (0.3 + 0.6 * U(&S->rng));
      S->late_min[i] = u < 0.65 ? 5 + u / 0.65 * 15 : u < 0.90 ? 20 + (u - 0.65) / 0.25 * 25 : 45 + (u - 0.90) / 0.10 * 45;
    }
    return;
  }
  if (P(home_radius_km) > 0) {
    double km = P(home_radius_km) * sqrt(U(&S->rng)), jam = (S->hour == 7 || S->hour == 8 || S->hour == 16 || S->hour == 17) ? 1.4 : 1.0;
    drive = km / P(home_kmh) * 60.0 * jam; if (drive < 5) drive = 5;
  } else { double u = U(&S->rng); drive = u < 0.5 ? 5 : u < 0.83 ? 10 : 15; }
  if (P(finish_ride_min) > 0 && U(&S->rng) < P(finish_ride_share)) drive += U(&S->rng) * P(finish_ride_min);
  S->st[i] = HOME; S->ends[i] = S->t + drive; open_visit(S, i, why, S->t);
}

/* When each post is next open to a new car: the sessions under way, then the cars waiting and driving in, each given the
 * first opening. This is the plan the appointment rule reads; it knows no owner. */
static void schedule(const Sim *S, double *plan, int np) {
  int j = 0; for (int k = 0; k < np; k++) plan[k] = S->t;
  for (int i = 0; i < S->n && j < np; i++) if (S->st[i] >= PLUG && S->st[i] <= UNPLUG) {
    double rest = S->ends[i] - S->t;
    if (S->st[i] == PLUG) rest += post_minutes(S, i, S->soc[i], P(target)) + P(plan_after);
    else if (S->st[i] == CHARGE) rest += P(plan_after);
    plan[j++] = S->t + (rest > 0 ? rest : 0);
  }
  Item line[4096]; int m = 0;
  for (int i = 0; i < S->n && m < 4096; i++) {
    if (S->st[i] == WAIT_POST) line[m++] = (Item){S->gate[i], i};
    else if (S->st[i] == HOME) line[m++] = (Item){S->ends[i], i};
    else if (S->st[i] == BAY && S->soc[i] < P(target) - 3) line[m++] = (Item){S->ends[i], i};
  }
  qsort(line, m, sizeof(Item), by_key);
  for (int k = 0; k < m; k++) {
    int b = 0; for (int q = 1; q < np; q++) if (plan[q] < plan[b]) b = q;
    double begin = plan[b] > line[k].key ? plan[b] : line[k].key; int i = line[k].i;
    plan[b] = begin + P(plan_before) + post_minutes(S, i, S->soc[i] > 2 ? S->soc[i] : 2, P(target)) + P(plan_after);
  }
}

/* Appointment timing: a car at the line keeps earning until a post is expected to be open when it gets there; a car that
 * would reach the gate at the floor is called whatever the posts are doing (must). Emptiest first, whoever owns it. */
static int call_to_plan(Sim *S, double *plan, int np, Item *who, int m, int why, int must, int most) {
  int called = 0;
  if (P(own_drive) > 0) {
    for (int k = 0; k < m && called < most; k++) {
      int i = who[k].i, b = 0; for (int q = 1; q < np; q++) if (plan[q] < plan[b]) b = q;
      if (!must && plan[b] > S->t + 90) break;                               /* nobody further down can be on time for it */
      double drive = way_home(S, i), burn = P(plan_burn_kw) * drive / 60 / S->cap[i] * 100, step = P(plan_burn_kw) * P(tick) / 60 / S->cap[i] * 100;
      int due = plan[b] <= S->t + drive + P(early_min);
      if (!due && !(must && S->soc[i] - burn - step <= keeps(S, i)) && most < m) continue;   /* a surplus car holds no opening */
      if (due || (must && S->soc[i] - burn - step <= keeps(S, i))) { turn_home(S, i, why); called++; }
      double begin = plan[b] > S->t + drive ? plan[b] : S->t + drive, left = S->soc[i] - burn;
      plan[b] = begin + P(plan_before) + post_minutes(S, i, left > 2 ? left : 2, P(target)) + P(plan_after);
    }
    return called;
  }
  for (int k = 0; k < m && called < most; k++) {
    int i = who[k].i, b = 0; for (int q = 1; q < np; q++) if (plan[q] < plan[b]) b = q;
    double burn = P(work_kw) * S->guess * 1.6 / 60 / S->cap[i] * 100, step = P(work_kw) * P(tick) / 60 / S->cap[i] * 100;
    int open = plan[b] <= S->t + S->guess;
    if (open || (must && S->soc[i] <= P(floor) + burn + step)) {
      double begin = plan[b] > S->t + S->guess ? plan[b] : S->t + S->guess, left = S->soc[i] - burn / 1.6;
      plan[b] = begin + P(plan_before) + post_minutes(S, i, left > 2 ? left : 2, P(target)) + P(plan_after);
      turn_home(S, i, why); called++;
    } else if (!must) break;
  }
  return called;
}

/* The look-ahead: every car out has a latest minute at which its charge can start (its battery, what the hours ahead will take
 * from it, its drive home). Give the posts to those charges from the last one backwards, each as late as it can be and still
 * leave room for the ones after it. A car whose turn has come is called even though its battery is not low yet, because if it
 * stayed out it would meet the rush; with no rush ahead nobody is called early. late[i] is that minute, or a huge number. */
static void look_ahead(const Sim *S, double *late, int np, const double *kw_ahead, Item *who) {
  double from[256], full = P(target); int m = 0, steps = (int)(P(look_ahead_h) * 6);
  if (np > 256) np = 256;
  for (int q = 0; q < np; q++) from[q] = 1e18;
  for (int i = 0; i < S->n; i++) { late[i] = 1e18; if (S->st[i] != OUT) continue;
    double drive = way_home(S, i), line = line_at(S, i) + P(plan_burn_kw) * drive / 60 / S->cap[i] * 100, kwh = (S->soc[i] - line) / 100 * S->cap[i]; int k = 0;
    while (kwh > 0 && k < steps) kwh -= kw_ahead[k++] / 6;
    if (k < steps) who[m++] = (Item){-(S->t + 10.0 * k + drive), i};
  }
  qsort(who, m, sizeof(Item), by_key);                                      /* the latest first */
  for (int k = 0; k < m; k++) {
    int i = who[k].i, b = 0; double by = -who[k].key; for (int q = 1; q < np; q++) if (from[q] > from[b]) b = q;
    double need = P(plan_before) + minutes_at(S, i, line_at(S, i), full, by) + P(plan_after), at = from[b] - need < by ? from[b] - need : by;
    if (at < by) {                                                          /* earlier than it must: fuller, so quicker */
      double spare = 0; for (int j = (int)((at - S->t) / 10); j < (int)((by - S->t) / 10) && j < steps; j++) if (j >= 0) spare += kw_ahead[j] / 6;
      double soc = line_at(S, i) + spare / S->cap[i] * 100; if (soc > S->soc[i]) soc = S->soc[i];
      need = P(plan_before) + minutes_at(S, i, soc, full, at > S->t ? at : S->t) + P(plan_after); at = from[b] - need < by ? from[b] - need : by;
    }
    late[i] = from[b] = at;
  }
}

/* the service bays (p4_bays.sql): an empty one comes before the charge and before a wash; upkeep ahead goes into one that nobody needs */
static int bays_free(const Sim *S) { return (int)P(service_bays) - count(S, BAY, BAY) - count(S, WAIT_BAY, WAIT_BAY); }
static double bay_minutes(Sim *S, int i) {
  if (S->want_bay[i] != 2) return P(service_min);
  if (P(repair_twice) <= 0) return P(repair_min);
  double m = P(repair_min) * (0.4 + 1.2 * U(&S->rng)); if (U(&S->rng) < P(repair_twice)) m += P(repair_min) * (0.4 + 1.2 * U(&S->rng));
  return m;
}
static void after_post(Sim *S, int i) {
  S->st[i] = S->want_bay[i] && (!S->want_wash[i] || (P(bay_first) > 0 && bays_free(S) > 0)) ? WAIT_BAY : S->want_wash[i] ? WAIT_WASH : READY; S->ends[i] = S->t;
}

int fast_run(const double *p, int n, int nmodels, const double *table, const double *cap_model, const int *model, const double *riders,
             const double *air, const double *slow, const double *warm, double *soc0, const int *st0, const double *left0, const double *washed0, double *visits, int maxvisits,
             double *hours, double *states, double *totals, double *line5, double *final) {
  (void)nmodels;
  double *cap = malloc(n * 8), *ends = calloc(n, 8), *gate = calloc(n, 8), *left = malloc(n * 8), *washed = malloc(n * 8), *work_end = calloc(n, 8);
  double *km = malloc(n * 8), *ride_left = calloc(n, 8), *wash_at = malloc(n * 8), *speed = calloc(n, 8), *active = calloc(n, 8), *scalar = malloc(n * 8), *noise = malloc(n * 8), *plan = malloc(1024 * 8), *began = calloc(n, 8), *cut = calloc(n, 8), *rate = malloc(n * 8), *late = malloc(n * 8);
  uint8_t *flag = calloc(n, 1), *st = malloc(n), *ww = calloc(n, 1), *wb = calloc(n, 1), *early = calloc(n, 1); int *vi = malloc(n * 4), *group = malloc(n * 4), *till = calloc((int)p[P_posts] + 1, 4);
  Item *who = malloc(n * sizeof(Item)); double *strike = malloc(n * 8), *late_min = calloc(n, 8), *stands = calloc(n, 8), *code_at = malloc(n * 8);
  for (int i = 0; i < n; i++) { strike[i] = 1e18; code_at[i] = -1; }
  Sim sim = {.p = p, .table = table, .cap = cap, .model = model, .n = n, .soc = soc0, .ends = ends, .gate = gate, .left = left, .washed = washed,
             .work_end = work_end, .st = st, .want_wash = ww, .want_bay = wb, .early = early, .visit = vi, .visits = visits, .maxvisits = maxvisits, .km = km, .ride_left = ride_left, .rate = rate, .slow = slow, .warm = warm, .hour = 6,
             .strike = strike, .late_min = late_min, .stands = stands, .code_at = code_at}, *S = &sim;
  seed(&S->rng, (uint64_t)P(seed) * 7919 + 17);
  S->posts = (int)P(posts); double *soc = soc0; int tick = (int)P(tick), days = (int)P(days), total = days * DAY - (int)P(stop_min), m0 = days * DAY - DAY;
  double full = P(busy_target) > 0 && P(busy_target) < P(target) ? P(busy_target) : P(target);
  double riders_sum = 0; for (int h = 0; h < 24; h++) riders_sum += riders[24 * days + h];      /* the row after the last day: the midweek day the miles are measured on */
  double mph_work = P(miles_a_day) / (P(peak) * riders_sum); int wash_days = (int)(P(wash_every_days) + 0.5); if (wash_days < 1) wash_days = 1;
  S->guess = P(home_radius_km) > 0 ? P(home_radius_km) * 0.667 / P(home_kmh) * 60 + P(finish_ride_share) * P(finish_ride_min) / 2 : 7.0;
  if (S->guess < 5) S->guess = 5;
  for (int i = 0; i < n; i++) {
    cap[i] = cap_model[model[i]]; st[i] = (uint8_t)st0[i]; left[i] = left0[i]; washed[i] = washed0[i]; vi[i] = -1; group[i] = (int)(U(&S->rng) * wash_days);
    double g = sqrt(-2 * log(U(&S->rng) + 1e-300)) * cos(6.283185307 * U(&S->rng)); scalar[i] = 1.02 + 0.05 * g;
    if (scalar[i] < 0.85) scalar[i] = 0.85; if (scalar[i] > 1.2) scalar[i] = 1.2; noise[i] = 1; rate[i] = 1;
    km[i] = P(home_radius_km) * sqrt(U(&S->rng));
    wash_at[i] = P(wash_every_days) * DAY * (P(wash_spread) > 0 ? 2.0 / 3 + 2.0 / 3 * U(&S->rng) : 1);   /* each car's own interval: 48 to 96 hours when the mean is 72 */
    if (st[i] == HOME) { ends[i] = 10; open_visit(S, i, W_BEFORE, -5); }
    if (st[i] == CHARGE) ends[i] = post_minutes(S, i, soc[i], P(target));
    if (st[i] == WASH) { ends[i] = P(wash_min) / 2; ww[i] = 1; } if (st[i] == WAIT_WASH) ww[i] = 1; if (st[i] == BAY) { ends[i] = P(repair_min) / 2; wb[i] = 1; }
  }
  double busy = 0, miles = 0, kwh = 0, held = 0, upkeep = 0; int most_inside = 0, line_max = 0; double sessions = 0, soc_out = 0;
  int usual = 0, trip = m0 + (((int)P(trip_hour) - 6 + 24) % 24) * 60;       /* posts out of order as on any day; the minute a transformer fails */

  for (int t = 0; t < total; t++) {
    S->t = t; int hour = S->hour = (6 + t / 60) % 24, measured = t >= m0, night = hour >= 22 || hour < 6;
    double f = P(peak) * riders[24 * (t / DAY) + hour]; if (f < 0.005) f = 0.005; if (f > P(peak)) f = P(peak); int asked = (int)(n * f);
    if (P(repair_h) > 0) {                                                   /* a post fails and stays out for its repair: bad stretches last */
      if (U(&S->rng) < P(posts_down) / (P(repair_h) * 60)) for (int q = 0; q < S->posts; q++) if (till[q] <= t) { till[q] = t + (int)(-P(repair_h) * 60 * log(U(&S->rng) + 1e-300)); break; }
      usual = 0; for (int q = 0; q < S->posts; q++) usual += till[q] > t;
    } else if (t % 60 == 0) usual = (int)P(posts_down) + (U(&S->rng) < P(posts_down) - (int)P(posts_down));
    S->down = usual;
    int c[NSTATE] = {0}; for (int i = 0; i < n; i++) c[st[i]]++;
    if (P(trip_posts) > 0 && t >= trip && t < trip + P(trip_hours) * 60) {   /* a transformer is out: its posts stop, and the cars on them go back to the line */
      S->down += (int)P(trip_posts); if (S->down > S->posts) S->down = S->posts;
      if (t == trip) for (int k = (int)(P(trip_posts) * c[CHARGE] / S->posts + 0.5); k > 0; ) {
        int i = (int)(U(&S->rng) * n), any = 0; for (int j = 0; j < n; j++) any += st[j] == CHARGE && ends[j] > t && !early[j]; if (!any) break;
        if (st[i] == CHARGE && ends[i] > t && !early[i]) { early[i] = 2; ends[i] = t; k--; }
      }
    }
    double cabin = fabs(air[hour] - 22) - 5; cabin = 0.5 + 0.15 * P(cabin) * (cabin > 0 ? cabin : 0); if (cabin > 5) cabin = 5;
    double cold = 1 + (air[hour] < 5 ? 0.02 * (5 - air[hour]) : 0) + (air[hour] > 35 ? 0.015 * (air[hour] - 35) : 0);   /* the battery gives less in the cold and the heat */
    S->stand_kw = (cabin + P(accessory_kw)) * cold;

    /* the road */
    if (P(road_flat) > 0) {
      for (int i = 0; i < n; i++) if (st[i] <= HOME) {
        if (t % 5 == 0 || speed[i] == 0) { speed[i] = 8 + 28 * U(&S->rng); active[i] = 0.40 + 0.45 * U(&S->rng); }
        double kw = ((0.28 * speed[i] / 1.609 + 0.0002 * speed[i] * speed[i]) * active[i] * P(traction) + cabin + P(accessory_kw)) * scalar[i] * cold;
        soc[i] -= kw / 60 / cap[i] * 100; if (soc[i] < 0) soc[i] = 0;
        if (measured) { kwh += kw / 60; miles += speed[i] * active[i] * 0.621371 / 60; }
      }
    } else {
      int busy_cars = 0, free_cars = 0; for (int i = 0; i < n; i++) if (st[i] == OUT) { if (work_end[i] > t) busy_cars++; else who[free_cars++].i = i; }
      int need = (asked < c[OUT] ? asked : c[OUT]) - busy_cars;
      for (; need > 0 && free_cars > 0; need--) {                            /* a rider's call goes to any free car */
        int k = (int)(U(&S->rng) * free_cars), i = who[k].i; who[k] = who[--free_cars];
        double u = U(&S->rng); work_end[i] = t + 10 - (P(work_block_min) - 10) * log(u + 1e-300); km[i] = P(home_radius_km) * sqrt(U(&S->rng));
      }
      double drive_kw = P(kwh_mile) * P(traction) * mph_work;
      for (int i = 0; i < n; i++) if (st[i] <= HOME) {
        if (t % 5 == 0) noise[i] = 0.8 + 0.4 * U(&S->rng);
        if ((t + i) % 10 == 0) ride_left[i] = U(&S->rng) < P(rider_aboard) ? P(finish_ride_min) * U(&S->rng) : ride_left[i] > 10 ? ride_left[i] - 10 : 0;
        if (st[i] == HOME && t >= strike[i]) { ends[i] += late_min[i]; stands[i] = t + late_min[i]; strike[i] = 1e18; }      /* OTTO-Q plans with the new time from now on */
        int on = st[i] == HOME || work_end[i] > t; double drives = st[i] == HOME && t < stands[i] ? 0 : drive_kw * noise[i];
        double kw = on ? (drives + cabin + P(accessory_kw)) * scalar[i] * cold : P(standby_kw) < 0 ? (cabin + P(accessory_kw)) * scalar[i] * cold : P(standby_kw);
        soc[i] -= kw / 60 / cap[i] * 100; if (soc[i] < 0) soc[i] = 0;
        if (measured) { kwh += kw / 60; if (on && drives > 0) miles += mph_work * noise[i] / 60; }
      }
    }
    if (measured) {
      int inside = n - c[OUT] - c[HOME]; if (inside > most_inside) most_inside = inside;
      double *h = hours + NH * hour; h[H_OUT] += c[OUT] / 60.0; h[H_ASKED] += asked / 60.0; h[H_MET] += (asked < c[OUT] ? asked : c[OUT]) / 60.0;
      h[H_INSIDE] += inside / 60.0; h[H_PARKED_OUT] += (c[OUT] > asked ? c[OUT] - asked : 0) / 60.0; h[H_WAITING] += c[WAIT_POST] / 60.0;
      h[H_CHARGING] += c[CHARGE] / 60.0; h[H_HELD] += (c[PLUG] + c[UNPLUG]) / 60.0;
      for (int k = 0; k < NSTATE; k++) states[k] += c[k]; busy += c[CHARGE]; held += c[PLUG] + c[UNPLUG]; if (c[WAIT_POST] > line_max) line_max = c[WAIT_POST];
    }
    if (line5 && t % 5 == 0) { double *q = line5 + 6 * (t / 5); q[0] = c[OUT]; q[1] = c[HOME]; q[2] = c[WAIT_POST]; q[3] = c[PLUG] + c[CHARGE] + c[UNPLUG]; q[4] = asked; q[5] = c[READY]; }

    /* cars reach the gate, and steps that end */
    for (int i = 0; i < n; i++) if (ends[i] <= t) {
      double *v;
      switch (st[i]) {
        case HOME: {
          double last = gate[i]; gate[i] = t; int why = -1; v = visit(S, i); if (v) { v[V_GATE] = t; v[V_SOC_IN] = soc[i]; why = (int)v[V_WHY]; }
          { int line = count(S, WAIT_WASH, WAIT_WASH); double since = t - washed[i];
            ww[i] = P(wash_spread) > 0 ? since >= wash_at[i] || (since >= 0.83 * wash_at[i] && line < 9) : since >= P(wash_every_days) * DAY - 720; }
          if (P(repeat_washes) > 0 && why == W_WASH) ww[i] = 1;
          if (flag[i] == 2) { ww[i] = 1; flag[i] = 0; }
          wb[i] = why == W_FAULT || code_at[i] >= 0 ? 2 : U(&S->rng) < (P(bay_a_day) - P(fault_trips) - P(code_trips)) * (t - last) / DAY;     /* what is due grows with the time since the last visit, not with the visits */
          code_at[i] = -1; strike[i] = 1e18;
          if (wb[i] && P(bay_first) > 0 && bays_free(S) > 0) { st[i] = BAY; ends[i] = t + bay_minutes(S, i); if (v) v[V_BAY_WAIT] = 0; break; }
          if (soc[i] < P(target) - 3 || flag[i]) { st[i] = WAIT_POST; ends[i] = t; if (v) v[V_ASKED_POST] = t; } else after_post(S, i);
          break; }
        case PLUG: {
          st[i] = CHARGE; began[i] = t; rate[i] = slow[hour]; double m = post_minutes(S, i, soc[i], P(target)) * (0.97 + 0.06 * U(&S->rng));
          if (U(&S->rng) < P(session_fault)) { early[i] = 2; m *= U(&S->rng); }
          if (flag[i]) { if (m < P(deep_clean_min)) m = P(deep_clean_min); flag[i] = 0; }   /* the post's arm cleans the cabin while the car charges */
          ends[i] = t + ceil(m / tick) * tick; break; }
        case CHARGE:
          if (early[i] == 2) {                                               /* the session failed: the car goes back to the line, first */
            soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], soc[i]) + (t - began[i]) / rate[i]); if (soc[i] > P(target)) soc[i] = P(target);
            st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
          }
          if (early[i]) early[i] = 0; else soc[i] = P(target);
          if (measured) { sessions++; soc_out += soc[i]; }
          v = visit(S, i); if (v) v[V_SOC_OUT] = soc[i];
          st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
        case UNPLUG: if (early[i] == 2) { early[i] = 0; st[i] = WAIT_POST; ends[i] = cut[i] = t; } else after_post(S, i); break;
        case WASH: washed[i] = t; ww[i] = 0; st[i] = soc[i] < full - 3 || flag[i] ? WAIT_POST : wb[i] ? WAIT_BAY : READY; ends[i] = t;
          v = visit(S, i); if (v && v[V_PLUG] < 0 && v[V_ASKED_POST] >= 0) v[V_ASKED_POST] += P(wash_min); break;       /* minutes in a wash bay are no wait for a post */
        case BAY: wb[i] = 0; st[i] = soc[i] < full - 3 || flag[i] ? WAIT_POST : ww[i] ? WAIT_WASH : READY; ends[i] = t;
          v = visit(S, i); if (v && st[i] == WAIT_POST && v[V_PLUG] < 0) v[V_ASKED_POST] = t; break;
        default: break;
      }
    }
    for (int i = 0; i < n; i++) if (st[i] == READY && ends[i] == t) { double *v = visit(S, i); if (v && v[V_DONE] < 0) v[V_DONE] = t; }

    if (t % tick == 0) {
      int m = 0, k; for (int i = 0; i < n; i++) if (st[i] == WAIT_POST) {
        double w = t - gate[i], c = post_minutes(S, i, soc[i], P(target)); if (c < 1) c = 1;
        who[m++] = (Item){P(wait_floor_min) <= 0 ? gate[i] : w >= P(wait_floor_min) ? -1e6 - w : -(w + c) / c, i};
      }
      if (m && P(busy_target) > 0 && t % 5 == 0) for (int i = 0; i < n; i++) if (st[i] == CHARGE && !early[i]) {
        double rest = post_minutes(S, i, P(busy_target), P(target));
        if (ends[i] - rest <= t && t < ends[i]) { soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], P(target)) - (ends[i] - t) / rate[i]); ends[i] = t; early[i] = 1; }
      }
      /* posts: the engine's own line (0642): a wait of 90 minutes first, then the wait against the minutes of charge, no owner before another */
      qsort(who, m, sizeof(Item), by_key); int open = posts_free(S);
      for (k = 0; k < m && k < open; k++) {
        int i = who[k].i; st[i] = PLUG; ends[i] = t + P(before_charge); double *v = visit(S, i); if (v && v[V_PLUG] < 0) v[V_PLUG] = t; else if (v && cut[i] > 0 && t - cut[i] > v[V_AGAIN]) v[V_AGAIN] = t - cut[i]; cut[i] = 0;
      }
      /* wash bays: cars that are charged first, then a car still in the line for a post, if it is due a wash */
      m = 0; for (int i = 0; i < n; i++) if (st[i] == WAIT_WASH) who[m++] = (Item){ends[i], i};
      qsort(who, m, sizeof(Item), by_key);
      if (P(wash_while_waiting) > 0) { int a = m; for (int i = 0; i < n; i++) if (st[i] == WAIT_POST && ww[i]) who[m++] = (Item){gate[i], i}; qsort(who + a, m - a, sizeof(Item), by_key); }
      open = (int)P(wash_bays) - count(S, WASH, WASH);
      for (k = 0; k < m && k < open; k++) {
        int i = who[k].i; double *v = visit(S, i); if (v && st[i] == WAIT_WASH) v[V_WASH_WAIT] = t - ends[i]; else if (v) v[V_WASH_WAIT] = 0;
        st[i] = WASH; ends[i] = t + P(wash_min);
      }
      m = 0; for (int i = 0; i < n; i++) if (st[i] == WAIT_BAY) who[m++] = (Item){ends[i], i};
      qsort(who, m, sizeof(Item), by_key); open = (int)P(service_bays) - count(S, BAY, BAY);
      for (k = 0; k < m && k < open; k++) { int i = who[k].i; double *v = visit(S, i); if (v) v[V_BAY_WAIT] = t - ends[i]; st[i] = BAY; ends[i] = t + bay_minutes(S, i); }
      /* upkeep ahead: a finished car takes an empty bay when no car waits for one, none drives home for a repair, and riders have their cars */
      upkeep += P(upkeep_a_day) * n * tick / DAY;
      if (upkeep >= 1 && bays_free(S) > 0 && count(S, OUT, OUT) >= asked) {
        m = 0; for (int i = 0; i < n; i++) { if (st[i] == READY) who[m++].i = i; else if (st[i] == HOME && visit(S, i) && (int)visit(S, i)[V_WHY] == W_FAULT) { m = 0; break; } }
        if (m) { int i = who[(int)(U(&S->rng) * m)].i; st[i] = BAY; ends[i] = t + P(upkeep_min); upkeep -= 1; }
      }

      /* who comes home */
      int np = S->posts - S->down; if (np < 1) np = 1;
      if (P(timing_appointment) > 0) schedule(S, plan, np);
      m = 0;
      if (P(own_drive) > 0) for (int i = 0; i < n; i++) {                    /* a car farther out may be called that much earlier; least time to spare first */
        if (st[i] != OUT || soc[i] > line_at(S, i) + 15) continue;
        double drive = way_home(S, i);
        if (soc[i] <= line_at(S, i) + P(plan_burn_kw) * drive / 60 / cap[i] * 100) who[m++] = (Item){(soc[i] - keeps(S, i)) / 100 * cap[i] / P(plan_burn_kw) * 60 - drive, i};
      } else for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= P(call_at)) who[m++] = (Item){soc[i], i};
      if (m) { qsort(who, m, sizeof(Item), by_key); if (P(timing_appointment) > 0) call_to_plan(S, plan, np, who, m, W_BATTERY, 1, m); else for (k = 0; k < m; k++) turn_home(S, who[k].i, W_BATTERY); }
      if (P(look_ahead_h) > 0 && P(timing_appointment) > 0 && t % 5 == 0) {
        double kw_ahead[256]; int steps = (int)(P(look_ahead_h) * 6), room_all = (int)(P(stalls) + P(posts) + P(wash_bays) + P(service_bays)); if (steps > 255) steps = 255;
        for (int k = 0; k < steps; k++) {                                    /* what a car out will draw in each ten minutes ahead, on average */
          int at = t + 10 * k, h = (6 + at / 60) % 24, d = at / DAY < days ? at / DAY : days - 1; double g = P(peak) * riders[24 * d + h]; if (g > P(peak)) g = P(peak);
          double go = g * n, out = go > n - room_all ? go : n - room_all, w = out > 0 ? go / out : 1, cb = fabs(air[h] - 22) - 5; cb = 0.5 + 0.15 * P(cabin) * (cb > 0 ? cb : 0); if (cb > 5) cb = 5;
          double cd = 1 + (air[h] < 5 ? 0.02 * (5 - air[h]) : 0) + (air[h] > 35 ? 0.015 * (air[h] - 35) : 0);
          kw_ahead[k] = w * (P(kwh_mile) * P(traction) * mph_work + cb + P(accessory_kw)) * 1.02 * cd + (1 - w) * (P(standby_kw) < 0 ? (cb + P(accessory_kw)) * cd : P(standby_kw));
        }
        int hold = np - (int)P(ahead_spare_posts); if (hold < 1) hold = 1; look_ahead(S, late, hold, kw_ahead, who);
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= P(ahead_max_battery) && late[i] <= t + way_home(S, i) + P(ahead_slack_min)) who[m++] = (Item){late[i], i};
        if (m) { qsort(who, m, sizeof(Item), by_key); call_to_plan(S, plan, np, who, m, W_AHEAD, 0, m); }
      }
      if (P(timer_h) > 0 && P(timing_appointment) > 0) {                     /* a daily check-in waits for an open post too */
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && t - left[i] >= P(timer_h) * 60) who[m++] = (Item){left[i], i};
        if (m) { qsort(who, m, sizeof(Item), by_key); call_to_plan(S, plan, np, who, m, W_TIMER, 0, m); }
      }
      double share = (double)tick / DAY; int free = posts_free(S), inbound = count(S, HOME, HOME);
      for (int i = 0; i < n; i++) if (st[i] == OUT) {
        if (P(timer_h) > 0 && t - left[i] >= (P(timer_h) + (P(timing_appointment) > 0 ? P(timer_slack_h) : 0)) * 60) turn_home(S, i, W_TIMER);
        else if (U(&S->rng) < P(fault_trips) * share) turn_home(S, i, W_FAULT);
        else if (P(code_trips) > 0 && code_at[i] < 0 && U(&S->rng) < P(code_trips) * share) code_at[i] = t;
        else if (P(flag_trips) > 0 && U(&S->rng) < P(flag_trips) * share) { flag[i] = U(&S->rng) < 0.7 ? 1 : 2; turn_home(S, i, W_FLAG); }
        else if (P(stale_trips) > 0 && t - left[i] >= 75 && t - left[i] < 75 + tick && U(&S->rng) < P(stale_trips)) turn_home(S, i, W_STALE);
        else if (inbound + 1 <= 2 * free && U(&S->rng) < P(sensor_trips) * share) { turn_home(S, i, W_SENSOR); inbound++; }
        else if (P(wash_trip) > 0 && (hour >= 21 || hour < 7) && inbound + 1 <= 2 * free && group[i] == ((t + 360 + 420) / DAY) % wash_days
                 && (P(repeat_washes) > 0 || t - washed[i] > DAY)) { turn_home(S, i, W_WASH); inbound++; }
      }
      /* a third small trouble code: the car that has it longest comes home when a bay is open that no car on its way home needs, or when it has waited long enough */
      if (P(code_trips) > 0) {
        int old = -1, coming = 0; for (int i = 0; i < n; i++) { if (st[i] == OUT && code_at[i] >= 0 && (old < 0 || code_at[i] < code_at[old])) old = i;
          if (st[i] == HOME && visit(S, i) && (int)visit(S, i)[V_WHY] == W_FAULT) coming++; }
        if (old >= 0 && (bays_free(S) - coming > 0 || t - code_at[old] >= P(code_wait_min))) turn_home(S, old, W_FAULT);
      }
      if (P(surge_pct) > 0 && t == m0 + (((int)P(surge_hour) - 6 + 24) % 24) * 60) {
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT) who[m++] = (Item){P(surge_empty) > 0 ? U(&S->rng) : soc[i], i};
        qsort(who, m, sizeof(Item), by_key); int want = (int)(n * P(surge_pct) / 100 + 0.5);
        for (k = 0; k < m && k < want; k++) { int i = who[k].i; if (P(surge_empty) > 0 && soc[i] > P(call_at)) soc[i] = P(call_at); turn_home(S, i, W_SURGE); }
      }
    }

    /* the dispatcher, every five minutes */
    if (t % 5 == 0) {
      int out = count(S, OUT, OUT), home = count(S, HOME, HOME), counted = out + (P(count_homebound) > 0 ? home : 0), inside = n - out - home, m = 0;
      int room_all = (int)(P(stalls) + P(posts) + P(wash_bays) + P(service_bays)), want = asked - counted;
      if (P(yard_legal) > 0 && inside + home - room_all > want) want = inside + home - room_all;
      if (want > 0) {                                                        /* riders need cars, or the yard is full: ready cars go out */
        for (int i = 0; i < n; i++) if (st[i] == READY) who[m++] = (Item){-soc[i], i};
        qsort(who, m, sizeof(Item), by_key); int cap5 = (int)P(release_per_5min);
        for (int k = 0; k < m && k < want && k < cap5; k++) {
          int i = who[k].i; st[i] = OUT; left[i] = t; work_end[i] = 0; km[i] = P(home_radius_km) * sqrt(U(&S->rng)); double *v = visit(S, i); if (v) v[V_LEFT] = t; S->visit[i] = -1;
        }
      } else if (((P(night_surplus) > 0 && night) || P(lull) > 0) && counted - asked - 2 > 0) {
        double top = night ? P(surplus_max_battery) : P(lull_max_battery); int parked = count(S, READY, READY) + count(S, WAIT_POST, WAIT_POST) + count(S, WAIT_WASH, WAIT_WASH) + count(S, WAIT_BAY, WAIT_BAY);
        for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= top) who[m++] = (Item){soc[i], i};
        qsort(who, m, sizeof(Item), by_key); int extra = counted - asked - 2, why = night ? W_NIGHT : W_LULL, room;
        if (P(timing_appointment) <= 0) {                                    /* the engine books a post free now, else a stall, else the car stays out */
          room = posts_free(S) - home; if (room < 0) room = 0; int stalls = (int)P(stalls) - parked; if (stalls > 0) room += stalls;
          if (extra > room) extra = room; if (extra > P(surplus_per_5min)) extra = (int)P(surplus_per_5min);
          for (int k = 0; k < m && k < extra; k++) turn_home(S, who[k].i, why);
        } else {
          room = room_all - inside - home; if (P(night_swap) > 0) room += count(S, READY, READY);   /* a finished car goes out and makes room */
          if (extra > room) extra = room; int np = S->posts - S->down; if (np < 1) np = 1; if (t % tick) schedule(S, plan, np);
          if (extra > 0) call_to_plan(S, plan, np, who, m, why, 0, extra);                       /* the openings the calls above left: a car low on battery, called or not, keeps its own */
        }
      }
    }
  }
  totals[0] = miles; totals[1] = kwh; totals[2] = busy; totals[3] = held; totals[4] = most_inside; totals[5] = line_max; totals[6] = sessions; totals[7] = soc_out;
  if (final) for (int i = 0; i < n; i++) {
    double *q = final + 5 * i; q[0] = st[i]; q[1] = st[i] == CHARGE ? pct_after(S, i, at_pct(table + 101 * model[i], P(target)) - (ends[i] - total) / rate[i]) : soc[i];
    q[2] = total - left[i]; q[3] = (total - washed[i]) / wash_at[i]; q[4] = st[i] == HOME ? ends[i] - total : 0;
  }
  int nv = S->nvisits;
  free(cap); free(ends); free(gate); free(left); free(washed); free(work_end); free(speed); free(active); free(scalar); free(noise); free(plan); free(began); free(cut); free(till); free(rate); free(late); free(st); free(ww); free(wb); free(early); free(vi); free(group); free(who); free(km); free(ride_left); free(wash_at); free(flag); free(strike); free(late_min); free(stands); free(code_at);
  return nv;
}

/* The core of fast_model.py: one depot, one ride-hail fleet, minute by minute. fast_model.py puts a line of
 * "enum { P_... }" for the inputs in front of this file, compiles it and explains what is copied from the engine. */
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum { OUT, HOME, WAIT_POST, PLUG, CHARGE, UNPLUG, WAIT_WASH, WASH, WAIT_BAY, BAY, READY, NSTATE };
enum { W_BATTERY, W_NIGHT, W_LULL, W_TIMER, W_FAULT, W_SENSOR, W_WASH, W_STALE, W_SURGE, W_BEFORE };
enum { V_WHY, V_SOC_CALLED, V_CALLED, V_GATE, V_SOC_IN, V_ASKED_POST, V_PLUG, V_WASH_WAIT, V_BAY_WAIT, V_DONE, V_LEFT, V_SOC_OUT, V_CAR, NV };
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
  int *visit; double *visits; int nvisits, maxvisits, down; Rng rng; int hour; double guess;
} Sim;
#define P(x) (S->p[P_##x])

static double at_pct(const double *T, double soc) {
  if (soc <= 0) return T[0]; if (soc >= 100) return T[100];
  int k = (int)soc; return T[k] + (soc - k) * (T[k + 1] - T[k]);
}
static double post_minutes(const Sim *S, int i, double a, double b) {
  const double *T = S->table + 101 * S->model[i]; double m = at_pct(T, b) - at_pct(T, a); return m > 0 ? m : 0;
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
static void turn_home(Sim *S, int i, int why) {
  double drive;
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
    if (S->st[i] == PLUG) rest += post_minutes(S, i, S->soc[i], P(target)) + P(after_charge);
    else if (S->st[i] == CHARGE) rest += P(after_charge);
    plan[j++] = S->t + (rest > 0 ? rest : 0);
  }
  Item line[4096]; int m = 0;
  for (int i = 0; i < S->n && m < 4096; i++) {
    if (S->st[i] == WAIT_POST) line[m++] = (Item){S->gate[i], i};
    else if (S->st[i] == HOME) line[m++] = (Item){S->ends[i], i};
  }
  qsort(line, m, sizeof(Item), by_key);
  for (int k = 0; k < m; k++) {
    int b = 0; for (int q = 1; q < np; q++) if (plan[q] < plan[b]) b = q;
    double begin = plan[b] > line[k].key ? plan[b] : line[k].key; int i = line[k].i;
    plan[b] = begin + P(before_charge) + post_minutes(S, i, S->soc[i] > 2 ? S->soc[i] : 2, P(target)) + P(after_charge);
  }
}

/* Appointment timing: a car at the line keeps earning until a post is expected to be open when it gets there; a car that
 * would reach the gate at the floor is called whatever the posts are doing (must). Emptiest first, whoever owns it. */
static int call_to_plan(Sim *S, double *plan, int np, Item *who, int m, int why, int must, int most) {
  int called = 0;
  for (int k = 0; k < m && called < most; k++) {
    int i = who[k].i, b = 0; for (int q = 1; q < np; q++) if (plan[q] < plan[b]) b = q;
    double burn = P(work_kw) * S->guess * 1.6 / 60 / S->cap[i] * 100, step = P(work_kw) * P(tick) / 60 / S->cap[i] * 100;
    int open = plan[b] <= S->t + S->guess;
    if (open || (must && S->soc[i] <= P(floor) + burn + step)) {
      double begin = plan[b] > S->t + S->guess ? plan[b] : S->t + S->guess, left = S->soc[i] - burn / 1.6;
      plan[b] = begin + P(before_charge) + post_minutes(S, i, left > 2 ? left : 2, P(target)) + P(after_charge);
      turn_home(S, i, why); called++;
    } else if (!must) break;
  }
  return called;
}

static void after_post(Sim *S, int i) { S->st[i] = S->want_wash[i] ? WAIT_WASH : S->want_bay[i] ? WAIT_BAY : READY; S->ends[i] = S->t; }

int fast_run(const double *p, int n, int nmodels, const double *table, const double *cap_model, const int *model, const double *riders,
             const double *air, double *soc0, const int *st0, const double *left0, const double *washed0, double *visits, int maxvisits,
             double *hours, double *states, double *totals, double *line5) {
  (void)nmodels;
  double *cap = malloc(n * 8), *ends = calloc(n, 8), *gate = calloc(n, 8), *left = malloc(n * 8), *washed = malloc(n * 8), *work_end = calloc(n, 8);
  double *speed = calloc(n, 8), *active = calloc(n, 8), *scalar = malloc(n * 8), *noise = malloc(n * 8), *plan = malloc(1024 * 8), *began = calloc(n, 8);
  uint8_t *st = malloc(n), *ww = calloc(n, 1), *wb = calloc(n, 1), *early = calloc(n, 1); int *vi = malloc(n * 4), *group = malloc(n * 4);
  Item *who = malloc(n * sizeof(Item));
  Sim sim = {.p = p, .table = table, .cap = cap, .model = model, .n = n, .soc = soc0, .ends = ends, .gate = gate, .left = left, .washed = washed,
             .work_end = work_end, .st = st, .want_wash = ww, .want_bay = wb, .early = early, .visit = vi, .visits = visits, .maxvisits = maxvisits}, *S = &sim;
  seed(&S->rng, (uint64_t)P(seed) * 7919 + 17);
  S->posts = (int)P(posts); double *soc = soc0; int tick = (int)P(tick), days = (int)P(days), total = days * DAY, m0 = total - DAY;
  double full = P(busy_target) > 0 && P(busy_target) < P(target) ? P(busy_target) : P(target);
  double riders_sum = 0; for (int h = 0; h < 24; h++) riders_sum += riders[h];
  double mph_work = P(miles_a_day) / (P(peak) * riders_sum); int wash_days = (int)(P(wash_every_days) + 0.5); if (wash_days < 1) wash_days = 1;
  S->guess = P(home_radius_km) > 0 ? P(home_radius_km) * 0.667 / P(home_kmh) * 60 + P(finish_ride_share) * P(finish_ride_min) / 2 : 7.0;
  if (S->guess < 5) S->guess = 5;
  for (int i = 0; i < n; i++) {
    cap[i] = cap_model[model[i]]; st[i] = (uint8_t)st0[i]; left[i] = left0[i]; washed[i] = washed0[i]; vi[i] = -1; group[i] = (int)(U(&S->rng) * wash_days);
    double g = sqrt(-2 * log(U(&S->rng) + 1e-300)) * cos(6.283185307 * U(&S->rng)); scalar[i] = 1.02 + 0.05 * g;
    if (scalar[i] < 0.85) scalar[i] = 0.85; if (scalar[i] > 1.2) scalar[i] = 1.2; noise[i] = 1;
    if (st[i] == HOME) { ends[i] = 10; open_visit(S, i, W_BEFORE, -5); }
    if (st[i] == CHARGE) ends[i] = post_minutes(S, i, soc[i], P(target));
    if (st[i] == WASH) { ends[i] = P(wash_min) / 2; ww[i] = 1; } if (st[i] == WAIT_WASH) ww[i] = 1; if (st[i] == BAY) { ends[i] = P(service_min) / 2; wb[i] = 1; }
  }
  double busy = 0, miles = 0, kwh = 0, held = 0; int most_inside = 0, line_max = 0; double sessions = 0, soc_out = 0;

  for (int t = 0; t < total; t++) {
    S->t = t; int hour = S->hour = (6 + t / 60) % 24, measured = t >= m0, night = hour >= 22 || hour < 6;
    double f = P(peak) * riders[hour]; if (f < 0.005) f = 0.005; if (f > P(peak)) f = P(peak); int asked = (int)(n * f);
    if (t % 60 == 0) S->down = (int)P(posts_down) + (U(&S->rng) < P(posts_down) - (int)P(posts_down));
    int c[NSTATE] = {0}; for (int i = 0; i < n; i++) c[st[i]]++;
    double cabin = fabs(air[hour] - 22) - 5; cabin = 0.5 + 0.15 * (cabin > 0 ? cabin : 0);

    /* the road */
    if (P(road_flat) > 0) {
      for (int i = 0; i < n; i++) if (st[i] <= HOME) {
        if (t % 5 == 0 || speed[i] == 0) { speed[i] = 8 + 28 * U(&S->rng); active[i] = 0.40 + 0.45 * U(&S->rng); }
        double kw = ((0.28 * speed[i] / 1.609 + 0.0002 * speed[i] * speed[i]) * active[i] * P(traction) + cabin + P(accessory_kw)) * scalar[i];
        soc[i] -= kw / 60 / cap[i] * 100; if (soc[i] < 0) soc[i] = 0;
        if (measured) { kwh += kw / 60; miles += speed[i] * active[i] * 0.621371 / 60; }
      }
    } else {
      int busy_cars = 0, free_cars = 0; for (int i = 0; i < n; i++) if (st[i] == OUT) { if (work_end[i] > t) busy_cars++; else who[free_cars++].i = i; }
      int need = (asked < c[OUT] ? asked : c[OUT]) - busy_cars;
      for (; need > 0 && free_cars > 0; need--) {                            /* a rider's call goes to any free car */
        int k = (int)(U(&S->rng) * free_cars), i = who[k].i; who[k] = who[--free_cars];
        double u = U(&S->rng); work_end[i] = t + 10 - (P(work_block_min) - 10) * log(u + 1e-300);
      }
      double drive_kw = P(kwh_mile) * P(traction) * mph_work;
      for (int i = 0; i < n; i++) if (st[i] <= HOME) {
        if (t % 5 == 0) noise[i] = 0.8 + 0.4 * U(&S->rng);
        int on = st[i] == HOME || work_end[i] > t;
        double kw = on ? (drive_kw * noise[i] + cabin + P(accessory_kw)) * scalar[i] : P(standby_kw);
        soc[i] -= kw / 60 / cap[i] * 100; if (soc[i] < 0) soc[i] = 0;
        if (measured) { kwh += kw / 60; if (on) miles += mph_work * noise[i] / 60; }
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
          gate[i] = t; int why = -1; v = visit(S, i); if (v) { v[V_GATE] = t; v[V_SOC_IN] = soc[i]; why = (int)v[V_WHY]; }
          ww[i] = (t - washed[i]) >= P(wash_every_days) * DAY - 720 || (P(repeat_washes) > 0 && why == W_WASH);
          wb[i] = why == W_FAULT || U(&S->rng) < P(service_visits);
          if (soc[i] < P(target) - 3) { st[i] = WAIT_POST; ends[i] = t; if (v) v[V_ASKED_POST] = t; } else after_post(S, i);
          break; }
        case PLUG: {
          st[i] = CHARGE; began[i] = t; double m = post_minutes(S, i, soc[i], P(target)) * (0.97 + 0.06 * U(&S->rng));
          if (U(&S->rng) < P(session_fault)) { early[i] = 2; m *= U(&S->rng); }
          ends[i] = t + ceil(m / tick) * tick; break; }
        case CHARGE:
          if (early[i] == 2) {                                               /* the session failed: the car goes back to the line, first */
            soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], soc[i]) + t - began[i]); if (soc[i] > P(target)) soc[i] = P(target);
            st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
          }
          if (early[i]) early[i] = 0; else soc[i] = P(target);
          if (measured) { sessions++; soc_out += soc[i]; }
          v = visit(S, i); if (v) v[V_SOC_OUT] = soc[i];
          st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
        case UNPLUG: if (early[i] == 2) { early[i] = 0; st[i] = WAIT_POST; ends[i] = t; } else after_post(S, i); break;
        case WASH: washed[i] = t; ww[i] = 0; st[i] = soc[i] < full - 3 ? WAIT_POST : wb[i] ? WAIT_BAY : READY; ends[i] = t; break;
        case BAY: wb[i] = 0; st[i] = soc[i] < full - 3 ? WAIT_POST : READY; ends[i] = t; break;
        default: break;
      }
    }
    for (int i = 0; i < n; i++) if (st[i] == READY && ends[i] == t) { double *v = visit(S, i); if (v && v[V_DONE] < 0) v[V_DONE] = t; }

    if (t % tick == 0) {
      int m = 0, k; for (int i = 0; i < n; i++) if (st[i] == WAIT_POST) who[m++] = (Item){gate[i], i};
      if (m && P(busy_target) > 0 && t % 5 == 0) for (int i = 0; i < n; i++) if (st[i] == CHARGE && !early[i]) {
        double rest = post_minutes(S, i, P(busy_target), P(target));
        if (ends[i] - rest <= t && t < ends[i]) { soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], P(target)) - (ends[i] - t)); ends[i] = t; early[i] = 1; }
      }
      /* posts, first come first served, no owner before another */
      qsort(who, m, sizeof(Item), by_key); int open = posts_free(S);
      for (k = 0; k < m && k < open; k++) {
        int i = who[k].i; st[i] = PLUG; ends[i] = t + P(before_charge); double *v = visit(S, i); if (v && v[V_PLUG] < 0) v[V_PLUG] = t;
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
      for (k = 0; k < m && k < open; k++) { int i = who[k].i; double *v = visit(S, i); if (v) v[V_BAY_WAIT] = t - ends[i]; st[i] = BAY; ends[i] = t + P(service_min); }

      /* who comes home */
      int np = S->posts - S->down; if (np < 1) np = 1;
      if (P(timing_appointment) > 0) schedule(S, plan, np);
      m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= P(call_at)) who[m++] = (Item){soc[i], i};
      if (m) { qsort(who, m, sizeof(Item), by_key); if (P(timing_appointment) > 0) call_to_plan(S, plan, np, who, m, W_BATTERY, 1, m); else for (k = 0; k < m; k++) turn_home(S, who[k].i, W_BATTERY); }
      if (P(timer_h) > 0 && P(timing_appointment) > 0) {                     /* a daily check-in waits for an open post too */
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && t - left[i] >= P(timer_h) * 60) who[m++] = (Item){left[i], i};
        if (m) { qsort(who, m, sizeof(Item), by_key); call_to_plan(S, plan, np, who, m, W_TIMER, 0, m); }
      }
      double share = (double)tick / DAY; int free = posts_free(S), inbound = count(S, HOME, HOME);
      for (int i = 0; i < n; i++) if (st[i] == OUT) {
        if (P(timer_h) > 0 && t - left[i] >= (P(timer_h) + (P(timing_appointment) > 0 ? P(timer_slack_h) : 0)) * 60) turn_home(S, i, W_TIMER);
        else if (U(&S->rng) < P(fault_trips) * share) turn_home(S, i, W_FAULT);
        else if (P(stale_trips) > 0 && t - left[i] >= 75 && t - left[i] < 75 + tick && U(&S->rng) < P(stale_trips)) turn_home(S, i, W_STALE);
        else if (inbound + 1 <= 2 * free && U(&S->rng) < P(sensor_trips) * share) { turn_home(S, i, W_SENSOR); inbound++; }
        else if (P(wash_trip) > 0 && (hour >= 21 || hour < 7) && inbound + 1 <= 2 * free && group[i] == ((t + 360 + 420) / DAY) % wash_days
                 && (P(repeat_washes) > 0 || t - washed[i] > DAY)) { turn_home(S, i, W_WASH); inbound++; }
      }
      if (P(surge_pct) > 0 && t == m0 + (((int)P(surge_hour) - 6 + 24) % 24) * 60) {
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT) who[m++] = (Item){U(&S->rng), i};
        qsort(who, m, sizeof(Item), by_key); int want = (int)(n * P(surge_pct) / 100 + 0.5);
        for (k = 0; k < m && k < want; k++) { int i = who[k].i; if (soc[i] > P(call_at)) soc[i] = P(call_at); turn_home(S, i, W_SURGE); }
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
          int i = who[k].i; st[i] = OUT; left[i] = t; work_end[i] = 0; double *v = visit(S, i); if (v) v[V_LEFT] = t; S->visit[i] = -1;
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
          room = room_all - inside - home; if (extra > room) extra = room; int np = S->posts - S->down; if (np < 1) np = 1; schedule(S, plan, np);
          if (extra > 0) call_to_plan(S, plan, np, who, m, why, 0, extra);
        }
      }
    }
  }
  totals[0] = miles; totals[1] = kwh; totals[2] = busy; totals[3] = held; totals[4] = most_inside; totals[5] = line_max; totals[6] = sessions; totals[7] = soc_out;
  int nv = S->nvisits;
  free(cap); free(ends); free(gate); free(left); free(washed); free(work_end); free(speed); free(active); free(scalar); free(noise); free(plan); free(began); free(st); free(ww); free(wb); free(early); free(vi); free(group); free(who);
  return nv;
}

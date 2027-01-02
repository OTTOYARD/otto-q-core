/* The core of fast_model.py: one depot, one ride-hail fleet, minute by minute. fast_model.py puts a line of
 * "enum { P_... }" for the inputs in front of this file, compiles it and explains what is copied from the engine. */
#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#ifdef __AVX2__
#include <immintrin.h>
#endif

enum { OUT, HOME, WAIT_POST, PLUG, CHARGE, UNPLUG, WAIT_WASH, WASH, WAIT_BAY, BAY, READY, NSTATE };
enum { W_BATTERY, W_NIGHT, W_LULL, W_TIMER, W_FAULT, W_SENSOR, W_WASH, W_STALE, W_SURGE, W_BEFORE, W_FLAG, W_AHEAD, W_CLEAN, W_CODE };
enum { V_WHY, V_SOC_CALLED, V_CALLED, V_GATE, V_SOC_IN, V_ASKED_POST, V_PLUG, V_WASH_WAIT, V_BAY_WAIT, V_DONE, V_LEFT, V_SOC_OUT, V_CAR, V_AGAIN, V_STREET, V_DUE, V_DUE_IDLE, V_WASH_DUE, NV };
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
static inline int before(const Item *x, const Item *y) { return (x->key < y->key) | ((x->key == y->key) & (x->i < y->i)); }
/* smallest key first, of two equal ones the lower number: no two items are alike, so every way of sorting gives this order */
static void in_order(Item *a, int m) {
  static _Thread_local Item *b = NULL; static _Thread_local int room = 0; const int RUN = 8;
  for (int s = 0; s < m; s += RUN) for (int e = s + RUN < m ? s + RUN : m, j = s + 1; j < e; j++) {
    Item x = a[j]; int k = j; while (k > s && before(&x, &a[k - 1])) { a[k] = a[k - 1]; k--; } a[k] = x;
  }
  if (m <= RUN) return;
  if (room < m) { room = 2 * m; b = realloc(b, room * sizeof(Item)); }
  Item *from = a, *to = b;
  for (int w = RUN; w < m; w *= 2) {
    for (int s = 0; s < m; s += 2 * w) {
      int l = s, le = s + w < m ? s + w : m, r = le, re = s + 2 * w < m ? s + 2 * w : m, k = s;
      while (l < le && r < re) { int c = before(&from[r], &from[l]); to[k++] = from[c ? r : l]; r += c; l += !c; }
      while (l < le) to[k++] = from[l++];
      while (r < re) to[k++] = from[r++];
    }
    Item *q = from; from = to; to = q;
  }
  if (from != a) memcpy(a, from, m * sizeof(Item));
}
/* the first of the smallest, and the first of the largest, of a few numbers */
#ifdef __AVX2__
#define FIRST_OF(name, pick, sign)                                                                                                     \
static inline int name(const double *v, int n) {                                                                                       \
  int q = 0; double x = v[0];                                                                                                          \
  if (n >= 4) { __m256d m = _mm256_loadu_pd(v); for (q = 4; q + 4 <= n; q += 4) m = pick(m, _mm256_loadu_pd(v + q));                   \
    double h[4]; _mm256_storeu_pd(h, m); x = h[0]; for (int k = 1; k < 4; k++) if (h[k] sign x) x = h[k]; }                             \
  for (; q < n; q++) if (v[q] sign x) x = v[q];                                                                                        \
  const __m256d X = _mm256_set1_pd(x);                                                                                                 \
  for (q = 0; q + 4 <= n; q += 4) { int k = _mm256_movemask_pd(_mm256_cmp_pd(_mm256_loadu_pd(v + q), X, _CMP_EQ_OQ)); if (k) return q + __builtin_ctz(k); } \
  for (; q < n; q++) if (v[q] == x) return q;                                                                                          \
  return 0;                                                                                                                            \
}
FIRST_OF(smallest, _mm256_min_pd, <)
FIRST_OF(largest, _mm256_max_pd, >)
#else
static inline int smallest(const double *v, int n) { int b = 0; for (int q = 1; q < n; q++) if (v[q] < v[b]) b = q; return b; }
static inline int largest(const double *v, int n) { int b = 0; for (int q = 1; q < n; q++) if (v[q] > v[b]) b = q; return b; }
#endif
/* every car in state s, by number: the body may change the state of the car it looks at, and of no other */
#define EACH(i, st, s, n) for (const uint8_t *i##_q = memchr(st, s, (size_t)(n)); i##_q; i##_q = i##_q + 1 < (st) + (n) ? memchr(i##_q + 1, s, (size_t)((st) + (n) - (i##_q + 1))) : NULL) for (int i = (int)(i##_q - (st)), i##_1 = 1; i##_1; i##_1 = 0)

typedef struct {
  const double *p, *table, *cap; const int *model;
  int n, posts, t; double *soc, *ends, *gate, *left, *washed, *work_end; uint8_t *st, *want_wash, *want_bay, *early;
  int *visit; double *visits; int nvisits, maxvisits, down; Rng rng; int hour; double guess; double *km, *ride_left, *rate; const double *slow, *warm; double used[25];
  const double *quick;                                                      /* each car's own charging speed, 1 on a car just like its model. OTTO-Q plans as if it were 1 */
  double *strike, *late_min, *stands, *code_at;                             /* a delay on the way home: when it strikes, its minutes, until when the car stands; the minute of a third small trouble code */
  double wx, burn; int *low, *at_line;                                                      /* today's delays on the road; minutes a car has stood parked at its calling line since it left the depot */
  const double *soil, *srate;                                               /* the dirt on each car's sensors now, and how fast it gathers, 1 on an average car. OTTO-Q reads the first and has seen the second */
  uint8_t *dirt_first;                                                      /* 1: its sensors will be due before its battery (look_ahead) */
  double *due_at; int *due_idle;                                            /* sensors: the minute their dirt reached the limit on the road, -1 if it has not, and the minutes the car has stood parked since */
  double stand_kw;                                                          /* what a car draws that stands in traffic in this hour's weather: cabin and computer */
  const double *full;                                                       /* the battery at which each car's charge ends: P(target), or its model's own limit when that is lower */
  double *guest_end; int guests_on;                                         /* personal cars that live here: when each one on a post is done, and how many are on one */
} Sim;
#define P(x) (S->p[P_##x])

/* the twin's spread of a car's own dirt rate, tenth by tenth of the fleet (vehicles.config soil_rate, 475 cars) */
static double soil_rate(double u) {
  static const double q[] = {.500, .512, .548, .628, .724, .848, .989, 1.181, 1.385, 1.673, 1.996}; int k = (int)(u * 10); if (k > 9) k = 9; return q[k] + (u * 10 - k) * (q[k + 1] - q[k]);
}
static double at_pct(const double *T, double soc) {
  if (soc <= 0) return T[0]; if (soc >= 100) return T[100];
  int k = (int)soc; return T[k] + (soc - k) * (T[k + 1] - T[k]);
}
static double minutes_in(const Sim *S, int i, double a, double b, int h) {       /* a charge that starts in hour h; the car may have to stay longer (post_min) */
  const double *T = S->table + 101 * S->model[i]; double m = (at_pct(T, b) - at_pct(T, a)) * S->slow[h] / (1 - P(charge_loss)); if (m < 0) m = 0; return m < P(post_min) ? P(post_min) : m;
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
static int posts_free(const Sim *S) { return S->posts - S->down - S->guests_on - count(S, PLUG, UNPLUG); }

static double *visit(Sim *S, int i) { return S->visit[i] >= 0 ? S->visits + NV * S->visit[i] : NULL; }
static void open_visit(Sim *S, int i, int why, double called) {
  if (S->nvisits >= S->maxvisits) { S->visit[i] = -1; return; }
  double *v = S->visits + NV * S->nvisits; for (int k = 0; k < NV; k++) v[k] = -1;
  v[V_WHY] = why; v[V_SOC_CALLED] = S->soc[i]; v[V_CALLED] = called; v[V_CAR] = i; v[V_STREET] = S->low[i]; v[V_DUE] = S->due_at[i] >= 0 ? S->t - S->due_at[i] : -1; v[V_DUE_IDLE] = S->due_idle[i]; S->low[i] = 0; S->at_line[i] = 0; S->visit[i] = S->nvisits++;
}
/* Minutes from where this car is now to the gate, its rider dropped off first. OTTO-Q knows both: the car reports them. */
static double way_home(const Sim *S, int i) {
  double jam = (S->hour == 7 || S->hour == 8 || S->hour == 16 || S->hour == 17) ? 1.4 : 1.0, m = S->km[i] / P(home_kmh) * 60.0 * jam;
  return (m < 5 ? 5 : m) + (S->work_end[i] > S->t ? S->ride_left[i] : 0);
}
/* What a car keeps when it reaches the gate: the floor, or more, so that the longest delay on the way does not empty it, and what it takes to warm its
 * battery on the way, if it does. The line at which it may be called moves up with it. */
static double keeps(const Sim *S, int i) { double r = 1 + P(delay_reserve_min) / 60 * S->stand_kw / S->cap[i] * 100; return (P(delay_reserve_min) > 0 && r > P(floor) ? r : P(floor)) + S->warm[S->hour]; }
static double line_at(const Sim *S, int i) { return P(call_at) + keeps(S, i) - P(floor); }
/* The battery at which a car is called home at the latest, wherever it is: the line above plus its own drive, or the return percentage (call_by) when that is higher. */
static double rung0(const Sim *S, double drive) { return P(engine_reserve) > 0 ? P(engine_reserve) + 0.20 * (drive + P(tick)) : 0; }      /* the engine's own reserve: 0.20 points a minute, whatever the car uses */
static double calls_at(const Sim *S, int i, double drive) { double a = line_at(S, i) + S->burn * drive / 60 / S->cap[i] * 100, r = rung0(S, drive); if (r > a) a = r; return a > P(call_by) ? a : P(call_by); }
static void turn_home(Sim *S, int i, int why) {
  double drive;
  if (P(own_drive) > 0 && P(home_radius_km) > 0) {
    double way = way_home(S, i);
    if (P(drive_error) > 0) {                                                       /* the car and its plan were wrong about the way: longer or shorter by chance, as long as planned on average */
      double z = sqrt(-2 * log(U(&S->rng) + 1e-300)) * cos(6.283185307179586 * U(&S->rng)); way *= exp(P(drive_error) * z - P(drive_error) * P(drive_error) / 2); if (way < 3) way = 3;
    }
    S->st[i] = HOME; S->ends[i] = S->t + way; open_visit(S, i, why, S->t); S->soc[i] -= S->warm[S->hour]; if (S->soc[i] < 0) S->soc[i] = 0;
    if (P(late_trips) > 0 && U(&S->rng) < P(late_trips) * S->wx) {                  /* nobody knows of it until it strikes, 30 to 90% of the way home */
      double u = U(&S->rng); u += (S->wx - 1) * 0.12; if (u > 1) u = 1; S->strike[i] = S->t + way * (0.3 + 0.6 * U(&S->rng));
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
    if (S->st[i] == PLUG) rest += post_minutes(S, i, S->soc[i], S->full[i]) + P(plan_after);
    else if (S->st[i] == CHARGE) rest = rest * S->quick[i] + P(plan_after);      /* the plan reads the battery, and the rest of the charge from the model's curve */
    plan[j++] = S->t + (rest > 0 ? rest : 0);
  }
  if (S->guests_on) for (int g = 0; g < S->posts && j < np; g++) if (S->guest_end[g] > S->t) plan[j++] = S->guest_end[g];
  Item line[4096]; int m = 0;
  for (int i = 0; i < S->n && m < 4096; i++) {
    if (S->st[i] == WAIT_POST) line[m++] = (Item){S->gate[i], i};
    else if (S->st[i] == HOME) line[m++] = (Item){S->ends[i], i};
    else if (S->st[i] == BAY && S->soc[i] < S->full[i] - 3) line[m++] = (Item){S->ends[i], i};
  }
  in_order(line, m);
  for (int k = 0; k < m; k++) {
    int b = smallest(plan, np);
    double begin = plan[b] > line[k].key ? plan[b] : line[k].key; int i = line[k].i;
    plan[b] = begin + P(plan_before) + post_minutes(S, i, S->soc[i] > 2 ? S->soc[i] : 2, S->full[i]) + P(plan_after);
  }
}

/* Appointment timing: a car at the line keeps earning until a post is expected to be open when it gets there; a car that
 * would reach the gate at the floor is called whatever the posts are doing (must). Emptiest first, whoever owns it. */
static int call_to_plan(Sim *S, double *plan, int np, Item *who, int m, int why, int must, int most) {
  int called = 0;
  if (P(own_drive) > 0) {
    for (int k = 0; k < m && called < most; k++) {
      int i = who[k].i, b = smallest(plan, np);
      if (!must && plan[b] > S->t + 90) break;                               /* nobody further down can be on time for it */
      double drive = way_home(S, i), burn = S->burn * drive / 60 / S->cap[i] * 100, step = S->burn * P(tick) / 60 / S->cap[i] * 100;
      int due = plan[b] <= S->t + drive + P(early_min);
      int now = must && (S->soc[i] - burn - step <= keeps(S, i) || (P(call_by_waits) <= 0 && S->soc[i] <= P(call_by)) || (P(engine_reserve) > 0 && S->soc[i] <= rung0(S, drive)));
      if (!due && !now && most < m) continue;   /* a surplus car holds no opening */
      if (due || now) { turn_home(S, i, why); called++; }
      double begin = plan[b] > S->t + drive ? plan[b] : S->t + drive, left = S->soc[i] - burn;
      plan[b] = begin + P(plan_before) + post_minutes(S, i, left > 2 ? left : 2, S->full[i]) + P(plan_after);
    }
    return called;
  }
  for (int k = 0; k < m && called < most; k++) {
    int i = who[k].i, b = smallest(plan, np);
    double burn = P(work_kw) * S->guess * 1.6 / 60 / S->cap[i] * 100, step = P(work_kw) * P(tick) / 60 / S->cap[i] * 100;
    int open = plan[b] <= S->t + S->guess;
    if (open || (must && (S->soc[i] <= P(floor) + burn + step || (P(call_by_waits) <= 0 && S->soc[i] <= P(call_by))))) {
      double begin = plan[b] > S->t + S->guess ? plan[b] : S->t + S->guess, left = S->soc[i] - burn / 1.6;
      plan[b] = begin + P(plan_before) + post_minutes(S, i, left > 2 ? left : 2, S->full[i]) + P(plan_after);
      turn_home(S, i, why); called++;
    } else if (!must) break;
  }
  return called;
}

/* In which ten minutes ahead the sensors of each of these cars are due. Nobody needs to know beyond most[c], the ten minutes in which its battery is due. Several cars at a time, each by the same sums in the same order as alone */
static void dirt_due(const Sim *S, const int *out, const int *most, int cars, const double *ahead, int *first) {
  const double home = P(soil_home), dries = P(soil_dries_h) / 6; int c = 0;
#ifdef __AVX512F__
  { const __m512d H = _mm512_set1_pd(home), D = _mm512_set1_pd(dries), zero = _mm512_setzero_pd(), one = _mm512_set1_pd(1);
    for (; c + 8 <= cars; c += 8) {                                         /* eight at a time where the machine can */
      double a[24]; for (int j = 0; j < 8; j++) { a[j] = S->soil[out[c + j]]; a[8 + j] = S->srate[out[c + j]]; a[16 + j] = most[c + j]; }
      __m512d soil = _mm512_loadu_pd(a), rate = _mm512_loadu_pd(a + 8), last = _mm512_loadu_pd(a + 16), q = zero;
      for (int k = 0; ; k++) {
        const __mmask8 on = _mm512_cmp_pd_mask(soil, H, _CMP_LT_OQ) & _mm512_cmp_pd_mask(q, last, _CMP_LT_OQ); if (!on) break;
        const __m512d x = _mm512_add_pd(soil, _mm512_sub_pd(_mm512_mul_pd(_mm512_set1_pd(ahead[k]), rate), D));
        soil = _mm512_mask_max_pd(soil, on, x, zero); q = _mm512_mask_add_pd(q, on, q, one);
      }
      _mm512_storeu_pd(a, q); for (int j = 0; j < 8; j++) first[c + j] = (int)a[j];
    } }
#endif
#ifdef __AVX2__
  const __m256d H = _mm256_set1_pd(home), D = _mm256_set1_pd(dries), zero = _mm256_setzero_pd(), one = _mm256_set1_pd(1);
  for (; c + 4 <= cars; c += 4) {
    __m256d soil = _mm256_set_pd(S->soil[out[c + 3]], S->soil[out[c + 2]], S->soil[out[c + 1]], S->soil[out[c]]), rate = _mm256_set_pd(S->srate[out[c + 3]], S->srate[out[c + 2]], S->srate[out[c + 1]], S->srate[out[c]]);
    __m256d last = _mm256_set_pd(most[c + 3], most[c + 2], most[c + 1], most[c]), q = zero;
    for (int k = 0; ; k++) {
      __m256d on = _mm256_and_pd(_mm256_cmp_pd(soil, H, _CMP_LT_OQ), _mm256_cmp_pd(q, last, _CMP_LT_OQ)); if (!_mm256_movemask_pd(on)) break;
      __m256d x = _mm256_add_pd(soil, _mm256_sub_pd(_mm256_mul_pd(_mm256_set1_pd(ahead[k]), rate), D)); x = _mm256_blendv_pd(x, zero, _mm256_cmp_pd(x, zero, _CMP_LT_OQ));
      soil = _mm256_blendv_pd(soil, x, on); q = _mm256_add_pd(q, _mm256_and_pd(on, one));
    }
    double h[4]; _mm256_storeu_pd(h, q); for (int k = 0; k < 4; k++) first[c + k] = (int)h[k];
  }
#endif
  for (; c < cars; c++) {
    double soil = S->soil[out[c]], rate = S->srate[out[c]]; int q = 0;
    while (soil < home && q < most[c]) { soil += ahead[q] * rate - dries; if (soil < 0) soil = 0; q++; }
    first[c] = q;
  }
}

/* The look-ahead: every car out has a latest minute at which its charge can start (its battery, what the hours ahead will take
 * from it, its drive home). Give the posts to those charges from the last one backwards, each as late as it can be and still
 * leave room for the ones after it. A car whose turn has come is called even though its battery is not low yet, because if it
 * stayed out it would meet the rush; with no rush ahead nobody is called early. late[i] is that minute, or a huge number. */
static void look_ahead(const Sim *S, double *late, int np, const double *kw_ahead, const double *dirt_ahead, Item *who) {
  double from[256]; int m = 0, steps = (int)(P(look_ahead_h) * 6);
  if (np > 256) np = 256;
  for (int q = 0; q < np; q++) from[q] = 1e18;
  static _Thread_local double at_gate[8192];                                /* the battery at the gate of a car that is called at its line */
  static _Thread_local double arrives[8192];                                /* a car that comes for its sensors: its battery at the gate, -1 for one that comes for its battery */
  double ten[256], sum[257]; sum[0] = 0; for (int k = 0; k < steps; k++) { ten[k] = kw_ahead[k] / 6; sum[k + 1] = sum[k] + ten[k]; }
  static _Thread_local double home_in[8192], due_by[8192]; static _Thread_local int out[8192], most[8192], dirty_in[8192]; int cars = 0;
  for (int i = 0; i < S->n; i++) { late[i] = 1e18; if (S->st[i] != OUT) continue;
    double drive = way_home(S, i), line = calls_at(S, i, drive), gate = line - S->burn * drive / 60 / S->cap[i] * 100, kwh = (S->soc[i] - line) / 100 * S->cap[i]; int k = 0; at_gate[i] = gate;
    if (kwh > 0) {                                                          /* the first k with kwh - sum[k] <= 0 */
      int lo = 0; for (int len = steps; len > 1; ) { int half = len / 2; lo += half * (sum[lo + half] < kwh); len -= half; }
      if (sum[steps] < kwh - 1e-6) k = steps; else if (sum[lo + 1] - kwh > 1e-6 && kwh - sum[lo] > 1e-6) k = lo + 1; else while (kwh > 0 && k < steps) kwh -= ten[k++];
    }
    home_in[cars] = drive; due_by[cars] = k < steps ? S->t + 10.0 * k + drive : 1e18; most[cars] = k; out[cars++] = i;
  }
  const int sensors = P(sensor_book) > 0 && P(soil_per_km) > 0; if (sensors) dirt_due(S, out, most, cars, dirt_ahead, dirty_in);
  for (int c = 0; c < cars; c++) {
    int i = out[c]; double by = due_by[c], drive = home_in[c], gate = at_gate[i]; arrives[i] = -1; S->dirt_first[i] = 0;
    if (sensors) {                                                          /* its sensors may be due before its battery: then that is its latest minute, and its battery will be fuller */
      int q = dirty_in[c]; double due = S->t + 10.0 * q + drive + P(sensor_plan_min);
      if (q < most[c] && due < by) { by = due; double left = S->soc[i] - (sum[q] + S->burn * drive / 60) / S->cap[i] * 100; arrives[i] = left > gate ? left : gate; S->dirt_first[i] = 1; }
    }
    if (by < 1e17) who[m++] = (Item){-by, i};
  }
  in_order(who, m);                                      /* the latest first */
  for (int k = 0; k < m; k++) {
    int i = who[k].i, b = largest(from, np); double by = -who[k].key;
    double low = arrives[i] >= 0 ? arrives[i] : at_gate[i], need = P(plan_before) + minutes_at(S, i, low, S->full[i], by) + P(plan_after), at = from[b] - need < by ? from[b] - need : by;
    if (at < by) {                                                          /* earlier than it must: fuller, so quicker */
      double spare = 0; for (int j = (int)((at - S->t) / 10); j < (int)((by - S->t) / 10) && j < steps; j++) if (j >= 0) spare += ten[j];
      double soc = low + spare / S->cap[i] * 100; if (soc > S->soc[i]) soc = S->soc[i];
      need = P(plan_before) + minutes_at(S, i, soc, S->full[i], at > S->t ? at : S->t) + P(plan_after); at = from[b] - need < by ? from[b] - need : by;
    }
    late[i] = from[b] = at; if (P(ahead_rush_only) > 0 && at >= by) late[i] = 1e18;      /* its own latest minute stands: no rush for it */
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

/* the fleet's charge, in percent of all its batteries, at this minute */
static double stock(const Sim *S, const double *rate, int total) {
  (void)total; double a = 0, b = 0;
  for (int i = 0; i < S->n; i++) {
    double s = S->st[i] == CHARGE && S->ends[i] > S->t ? pct_after(S, i, at_pct(S->table + 101 * S->model[i], S->full[i]) - (S->ends[i] - S->t) / rate[i]) : S->soc[i];
    a += (s < 0 ? 0 : s) * S->cap[i]; b += S->cap[i];
  }
  return a / b;
}

/* how long a post stays out: the engine's own rule (ottoq_twin_deal_fault_card), 20,000 draws of 2026-12-30: 114.5 minutes on average and half of them under 54, but one in twenty over 7 hours.
   An exponential draw with the same average has no such tail, and with it a day with many posts out came a third as often */
static double repair_draw(double mean, double u) {
  static const double at[] = {0, .1, .2, .3, .4, .5, .6, .7, .8, .9, .95, .98, .99, .999, 1}, m[] = {10, 10, 14, 25, 38, 54, 77, 110, 163, 278, 427, 653, 862, 1799, 2880};
  int k = 0; while (k < 13 && u > at[k + 1]) k++;
  return (m[k] + (m[k + 1] - m[k]) * (u - at[k]) / (at[k + 1] - at[k])) * mean / 119.2;      /* 119.2: the average of these straight pieces */
}

int fast_run(const double *p, int n, int nmodels, const double *table, const double *cap_model, const int *model, const double *riders,
             const double *air_all, const double *slow_all, const double *warm_all, const double *wx_all, const double *burn_all, const double *dirt_all, double *soc0, const int *st0, const double *left0, const double *washed0, double *visits, int maxvisits,
             double *hours, double *states, double *totals, double *line5, double *final, const double *dirt0) {
  double *mine = malloc(P_COUNT * 8); memcpy(mine, p, P_COUNT * 8); p = mine;      /* the rules of the day: a cold day has its own */
  const double *air = air_all; double *top = malloc(n * 8); for (int i = 0; i < n; i++) top[i] = cap_model[nmodels + model[i]];      /* cap_model: each model's battery, then the battery at which its charge ends */
  double *cap = malloc(n * 8), *ends = calloc(n, 8), *gate = calloc(n, 8), *left = malloc(n * 8), *washed = malloc(n * 8), *work_end = calloc(n, 8);
  double *km = malloc(n * 8), *ride_left = calloc(n, 8), *wash_at = malloc(n * 8), *speed = calloc(n, 8), *active = calloc(n, 8), *scalar = malloc(n * 8), *noise = malloc(n * 8), *plan = malloc(1024 * 8), *began = calloc(n, 8), *cut = calloc(n, 8), *rate = malloc(n * 8), *late = malloc(n * 8);
  uint8_t *flag = calloc(n, 1), *st = malloc(n), *ww = calloc(n, 1), *wb = calloc(n, 1), *early = calloc(n, 1); int *vi = malloc(n * 4), *group = malloc(n * 4), *till = calloc((int)p[P_posts] + 1, 4);
  Item *who = malloc((n + 1) * sizeof(Item)); double *strike = malloc(n * 8), *late_min = calloc(n, 8), *stands = calloc(n, 8), *code_at = malloc(n * 8), *soil = calloc(n, 8), *due_at = malloc(n * 8), *srate = malloc(n * 8), *quick = malloc(n * 8), *uses = malloc(n * 8);
  double *state = malloc(n * 8), *road = malloc(n * 8), *went = malloc(n * 8), *idle = malloc(n * 8);
  for (int i = 0; i < n; i++) { strike[i] = 1e18; code_at[i] = -1; }
  { Rng own; seed(&own, (uint64_t)p[P_seed] * 104729 + 5); for (int i = 0; i < n; i++) { srate[i] = soil_rate(U(&own)); soil[i] = 0.3 * U(&own); due_at[i] = -1; if (dirt0) { soil[i] = dirt0[5 * i]; srate[i] = dirt0[5 * i + 1]; } }
    /* the engine draws each car's condition when a run starts (ottoq_run_boot_draw): charging speed 0.85 to 1.10, energy 0.88 to 1.18, any value as likely */
    for (int i = 0; i < n; i++) { quick[i] = p[P_own_charge] > 0 ? (0.85 + 0.25 * U(&own)) * p[P_own_charge_level] : 1; uses[i] = (0.88 + 0.30 * U(&own)) * p[P_own_use_level]; if (dirt0 && dirt0[5 * i + 4] > 0) quick[i] = dirt0[5 * i + 4] * p[P_own_charge_level]; } }
  Sim sim = {.p = p, .table = table, .cap = cap, .model = model, .n = n, .soc = soc0, .ends = ends, .gate = gate, .left = left, .washed = washed,
             .work_end = work_end, .st = st, .want_wash = ww, .want_bay = wb, .early = early, .visit = vi, .visits = visits, .maxvisits = maxvisits, .km = km, .ride_left = ride_left, .rate = rate, .slow = slow_all, .warm = warm_all, .wx = wx_all[0], .burn = burn_all[0], .low = calloc(n, sizeof(int)), .full = top, .at_line = calloc(n, sizeof(int)), .dirt_first = calloc(n, 1), .due_at = due_at, .soil = soil, .srate = srate, .due_idle = calloc(n, sizeof(int)), .hour = 6,
             .strike = strike, .late_min = late_min, .stands = stands, .code_at = code_at, .quick = quick, .guest_end = calloc((int)p[P_posts] + 1, 8)}, *S = &sim;
  Rng guest; seed(&guest, (uint64_t)p[P_seed] * 15485863 + 11); double due_night[4096]; int due_n = 0;      /* personal cars: the nights on which the charges that are due came up, oldest first */
  seed(&S->rng, (uint64_t)P(seed) * 7919 + 17);
  S->posts = (int)P(posts); double *soc = soc0; int tick = (int)P(tick), days = (int)P(days), total = days * DAY - (int)P(stop_min), m0 = P(settle_days) > 0 ? (int)P(settle_days) * DAY : days * DAY - DAY;
  double full = P(busy_target) > 0 && P(busy_target) < P(target) ? P(busy_target) : P(target);
  double riders_sum = 0; for (int h = 0; h < 24; h++) riders_sum += riders[24 * days + h];      /* the row after the last day: the midweek day the miles are measured on */
  double mph_work = P(miles_a_day) / (P(peak) * riders_sum), kmh = mph_work * 1.609 / 0.625;      /* the engine's working car moves 62.5% of the time, at 0.45 to 1.55 of this speed */
  double drive_kw = (P(kwh_mile) * mph_work + 0.0002 * kmh * kmh * (1 + 1.1 * 1.1 / 12) * 0.625) * P(traction);      /* the same formula as on the flat roads below, on average */
  int wash_days = (int)(P(wash_every_days) + 0.5); if (wash_days < 1) wash_days = 1;
  S->guess = P(home_radius_km) > 0 ? P(home_radius_km) * 0.667 / P(home_kmh) * 60 + P(finish_ride_share) * P(finish_ride_min) / 2 : 7.0;
  if (S->guess < 5) S->guess = 5;
  for (int i = 0; i < n; i++) {
    cap[i] = cap_model[model[i]]; st[i] = (uint8_t)st0[i]; left[i] = left0[i]; washed[i] = washed0[i]; vi[i] = -1; group[i] = (int)(U(&S->rng) * wash_days);
    double g = sqrt(-2 * log(U(&S->rng) + 1e-300)) * cos(6.283185307 * U(&S->rng)); scalar[i] = 1.02 + 0.05 * g;
    if (scalar[i] < 0.85) scalar[i] = 0.85; if (scalar[i] > 1.2) scalar[i] = 1.2; if (P(own_use) > 0) scalar[i] = uses[i]; if (dirt0 && dirt0[5 * i + 3] > 0) scalar[i] = dirt0[5 * i + 3]; noise[i] = 1; rate[i] = 1 / quick[i];
    km[i] = P(home_radius_km) * sqrt(U(&S->rng));
    wash_at[i] = P(wash_every_days) * DAY * (P(wash_spread) > 0 ? 2.0 / 3 + 2.0 / 3 * U(&S->rng) : 1); if (dirt0 && dirt0[5 * i + 2] > 0) wash_at[i] = dirt0[5 * i + 2];   /* each car's own interval: 48 to 96 hours when the mean is 72 */
    if (st[i] == HOME) { ends[i] = 10; open_visit(S, i, W_BEFORE, -5); }
    if (st[i] == CHARGE) ends[i] = post_minutes(S, i, soc[i], top[i]) / quick[i];
    if (st[i] == WASH) { ends[i] = P(wash_min) / 2; ww[i] = 1; } if (st[i] == WAIT_WASH) ww[i] = 1; if (st[i] == BAY) { ends[i] = P(repair_min) / 2; wb[i] = 1; }
  }
  double busy = 0, miles = 0, kwh = 0, held = 0, upkeep = 0; int most_inside = 0, line_max = 0; double sessions = 0, soc_out = 0;
  double *mark = malloc(n * sizeof(double)); for (int i = 0; i < n; i++) mark[i] = 1e7;                      /* the minute in which OTTO-Q chose a ready car for the riders; 1e7: not chosen */
  double *back = calloc(n, sizeof(double)); int coming_back = 0;                      /* cars on their way from the depot to the riders (drive_back): at work, but no rider yet */
  int usual = 0, trip = m0 + (((int)P(trip_hour) - 6 + 24) % 24) * 60;       /* posts out of order as on any day; the minute a transformer fails */

  double *day_air = malloc((days + 1) * 8); for (int d = 0; d <= days; d++) { double a = 0; for (int h = 0; h < 24; h++) a += air_all[24 * d + h]; day_air[d] = a / 24; }
  const double base_by = P(call_by), base_ahead = P(ahead_max_battery);
  for (int t = 0; t < total; t++) {
    if (P(cold_from) > -900) {                                               /* a cold day: called home at a higher battery (from the evening before on), charged to less */
      int d = t / DAY, today = day_air[d] < P(cold_from), soon = today || (t % DAY >= DAY - (int)(P(cold_eve_h) * 60) && day_air[d + 1] < P(cold_from));
      mine[P_call_by] = soon && P(cold_call_by) > 0 ? P(cold_call_by) : base_by; mine[P_ahead_max_battery] = soon && P(cold_ahead) > 0 ? P(cold_ahead) : base_ahead;
      if (P(cold_target) > 0) for (int i = 0; i < n; i++) if (st[i] != CHARGE) { double usual = cap_model[nmodels + model[i]]; top[i] = today && P(cold_target) < usual ? P(cold_target) : usual; }
    }
    { int d = t / DAY; air = air_all + 24 * d; S->slow = slow_all + 24 * d; S->warm = warm_all + 24 * d; S->wx = wx_all[d]; S->burn = burn_all[d]; }      /* dirt_all[d]: the day's dirt for each km, 1 on a dry day */
    if (t == m0) totals[8] = stock(S, rate, total);
    S->t = t; int hour = S->hour = (6 + t / 60) % 24, measured = t >= m0, night = hour >= 22 || hour < 6;
    double f = P(peak) * riders[24 * (t / DAY) + hour]; if (f < 0.005) f = 0.005; if (f > P(peak)) f = P(peak); int asked = (int)(n * f);
    if (P(repair_h) > 0) {                                                   /* a post fails and stays out for its repair: bad stretches last */
      if (U(&S->rng) < P(posts_down) / (P(repair_h) * 60)) for (int q = 0; q < S->posts; q++) if (till[q] <= t) { till[q] = t + (int)(P(repair_tail) > 0 ? repair_draw(P(repair_h) * 60, U(&S->rng)) : -P(repair_h) * 60 * log(U(&S->rng) + 1e-300)); break; }
      usual = 0; for (int q = 0; q < S->posts; q++) usual += till[q] > t;
    } else if (t % 60 == 0) usual = (int)P(posts_down) + (U(&S->rng) < P(posts_down) - (int)P(posts_down));
    S->down = usual;
    int c[NSTATE]; for (int k = 0; k < NSTATE; k++) { int a = 0; for (int i = 0; i < n; i++) a += st[i] == k; c[k] = a; }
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
      int busy_cars = 0, free_cars = 0; for (int i = 0; i < n; i++) { int out = st[i] == OUT, works = out & (work_end[i] > t); busy_cars += works; who[free_cars].i = i; free_cars += out & !works; }
      coming_back = 0; if (P(drive_back) > 0) for (int i = 0; i < n; i++) coming_back += (st[i] == OUT) & (back[i] > t);
      int need = (asked < c[OUT] - coming_back ? asked : c[OUT] - coming_back) - (busy_cars - coming_back);
      for (; need > 0 && free_cars > 0; need--) {                            /* a rider's call goes to any free car */
        int k = (int)(U(&S->rng) * free_cars), i = who[k].i; who[k] = who[--free_cars];
        double u = U(&S->rng); work_end[i] = t + 10 - (P(work_block_min) - 10) * log(u + 1e-300); km[i] = P(home_radius_km) * sqrt(U(&S->rng));
      }
      const int five = t % 5 == 0; int turn = t % 10;
      for (int i = 0; i < n; i++) {
        int my = turn == 0; turn = turn == 9 ? 0 : turn + 1; if (!(five | my) || st[i] > HOME) continue;
        if (five) noise[i] = 0.8 + 0.4 * U(&S->rng);
        if (my) ride_left[i] = U(&S->rng) < P(rider_aboard) ? P(finish_ride_min) * U(&S->rng) : ride_left[i] > 10 ? ride_left[i] - 10 : 0;
      }
      EACH(i, st, HOME, n) if (t >= strike[i]) { ends[i] += late_min[i]; stands[i] = t + late_min[i]; strike[i] = 1e18; }      /* OTTO-Q plans with the new time from now on */
      const double T = t, acc = P(accessory_kw), still = P(standby_kw), per_km = P(soil_per_km) * dirt_all[t / DAY], dries = P(soil_dries_h) / 60, rests = dries * P(dry_parked);
      for (int i = 0; i < n; i++) { state[i] = st[i]; }
      for (int i = 0; i < n; i++) {                                          /* road[]: what the car draws; went[]: its miles, both in this minute; 0 for a car that is not out */
        const double s = state[i], out = s <= HOME, home = s == HOME, on = (home != 0) | (work_end[i] > T);
        const double drives = (home != 0) & (T < stands[i]) ? 0 : drive_kw * noise[i], parked = still < 0 ? (cabin + acc) * scalar[i] * cold : still, moving = (drives + cabin + acc) * scalar[i] * cold;
        const double kw = on != 0 ? moving : parked, after = soc[i] - kw / 60 / cap[i] * 100, held = after < 0 ? 0 : after, goes = (on != 0) & (drives > 0) ? 1 : 0;
        const double dirt = soil[i] + mph_work * noise[i] / 60 * 1.609 * per_km * srate[i], now = (goes != 0 ? dirt : soil[i]) - (on != 0 ? dries : rests), dirty = now < 0 ? 0 : now;
        soc[i] = out != 0 ? held : soc[i]; road[i] = out != 0 ? kw / 60 : 0; went[i] = (out != 0) & (goes != 0) ? mph_work * noise[i] / 60 : 0;
        soil[i] = (out != 0) & (per_km > 0) ? dirty : soil[i]; idle[i] = (out != 0) & (on == 0) ? 1 : 0;
      }
      if (measured) for (int i = 0; i < n; i++) { kwh += road[i]; miles += went[i]; }
      if (per_km > 0) for (int i = 0; i < n; i++) if (st[i] == OUT) {              /* a sensor clean is due from here on: every minute until the call is a wait, whether the car works on or stands */
        if (soil[i] < P(soil_home)) { due_at[i] = -1; S->due_idle[i] = 0; } else { if (due_at[i] < 0) due_at[i] = t; if (idle[i]) S->due_idle[i]++; }
      }
      if (P(timing_appointment) > 0) for (int i = 0; i < n; i++) if (idle[i]) {
        if ((soc[i] <= line_at(S, i) + 15 || soc[i] <= P(call_by)) && soc[i] <= calls_at(S, i, way_home(S, i))) S->low[i]++;      /* parked, no rider, at its line: it waits for a post in the street. Without appointments it is called at that line at once */
      }
    }
    if (P(inside_kw) > 0) for (int i = 0; i < n; i++) if (st[i] == READY || (st[i] >= WAIT_POST && st[i] != CHARGE)) { soc[i] -= P(inside_kw) / 60 / cap[i] * 100; if (soc[i] < 0) soc[i] = 0; if (measured) kwh += P(inside_kw) / 60; }
    if (measured) {
      int inside = n - c[OUT] - c[HOME]; if (inside > most_inside) most_inside = inside;
      double *h = hours + NH * hour; h[H_OUT] += c[OUT] / 60.0; h[H_ASKED] += asked / 60.0; h[H_MET] += (asked < c[OUT] - coming_back ? asked : c[OUT] - coming_back) / 60.0;
      h[H_INSIDE] += inside / 60.0; h[H_PARKED_OUT] += (c[OUT] - coming_back > asked ? c[OUT] - coming_back - asked : 0) / 60.0; h[H_WAITING] += c[WAIT_POST] / 60.0;
      h[H_CHARGING] += c[CHARGE] / 60.0; h[H_HELD] += (c[PLUG] + c[UNPLUG]) / 60.0;
      for (int k = 0; k < NSTATE; k++) states[k] += c[k]; busy += c[CHARGE]; held += c[PLUG] + c[UNPLUG]; if (c[WAIT_POST] > line_max) line_max = c[WAIT_POST];
    }
    if (line5 && t % 5 == 0) { double *q = line5 + 6 * (t / 5); q[0] = c[OUT] - coming_back; q[1] = c[HOME]; q[2] = c[WAIT_POST]; q[3] = c[PLUG] + c[CHARGE] + c[UNPLUG]; q[4] = asked; q[5] = c[READY]; }

    /* cars reach the gate, and steps that end */
    for (int i = 0; i < n; i++) if (ends[i] <= t) {
      double *v;
      switch (st[i]) {
        case HOME: {
          double last = gate[i]; gate[i] = t; int why = -1; v = visit(S, i); if (v) { v[V_GATE] = t; v[V_SOC_IN] = soc[i]; why = (int)v[V_WHY]; }
          { int line = count(S, WAIT_WASH, WAIT_WASH); double since = t - washed[i];
            ww[i] = P(wash_spread) > 0 ? since >= wash_at[i] || (since >= 0.83 * wash_at[i] && line < 9) : since >= P(wash_every_days) * DAY - 720; }
          if ((P(repeat_washes) > 0 || P(wash_calls) > 1) && why == W_WASH) ww[i] = 1;
          if (soil[i] >= P(soil_here)) { soil[i] = 0; due_at[i] = -1; S->due_idle[i] = 0; }
          if (flag[i] == 2) { ww[i] = 1; flag[i] = 0; }
          wb[i] = why == W_FAULT || code_at[i] >= 0 ? 2 : U(&S->rng) < (P(bay_a_day) - P(fault_trips) - P(code_trips)) * (t - last) / DAY;     /* what is due grows with the time since the last visit, not with the visits */
          code_at[i] = -1; strike[i] = 1e18;
          if (wb[i] && P(bay_first) > 0 && bays_free(S) > 0) { st[i] = BAY; ends[i] = t + bay_minutes(S, i); if (v) v[V_BAY_WAIT] = 0; break; }
          if (soc[i] < top[i] - 3 || flag[i]) { st[i] = WAIT_POST; ends[i] = t; if (v) v[V_ASKED_POST] = t; } else after_post(S, i);
          break; }
        case PLUG: {
          st[i] = CHARGE; began[i] = t; rate[i] = S->slow[hour] / (1 - P(charge_loss)) / quick[i]; double m = post_minutes(S, i, soc[i], top[i]) / quick[i] * (0.97 + 0.06 * U(&S->rng)); if (m < P(post_min)) m = P(post_min);
          if (U(&S->rng) < P(session_fault)) { early[i] = 2; m *= U(&S->rng); }
          if (flag[i]) { double least = flag[i] == 3 ? P(post_fix_min) : P(deep_clean_min); if (m < least) m = least; flag[i] = 0; }   /* the post's arm cleans the cabin while the car charges, or the fault is fixed there: a covered camera, a restart with its self-check, a door */
          ends[i] = t + ceil(m / tick) * tick; break; }
        case CHARGE:
          if (early[i] == 2) {                                               /* the session failed: the car goes back to the line, first */
            soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], soc[i]) + (t - began[i]) / rate[i]); if (soc[i] > top[i]) soc[i] = top[i];
            st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
          }
          if (early[i]) early[i] = 0; else soc[i] = top[i];
          if (measured) { sessions++; soc_out += soc[i]; }
          v = visit(S, i); if (v) v[V_SOC_OUT] = soc[i];
          st[i] = UNPLUG; ends[i] = t + P(after_charge); break;
        case UNPLUG: if (early[i] == 2) { early[i] = 0; st[i] = WAIT_POST; ends[i] = cut[i] = t; } else after_post(S, i); break;
        case WASH: washed[i] = t; ww[i] = 0; st[i] = soc[i] < (full < top[i] ? full : top[i]) - 3 || flag[i] ? WAIT_POST : wb[i] ? WAIT_BAY : READY; ends[i] = t;
          v = visit(S, i); if (v && v[V_PLUG] < 0 && v[V_ASKED_POST] >= 0) v[V_ASKED_POST] += P(wash_min); break;       /* minutes in a wash bay are no wait for a post */
        case BAY: wb[i] = 0; st[i] = soc[i] < (full < top[i] ? full : top[i]) - 3 || flag[i] ? WAIT_POST : ww[i] ? WAIT_WASH : READY; ends[i] = t;
          v = visit(S, i); if (v && st[i] == WAIT_POST && v[V_PLUG] < 0) v[V_ASKED_POST] = t; break;
        default: break;
      }
    }
    EACH(i, st, READY, n) if (ends[i] == t) { double *v = visit(S, i); if (v && v[V_DONE] < 0) v[V_DONE] = t; }

    if (t % tick == 0) {
      int m = 0, k; EACH(i, st, WAIT_POST, n) {
        double w = t - gate[i], c = post_minutes(S, i, soc[i], top[i]); if (c < 1) c = 1;
        who[m++] = (Item){P(wait_floor_min) <= 0 ? gate[i] - (P(line_order) > 0 && visit(S, i) ? visit(S, i)[V_STREET] : 0) : w >= P(wait_floor_min) ? -1e6 - w : -(w + c) / c, i};
      }
      if (m && P(busy_target) > 0 && t % 5 == 0) for (int i = 0; i < n; i++) if (st[i] == CHARGE && !early[i]) {
        double rest = post_minutes(S, i, P(busy_target), top[i]) / quick[i];
        if (ends[i] - rest <= t && t < ends[i]) { soc[i] = pct_after(S, i, at_pct(table + 101 * model[i], top[i]) - (ends[i] - t) / rate[i]); ends[i] = t; early[i] = 1; }
      }
      if (P(inside_kw) > 0 && t % 5 == 0) {                                   /* a finished car that lost ten points standing in the yard goes back to a post that nobody needs: one that riders do not need for days would run flat */
        int spare = posts_free(S) - count(S, WAIT_POST, WAIT_POST) - 3;
        for (int i = 0; i < n && spare > 0; i++) if (st[i] == READY && soc[i] < top[i] - 10) { double *v = visit(S, i); if (v && v[V_PLUG] < 0) v[V_ASKED_POST] = t; st[i] = WAIT_POST; ends[i] = t; who[m++] = (Item){1e12, i}; spare--; }
      }
      /* posts: the engine's own line (0642): a wait of 90 minutes first, then the wait against the minutes of charge, no owner before another */
      if (S->guests_on) for (int g = 0; g < S->posts; g++) if (S->guest_end[g] > 0 && S->guest_end[g] <= t) { S->guest_end[g] = 0; S->guests_on--; }
      in_order(who, m); int open = posts_free(S);
      for (k = 0; k < m && k < open; k++) {
        int i = who[k].i; st[i] = PLUG; ends[i] = t + P(before_charge); double *v = visit(S, i); if (v && v[V_PLUG] < 0) v[V_PLUG] = t; else if (v && cut[i] > 0 && t - cut[i] > v[V_AGAIN]) v[V_AGAIN] = t - cut[i]; cut[i] = 0;
      }
      if (P(guests) > 0) {                                                    /* personal cars: a part of them needs a charge tonight, more in the cold. One goes on a post while guest_spare others stay free and no robotaxi waits or is on its way */
        int at = t % DAY, from = (((int)P(guest_from) + 18) % 24) * 60, to = (((int)P(guest_to) + 18) % 24) * 60, here = from <= to ? at >= from && at < to : at >= from || at < to;      /* minutes from 6 AM */
        if (at == from) {
          double a = 0; for (int h = 0; h < 24; h++) a += air[h] / 24; double need = P(guests) * P(guest_kwh) * (1 + P(guest_cold) * (a < 20 ? 20 - a : 0)) / P(guest_charge_kwh); int k2 = (int)need + (U(&guest) < need - (int)need);
          for (int q = 0; q < k2 && due_n < 4096; q++) due_night[due_n++] = t / DAY;
          if (measured) totals[10] += k2;
        }
        if (here) while (due_n > 0 && posts_free(S) - count(S, HOME, WAIT_POST) > (int)P(guest_spare)) {
          int g = 0; while (g < S->posts && S->guest_end[g] > 0) g++; if (g == S->posts) break;
          double stay = P(guest_plug) + P(guest_min) * S->slow[hour]; S->guest_end[g] = t + stay; S->guests_on++;
          int late = (int)((t - from) / (double)DAY - due_night[0]); if (measured) { totals[11]++; totals[12] += late < 1; totals[13] += late < 2; if (late > totals[14]) totals[14] = late; totals[15] += stay; }
          for (int q = 1; q < due_n; q++) due_night[q - 1] = due_night[q]; due_n--;
        }
      }
      /* wash bays: cars that are charged first, then a car still in the line for a post, if it is due a wash */
      m = 0; EACH(i, st, WAIT_WASH, n) who[m++] = (Item){ends[i], i};
      in_order(who, m);
      if (P(wash_while_waiting) > 0) { int a = m; EACH(i, st, WAIT_POST, n) if (ww[i]) who[m++] = (Item){gate[i], i}; in_order(who + a, m - a); }
      open = (int)P(wash_bays) - count(S, WASH, WASH);
      for (k = 0; k < m && k < open; k++) {
        int i = who[k].i; double *v = visit(S, i); if (v && st[i] == WAIT_WASH) v[V_WASH_WAIT] = t - ends[i]; else if (v) v[V_WASH_WAIT] = 0;
        st[i] = WASH; ends[i] = t + P(wash_min); if (v) { double over = t - washed[i] - wash_at[i]; v[V_WASH_DUE] = over > 0 ? over : 0; }      /* minutes since the wash came due by the car's own clock, also on the road */
      }
      m = 0; EACH(i, st, WAIT_BAY, n) who[m++] = (Item){ends[i], i};
      in_order(who, m); open = (int)P(service_bays) - count(S, BAY, BAY);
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
        if (st[i] != OUT || (soc[i] > line_at(S, i) + 15 && soc[i] > P(call_by))) continue;
        double drive = way_home(S, i);
        if (soc[i] <= calls_at(S, i, drive)) {
          double spare = (soc[i] - keeps(S, i)) / 100 * cap[i] / S->burn * 60 - drive; S->at_line[i] += tick;
          who[m++] = (Item){P(line_order) == 1 ? -S->at_line[i] : P(line_order) == 2 ? (spare < 10 ? spare - 1e6 : -S->low[i] * 1e3 + spare) : P(line_order) == 3 ? spare - S->low[i] : spare, i};
        }
      } else for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= (P(call_at) > P(call_by) ? P(call_at) : P(call_by))) who[m++] = (Item){soc[i], i};
      if (m) { in_order(who, m); if (P(timing_appointment) > 0) call_to_plan(S, plan, np, who, m, W_BATTERY, 1, m); else for (k = 0; k < m; k++) turn_home(S, who[k].i, W_BATTERY); }
      if (P(open_by) > 0 && P(timing_appointment) <= 0) {                    /* the engine's simple rule: a charger stands open, and no car that drives home or waits here wants it first */
        int spare = posts_free(S) - count(S, HOME, WAIT_POST); for (int i = 0; i < n; i++) if (st[i] >= WAIT_WASH && st[i] <= BAY && soc[i] < top[i] - 3) spare--;
        m = 0; if (spare > 0) for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= P(open_by)) who[m++] = (Item){soc[i], i};
        if (m) { in_order(who, m); for (k = 0; k < m && k < spare; k++) turn_home(S, who[k].i, W_AHEAD); }
      }
      if (P(sensor_book) > 0) {                                              /* dirty sensors: the car is called when they are due, or, with sensor_wait_min, for the next charger that opens within so many minutes, the longest due first */
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && soil[i] >= P(soil_home)) who[m++] = (Item){due_at[i], i};
        if (m && P(sensor_wait_min) > 0 && P(timing_appointment) > 0) { in_order(who, m); call_to_plan(S, plan, np, who, m, W_SENSOR, 0, m); }
        for (int i = 0; i < n; i++) if (st[i] == OUT && soil[i] >= P(soil_home) && t - due_at[i] >= P(sensor_wait_min)) turn_home(S, i, W_SENSOR);
      }
      if (P(look_ahead_h) > 0 && P(timing_appointment) > 0 && t % 5 == 0) {
        double kw_ahead[256], dirt_ahead[256]; int steps = (int)(P(look_ahead_h) * 6), room_all = (int)(P(stalls) + P(posts) + P(wash_bays) + P(service_bays)); if (steps > 255) steps = 255;
        for (int k = 0; k < steps; k++) {                                    /* what a car out will draw in each ten minutes ahead, on average */
          int at = t + 10 * k, h = (6 + at / 60) % 24, d = at / DAY < days ? at / DAY : days - 1; double g = P(peak) * riders[24 * (at / DAY >= days && P(next_day) > 0 ? days + 1 : d) + h]; if (g > P(peak)) g = P(peak);
          double go = g * n, out = go > n - room_all ? go : n - room_all, w = out > 0 ? go / out : 1, cb = fabs(air[h] - 22) - 5; cb = 0.5 + 0.15 * P(cabin) * (cb > 0 ? cb : 0); if (cb > 5) cb = 5;
          double cd = 1 + (air[h] < 5 ? 0.02 * (5 - air[h]) : 0) + (air[h] > 35 ? 0.015 * (air[h] - 35) : 0);
          dirt_ahead[k] = w * mph_work / 6 * 1.609 * P(soil_per_km) * dirt_all[d];
          kw_ahead[k] = w * (drive_kw + cb + P(accessory_kw)) * 1.02 * cd + (1 - w) * (P(standby_kw) < 0 ? (cb + P(accessory_kw)) * cd : P(standby_kw));
        }
        int hold = np - (int)P(ahead_spare_posts); if (hold < 1) hold = 1; look_ahead(S, late, hold, kw_ahead, dirt_ahead, who);
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= P(ahead_max_battery) && late[i] <= t + way_home(S, i) + P(ahead_slack_min)) who[m++] = (Item){late[i], i};
        if (m) { in_order(who, m); call_to_plan(S, plan, np, who, m, W_AHEAD, 0, m); }
        if (P(sensor_book) > 0 && P(soil_early) > 0) {                       /* the same for the sensors: a clean a little ahead of its time, before a rush, like upkeep ahead. Only for a car whose sensors are due before its battery: it must not be a charge in disguise */
          m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && S->dirt_first[i] && soil[i] >= P(soil_early) && late[i] <= t + way_home(S, i) + P(ahead_slack_min)) who[m++] = (Item){late[i], i};
          if (m) { in_order(who, m); call_to_plan(S, plan, np, who, m, W_CLEAN, 0, m); }
        }
      }
      if (P(timer_h) > 0 && P(timing_appointment) > 0) {                     /* a daily check-in waits for an open post too */
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT && t - left[i] >= P(timer_h) * 60) who[m++] = (Item){left[i], i};
        if (m) { in_order(who, m); call_to_plan(S, plan, np, who, m, W_TIMER, 0, m); }
      }
      if (P(wash_calls) > 1 && t % 5 == 0) {                                 /* planned washes: a car whose wash comes due before long is called while chargers and wash bays have room, the one that is due first first */
        int line = 0, room = posts_free(S) - count(S, HOME, HOME) - (int)P(ahead_spare_posts); m = 0;
        for (int i = 0; i < n; i++) { int soon = t - washed[i] >= 0.83 * wash_at[i]; if (st[i] == OUT) { if (soon) who[m++] = (Item){washed[i] + wash_at[i], i}; } else line += st[i] == HOME ? soon : ww[i] || st[i] == WASH; }
        if (room > (int)P(wash_room) - line) room = (int)P(wash_room) - line;
        if (m && room > 0) { in_order(who, m); for (k = 0; k < m && k < room; k++) turn_home(S, who[k].i, W_WASH); }
      }
      double share = (double)tick / DAY; int free = posts_free(S), inbound = count(S, HOME, HOME);
      for (int i = 0; i < n; i++) if (st[i] == OUT) {
        if (P(timer_h) > 0 && t - left[i] >= (P(timer_h) + (P(timing_appointment) > 0 ? P(timer_slack_h) : 0)) * 60) turn_home(S, i, W_TIMER);
        else if (U(&S->rng) < P(fault_trips) * share) turn_home(S, i, W_FAULT);
        else if (P(code_trips) > 0 && code_at[i] < 0 && U(&S->rng) < P(code_trips) * share) code_at[i] = t;
        else if (P(post_fault_trips) > 0 && U(&S->rng) < P(post_fault_trips) * share) { flag[i] = 3; turn_home(S, i, W_CODE); }
        else if (P(flag_trips) > 0 && U(&S->rng) < P(flag_trips) * share) { flag[i] = U(&S->rng) < P(flag_inside) ? 1 : 2; turn_home(S, i, W_FLAG); }
        else if (P(stale_trips) > 0 && t - left[i] >= 75 && t - left[i] < 75 + tick && U(&S->rng) < P(stale_trips)) turn_home(S, i, W_STALE);
        else if (P(sensor_book) <= 0 && inbound + 1 <= 2 * free && (soil[i] >= P(soil_home) || (P(sensor_trips) > 0 && U(&S->rng) < P(sensor_trips) * share))) { turn_home(S, i, W_SENSOR); inbound++; }
        else if (P(wash_calls) > 0 && t - washed[i] >= wash_at[i]) turn_home(S, i, W_WASH);
        else if (P(wash_trip) > 0 && (hour >= 21 || hour < 7) && inbound + 1 <= 2 * free && group[i] == ((t + 360 + 420) / DAY) % wash_days
                 && (P(repeat_washes) > 0 || t - washed[i] > DAY)) { turn_home(S, i, W_WASH); inbound++; }
      }
      /* a third small trouble code: the car that has it longest comes home when a bay is open that no car on its way home needs, or when it has waited long enough */
      if (P(code_trips) > 0) {
        int old = -1, coming = 0; for (int i = 0; i < n; i++) if (code_at[i] >= 0 && st[i] == OUT && (old < 0 || code_at[i] < code_at[old])) old = i;
        EACH(i, st, HOME, n) if (visit(S, i) && (int)visit(S, i)[V_WHY] == W_FAULT) coming++;
        if (old >= 0 && (bays_free(S) - coming > 0 || t - code_at[old] >= P(code_wait_min))) turn_home(S, old, W_FAULT);
      }
      if (P(surge_pct) > 0 && t == m0 + (((int)P(surge_hour) - 6 + 24) % 24) * 60) {
        m = 0; for (int i = 0; i < n; i++) if (st[i] == OUT) who[m++] = (Item){P(surge_empty) > 0 ? U(&S->rng) : soc[i], i};
        in_order(who, m); int want = (int)(n * P(surge_pct) / 100 + 0.5);
        for (k = 0; k < m && k < want; k++) { int i = who[k].i; if (P(surge_empty) > 0 && soc[i] > P(call_at)) soc[i] = P(call_at); turn_home(S, i, W_SURGE); }
      }
    }

    /* the dispatcher, every five minutes */
    if (t % 5 == 0) {
      int out = count(S, OUT, OUT), home = count(S, HOME, HOME), counted = out + (P(count_homebound) > 0 ? home : 0), inside = n - out - home, m = 0;
      int room_all = (int)(P(stalls) + P(posts) + P(wash_bays) + P(service_bays)), want = asked - counted;
      if (P(yard_legal) > 0) {                                                /* lab.yard_excess: cars that rest or wait have the parking stalls alone (six are room to swap a post); an empty post is no parking place */
        int on_posts = count(S, PLUG, UNPLUG), resting = inside - on_posts - count(S, WASH, WASH) - count(S, BAY, BAY), places = (int)(P(stalls) + 6 + P(posts));
        if (resting - (int)P(stalls) > want) want = resting - (int)P(stalls);
        if (home + on_posts + resting - places > want) want = home + on_posts + resting - places;
      }
      if (want > 0) {                                                        /* riders need cars, or the yard is full: ready cars go out */
        /* the engine's order (ottoq_decide_tick, "redeployment", then ottoq_plan_dispatch_tick). While riders lack cars it marks, each minute, as many ready cars as they lack: the fullest first, then
         * by the cars' own numbers. The cars marked first leave first, then the fullest, and among equals any of them. A car keeps its mark until it leaves. A full yard marks no car */
        int cap5 = (int)P(release_per_5min), lack = asked - counted; const double NONE = 1e7;
        if (lack > 0) {
          EACH(i, st, READY, n) if (mark[i] >= NONE) who[m++] = (Item){-floor(soc[i] + 0.5), i};
          in_order(who, m); for (int s = 0, k = 0; s < 5 && lack > 0; s++, lack -= cap5 / 5) for (int q = 0; q < lack && k < m; q++, k++) mark[who[k].i] = t + s;
          m = 0;
        }
        EACH(i, st, READY, n) who[m++] = (Item){mark[i] * 256 + 128 - floor(soc[i] + 0.5) + 0.5 * U(&S->rng), i};
        in_order(who, m);
        for (int k = 0; k < m && k < want && k < cap5; k++) {
          int i = who[k].i; st[i] = OUT; mark[i] = NONE; left[i] = t; work_end[i] = 0; S->low[i] = 0; S->at_line[i] = 0; km[i] = P(home_radius_km) * sqrt(U(&S->rng)); double *v = visit(S, i); if (v) v[V_LEFT] = t; S->visit[i] = -1;
          if (P(drive_back) > 0) { double m = km[i] / P(home_kmh) * 60.0 * (hour == 7 || hour == 8 || hour == 16 || hour == 17 ? 1.4 : 1.0); back[i] = work_end[i] = t + P(drive_back) * (m < 5 ? 5 : m); }      /* the way to the place where it takes its first rider, as long as a way home without delays */
        }
      } else if (((P(night_surplus) > 0 && night) || P(lull) > 0) && counted - asked - 2 > 0) {
        double top = night ? P(surplus_max_battery) : P(lull_max_battery); int parked = count(S, READY, READY) + count(S, WAIT_POST, WAIT_POST) + count(S, WAIT_WASH, WAIT_WASH) + count(S, WAIT_BAY, WAIT_BAY);
        for (int i = 0; i < n; i++) if (st[i] == OUT && soc[i] <= top) who[m++] = (Item){soc[i], i};
        in_order(who, m); int extra = counted - asked - 2, why = night ? W_NIGHT : W_LULL, room;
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
  totals[0] = miles; totals[1] = kwh; totals[2] = busy; totals[3] = held; totals[4] = most_inside; totals[5] = line_max; totals[6] = sessions; totals[7] = soc_out; S->t = total; totals[9] = stock(S, rate, total);
  if (final) for (int i = 0; i < n; i++) {
    double *q = final + 7 * i; q[5] = soil[i]; q[6] = srate[i]; q[0] = st[i]; q[1] = st[i] == CHARGE ? pct_after(S, i, at_pct(table + 101 * model[i], top[i]) - (ends[i] - total) / rate[i]) : soc[i];
    q[2] = total - left[i]; q[3] = (total - washed[i]) / wash_at[i]; q[4] = st[i] == HOME ? ends[i] - total : 0;
  }
  int nv = S->nvisits;
  free(S->guest_end); free(mark); free(cap); free(top); free(ends); free(gate); free(left); free(washed); free(work_end); free(speed); free(active); free(scalar); free(noise); free(plan); free(began); free(cut); free(till); free(rate); free(late); free(quick); free(uses); free(st); free(ww); free(wb); free(early); free(mine); free(day_air); free(vi); free(group); free(S->low); free(S->at_line); free(who); free(km); free(ride_left); free(wash_at); free(flag); free(strike); free(late_min); free(stands); free(code_at); free(soil); free(srate); free(state); free(back); free(road); free(went); free(idle);
  return nv;
}

"""The utility's power cap, carried down to every charger: what the site may draw, and what each plan may take of it.

grid/openadr3_ven.py turns the utility's OpenADR 3 events into the site's import limit over time (``import_limits``):
non-overlapping segments, each with a limit in watts, the contract maximum wherever no event applies. Until this module
that timeline went nowhere. The charger back end shared one fixed number (``site_import_limit_w``) across the plugs and
sent each charge plan as it came, so a capacity event from the utility changed nothing at the chargers, and plans that
were each fine alone could add up past the site's service.

Three decisions, pure functions with no I/O, so they are tested without a network and csms_server.py applies them:

1. **The safe default follows the cap** (``default_profile_for_cap``). The TxDefaultProfile a station falls back to when
   OTTO-Q goes quiet is the per-EVSE share of the cap *as it will be*, sent as an ``Absolute`` schedule whose periods
   step with the utility's events. A station that loses its link at 13:55 still drops to the event's share at 14:00.
   Past the last known segment the last period holds, which is the conservative choice when that segment is an event
   that runs on. With no event in sight the profile is the plain ``Relative`` share it always was. Stations hold a
   limited number of periods (OCPP 2.0.1 ``ChargingScheduleMaxPeriods``, configured per charger); when the timeline has
   more, the shortest neighbouring pair is merged at the lower limit, so merging never raises a limit.

2. **A new plan fits what is left** (``clip_to_headroom``). Before a plan goes to a plug, every interval of it is held to
   the cap minus what the plans already leased on the other plugs take in that interval. Plans already sent keep what
   they were given: clipping the newcomer keeps the floor predictable, and the planner learns from the returned report
   that the car got less than it asked.

3. **When the cap drops below what is promised, every plan sheds in proportion** (``shed``). A capacity event can arrive
   after plans were sent. In each interval where the plans in force add up past the new cap, each is scaled by
   cap / total, the fair cut when nothing says one vehicle matters more. Only the plans that change are returned, to be
   sent again with the same lease end.

Every time comparison is conservative to the second: a schedule period starts on a whole second, so where a cap boundary
falls inside a second the lower of the two limits covers that whole second.

Watts only. The depot's chargers are DC fast chargers rated in watts (30 ABB Terra HP 350 active in the twin, read
2026-12-11), so a schedule in amps is refused here rather than guessed at with a voltage.
"""
from __future__ import annotations

import datetime as dt
import math
from dataclasses import dataclass
from typing import Any, Iterable, Mapping

UTC = dt.timezone.utc
DEFAULT_MAX_PERIODS = 24     # what most chargers report for ChargingScheduleMaxPeriods; set it from each model's report
FAR = dt.datetime(9999, 1, 1, tzinfo=UTC)


class CapError(ValueError):
    """The cap or a schedule cannot be used as given."""


# ---------------------------------------------------------------------------------------------------------------------
# the cap
# ---------------------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Segment:
    start: dt.datetime
    end: dt.datetime
    limit_w: float
    event_id: str | None = None


@dataclass(frozen=True)
class Cap:
    """The site's import limit over time. Before the first segment nothing is known (``at`` refuses); after the last,
    the last segment's limit holds."""
    segments: tuple[Segment, ...]
    contract_max_w: float

    @classmethod
    def from_import_limits(cls, doc: Mapping[str, Any]) -> "Cap":
        """grid.openadr3_ven.Ven.import_limits() output -> a Cap. Checked: contiguous, ordered, non-negative."""
        segs = tuple(Segment(_ts(s["start"]), _ts(s["end"]), float(s["limit_w"]), s.get("event_id"))
                     for s in doc.get("segments") or [])
        if not segs:
            raise CapError("an import-limit timeline with no segments")
        for s in segs:
            if s.end <= s.start:
                raise CapError(f"a segment that ends before it starts: {s}")
            if s.limit_w < 0 or not math.isfinite(s.limit_w):
                raise CapError(f"a segment with a limit that is not a power: {s.limit_w}")
        for a, b in zip(segs, segs[1:]):
            if a.end != b.start:
                raise CapError(f"segments leave a gap or overlap at {a.end.isoformat()}")
        return cls(segs, float(doc["contract_max_w"]))

    @classmethod
    def flat(cls, limit_w: float, *, start: dt.datetime) -> "Cap":
        return cls((Segment(start, start + dt.timedelta(days=1), float(limit_w)),), float(limit_w))

    @property
    def start(self) -> dt.datetime:
        return self.segments[0].start

    def at(self, t: dt.datetime) -> float:
        if t < self.start:
            raise CapError("the cap is not known before its first segment")
        for s in self.segments:
            if s.start <= t < s.end:
                return s.limit_w
        return self.segments[-1].limit_w

    def lowest(self, a: dt.datetime, b: dt.datetime) -> float:
        """The lowest limit anywhere in [a, b)."""
        if b <= a:
            raise CapError("an empty interval")
        vals = [s.limit_w for s in self.segments if s.start < b and s.end > a]
        if b > self.segments[-1].end:
            vals.append(self.segments[-1].limit_w)
        if a < self.start:
            raise CapError("the cap is not known before its first segment")
        return min(vals)

    def boundaries(self) -> list[dt.datetime]:
        return [s.start for s in self.segments] + [self.segments[-1].end]

    @property
    def has_events(self) -> bool:
        return any(s.event_id is not None or s.limit_w < self.contract_max_w for s in self.segments)


# ---------------------------------------------------------------------------------------------------------------------
# 1. the safe default follows the cap
# ---------------------------------------------------------------------------------------------------------------------
def default_profile_for_cap(cap: Cap, evse_count: int, *, now: dt.datetime, profile_id: int = 1,
                            max_periods: int = DEFAULT_MAX_PERIODS, floor_w: float = 0.0) -> dict[str, Any]:
    """The TxDefaultProfile (wire shape, as charging_policy.safe_default_profile) for this cap, starting ``now``."""
    if evse_count <= 0:
        raise CapError("a safe default needs at least one EVSE")
    if max_periods < 1:
        raise CapError("a station holds at least one period")
    if not cap.has_events:
        share = max(floor_w, cap.at(max(now, cap.start)) / evse_count)
        return _profile(profile_id, "Relative", None, [(0, share)])
    if now < cap.start:
        raise CapError("the cap starts after now: poll the utility again before installing a default")
    start = _floor_s(now)
    periods: list[tuple[int, float]] = []
    cuts = sorted({0, *(_off(start, t, up=False) for t in cap.boundaries() if t > start)})
    for i, o in enumerate(cuts):
        a = start + dt.timedelta(seconds=o)
        b = start + dt.timedelta(seconds=cuts[i + 1]) if i + 1 < len(cuts) else a + dt.timedelta(seconds=1)
        last = i + 1 == len(cuts)
        limit = cap.at(a) if last else cap.lowest(a, b)
        share = max(floor_w, limit / evse_count)
        if periods and periods[-1][1] == round(share, 1):
            continue
        periods.append((o, round(share, 1)))
    periods = _merge_to(periods, max_periods)
    return _profile(profile_id, "Absolute", _iso(start), periods)


def _merge_to(periods: list[tuple[int, float]], n: int) -> list[tuple[int, float]]:
    """Merge the shortest neighbouring pair at the lower limit until at most n periods are left. The final period has
    no end, so it is never the 'shortest'; merging into it can only lower it."""
    periods = list(periods)
    while len(periods) > n:
        lengths = [periods[i + 1][0] - periods[i][0] for i in range(len(periods) - 1)]
        i = min(range(len(lengths)), key=lambda k: (lengths[k] + (lengths[k + 1] if k + 1 < len(lengths) else 0), k))
        merged = (periods[i][0], min(periods[i][1], periods[i + 1][1]))
        periods[i:i + 2] = [merged]
        if i > 0 and periods[i - 1][1] == merged[1]:
            periods[i - 1:i + 1] = [periods[i - 1]]
        if i + 1 < len(periods) and periods[i + 1][1] == periods[i][1]:
            periods[i:i + 2] = [periods[i]]
    return periods


def _profile(pid: int, kind: str, start: str | None, periods: list[tuple[int, float]]) -> dict[str, Any]:
    sched: dict[str, Any] = {"id": pid, "chargingRateUnit": "W",
                             "chargingSchedulePeriod": [{"startPeriod": o, "limit": round(w, 1)} for o, w in periods]}
    if start is not None:
        sched["startSchedule"] = start
    return {"id": pid, "stackLevel": 0, "chargingProfilePurpose": "TxDefaultProfile",
            "chargingProfileKind": kind, "chargingSchedule": [sched]}


# ---------------------------------------------------------------------------------------------------------------------
# schedules as step functions
# ---------------------------------------------------------------------------------------------------------------------
@dataclass(frozen=True)
class Steps:
    """A contract ``charging_schedule`` (optionally leased) as absolute pieces [a, b) -> W."""
    start: dt.datetime
    pieces: tuple[tuple[dt.datetime, dt.datetime, float], ...]

    @classmethod
    def of(cls, sched: Mapping[str, Any]) -> "Steps":
        if str(sched.get("charging_rate_unit", "W")) != "W":
            raise CapError("only watt schedules can be held to a site cap")
        start = _ts(sched["start_schedule"])
        periods = sorted((int(p["start_period_s"]), float(p["limit"])) for p in sched["periods"])
        if not periods or periods[0][0] != 0:
            raise CapError("a charging schedule starts with a period at 0 s")
        end = start + dt.timedelta(seconds=int(sched["duration_s"])) if sched.get("duration_s") else FAR
        out = []
        for i, (o, w) in enumerate(periods):
            a = start + dt.timedelta(seconds=o)
            b = start + dt.timedelta(seconds=periods[i + 1][0]) if i + 1 < len(periods) else end
            b = min(b, end)
            if b > a:
                out.append((a, b, w))
        return cls(start, tuple(out))

    @property
    def end(self) -> dt.datetime:
        return self.pieces[-1][1] if self.pieces else self.start

    def at(self, t: dt.datetime) -> float:
        for a, b, w in self.pieces:
            if a <= t < b:
                return w
        return 0.0

    def highest(self, a: dt.datetime, b: dt.datetime) -> float:
        return max([w for x, y, w in self.pieces if x < b and y > a] or [0.0])

    def boundaries(self) -> set[dt.datetime]:
        return {t for a, b, _ in self.pieces for t in (a, b) if t != FAR}


def _rebuild(sched: Mapping[str, Any], steps: Steps, limit_for, extra_cuts: Iterable[dt.datetime]) -> dict[str, Any]:
    """The schedule again, with each whole-second interval's limit replaced by ``limit_for(a, b, old)``."""
    start = steps.start
    end_off = None if steps.end == FAR else _off(start, steps.end, up=True)
    cuts = {0}
    for t in set(extra_cuts) | steps.boundaries():
        if start < t and (steps.end == FAR or t < steps.end):
            cuts.add(_off(start, t, up=False))
            cuts.add(_off(start, t, up=True))
    cuts = sorted(c for c in cuts if end_off is None or c < end_off)
    periods: list[dict[str, Any]] = []
    for i, o in enumerate(cuts):
        a = start + dt.timedelta(seconds=o)
        b = (start + dt.timedelta(seconds=cuts[i + 1]) if i + 1 < len(cuts)
             else (start + dt.timedelta(seconds=end_off) if end_off is not None else None))
        if b is None:      # an unleased schedule's open tail: its last limit, held to the cap from here on
            old = steps.at(a)
            w = limit_for(a, None, old)
        else:
            old = steps.highest(a, b)
            w = limit_for(a, b, old)
        w = round(max(0.0, min(old, w)), 1)
        if periods and periods[-1]["limit"] == w:
            continue
        periods.append({"start_period_s": o, "limit": w})
    return {**sched, "periods": periods}


# ---------------------------------------------------------------------------------------------------------------------
# 2. a new plan fits what is left
# ---------------------------------------------------------------------------------------------------------------------
def clip_to_headroom(sched: Mapping[str, Any], cap: Cap, others: Iterable[Mapping[str, Any]]) -> tuple[dict, dict]:
    """Hold one plan's schedule to the cap minus the other plugs' leased plans. Returns (schedule, report)."""
    mine = Steps.of(sched)
    if mine.start < cap.start:
        raise CapError("this plan starts before the cap is known: poll the utility again first")
    rest = [Steps.of(o) for o in others]
    cuts = set(cap.boundaries()) | {t for s in rest for t in s.boundaries()}
    cut_w = 0.0

    def limit_for(a, b, old):
        nonlocal cut_w
        b = b or FAR       # an open tail is held to the lowest cap and the busiest neighbours from here on
        room = cap.lowest(a, b) - sum(s.highest(a, b) for s in rest)
        cut_w = max(cut_w, old - max(0.0, room))
        return room

    out = _rebuild(sched, mine, limit_for, cuts)
    delivered_before = _wh(mine)
    delivered_after = _wh(Steps.of(out))
    return out, {"clipped": cut_w > 0.05, "largest_cut_w": round(max(0.0, cut_w), 1),
                 "wh_lost_in_lease": None if delivered_before is None else round(delivered_before - delivered_after, 1)}


# ---------------------------------------------------------------------------------------------------------------------
# 3. when the cap drops below what is promised
# ---------------------------------------------------------------------------------------------------------------------
def shed(cap: Cap, leased: Mapping[Any, Mapping[str, Any]]) -> dict[Any, dict[str, Any]]:
    """Scale every leased plan in proportion wherever their total passes the cap. Returns only the plans that changed."""
    steps = {k: Steps.of(s) for k, s in leased.items()}
    cuts = set(cap.boundaries()) | {t for s in steps.values() for t in s.boundaries()}
    changed: dict[Any, dict[str, Any]] = {}
    for k, sched in leased.items():
        mine = steps[k]

        def limit_for(a, b, old):
            b = b or FAR
            if b <= cap.start:          # before the cap is known nothing is changed
                return old
            a2 = max(a, cap.start)
            total = sum(s.highest(a2, b) for s in steps.values())
            limit = cap.lowest(a2, b)
            if total <= limit or total == 0:
                return old
            return old * limit / total

        new = _rebuild(sched, mine, limit_for, cuts)
        if [(p["start_period_s"], p["limit"]) for p in new["periods"]] != \
                [(int(p["start_period_s"]), round(float(p["limit"]), 1)) for p in sorted(sched["periods"], key=lambda p: int(p["start_period_s"]))]:
            changed[k] = new
    return changed


def total_at(leased: Iterable[Mapping[str, Any]], t: dt.datetime) -> float:
    return sum(Steps.of(s).at(t) for s in leased)


# ---------------------------------------------------------------------------------------------------------------------
def _wh(s: Steps) -> float | None:
    if s.end == FAR:
        return None
    return sum(w * (b - a).total_seconds() / 3600.0 for a, b, w in s.pieces)


def _off(start: dt.datetime, t: dt.datetime, *, up: bool) -> int:
    x = (t - start).total_seconds()
    return int(math.ceil(x) if up else math.floor(x))


def _floor_s(t: dt.datetime) -> dt.datetime:
    return t.replace(microsecond=0)


def _ts(s: str) -> dt.datetime:
    t = dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    if t.tzinfo is None:
        raise CapError(f"a timestamp carries its offset: {s}")
    return t


def _iso(t: dt.datetime) -> str:
    return t.astimezone(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")

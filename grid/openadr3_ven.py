"""OpenADR 3 client (a VEN) for one depot: utility events in, a site import-limit timeline out.

What it does
  * Reads events from a VTN (GET /events, paged, OAuth 2 client credentials at /auth/token)
    or takes them pushed to a subscription webhook (`handle_notification`).
  * Keeps each event by id, ignores an older copy (modificationDateTime), drops deleted and
    finished events.
  * Turns IMPORT_CAPACITY_LIMIT payloads into a timeline of site import limits in watts, from
    now to a horizon, with the depot's own contracted maximum filling every gap and capping
    every value. That timeline is what the charger back end's safe default and the planner use.
  * Keeps PRICE payloads as a price timeline, grid alerts as a list, and anything it can't use
    safely as a problem a person should see.

Rules it follows (see grid/README.md for sources and what is interpretation)
  * An interval with no intervalPeriod of its own starts where the one before it ended, in the
    order the event lists them, at the event's default duration. Interval ids are not used for
    order (the spec says an id "is not a sequence number").
  * A start of 0001-01-01 means now: the moment this VEN first saw that version of the event.
    A duration of P9999Y means until cancelled.
  * Where events overlap, the one with the lowest priority number wins; no priority ranks below
    every number; equal priorities take the lower limit.
  * A limit with no units, or units it doesn't know, is never guessed: the event is listed as a
    problem and the window keeps the contracted maximum.
  * randomizeStart is not applied to import limits: starting a cap at the earliest moment is
    always inside what the utility asked for.

Standard library only, so it runs anywhere the depot's edge box runs Python.
"""
from __future__ import annotations

import dataclasses
import datetime as dt
import json
import re
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Callable, Iterable

UTC = dt.timezone.utc
NOW_SENTINELS = ("0001-01-01", "0001-01-01T00:00:00")
FOREVER = dt.timedelta(days=3_000 * 365)  # P9999Y: far past any horizon, still inside datetime range
UNIT_TO_W = {"W": 1.0, "KW": 1_000.0, "MW": 1_000_000.0}

# The OpenAPI pattern for an ISO 8601 duration (OpenADR 3 schema `duration`).
_DURATION = re.compile(
    r"^(-?)P(?=\d|T\d)(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)([DW]))?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?)?$"
)


class EventError(ValueError):
    """An event, or part of one, this VEN refuses to act on. The message says why."""


def parse_duration(text: str | None) -> dt.timedelta | None:
    """ISO 8601 duration to a timedelta. P9999Y is 'until cancelled'.

    Years and months have no fixed length, so any other Y or M is refused rather than guessed.
    """
    if text is None:
        return None
    m = _DURATION.match(text)
    if not m:
        raise EventError(f"not an ISO 8601 duration: {text!r}")
    neg, years, months, dw, dw_unit, hours, minutes, seconds = m.groups()
    if neg:
        raise EventError(f"negative duration: {text!r}")
    if years == "9999" and not any((months, dw, hours, minutes, seconds)):
        return FOREVER
    if years or months:
        raise EventError(f"years or months have no fixed length: {text!r}")
    days = int(dw or 0) * (7 if dw_unit == "W" else 1)
    return dt.timedelta(days=days, hours=int(hours or 0), minutes=int(minutes or 0), seconds=float(seconds or 0))


def parse_time(text: str | None, now: dt.datetime) -> dt.datetime | None:
    if text is None:
        return None
    if text in NOW_SENTINELS:
        return now
    try:
        t = dt.datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError as e:
        raise EventError(f"not an RFC 3339 time: {text!r}") from e
    if t.tzinfo is None:
        raise EventError(f"time without an offset: {text!r}")
    if t.year == 1 and t.month == 1 and t.day == 1:
        return now
    return t.astimezone(UTC)


@dataclasses.dataclass(frozen=True)
class Window:
    start: dt.datetime
    end: dt.datetime  # end may be start + FOREVER, clipped by callers

    def overlaps(self, a: dt.datetime, b: dt.datetime) -> bool:
        return self.start < b and a < self.end


@dataclasses.dataclass(frozen=True)
class Piece:
    """One interval's value of one payload type."""
    event_id: str
    priority: float  # lower wins; None becomes +inf
    window: Window
    payload_type: str
    values: tuple
    units: str | None
    currency: str | None


def expand_event(event: dict, first_seen: dt.datetime) -> tuple[list[Piece], list[str]]:
    """An event's intervals laid out in time. Returns (pieces, problems)."""
    problems: list[str] = []
    eid = str(event.get("id") or event.get("eventName") or "?")
    prio = event.get("priority")
    priority = float("inf") if prio is None else float(prio)
    descriptors = {d.get("payloadType"): d for d in (event.get("payloadDescriptors") or []) if isinstance(d, dict)}
    period = event.get("intervalPeriod") or {}
    default_start = parse_time(period.get("start"), first_seen)
    default_dur = parse_duration(period.get("duration"))
    if default_dur is None and event.get("duration"):
        default_dur = parse_duration(event.get("duration"))
    pieces: list[Piece] = []
    cursor = default_start
    for iv in event.get("intervals") or []:
        own = iv.get("intervalPeriod") or {}
        start = parse_time(own.get("start"), first_seen) if own.get("start") else cursor
        dur = parse_duration(own.get("duration")) if own.get("duration") else default_dur
        if start is None or dur is None:
            problems.append(f"{eid}: interval {iv.get('id')} has no start or duration")
            continue
        end = start + dur
        cursor = end
        for p in iv.get("payloads") or []:
            ptype = p.get("type")
            d = descriptors.get(ptype) or {}
            pieces.append(Piece(eid, priority, Window(start, end), ptype, tuple(p.get("values") or ()),
                                d.get("units"), d.get("currency")))
    return pieces, problems


def limit_watts(piece: Piece) -> float:
    if not piece.values:
        raise EventError(f"{piece.event_id}: {piece.payload_type} has no value")
    v = piece.values[0]
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise EventError(f"{piece.event_id}: {piece.payload_type} value is not a number: {v!r}")
    if piece.units is None:
        raise EventError(f"{piece.event_id}: {piece.payload_type} has no units, so the size is unknown")
    factor = UNIT_TO_W.get(str(piece.units).upper())
    if factor is None:
        raise EventError(f"{piece.event_id}: {piece.payload_type} units {piece.units!r} are not a power unit")
    if v < 0:
        raise EventError(f"{piece.event_id}: negative import limit {v}")
    return float(v) * factor


@dataclasses.dataclass(frozen=True)
class Segment:
    start: dt.datetime
    end: dt.datetime
    limit_w: float
    event_id: str | None  # None: the depot's own contracted maximum
    priority: float | None


class Ven:
    """The depot's view of its utility program. Feed it events; ask it for the limit timeline."""

    def __init__(self, contract_max_w: float, *, clock: Callable[[], dt.datetime] | None = None):
        if contract_max_w <= 0:
            raise ValueError("contract_max_w must be positive")
        self.contract_max_w = float(contract_max_w)
        self.clock = clock or (lambda: dt.datetime.now(UTC))
        self.events: dict[str, dict] = {}
        self.first_seen: dict[str, dt.datetime] = {}
        self.versions: dict[str, str] = {}
        self.log: list[dict] = []  # what happened to every event, in order

    # ---- intake -------------------------------------------------------------------------------
    def take(self, event: dict) -> str:
        """Add or update one event. Returns new, updated, stale or same."""
        eid = event.get("id")
        if not eid:
            raise EventError("event without an id")
        version = str(event.get("modificationDateTime") or "")
        old = self.versions.get(eid)
        now = self.clock()
        if old is not None and version and old and _vtime(version) < _vtime(old):
            outcome = "stale"
        elif old is not None and version == old:
            outcome = "same"
        else:
            outcome = "updated" if eid in self.events else "new"
            self.events[eid] = event
            self.versions[eid] = version
            self.first_seen[eid] = now
        self.log.append({"at": now.isoformat(), "event": eid, "outcome": outcome})
        return outcome

    def take_all(self, events: Iterable[dict], *, complete: bool = False) -> dict[str, int]:
        """Take a batch. With complete=True (a full poll of the program), events not in it are dropped."""
        counts: dict[str, int] = {}
        seen = set()
        for e in events:
            o = self.take(e)
            seen.add(e.get("id"))
            counts[o] = counts.get(o, 0) + 1
        if complete:
            for eid in [k for k in self.events if k not in seen]:
                self.drop(eid, "not in the VTN's list")
                counts["dropped"] = counts.get("dropped", 0) + 1
        return counts

    def drop(self, eid: str, why: str) -> None:
        if self.events.pop(eid, None) is not None:
            self.versions.pop(eid, None)
            self.first_seen.pop(eid, None)
            self.log.append({"at": self.clock().isoformat(), "event": eid, "outcome": "dropped", "why": why})

    def handle_notification(self, body: dict) -> str:
        """A subscription callback's body. Only EVENT objects are used."""
        if body.get("objectType") != "EVENT":
            return "ignored"
        op = body.get("operation")
        obj = body.get("object") or {}
        if op == "DELETE":
            self.drop(str(obj.get("id")), "deleted by the VTN")
            return "dropped"
        if op in ("CREATE", "UPDATE", "READ"):
            return self.take(obj)
        return "ignored"

    def prune(self) -> list[str]:
        """Forget events whose last interval has ended."""
        now = self.clock()
        gone = []
        for eid, ev in list(self.events.items()):
            try:
                pieces, _ = expand_event(ev, self.first_seen[eid])
            except EventError:
                continue
            if pieces and max(p.window.end for p in pieces) <= now:
                self.drop(eid, "finished")
                gone.append(eid)
        return gone

    # ---- outputs ------------------------------------------------------------------------------
    def _pieces(self) -> tuple[list[Piece], list[str]]:
        out, problems = [], []
        for eid, ev in self.events.items():
            try:
                p, probs = expand_event(ev, self.first_seen[eid])
            except EventError as e:
                problems.append(f"{eid}: {e}")
                continue
            out.extend(p)
            problems.extend(probs)
        return out, problems

    def import_limits(self, horizon: dt.timedelta = dt.timedelta(hours=24)) -> dict:
        """The site import limit from now to now + horizon, as non-overlapping segments."""
        now = self.clock()
        end = now + horizon
        pieces, problems = self._pieces()
        limits: list[tuple[Piece, float]] = []
        for p in pieces:
            if p.payload_type != "IMPORT_CAPACITY_LIMIT" or not p.window.overlaps(now, end):
                continue
            try:
                limits.append((p, limit_watts(p)))
            except EventError as e:
                problems.append(str(e))
        cuts = {now, end}
        for p, _ in limits:
            cuts.update(t for t in (p.window.start, p.window.end) if now < t < end)
        times = sorted(cuts)
        segs: list[Segment] = []
        for a, b in zip(times, times[1:]):
            live = [(p, w) for p, w in limits if p.window.overlaps(a, b)]
            if live:
                best = min(p.priority for p, _ in live)
                p, w = min(((p, w) for p, w in live if p.priority == best), key=lambda x: x[1])
                seg = Segment(a, b, min(w, self.contract_max_w), p.event_id,
                              None if best == float("inf") else best)
            else:
                seg = Segment(a, b, self.contract_max_w, None, None)
            if segs and segs[-1].end == a and (segs[-1].limit_w, segs[-1].event_id) == (seg.limit_w, seg.event_id):
                segs[-1] = dataclasses.replace(segs[-1], end=b)
            else:
                segs.append(seg)
        return {"as_of": now.isoformat(), "contract_max_w": self.contract_max_w,
                "segments": [_seg_json(s) for s in segs], "problems": problems}

    def limit_at(self, t: dt.datetime | None = None) -> float:
        """The import limit in force at t (default now)."""
        t = t or self.clock()
        now = self.clock()
        horizon = max(t - now, dt.timedelta(0)) + dt.timedelta(seconds=1)
        for s in self.import_limits(horizon)["segments"]:
            if _t(s["start"]) <= t < _t(s["end"]):
                return s["limit_w"]
        return self.contract_max_w

    def prices(self, horizon: dt.timedelta = dt.timedelta(hours=24)) -> list[dict]:
        now = self.clock()
        pieces, _ = self._pieces()
        out = [{"start": p.window.start.isoformat(), "end": min(p.window.end, now + horizon).isoformat(),
                "price": p.values[0] if p.values else None, "currency": p.currency, "units": p.units,
                "event_id": p.event_id}
               for p in pieces if p.payload_type == "PRICE" and p.window.overlaps(now, now + horizon)]
        return sorted(out, key=lambda r: r["start"])

    def alerts(self) -> list[dict]:
        now = self.clock()
        pieces, _ = self._pieces()
        return [{"type": p.payload_type, "start": p.window.start.isoformat(), "end": p.window.end.isoformat()
                 if p.window.end - p.window.start < FOREVER else None,
                 "text": p.values[0] if p.values else None, "event_id": p.event_id}
                for p in pieces if str(p.payload_type).startswith("ALERT_") and p.window.end > now]


def _vtime(v: str) -> dt.datetime:
    try:
        t = dt.datetime.fromisoformat(v.replace("Z", "+00:00"))
        return t if t.tzinfo else t.replace(tzinfo=UTC)
    except ValueError:
        return dt.datetime.min.replace(tzinfo=UTC)


def _t(s: str) -> dt.datetime:
    return dt.datetime.fromisoformat(s)


def _seg_json(s: Segment) -> dict:
    return {"start": s.start.isoformat(), "end": s.end.isoformat(), "limit_w": s.limit_w,
            "event_id": s.event_id, "priority": s.priority}


# ---- talking to a VTN ---------------------------------------------------------------------------

class VtnError(RuntimeError):
    pass


class VtnClient:
    """Polls a VTN for one program's events. OAuth 2 client credentials; HTTPS unless loopback."""

    PAGE = 50  # the schema's maximum `limit`

    def __init__(self, base_url: str, client_id: str, client_secret: str, program_id: str, *,
                 timeout_s: float = 10.0, opener: Callable[..., Any] | None = None,
                 clock: Callable[[], dt.datetime] | None = None):
        u = urllib.parse.urlparse(base_url)
        loopback = u.hostname in ("127.0.0.1", "localhost", "::1")
        if u.scheme != "https" and not (u.scheme == "http" and loopback):
            raise ValueError("a VTN must be reached over https (http only on loopback, for tests)")
        self.base = base_url.rstrip("/")
        self.client_id, self.client_secret = client_id, client_secret
        self.program_id = program_id
        self.timeout_s = timeout_s
        self.open = opener or urllib.request.urlopen
        self.clock = clock or (lambda: dt.datetime.now(UTC))
        self._token: str | None = None
        self._token_until = dt.datetime.min.replace(tzinfo=UTC)
        self.last_ok: dt.datetime | None = None

    def _request(self, req: urllib.request.Request) -> Any:
        try:
            with self.open(req, timeout=self.timeout_s) as r:
                return json.loads(r.read() or b"null")
        except urllib.error.HTTPError as e:
            raise VtnError(f"{req.get_method()} {req.full_url}: HTTP {e.code}") from None
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
            raise VtnError(f"{req.get_method()} {req.full_url}: {e}") from None

    def token(self) -> str:
        if self._token and self.clock() < self._token_until:
            return self._token
        body = urllib.parse.urlencode({"grant_type": "client_credentials", "client_id": self.client_id,
                                       "client_secret": self.client_secret}).encode()
        req = urllib.request.Request(self.base + "/auth/token", data=body, method="POST",
                                     headers={"Content-Type": "application/x-www-form-urlencoded"})
        r = self._request(req)
        if not isinstance(r, dict) or not r.get("access_token"):
            raise VtnError("token endpoint gave no access_token")
        self._token = r["access_token"]
        life = float(r.get("expires_in") or 300)
        self._token_until = self.clock() + dt.timedelta(seconds=max(life - 30, 1))
        return self._token

    def events(self) -> list[dict]:
        """Every event in the program, all pages. Raises VtnError on any failure (never a partial list)."""
        out: list[dict] = []
        skip = 0
        retried = False
        while True:
            q = urllib.parse.urlencode({"programID": self.program_id, "skip": skip, "limit": self.PAGE})
            req = urllib.request.Request(f"{self.base}/events?{q}",
                                         headers={"Authorization": f"Bearer {self.token()}",
                                                  "Accept": "application/json"})
            try:
                page = self._request(req)
            except VtnError as e:
                if "HTTP 401" in str(e) and not retried:  # token revoked early: get a new one once
                    self._token, retried = None, True
                    continue
                raise
            if not isinstance(page, list):
                raise VtnError("GET /events did not return a list")
            out.extend(page)
            if len(page) < self.PAGE:
                break
            skip += len(page)
        self.last_ok = self.clock()
        return out


def poll_once(ven: Ven, vtn: VtnClient) -> dict:
    """One poll. A failed poll changes nothing: the events already held stay in force."""
    try:
        counts = ven.take_all(vtn.events(), complete=True)
    except VtnError as e:
        return {"ok": False, "error": str(e), "last_ok": vtn.last_ok.isoformat() if vtn.last_ok else None}
    ven.prune()
    return {"ok": True, "counts": counts}

"""OpenADR 3 VEN: events to a site import-limit timeline, and polling a fake VTN over HTTP."""
import datetime as dt
import json
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

import pytest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from openadr3_ven import (EventError, Ven, VtnClient, parse_duration, poll_once)  # noqa: E402

UTC = dt.timezone.utc
T0 = dt.datetime(2026, 12, 14, 20, 0, tzinfo=UTC)  # 2:00 PM CT
SITE_W = 10_500_000  # 30 x 350 kW, the twin depot's contracted maximum in these tests


class Clock:
    def __init__(self, t):
        self.t = t

    def __call__(self):
        return self.t


def ev(eid, start, dur, values, *, units="KW", ptype="IMPORT_CAPACITY_LIMIT", priority=None,
       modified="2026-12-14T19:00:00Z", periods=None):
    e = {"id": eid, "programID": "depot-flex", "objectType": "EVENT",
         "createdDateTime": "2026-12-14T19:00:00Z", "modificationDateTime": modified,
         "intervalPeriod": {"start": start, "duration": dur},
         "payloadDescriptors": [{"objectType": "EVENT_PAYLOAD_DESCRIPTOR", "payloadType": ptype, "units": units}],
         "intervals": [{"id": 0, "payloads": [{"type": ptype, "values": [v]}]} for v in values]}
    if priority is not None:
        e["priority"] = priority
    if periods:
        for iv, p in zip(e["intervals"], periods):
            if p:
                iv["intervalPeriod"] = p
    if units is None:
        del e["payloadDescriptors"][0]["units"]
    return e


def segs(ven, hours=6):
    return [(s["start"][11:16], s["end"][11:16], s["limit_w"], s["event_id"])
            for s in ven.import_limits(dt.timedelta(hours=hours))["segments"]]


def test_durations():
    assert parse_duration("PT1H") == dt.timedelta(hours=1)
    assert parse_duration("P1DT30M") == dt.timedelta(days=1, minutes=30)
    assert parse_duration("P2W") == dt.timedelta(days=14)
    assert parse_duration("PT0.5S") == dt.timedelta(seconds=0.5)
    assert parse_duration("P9999Y") > dt.timedelta(days=365 * 1000)
    for bad in ("P1M", "P1Y", "-PT1H", "1H", "P"):
        with pytest.raises(EventError):
            parse_duration(bad)


def test_no_events_means_the_contracted_maximum():
    ven = Ven(SITE_W, clock=Clock(T0))
    assert segs(ven) == [("20:00", "02:00", SITE_W, None)]


def test_consecutive_intervals_follow_one_another_in_listed_order():
    # A two-step cap from 3 PM CT: 6 MW for an hour, then 8 MW for an hour (intervals share id 0, as
    # the OpenADR DER guide's own example does; order comes from the list, not the id).
    ven = Ven(SITE_W, clock=Clock(T0))
    ven.take(ev("e1", "2026-12-14T21:00:00Z", "PT1H", [6000, 8000]))
    assert segs(ven) == [("20:00", "21:00", SITE_W, None), ("21:00", "22:00", 6e6, "e1"),
                         ("22:00", "23:00", 8e6, "e1"), ("23:00", "02:00", SITE_W, None)]
    assert ven.limit_at(T0 + dt.timedelta(minutes=90)) == 6e6
    assert ven.limit_at(T0 + dt.timedelta(hours=2, minutes=1)) == 8e6


def test_an_interval_may_carry_its_own_period():
    ven = Ven(SITE_W, clock=Clock(T0))
    ven.take(ev("e1", "2026-12-14T21:00:00Z", "PT1H", [6000, 7000],
                periods=[None, {"start": "2026-12-14T23:30:00Z", "duration": "PT30M"}]))
    assert segs(ven) == [("20:00", "21:00", SITE_W, None), ("21:00", "22:00", 6e6, "e1"),
                         ("22:00", "23:30", SITE_W, None), ("23:30", "00:00", 7e6, "e1"),
                         ("00:00", "02:00", SITE_W, None)]


def test_now_and_until_cancelled():
    clock = Clock(T0)
    ven = Ven(SITE_W, clock=clock)
    ven.take(ev("grid", "0001-01-01T00:00:00", "P9999Y", [4.2], units="MW"))
    clock.t = T0 + dt.timedelta(minutes=5)
    assert segs(ven, 1) == [("20:05", "21:05", 4.2e6, "grid")]  # started when first seen, at 20:00


def test_priority_wins_then_the_lower_limit():
    ven = Ven(SITE_W, clock=Clock(T0))
    ven.take(ev("tariff", "2026-12-14T21:00:00Z", "PT3H", [5000], priority=5))
    ven.take(ev("emergency", "2026-12-14T22:00:00Z", "PT1H", [7000], priority=0))  # looser but higher priority
    ven.take(ev("noprio", "2026-12-14T21:00:00Z", "PT4H", [1000]))               # no priority ranks last
    assert segs(ven) == [("20:00", "21:00", SITE_W, None), ("21:00", "22:00", 5e6, "tariff"),
                         ("22:00", "23:00", 7e6, "emergency"), ("23:00", "00:00", 5e6, "tariff"),
                         ("00:00", "01:00", 1e6, "noprio"), ("01:00", "02:00", SITE_W, None)]
    ven.take(ev("tariff2", "2026-12-14T21:00:00Z", "PT1H", [4500], priority=5))   # same priority: lower wins
    assert segs(ven)[1] == ("21:00", "22:00", 4.5e6, "tariff2")


def test_never_above_the_contracted_maximum():
    ven = Ven(SITE_W, clock=Clock(T0))
    ven.take(ev("big", "2026-12-14T20:00:00Z", "PT1H", [50], units="MW"))
    assert segs(ven, 1) == [("20:00", "21:00", SITE_W, "big")]


def test_a_limit_without_units_is_never_guessed():
    ven = Ven(SITE_W, clock=Clock(T0))
    ven.take(ev("nounits", "2026-12-14T20:00:00Z", "PT1H", [6000], units=None))
    ven.take(ev("energy", "2026-12-14T20:00:00Z", "PT1H", [6000], units="KWH"))
    out = ven.import_limits(dt.timedelta(hours=1))
    assert [s["limit_w"] for s in out["segments"]] == [SITE_W]
    assert any("no units" in p for p in out["problems"])
    assert any("not a power unit" in p for p in out["problems"])


def test_updates_stale_copies_deletes_and_finished_events():
    clock = Clock(T0)
    ven = Ven(SITE_W, clock=clock)
    assert ven.take(ev("e1", "2026-12-14T20:00:00Z", "PT1H", [6000], modified="2026-12-14T19:00:00Z")) == "new"
    assert ven.take(ev("e1", "2026-12-14T20:00:00Z", "PT1H", [5000], modified="2026-12-14T19:30:00Z")) == "updated"
    assert ven.take(ev("e1", "2026-12-14T20:00:00Z", "PT1H", [9000], modified="2026-12-14T19:10:00Z")) == "stale"
    assert ven.limit_at() == 5e6
    assert ven.handle_notification({"objectType": "EVENT", "operation": "DELETE", "object": {"id": "e1"}}) == "dropped"
    assert ven.limit_at() == SITE_W
    ven.handle_notification({"objectType": "EVENT", "operation": "CREATE",
                             "object": ev("e2", "2026-12-14T20:00:00Z", "PT1H", [6000])})
    clock.t = T0 + dt.timedelta(hours=1)
    assert ven.prune() == ["e2"]
    assert ven.handle_notification({"objectType": "PROGRAM", "operation": "UPDATE", "object": {}}) == "ignored"


def test_prices_and_alerts_are_kept_for_the_planner():
    ven = Ven(SITE_W, clock=Clock(T0))
    p = ev("tou", "2026-12-14T20:00:00Z", "PT1H", [0.11, 0.32], ptype="PRICE", units="KWH")
    p["payloadDescriptors"][0]["currency"] = "USD"
    ven.take(p)
    a = ev("storm", "2026-12-14T20:00:00Z", "PT6H", ["Winter storm watch"], ptype="ALERT_GRID_EMERGENCY", units=None)
    ven.take(a)
    assert [(r["price"], r["currency"]) for r in ven.prices()] == [(0.11, "USD"), (0.32, "USD")]
    assert ven.alerts()[0]["text"] == "Winter storm watch"
    assert ven.import_limits()["problems"] == []  # a price or alert is not a limit


# ---- a fake VTN over real HTTP -----------------------------------------------------------------

class FakeVtn:
    def __init__(self, events):
        self.events = events
        self.tokens = set()
        self.calls = []
        self.fail = False
        vtn = self

        class H(BaseHTTPRequestHandler):
            def log_message(self, *a):
                pass

            def _send(self, code, body):
                data = json.dumps(body).encode()
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def do_POST(self):
                n = int(self.headers.get("Content-Length") or 0)
                form = parse_qs(self.rfile.read(n).decode())
                vtn.calls.append(("POST", self.path))
                if self.path != "/auth/token" or form.get("client_secret") != ["s3cret-depot-ven"]:
                    return self._send(401, {"title": "bad client"})
                tok = f"tok{len(vtn.tokens)}"
                vtn.tokens.add(tok)
                self._send(200, {"access_token": tok, "token_type": "Bearer", "expires_in": 3600})

            def do_GET(self):
                u = urlparse(self.path)
                vtn.calls.append(("GET", self.path))
                if vtn.fail:
                    return self._send(503, {"title": "down"})
                if self.headers.get("Authorization", "")[7:] not in vtn.tokens:
                    return self._send(401, {"title": "no token"})
                q = parse_qs(u.query)
                skip, limit = int(q["skip"][0]), int(q["limit"][0])
                mine = [e for e in vtn.events if e["programID"] == q["programID"][0]]
                self._send(200, mine[skip:skip + limit])

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), H)
        self.url = f"http://127.0.0.1:{self.server.server_address[1]}"
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def close(self):
        self.server.shutdown()


@pytest.fixture
def vtn():
    many = [ev(f"e{i}", "2026-12-14T23:00:00Z", "PT15M", [9000 - i]) for i in range(60)]  # two pages
    many.append(dict(ev("other", "2026-12-14T20:00:00Z", "PT1H", [1]), programID="someone-else"))
    v = FakeVtn(many)
    yield v
    v.close()


def test_polls_every_page_and_drops_what_the_vtn_removed(vtn):
    clock = Clock(T0)
    ven = Ven(SITE_W, clock=clock)
    client = VtnClient(vtn.url, "depot-ven", "s3cret-depot-ven", "depot-flex", clock=clock)
    r = poll_once(ven, client)
    assert r == {"ok": True, "counts": {"new": 60}}
    assert len([c for c in vtn.calls if c[0] == "GET"]) == 2
    assert ven.limit_at(dt.datetime(2026, 12, 14, 23, 5, tzinfo=UTC)) == 8_941_000  # e59, the lowest
    vtn.events = vtn.events[:10]
    assert poll_once(ven, client)["counts"] == {"same": 10, "dropped": 50}


def test_a_failed_poll_keeps_the_events_in_force(vtn):
    clock = Clock(T0)
    ven = Ven(SITE_W, clock=clock)
    client = VtnClient(vtn.url, "depot-ven", "s3cret-depot-ven", "depot-flex", clock=clock)
    poll_once(ven, client)
    vtn.fail = True
    r = poll_once(ven, client)
    assert r["ok"] is False and "503" in r["error"] and r["last_ok"]
    assert len(ven.events) == 60


def test_a_revoked_token_is_replaced_once(vtn):
    clock = Clock(T0)
    client = VtnClient(vtn.url, "depot-ven", "s3cret-depot-ven", "depot-flex", clock=clock)
    client.events()
    vtn.tokens.clear()
    assert len(client.events()) == 60
    assert [c for c in vtn.calls if c[0] == "POST"] == [("POST", "/auth/token")] * 2


def test_wrong_secret_and_plain_http_are_refused(vtn):
    with pytest.raises(Exception, match="401"):
        VtnClient(vtn.url, "depot-ven", "wrong", "depot-flex").events()
    with pytest.raises(ValueError, match="https"):
        VtnClient("http://vtn.example.com", "a", "b", "p")

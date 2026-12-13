# OTTO-Q and the utility (OpenADR 3)

**Status:** client built and tested against a fake utility server, 2026-12-11. Not connected to any utility.
Nothing here is deployed.

A depot of fast chargers is one of the largest loads on its feeder. A utility that wants it to draw less (a
peak, a constrained feeder, a grid emergency) or wants to price power by the hour says so over OpenADR. This
directory is OTTO-Q's side of that conversation: a VEN (virtual end node) for one depot.

| File | What it is |
|---|---|
| `openadr3_ven.py` | the VEN: reads a program's events from a VTN (the utility's server), or takes them pushed to a subscription webhook, and turns them into the site's import limit over time, a price timeline and a list of grid alerts. Standard library only |
| `test_openadr3_ven.py` | 14 tests, including a fake VTN over real HTTP on 127.0.0.1 (token, two pages of events, a revoked token, a server error, a wrong secret) |

## What comes out

`Ven(contract_max_w).import_limits(horizon)` gives non-overlapping segments from now to the horizon, each with
`limit_w`, the event that set it, and its priority. Between events, and above any event, the limit is the depot's
own contracted maximum. `limit_at(t)` gives one value. `prices()` and `alerts()` give the rest.

That limit is the number the charger back end's safe default needs (`csms/`, `site_import_limit_w`: shared evenly
across the EVSEs and sent as each station's `TxDefaultProfile`), and the cap the planner has to fit every charge
plan under. The charger back end now takes it (`csms/site_cap.py`, 2026-12-12): the safe default steps with the
events, and every plan is held to what the cap leaves. The planner (OTTO-Q's solver) does not see the cap yet; it
learns of a cut from the back end's report on each plan, after the fact.

## How events are read

- **Time.** An event's `intervalPeriod` gives the default start and duration. An interval with no period of its
  own starts where the one before it ended, in the order the event lists them; interval ids are not used for order,
  because the schema says an id "is not a sequence number". An interval with its own period uses it.
- **Now and forever.** A start of `0001-01-01` means now, taken as the moment this VEN first saw that version of the
  event; a duration of `P9999Y` means until cancelled. Years and months other than `P9999Y` are refused, since they
  have no fixed length.
- **Overlap.** The event with the lowest priority number wins; an event with no priority ranks below every number;
  equal priorities take the lower limit. No limit is ever above the contracted maximum.
- **Units.** `IMPORT_CAPACITY_LIMIT` values are scaled by the event's payload descriptor units: `W`, `KW` or `MW`. A
  limit with no units, or energy units such as `KWH`, is never guessed: it is listed under `problems` and the window
  keeps the contracted maximum, so a person has to look.
- **randomizeStart** is not applied to import limits: a cap that starts at its earliest moment is always inside what
  the utility asked for.
- **Updates.** Events are kept by id. An older `modificationDateTime` than the one held is ignored; a DELETE
  notification, an event missing from a complete poll, and an event whose last interval has ended are dropped.
  A failed poll changes nothing: the events already held stay in force.
- **Talking to the VTN.** OAuth 2 client credentials at `/auth/token`, then `GET /events?programID=…`, 50 at a time
  (the schema's maximum page), all pages or nothing. HTTPS is required except on loopback. A 401 gets one new token.

## Sources (read 2026-12-11)

- **API shape** (paths, `event`, `interval`, `intervalPeriod`, `valuesMap`, `eventPayloadDescriptor`, the duration
  pattern, the `0001-01-01` and `P9999Y` conventions, `limit` maximum 50, OAuth 2 client credentials scopes): the
  OpenADR 3 OpenAPI file as copied in the Apache-2.0 Erlang client `karlsson/oadr3`,
  <https://raw.githubusercontent.com/karlsson/oadr3/main/priv/openadr3.yaml> (sha256 `317e6b23…7cd5ed9`). This is a
  third-party copy, and its `info.version` reads 1.0.0, so which OpenADR 3 revision it matches (3.0.x or 3.1) is not
  confirmed. Two of the test events were checked against its `event` schema with jsonschema 4.26 and pass.
- **Payload type names** (`IMPORT_CAPACITY_LIMIT`, `PRICE`, `ALERT_GRID_EMERGENCY` and the rest, and that capacity
  limits are numbers): LF Energy's OpenLEADR, `openleadr-wire/src/event.rs`,
  <https://raw.githubusercontent.com/OpenLEADR/openleadr-rs/main/openleadr-wire/src/event.rs> (sha256 `43e49e93…69c6d05e`).
- **Overlap and priority** ("a lower number denotes higher priority"; honor the highest-priority active event and
  return to a suspended one when it ends) and units carried in `payloadDescriptors` (`"units": "KW"`): OpenADR
  Alliance, *DER & Grid Code Management with OpenADR 3*, revision 1.0, document 20250701-01,
  <https://www.openadr.org/assets/OpenADR%203%20and%20DER%20Management_v1.0.pdf>. That document also says one passage
  calls priority 1 the highest, so the convention is worth confirming with the utility.

## Not verified

- The OpenADR 3 Specification and Definitions documents themselves (openadr.org) could not be downloaded from this
  environment; the facts above come from the copies and implementations named. The two interpretations to confirm
  against them are consecutive intervals and the meaning of `0001-01-01` ("may indicate now").
- No real VTN has been tried. A utility program also chooses its own payload types and units; the program's
  definition must be read before go-live.
- Reports back to the utility (the depot's actual import, as `reportDescriptors` ask) and MQTT notifications are not
  built yet.

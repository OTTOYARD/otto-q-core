# OTTO-Q-CORE — EDGE FUNCTION MANIFEST

Supabase project `gxdrcyphqjzjsuhxuqtg` (otto-q-core).

- **Captured:** 2026-09-19, by a real Management-API pull (`supabase functions
  download --use-api`), not by hand
- **Previous snapshots:** 2026-08-03, and a 2026-09-19 metadata-only refresh
- **Live ACTIVE functions:** 28
- **In sync with this directory:** **27 of 28**, verified by SHA-256 of the source
- **Out of sync:** **1 — `ottoq-energy-mpc`, and the repo copy is the correct one.**
  See the finding below; the deployed body must never be synced into the repo.
- **Since the capture:** `otto-twin-control` v30 (footnote ¹), `ottoq-agent-gateway` v1, its first
  deploy (footnote ²), and `ottoq-cpsat-propose` v11 and `ottoq-orchestrator-agent` v34 (footnote ³), and
  `ottoq-orchestrator-agent` v35, agent v23 (footnote ⁴), v36, agent v24 (footnote ⁵), v37, agent v25
  (footnote ⁶), v38, agent v26 (footnote ⁷), v39, agent v27 (footnote ⁸), and v40, agent v28 (footnote ⁹), and `ottoq-ingest` v16, its v10 (footnote ¹⁰), and `ottoq-depot-v2` v1, its first deploy (footnote ¹¹). `otto-q-api`'s repo copy is ahead of what is deployed, on purpose, until someone can deploy it (footnote ¹²). `ottoq-csms-relay` is in the repo and not deployed: it is deployed after its database half, migration 0697, which holds a DROP a person approves (csms/README.md). And `ottoq-agent-gateway` v2, OTTOYARD sign-in (footnote ¹³). And `ottoq-orchestrator-agent` v43, agent v31, after v41 and v42, which were deployed without an entry here (footnote ¹⁵).
  And `ottoq-battery-planner` v1, its first deploy (footnote ¹⁶).
  31 ACTIVE functions.

## DEPLOYED: `ottoq-battery-planner` v1 (2026-11-06, B1 and B2)

The battery planner's seam (otto-q-core 0804): the database fires it with `{plan_id}` and the vault's anon key; it reads the
request from the pending `ottoq_energy_plan` row, posts it to ottoq-intelligence `POST /optimize/battery-plan`, and lands the
answer with `ottoq_bess_planner_land` (service role), which writes the ledger row. Since 0805 it also takes `{hindsight_id}`:
a day's grade against perfect foresight, read from `ottoq_bess_hindsight` and landed by `ottoq_bess_hindsight_land`. It reads
the same secret `ottoq-cpsat-propose` reads (`OTTOQ_INTEL_TOKEN`; the URL comes from `ottoq_service_endpoints`). Deployed
with **verify_jwt on** on Chase's word, after 0803-0807 were applied and the service carried the endpoint (footnote ¹⁶).

## G67 IS CLOSED, AND THE PULL CORRECTED THE DRIFT LIST IT WAS BASED ON

The six stale copies were replaced with the deployed source, pulled through the
API and written straight to disk — no transcription, which is what the previous
version of this file refused to do by hand and was right to refuse.

**And the pull disagreed with the `updated_at` signal this file had adopted.**
Measured by content hash, five functions differed, not six:

| function | `updated_at` said | hash says | |
|---|---|---|---|
| `ottoq-cpsat-propose` | changed | **differs** | correct |
| `ottoq-orchestrator-agent` | changed | **differs** | correct |
| `otto-twin-control` | changed | **differs** | correct |
| `ottoq-orchestrate-tick` | changed | **differs** | correct |
| `ottoq-cuopt-propose` | changed | identical | **false positive** |
| `ottoq-assign-optimize` | changed | identical | **false positive** |
| `ottoq-energy-mpc` | unchanged | **differs** | **FALSE NEGATIVE** |

So both drift signals this repo has used were wrong. `version` was withdrawn
earlier today at a 77% false-positive rate. **`updated_at` is better and still
wrong: two false positives and one false negative out of 28** — and the false
negative is the one function whose drift contains a live credential, because its
`updated_at` of 2026-07-15 predates the 08-03 snapshot and so looked settled.

**A drift detector that misses the one drift with a secret in it is not a
detector.** `scripts/check-edge-drift.sh` now compares SHA-256 of the source,
refuses to report a pass when it could not compare (no token, no CLI → exit 2),
and is mutation-proven in both directions: a one-line change to a repo copy is
reported as `DRIFT` and exits 1.

## 🔴 G69 — THE DEPLOYED `ottoq-energy-mpc` STILL CARRIES THE CREDENTIALS THE REPO REMOVED TWELVE DAYS AGO

This is the finding the pull exists to have found, and it was invisible to every
signal tried before it.

On **2026-09-07** this repo removed three hardcoded fallbacks from
`ottoq-energy-mpc/index.ts` and added a fail-closed guard, with a comment saying
the shared secret "is in history and must be treated as compromised regardless of
what this file says now." **That fix was never deployed.** Deployed v4, dated
2026-07-15, still reads:

```ts
const AWS_URL      = Deno.env.get("OTTOQ_INTEL_URL")    ?? "http://<internal host>:8080";
const AWS_TOKEN    = Deno.env.get("OTTOQ_INTEL_TOKEN")  ?? "<27-char shared secret>";
const BRIDGE_TOKEN = Deno.env.get("OTTOQ_BRIDGE_TOKEN") ?? "<the same 27-char secret>";
```

and it has **no** `if (!BRIDGE_TOKEN || !AWS_TOKEN || !AWS_URL) return 500` guard.
(The literals are deliberately not reproduced here. They are in the deployed
bundle and in this repo's git history, which is the whole problem.)

**Why it matters, stated at its real size and no larger:**

- This function is deployed **`verify_jwt: false`**, so `x-bridge-token` *is* the
  authentication. The default makes that token a value published in git history.
- `OTTOQ_INTEL_URL` and `OTTOQ_INTEL_TOKEN` are **unset** (that is G68), so the
  fallbacks are the values actually in force — not a dormant branch.
- The same string is both the inbound credential and the outbound `Bearer`, and
  the outbound leg is **plain `http://`**, so it crosses the network unencrypted.
- The probe response and the 502 path both echo `aws_url`, disclosing the
  internal host to any caller holding that token.

**What it does NOT do, so nobody over-reacts:** it is a fixed-target proxy. It
forwards to one hardcoded path and returns the response. It writes no database
state, takes no caller-controlled destination, and cannot reach the engine. And
`energy_mpc_follow` was set once, on 2026-07-15, on a single run scope that has
long since been purged — no current run follows this bridge.

**The remedy, and the order matters:**

1. **Rotate.** The 27-character secret is burned; it is in git history. Set a new
   `OTTOQ_BRIDGE_TOKEN` and update the twin's `pg_net` caller in the same change,
   or the bridge starts refusing its own caller.
2. **Deploy this repo's version**, which fails closed. With the intel variables
   unset it returns `500 bridge not configured` instead of proxying to a
   hardcoded host — louder, and correct.

Both are founder actions: step 1 needs a secret only Chase can set, and step 2
is a production deploy whose effect is to stop a bridge nothing currently
follows. **The repo copy is left untouched on purpose** — syncing the deployed
body into this directory would re-commit the credential and undo the 09-07 fix.

## Every ACTIVE function, measured

`match` is SHA-256 of `edge-functions/<slug>/index.ts` against the deployed
source. `sha256` is of the **deployed** file, so a future pull can be checked
against this table without trusting any metadata column.

| Function | v | verify_jwt | Deployed (UTC) | match | Deployed sha256 |
|---|---:|---|---|---|---|
| otto-q-api | 26 | false | 2026-04-19 01:54 | **repo ahead¹²** | `01762cf6734e0dd506a057a3a9ac58f09aa2acd18dc4dc23868b42c1afb9eff0` |
| otto-twin-control | 31 | false | 2026-11-11 15:17 | yes¹ | `9aa2160b76d8f58701a9b1c80ee46607a7d2d9a580c4c2e14df2fa41e42280df` (repo file) |
| ottoq-agent-gateway | 2 | false | 2026-10-10 07:23 | yes¹³ | `d72d2f7fd123b1844638572625215add017a4457c5ed43641ae69419a2ec4098` |
| ottoq-amend | 9 | true | 2026-06-18 04:24 | yes | `70f038ae2cfdb8891f2589f2e3158cc59792f0318718963cfa9c544249b1376b` |
| ottoq-approval-copilot | 4 | true | 2026-07-25 01:46 | yes | `3abc122e20aa24a1222abe7a3bd7ce8ef6e91f78cc236b5afe2f0dc7f46293c0` |
| ottoq-assign-optimize | 8 | true | 2026-09-09 03:41 | yes | `5508a9c95d4b98e736b3215fca9cc006ae6b5e4a399de174165cad69f100c34e` |
| ottoq-battery-planner | 1 | true | 2026-11-06 18:59 | yes¹⁶ | `8662cb77f55199d58f0cf6630b17fbd4d3c7df3b75df89644b6c83edbf93c879` |
| ottoq-benchmark-run | 7 | true | 2026-07-11 15:55 | yes | `abf1ac4718537993239bf33dc2ff29ed7a03e3f7324519c13af36a8a4a238155` |
| ottoq-cleaning-cadence | 7 | true | 2026-06-18 18:21 | yes | `e829fe2709f831e04f6eac24c89f4cfee759f99a7b5ee2033f9dd2131bff5e25` |
| ottoq-cpsat-propose | 11 | false | 2026-10-07 13:56 | yes³ | `7c40c6fe93cf6c21a77958033a4015f12051f720c3a5c94305985a443aa121b5` |
| ottoq-cuopt-lp-probe | 8 | true | 2026-08-01 17:43 | yes | `bea55aa4120f0d25fde967aa1fbcab3cdeb9f79bebef9009b77ada7dffc6d580` |
| ottoq-cuopt-propose | 29 | true | 2026-09-16 00:10 | yes | `5425ba3dcf0350d87152b497cc66c7897d4013e6227bd80fa3e6e1a7bba5ddf9` |
| ottoq-depot-v2 | 1 | false | 2026-10-10 01:05 | yes¹¹ | `a934466094e8d82f7b2b7f54f7c5f3c1b896c4b94ef3e24aba7df8dd0e4c4fd2` |
| ottoq-depot-resources | 5 | true | 2026-06-19 02:57 | yes | `06c303ee7662f8f8f1fcb549d7e22a8e1128b5d870863a1d652afa39171084a0` |
| **ottoq-energy-mpc** | 4 | **false** | 2026-07-15 04:33 | **NO — G69** | `42eae1f61a939ce19c9f60eef4f45a5c539f71dc5f31bec4446a1d683ab0006e` |
| ottoq-energy-optimize | 8 | true | 2026-06-17 01:33 | yes | `ef4f5240822dc6064c8051c5f4cd01daf6aeef0f59622f8eca026f60019211b0` |
| ottoq-feed-agents | 6 | true | 2026-07-09 18:31 | yes | `2b9dae37769c6babbb4401a0b936d31e0a2ebf4af48cea75ace4588d827f7bb2` |
| ottoq-fleet-vehicles | 5 | true | 2026-06-19 02:56 | yes | `a68d6444315ba0a1b5caccb568c624026a22e59bc9b90d0323890a2b5c2c2ba3` |
| ottoq-ingest | 16 | false | 2026-10-09 23:37 | yes¹⁰ | `271751cbce1361467d28dad231267bcab225c155d4ed933c3f9a51702714846c` |
| ottoq-jobs-active | 5 | true | 2026-06-19 12:41 | yes | `620347129158bbe913a40d97ae8d0a8bc712e0ddbc5b4d8c11c76e0a58f26ae0` |
| ottoq-jobs-request | 6 | true | 2026-06-19 13:49 | yes | `d2b25506e078d7238a49939a17a6bc4faa15f0badbe26559a859b29d1be40b2f` |
| ottoq-nemotron-copilot | 12 | true | 2026-06-06 15:41 | yes | `aca81d4358b9255508d3ca7f56a3190a117a7bafd7fd89649cfb5aa8798e155a` |
| ottoq-orchestrate-tick | 12 | true | 2026-09-09 03:42 | yes | `47bc38feb463a9c103820d087c6a86f5856a3cdc049a73ab0a76387c1a73becf` |
| ottoq-orchestrator-agent | 51 | true | 2026-11-14 07:32:38 UTC | yes¹⁷ | `0df514394ff9ff5d8bbc29e64d7066dc7e6f1f0a13fa8b36cea05e9bbe3a4ba6` (sha256 of `index.ts`; see ¹⁷) |
| ottoq-ottocommand | 8 | true | 2026-06-27 18:47 | yes | `dac7eca5d514286ddebb97c9ba096b22adff09d97f08ec485dcfc91f49e5761a` |
| ottoq-progress | 9 | true | 2026-06-18 04:05 | yes | `eaced82147a69688e977ddede528272370c8facbe60de6787e525731090db0aa` |
| ottoq-run-blackbox | 8 | false | 2026-10-14 16:35 | yes¹⁴ | `63656ff3aa443cf87b2e4197afe5c18b87279bb9580a12655fa892a91b2baee5` (repo file) |
| ottoq-sequence-optimize | 9 | true | 2026-06-18 18:19 | yes | `eadbc4e1770a0bead8bdeb34fff2fee38d00ad1bb7089aa5d87497930860cbf7` |
| ottoq-twin-ingest | 6 | true | 2026-06-27 19:03 | yes | `569e620b37ecbf22ba9e07d042b3a97337bff58965a9f50db0233e880f393cdb` |
| ottoq-wave-admit | 5 | true | 2026-06-19 13:17 | yes | `5f0c765116c29b00340b15a46387489e350f133455cde3ed71a0f78f24d4d2f2` |
| ottoq-webhook-echo | 4 | false | 2026-07-20 22:30 | yes | `437c461e2e8f9cda27085c182543918da76ade5f13064f3c91fa590277ca9f68` |

Shared modules `_shared/agent_solver_chain.ts` and `_shared/cpsat_agent_chain.ts`
were also pulled and are byte-identical to the committed copies.

¹ **`otto-twin-control` v31 was deployed 2026-11-11 at 15:17 UTC (9:17 AM CT) with this directory's `index.ts` as its
content, through the Management API's deploy endpoint, on Chase's instruction: `inject_fault` gains kind `power_zone`
(0810's transformer trip), version string `1.11.0-power-zone`, read back from the function's health route. The v30
record follows.**
¹ **`otto-twin-control` is the one row updated after the 09-19 pull (2026-09-29, migration 0564).**
Versions 25-29 were deployed after the pull and never recorded here. v30 was deployed at
9:48 PM CT on 2026-09-28 with this directory's `index.ts` as its content, through the Supabase
MCP deploy tool: the start route calls `ottoq_operator_start_run`, so a manual start interrupts
a running check. As `db/checks/0306` §8 requires of any session that deploys, the deployed
source was re-read through the connector in the same session. The agreement is **marker-level,
not byte-level** (§8a: the byte check needs the repository secret that was declined on
2026-09-21, so its absence is a ceiling, not a pending item). The deployed v30 carries these
markers:
- the 0564 lines in the endpoint header;
- `supabase.rpc("ottoq_operator_start_run"`;
- `interrupted_checks: start?.interrupted ?? []`;
- health version `1.10.0-start-interrupts-checks`;
- verify_jwt false.

The sha256 in the row is of the repo file, so it is not a deployed hash. Measured live: `/health`
reads `1.10.0-start-interrupts-checks`, and a blank `scenario_code` start returns the new
function's own `scenario_code required`.

³ **`ottoq-cpsat-propose` v11 and `ottoq-orchestrator-agent` v34, 2026-10-07 (8:56 and 8:59 AM CT), for 0613.**
Both through the Supabase MCP `deploy_edge_function` and read back with `get_edge_function`; every deployed file is
byte-identical to the committed one, hashed from the API's own response (the sha256 column is the deployed
`index.ts`). **The repo copy of `ottoq-cpsat-propose` had drifted again**: it held this manifest's 2026-09-19 v5
while the live function was v10 (0301's 20-second bound and ledger rows, 0398's endpoint lookup). The deployed v10
was written into the repo from the API before the change (commit `842f6bf`), so v11 is v10 plus 0613 and nothing
was rolled back. `ottoq-orchestrator-agent` v33 was byte-identical to the repo copy before its edit.

⁴ **`ottoq-orchestrator-agent` v35 (agent v23), 2026-10-07 at 1:28 PM CT (18:28 UTC), for 0614.** Through the Supabase
MCP `deploy_edge_function` with five files, `verify_jwt` true as before, and read back with `get_edge_function` in the
same session: all five byte-identical to the committed ones, hashed from the API's own response (index.ts `2ed844d7`,
`_shared/agent_model_call.ts` `222f9136`, `_shared/agent_charge_order.ts` `c1959166`, and the unchanged
`_shared/agent_solver_chain.ts` `7fae9d72` and `_shared/agent_dial_discipline.ts` `e4944c72`). v34, the version
replaced, was byte-identical to the repo copy before the edit (all three files, hashed the same way). The function now
imports two more shared modules, so a future deploy must send five files, not three.

⁵ **`ottoq-orchestrator-agent` v36 (agent v24), 2026-10-07 at 3:41 PM CT (20:41 UTC), for 0617 and 0618.** The same
five files through the same MCP tool, `verify_jwt` true, read back with `get_edge_function` and hashed from the API's
response: all five byte-identical to commit `b16b01b` (index.ts `1c37f3c9`, `_shared/agent_charge_order.ts`
`2ba73323`, and the unchanged `_shared/agent_model_call.ts` `222f9136`, `_shared/agent_solver_chain.ts` `7fae9d72`,
`_shared/agent_dial_discipline.ts` `e4944c72`). v35, the version replaced, was byte-identical to the five hashes in
footnote ⁴ when read back before the deploy. The change is the charge-line prompt (0618's check, and the ordering it
rewards) and the version string; the first pass on it was run 089f46bd's, all 14 answered by sim 13:28.

⁷ **`ottoq-orchestrator-agent` v38 (agent v26), 2026-10-08 at 9:56 AM CT (14:56 UTC), for 0621.** The same five
files through the same MCP tool, `verify_jwt` true, read back with `get_edge_function` and hashed from the API's
response. The read-back of index.ts was one byte short of commit `214ec8c`: the blank line after
`const depot = run.depot_id;` (line 250) was lost in transcription. Nothing else differs, so the repo copy was made to
match the deployed bytes rather than deploying again; with that, all five files are byte-identical (index.ts
`7c618454`, `_shared/agent_charge_order.ts` `112e91af`, and the unchanged `_shared/agent_model_call.ts` `222f9136`,
`_shared/agent_solver_chain.ts` `7fae9d72`, `_shared/agent_dial_discipline.ts` `e4944c72`; sha256 prefixes). The
change is the charge-line prompt, which now reads the board's `track_record` (0621: each checked order replayed 90
sim-minutes later with what actually happened; outcomes for this run and the depot's last days; each kind of move
with how often it won and lost in hindsight; what most often made the check wrong) and asks the agent to make the
moves that won and stop making the ones that lost; and the version string.

⁸ **`ottoq-orchestrator-agent` v39 (agent v27), 2026-10-09 at 5:52 AM CT (10:52 UTC), for 0640 and 0641.** The same
five files through the same MCP tool, `verify_jwt` true, read back with `get_edge_function` and hashed from the API's
response: all five byte-identical to the repo at commit `5b17754` (index.ts `c5c5abf1`, `_shared/agent_charge_order.ts`
`0504f0c4`, and the unchanged `_shared/agent_model_call.ts` `222f9136`, `_shared/agent_solver_chain.ts` `7fae9d72`,
`_shared/agent_dial_discipline.ts` `e4944c72`; sha256 prefixes). v38, the version replaced, was byte-identical to
footnote ⁷'s five hashes when read back before the deploy. The change is the charge-line prompt, which now reads the
board's `chargers.held` and each car's `held` (0640: the chargers the depot's calendar holds for a named car, which the
kernel gives to no other car while the hold lasts) and each car's `plan` with `kernel_plan` (0641: what the kernel's own
order does from now in the check's expected future), and asks for an order only where that plan has something to fix;
and the version string.

⁹ **`ottoq-orchestrator-agent` v40 (agent v28), 2026-10-09 at 7:38 AM CT (12:38 UTC), for 0642.** The same five
files through the same MCP tool, `verify_jwt` true, read back with `get_edge_function` and hashed from the API's
response: all five byte-identical to the repo at commit `5128094` (index.ts `540a2062`, `_shared/agent_charge_order.ts`
`e0ee80bc`, and the unchanged `_shared/agent_model_call.ts` `222f9136`, `_shared/agent_solver_chain.ts` `7fae9d72`,
`_shared/agent_dial_discipline.ts` `e4944c72`; sha256 prefixes). Deployed six minutes into run 72b09010, the first
run under 0642, so its first agent passes ran on v27. The change is the charge-line prompt, which now reads the
board's `kernel_order` (0642: the kernel serves a car that has waited `floor_min` or longer first, the longest wait
first, then by minutes of charge) and says the check weighs minutes past each car's contract queue wait right after
lateness (`expected_by` can read `contract_wait`), so the agent does not spend an order moving up a car the kernel
already serves first; and the version string.

⁶ **`ottoq-orchestrator-agent` v37 (agent v25), 2026-10-08 at 8:50 AM CT (13:50 UTC), for 0619 and 0620.** The same
five files through the same MCP tool, `verify_jwt` true, read back with `get_edge_function` and hashed from the API's
response: all five byte-identical to commit `96678ba` (index.ts `f296085a`, `_shared/agent_charge_order.ts`
`701191bf`, and the unchanged `_shared/agent_model_call.ts` `222f9136`, `_shared/agent_solver_chain.ts` `7fae9d72`,
`_shared/agent_dial_discipline.ts` `e4944c72`; sha256 prefixes). The change is the charge-line prompt, which now
reads the board 0620 builds (`contention`, `arriving`, `check`, the learned minutes) and the rolled-forward check's
verdict in `last_order.projection` (wins of futures, the bar, what decided the expected future), and asks for an
order only when the line is tight or congested; and the version string.

² **`ottoq-agent-gateway` v1 is its first deploy, 2026-10-04 at 6:40 AM CT (11:40 UTC)**, through the Supabase
MCP deploy tool, with JWT verification off (agent keys and passcode session keys are not JWTs; the key is the
authentication, resolved by `ottoq_agent_call`). Its content is the four files as merged in #229 (main `df41751`).
The deployed source was read back through `get_edge_function` in the same session and hashed from the API's own
response, nothing retyped: **byte-identical**, all four files. The shared modules hash to
`5b37876df195105d987b06a44355dcce4de40ebba6ed75bad6f3755c74571eed` (`_shared/agent_gateway.ts`),
`e4944c7272a2c798e329aee0875df79408dc7f66c2cba9729d93c40563f5ebb5` (`_shared/agent_dial_discipline.ts`) and
`ace3aacb4ed22d50cc14abee2c0003d750d10c3eca4a89d341b42dd0d8785b45` (`_shared/ottocommand_owner.ts`). Live, the same
morning: `scripts/agent-gateway-smoke.mjs --passcode` passed 6 of 6, and `POST /v1/ask` answers 503
`ask_not_configured`: it needs the function secrets `ANTHROPIC_API_KEY` and a model name in
`OTTOCOMMAND_OWNER_MODEL` (or `ANTHROPIC_MODEL`), and at least one is not set.

¹³ **`ottoq-agent-gateway` v2, 2026-10-10 at 2:23 AM CT (07:23 UTC), OTTOYARD sign-in (0700, PERSONAL_AGENT.md section
10).** Five files through the Supabase MCP deploy tool, JWT verification off as v1 (an `oqt_` access token is no more
a JWT than an agent key), deployed from the branch of #239 at `4761ed7` before 0700 was applied. Until #239 merges,
`main`'s copies of `index.ts` and `_shared/agent_gateway.ts` are v1's, and `_shared/agent_signin.ts` is not on `main`.
Read back with `get_edge_function` and hashed from the API's response: all five byte-identical to `4761ed7` (sha256
`d72d2f7f` index.ts, `2c93b3ca` `_shared/agent_gateway.ts`, `325f4eda` `_shared/agent_signin.ts`, and the unchanged
`e4944c72` `_shared/agent_dial_discipline.ts`, `ace3aacb` `_shared/ottocommand_owner.ts`). What it adds: the OAuth 2.1
endpoints (`/oauth/register`, `/oauth/device`, `/oauth/authorize`, `/oauth/token`, `/oauth/revoke`, `/oauth/metadata`),
the protected-resource metadata, and the signed-in MCP address `/account/mcp`. Probed live with no key the same
minute: `/account/mcp` answers 401 with the RFC 9728 challenge; the protected-resource metadata names
`https://www.ottoyard.com`; `/oauth/register` answers 503 `temporarily_unavailable` until 0700 is applied; the passcode
door's initialize, tools/list (16 tools) and welcome answer as before; a made-up key is refused 401 by the database.

¹⁴ **`ottoq-run-blackbox` v8, 2026-10-14 at 11:35 AM CT (16:35:03 UTC), the flight recorder requires a credential and
pages by size (PR #243, G435, db/checks/0446; Chase: "That's your call on protocol there").** Three files through the
Supabase MCP deploy tool, JWT verification off as v7 (the function checks the credential itself): `ottoq-run-blackbox/
index.ts` (repo sha256 `63656ff3`, 2,475 bytes), `_shared/blackbox_auth.ts` (`3b71f124`, 6,542 bytes) and
`_shared/run_blackbox.ts` (`ec51556c`, 15,721 bytes), from `main` 172a360. Read back with `get_edge_function`: version
8, the same three files, entrypoint `ottoq-run-blackbox/index.ts`. The readback came inline, so the deployed bytes were
compared by reading, not hashed. Probed live with no secret the same minute (0446 §6): no headers with a bad run, no
headers with no run, the twin app's public key, and a 64-character wrong token each answer 401 `unauthorized`, where v7
answered a bad run with 500 from Postgres; OPTIONS allows `x-ottoq-export-token` and exposes `X-OTTOQ-Next-Cursor`.
Until the edge secret `OTTOQ_BLACKBOX_TOKEN` is set (64 random characters, by a person), only the service-role key opens
it, and the twin app's Black Box button answers 401 until its branch `claude/blackbox-export-token` (ottoyarddepot-sim)
merges.

¹⁵ **`ottoq-orchestrator-agent` v43 (agent v31), 2026-10-25 at 2:23 PM CT (19:23:50 UTC), for 0783 and 0781 (G503).**
Through the Supabase MCP `deploy_edge_function` with the seven files the live function held, `verify_jwt` true as before,
no import map and no deno.json: `ottoq-orchestrator-agent/index.ts` and `_shared/agent_solver_chain.ts`,
`agent_rule_nine.ts`, `agent_model_call.ts`, `agent_charge_order.ts`, `agent_pass_evidence.ts` and
`agent_dial_discipline.ts`, each from `main` at `3ec2b0f` (`node --test tests/*.test.mjs` 289 of 289 on it at 2:17 PM
CT). Read back with `get_edge_function`, the response saved to a file by the tool and hashed from that file: version
43, all seven byte-identical to `main` (index.ts `5a1b6cb6`, `_shared/agent_charge_order.ts` `98ebb449`, and the
unchanged `_shared/agent_solver_chain.ts` `7fae9d72`, `_shared/agent_rule_nine.ts` `5e844cbb`,
`_shared/agent_model_call.ts` `210468d9`, `_shared/agent_pass_evidence.ts` `154112ed`,
`_shared/agent_dial_discipline.ts` `e4944c72`; sha256 prefixes). **v41 and v42 never got an entry here.** v41 was agent
v29 (`db/checks/0440`, migrations 0710 and 0711); v42 is agent v30, deployed 2026-10-13 at 3:06 PM CT (20:06:39 UTC,
FINDINGS G434). v42, the version replaced, was read back before this deploy at 2:16 PM CT and hashed the same way: all
seven files byte-identical to the repo at `25c56a2` (index.ts `30818d59`, `_shared/agent_charge_order.ts` `e0ee80bc`,
the other five as above), so the deploy overwrote nothing that is not in the repo. The change is the prompt: the SYSTEM
prompt reads the board's `constraint` (0783: each resource's queued work against its units, the hours to clear it, the
units idle with a car ready, the cars whose exit it decides, and the wall) and asks for the wall by name, with its
numbers, when it is not the posts; the charge-line section says how the kernel orders a car the bays hold (0781's
`exit_first`, among each owner's own cars) and, from 0784, what the check's `owner_guard` refuses; and the version
string. The board carries `constraint` only with `agent_constraint_board` on: 1 at the twin depot under Chase's name at
2:24 PM CT (the policy row's `updated_at`, 19:24:46 UTC; Chase's decision, by the handoff, rule 12). The first v31 pass
landed at 2:24 PM CT on demo run `763734d4`; what that run showed is FINDINGS G503.

## Committed, not deployed

`otto-q-api`: the repo copy is ahead of the deployed one, on purpose (footnote ¹²). `ottoq-csms-relay`: deployed after migration 0697 (csms/README.md). `ottoq-agent-gateway` v2 was deployed on 2026-10-10 from the branch of #239, ahead of its merge (footnote ¹³).

## What the four synced functions gained, and why it mattered to the audit

- **`ottoq-orchestrator-agent` 26** (+78 / −37 lines). The repo's copy ended its
  solver handoff with `EdgeRuntime.waitUntil(fetch(...))` — fire-and-forget,
  failures only `console.error`'d, able to emit only `queued` / `disabled` /
  `gate_error`. The deployed one **awaits** the bridge and emits `completed` /
  `fallback` / `failed` with `engine` and `fallback_reason`. Every live agent
  decision records `{status: "fallback", engine: "cuopt", fallback_reason:
  "CP-SAT service is not configured"}` — **a shape the repo's copy could not
  produce**, so anyone auditing the loop from the repo was reading code that was
  not running. It also iterates all three NVIDIA key names instead of taking the
  first that exists.
- **`ottoq-cpsat-propose` 5** (+9 / −3). The repo returned HTTP 500 `"CP-SAT
  bridge is not configured"` when the intel variables were unset; the deployed
  one **throws inside the try**, so the catch queues the cuOpt fallback and
  returns **HTTP 200**. That is the exact mechanism behind G66/G68 — the primary
  proposer never fires and nothing upstream notices — and it is only visible in
  the deployed body. It also adds `AbortSignal.timeout(5_000)`.
- **`otto-twin-control` 24** (+3 / −2) and **`ottoq-orchestrate-tick` 12**
  (+1 / −2): small, and now recorded rather than assumed.

## How to re-check

```bash
npm i -g supabase                       # no Docker needed; --use-api unbundles server-side
SUPABASE_ACCESS_TOKEN=sbp_... scripts/check-edge-drift.sh
```

Exit 0 = in sync (acknowledged exceptions aside), 1 = drift named, **2 = could
not check, which is never reported as a pass.** The token is a Supabase personal
access token (supabase.com → Account → Access Tokens); it is never stored in this
repo.

¹⁰ **`ottoq-ingest` v16 (source v10), 2026-10-09 at 6:37 PM CT (23:37 UTC), for G393 security item 4 and 0649.** The depot and the data source now come from the credential: a source key (`X-OTTO-Q-API-Key`, issued by `ottoq_issue_source_key`) or the injected service key, compared in constant time. Deployed with `verify_jwt` **false** on purpose, after v15 (the same code with it true) answered the public key with the gateway's own `UNAUTHORIZED_LEGACY_JWT`: the gateway now refuses legacy JWT keys, so with it on, a source holding only its source key could never reach the door. Read back with `get_edge_function`: compared with the repo at `a5404f1` by inspection, not hashed (the response comes back inline at 16 KB, so there is no file to hash). Proven instead on the live door with a twin-scoped test key, every request a dry run: no credential 401; the public key 401; the key on a twin car 200 as `twin`; a body naming another depot 403; a body naming `production` 403; a stream the key lacks 403; another depot's car "vehicle not found"; the key after `ottoq_revoke_source_key` 401.

¹¹ **`ottoq-depot-v2` v1 is its first deploy, 2026-10-09 at 8:05 PM CT (01:05 UTC on 2026-10-10), for step 3 of the twin data contract review (migrations 0650, 0651, 0652).** The v2 operator door: `POST /events`, `GET /directives`, `GET /jwks` (contract/README.md). Through the Supabase MCP `deploy_edge_function` with three files, entrypoint `ottoq-depot-v2/index.ts`, `verify_jwt` **false** on purpose, as `ottoq-ingest` v16 (footnote ¹⁰): the source key is the credential and the gateway refuses the legacy JWT keys the apps ship. Read back with `get_edge_function`, the response saved to a file by the tool and hashed from that file (nothing retyped): all three byte-identical to the repo at commit `0b2de06` (index.ts `a9344660`, `ottoq-depot-v2/contract_schemas.ts` `fc55ef4c`, `_shared/depot_v2.ts` `f27bd1d6`). The function now imports a shared module and a generated one, so a future deploy sends all three. The depot's Ed25519 signing key was made by the function on its first `GET /jwks` (kid `ottoq-depot-118daaffe483095d`, private half in Vault) and no key was configured by hand. Probed from outside the same minute, `db/checks/0430` §2: unknown route 404, no key 401, malformed key 401, wrong method 405, wrong content type 415, a shadow-key batch of 10 in a dry run (5 applied, 1 late, 1 duplicate, 3 refused: another fleet's car, another operator's source, and a schema failure at the edge; nothing kept), a shadow key's directive read 403, and the probe key after revocation 401. **Not yet seen live:** a signed directive batch, which needs a running twin run (step 4).

¹² **`otto-q-api`: the repo copy is ahead of the deployed v26 (listed as version 28 by the API, same 2026-04-19 01:54 UTC deploy), on purpose, for G394.** Until 2026-10-10 this directory's `index.ts` was byte-identical to the deployed source (sha256 `01762cf6…`, the hash in the table). It now carries ten more lines, right after the source-key block in the route handler: a request that is not GET, HEAD or OPTIONS needs a valid `X-OTTO-Q-API-Key` or the service key as its bearer token, or it gets 401 `UNAUTHORIZED` (repo sha256 `fe35634f…`). Every write route writes with the service role, and four weeks of function logs (2026-09-12 to 10-10, `function_edge_logs` by function id) show apps calling GET routes only: `fleet/summary`, `progression-decisions`, `energy/history`, `fleet/schedule-intelligence`, the `ai/…` reads and the `ottow/…` reads. **Not deployed:** the file is 399 KB and the Supabase MCP deploy tool takes a file's content inline, so this session cannot send it without retyping it, and CI has no Supabase token by decision (2026-09-21). Two ways to ship it, either one a founder action: the dashboard's editor (Edge Functions → otto-q-api → Code: paste the ten lines after the `X-OTTO-Q-API-Key` block, then Deploy, keeping "Enforce JWT verification" off), or `supabase functions deploy otto-q-api --no-verify-jwt` from a checkout that has a token. After it ships: `POST /api/v1/tasks` with no credential answers 401, `GET /api/v1/fleet/summary` still answers 200.

   **Second rung, 2026-12-11 (write_guard.ts).** The first rung let any valid source key through every write route, and four of the five keys in `ottow_api_keys` were minted after 2026-04-19, while the door was open to anyone, so holding one proves nothing. The guard now lives in `otto-q-api/write_guard.ts` and is called before every route: GET and HEAD stay open except `GET /api/v1/ottow/api-keys` (the key inventory, now service key only; nothing in otto-q-core or ottoyarddepot-sim calls it); a source key may write only `POST /api/v1/ottow/notifications/ingest`, the route it was minted for, and gets 403 anywhere else; every other write needs the service key, compared in constant time; an unset service key opens nothing. `tests/legacy_api_guard.test.mjs` holds it there. **The function is now two files.** The CLI deploy (`supabase functions deploy otto-q-api --no-verify-jwt --project-ref gxdrcyphqjzjsuhxuqtg`) sends both. In the dashboard editor, add `write_guard.ts` beside `index.ts` before deploying, or the deploy fails on the import, which is the safe way to fail. After it ships: `POST /api/v1/tasks` with no credential answers 401; `POST /api/v1/ottow/api-keys` with a source key answers 403; `GET /api/v1/ottow/api-keys` with no credential answers 401; `GET /api/v1/fleet/summary` still answers 200. Then revoke the three active keys (they were minted while the door was open) and mint fresh ones for the sources that still need them. `deploy_posture.json` records the guard of every function deployed with verify_jwt off.

¹⁶ **`ottoq-battery-planner` v1, 2026-11-06 at 12:59 PM CT (18:59:37 UTC), its first deploy, on Chase's "OK, deploy the
edge function".** Through the Supabase MCP `deploy_edge_function`, `verify_jwt` true, one file, `index.ts`, from
`claude/frontier-agent-roles` at `4fcae21` (the trailing-slash fix on the service address). Read back with
`get_edge_function`: version 1, ACTIVE, `ezbr_sha256` `3e1c58b6`, and the source byte-identical to the repo file (`cmp`;
md5 `e1f1a7d4`, sha256 `8662cb77`). After 0803-0807 were applied (17:47-18:41 UTC) and ottoq-intelligence #21 was merged
and deployed (aws-deploy-ssm run 23, 18:56:04-18:57:55 UTC: the box's `/health` listed `energy_mpc`, `cp_sat_forward_lex`
and `battery_planner`, and its `/assign` smoke test came back 200 from CP-SAT). Probed at 19:00:44 UTC through `net.http_post`
as the database fires it, read 19:00:53 UTC: with the vault's anon key, a plan that does not exist answered 404 "no such
plan" and a grade that does not exist 404 "no such grade" (the gateway took the key; the function read both tables);
with no key, 401 from the gateway. Nothing written. Its first real calls: the hindsight sweep, run by hand at 19:02:05 UTC
after `bess_hindsight_enabled` went on at the twin depot, fired two grades (demo runs 78c0624c on 2026-10-23 and 763734d4
on 2026-10-25, about 9 sim-hours each) and both landed `graded` at 19:02:06 UTC, HTTP 200 in 53 and 36 ms.

¹⁷ **`ottoq-orchestrator-agent` v44 (agent v32), 2026-11-13 between 03:02 and 03:10 UTC (the evening of 11-12 CT), for 0823
(G540).** Through the Supabase MCP `deploy_edge_function`, `verify_jwt` true as before, no import map and no deno.json,
with the seven files v43 held and one new: `ottoq-orchestrator-agent/index.ts` and `_shared/agent_solver_chain.ts`,
`agent_rule_nine.ts`, `agent_model_call.ts`, `agent_charge_order.ts`, `agent_pass_evidence.ts`,
`agent_dial_discipline.ts` and `agent_wake_brief.ts` (new), each from this branch at `2602072e`
(`node --test tests/*.test.mjs` 322 of 322). The deploy was made by a helper session, which fetched v44 back and
compared each file's bytes with the repo's: eight of eight equal. Two checks made here, independent of it: the repo's
sha256 of `index.ts` (`ccd802e601c6f278…`), `agent_wake_brief.ts` and `agent_rule_nine.ts` equal the ones it reported; and the
prompt hash the function records on a consult with a brief, computed from the repo's source before any run
(`0a36353c…`), is the hash on all of run b848a046's first seven consults. The same computation gives v31's prompt
(`0f8d980d…`) for a pass with no brief, the hash on all 336 consults v43 recorded in its last ten days. The row's hash
is `index.ts` alone; the earlier rows' hashes were not re-derived here.
**v45, the same night, between 04:13:48 and 04:17:37 UTC** (the last consult on v44's prompt and the first on v45's):
one file changed, `_shared/agent_wake_brief.ts` (the wake section: an answer to a brief with subjects is never empty,
`db/checks/0488` §6), from this branch at `17bbf1ea`. The helper fetched v45 back: eight of eight files equal the
repo's. The prompt hash computed from the repo before the deploy (`85f8d441…`) is on all 29 consults of run a95e51a3.
The row's hash is `index.ts`, unchanged from v44.
**v46 to v49 (agent v33), 2026-11-13, for G543 and `db/checks/0492`.** Each by the same helper and the same check
(eight of eight files equal to the repo's bytes, fetched back): v46 the fallback chain, the per-model key count and the
model probe (probed 16:31:52 UTC); v47 `fallback_only` (live by 16:39 UTC); v48 the replay of a stored pass and
directives kept to 1,200 characters (replayed 19:57:30 UTC); v49 the primary bounded at 65 s and `by_fallback_model`,
(index.ts sha256 `4f16ecf456f46a55…`, 73,054 bytes). The prompt is unchanged from v45
(`85f8d441…` on every consult of runs 9085ca36 and 7a08f52a). v49's deploy time is bounded by the helper's report,
which followed the replay at 19:57:30 and reached this session before its next clock read, 20:13:51 UTC; the deploy
itself was not timed.

**v50 and v51 (agent v34), 2026-11-14, for 0836 and `db/checks/0494` (G541, G548).** Now nine files: the eight and
`_shared/agent_directive_facts.ts`. v50 at 06:27:19 UTC (the helper's `date -u` after the deploy call returned): the
prompt names `held_for_car_due` and says a waiting car is written again from this brief's numbers; a directive's facts
about a cut car are read against the brief, a fallback's contradicted directive is not applied, and
`POST {"grade_pass_ids": [...]}` grades stored passes (used at 06:27:45 UTC on 266 passes). v51 at 07:32:38 UTC changes
comments only in `index.ts` and `agent_directive_facts.ts` (the migration, check and finding numbers, renumbered after
two other branches took them), so the deployed source is the repo's. Both: nine of nine files equal to the repo's
bytes fetched back (`index.ts` sha256 `0df51439…`, 77,714 bytes at v51). The prompt hash computed from the repo before
v50, `067422dd…`, is the one all 16 consults of run 7435e685 after 06:27:19 recorded, and is unchanged at v51.


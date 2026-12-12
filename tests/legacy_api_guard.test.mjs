// otto-q-api's write guard (edge-functions/otto-q-api/write_guard.ts) and the deploy posture of every edge function
// (edge-functions/deploy_posture.json). Fake keys only.
//
// WHAT EACH PART PROVES
//   1. reads      GET and HEAD stay open, so the apps that read with no key keep working, except the depot key
//                 inventory, which needs the service key.
//   2. source key a valid source key posts notifications and nothing else: minting keys, rewriting AI guardrails and
//                 promoting a model version are refused with 403, which is the hole the first rung (G394) left.
//   3. service    the service key passes every write; a wrong one, the public key, an empty one, and any key when the
//                 function's own service key is unset are all refused (fails closed).
//   4. wiring     index.ts imports the guard and calls it before the first route, and the old !== compare is gone.
//   5. posture    every function directory has an entry; every function deployed with verify_jwt off still carries its
//                 own check; no edge function compares a service key or bridge token with === or !==.
import assert from "node:assert/strict";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import test, { describe } from "node:test";

import {
  bearerOf, constantTimeEqual, decideLegacyRequest, refusalFor, SERVICE_ONLY_READS, SOURCE_KEY_WRITES,
} from "../edge-functions/otto-q-api/write_guard.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const FN = join(ROOT, "edge-functions");
const SERVICE = "fake-service-role-key-0123456789abcdef";
const PUBLIC = "fake-anon-public-key-abcdef0123456789";

const ask = (method, path, { source = false, bearer = null, serviceKey = SERVICE } = {}) =>
  decideLegacyRequest({
    method, path, sourceKeyValid: source,
    authorization: bearer === null ? null : `Bearer ${bearer}`,
    serviceKey,
  });

describe("1. reads", () => {
  test("ordinary reads need nothing", async () => {
    for (const p of ["/health", "/api/v1/fleet/summary", "/api/v1/energy/history", "/api/v1/ottow/notifications"]) {
      for (const m of ["GET", "HEAD", "get"]) assert.deepEqual(await ask(m, p), { allow: true, reason: "read", via: "none" });
    }
  });
  test("the key inventory needs the service key", async () => {
    for (const p of ["/api/v1/ottow/api-keys", "/api/v1/ottow/api-keys/"]) {
      assert.equal((await ask("GET", p)).allow, false);
      assert.equal((await ask("GET", p, { source: true })).allow, false, "a source key cannot list keys");
      assert.equal((await ask("GET", p, { bearer: PUBLIC })).allow, false);
      assert.equal((await ask("GET", p, { bearer: SERVICE })).allow, true);
    }
    const r = refusalFor(await ask("GET", "/api/v1/ottow/api-keys"));
    assert.equal(r.status, 401);
  });
});

describe("2. source key", () => {
  test("may post notifications", async () => {
    assert.deepEqual(SOURCE_KEY_WRITES, [["POST", "/api/v1/ottow/notifications/ingest"]]);
    const d = await ask("POST", "/api/v1/ottow/notifications/ingest", { source: true });
    assert.deepEqual(d, { allow: true, reason: "source_key_route", via: "source_key" });
    assert.equal((await ask("POST", "/api/v1/ottow/notifications/ingest/", { source: true })).allow, true);
  });
  test("may not mint keys, rewrite guardrails, promote models or move vehicles", async () => {
    const routes = [
      ["POST", "/api/v1/ottow/api-keys"],
      ["DELETE", "/api/v1/ottow/api-keys/7e0c1b8a-0000-4000-8000-000000000001"],
      ["PUT", "/api/v1/ai/guardrails"],
      ["POST", "/api/v1/ai/model-versions/7e0c1b8a-0000-4000-8000-000000000002/promote"],
      ["PATCH", "/api/v1/vehicles/7e0c1b8a-0000-4000-8000-000000000003/state"],
      ["PUT", "/api/v1/ottow/notifications/ingest"],
    ];
    for (const [m, p] of routes) {
      const d = await ask(m, p, { source: true });
      assert.equal(d.allow, false, `${m} ${p}`);
      assert.equal(d.reason, "source_key_not_for_route");
      assert.equal(refusalFor(d).status, 403);
    }
  });
});

describe("3. service key", () => {
  test("passes every write", async () => {
    for (const [m, p] of [["POST", "/api/v1/ottow/api-keys"], ["PUT", "/api/v1/ai/guardrails"], ["DELETE", "/x"]]) {
      assert.deepEqual(await ask(m, p, { bearer: SERVICE }), { allow: true, reason: "service_key", via: "service_key" });
    }
  });
  test("anything else is refused", async () => {
    assert.equal((await ask("POST", "/api/v1/ai/guardrails")).reason, "no_credential");
    for (const b of [PUBLIC, SERVICE + "x", SERVICE.slice(0, -1), "x"]) {
      const d = await ask("PUT", "/api/v1/ai/guardrails", { bearer: b });
      assert.deepEqual(d, { allow: false, reason: "not_accepted", via: "none" });
      assert.equal(refusalFor(d).status, 401);
    }
  });
  test("an unset service key opens nothing", async () => {
    for (const serviceKey of [undefined, null, "", "   "]) {
      assert.equal((await ask("POST", "/api/v1/ottow/api-keys", { bearer: "", serviceKey })).allow, false);
      assert.equal((await ask("POST", "/api/v1/ottow/api-keys", { bearer: "anything", serviceKey })).allow, false);
      assert.equal((await ask("GET", "/api/v1/ottow/api-keys", { bearer: "", serviceKey })).allow, false);
    }
  });
  test("bearer parsing and the comparator", async () => {
    assert.equal(bearerOf("Bearer abc"), "abc");
    assert.equal(bearerOf("bearer   abc  "), "abc");
    assert.equal(bearerOf("Basic abc"), null);
    assert.equal(bearerOf("Bearer a b"), null);
    assert.equal(bearerOf(null), null);
    assert.equal(await constantTimeEqual("abc", "abc"), true);
    assert.equal(await constantTimeEqual("abd", "abc"), false);
    assert.equal(await constantTimeEqual("", ""), false, "an empty secret never matches");
  });
  test("the comparator has no early exit and the module compares no credential with === or !==", () => {
    const src = readFileSync(join(FN, "otto-q-api", "write_guard.ts"), "utf8");
    const body = src.slice(src.indexOf("export async function constantTimeEqual"), src.indexOf("export function bearerOf"));
    assert.ok(!/return[^;]*;[\s\S]*return/.test(body.replace(/^.*\n/, "")), "one return, after the fold");
    assert.ok(!/\b(break|continue)\b/.test(body));
    assert.ok(!/\b(bearer|secret|serviceKey|presented)\s*[!=]==(?!\s*null\b)/.test(src), "only null checks, never a value compare");
    // the check catches what it exists to catch
    assert.ok(/\b(bearer|secret|serviceKey|presented)\s*[!=]==(?!\s*null\b)/.test("if (bearer !== secret) return"));
  });
  test("SERVICE_ONLY_READS is anchored", () => {
    for (const re of SERVICE_ONLY_READS) assert.ok(re.source.startsWith("^") && re.source.endsWith("$"));
  });
});

describe("4. wiring in index.ts", () => {
  const src = readFileSync(join(FN, "otto-q-api", "index.ts"), "utf8");
  test("imported and called before the first route", () => {
    assert.match(src, /import \{ decideLegacyRequest, refusalFor \} from "\.\/write_guard\.ts";/);
    const call = src.indexOf("await decideLegacyRequest(");
    const firstRoute = src.search(/if \(method === "(GET|POST|PUT|PATCH|DELETE)" && path/);
    assert.ok(call > 0 && firstRoute > 0 && call < firstRoute, "the guard runs before any route");
    assert.ok(call > src.indexOf("authenticatedSource = {"), "after the source key is looked up");
    assert.match(src.slice(call, call + 600), /if \(!guard\.allow\)/);
  });
  test("the first rung's plain compare is gone", () => {
    assert.ok(!src.includes("bearer !== supabaseServiceKey"));
    assert.ok(!/[!=]==\s*supabaseServiceKey/.test(src));
  });
});

describe("5. deploy posture", () => {
  const posture = JSON.parse(readFileSync(join(FN, "deploy_posture.json"), "utf8"));
  const dirs = readdirSync(FN).filter((d) => !d.startsWith("_") && statSync(join(FN, d)).isDirectory());
  test("every function directory has an entry, and every entry a directory", () => {
    assert.deepEqual(Object.keys(posture.functions).sort(), dirs.sort());
  });
  test("every function with verify_jwt off still carries its own check", () => {
    for (const [slug, p] of Object.entries(posture.functions)) {
      assert.equal(typeof p.verify_jwt, "boolean", slug);
      if (p.verify_jwt) continue;
      const marker = p.in_code_check ?? p.open_by_decision;
      assert.ok(marker, `${slug}: verify_jwt off needs in_code_check or open_by_decision`);
      const src = readFileSync(join(FN, slug, "index.ts"), "utf8");
      assert.ok(src.includes(marker), `${slug}: index.ts no longer contains ${marker}`);
    }
  });
  test("no edge function compares a service key or bridge token with === or !==", () => {
    const bad = /(===|!==)\s*(`Bearer \$\{\s*serviceKey\s*\}`|serviceKey\b|SERVICE_KEY\b|supabaseServiceKey\b|BRIDGE_TOKEN\b)|\b(SERVICE_KEY|BRIDGE_TOKEN|supabaseServiceKey)\s*(===|!==)\s*(?!undefined|null)/;
    const hits = [];
    for (const d of dirs) {
      const src = readFileSync(join(FN, d, "index.ts"), "utf8");
      src.split("\n").forEach((line, i) => { if (bad.test(line)) hits.push(`${d}/index.ts:${i + 1}: ${line.trim()}`); });
    }
    assert.deepEqual(hits, []);
  });
});

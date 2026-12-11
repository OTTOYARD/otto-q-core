// ============================================================================
// otto-q-api WRITE GUARD (G394, second rung) — who may change what through the legacy API
// ============================================================================
// The legacy API writes every route with the SERVICE ROLE and is deployed with verify_jwt OFF, so the platform checks
// nothing and this file is the whole lock. The first rung (2026-10-10, never deployed) required "a minted source key
// OR the service key" for any non-GET request. That left one hole wide enough to undo the lock: a source key exists to
// let ONE webhook source post incident notifications, yet it then passed for EVERY write route, including
// POST /api/v1/ottow/api-keys (mint more keys), PUT /api/v1/ai/guardrails (rewrite the AI guardrails) and
// POST /api/v1/ai/model-versions/:id/promote. Four of the five keys in ottow_api_keys were minted after 2026-04-19,
// while the door was open to anyone (read 2026-12-11), so "holds a source key" proves nothing about who you are.
//
// The rules, in order. Nothing here touches the database or the network; the route handler asks before any route.
//   1. OPTIONS is the CORS preflight and is answered before this guard.
//   2. GET and HEAD stay open (the apps read fleet/summary, energy/history, ai/... and ottow/... reads with no key;
//      four weeks of logs show nothing else), EXCEPT the reads listed in SERVICE_ONLY_READS, which hand out what a
//      caller could use to attack the system (the depot's key inventory).
//   3. A valid source key may write exactly the routes in SOURCE_KEY_WRITES: the notification ingest it was minted for.
//   4. Every other write needs the service-role key as the Bearer token, compared in constant time.
//
// Fails closed: an unset or empty service key matches nothing, so a misconfigured deploy refuses every write.
// ============================================================================

export type GuardDecision = {
  allow: boolean;
  /** why, in the guard's closed vocabulary; never echoes a credential */
  reason:
    | "read"
    | "source_key_route"
    | "service_key"
    | "service_only_read"
    | "source_key_not_for_route"
    | "no_credential"
    | "not_accepted";
  via: "none" | "source_key" | "service_key";
};

/** Routes a source key (X-OTTO-Q-API-Key, hashed in ottow_api_keys) may write. Method + exact path. */
export const SOURCE_KEY_WRITES: ReadonlyArray<readonly [string, string]> = [
  ["POST", "/api/v1/ottow/notifications/ingest"],
];

/** Reads that need the service key: each returns something a caller could use to get further in. */
export const SERVICE_ONLY_READS: ReadonlyArray<RegExp> = [
  /^\/api\/v1\/ottow\/api-keys\/?$/,
];

const enc = new TextEncoder();

async function digest(text: string): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(text)));
}

/** Constant-time equality: SHA-256 both sides (fixed 32 bytes, hides the secret's length), fold every byte's XOR with no
 *  early exit. An empty secret never matches. Same algorithm as _shared/blackbox_auth.ts timingSafeEqualText, kept in
 *  this directory so the function deploys as itself (its two files) with nothing shared to forget. */
export async function constantTimeEqual(presented: string, secret: string): Promise<boolean> {
  const [a, b] = await Promise.all([digest(presented), digest(secret)]);
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return (diff | (secret.length === 0 ? 1 : 0)) === 0;
}

export function bearerOf(authorization: string | null | undefined): string | null {
  const m = /^Bearer[ ]+(\S+)[ ]*$/i.exec(authorization ?? "");
  return m ? m[1] : null;
}

export async function decideLegacyRequest(input: {
  method: string;
  path: string;
  /** true when X-OTTO-Q-API-Key hashed to an active row */
  sourceKeyValid: boolean;
  authorization: string | null | undefined;
  serviceKey: string | null | undefined;
}): Promise<GuardDecision> {
  const method = input.method.toUpperCase();
  const path = input.path.length > 1 ? input.path.replace(/\/+$/, "") : input.path;
  const bearer = bearerOf(input.authorization);
  const secret = (input.serviceKey ?? "").trim();
  // The comparison always runs when a bearer is presented, whatever the route, so timing does not reveal the route class.
  const serviceOk = bearer !== null ? await constantTimeEqual(bearer, secret) : false;

  if (method === "GET" || method === "HEAD") {
    const sensitive = SERVICE_ONLY_READS.some((re) => re.test(path));
    if (!sensitive) return { allow: true, reason: "read", via: "none" };
    if (serviceOk) return { allow: true, reason: "service_key", via: "service_key" };
    return { allow: false, reason: "service_only_read", via: "none" };
  }

  if (serviceOk) return { allow: true, reason: "service_key", via: "service_key" };

  if (input.sourceKeyValid) {
    const allowed = SOURCE_KEY_WRITES.some(([m, p]) => m === method && p === path);
    return allowed
      ? { allow: true, reason: "source_key_route", via: "source_key" }
      : { allow: false, reason: "source_key_not_for_route", via: "none" };
  }

  return { allow: false, reason: bearer === null ? "no_credential" : "not_accepted", via: "none" };
}

/** The refusal's words, per reason. 401 when no usable credential was shown, 403 when one was shown for the wrong route. */
export function refusalFor(d: GuardDecision): { status: number; code: string; message: string } {
  switch (d.reason) {
    case "source_key_not_for_route":
      return { status: 403, code: "FORBIDDEN", message: "a source key may only post notifications to /api/v1/ottow/notifications/ingest" };
    case "service_only_read":
      return { status: 401, code: "UNAUTHORIZED", message: "this read needs the service key" };
    default:
      return { status: 401, code: "UNAUTHORIZED", message: "a write needs the service key, or a source key on its own route" };
  }
}

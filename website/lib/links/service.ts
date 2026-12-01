// The service behind shared links: create, read, stop, sweep. PROTOCOL.md is the contract.
//
// It never sees a key, a title or a word: only locked bytes. It keeps no address, no device
// detail and no log line of its own. The route handlers in app/api are thin wrappers round this.

import { createHash, createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import type { Alert } from "./alerts.ts";
import {
  PROOF, challengeExpiry, makeChallenge, makeKeyPass, makePass, openKeyPass, passId, passIdFor,
  verifyAppAssertion, verifyAppAttest, verifyIntegrityVerdict,
} from "./proof.ts";
import type { Store } from "./store.ts";

/**
 * A whole number above zero from the environment, or `fallback`. An empty, negative or mistyped
 * setting must not turn a limit off: `Number("abc")` is NaN, and no count is ever above NaN.
 */
export function positiveInt(v: string | undefined, fallback: number): number {
  const n = Number(v);
  return v !== undefined && v.trim() !== "" && Number.isSafeInteger(n) && n > 0 ? n : fallback;
}

export const LIMITS = {
  version: 1,
  /**
   * The largest locked copy kept: 512 KiB, so a family member's whole ring handed to their own
   * phone travels as one link (about 100 ordinary blessings, or 30 of the longest). It was 64 KiB
   * until 2026-11-18. See PROTOCOL.md §5.
   */
  maxBytes: 524288,
  /** Version byte, nonce, tag, and the two bytes of "{}". */
  minBytes: 1 + 12 + 16 + 2,
  lifeMs: 30 * 24 * 60 * 60 * 1000,
  /**
   * Everyone together, per UTC day. 12 MiB (6 MiB until 2026-11-18, when a ring could be one link):
   * thirty full days are 360 MiB, inside Neon's free 0.5 GB.
   */
  dayLinks: positiveInt(process.env.LINKS_DAY_LINKS, 1000),
  dayBytes: positiveInt(process.env.LINKS_DAY_BYTES, 12 * 1024 * 1024),
  /** One client (see clientOf in app/api/b/http.ts): [how many, in how many milliseconds]. */
  create: [10, 10 * 60 * 1000] as const,
  createDay: [40, 24 * 60 * 60 * 1000] as const,
  /**
   * One client's bytes in a day (added with the 512 KiB cap): a family handing over three or four
   * rings fits; one network cannot spend the whole day's allowance alone.
   */
  createBytesDay: [3 * 1024 * 1024, 24 * 60 * 60 * 1000] as const,
  read: [120, 60 * 1000] as const,
  stop: [30, 60 * 1000] as const,
  /**
   * Read and create ceilings for newcomers. A flood of new addresses cannot consume the
   * individual allowances of senders still being counted. The store caps creates per day.
   */
  readAll: [positiveInt(process.env.LINKS_READS_PER_MINUTE, 3000), 60 * 1000] as const,
  createAll: [positiveInt(process.env.LINKS_CREATES_PER_MINUTE, 120), 60 * 1000] as const,
  /** Proof of the app: a challenge, then a proof, for each create, or to issue a legacy pass. */
  challenge: [20, 10 * 60 * 1000] as const,
  prove: [10, 10 * 60 * 1000] as const,
  proofAll: [300, 60 * 1000] as const,
  playDay: [40, 24 * 60 * 60 * 1000] as const,
  /** The day's use, as a share of the allowance, at which the owner is warned (once each a day). */
  warnAt: [50, 90] as const,
};

/** The base64-encoded locked copy plus up to 32 KiB for JSON and proof. */
export const MAX_CREATE_JSON = 4 * Math.ceil(LIMITS.maxBytes / 3) + PROOF.maxBody;

export const ID = /^[A-Za-z0-9_-]{22}$/;
const TOKEN = /^[A-Za-z0-9_-]{43}$/;

export type Answer = { status: number; headers?: Record<string, string>; json?: unknown; bytes?: Uint8Array };
type Body = Uint8Array | "too_big";
type RequestBody = Body | (() => Promise<Body>);

/**
 * Counts in memory only, so nothing about a client is ever written anywhere.
 *
 * Each kind of request ("create", "read", …) has its own table, so the day-long windows of one
 * kind cannot use up the room another needs. Every table has a hard bound. When one is full, the
 * sender who has gone longest without a request is dropped to make room: nobody is ever refused
 * because the table is full, and no request does more than a fixed, small amount of work. The
 * cost is that under a flood from more than `maxClients` addresses a sender's count
 * can be forgotten early. What still holds then are the ceilings newcomers share, which no
 * number of addresses can raise (LIMITS.readAll and createAll per minute; see takeWithCeiling),
 * and the daily budget (LIMITS.dayLinks, LIMITS.dayBytes). This is a deliberate trade: a full table that
 * refused unknown senders would let a flood lock honest people out, which is worse here than a
 * flood being held only by the shared ceilings.
 */
export class Limiter {
  /** The most senders counted at once, per kind of request. Past this a table does not grow. */
  static readonly maxClients = 20000;
  private tables = new Map<string, Map<string, { count: number; ends: number }>>();

  /** Take one from `client`'s allowance for `what`. Returns 0 if allowed, or the seconds to wait. */
  take(what: string, client: string, [max, windowMs]: readonly [number, number], now: number, amount = 1): number {
    let table = this.tables.get(what);
    if (!table) this.tables.set(what, (table = new Map()));
    let w = table.get(client);
    // A Map keeps the order things were put in, so taking a sender out and putting them back
    // moves them to the end: the front is always whoever has gone longest without a request.
    if (w) table.delete(client);
    if (!w || w.ends <= now) {
      if (table.size >= Limiter.maxClients) table.delete(table.keys().next().value as string);
      w = { count: 0, ends: now + windowMs };
    }
    table.set(client, w);
    if (w.count + amount > max) return Math.max(1, Math.ceil((w.ends - now) / 1000));
    w.count += amount;
    return 0;
  }

  /** Whether `client` is being counted for `what` right now (has a window that has not ended). */
  knows(what: string, client: string, now: number): boolean {
    const w = this.tables.get(what)?.get(client);
    return w !== undefined && w.ends > now;
  }

  /**
   * Take one from `client`'s own allowance; and if the limiter was not already counting them,
   * one from the allowance all newcomers share. A sender who is already being counted is held
   * only by their own limit, so a flood of new addresses cannot use up what honest people in the
   * middle of something need. A flood is held by the shared allowance, because every address in
   * it is a newcomer, the first time and again each time it is dropped from a full table.
   */
  takeWithCeiling(what: string, client: string, own: readonly [number, number], shared: readonly [number, number], now: number, ceiling = `${what}-all`): number {
    if (!this.knows(what, client, now)) {
      const wait = this.take(ceiling, EVERYONE, shared, now);
      if (wait) return wait;
    }
    return this.take(what, client, own, now);
  }

  /** Discard expired address hashes, including quiet clients who never come back. */
  forgetExpired(now: number): void {
    for (const table of this.tables.values()) {
      for (const [client, window] of table) if (window.ends <= now) table.delete(client);
    }
  }

  /** How many senders are being counted for `what` (for tests). */
  size(what: string): number {
    return this.tables.get(what)?.size ?? 0;
  }
}

/** The one name everyone is counted under for the ceilings that ignore who is asking. */
const EVERYONE = "*";

/** Proof of the app (lib/links/proof.ts). Absent, or with no secret, no proof is offered. */
export type Proof = {
  /** Signs challenges and passes (LINKS_PASS_SECRET). */
  secret: Uint8Array | null;
  /** Refuse to make a link without fresh proof (LINKS_REQUIRE_PROOF=1). */
  require: boolean;
  /** The App Attest root certificate (PEM): Apple's, or a test's own. */
  appleRoot: string;
  /** Accept App Attest's development environment (APP_ATTEST_ALLOW_DEVELOPMENT=1). */
  allowDevelopment: boolean;
  /** Play Integrity, when it is set up: the Cloud project number the app asks with, and Google's decoder. */
  play: { project: string; decode: (token: string, now: number) => Promise<unknown | null> } | null;
};

export type Deps = {
  store: Store | null;
  limiter: Limiter;
  now: () => number;
  random?: (n: number) => Uint8Array;
  proof?: Proof;
  /** Sends the owner a warning. Absent, none is sent. */
  alert?: Alert;
  /** Runs bookkeeping after the answer has gone (Next's after()). Errors are swallowed. */
  defer?: (task: () => Promise<unknown>) => void;
};

const b64url = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64url");
const hashOf = (token: string) => createHash("sha256").update(Buffer.from(token, "base64url")).digest("base64url");
const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z");
const refuse = (status: number, error: string, headers?: Record<string, string>): Answer => ({ status, headers, json: { error } });
const slow = (seconds: number) => refuse(429, "slow_down", { "Retry-After": String(seconds) });
const unavailable = () => refuse(503, "unavailable", { "Retry-After": "3600" });
const dayOf = (ms: number) => new Date(ms).toISOString().slice(0, 10);

function proofAdmission(limiter: Limiter, kind: "challenge" | "prove", client: string, now: number): number {
  const other = kind === "challenge" ? "prove" : "challenge";
  // An address that just obtained a challenge is already in the middle of the proof flow.
  if (limiter.knows(other, client, now)) return limiter.take(kind, client, LIMITS[kind], now);
  return limiter.takeWithCeiling(kind, client, LIMITS[kind], LIMITS.proofAll, now, "proof-newcomers");
}

/** Run `task` after answering, never letting it fail or slow the answer. */
function later(deps: Deps, task: () => Promise<unknown>) {
  const safe = () => task().catch(() => {});
  if (deps.defer) deps.defer(safe);
  else void safe();
}

/** Warn the owner, once a threshold a day, when this request carried the day's use across it. */
async function warnIfCrossed(deps: Deps, day: string, spent: { links: number; bytes: number }, added: { links: number; bytes: number }) {
  if (!deps.store) return;
  for (const [what, total, step, allowance] of [
    ["links", spent.links, added.links, LIMITS.dayLinks],
    ["bytes", spent.bytes, added.bytes, LIMITS.dayBytes],
  ] as const) {
    for (const percent of LIMITS.warnAt) {
      const line = (allowance * percent) / 100;
      if (!(total - step < line && total >= line)) continue;
      // the count makes it once a day even if two servers see the crossing
      if ((await deps.store.count(day, `warned:${what}:${percent}`)) !== 1 || !deps.alert) continue;
      await deps.alert(
        `Upon Thy Head: ${percent}% of today's link ${what} used`,
        [
          `Today (${day}, UTC) the link service has passed ${percent}% of its daily allowance of ${what}.`,
          ``,
          `Links: ${spent.links} of ${LIMITS.dayLinks}`,
          `Bytes: ${spent.bytes} of ${LIMITS.dayBytes}`,
          ``,
          `At 100% no more links can be made until midnight UTC. GET /api/status for the day's counts.`,
        ].join("\n"),
      );
    }
  }
}

/** POST /api/b */
export async function create(deps: Deps, input: {
  contentType: string | null;
  body: RequestBody;
  client: string;
  pass?: string | null;
}): Promise<Answer> {
  const type = mediaType(input.contentType);
  if (type !== "application/octet-stream" && type !== "application/json") return refuse(415, "type");
  if (!deps.store) return unavailable();
  const store = deps.store;
  const now = deps.now();
  // Take the request allowance before pulling a potentially large JSON body into memory.
  const wait = deps.limiter.takeWithCeiling("create", input.client, LIMITS.create, LIMITS.createAll, now) ||
    deps.limiter.take("create-day", input.client, LIMITS.createDay, now);
  if (wait) return slow(wait);
  const received = typeof input.body === "function" ? await input.body() : input.body;
  if (received === "too_big" || received.length > (type === "application/json" ? MAX_CREATE_JSON : LIMITS.maxBytes)) return refuse(413, "too_big");
  let body = received;
  let proofFields: Record<string, unknown> | null = null;
  if (type === "application/json") {
    const envelope = jsonObject(body);
    if (typeof envelope?.locked !== "string") return refuse(400, "format");
    if (body.length - envelope.locked.length > PROOF.maxBody) return refuse(413, "too_big");
    const copy = fromBase64(envelope.locked);
    if (copy === null) return refuse(400, "format");
    body = copy;
    proofFields = asObject(envelope.proof);
    if (envelope.proof != null && !proofFields) return refuse(400, "format");
  }
  if (body.length > LIMITS.maxBytes) return refuse(413, "too_big");
  if (body.length < LIMITS.minBytes) return refuse(400, "too_small");
  if (body[0] !== LIMITS.version) return refuse(400, "version");
  const bytesWait = deps.limiter.take("create-bytes-day", input.client, LIMITS.createBytesDay, now, body.length);
  if (bytesWait) return slow(bytesWait);
  const day = dayOf(now);

  let proven = false;
  let keyPass: { key: string; keyExpires: string } | undefined;
  if (proofFields) {
    const proof = deps.proof;
    if (!proof?.secret) return unavailable();
    const checked = await checkProof(deps, store, { ...proof, secret: proof.secret }, proofFields, input.client, deps.now(), body);
    if ("status" in checked) return checked;
    if (checked.keyPass) keyPass = { key: checked.keyPass.key, keyExpires: iso(checked.keyPass.expires) };
    proven = true;
  } else if (deps.proof?.require || type === "application/json") {
    later(deps, () => store.count(day, "links:refused_no_proof"));
    return refuse(403, "proof");
  } else if (input.pass) {
    // Older store builds can still share during rollout. Their pass cannot satisfy require-proof.
    const pass = deps.proof?.secret ? passId(deps.proof.secret, input.pass, now) : null;
    if (!pass) {
      later(deps, () => store.count(day, "pass:refused"));
      return refuse(401, "pass");
    }
    // A pass lasts seven days and goes with the phone from network to network, so it has its own
    // byte allowance too: one proven phone cannot spend the whole day's budget alone.
    const passWait = deps.limiter.take("create-pass", pass, LIMITS.create, now) || deps.limiter.take("create-pass-day", pass, LIMITS.createDay, now) ||
      deps.limiter.take("create-pass-bytes-day", pass, LIMITS.createBytesDay, now, body.length);
    if (passWait) return slow(passWait);
    proven = true;
  }

  let spent;
  try {
    spent = await store.spend(day, 1, body.length, { links: LIMITS.dayLinks, bytes: LIMITS.dayBytes });
  } catch {
    return unavailable();
  }
  if (spent.refused) {
    const midnight = Date.UTC(+day.slice(0, 4), +day.slice(5, 7) - 1, +day.slice(8, 10) + 1);
    return refuse(503, "full", { "Retry-After": String(Math.ceil((midnight - now) / 1000)) });
  }
  later(deps, () => warnIfCrossed(deps, day, spent, { links: 1, bytes: body.length }));

  const random = deps.random ?? ((n: number) => new Uint8Array(randomBytes(n)));
  const stop = b64url(random(32));
  const expires = Math.floor((now + LIMITS.lifeMs) / 1000) * 1000;
  for (let attempt = 0; attempt < 3; attempt++) {
    const id = b64url(random(16));
    let kept;
    try {
      kept = await store.put(id, { bytes: body, expires, stopHash: hashOf(stop) });
    } catch {
      return unavailable();
    }
    if (kept) {
      later(deps, async () => {
        await store.count(day, proven ? "links:proven" : "links:unproven");
        if (proofFields) await store.count(day, "links:request_proven");
      });
      return { status: 201, json: { id, expires: iso(expires), stop, ...keyPass } };
    }
  }
  return unavailable();
}

/** GET /api/b/<id> */
export async function read(deps: Deps, input: { id: string; client: string }): Promise<Answer> {
  const now = deps.now();
  if (!ID.test(input.id)) return refuse(404, "not_found");
  const wait = deps.limiter.takeWithCeiling("read", input.client, LIMITS.read, LIMITS.readAll, now);
  if (wait) return slow(wait);
  if (!deps.store) return unavailable();
  let copy;
  try {
    copy = await deps.store.get(input.id);
  } catch {
    return unavailable();
  }
  if (!copy) return refuse(410, "gone");
  if (copy.expires <= now) {
    // An expired copy is gone whether or not this erase works; the sweep erases it later if not.
    await deps.store.remove(input.id).catch(() => {});
    return refuse(410, "gone");
  }
  return { status: 200, bytes: copy.bytes, headers: { "Content-Type": "application/octet-stream", "Blessing-Expires": iso(copy.expires) } };
}

/** DELETE /api/b/<id>, with "Authorization: Bearer <stop token>" */
export async function stop(deps: Deps, input: { id: string; authorization: string | null; client: string }): Promise<Answer> {
  const now = deps.now();
  if (!ID.test(input.id)) return refuse(404, "not_found");
  // The token's shape is checked before anything is counted, so a request with no usable token
  // costs nothing. Stopping has no ceiling for everyone together: it can only erase a copy, it
  // needs that copy's own 256-bit token, and a sender must always be able to stop their link.
  const token = /^Bearer ([^\s]+)$/.exec(input.authorization ?? "")?.[1];
  if (!token || !TOKEN.test(token)) return refuse(401, "no_token", { "WWW-Authenticate": "Bearer" });
  const wait = deps.limiter.take("stop", input.client, LIMITS.stop, now);
  if (wait) return slow(wait);
  if (!deps.store) return unavailable();
  let copy;
  try {
    copy = await deps.store.get(input.id);
  } catch {
    return unavailable();
  }
  if (!copy || copy.expires <= now) {
    // as in read: an expired copy is gone even if this erase fails
    if (copy) await deps.store.remove(input.id).catch(() => {});
    return refuse(410, "gone");
  }
  const a = Buffer.from(hashOf(token)), b = Buffer.from(copy.stopHash);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return refuse(403, "wrong_token");
  try {
    await deps.store.remove(input.id);
  } catch {
    return unavailable();
  }
  return { status: 204 };
}

/**
 * POST /api/proof/challenge: a challenge to prove against. With Play Integrity set up, also the
 * Cloud project number the app asks Google with; without it the Android app sends no proof.
 */
export async function challenge(deps: Deps, input: { client: string; forCreate?: boolean }): Promise<Answer> {
  if (!deps.proof?.secret || (input.forCreate && !deps.store)) return unavailable();
  const now = deps.now();
  const wait = proofAdmission(deps.limiter, "challenge", input.client, now);
  if (wait) return slow(wait);
  const c = makeChallenge(deps.proof.secret, now, deps.random, input.forCreate);
  return { status: 200, json: {
    challenge: c.challenge, expires: iso(c.expires),
    ...(input.forCreate ? { create: true } : {}),
    ...(deps.proof.play ? { android: { project: deps.proof.play.project } } : {}),
  } };
}

export const mediaType = (value: string | null) => (value ?? "").split(";")[0].trim().toLowerCase();

function asObject(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : null;
}

function jsonObject(bytes: Uint8Array): Record<string, unknown> | null {
  try {
    return asObject(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)));
  } catch {
    return null;
  }
}

function fromBase64(value: string): Buffer | null {
  const bytes = Buffer.from(value, "base64");
  return bytes.toString("base64") === value ? bytes : null;
}

type CheckedProof = { what: string; keyPass?: { key: string; expires: number } };

async function checkProof(
  deps: Deps, store: Store, proof: Proof & { secret: Uint8Array }, fields: Record<string, unknown>,
  client: string, now: number, locked?: Uint8Array,
): Promise<Answer | CheckedProof> {
  const platform = fields.platform;
  const challenge = fields.challenge;
  if ((platform !== "ios" && platform !== "android") || typeof challenge !== "string") return refuse(400, "format");
  const day = dayOf(now);
  const failed = (reason: string, answer = refuse(400, "proof")) => {
    later(deps, async () => {
      await store.count(day, `proof:${platform}:failed`);
      await store.count(day, `proof:${platform}:failed:${reason}`);
    });
    return answer;
  };
  const badFormat = () => failed("format", refuse(400, "format"));
  const expires = challengeExpiry(proof.secret, challenge, now, locked !== undefined);
  if (expires === null) return failed("challenge");
  // Issuing a challenge or submitting a bad MAC cannot take verification capacity.
  const wait = deps.limiter.take("proof-work", EVERYONE, LIMITS.proofAll, now);
  if (wait) return slow(wait);
  const claimHash = locked ? createHash("sha256").update(challenge).digest("base64url") : null;
  const replay = () => failed("replay", refuse(409, "replay"));
  const clientData = locked
    ? `POST /api/b\n${challenge}\n${createHash("sha256").update(locked).digest("base64url")}`
    : challenge;

  let verdict;
  let keyPass: CheckedProof["keyPass"];
  if (platform === "ios") {
    const { keyId, key, assertion, attestation } = fields;
    if (typeof keyId !== "string" || keyId.length > 100) return badFormat();
    // A pass minted under a test root or with development enabled must not carry over when
    // the verifier's trust settings change, even if the challenge signing secret did not.
    const keySecret = createHmac("sha256", proof.secret)
      .update(`app-attest-key|${proof.allowDevelopment ? "development-allowed" : "production"}|${proof.appleRoot}`).digest();
    if (locked && (assertion !== undefined || key !== undefined)) {
      if (typeof assertion !== "string" || attestation !== undefined) return badFormat();
      const publicKey = typeof key === "string" ? openKeyPass(keySecret, key, keyId, now) : null;
      if (!publicKey) return failed("key_pass", refuse(401, "key"));
      const bytes = fromBase64(assertion);
      if (!bytes) return badFormat();
      verdict = verifyAppAssertion({ assertion: bytes, key: publicKey, challenge: clientData });
    } else {
      const bytes = typeof attestation === "string" ? fromBase64(attestation) : null;
      if (!bytes) return badFormat();
      verdict = verifyAppAttest({
        attestation: bytes, keyId, challenge: clientData, now,
        root: proof.appleRoot, allowDevelopment: proof.allowDevelopment,
      });
      if (locked && verdict.ok) keyPass = makeKeyPass(keySecret, keyId, verdict.publicKey, now);
    }
  } else {
    if (typeof fields.token !== "string" || !fields.token || fields.token.length > 16384) return badFormat();
    if (!proof.play) {
      later(deps, () => store.count(day, "proof:android:not_set_up"));
      return refuse(503, "not_set_up");
    }
    let payload: unknown;
    try {
      // Google can clear a token's verdicts on a second decode. Identify an already-claimed
      // challenge before using provider quota. The atomic claim below still decides races.
      if (claimHash && await store.hasClaimedChallenge(claimHash)) return replay();
      const providerWait = deps.limiter.take("play-decode-day", client, LIMITS.playDay, now);
      if (providerWait) return slow(providerWait);
      payload = await proof.play.decode(fields.token, now);
    } catch {
      return unavailable();
    }
    verdict = payload ? verifyIntegrityVerdict(payload, clientData, deps.now(), locked ? { issued: expires - PROOF.challengeLifeMs, expires } : undefined)
      : ({ ok: false, reason: "decode" } as const);
  }
  if (!verdict.ok) return failed(verdict.reason);
  if (deps.now() >= expires) return failed("challenge");
  if (claimHash) {
    try {
      if (!await store.claimChallenge(claimHash, expires + PROOF.replayGraceMs)) return replay();
    } catch {
      return unavailable();
    }
    if (deps.now() >= expires) return failed("challenge");
  }
  later(deps, () => store.count(day, `proof:${platform}:ok`));
  return { what: verdict.what, keyPass };
}

/** POST /api/proof: the reusable pass endpoint for older store builds. */
export async function prove(deps: Deps, input: { contentType: string | null; body: RequestBody; client: string }): Promise<Answer> {
  const now = deps.now();
  if (mediaType(input.contentType) !== "application/json") return refuse(415, "type");
  const proof = deps.proof;
  if (!proof?.secret || !deps.store) return unavailable();
  if (proof.require) return refuse(403, "proof");
  const wait = proofAdmission(deps.limiter, "prove", input.client, now);
  if (wait) return slow(wait);
  const body = typeof input.body === "function" ? await input.body() : input.body;
  if (body === "too_big" || body.length > PROOF.maxBody) return refuse(413, "too_big");
  const fields = jsonObject(body);
  if (!fields) return refuse(400, "format");
  const checked = await checkProof(deps, deps.store, { ...proof, secret: proof.secret }, fields, input.client, deps.now());
  if ("status" in checked) return checked;
  const p = makePass(proof.secret, passIdFor(proof.secret, checked.what), now);
  return { status: 200, json: { pass: p.pass, expires: iso(p.expires) } };
}

/** GET /api/status, for the owner: today's and yesterday's totals and counts. Nothing about who. */
export async function status(deps: Deps): Promise<Answer> {
  if (!deps.store) return unavailable();
  const now = deps.now();
  const one = async (day: string) => {
    const [spent, counts] = await Promise.all([deps.store!.spend(day, 0, 0), deps.store!.counts(day)]);
    return {
      day,
      links: spent.links,
      bytes: spent.bytes,
      allowance: { links: LIMITS.dayLinks, bytes: LIMITS.dayBytes },
      used: { links: Math.round((spent.links / LIMITS.dayLinks) * 1000) / 10, bytes: Math.round((spent.bytes / LIMITS.dayBytes) * 1000) / 10 },
      counts,
    };
  };
  try {
    return {
      status: 200,
      json: {
        today: await one(dayOf(now)),
        yesterday: await one(dayOf(now - 86400000)),
        proof: { offered: !!deps.proof?.secret, required: !!deps.proof?.require, android: !!deps.proof?.play, development: !!deps.proof?.allowDevelopment },
        warnings: !!deps.alert,
      },
    };
  } catch {
    return unavailable();
  }
}

/** The scheduled clean-up: erase every copy past its time. */
export async function sweep(deps: Deps): Promise<Answer> {
  if (!deps.store) return unavailable();
  try {
    return { status: 200, json: { erased: await deps.store.sweep(deps.now()) } };
  } catch {
    return unavailable();
  }
}

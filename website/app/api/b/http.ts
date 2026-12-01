// What the route handlers share: the service's dependencies, the headers every answer carries,
// and how a request's sender is counted without being remembered.

import { createHash, createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { readFileSync } from "node:fs";
import { isIP } from "node:net";
import { resendAlert } from "../../../lib/links/alerts.ts";
import { APPLE_APP_ATTEST_ROOT, PlayDecoder } from "../../../lib/links/proof.ts";
import { type Answer, type Deps, type Proof, Limiter, LIMITS } from "../../../lib/links/service.ts";
import { FileStore, theStore } from "../../../lib/links/store.ts";

// Next can bundle each route separately. Share the ceilings and address salt within one process.
const shared = globalThis as typeof globalThis & { uponThyHeadLinkLimits?: { limiter: Limiter; secret: Buffer } };
if (!shared.uponThyHeadLinkLimits) {
  const limiter = new Limiter();
  shared.uponThyHeadLinkLimits = { limiter, secret: randomBytes(32) };
  setInterval(() => limiter.forgetExpired(Date.now()), 60_000).unref();
}
const { limiter, secret: addressSalt } = shared.uponThyHeadLinkLimits;

function fixtureFetch(origin: string | undefined): typeof fetch | undefined {
  if (!origin || !/^http:\/\/127\.0\.0\.1:\d{1,5}$/.test(origin)) return;
  return (input, init) => {
    const url = new URL(String(input));
    if (url.origin === "https://oauth2.googleapis.com") return fetch(`${origin}/token`, { ...init, redirect: "error" });
    if (url.origin === "https://playintegrity.googleapis.com") return fetch(origin + url.pathname, { ...init, redirect: "error" });
    throw new Error("Unexpected proof provider in local fixture");
  };
}

function fixtureNow(file: string | undefined): () => number {
  if (!file) return Date.now;
  return () => {
    const offset = Number(readFileSync(file, "utf8"));
    return Date.now() + (Number.isSafeInteger(offset) ? offset : 0);
  };
}

/**
 * Proof of the app, from the environment (the full list is in PROTOCOL.md §4 "Proof of the app"):
 *   LINKS_PASS_SECRET             signs challenges and passes; at least 32 characters. Unset: no proof offered
 *   LINKS_REQUIRE_PROOF=1         require fresh proof for every create
 *   APP_ATTEST_ALLOW_DEVELOPMENT=1  accept App Attest's development environment (Xcode builds)
 *   PLAY_INTEGRITY_PROJECT_NUMBER + PLAY_INTEGRITY_SERVICE_ACCOUNT (the JSON key): Android's proof
 */
let proof: Proof | undefined;
function proofOf(fixtures: boolean, env = process.env): Proof {
  if (proof) return proof;
  const secret = (env.LINKS_PASS_SECRET ?? "").length >= 32 ? new Uint8Array(Buffer.from(env.LINKS_PASS_SECRET!, "utf8")) : null;
  const project = (env.PLAY_INTEGRITY_PROJECT_NUMBER ?? "").trim();
  const localFetch = fixtures ? fixtureFetch(env.LINKS_TEST_PLAY_ORIGIN) : undefined;
  let decoder = null;
  if (/^\d{6,20}$/.test(project)) {
    if (fixtures) {
      if (localFetch) decoder = PlayDecoder.from(env.LINKS_TEST_PLAY_ACCOUNT, localFetch);
    } else {
      decoder = PlayDecoder.from(env.PLAY_INTEGRITY_SERVICE_ACCOUNT);
    }
  }
  proof = {
    secret,
    require: env.LINKS_REQUIRE_PROOF === "1",
    appleRoot: (fixtures && env.LINKS_TEST_APP_ATTEST_ROOT) || APPLE_APP_ATTEST_ROOT,
    allowDevelopment: env.APP_ATTEST_ALLOW_DEVELOPMENT === "1" && env.VERCEL_ENV !== "production",
    play: decoder ? { project, decode: (token, now) => decoder.decode(token, now) } : null,
  };
  return proof;
}

/**
 * The service's dependencies. `defer` is Next's after() in a route, so warnings and counts are
 * written after the answer has gone.
 */
export function deps(defer?: (task: () => Promise<unknown>) => void): Deps {
  const store = theStore();
  const fixtures = process.env.LINKS_PROOF_FIXTURES_BUILT === "1" && !process.env.VERCEL && !process.env.VERCEL_ENV &&
    !!process.env.LINKS_LOCAL_DIR && store instanceof FileStore;
  return {
    store,
    limiter,
    now: fixtures ? fixtureNow(process.env.LINKS_TEST_CLOCK_FILE) : Date.now,
    proof: proofOf(fixtures),
    alert: resendAlert(),
    defer,
  };
}

/** On every answer from the service: never cached, never framed, never treated as a page. */
export const HEADERS = {
  "Cache-Control": "no-store",
  "Content-Security-Policy": "default-src 'none'; sandbox; frame-ancestors 'none'",
  "Cross-Origin-Resource-Policy": "same-origin",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff",
  "X-Robots-Tag": "noindex, nofollow, noarchive",
};

// A fresh secret each time the server starts. The address is mixed with it and only the mix is
// held, in memory, for as long as a rate-limit window lasts. It is never stored and never logged.
// Which address: only the one the platform's own proxy wrote. On Vercel that is
// `x-vercel-forwarded-for`, which Vercel sets itself and a client cannot supply. `x-forwarded-for`
// is never read: anyone can send it, and a sender who could choose their own address could give
// themselves a fresh allowance with every request. Anywhere else (this Mac, a test) there is no
// trusted proxy, so every request counts against one shared allowance.
export function clientOf(request: Request): string {
  const trusted = process.env.VERCEL === "1" ? request.headers.get("x-vercel-forwarded-for") : null;
  const address = networkOf(trusted?.trim() ?? "") || "shared";
  return createHmac("sha256", addressSalt).update(address).digest("base64url").slice(0, 22);
}

/**
 * The network an address belongs to, for counting. One household or phone is usually handed a
 * whole IPv6 /64 (2^64 addresses), so IPv6 senders are counted by their /64: otherwise one
 * sender could look like as many senders as they pleased. IPv4 addresses are counted singly.
 */
export function networkOf(address: string): string {
  const family = isIP(address);
  if (family !== 6) return family === 4 ? address : "";
  // The URL parser expands IPv4 tails to hex and gives all forms the same canonical spelling.
  const bare = new URL(`http://[${address.split("%")[0]}]`).hostname.slice(1, -1);
  const [head, tail] = bare.split("::");
  const front = head ? head.split(":") : [];
  const back = tail !== undefined && tail !== "" ? tail.split(":") : [];
  const gap = tail === undefined ? [] : new Array<string>(8 - front.length - back.length).fill("0");
  const groups = [...front, ...gap, ...back];
  if (groups.slice(0, 6).join(":") === "0:0:0:0:0:ffff") {
    return groups.slice(6).flatMap((part) => {
      const value = Number.parseInt(part, 16);
      return [value >> 8, value & 255];
    }).join(".");
  }
  return groups.slice(0, 4).join(":") + "::/64";
}

/** Vercel sends its cron secret as a Bearer header. Unset means nobody is authorized. */
export function authorized(request: Request, secret: string | undefined): boolean {
  if (!secret) return false;
  const digest = (value: string) => createHash("sha256").update(value).digest();
  return timingSafeEqual(digest(request.headers.get("authorization") ?? ""), digest(`Bearer ${secret}`));
}

export function respond(answer: Answer): Response {
  const headers = new Headers({ ...HEADERS, ...answer.headers });
  if (answer.bytes) return new Response(answer.bytes as BodyInit, { status: answer.status, headers });
  if (answer.json === undefined) return new Response(null, { status: answer.status, headers });
  headers.set("Content-Type", "application/json; charset=utf-8");
  return new Response(JSON.stringify(answer.json), { status: answer.status, headers });
}

/** Read the body only until it crosses the cap. */
export async function bodyOf(request: Request, cap: number = LIMITS.maxBytes): Promise<Uint8Array | "too_big"> {
  if (Number(request.headers.get("content-length") ?? 0) > cap) return "too_big";
  if (!request.body) return new Uint8Array();
  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > cap) {
        await reader.cancel().catch(() => {});
        return "too_big";
      }
      chunks.push(value);
    }
  } catch {
    // The sender went away mid-body. Half a body is no request: it is answered as an empty one,
    // which every route refuses, rather than thrown up to the framework to log.
    return new Uint8Array();
  }
  const out = new Uint8Array(size);
  let at = 0;
  for (const chunk of chunks) {
    out.set(chunk, at);
    at += chunk.length;
  }
  return out;
}

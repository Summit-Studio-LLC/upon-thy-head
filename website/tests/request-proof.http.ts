// The real Next server, built once and started on loopback, with a scratch FileStore.
// Provider calls stay on this machine. Nothing here writes an env file or a secret to disk.
//
// Rerun from website/. One heavy slot covers this process: the production build and the short
// HTTP phase. next start is detached and is not itself queued. Do not nest another heavy.
//   PATH="$HOME/.nvm/versions/node/v24.0.1/bin:$PATH" \
//     /Users/noahanderson/.t3/scratch/2026-11-25-please-take-a-look-at-6a416912/bin/heavy \
//     node --experimental-strip-types tests/request-proof.http.ts
import assert from "node:assert/strict";
import { spawn, type ChildProcess } from "node:child_process";
import { createHash, createVerify, generateKeyPairSync, randomBytes } from "node:crypto";
import { once } from "node:events";
import { mkdir, mkdtemp, cp, readdir, readFile, rename, rm, symlink, writeFile } from "node:fs/promises";
import { createServer as createNetServer } from "node:net";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import os from "node:os";
import path from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { appAttestFixture } from "./app-attest-fixture.ts";
import { lock, sample } from "./phone.mjs";
import { keyFromFragment, open, readRecord } from "../public/shared/format.js";
import { PROOF } from "../lib/links/proof.ts";

const here = path.resolve(import.meta.dirname, "..");
const fontMock = path.join(import.meta.dirname, "font-mock.cjs");
const record = sample();
const { locked, key } = lock(record);
const changed = Buffer.from(locked);
changed[changed.length - 1] ^= 1;
const APP_ID = PROOF.appleAppId;
const PACKAGE = PROOF.androidPackage;
const PROJECT = "123456789012";
const DAY = 24 * 60 * 60 * 1000;
const WINDOW = 11 * 60 * 1000;

const major = Number(process.versions.node.split(".")[0]);
if (major < 24) {
  console.error(`Node ${process.version} cannot run this. Use Node 24 or newer, under heavy:\n  PATH="$HOME/.nvm/versions/node/v24.0.1/bin:$PATH" /Users/noahanderson/.t3/scratch/2026-11-25-please-take-a-look-at-6a416912/bin/heavy node --experimental-strip-types tests/request-proof.http.ts`);
  process.exit(2);
}

const proofModule = await import("../lib/links/proof.ts") as Record<string, unknown>;
const missing = ["makeKeyPass", "openKeyPass", "verifyAppAssertion"].filter((name) => typeof proofModule[name] !== "function");
if (missing.length) {
  console.error(`Verifier is not ready (${missing.join(", ")} is not exported). Not starting a build.`);
  process.exit(2);
}
await import("../lib/links/service.ts");

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const accountEmail = "request-proof@example.invalid";
const playAccount = JSON.stringify({
  client_email: accountEmail,
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }),
});
const passSecret = randomBytes(32).toString("base64url");
const cronSecret = randomBytes(32).toString("base64url");
const statusOnly = randomBytes(32).toString("base64url");

const scratch = await mkdtemp(path.join(os.tmpdir(), "request-proof-"));
const site = path.join(scratch, "site");
const attestHome = path.join(scratch, "attest");
const clockFile = path.join(scratch, "clock");
await mkdir(attestHome);
await writeFile(clockFile, "0");
const apple = appAttestFixture(attestHome);
let offset = 0;
let used = 0;
let provenCreates = 0;
let serverLog = "";
let nextProc: ChildProcess | null = null;

type Verdict = {
  requestDetails: { requestPackageName: string; requestHash: string; timestampMillis: string };
  appIntegrity: { appRecognitionVerdict: string; packageName: string };
  deviceIntegrity: { deviceRecognitionVerdict: string[] };
  accountDetails: { appLicensingVerdict: string };
};
const verdicts = new Map<string, Verdict>();
const decodes = new Map<string, number>();
const calls: { method: string; url: string }[] = [];

function binding(challenge: string, bytes: Uint8Array) {
  return `POST /api/b\n${challenge}\n${createHash("sha256").update(bytes).digest("base64url")}`;
}
function b64(bytes: Uint8Array) {
  return Buffer.from(bytes).toString("base64");
}
type Minted = ReturnType<ReturnType<typeof appAttestFixture>["attest"]>;
function attestProof(challenge: string, bytes: Uint8Array, appId = APP_ID) {
  const minted = apple.attest(binding(challenge, bytes), appId === APP_ID ? {} : { appId });
  return {
    minted,
    proof: { platform: "ios", challenge, keyId: minted.keyId, attestation: b64(minted.attestation) },
  };
}
/**
 * Later proof for a key minted by attest(). Flags are 0 and the counter is 1.
 * The fixture's own authenticatorData uses flags 0x05, so both fields are passed.
 * signingInput is SHA-256(authenticatorData ‖ SHA-256(binding)), the nonce, not the fixture default.
 */
function assertProof(challenge: string, bytes: Uint8Array, minted: Minted, keyPass: string, tamper = false) {
  const clientData = binding(challenge, bytes);
  const counter = Buffer.alloc(4);
  counter.writeUInt32BE(1);
  const authenticatorData = Buffer.concat([
    createHash("sha256").update(APP_ID).digest(),
    Buffer.from([0]),
    counter,
  ]);
  const signingInput = createHash("sha256").update(authenticatorData).update(createHash("sha256").update(clientData).digest()).digest();
  const raw = Buffer.from(minted.assertion(clientData, { authenticatorData, signingInput }));
  if (tamper) raw[raw.length - 1] ^= 1;
  return { platform: "ios", challenge, keyId: minted.keyId, key: keyPass, assertion: raw.toString("base64") };
}
async function serverNow() {
  return Date.now() + Number(await readFile(clockFile, "utf8"));
}
async function androidProof(challenge: string, bytes: Uint8Array, pkg = PACKAGE) {
  const token = randomBytes(48).toString("base64url");
  const data = binding(challenge, bytes);
  verdicts.set(token, {
    requestDetails: {
      requestPackageName: pkg,
      requestHash: createHash("sha256").update(data).digest("base64url"),
      timestampMillis: String(await serverNow()),
    },
    appIntegrity: { appRecognitionVerdict: "PLAY_RECOGNIZED", packageName: pkg },
    deviceIntegrity: { deviceRecognitionVerdict: ["MEETS_DEVICE_INTEGRITY"] },
    accountDetails: { appLicensingVerdict: "LICENSED" },
  });
  return { platform: "android", challenge, token };
}
function decodeCount(token: string) {
  return decodes.get(token) ?? 0;
}

function readBody(req: IncomingMessage) {
  return new Promise<string>((resolve, reject) => {
    const chunks: Buffer[] = [];
    req.on("data", (chunk) => chunks.push(chunk as Buffer));
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}
function reply(res: ServerResponse, status: number, body: unknown) {
  const raw = typeof body === "string" ? body : JSON.stringify(body);
  res.writeHead(status, { "content-type": typeof body === "string" ? "text/plain" : "application/json" });
  res.end(raw);
}
const play = createServer(async (req, res) => {
  const url = req.url ?? "";
  const body = await readBody(req);
  calls.push({ method: req.method ?? "", url });
  try {
    if (url === "/token") {
      const type = req.headers["content-type"] ?? "";
      if (req.method !== "POST" || !type.includes("application/x-www-form-urlencoded")) throw new Error(`bad token request ${type}`);
      const params = new URLSearchParams(body);
      if (params.get("grant_type") !== "urn:ietf:params:oauth:grant-type:jwt-bearer") throw new Error("bad grant");
      const jwt = params.get("assertion") ?? "";
      const [h, p, s] = jwt.split(".");
      if (!h || !p || !s) throw new Error("bad jwt");
      const header = JSON.parse(Buffer.from(h, "base64url").toString()) as { alg?: string };
      const payload = JSON.parse(Buffer.from(p, "base64url").toString()) as { iss?: string; scope?: string; aud?: string };
      if (header.alg !== "RS256" || payload.iss !== accountEmail) throw new Error("bad jwt claims");
      if (payload.scope !== "https://www.googleapis.com/auth/playintegrity") throw new Error("bad scope");
      if (payload.aud !== "https://oauth2.googleapis.com/token") throw new Error("bad audience");
      if (!createVerify("RSA-SHA256").update(`${h}.${p}`).verify(publicKey, Buffer.from(s, "base64url"))) throw new Error("bad signature");
      return reply(res, 200, { access_token: "fixture-access", expires_in: 3600 });
    }
    const wanted = `/v1/${PACKAGE}:decodeIntegrityToken`;
    if (url === wanted) {
      if (req.method !== "POST" || req.headers.authorization !== "Bearer fixture-access") throw new Error("bad decode request");
      if (!(req.headers["content-type"] ?? "").includes("application/json")) throw new Error("bad decode type");
      const token = (JSON.parse(body) as { integrity_token?: unknown }).integrity_token;
      if (typeof token !== "string" || !token) throw new Error("bad integrity_token");
      const n = (decodes.get(token) ?? 0) + 1;
      decodes.set(token, n);
      if (n > 1) {
        return reply(res, 200, {
          tokenPayloadExternal: { requestDetails: {}, appIntegrity: {}, deviceIntegrity: {}, accountDetails: {} },
        });
      }
      const payload = verdicts.get(token);
      if (!payload) return reply(res, 400, "unknown token");
      return reply(res, 200, { tokenPayloadExternal: payload });
    }
    throw new Error(`unexpected ${req.method} ${url}`);
  } catch (error) {
    reply(res, 400, error instanceof Error ? error.message : "bad request");
  }
});
await new Promise<void>((resolve) => play.listen(0, "127.0.0.1", () => resolve()));
const playPort = (play.address() as { port: number }).port;
const playOrigin = `http://127.0.0.1:${playPort}`;

async function freePort() {
  const socket = createNetServer();
  await new Promise<void>((resolve) => socket.listen(0, "127.0.0.1", () => resolve()));
  const port = (socket.address() as { port: number }).port;
  await new Promise<void>((resolve, reject) => socket.close((error) => error ? reject(error) : resolve()));
  return port;
}
function keep(chunk: Buffer) {
  serverLog += chunk.toString();
  if (serverLog.length > 200_000) serverLog = serverLog.slice(-200_000);
}
async function run(command: string, args: string[], env: NodeJS.ProcessEnv, cwd: string) {
  const child = spawn(command, args, { cwd, env, stdio: ["ignore", "pipe", "pipe"] });
  child.stdout?.on("data", keep);
  child.stderr?.on("data", keep);
  const [code] = await once(child, "exit") as [number | null];
  if (code !== 0) throw new Error(`${path.basename(command)} ${args.slice(-2).join(" ")} exited ${code}`);
}
async function stopNext() {
  const child = nextProc;
  nextProc = null;
  if (!child?.pid || child.exitCode !== null) return;
  const exited = once(child, "exit");
  try { process.kill(-child.pid, "SIGTERM"); } catch { child.kill("SIGTERM"); }
  const timer = setTimeout(() => {
    try { process.kill(-child.pid!, "SIGKILL"); } catch { /* already gone */ }
  }, 4000);
  await exited;
  clearTimeout(timer);
}
async function advance(ms: number) {
  offset += ms;
  const next = `${clockFile}.next`;
  await writeFile(next, String(offset));
  await rename(next, clockFile);
  used = 0;
}
async function budget(n: number) {
  if (used + n > 8) await advance(WINDOW);
  used += n;
}
const baseEnv = (): NodeJS.ProcessEnv => ({
  NODE_ENV: "production",
  PATH: process.env.PATH, HOME: process.env.HOME, TMPDIR: process.env.TMPDIR ?? "/tmp",
  USER: process.env.USER, LANG: process.env.LANG ?? "C.UTF-8", LOGNAME: process.env.LOGNAME,
  NEXT_TELEMETRY_DISABLED: "1",
});

async function start(extra: Partial<NodeJS.ProcessEnv>) {
  await stopNext();
  used = 0;
  const port = await freePort();
  const origin = `http://127.0.0.1:${port}`;
  const child = spawn(process.execPath, [path.join(site, "node_modules/next/dist/bin/next"), "start", "-H", "127.0.0.1", "-p", String(port)], {
    cwd: site, detached: true, env: { ...baseEnv(), ...extra }, stdio: ["ignore", "pipe", "pipe"],
  });
  nextProc = child;
  child.stdout?.on("data", keep);
  child.stderr?.on("data", keep);
  const deadline = Date.now() + 90_000;
  for (;;) {
    if (child.exitCode !== null) throw new Error(`next start exited ${child.exitCode}`);
    try {
      const ready = await fetch(`${origin}/api/sweep`);
      await ready.arrayBuffer();
      break;
    } catch (error) {
      if (Date.now() > deadline) throw error;
      await delay(250);
    }
  }
  return origin;
}

async function expectStatus(response: Response, status: number, error: string | undefined, label: string) {
  const text = await response.text();
  assert.equal(response.status, status, `${label}: ${text}`);
  if (error !== undefined) assert.deepEqual(JSON.parse(text), { error }, label);
  console.log(`${label} ${status}${error ? " " + error : ""}`);
  return text;
}
async function expectCreated(response: Response, label: string, proven = true) {
  const body = JSON.parse(await expectStatus(response, 201, undefined, label)) as {
    id: string; expires: string; stop: string; key?: string; keyExpires?: string;
  };
  assert.match(body.id, /^[A-Za-z0-9_-]{22}$/, label);
  assert.match(body.stop, /^[A-Za-z0-9_-]{43}$/, label);
  assert.match(body.expires, /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/, label);
  if (proven) provenCreates += 1;
  return body;
}
function postJson(origin: string, bytes: Uint8Array, proof?: Record<string, string>, headers: Record<string, string> = {}) {
  const envelope: { locked: string; proof?: Record<string, string> } = { locked: Buffer.from(bytes).toString("base64") };
  if (proof) envelope.proof = proof;
  return fetch(`${origin}/api/b`, {
    method: "POST", headers: { "content-type": "application/json", ...headers }, body: JSON.stringify(envelope),
  });
}
function postRaw(origin: string, bytes: Uint8Array, pass?: string) {
  return fetch(`${origin}/api/b`, {
    method: "POST",
    headers: { "content-type": "application/octet-stream", ...(pass ? { "blessing-pass": pass } : {}) },
    body: Buffer.from(bytes),
  });
}
async function challenge(origin: string, forCreate: boolean, headers: Record<string, string> = {}) {
  const response = await fetch(`${origin}/api/proof/challenge${forCreate ? "?for=create" : ""}`, { method: "POST", headers });
  const text = await response.text();
  assert.equal(response.status, 200, text);
  return JSON.parse(text) as { challenge: string; expires: string; create?: boolean; android?: { project?: string } };
}
async function openLink(origin: string, id: string) {
  const keyText = key.toString("base64url");
  const link = new URL(`/b/${id}`, origin);
  link.hash = keyText;
  assert.ok(link.href.endsWith(`#${keyText}`), link.href);
  const page = await fetch(link.href);
  assert.equal(page.status, 200, "link page");
  await page.arrayBuffer();
  const read = await fetch(`${origin}/api/b/${id}`);
  assert.equal(read.status, 200);
  assert.equal(read.headers.get("content-type"), "application/octet-stream");
  const plain = await open(new Uint8Array(await read.arrayBuffer()), keyFromFragment(link.hash));
  assert.deepEqual(JSON.parse(Buffer.from(plain).toString("utf8")), record);
  const shown = readRecord(plain);
  assert.equal(shown.title, record.title);
  assert.equal(shown.words, record.words);
  console.log(`GET ${link.pathname}${link.hash} 200 and the fragment decrypts`);
}

const runtime = (storage: string, extra: Partial<NodeJS.ProcessEnv> = {}): Partial<NodeJS.ProcessEnv> => ({
  LINKS_LOCAL_DIR: storage,
  LINKS_PASS_SECRET: passSecret,
  LINKS_TEST_APP_ATTEST_ROOT: apple.rootPem,
  LINKS_TEST_PLAY_ORIGIN: playOrigin,
  LINKS_TEST_PLAY_ACCOUNT: playAccount,
  LINKS_TEST_CLOCK_FILE: clockFile,
  PLAY_INTEGRITY_PROJECT_NUMBER: PROJECT,
  ...extra,
});

try {
  await mkdir(site);
  await Promise.all([
    ...["app", "lib", "public", "next.config.ts", "package.json", "tsconfig.json", "next-env.d.ts"].map((name) =>
      cp(path.join(here, name), path.join(site, name), { recursive: true })),
    symlink(path.join(here, "node_modules"), path.join(site, "node_modules"), "dir"),
  ]);
  console.log("Building the scratch copy (this process is the heavy slot; next start stays detached)");
  await run(process.execPath, [path.join(site, "node_modules/next/dist/bin/next"), "build", "--webpack"], {
    ...baseEnv(),
    LINKS_LOCAL_PROOF_TEST: "1",
    NEXT_FONT_GOOGLE_MOCKED_RESPONSES: fontMock,
  }, site);
  console.log("Build finished");

  const legacyStore = path.join(scratch, "legacy");
  let origin = await start(runtime(legacyStore, { CRON_SECRET: cronSecret }));
  const offered = await challenge(origin, true);
  assert.equal(offered.create, true);
  assert.equal(offered.android?.project, PROJECT, "require off still offers Play");
  console.log(`require off offers Play project ${offered.android?.project}`);
  await budget(1);
  await expectStatus(await postJson(origin, locked), 403, "proof", "json no proof, require off");
  await budget(1);
  const raw = await expectCreated(await postRaw(origin, locked), "legacy octet, require off", false);
  await openLink(origin, raw.id);
  const legacyChallenge = await challenge(origin, false);
  assert.equal(legacyChallenge.create, undefined);
  assert.equal(legacyChallenge.android?.project, PROJECT);
  const legacyAttest = apple.attest(legacyChallenge.challenge);
  const legacyFields = {
    platform: "ios", challenge: legacyChallenge.challenge, keyId: legacyAttest.keyId,
    attestation: b64(legacyAttest.attestation),
  };
  const legacyProof = await fetch(`${origin}/api/proof`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(legacyFields),
  });
  const legacyBody = JSON.parse(await expectStatus(legacyProof, 200, undefined, "legacy /api/proof, require off")) as { pass: string };
  assert.match(legacyBody.pass, /^p1\./);
  await budget(1);
  const passed = await expectCreated(await postRaw(origin, locked, legacyBody.pass), "legacy octet with Blessing-Pass, require off", false);
  await openLink(origin, passed.id);

  const storage = path.join(scratch, "store");
  origin = await start(runtime(storage, { LINKS_REQUIRE_PROOF: "1", CRON_SECRET: cronSecret }));
  await expectStatus(await fetch(`${origin}/api/sweep`), 401, "no_token", "cron unset bearer");
  await expectStatus(await fetch(`${origin}/api/status`), 401, "no_token", "status unset bearer");
  await expectStatus(await fetch(`${origin}/api/sweep`, { headers: { authorization: "Bearer wrong" } }), 401, "no_token", "cron wrong bearer");
  await expectStatus(await fetch(`${origin}/api/status`, { headers: { authorization: "Bearer wrong" } }), 401, "no_token", "status wrong bearer");
  const bearer = { authorization: `Bearer ${cronSecret}` };
  assert.equal((await fetch(`${origin}/api/sweep`, { headers: bearer })).status, 200);
  console.log("cron right bearer 200");

  const issued = await challenge(origin, true);
  assert.equal(issued.create, true);
  assert.equal(issued.android?.project, PROJECT, "ordinary start offers the Play project");
  if (!issued.android?.project) throw new Error("fixtures are off; refusing to send a Play token");
  console.log(`challenge offers Play project ${issued.android.project}`);

  await budget(1);
  await expectStatus(await postJson(origin, locked), 403, "proof", "json no proof, require on");
  const legacyClosed = await fetch(`${origin}/api/proof`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(legacyFields),
  });
  await expectStatus(legacyClosed, 403, "proof", "legacy /api/proof, require on");
  await budget(1);
  await expectStatus(await postRaw(origin, locked), 403, "proof", "legacy octet no pass, require on");
  await budget(1);
  await expectStatus(await postRaw(origin, locked, legacyBody.pass), 403, "proof", "legacy octet with pass, require on");

  await budget(2);
  const fresh = await challenge(origin, true);
  const badAttest = attestProof(fresh.challenge, locked);
  const tamperedAttestation = b64(Buffer.from(badAttest.proof.attestation, "base64").map((byte, i, all) => i === all.length - 1 ? byte ^ 1 : byte));
  await expectStatus(await postJson(origin, locked, { ...badAttest.proof, attestation: tamperedAttestation }), 400, "proof", "tampered attestation");
  const first = attestProof(fresh.challenge, locked);
  const attested = await expectCreated(await postJson(origin, locked, first.proof), "ios attestation");
  assert.equal(typeof attested.key, "string");
  assert.match(attested.keyExpires ?? "", /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/);
  const keyLife = Date.parse(attested.keyExpires ?? "") - await serverNow();
  assert.ok(keyLife > 29 * DAY && keyLife < 31 * DAY, `keyExpires ${attested.keyExpires} (${keyLife} ms)`);
  console.log(`ios attestation returned key and keyExpires ${attested.keyExpires}`);
  await openLink(origin, attested.id);
  const keyPass = attested.key!;
  const minted = first.minted;
  const keyId = minted.keyId;

  await budget(1);
  await expectStatus(await postJson(origin, locked, first.proof), 409, "replay", "ios attestation replay");

  await budget(2);
  const again = await challenge(origin, true);
  const signed = assertProof(again.challenge, locked, minted, keyPass);
  const pair = await Promise.all([postJson(origin, locked, signed), postJson(origin, locked, signed)]);
  const pairStatus = (await Promise.all(pair.map((response) => response.text()))).map((text) => JSON.parse(text) as { error?: string; id?: string });
  const codes = await Promise.all(pair.map((response) => response.status));
  assert.deepEqual([...codes].sort(), [201, 409], JSON.stringify(pairStatus));
  if (codes[0] === 201) provenCreates += 1;
  else provenCreates += 1;
  console.log("ios assertion concurrent 201 and 409");

  await budget(2);
  const assertChallenge = await challenge(origin, true);
  await expectStatus(await postJson(origin, locked, assertProof(assertChallenge.challenge, locked, minted, keyPass, true)), 400, "proof", "tampered assertion");
  await expectCreated(await postJson(origin, locked, assertProof(assertChallenge.challenge, locked, minted, keyPass)), "ios assertion after tamper");

  await budget(2);
  const keyChallenge = await challenge(origin, true);
  await expectStatus(await postJson(origin, locked, { ...assertProof(keyChallenge.challenge, locked, minted, keyPass), key: `${keyPass}x`, assertion: "QQ==" }), 401, "key", "bad key pass");
  await expectCreated(await postJson(origin, locked, assertProof(keyChallenge.challenge, locked, minted, keyPass)), "ios assertion after bad key");

  await budget(2);
  const lockChallenge = await challenge(origin, true);
  const lockProof = assertProof(lockChallenge.challenge, locked, minted, keyPass);
  await expectStatus(await postJson(origin, changed, lockProof), 400, "proof", "tampered locked bytes");
  await expectCreated(await postJson(origin, locked, lockProof), "ios assertion retries the same challenge");

  await budget(2);
  const appChallenge = await challenge(origin, true);
  await expectStatus(await postJson(origin, locked, attestProof(appChallenge.challenge, locked, "7R77MUH4FF.dev.summitstudio.other").proof), 400, "proof", "wrong app id");
  await expectCreated(await postJson(origin, locked, attestProof(appChallenge.challenge, locked).proof), "ios attestation retries after wrong app");

  await budget(2);
  const pkgChallenge = await challenge(origin, true);
  const wrongPkg = await androidProof(pkgChallenge.challenge, locked, "dev.summitstudio.other");
  await expectStatus(await postJson(origin, locked, wrongPkg), 400, "proof", "wrong package");
  const goodAndroid = await androidProof(pkgChallenge.challenge, locked);
  const androidMade = await expectCreated(await postJson(origin, locked, goodAndroid), "android accepted");
  await openLink(origin, androidMade.id);
  const beforeReplay = decodeCount(goodAndroid.token);
  assert.equal(beforeReplay, 1, "the accepted token was decoded once");
  await budget(1);
  await expectStatus(await postJson(origin, locked, goodAndroid), 409, "replay", "android replay");
  assert.equal(decodeCount(goodAndroid.token), 1, "replay did not decode the token again");
  console.log("android replay 409 with no second decode");

  await budget(2);
  const androidLock = await challenge(origin, true);
  const androidLockProof = await androidProof(androidLock.challenge, locked);
  await expectStatus(await postJson(origin, changed, androidLockProof), 400, "proof", "android tampered locked bytes");
  // That token was decoded for the original bytes. A second decode of it is cleared, so the retry
  // is a new token for the same challenge: the service must not have kept the challenge.
  const androidRetry = await androidProof(androidLock.challenge, locked);
  await expectCreated(await postJson(origin, locked, androidRetry), "android retries the same challenge");

  await advance(WINDOW);
  const expiredIos = await challenge(origin, true);
  const expiredAttest = attestProof(expiredIos.challenge, locked);
  await advance(WINDOW);
  await budget(1);
  await expectStatus(await postJson(origin, locked, expiredAttest.proof), 400, "proof", "expired ios challenge");
  const expiredAndroid = await challenge(origin, true);
  const expiredToken = await androidProof(expiredAndroid.challenge, locked);
  await advance(WINDOW);
  await budget(1);
  await expectStatus(await postJson(origin, locked, expiredToken), 400, "proof", "expired android challenge");

  const auth = { authorization: `Bearer ${cronSecret}` };
  let counts = { today: {} as Record<string, number>, yesterday: {} as Record<string, number> };
  let proven = 0;
  for (let i = 0; i < 20; i++) {
    const status = await fetch(`${origin}/api/status`, { headers: auth });
    const body = await status.json() as { today: { counts: Record<string, number> }; yesterday: { counts: Record<string, number> } };
    counts = { today: body.today.counts, yesterday: body.yesterday.counts };
    proven = (counts.today["links:request_proven"] ?? 0) + (counts.yesterday["links:request_proven"] ?? 0);
    if (status.status === 200 && proven >= provenCreates) break;
    await delay(100);
  }
  assert.equal(proven, provenCreates, JSON.stringify(counts));
  console.log(`status 200 counted ${proven} request proofs`);
  await advance(WINDOW);
  const swept = await fetch(`${origin}/api/sweep`, { headers: auth });
  assert.equal(swept.status, 200);
  assert.deepEqual(await swept.json(), { erased: 0 });
  assert.equal((await readdir(storage)).filter((name) => name.endsWith(".challenge")).length, 0);
  console.log("sweep 200 removed expired replay markers");

  const callsBeforeGuard = calls.length;
  const guardStore = path.join(scratch, "guard");
  origin = await start(runtime(guardStore, {
    VERCEL: "1", VERCEL_ENV: "production", LINKS_REQUIRE_PROOF: "1", CRON_SECRET: cronSecret,
  }));
  const guardedHeaders = { "x-vercel-forwarded-for": "203.0.113.10" };
  const guarded = await challenge(origin, true, guardedHeaders);
  assert.equal(guarded.create, true);
  assert.equal(guarded.android, undefined, "VERCEL=1 ignores the test Play account, so no project is offered");
  const wall = Date.now();
  const guardExpiry = Date.parse(guarded.expires);
  const ahead = Number(await readFile(clockFile, "utf8"));
  assert.ok(ahead >= WINDOW, `fixture offset ${ahead} ms is not ahead of the wall clock`);
  assert.ok(Math.abs(guardExpiry - wall - PROOF.challengeLifeMs) < 60_000, `expires ${guarded.expires} followed the fixture clock (offset ${ahead} ms)`);
  console.log("VERCEL=1 challenge has no Play project and its expiry follows Date.now");
  await budget(1);
  await expectStatus(
    await postJson(origin, locked, attestProof(guarded.challenge, locked).proof, guardedHeaders),
    400, "proof", "VERCEL=1 rejects the test App Attest root",
  );
  const guardChallenge = await challenge(origin, true, guardedHeaders);
  await budget(1);
  await expectStatus(await postJson(origin, locked, {
    platform: "ios", challenge: guardChallenge.challenge, keyId, key: keyPass, assertion: "QQ==",
  }, guardedHeaders), 401, "key", "VERCEL=1 rejects the local key pass");
  assert.equal(calls.length, callsBeforeGuard, `guarded start called the fake ${calls.slice(callsBeforeGuard).map((call) => call.url).join(" ")}`);
  console.log("VERCEL=1 fake received no calls");

  for (let i = 0; i < 20; i++) assert.equal((await challenge(origin, true)).challenge.length > 0, true);
  await expectStatus(await fetch(`${origin}/api/proof/challenge?for=create`, { method: "POST" }), 429, "slow_down", "shared client at the challenge limit");
  await expectStatus(await fetch(`${origin}/api/proof/challenge?for=create`, {
    method: "POST", headers: { "x-forwarded-for": "198.51.100.8" },
  }), 429, "slow_down", "x-forwarded-for does not mint a client");
  const split = await challenge(origin, true, { "x-vercel-forwarded-for": "203.0.113.44" });
  assert.equal(typeof split.challenge, "string");
  console.log("x-vercel-forwarded-for is its own client 200");

  const closed = path.join(scratch, "closed");
  origin = await start({
    LINKS_LOCAL_DIR: closed, LINKS_PASS_SECRET: passSecret, STATUS_SECRET: statusOnly,
    LINKS_TEST_PLAY_ACCOUNT: playAccount, LINKS_TEST_APP_ATTEST_ROOT: apple.rootPem, LINKS_TEST_PLAY_ORIGIN: playOrigin,
  });
  await expectStatus(await fetch(`${origin}/api/sweep`), 401, "no_token", "cron with CRON_SECRET unset");
  await expectStatus(await fetch(`${origin}/api/status`, { headers: { authorization: `Bearer ${statusOnly}` } }), 401, "no_token", "status secret alone, CRON_SECRET unset");
  await expectStatus(await fetch(`${origin}/api/sweep`, { headers: { authorization: `Bearer ${statusOnly}` } }), 401, "no_token", "status secret is not the cron secret");
  console.log("request proof http checks passed");
} catch (error) {
  console.error(serverLog);
  throw error;
} finally {
  await stopNext();
  play.close();
  apple.close();
  await rm(scratch, { recursive: true, force: true });
}

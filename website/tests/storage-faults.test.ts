// What the service answers when storage fails or the day's budget is nearly spent.
import assert from "node:assert/strict";
import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { type Answer, type Deps, LIMITS, Limiter, create, read, status, stop, sweep } from "../lib/links/service.ts";
import { FileStore, MemoryStore, PostgresStore, type Store } from "../lib/links/store.ts";
import { bodyOf } from "../app/api/b/http.ts";

const START = Date.UTC(2026, 10, 16, 18, 3, 22, 500);
const DAY = "2026-11-16";
const locked = (n = 400) => Uint8Array.from({ length: n }, (_, i) => (i === 0 ? 1 : (i * 31) & 255));
const OCTETS = "application/octet-stream";
const error = (a: Answer) => (a.json as { error?: string } | undefined)?.error;
const deps = (store: Store): Deps => ({ store, limiter: new Limiter(), now: () => START });

test("a database that cannot be reached is a clean 503 unavailable on read, stop, status and sweep", async () => {
  const down = new PostgresStore(async () => {
    throw new Error("disconnect");
  });
  const d = deps(down);
  const id = "A".repeat(22), token = "B".repeat(43);
  for (const [what, answer] of [
    ["read", () => read(d, { id, client: "a" })],
    ["stop", () => stop(d, { id, authorization: `Bearer ${token}`, client: "a" })],
    ["status", () => status(d)],
    ["sweep", () => sweep(d)],
  ] as const) {
    const got = await answer().catch((e: unknown) => ({ status: 500, json: { error: String(e) } }) as Answer);
    assert.deepEqual([what, got.status, error(got)], [what, 503, "unavailable"]);
  }
});

test("a refused upload spends nothing of the day's budget, so a smaller one still fits", async () => {
  const store = new MemoryStore();
  await store.spend(DAY, 0, LIMITS.dayBytes - 20000);
  const d = deps(store);
  const big = await create(d, { contentType: OCTETS, body: locked(30000), client: "a" });
  assert.deepEqual([big.status, error(big)], [503, "full"]);
  const small = await create(d, { contentType: OCTETS, body: locked(1000), client: "b" });
  assert.equal(small.status, 201, `a 1 KB link after a refused 30 KB one: ${small.status} ${error(small)}`);
  assert.deepEqual(await store.spend(DAY, 0, 0), { links: 1, bytes: LIMITS.dayBytes - 20000 + 1000 });
});

test("a refused link spends nothing of the day's link count either", async () => {
  const store = new MemoryStore();
  await store.spend(DAY, LIMITS.dayLinks, 0);
  const d = deps(store);
  assert.equal(error(await create(d, { contentType: OCTETS, body: locked(), client: "a" })), "full");
  assert.deepEqual(await store.spend(DAY, 0, 0), { links: LIMITS.dayLinks, bytes: 0 });
});

test("the file store: a refused upload spends nothing of the day's budget", async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), "uth-faults-"));
  try {
    const store = new FileStore(dir);
    await store.spend(DAY, 0, LIMITS.dayBytes - 20000);
    const d = deps(store);
    assert.equal(error(await create(d, { contentType: OCTETS, body: locked(30000), client: "a" })), "full");
    assert.equal((await create(d, { contentType: OCTETS, body: locked(1000), client: "b" })).status, 201);
  } finally {
    // create's tallies are written after it answers, so the folder can gain a file mid-erase: retry.
    await rm(dir, { recursive: true, force: true, maxRetries: 10, retryDelay: 20 });
  }
});

test("an expired copy is gone even when erasing it fails", async () => {
  const store = new MemoryStore();
  store.get = async () => ({ bytes: locked(), expires: START - 1, stopHash: "x" });
  store.remove = async () => {
    throw new Error("disconnect");
  };
  const d = deps(store);
  const id = "A".repeat(22);
  assert.deepEqual([(await read(d, { id, client: "a" })).status, error(await read(d, { id, client: "a" }))], [410, "gone"]);
  assert.equal(error(await stop(d, { id, authorization: `Bearer ${"B".repeat(43)}`, client: "a" })), "gone");
});

test("a body cut off mid-stream is read as empty, which create refuses, never thrown", async () => {
  const cut = new ReadableStream<Uint8Array>({
    start(c) {
      c.enqueue(locked(100));
      c.error(new Error("connection reset"));
    },
  });
  const body = await bodyOf(new Request("http://localhost/api/b", { method: "POST", body: cut, duplex: "half" } as RequestInit));
  assert.deepEqual(body, new Uint8Array());
  const refused = await create(deps(new MemoryStore()), { contentType: OCTETS, body, client: "a" });
  assert.deepEqual([refused.status, error(refused)], [400, "too_small"]);
});

// Spent create challenges. One claim wins, a later read changes nothing, and only an expired hash is forgotten.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtemp, readFile, readdir, rm, stat, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { FileStore, MemoryStore, PostgresStore, type Query, type Store, UpstashStore } from "../lib/links/store.ts";

const START = Date.UTC(2026, 10, 16, 18, 3, 22, 500);
const SOON = START + 1000;
const LATER = START + 60_000;
const RAW = "c1.1790000000.aaaaaaaaaaaaaaaaaaaaaa.bbbbbbbbbbbbbbbbbbbbbb";
const hashOf = (text: string) => createHash("sha256").update(text).digest("base64url");
const HASH = hashOf(RAW);
const OTHER = hashOf("other-challenge");
const LIVE = "A".repeat(22);
const OLD = "B".repeat(22);

/** Eight overlapping claims, then the read and the sweep. `stores` share one challenge, if more than one. */
async function exercise(stores: Store[]) {
  const read = stores[0];
  const write = stores[stores.length - 1];
  assert.equal(await read.hasClaimedChallenge(HASH), false);
  const claims = await Promise.all(Array.from({ length: 8 }, (_, i) => stores[i % stores.length].claimChallenge(HASH, SOON)));
  assert.equal(claims.length, 8);
  assert.equal(claims.filter(Boolean).length, 1);
  assert.equal(await read.hasClaimedChallenge(HASH), true);
  assert.equal(await write.hasClaimedChallenge(HASH), true);
  // The read is not the lock, and a different expiry is still the same hash.
  assert.equal(await read.hasClaimedChallenge(HASH), true);
  assert.equal(await write.claimChallenge(HASH, LATER), false);

  assert.equal(await read.hasClaimedChallenge(OTHER), false);
  assert.equal(await write.claimChallenge(OTHER, LATER), true);
  assert.equal(await read.hasClaimedChallenge(OTHER), true);

  await write.put(LIVE, { bytes: Uint8Array.of(1), expires: LATER, stopHash: "h" });
  await write.put(OLD, { bytes: Uint8Array.of(2), expires: SOON, stopHash: "h" });
  assert.equal(await read.sweep(SOON - 1), 0);
  assert.equal(await read.hasClaimedChallenge(HASH), true, "spent until the sweep that reaches its expiry");
  assert.equal(await write.hasClaimedChallenge(OTHER), true);
  assert.equal(await write.sweep(SOON), 1, "the expired copy counts; the challenge does not");
  assert.equal(await read.hasClaimedChallenge(HASH), false);
  assert.equal(await read.hasClaimedChallenge(OTHER), true);
  assert.equal(await write.get(OLD), null);
  assert.equal((await write.get(LIVE))?.expires, LATER);
  assert.equal(await read.claimChallenge(HASH, LATER), true, "a swept hash can be spent again");
  assert.equal(await write.hasClaimedChallenge(HASH), true);
  assert.equal(await read.claimChallenge(OTHER, LATER + 1), false);
}

test("memory store: one claim wins, a read spends nothing, and sweep drops only the expired hash", async () => {
  const store = new MemoryStore();
  await exercise([store]);
  const challenges = (store as unknown as { challenges: Map<string, number> }).challenges;
  assert.deepEqual([...challenges.entries()].sort((a, b) => (a[0] < b[0] ? -1 : 1)), [[HASH, LATER], [OTHER, LATER]].sort((a, b) => (a[0] < b[0] ? -1 : 1)));
  assert.equal(JSON.stringify([...challenges]).includes(RAW), false);
});

test("file store: separate instances share the folder, and a read does not write", async () => {
  const absent = path.join(os.tmpdir(), `uth-challenge-absent-${process.pid}`);
  await rm(absent, { recursive: true, force: true });
  const cold = new FileStore(absent);
  assert.equal(await cold.hasClaimedChallenge(HASH), false);
  assert.equal(await cold.sweep(START), 0);
  await assert.rejects(stat(absent));

  const dir = await mkdtemp(path.join(os.tmpdir(), "uth-challenge-"));
  try {
    const a = new FileStore(dir);
    const b = new FileStore(dir);
    await exercise([a, b]);
    const names = (await readdir(dir)).sort();
    assert.deepEqual(names, [`${HASH}.challenge`, `${LIVE}.copy`, `${OTHER}.challenge`].sort());
    assert.equal(await readFile(path.join(dir, `${HASH}.challenge`), "utf8"), String(LATER));
    assert.equal(await readFile(path.join(dir, `${OTHER}.challenge`), "utf8"), String(LATER));
    const kept = `${names.join("\n")}\n${await readFile(path.join(dir, `${HASH}.challenge`), "utf8")}\n${await readFile(path.join(dir, `${OTHER}.challenge`), "utf8")}`;
    assert.equal(kept.includes(RAW), false);
    const before = await readFile(path.join(dir, `${OTHER}.challenge`), "utf8");
    assert.equal(await a.hasClaimedChallenge(OTHER), true);
    assert.equal(await b.hasClaimedChallenge(OTHER), true);
    assert.equal(await readFile(path.join(dir, `${OTHER}.challenge`), "utf8"), before);
    assert.deepEqual((await readdir(dir)).sort(), names);

    // A short body must not decide the sweep. The expiry in the temporary name does, and only
    // once that time has passed. Neither temporary name is a claimed hash.
    await writeFile(path.join(dir, `${SOON}.0.1.challenge.tmp`), String(LATER));
    await writeFile(path.join(dir, `${LATER}.0.2.challenge.tmp`), "12");
    assert.equal(await a.hasClaimedChallenge(hashOf("only-a-temp")), false);
    assert.equal(await b.sweep(SOON), 0);
    const left = (await readdir(dir)).sort();
    assert.equal(left.includes(`${SOON}.0.1.challenge.tmp`), false);
    assert.equal(left.includes(`${LATER}.0.2.challenge.tmp`), true);
    assert.equal(await readFile(path.join(dir, `${LATER}.0.2.challenge.tmp`), "utf8"), "12");
    assert.equal(await readFile(path.join(dir, `${HASH}.challenge`), "utf8"), String(LATER));
    assert.equal(await readFile(path.join(dir, `${OTHER}.challenge`), "utf8"), String(LATER));
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

test("upstash store: one SET NX wins, EXISTS changes nothing, and the key expires on its own", async () => {
  const clock = { now: START };
  const strings = new Map<string, { value: string; pxat?: number }>();
  const seen: string[][] = [];
  let chain = Promise.resolve();
  const fetcher = (async (url: string | URL | Request, init?: RequestInit) => {
    assert.equal(String(url), "https://fake.upstash.test");
    const command = JSON.parse(String(init?.body)) as (string | number)[];
    const turn = chain;
    let release!: () => void;
    chain = new Promise<void>((resolve) => {
      release = resolve;
    });
    await turn;
    try {
      seen.push(command.map(String));
      const key = String(command[1] ?? "");
      const row = strings.get(key);
      const live = row?.pxat !== undefined && row.pxat <= clock.now ? undefined : row;
      if (command[0] === "SET") {
        assert.deepEqual([command[3], command[4]], ["NX", "PXAT"]);
        if (live) return new Response(JSON.stringify({ result: null }));
        strings.set(key, { value: String(command[2]), pxat: Number(command[5]) });
        return new Response(JSON.stringify({ result: "OK" }));
      }
      if (command[0] === "EXISTS") return new Response(JSON.stringify({ result: live ? 1 : 0 }));
      if (command[0] === "SCAN") return new Response(JSON.stringify({ result: ["0", [...strings.keys()].filter((k) => k.startsWith("b:"))] }));
      if (command[0] === "GET") return new Response(JSON.stringify({ result: live?.value ?? null }));
      if (command[0] === "DEL") return new Response(JSON.stringify({ result: strings.delete(key) ? 1 : 0 }));
      return new Response(JSON.stringify({ error: `unexpected ${String(command[0])}` }), { status: 400 });
    } finally {
      release();
    }
  }) as typeof fetch;

  const store = new UpstashStore("https://fake.upstash.test", "secret", fetcher);
  assert.equal(await store.hasClaimedChallenge(HASH), false);
  const claims = await Promise.all(Array.from({ length: 8 }, () => store.claimChallenge(HASH, SOON)));
  assert.equal(claims.filter(Boolean).length, 1);
  assert.equal(await store.claimChallenge(HASH, LATER), false);
  assert.deepEqual(strings.get(`challenge:${HASH}`), { value: String(SOON), pxat: SOON });
  assert.deepEqual(seen.find((command) => command[0] === "SET"), ["SET", `challenge:${HASH}`, String(SOON), "NX", "PXAT", String(SOON)]);
  assert.equal(JSON.stringify([...strings]).includes(RAW), false);

  const mark = seen.length;
  const kept = strings.get(`challenge:${HASH}`);
  assert.equal(await store.hasClaimedChallenge(HASH), true);
  assert.equal(await store.hasClaimedChallenge(OTHER), false);
  assert.deepEqual(seen.slice(mark), [["EXISTS", `challenge:${HASH}`], ["EXISTS", `challenge:${OTHER}`]]);
  assert.deepEqual(strings.get(`challenge:${HASH}`), kept);
  assert.equal(await store.claimChallenge(HASH, SOON), false);

  clock.now = SOON;
  assert.equal(await store.hasClaimedChallenge(HASH), false);
  assert.equal(strings.has(`challenge:${HASH}`), true, "EXISTS leaves the key; PXAT hides it");
  const sweepFrom = seen.length;
  assert.equal(await store.sweep(SOON), 0);
  assert.equal(seen.slice(sweepFrom).some((command) => command[0] === "DEL" || command[1]?.startsWith("challenge:")), false);
  assert.equal(await store.claimChallenge(HASH, LATER), true);
  assert.deepEqual(strings.get(`challenge:${HASH}`), { value: String(LATER), pxat: LATER });
});

test("postgres store: one insert wins, a select changes no row, and sweep deletes only an expired hash", async () => {
  const challenges = new Map<string, number>();
  const queries: { text: string; values: unknown[] }[] = [];
  let chain = Promise.resolve();
  const query: Query = async (text, values) => {
    const turn = chain;
    let release!: () => void;
    chain = new Promise<void>((resolve) => {
      release = resolve;
    });
    await turn;
    try {
      queries.push({ text, values });
      if (text.startsWith("CREATE")) return [];
      if (text === "INSERT INTO link_challenges (hash, expires) VALUES ($1, $2) ON CONFLICT (hash) DO NOTHING RETURNING hash") {
        const hash = String(values[0]);
        if (challenges.has(hash)) return [];
        challenges.set(hash, Number(values[1]));
        return [{ hash }];
      }
      if (text === "SELECT 1 AS ok FROM link_challenges WHERE hash = $1") return challenges.has(String(values[0])) ? [{ ok: 1 }] : [];
      if (text === "DELETE FROM link_challenges WHERE expires <= $1") {
        const now = Number(values[0]);
        for (const [hash, expires] of challenges) if (expires <= now) challenges.delete(hash);
        return [];
      }
      if (text.startsWith("WITH gone AS")) return [{ n: 0 }];
      if (text === "DELETE FROM link_days WHERE day < $1" || text === "DELETE FROM link_counts WHERE day < $1") return [];
      throw new Error(`unexpected sql: ${text}`);
    } finally {
      release();
    }
  };

  const store = new PostgresStore(query);
  assert.equal(await store.hasClaimedChallenge(HASH), false);
  const claims = await Promise.all(Array.from({ length: 8 }, () => store.claimChallenge(HASH, SOON)));
  assert.equal(claims.filter(Boolean).length, 1);
  assert.equal(await store.claimChallenge(HASH, LATER), false);
  assert.equal(challenges.get(HASH), SOON);
  assert.equal(queries.some((q) => q.text === "CREATE TABLE IF NOT EXISTS link_challenges (hash text PRIMARY KEY, expires bigint NOT NULL)"), true);
  assert.equal(JSON.stringify(queries).includes(RAW), false);

  const mark = queries.length;
  assert.equal(await store.hasClaimedChallenge(HASH), true);
  assert.equal(await store.hasClaimedChallenge(OTHER), false);
  assert.deepEqual(queries.slice(mark), [
    { text: "SELECT 1 AS ok FROM link_challenges WHERE hash = $1", values: [HASH] },
    { text: "SELECT 1 AS ok FROM link_challenges WHERE hash = $1", values: [OTHER] },
  ]);
  assert.equal(challenges.get(HASH), SOON);

  assert.equal(await store.claimChallenge(OTHER, LATER), true);
  assert.equal(await store.sweep(SOON - 1), 0);
  assert.equal(challenges.get(HASH), SOON);
  assert.equal(challenges.get(OTHER), LATER);
  assert.equal(await store.sweep(SOON), 0);
  assert.equal(challenges.has(HASH), false);
  assert.equal(challenges.get(OTHER), LATER);
  assert.equal(await store.hasClaimedChallenge(HASH), false);
  assert.equal(await store.hasClaimedChallenge(OTHER), true);
  assert.equal(await store.claimChallenge(HASH, LATER), true);
  assert.equal(challenges.get(HASH), LATER);
});

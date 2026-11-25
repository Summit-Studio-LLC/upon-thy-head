// Where locked copies are kept. One small interface, four places behind it:
//   MemoryStore    for tests
//   FileStore      a folder on this machine, for running locally with no account
//   PostgresStore  Neon Postgres, for Vercel (see README). This is the one the live site uses.
//   UpstashStore   Upstash Redis over its REST interface (kept; not used by the live site)
//
// A copy is exactly three things: the locked bytes, when it expires, and a hash of the stop token.
// Nothing about who made it is ever kept. A spent create challenge keeps only its hash and when
// it expires: never the challenge itself, and nothing about a device.

import { access, link, mkdir, readFile, readdir, rename, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { neon } from "@neondatabase/serverless";

export type Copy = {
  /** The locked bytes, exactly as the phone sent them. */
  bytes: Uint8Array;
  /** When it stops, in milliseconds since 1970 (UTC). */
  expires: number;
  /** SHA-256 of the stop token, base64url. */
  stopHash: string;
};

export type Spent = { links: number; bytes: number };

export interface Store {
  /** Keep a copy under a new id. False if the id is already taken. */
  put(id: string, copy: Copy): Promise<boolean>;
  /** The copy as kept, expired or not; null if there is none. */
  get(id: string): Promise<Copy | null>;
  /** Erase a copy. */
  remove(id: string): Promise<void>;
  /** Erase every copy that expired before `now`. Returns how many. */
  sweep(now: number): Promise<number>;
  /** Atomically mark a challenge used, by its hash only. False if already used. */
  claimChallenge(hash: string, expires: number): Promise<boolean>;
  /**
   * True when this hash is already spent. A read only: it does not mark the hash, and it leaves
   * an expired one in place (sweep, or Redis's own expiry, removes it). Overlapping callers are
   * still settled by claimChallenge.
   */
  hasClaimedChallenge(hash: string): Promise<boolean>;
  /**
   * Add to a day's totals (day is "2026-11-16", UTC) and return them. Totals carry no identity.
   * With `limit`, add only when both new totals still fit; otherwise add nothing and return the
   * current totals with `refused: true`. With no limit, always add. A read of the totals is
   * `spend(day, 0, 0)`.
   */
  spend(day: string, links: number, bytes: number, limit?: Spent): Promise<Spent & { refused?: boolean }>;
  /**
   * Add `by` to one of a day's named counts ("links:proven", "proof:ios:ok", …) and return it.
   * Like the totals, a count says how many, never who. Dropped with the day's totals.
   */
  count(day: string, what: string, by?: number): Promise<number>;
  /** Every named count of a day. */
  counts(day: string): Promise<Record<string, number>>;
}

const b64 = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64");
const unb64 = (text: string) => new Uint8Array(Buffer.from(text, "base64"));

type Kept = { c: string; e: number; s: string };
const pack = (copy: Copy): string => JSON.stringify({ c: b64(copy.bytes), e: copy.expires, s: copy.stopHash } satisfies Kept);
function unpack(text: string): Copy | null {
  try {
    const k = JSON.parse(text) as Kept;
    if (typeof k.c !== "string" || typeof k.e !== "number" || typeof k.s !== "string") return null;
    return { bytes: unb64(k.c), expires: k.e, stopHash: k.s };
  } catch {
    return null;
  }
}

export class MemoryStore implements Store {
  private copies = new Map<string, string>();
  private days = new Map<string, Spent>();

  async put(id: string, copy: Copy) {
    if (this.copies.has(id)) return false;
    this.copies.set(id, pack(copy));
    return true;
  }
  async get(id: string) {
    const kept = this.copies.get(id);
    return kept ? unpack(kept) : null;
  }
  async remove(id: string) {
    this.copies.delete(id);
  }
  private challenges = new Map<string, number>();
  async claimChallenge(hash: string, expires: number) {
    // No wait between the check and the mark, so two overlapping calls cannot both win.
    if (this.challenges.has(hash)) return false;
    this.challenges.set(hash, expires);
    return true;
  }
  async hasClaimedChallenge(hash: string) {
    return this.challenges.has(hash);
  }
  async sweep(now: number) {
    for (const [hash, expires] of this.challenges) {
      if (expires <= now) this.challenges.delete(hash);
    }
    let n = 0;
    for (const [id, kept] of this.copies) {
      const copy = unpack(kept);
      if (!copy || copy.expires <= now) {
        this.copies.delete(id);
        n++;
      }
    }
    return n;
  }
  async spend(day: string, links: number, bytes: number, limit?: Spent) {
    // No wait between the read and the write, so two overlapping calls cannot both pass a limit.
    const was = this.days.get(day) ?? { links: 0, bytes: 0 };
    if (limit && (was.links + links > limit.links || was.bytes + bytes > limit.bytes)) {
      return { links: was.links, bytes: was.bytes, refused: true };
    }
    const now = { links: was.links + links, bytes: was.bytes + bytes };
    this.days.set(day, now);
    return now;
  }
  private tallies = new Map<string, Record<string, number>>();
  async count(day: string, what: string, by = 1) {
    const t = this.tallies.get(day) ?? {};
    t[what] = (t[what] ?? 0) + by;
    this.tallies.set(day, t);
    return t[what];
  }
  async counts(day: string) {
    return { ...this.tallies.get(day) };
  }
  /** For tests: how many copies are held. */
  get size() {
    return this.copies.size;
  }
}

let challengeTemp = 0;

// Next may load the store in more than one route bundle. Serialize the read-modify-write of
// local totals per file in this process, including overlapping after() callbacks.
const shared = globalThis as typeof globalThis & { uponThyHeadFileWrites?: Map<string, Promise<void>> };
const fileWrites = shared.uponThyHeadFileWrites ??= new Map();

/** A folder: one file per copy, one per day's totals. For this machine only. */
export class FileStore implements Store {
  private dir: string;
  constructor(dir: string) {
    this.dir = path.resolve(dir);
  }

  private file = (id: string) => path.join(this.dir, `${id}.copy`);

  async put(id: string, copy: Copy) {
    await mkdir(this.dir, { recursive: true });
    try {
      await writeFile(this.file(id), pack(copy), { flag: "wx" });
      return true;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "EEXIST") return false;
      throw error;
    }
  }
  async get(id: string) {
    try {
      return unpack(await readFile(this.file(id), "utf8"));
    } catch {
      return null;
    }
  }
  async remove(id: string) {
    await rm(this.file(id), { force: true });
  }
  /**
   * `<hash>.challenge`. The hash is the whole name, so two expiries cannot both land and a read
   * is one exact path. The body is only the expiry, in milliseconds.
   */
  private challengeFile(hash: string) {
    if (!/^[A-Za-z0-9_-]+$/.test(hash)) throw new Error("a challenge hash is base64url");
    return path.join(this.dir, `${hash}.challenge`);
  }
  async claimChallenge(hash: string, expires: number) {
    const final = this.challengeFile(hash);
    // Counted before any wait, so two claims in this process never share a temporary name.
    challengeTemp += 1;
    const tmp = path.join(this.dir, `${expires}.${process.pid}.${challengeTemp}.challenge.tmp`);
    await mkdir(this.dir, { recursive: true });
    // Finish the body, then publish the hash's name as a second link to that inode. A sweep
    // cannot see the name with a short write and read it as an earlier expiry. link fails if
    // another store already published this hash.
    await writeFile(tmp, String(expires), { flag: "wx" });
    try {
      await link(tmp, final);
      return true;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "EEXIST") return false;
      throw error;
    } finally {
      await rm(tmp, { force: true });
    }
  }
  async hasClaimedChallenge(hash: string) {
    try {
      await access(this.challengeFile(hash));
      return true;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "ENOENT") return false;
      throw error;
    }
  }
  async sweep(now: number) {
    let n = 0;
    for (const name of await readdir(this.dir).catch(() => [] as string[])) {
      if (name.endsWith(".challenge.tmp")) {
        // Left behind if a claim stopped after writing and before publish. The expiry is the
        // first part of the name, so a half-written body is never parsed. Remove it only once
        // that expiry has passed, not while a claim may still be publishing it.
        const expires = Number(name.split(".")[0]);
        if (Number.isFinite(expires) && expires <= now) await rm(path.join(this.dir, name), { force: true });
        continue;
      }
      if (name.endsWith(".challenge")) {
        const text = (await readFile(path.join(this.dir, name), "utf8").catch(() => "")).trim();
        const expires = Number(text);
        if (text !== "" && Number.isFinite(expires) && expires <= now) await rm(path.join(this.dir, name), { force: true });
        continue;
      }
      if (name.endsWith(".day") && name.slice(0, 10) < new Date(now - 2 * 86400000).toISOString().slice(0, 10)) await rm(path.join(this.dir, name), { force: true });
      if (!name.endsWith(".copy")) continue;
      const copy = await this.get(name.slice(0, -5));
      if (!copy || copy.expires <= now) {
        await rm(path.join(this.dir, name), { force: true });
        n++;
      }
    }
    return n;
  }
  async spend(day: string, links: number, bytes: number, limit?: Spent) {
    await mkdir(this.dir, { recursive: true });
    const file = path.join(this.dir, `${day}.day`);
    return this.update(file, async () => {
      let was: Spent = { links: 0, bytes: 0 };
      try {
        was = JSON.parse(await readFile(file, "utf8")) as Spent;
      } catch {}
      if (limit && (was.links + links > limit.links || was.bytes + bytes > limit.bytes)) {
        return { links: was.links, bytes: was.bytes, refused: true };
      }
      const now = { links: was.links + links, bytes: was.bytes + bytes };
      await writeFile(`${file}.tmp`, JSON.stringify(now));
      await rename(`${file}.tmp`, file);
      return now;
    });
  }
  async count(day: string, what: string, by = 1) {
    await mkdir(this.dir, { recursive: true });
    const file = path.join(this.dir, `${day}.counts.day`);
    return this.update(file, async () => {
      const t = await this.counts(day);
      t[what] = (t[what] ?? 0) + by;
      await writeFile(`${file}.tmp`, JSON.stringify(t));
      await rename(`${file}.tmp`, file);
      return t[what];
    });
  }

  private async update<T>(file: string, write: () => Promise<T>): Promise<T> {
    const writeHere = (fileWrites.get(file) ?? Promise.resolve()).then(write);
    const done = writeHere.then(() => {}, () => {});
    fileWrites.set(file, done);
    try {
      return await writeHere;
    } finally {
      if (fileWrites.get(file) === done) fileWrites.delete(file);
    }
  }
  async counts(day: string) {
    try {
      return JSON.parse(await readFile(path.join(this.dir, `${day}.counts.day`), "utf8")) as Record<string, number>;
    } catch {
      return {};
    }
  }
}

/**
 * Upstash Redis, spoken to over its REST interface with plain fetch (no client library).
 * Each copy is one key, "b:<id>", set with the moment it expires, so Redis erases it by itself
 * even if this site's own clean-up never runs.
 */
export class UpstashStore implements Store {
  private url: string;
  private token: string;
  private fetcher: typeof fetch;
  constructor(url: string, token: string, fetcher: typeof fetch = fetch) {
    this.url = url;
    this.token = token;
    this.fetcher = fetcher;
  }

  private async run<T>(...command: (string | number)[]): Promise<T> {
    const response = await this.fetcher(this.url, {
      method: "POST",
      headers: { authorization: `Bearer ${this.token}`, "content-type": "application/json" },
      body: JSON.stringify(command),
      cache: "no-store",
    });
    const answer = (await response.json()) as { result?: T; error?: string };
    if (!response.ok || answer.error) throw new Error("storage refused a command");
    return answer.result as T;
  }

  async put(id: string, copy: Copy) {
    return (await this.run<string | null>("SET", `b:${id}`, pack(copy), "NX", "PXAT", copy.expires)) === "OK";
  }
  async get(id: string) {
    const kept = await this.run<string | null>("GET", `b:${id}`);
    return kept ? unpack(kept) : null;
  }
  async remove(id: string) {
    await this.run("DEL", `b:${id}`);
  }
  async claimChallenge(hash: string, expires: number) {
    // The key is the hash. PXAT is that absolute expiry, so Redis drops the key even if sweep never runs.
    return (await this.run<string | null>("SET", `challenge:${hash}`, String(expires), "NX", "PXAT", expires)) === "OK";
  }
  async hasClaimedChallenge(hash: string) {
    return (await this.run<number>("EXISTS", `challenge:${hash}`)) === 1;
  }
  async sweep(now: number) {
    // Redis has already erased what expired. This looks anyway, and erases anything that is past
    // its time or cannot be read.
    let cursor = "0";
    let n = 0;
    do {
      const [next, keys] = await this.run<[string, string[]]>("SCAN", cursor, "MATCH", "b:*", "COUNT", 200);
      cursor = String(next);
      for (const key of keys) {
        const kept = await this.run<string | null>("GET", key);
        const copy = kept ? unpack(kept) : null;
        if (kept && (!copy || copy.expires <= now)) {
          await this.run("DEL", key);
          n++;
        }
      }
    } while (cursor !== "0");
    return n;
  }
  async spend(day: string, links: number, bytes: number, limit?: Spent) {
    const key = `day:${day}`;
    if (!limit) {
      const total = { links: await this.run<number>("HINCRBY", key, "links", links), bytes: await this.run<number>("HINCRBY", key, "bytes", bytes) };
      await this.run("EXPIRE", key, 3 * 86400);
      return total;
    }
    // One script, so both fields grow together or not at all. Redis runs it with nothing else in between.
    const script = `local key = KEYS[1]
local add_links = tonumber(ARGV[1])
local add_bytes = tonumber(ARGV[2])
local max_links = tonumber(ARGV[3])
local max_bytes = tonumber(ARGV[4])
local links = tonumber(redis.call('HGET', key, 'links')) or 0
local bytes = tonumber(redis.call('HGET', key, 'bytes')) or 0
if links + add_links > max_links or bytes + add_bytes > max_bytes then
  return {links, bytes, 1}
end
links = redis.call('HINCRBY', key, 'links', add_links)
bytes = redis.call('HINCRBY', key, 'bytes', add_bytes)
redis.call('EXPIRE', key, tonumber(ARGV[5]))
return {links, bytes, 0}`;
    const [gotLinks, gotBytes, refused] = await this.run<number[]>("EVAL", script, 1, key, links, bytes, limit.links, limit.bytes, 3 * 86400);
    if (Number(refused)) return { links: Number(gotLinks), bytes: Number(gotBytes), refused: true };
    return { links: Number(gotLinks), bytes: Number(gotBytes) };
  }
  async count(day: string, what: string, by = 1) {
    const n = await this.run<number>("HINCRBY", `count:${day}`, what, by);
    await this.run("EXPIRE", `count:${day}`, 3 * 86400);
    return n;
  }
  async counts(day: string) {
    const flat = (await this.run<string[] | null>("HGETALL", `count:${day}`)) ?? [];
    const out: Record<string, number> = {};
    for (let i = 0; i + 1 < flat.length; i += 2) out[flat[i]] = Number(flat[i + 1]);
    return out;
  }
}

/** One SQL statement with its values; the rows that come back. */
export type Query = (text: string, values: unknown[]) => Promise<Record<string, unknown>[]>;

/**
 * Neon Postgres. Four small tables, made on first use: the locked copies, each day's totals and
 * named counts, and spent create challenges.
 * Postgres does not erase a row when its time comes, so an expired copy stays until the daily
 * sweep; the service never hands out an expired copy (it checks `expires` itself).
 */
export class PostgresStore implements Store {
  private query: Query;
  private copies: string;
  private days: string;
  private tallies: string;
  private challenges: string;
  private ready: Promise<unknown> | null = null;

  /** `prefix` names the tables (letters and underscores only), so a test can use its own. */
  constructor(query: Query, prefix = "link") {
    if (!/^[a-z_]+$/.test(prefix)) throw new Error("a table prefix is letters and underscores");
    this.query = query;
    this.copies = `${prefix}_copies`;
    this.days = `${prefix}_days`;
    this.tallies = `${prefix}_counts`;
    this.challenges = `${prefix}_challenges`;
  }

  static at(url: string, prefix = "link") {
    const sql = neon(url);
    return new PostgresStore((text, values) => sql.query(text, values) as Promise<Record<string, unknown>[]>, prefix);
  }

  private tables() {
    this.ready ??= (async () => {
      await this.query(`CREATE TABLE IF NOT EXISTS ${this.copies} (id text PRIMARY KEY, bytes bytea NOT NULL, expires bigint NOT NULL, stop_hash text NOT NULL)`, []);
      await this.query(`CREATE INDEX IF NOT EXISTS ${this.copies}_expires ON ${this.copies} (expires)`, []);
      await this.query(`CREATE TABLE IF NOT EXISTS ${this.days} (day text PRIMARY KEY, links bigint NOT NULL DEFAULT 0, bytes bigint NOT NULL DEFAULT 0)`, []);
      await this.query(`CREATE TABLE IF NOT EXISTS ${this.tallies} (day text NOT NULL, what text NOT NULL, n bigint NOT NULL DEFAULT 0, PRIMARY KEY (day, what))`, []);
      await this.query(`CREATE TABLE IF NOT EXISTS ${this.challenges} (hash text PRIMARY KEY, expires bigint NOT NULL)`, []);
    })().catch((error) => {
      this.ready = null; // try again on the next request
      throw error;
    });
    return this.ready;
  }

  async put(id: string, copy: Copy) {
    await this.tables();
    const rows = await this.query(
      `INSERT INTO ${this.copies} (id, bytes, expires, stop_hash) VALUES ($1, decode($2, 'base64'), $3, $4) ON CONFLICT (id) DO NOTHING RETURNING id`,
      [id, b64(copy.bytes), copy.expires, copy.stopHash],
    );
    return rows.length === 1;
  }
  async get(id: string) {
    await this.tables();
    const rows = await this.query(`SELECT encode(bytes, 'base64') AS c, expires AS e, stop_hash AS s FROM ${this.copies} WHERE id = $1`, [id]);
    const row = rows[0];
    if (!row || typeof row.c !== "string" || typeof row.s !== "string") return null;
    const expires = Number(row.e);
    if (!Number.isFinite(expires)) return null;
    return { bytes: unb64(row.c.replace(/\s/g, "")), expires, stopHash: row.s };
  }
  async remove(id: string) {
    await this.tables();
    await this.query(`DELETE FROM ${this.copies} WHERE id = $1`, [id]);
  }
  async claimChallenge(hash: string, expires: number) {
    await this.tables();
    const rows = await this.query(
      `INSERT INTO ${this.challenges} (hash, expires) VALUES ($1, $2) ON CONFLICT (hash) DO NOTHING RETURNING hash`,
      [hash, expires],
    );
    return rows.length === 1;
  }
  async hasClaimedChallenge(hash: string) {
    await this.tables();
    const rows = await this.query(`SELECT 1 AS ok FROM ${this.challenges} WHERE hash = $1`, [hash]);
    return rows.length === 1;
  }
  async sweep(now: number) {
    await this.tables();
    const rows = await this.query(`WITH gone AS (DELETE FROM ${this.copies} WHERE expires <= $1 RETURNING 1) SELECT count(*)::int AS n FROM gone`, [now]);
    await this.query(`DELETE FROM ${this.challenges} WHERE expires <= $1`, [now]);
    // a day's totals are only needed for that day; keep three, as the other stores do
    const old = new Date(now - 3 * 86400 * 1000).toISOString().slice(0, 10);
    await this.query(`DELETE FROM ${this.days} WHERE day < $1`, [old]);
    await this.query(`DELETE FROM ${this.tallies} WHERE day < $1`, [old]);
    return Number(rows[0]?.n ?? 0);
  }
  async spend(day: string, links: number, bytes: number, limit?: Spent) {
    await this.tables();
    if (!limit) {
      const rows = await this.query(
        `INSERT INTO ${this.days} (day, links, bytes) VALUES ($1, $2, $3) ON CONFLICT (day) DO UPDATE SET links = ${this.days}.links + EXCLUDED.links, bytes = ${this.days}.bytes + EXCLUDED.bytes RETURNING links, bytes`,
        [day, links, bytes],
      );
      return { links: Number(rows[0]?.links ?? 0), bytes: Number(rows[0]?.bytes ?? 0) };
    }
    const current = async () => {
      const rows = await this.query(`SELECT links, bytes FROM ${this.days} WHERE day = $1`, [day]);
      return { links: Number(rows[0]?.links ?? 0), bytes: Number(rows[0]?.bytes ?? 0), refused: true as const };
    };
    // A new day is an INSERT, and the WHERE below only constrains the update. An increment that
    // cannot fit by itself must not create the row.
    if (links > limit.links || bytes > limit.bytes) return current();
    const rows = await this.query(
      `INSERT INTO ${this.days} AS t (day, links, bytes) VALUES ($1, $2, $3) ON CONFLICT (day) DO UPDATE SET links = t.links + EXCLUDED.links, bytes = t.bytes + EXCLUDED.bytes WHERE t.links + EXCLUDED.links <= $4 AND t.bytes + EXCLUDED.bytes <= $5 RETURNING links, bytes`,
      [day, links, bytes, limit.links, limit.bytes],
    );
    if (rows.length === 0) return current();
    return { links: Number(rows[0]?.links ?? 0), bytes: Number(rows[0]?.bytes ?? 0) };
  }
  async count(day: string, what: string, by = 1) {
    await this.tables();
    const rows = await this.query(
      `INSERT INTO ${this.tallies} (day, what, n) VALUES ($1, $2, $3) ON CONFLICT (day, what) DO UPDATE SET n = ${this.tallies}.n + EXCLUDED.n RETURNING n`,
      [day, what, by],
    );
    return Number(rows[0]?.n ?? 0);
  }
  async counts(day: string) {
    await this.tables();
    const out: Record<string, number> = {};
    for (const row of await this.query(`SELECT what, n FROM ${this.tallies} WHERE day = $1`, [day])) out[String(row.what)] = Number(row.n);
    return out;
  }
}

let chosen: Store | null | undefined;

/**
 * The store this server uses, or null when none is set up (the service then answers "unavailable"
 * rather than pretend).
 *   DATABASE_URL (set by Vercel's Neon integration): Neon Postgres
 *   UPSTASH_REDIS_REST_URL + UPSTASH_REDIS_REST_TOKEN (or the KV_REST_API_* names Vercel sets): Upstash
 *   LINKS_LOCAL_DIR: a folder on this machine
 *   neither, outside production: the folder .data/links
 */
export function theStore(): Store | null {
  if (chosen !== undefined) return chosen;
  const url = process.env.UPSTASH_REDIS_REST_URL ?? process.env.KV_REST_API_URL;
  const token = process.env.UPSTASH_REDIS_REST_TOKEN ?? process.env.KV_REST_API_TOKEN;
  if (process.env.DATABASE_URL) chosen = PostgresStore.at(process.env.DATABASE_URL);
  else if (url && token) chosen = new UpstashStore(url, token);
  else if (process.env.LINKS_LOCAL_DIR) chosen = new FileStore(path.resolve(process.env.LINKS_LOCAL_DIR));
  else if (process.env.NODE_ENV !== "production") chosen = new FileStore(path.resolve(".data/links"));
  else chosen = null;
  return chosen;
}

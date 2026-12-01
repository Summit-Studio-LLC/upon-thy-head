// Proof that a request to make a link comes from the real app: Apple's App Attest on iPhone and
// iPad, Google's Play Integrity on Android. PROTOCOL.md §4 "Proof of the app" is the contract.
//
// The server signs five-minute challenges and keeps only a hash after a create challenge is used.
// The app keeps its iOS key pass or legacy pass locally. Nothing here logs anything.

import { X509Certificate, createHash, createHmac, createPublicKey, createSign, randomBytes, timingSafeEqual, verify as verifySignature } from "node:crypto";

export const PROOF = {
  challengeLifeMs: 5 * 60 * 1000,
  /** Keep a spent marker through a small difference between verifier and store clocks. */
  replayGraceMs: 60 * 1000,
  passLifeMs: 7 * 24 * 60 * 60 * 1000,
  /** Apple: <team id>.<bundle id>. */
  appleAppId: "7R77MUH4FF.dev.summitstudio.uponThyHead",
  androidPackage: "dev.summitstudio.uponthyhead",
  /** The largest proof request read: an attestation is about 5 KB, sent as base64 in JSON. */
  maxBody: 32768,
};

/**
 * Apple App Attestation Root CA, from https://www.apple.com/certificateauthority/ (fetched
 * 2026-11-18). SHA-256 fingerprint
 * 1C:B9:82:3B:A2:8B:A6:AD:2D:33:A0:06:94:1D:E2:AE:4F:51:3E:F1:D4:E8:31:B9:F7:E0:FA:7B:62:42:C9:32.
 * Valid to 2045.
 */
export const APPLE_APP_ATTEST_ROOT = `-----BEGIN CERTIFICATE-----
MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYw
JAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwK
QXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNa
Fw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlv
biBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9y
bmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdh
NbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9au
Yen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/
MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYw
CgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn
53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijV
oyFraWVIyd/dganmrduC1bmTBGwD
-----END CERTIFICATE-----
`;

const b64url = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64url");
const sha256 = (...parts: (Uint8Array | string)[]) => {
  const h = createHash("sha256");
  for (const p of parts) h.update(p);
  return new Uint8Array(h.digest());
};
const same = (a: Uint8Array | string, b: Uint8Array | string) => {
  const x = Buffer.from(a), y = Buffer.from(b);
  return x.length === y.length && timingSafeEqual(x, y);
};
const mac = (secret: Uint8Array, text: string) => createHmac("sha256", secret).update(text).digest();

// ---------------------------------------------------------------------------------------------
// Challenges and passes: signed, short-lived, kept nowhere.

const CHALLENGE = /^c1\.(\d{1,12})\.([A-Za-z0-9_-]{22})\.([A-Za-z0-9_-]{22})$/;
const PASS = /^p1\.([A-Za-z0-9_-]{22})\.(\d{1,12})\.([A-Za-z0-9_-]{43})$/;

/** A new challenge: "c1.<expiry, seconds>.<16 random bytes>.<mac>". */
export function makeChallenge(secret: Uint8Array, now: number, random: (n: number) => Uint8Array = randomBytes, forCreate = false) {
  const expires = Math.floor((now + PROOF.challengeLifeMs) / 1000);
  const nonce = b64url(random(16));
  const tag = b64url(mac(secret, `${forCreate ? "create-challenge" : "challenge"}|${expires}|${nonce}`).subarray(0, 16));
  return { challenge: `c1.${expires}.${nonce}.${tag}`, expires: expires * 1000 };
}

/** When an authentic challenge of the requested kind expires, or null. */
export function challengeExpiry(secret: Uint8Array, challenge: string, now: number, forCreate = false): number | null {
  const m = CHALLENGE.exec(challenge);
  if (!m) return null;
  const wanted = b64url(mac(secret, `${forCreate ? "create-challenge" : "challenge"}|${m[1]}|${m[2]}`).subarray(0, 16));
  const expires = Number(m[1]) * 1000;
  return same(wanted, m[3]) && expires > now ? expires : null;
}

export function challengeIsGood(secret: Uint8Array, challenge: string, now: number): boolean {
  return challengeExpiry(secret, challenge, now) !== null;
}

/** A pass for `id`: "p1.<id>.<expiry, seconds>.<mac>". */
export function makePass(secret: Uint8Array, id: string, now: number) {
  const expires = Math.floor((now + PROOF.passLifeMs) / 1000);
  return { pass: `p1.${id}.${expires}.${b64url(mac(secret, `pass|${id}|${expires}`))}`, expires: expires * 1000 };
}

/** The pass id, if `pass` is one this server signed and it has not expired; otherwise null. */
export function passId(secret: Uint8Array, pass: string, now: number): string | null {
  const m = PASS.exec(pass);
  if (!m) return null;
  if (!same(b64url(mac(secret, `pass|${m[1]}|${m[2]}`)), m[3])) return null;
  return Number(m[2]) * 1000 > now ? m[1] : null;
}

/**
 * The pass id for a verified proof. It is derived from what was proven (the one-time App Attest
 * key, or the challenge a Play Integrity token was bound to) so that sending the same proof again
 * gives the same pass, not a fresh allowance. Outside this server it looks random, and it is kept
 * nowhere.
 */
export const passIdFor = (secret: Uint8Array, what: string) => b64url(mac(secret, `pass-id|${what}`).subarray(0, 16));

// ---------------------------------------------------------------------------------------------
// CBOR, as much as an App Attest attestation object needs.

type Cbor = number | bigint | boolean | null | string | Uint8Array | Cbor[] | Map<Cbor, Cbor>;

const utf8 = (bytes: Uint8Array) => {
  const text = Buffer.from(bytes).toString("utf8");
  // Replacement characters make a bad sequence round-trip to different bytes.
  if (!same(Buffer.from(text, "utf8"), bytes)) throw new Error("cbor: utf8");
  return text;
};

export function cbor(bytes: Uint8Array): Cbor {
  let at = 0;
  const need = (n: number) => {
    if (at + n > bytes.length) throw new Error("cbor: cut short");
  };
  // Apple's objects use definite, shortest lengths. A longer form of the same value is rejected
  // so two encodings cannot stand for one attestation.
  const length = (info: number): number => {
    if (info < 24) return info;
    const n = info === 24 ? 1 : info === 25 ? 2 : info === 26 ? 4 : info === 27 ? 8 : 0;
    if (!n) throw new Error("cbor: length");
    need(n);
    let v = 0;
    for (let i = 0; i < n; i++) {
      v = v * 256 + bytes[at++];
      if (!Number.isSafeInteger(v)) throw new Error("cbor: too long");
    }
    const min = n === 1 ? 24 : n === 2 ? 256 : n === 4 ? 65536 : 2 ** 32;
    if (v < min) throw new Error("cbor: length");
    return v;
  };
  const item = (depth: number): Cbor => {
    if (depth > 16) throw new Error("cbor: too deep");
    need(1);
    const head = bytes[at++], major = head >> 5, info = head & 31;
    switch (major) {
      case 0: return length(info);
      case 1: return -1 - length(info);
      case 2: case 3: {
        const n = length(info);
        need(n);
        const out = Uint8Array.from(bytes.subarray(at, at + n));
        at += n;
        return major === 2 ? out : utf8(out);
      }
      case 4: {
        const n = length(info);
        const out: Cbor[] = [];
        for (let i = 0; i < n; i++) out.push(item(depth + 1));
        return out;
      }
      case 5: {
        const n = length(info);
        const out = new Map<Cbor, Cbor>();
        for (let i = 0; i < n; i++) {
          const key = item(depth + 1);
          // Attestation and assertion maps use text or integer keys. Map.has is enough for those,
          // and a composite key is rejected rather than compared by walking the map.
          if (typeof key !== "string" && typeof key !== "number") throw new Error("cbor: key");
          if (out.has(key)) throw new Error("cbor: duplicate");
          out.set(key, item(depth + 1));
        }
        return out;
      }
      case 6: throw new Error("cbor: tag");
      default:
        if (info === 20) return false;
        if (info === 21) return true;
        if (info === 22) return null;
        throw new Error("cbor: simple");
    }
  };
  const out = item(0);
  if (at !== bytes.length) throw new Error("cbor: trailing bytes");
  return out;
}

// ---------------------------------------------------------------------------------------------
// DER, as much as finding one extension in a certificate needs.

type Der = { tag: number; body: Uint8Array; end: number };
function der(bytes: Uint8Array, at: number): Der {
  if (at + 2 > bytes.length) throw new Error("der: cut short");
  const tag = bytes[at];
  // Multi-byte tag numbers are not used in these certificates or in an ECDSA signature.
  if ((tag & 0x1f) === 0x1f) throw new Error("der: tag");
  let len = bytes[at + 1], start = at + 2;
  if (len & 0x80) {
    const n = len & 0x7f;
    // DER: the long form is only for lengths that do not fit in the short form, with no leading 0x00.
    if (n < 1 || n > 3 || start + n > bytes.length || bytes[start] === 0) throw new Error("der: length");
    len = 0;
    for (let i = 0; i < n; i++) len = len * 256 + bytes[start + i];
    start += n;
    if (len < 128) throw new Error("der: length");
  }
  if (start + len > bytes.length) throw new Error("der: cut short");
  return { tag, body: bytes.subarray(start, start + len), end: start + len };
}
const children = (body: Uint8Array) => {
  const out: Der[] = [];
  for (let at = 0; at < body.length; ) {
    const d = der(body, at);
    out.push(d);
    at = d.end;
  }
  return out;
};

/** The value (inside its OCTET STRING) of the extension `oid` (DER bytes), or null. */
export function extensionOf(certificate: Uint8Array, oid: Uint8Array): Uint8Array | null {
  const outer = der(certificate, 0);
  if (outer.tag !== 0x30 || outer.end !== certificate.length) return null;
  const tbs = children(outer.body)[0];
  if (!tbs || tbs.tag !== 0x30) return null;
  const extensions = children(tbs.body).find((c) => c.tag === 0xa3);
  if (!extensions) return null;
  const wrapped = children(extensions.body);
  if (wrapped.length !== 1 || wrapped[0].tag !== 0x30) return null;
  for (const ext of children(wrapped[0].body)) {
    if (ext.tag !== 0x30) continue;
    const parts = children(ext.body);
    if (parts.length < 2 || parts.length > 3 || parts[0]?.tag !== 0x06 || !same(parts[0].body, oid)) continue;
    if (parts.length === 3 && (parts[1].tag !== 0x01 || parts[1].body.length !== 1)) return null;
    const value = parts[parts.length - 1];
    if (value.tag !== 0x04) return null;
    return value.body;
  }
  return null;
}

/** 1.2.840.113635.100.8.2: Apple's App Attest nonce. */
const NONCE_OID = Uint8Array.from([0x2a, 0x86, 0x48, 0x86, 0xf7, 0x63, 0x64, 0x08, 0x02]);
const AAGUID_PRODUCTION = Buffer.concat([Buffer.from("appattest"), Buffer.alloc(7)]);
const AAGUID_DEVELOPMENT = [Buffer.from("appattestdevelop"), Buffer.from("appattestsandbox")];

/** SPKI prefix of an uncompressed P-256 key: ecPublicKey + prime256v1 + BIT STRING of 65 bytes. */
const P256_SPKI = Uint8Array.from([
  0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01,
  0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00,
]);
/** P-256 field prime. A coordinate is in range only when it is strictly smaller. */
const P256_P = Uint8Array.from([
  0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
]);

const fieldElement = (coordinate: Uint8Array) => {
  if (coordinate.length !== 32) return false;
  for (let i = 0; i < 32; i++) {
    if (coordinate[i] < P256_P[i]) return true;
    if (coordinate[i] > P256_P[i]) return false;
  }
  return false;
};

/** 65-byte SEC1 uncompressed P-256 point, with both coordinates inside the field. */
const p256Point = (key: Uint8Array) =>
  key.length === 65 && key[0] === 4 && fieldElement(key.subarray(1, 33)) && fieldElement(key.subarray(33));

/** DCAppAttestService's key id: standard base64, with padding, of SHA-256(uncompressed point). */
const canonicalKeyId = (publicKey: Uint8Array) =>
  p256Point(publicKey) ? Buffer.from(sha256(publicKey)).toString("base64") : null;

function leafPublicKey(certificate: X509Certificate): Uint8Array | null {
  if (certificate.publicKey.asymmetricKeyType !== "ec" || certificate.publicKey.asymmetricKeyDetails?.namedCurve !== "prime256v1") return null;
  try {
    const exported = certificate.publicKey.export({ type: "spki", format: "der" });
    if (!(exported instanceof Uint8Array) || exported.length !== P256_SPKI.length + 65 || !same(exported.subarray(0, P256_SPKI.length), P256_SPKI)) return null;
    const point = exported.subarray(P256_SPKI.length);
    return p256Point(point) ? Uint8Array.from(point) : null;
  } catch {
    return null;
  }
}

/** Apple's nonce extension value: one SEQUENCE of one explicit [1] OCTET STRING, 32 bytes, nothing after it. */
function appAttestNonce(extension: Uint8Array): Uint8Array | null {
  try {
    const seq = der(extension, 0);
    if (seq.tag !== 0x30 || seq.end !== extension.length) return null;
    const inner = children(seq.body);
    if (inner.length !== 1 || inner[0].tag !== 0xa1) return null;
    const octets = children(inner[0].body);
    if (octets.length !== 1 || octets[0].tag !== 0x04 || octets[0].body.length !== 32) return null;
    return octets[0].body;
  } catch {
    return null;
  }
}

/** A DER ECDSA signature over P-256: one SEQUENCE of two minimal INTEGERs, and nothing else. */
function derEcdsaSignature(signature: Uint8Array): boolean {
  try {
    if (signature.length < 8 || signature.length > 72) return false;
    const seq = der(signature, 0);
    if (seq.tag !== 0x30 || seq.end !== signature.length) return false;
    const parts = children(seq.body);
    if (parts.length !== 2 || parts[0].tag !== 0x02 || parts[1].tag !== 0x02) return false;
    const integer = (body: Uint8Array) =>
      body.length >= 1 && body.length <= 33 && !(body.length > 1 && body[0] === 0x00 && (body[1] & 0x80) === 0);
    return integer(parts[0].body) && integer(parts[1].body);
  } catch {
    return false;
  }
}

function p256SigningKey(point: Uint8Array) {
  if (!p256Point(point)) return null;
  try {
    return createPublicKey({ key: Buffer.concat([P256_SPKI, point]), format: "der", type: "spki" });
  } catch {
    return null;
  }
}

/** How far ahead of this server's clock a certificate's start may be. */
const CLOCK_SKEW_MS = 60_000;

export type Verdict = { ok: true; what: string } | { ok: false; reason: string };

/** A verified attestation also returns the leaf public key, uncompressed. */
export type AttestationVerdict = { ok: true; what: string; publicKey: Uint8Array } | { ok: false; reason: string };

/**
 * Apple's checks for an App Attest attestation (developer.apple.com, "Validating apps that connect
 * to your server"), in order. `keyId` is the key id DCAppAttestService gave the app: canonical
 * standard base64 of SHA-256 of the leaf's uncompressed P-256 public key.
 */
export function verifyAppAttest(input: {
  attestation: Uint8Array;
  keyId: string;
  challenge: string;
  now: number;
  root: string;
  allowDevelopment: boolean;
  appId?: string;
}): AttestationVerdict {
  const fail = (reason: string): AttestationVerdict => ({ ok: false, reason });
  let object: Cbor;
  try {
    object = cbor(input.attestation);
  } catch {
    return fail("format");
  }
  if (!(object instanceof Map) || object.get("fmt") !== "apple-appattest") return fail("format");
  const statement = object.get("attStmt"), authData = object.get("authData");
  if (!(statement instanceof Map) || !(authData instanceof Uint8Array)) return fail("format");
  const x5c = statement.get("x5c");
  if (!Array.isArray(x5c) || x5c.length < 2 || !x5c.every((c) => c instanceof Uint8Array)) return fail("format");

  // 1. The certificates lead to Apple's App Attest root, and each is in date.
  let leaf: X509Certificate, middle: X509Certificate, root: X509Certificate;
  try {
    leaf = new X509Certificate(x5c[0] as Uint8Array);
    middle = new X509Certificate(x5c[1] as Uint8Array);
    root = new X509Certificate(input.root);
  } catch {
    return fail("chain");
  }
  // Apple makes the leaf at the moment of attesting, so a server clock a little behind Apple's
  // would otherwise see it as not yet valid: a minute's grace on every start date.
  const inDate = (c: X509Certificate) => Date.parse(c.validFrom) <= input.now + CLOCK_SKEW_MS && input.now <= Date.parse(c.validTo);
  if (
    leaf.ca || !middle.ca ||
    !leaf.checkIssued(middle) || !leaf.verify(middle.publicKey) ||
    !middle.checkIssued(root) || !middle.verify(root.publicKey) ||
    ![leaf, middle, root].every(inDate)
  ) return fail("chain");

  // 2–4. The nonce in the leaf certificate is SHA-256(authData ‖ SHA-256(challenge)).
  const nonce = sha256(authData, sha256(input.challenge));
  let inCert: Uint8Array | null = null;
  try {
    const ext = extensionOf(new Uint8Array(leaf.raw), NONCE_OID);
    if (ext) inCert = appAttestNonce(ext);
  } catch {
    inCert = null;
  }
  if (!inCert || !same(inCert, nonce)) return fail("nonce");

  // 5. The leaf key is uncompressed P-256, and its key id is the canonical standard base64 of the hash.
  const publicKey = leafPublicKey(leaf);
  if (!publicKey) return fail("key");
  const keyHash = sha256(publicKey);
  if (input.keyId !== Buffer.from(keyHash).toString("base64")) return fail("key");

  // authData: rpIdHash(32) flags(1) counter(4) aaguid(16) credentialIdLength(2) credentialId …
  if (authData.length < 55) return fail("format");
  // 6. The app id hash is this app's.
  if (!same(authData.subarray(0, 32), sha256(input.appId ?? PROOF.appleAppId))) return fail("app");
  // 7. The counter is zero.
  if (Buffer.from(authData.subarray(33, 37)).readUInt32BE(0) !== 0) return fail("counter");
  // 8. Production, or development only when allowed.
  const aaguid = Buffer.from(authData.subarray(37, 53));
  if (!aaguid.equals(AAGUID_PRODUCTION) && !(input.allowDevelopment && AAGUID_DEVELOPMENT.some((allowed) => aaguid.equals(allowed)))) {
    return fail("environment");
  }
  // 9. The credential id is the key id.
  const idLength = Buffer.from(authData.subarray(53, 55)).readUInt16BE(0);
  if (authData.length < 55 + idLength || !same(authData.subarray(55, 55 + idLength), keyHash)) return fail("key");

  return { ok: true, what: `ios|${b64url(keyHash)}`, publicKey };
}

const KEY_PASS_LIFE_MS = 30 * 24 * 60 * 60 * 1000;
const KEY_PASS = /^k1\.(\d{1,12})\.([A-Za-z0-9_-]{87})\.([A-Za-z0-9_-]{43})$/;
// Domain-separated from challenge, create-challenge, pass and pass-id, which share this secret.
const keyPassMac = (secret: Uint8Array, keyId: string, expires: number | string, body: string) =>
  b64url(mac(secret, `key-pass|k1|${keyId}|${expires}|${body}`));

/**
 * A 30-day pass for an attested P-256 key: "k1.<expiry, seconds>.<public key>.<mac>".
 * The mac binds the canonical key id to those exact bytes. The server stores nothing.
 */
export function makeKeyPass(secret: Uint8Array, keyId: string, publicKey: Uint8Array, now: number) {
  if (canonicalKeyId(publicKey) !== keyId) throw new Error("key id does not match the public key");
  const expires = Math.floor((now + KEY_PASS_LIFE_MS) / 1000);
  const body = Buffer.from(publicKey).toString("base64url");
  return { key: `k1.${expires}.${body}.${keyPassMac(secret, keyId, expires, body)}`, expires: expires * 1000 };
}

/** The public key sealed in `key`, if this server signed it for `keyId` and it has not expired. */
export function openKeyPass(secret: Uint8Array, key: string, keyId: string, now: number): Uint8Array | null {
  const m = KEY_PASS.exec(key);
  if (!m || !same(keyPassMac(secret, keyId, m[1], m[2]), m[3]) || Number(m[1]) * 1000 <= now) return null;
  const publicKey = new Uint8Array(Buffer.from(m[2], "base64url"));
  // The sealed encoding has to be the canonical one, and it has to be this key id's point.
  if (Buffer.from(publicKey).toString("base64url") !== m[2] || canonicalKeyId(publicKey) !== keyId) return null;
  return publicKey;
}

/**
 * An App Attest assertion over `challenge` (the request binding, as UTF-8).
 * App Attest uses DER ECDSA P-256 with the nonce SHA-256(authenticatorData ‖ SHA-256(binding))
 * as the input to ES256. Also accept a signature over that nonce as the digest directly. Both
 * require the same attested private key and bind every byte of the same message. authenticatorData is the
 * 37-byte prefix (rpIdHash, flags, counter) plus any trailing extension bytes Apple appends
 * (validationCategory, bundleVersion); those bytes are signed and not interpreted. The counter is
 * not stored: this server keeps nothing about a device.
 */
export function verifyAppAssertion(input: { assertion: Uint8Array; key: Uint8Array; challenge: string }): Verdict {
  const fail = (reason: string): Verdict => ({ ok: false, reason });
  let object: Cbor;
  try {
    object = cbor(input.assertion);
  } catch {
    return fail("format");
  }
  if (!(object instanceof Map)) return fail("format");
  const signature = object.get("signature"), authenticatorData = object.get("authenticatorData");
  if (!(signature instanceof Uint8Array) || !(authenticatorData instanceof Uint8Array) || authenticatorData.length < 37) return fail("format");
  if (!same(authenticatorData.subarray(0, 32), sha256(PROOF.appleAppId))) return fail("app");
  const signingKey = p256SigningKey(input.key);
  if (!signingKey) return fail("key");
  if (!derEcdsaSignature(signature)) return fail("signature");
  try {
    const joined = Buffer.concat([authenticatorData, sha256(input.challenge)]);
    if (!verifySignature("sha256", sha256(joined), signingKey, signature) &&
        !verifySignature("sha256", joined, signingKey, signature)) return fail("signature");
  } catch {
    return fail("signature");
  }
  return { ok: true, what: `ios|${b64url(sha256(input.key))}` };
}

// ---------------------------------------------------------------------------------------------
// Play Integrity (standard request). The token is decoded by Google, with a service account.

/** A Play Integrity requestHash is the base64url SHA-256 of the request binding. */
export const requestHashOf = (binding: string) => b64url(sha256(binding));

type IntegrityPayload = {
  requestDetails?: { requestPackageName?: string; requestHash?: string; timestampMillis?: string | number };
  appIntegrity?: { appRecognitionVerdict?: string; packageName?: string };
  deviceIntegrity?: { deviceRecognitionVerdict?: string[] };
};

/** The checks on a decoded Play Integrity verdict. */
export function verifyIntegrityVerdict(payload: unknown, binding: string, now: number, window?: { issued: number; expires: number }): Verdict {
  const p = (payload ?? {}) as IntegrityPayload;
  const fail = (reason: string): Verdict => ({ ok: false, reason });
  const r = p.requestDetails, a = p.appIntegrity, d = p.deviceIntegrity;
  if (!r || r.requestPackageName !== PROOF.androidPackage || r.requestHash !== requestHashOf(binding)) return fail("request");
  const timestamp = r.timestampMillis;
  const at = typeof timestamp === "string" && /^\d+$/.test(timestamp) ? Number(timestamp) : timestamp;
  const earliest = window?.issued ?? now - PROOF.challengeLifeMs - 60000;
  const latest = Math.min(window ? window.expires - 1 : Infinity, now + 60000);
  if (typeof at !== "number" || !Number.isSafeInteger(at) || at < earliest || at > latest) return fail("request");
  if (!a || a.packageName !== PROOF.androidPackage || a.appRecognitionVerdict !== "PLAY_RECOGNIZED") return fail("app");
  if (!Array.isArray(d?.deviceRecognitionVerdict) || !d.deviceRecognitionVerdict.includes("MEETS_DEVICE_INTEGRITY")) return fail("device");
  return { ok: true, what: `android|${binding}` };
}

/** A Google service account key, as the JSON file Google Cloud gives. */
type ServiceAccount = { client_email: string; private_key: string };

/**
 * Asks Google to decode a Play Integrity token: an OAuth token from the service account (a signed
 * JWT, cached in memory until shortly before it expires), then decodeIntegrityToken.
 */
export class PlayDecoder {
  private account: ServiceAccount;
  private fetcher: typeof fetch;
  private access: { token: string; until: number } | null = null;
  private pendingAccess: Promise<string> | null = null;

  constructor(account: ServiceAccount, fetcher: typeof fetch = fetch) {
    this.account = account;
    this.fetcher = fetcher;
  }

  /** From PLAY_INTEGRITY_SERVICE_ACCOUNT (the JSON key, as is or base64), or null. */
  static from(json: string | undefined, fetcher: typeof fetch = fetch): PlayDecoder | null {
    if (!json) return null;
    for (const text of [json, Buffer.from(json, "base64").toString("utf8")]) {
      try {
        const a = JSON.parse(text) as ServiceAccount;
        if (typeof a.client_email === "string" && typeof a.private_key === "string") return new PlayDecoder(a, fetcher);
      } catch {}
    }
    return null;
  }

  private accessToken(now: number): Promise<string> {
    if (this.access && this.access.until > now) return Promise.resolve(this.access.token);
    return this.pendingAccess ??= this.signIn(now).finally(() => { this.pendingAccess = null; });
  }

  private async signIn(now: number): Promise<string> {
    const iat = Math.floor(now / 1000);
    const aud = "https://oauth2.googleapis.com/token";
    const part = (o: object) => Buffer.from(JSON.stringify(o)).toString("base64url");
    const unsigned = `${part({ alg: "RS256", typ: "JWT" })}.${part({ iss: this.account.client_email, scope: "https://www.googleapis.com/auth/playintegrity", aud, iat, exp: iat + 3600 })}`;
    const signature = createSign("RSA-SHA256").update(unsigned).sign(this.account.private_key).toString("base64url");
    const response = await this.fetcher(aud, {
      method: "POST",
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${unsigned}.${signature}` }).toString(),
      redirect: "error",
      signal: AbortSignal.timeout(8000),
    });
    const j = (await response.json().catch(() => ({}))) as { access_token?: string; expires_in?: number };
    if (!response.ok || typeof j.access_token !== "string" || !j.access_token) throw new Error("google refused the service account");
    this.access = { token: j.access_token, until: now + Math.max(60, (j.expires_in ?? 3600) - 300) * 1000 };
    return j.access_token;
  }

  private async ask(token: string, now: number): Promise<Response> {
    const access = await this.accessToken(now);
    return this.fetcher(`https://playintegrity.googleapis.com/v1/${PROOF.androidPackage}:decodeIntegrityToken`, {
      method: "POST",
      headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
      body: JSON.stringify({ integrity_token: token }),
      redirect: "error",
      signal: AbortSignal.timeout(8000),
    });
  }

  /** The decoded verdict (tokenPayloadExternal), or null if Google would not decode it. */
  async decode(token: string, now: number): Promise<unknown | null> {
    let response = await this.ask(token, now);
    // Google no longer takes the access token kept here (revoked, or expired early): without this,
    // every Android proof would fail until it ran out, up to an hour. Sign in again, once.
    if (response.status === 401) {
      this.access = null;
      response = await this.ask(token, now);
    }
    if (response.status === 429 || response.status >= 500) throw new Error("Play Integrity unavailable");
    if (!response.ok) return null;
    const j = (await response.json().catch(() => null)) as { tokenPayloadExternal?: unknown } | null;
    return j?.tokenPayloadExternal ?? null;
  }
}

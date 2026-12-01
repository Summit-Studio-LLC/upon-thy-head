// Test App Attest objects signed by a short-lived chain.
//
// appAttestFixture(parent?) → { attest, rootPem, otherRootPem, close }
// rootPem and otherRootPem are PEM (-----BEGIN CERTIFICATE-----), self-signed secp384r1 CAs.
// Pass rootPem as verifyAppAttest's `root`. There is no separate makeAttestation: attest is it.
//
// attest(challenge, overrides?) → { attestation, keyId, publicKey, assertion }
//   attestation: CBOR apple-appattest. attStmt.x5c is [leaf DER, intermediate DER], plus a receipt.
//   The leaf is P-256 (override curve to mint another). The intermediate and both roots are P-384.
//   The leaf carries the real nonce extension 1.2.840.113635.100.8.2 over authData.
//   keyId: canonical standard base64 of SHA-256(publicKey).
//   publicKey: uncompressed SEC1 point. 65 bytes (0x04‖x‖y) for the default P-256 leaf.
//   assertion(binding, overrides?) → CBOR { signature, authenticatorData } signed by that same leaf.
//   authenticatorData is 37 bytes plus any `trailing` bytes, and the signature covers those bytes.
import { execFileSync } from "node:child_process";
import { createHash, createPublicKey, createSign } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { PROOF } from "../lib/links/proof.ts";

const sha = (...parts: (Uint8Array | string)[]) => {
  const hash = createHash("sha256");
  for (const part of parts) hash.update(part);
  return hash.digest();
};

const coordinate = (b64: string, size: number) => {
  const raw = Buffer.from(b64, "base64url");
  if (raw.length > size) throw new Error("fixture: coordinate");
  return Buffer.concat([Buffer.alloc(size - raw.length), raw]);
};

// --- a tiny CBOR writer, for the test attestation -------------------------------------------
function cborOf(v: unknown): Buffer {
  const head = (major: number, n: number) =>
    n < 24 ? Buffer.from([(major << 5) | n]) : n < 256 ? Buffer.from([(major << 5) | 24, n]) : n < 65536 ? Buffer.from([(major << 5) | 25, n >> 8, n & 255]) : Buffer.from([(major << 5) | 26, n >>> 24, (n >> 16) & 255, (n >> 8) & 255, n & 255]);
  if (typeof v === "string") return Buffer.concat([head(3, Buffer.byteLength(v)), Buffer.from(v)]);
  if (v instanceof Uint8Array) return Buffer.concat([head(2, v.length), v]);
  if (Array.isArray(v)) return Buffer.concat([head(4, v.length), ...v.map(cborOf)]);
  const entries = Object.entries(v as object);
  return Buffer.concat([head(5, entries.length), ...entries.flatMap(([k, x]) => [cborOf(k), cborOf(x)])]);
}

export type AttestOverrides = {
  appId?: string;
  counter?: number;
  aaguid?: Buffer;
  credentialId?: Buffer;
  nonceFor?: string;
  /** openssl curve name. Default prime256v1. secp384r1 makes a leaf verifyAppAttest must refuse. */
  curve?: string;
  /** Marks the leaf as a CA, which Apple's leaf never is. */
  leafIsCa?: boolean;
};

export type AssertionOverrides = {
  appId?: string;
  counter?: number;
  /** Appended to authenticatorData and covered by the signature. */
  trailing?: Uint8Array;
  /** Replaces the built authenticatorData. Still signed, so a short one is a format refusal. */
  authenticatorData?: Uint8Array;
  /** Overrides the ECDSA message for tests that calculate the nonce independently. */
  signingInput?: Uint8Array;
  /** ieee-p1363 r‖s instead of DER. A verifier must reject it. */
  rawSignature?: boolean;
};

export type TestAttestation = {
  attestation: Uint8Array;
  keyId: string;
  publicKey: Uint8Array;
  assertion: (binding: string, overrides?: AssertionOverrides) => Uint8Array;
};

// --- certificates made with openssl: a test root, an intermediate, and a leaf per attestation ---
export function appAttestFixture(parent = os.tmpdir()) {
  const dir = mkdtempSync(path.join(parent, "attest-"));
  const ssl = (...args: string[]) => execFileSync("openssl", args, { cwd: dir, stdio: ["ignore", "pipe", "pipe"] });
  const derOf = (pemFile: string) => new Uint8Array(ssl("x509", "-in", pemFile, "-outform", "DER"));
  for (const name of ["root", "other"]) {
    ssl("ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", `${name}.key`);
    ssl("req", "-x509", "-new", "-key", `${name}.key`, "-subj", `/CN=Test ${name}`, "-days", "30",
      "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign", "-out", `${name}.pem`);
  }
  const rootPem = readFileSync(path.join(dir, "root.pem"), "utf8");
  const otherRootPem = readFileSync(path.join(dir, "other.pem"), "utf8");
  ssl("ecparam", "-name", "secp384r1", "-genkey", "-noout", "-out", "middle.key");
  ssl("req", "-new", "-key", "middle.key", "-subj", "/CN=Test intermediate", "-out", "middle.csr");
  writeFileSync(path.join(dir, "middle.ext"), "basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n");
  ssl("x509", "-req", "-in", "middle.csr", "-CA", "root.pem", "-CAkey", "root.key", "-CAcreateserial", "-days", "30", "-extfile", "middle.ext", "-out", "middle.pem");
  const middleDer = derOf("middle.pem");

  let leaves = 0;
  /** An attestation as the phone would send it, for `challenge`, with each part changeable. */
  function attest(challengeText: string, o: AttestOverrides = {}): TestAttestation {
    const n = ++leaves;
    const curve = o.curve ?? "prime256v1";
    const size = curve === "prime256v1" ? 32 : curve === "secp384r1" ? 48 : 0;
    if (!size) throw new Error("fixture: curve");
    ssl("ecparam", "-name", curve, "-genkey", "-noout", "-out", `leaf${n}.key`);
    const leafPem = readFileSync(path.join(dir, `leaf${n}.key`), "utf8");
    const jwk = createPublicKey(leafPem).export({ format: "jwk" }) as { x?: string; y?: string };
    if (!jwk.x || !jwk.y) throw new Error("fixture: public key");
    const x = coordinate(jwk.x, size), y = coordinate(jwk.y, size);
    const publicKey = Buffer.concat([Buffer.from([4]), x, y]);
    const keyHash = sha(publicKey);
    const counter = Buffer.alloc(4);
    counter.writeUInt32BE(o.counter ?? 0);
    const credentialId = o.credentialId ?? keyHash;
    const idLength = Buffer.alloc(2);
    idLength.writeUInt16BE(credentialId.length);
    const authParts = [
      sha(o.appId ?? PROOF.appleAppId), Buffer.from([0x40]), counter,
      o.aaguid ?? Buffer.concat([Buffer.from("appattest"), Buffer.alloc(7)]), idLength, credentialId,
    ];
    if (size === 32) {
      // COSE EC2 public key with P-256 and ES256, as in a WebAuthn attested credential.
      authParts.push(Buffer.from("a5010203262001215820", "hex"), x, Buffer.from("225820", "hex"), y);
    }
    const authData = Buffer.concat(authParts);
    const nonce = sha(authData, sha(o.nonceFor ?? challengeText));
    ssl("req", "-new", "-key", `leaf${n}.key`, "-subj", `/CN=leaf ${n}`, "-out", `leaf${n}.csr`);
    writeFileSync(path.join(dir, `leaf${n}.ext`), `1.2.840.113635.100.8.2=DER:3024A1220420${nonce.toString("hex")}\n${o.leafIsCa ? "basicConstraints=critical,CA:TRUE\n" : ""}`);
    ssl("x509", "-req", "-in", `leaf${n}.csr`, "-CA", "middle.pem", "-CAkey", "middle.key", "-CAcreateserial", "-days", "30", "-extfile", `leaf${n}.ext`, "-out", `leaf${n}.pem`);
    const attestation = cborOf({ fmt: "apple-appattest", attStmt: { x5c: [derOf(`leaf${n}.pem`), middleDer], receipt: Uint8Array.from(Buffer.from("receipt!")) }, authData });
    const assertion = (binding: string, a: AssertionOverrides = {}) => {
      const count = Buffer.alloc(4);
      count.writeUInt32BE(a.counter ?? 1);
      const authenticatorData = Buffer.from(a.authenticatorData ?? Buffer.concat([
        sha(a.appId ?? PROOF.appleAppId), Buffer.from([0x05]), count, a.trailing ?? Buffer.alloc(0),
      ]));
      const signer = createSign("SHA256");
      signer.update(a.signingInput ?? sha(authenticatorData, sha(binding)));
      const signature = signer.sign({ key: leafPem, dsaEncoding: a.rawSignature ? "ieee-p1363" : "der" });
      return new Uint8Array(cborOf({ signature, authenticatorData }));
    };
    return { attestation: new Uint8Array(attestation), keyId: keyHash.toString("base64"), publicKey: new Uint8Array(publicKey), assertion };
  }
  return { attest, rootPem, otherRootPem, close: () => rmSync(dir, { recursive: true, force: true }) };
}

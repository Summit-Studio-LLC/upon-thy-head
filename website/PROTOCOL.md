# Sharing a blessing by link: the contract

This is everything the app needs to make, stop and open a shared link, on iPhone and on Android.
The website's side is built to it (`lib/links/`, `app/api/b/`, `public/shared/format.js`).
`protocol-vectors.json` has fixed keys, records, locked bytes and links to check an implementation
against.

**In one sentence:** the phone locks the blessing with a key it makes itself, sends only the locked
copy to the server, and puts the key in the part of the link after `#`, which browsers never send
to a server; so the server holds bytes it cannot read.

Format version: **1**. Written 2026-11-16.

## 1. The link

    https://uponthyhead.app/b/<id>#<key>

| part | what | form |
|---|---|---|
| `<id>` | names the locked copy on the server; chosen by the server | 16 random bytes as base64url without padding: exactly 22 characters of `A–Z a–z 0–9 - _` |
| `<key>` | opens the locked copy; chosen by the phone; never sent to the server | 32 random bytes as base64url without padding: exactly 43 characters |

- The whole link is 92 characters.
- base64url is RFC 4648 §5, no `=` padding. The key must be written canonically (a standard encoder
  does this): its last character is one of `AEIMQUYcgkosw048`. Anything else after `#` is refused.
- There is nothing else in the fragment: no version, no parameters. The version is in the locked
  copy's first byte.
- The app builds the link itself from the `id` the server returns and the key it holds. The server
  never sees or returns the whole link.

## 2. The record

What is locked is the same record a `.blessing` file carries (`docs/blessing-file.md`,
`app/lib/share/blessing_file.dart`): the JSON object with `format`, `version`, `id`, `title`,
`given`, `offset`, `from`, `for`, `tags`, `language`, `words`, `changes`, and optionally `place`,
`precision` and `entered` (record version 2, 2026-11-18: a blessing entered from a written copy, or
one whose date is known only to the month or the year; the page shows "August 1998" or "1998" and
"Entered from a written copy, not recorded.").

- Written **compact** (no spaces or line breaks between tokens), UTF-8, no byte-order mark:
  `BlessingRecord.toCompactBytes()`.
- **Not compressed.** A 2,500-word blessing is about 14–17 KB as JSON, and nothing here is short of
  space. Leaving compression out means the page needs only Web Crypto (every browser since about
  2015) and not the newer decompression stream (Safari 16.4, March 2023), there is one step fewer
  to get identical on three platforms, and there is no decompression bomb to guard against.
- A reader checks the record as strictly as the app checks a file: see "Reading strictly" in
  `docs/blessing-file.md`. A record `version` above 2 is "made with a newer version" (the
  site reads 1 and 2; the link's own format byte stays `0x01`).
- **A whole ring** (2026-11-18: a parent handing a family member's ring to their own phone) is one
  record of `version` **3** with `"kind": "ring"`:
  `{"format":"upon-thy-head/blessing","version":3,"kind":"ring","keptBy":"Dad","blessings":[…]}`.
  `keptBy` is the name the parent typed (≤ 200 characters, no control characters; may be empty);
  `blessings` is a list of up to 2,000 single records (version 1 or 2, each read as strictly as
  alone), oldest first; one id twice is kept once. An app or page made before rings reads version 3
  as "made with a newer version". Like every record, it is only ever inside the locked copy: the
  service and the link carry no name, count or date.
- The words shown are the spoken words with each change whose `kept` is true applied in order
  (`applyChanges` in `app/lib/polish/change.dart`).

Change `kind` may be `reworded` (as `app/lib/polish/change.dart` writes) or `restart`, alongside
`filler`, `repeat`, `grammar` and `punctuation`; a reader accepts all six.

## 3. The locked copy

    byte 0        the format version: 0x01
    bytes 1–12    the nonce: 12 random bytes
    bytes 13–…    the ciphertext, the same length as the record's bytes
    last 16 bytes the authentication tag

- Cipher: **AES-256-GCM**. Key: 32 random bytes, made new for every link and used once. Nonce: 12
  random bytes, made new for every link. Tag: 16 bytes (128 bits).
- Additional authenticated data: **the one byte `0x01`** (the same byte as byte 0). So the version
  byte cannot be changed without the copy failing to open.
- Plaintext: the record's compact JSON bytes (§2).
- Size: at least 31 bytes (1 + 12 + 16 + the two bytes of `{}`); **at most 524,288 bytes** (512 KiB, §5). The app keeps a single blessing's copy to 65,536 bytes, as before rings, so every single-blessing link still opens in an older app.
- Randomness must come from the system's secure generator (`SecRandomCopyBytes` / `SystemRandom`,
  `java.security.SecureRandom`).

How each platform makes it:

| | lock | open |
|---|---|---|
| iOS (CryptoKit) | `AES.GCM.seal(plain, using: SymmetricKey(data: key), nonce: AES.GCM.Nonce(data: nonce), authenticating: Data([1]))`, then `Data([1]) + nonce + box.ciphertext + box.tag` | `AES.GCM.open(AES.GCM.SealedBox(nonce:ciphertext:tag:), using:, authenticating: Data([1]))` |
| Android (javax.crypto) | `Cipher.getInstance("AES/GCM/NoPadding")`, `init(ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))`, `updateAAD(byteArrayOf(1))`, `doFinal(plain)` gives ciphertext‖tag; prepend `0x01` and the nonce | the same with `DECRYPT_MODE` on bytes 13 to the end |
| Browser (Web Crypto) | `crypto.subtle.encrypt({name: "AES-GCM", iv: nonce, additionalData: Uint8Array.of(1), tagLength: 128}, key, plain)` | `crypto.subtle.decrypt` with the same parameters |

AES-256-GCM was the expected choice and I found no reason for another: all three platforms have it
built in, and a new random key for every link removes the usual worry about a repeated nonce. The
earlier experiment's hand-written ChaCha20-Poly1305 (`app/lib/share/chacha.dart`) is not used.

Opening, in this order (the error names are the ones in `protocol-vectors.json`):

1. The fragment is not exactly a 43-character canonical base64url key: `key`.
2. Fewer than 31 or more than 524,288 bytes, or byte 0 is `0x00`: `damaged`.
3. Byte 0 is greater than `0x01`: `newer`.
4. AES-GCM does not authenticate (wrong key, any byte changed, cut short): `locked`.
5. The plaintext is not a valid blessing or ring record: `record`, or `newer` if its `version` is
   higher than this reader knows (above 2 for a single blessing, above 3 for a `"kind": "ring"`
   record).

## 4. The service

Base: `https://uponthyhead.app`. Every answer carries `Cache-Control: no-store`,
`Referrer-Policy: no-referrer`, `X-Content-Type-Options: nosniff`, `X-Robots-Tag: noindex`,
`Cross-Origin-Resource-Policy: same-origin`, no cookies and no CORS headers. An error's body is
JSON, `{"error":"<code>"}`. There is no account or cookie. Create proof carries the fields below.

### Create: `POST /api/b`

Send `Content-Type: application/json` with the padded standard base64 locked copy (§3) and
proof for this exact request. Get a fresh create challenge for each attempt.

    {"locked":"<standard padded base64>","proof":{"platform":"…","challenge":"…"}}

The proof fields for each platform are below. During rollout, `application/octet-stream` still
accepts the raw locked copy and an optional `Blessing-Pass` header from older apps.

`201 Created`, `Content-Type: application/json`:

    {"id":"CRAXHiUsMzpBSE9WXWRrcg","expires":"2026-12-16T18:03:22Z","stop":"<43 characters>"}

- `id` is 22 characters (§1).
- `expires` is 30 days (2,592,000 seconds) after the server received the request, UTC to the
  second, ending in `Z`. Show this date to the sender and on "Your links".
- `stop` is 32 random bytes as 43 base64url characters, returned only here. The phone keeps it
  with the id and expiry in the Keychain or Keystore. The server keeps its SHA-256.
- A successful iOS attestation also returns `key` and `keyExpires` for later assertions.

| status | error | when | what the app does |
|---|---|---|---|
| 415 | `type` | content type is neither JSON nor octet stream | a bug in the app |
| 413 | `too_big` | over 524,288 locked bytes or more than 32 KiB of JSON and proof overhead | offer the blessing file |
| 400 | `format` | invalid JSON, base64, or proof shape | a bug in the app |
| 400 | `too_small` | under 31 locked bytes | a bug in the app |
| 400 | `version` | byte 0 is not `0x01` | offer the file |
| 400 | `proof` | proof did not verify, including an invalid, wrong-kind, or expired challenge | offer the file |
| 401 | `key` | invalid, expired, or mismatched iOS key pass | get a fresh challenge and attest a new key once |
| 401 | `pass` | invalid or expired legacy pass during rollout | legacy app can prove again once |
| 403 | `proof` | JSON has no proof, or an octet-stream create arrives with `LINKS_REQUIRE_PROOF=1` | offer the file |
| 409 | `replay` | this challenge was already used | get a fresh challenge before trying again |
| 429 | `slow_down` | request limit reached, with `Retry-After` in seconds | offer the file or try again shortly |
| 503 | `full` | daily budget spent, with `Retry-After` until midnight UTC | offer the file |
| 503 | `unavailable` | storage, the proof secret, or a required provider is unavailable | offer the file |
| 503 | `not_set_up` | Android proof arrived before Play Integrity was configured | offer the file |

With no connection, show "No internet, so a link cannot be made now" with "Send as a file".

### Read: `GET /api/b/<id>`

`200 OK`, `Content-Type: application/octet-stream`, header `Blessing-Expires: 2026-12-16T18:03:22Z`;
body: the locked copy, byte for byte as it was sent.

| status | error | when |
|---|---|---|
| 410 | `gone` | no copy under this id: it expired, was stopped, or never existed (the three are not told apart) |
| 404 | `not_found` | the id is not 22 base64url characters |
| 429 | `slow_down` | too many reads from this network; `Retry-After` |
| 503 | `unavailable` | storage is not reachable |

The app, opening a link it was handed (`…/b/<id>#<key>`): GET the locked copy, open it (§3), read
the record, and show its "Keep it with your blessings?" sheet. On 410 show "This link has stopped
working."

### Stop: `DELETE /api/b/<id>`

Request: header `Authorization: Bearer <stop token>`.

| status | error | when |
|---|---|---|
| 204 | | the copy is erased, now. No body |
| 410 | `gone` | there was no copy (already stopped or expired). Treat as stopped |
| 403 | `wrong_token` | the token is not this link's |
| 401 | `no_token` | no token, or not 43 base64url characters |
| 404 | `not_found` | the id is not 22 base64url characters |
| 429 | `slow_down` | `Retry-After` |
| 503 | `unavailable` | try again later; the link is still live |

### Proof of the app

Opening and stopping links need no app proof. During rollout, the service accepts fresh proof
and continues accepting old creates. Set `LINKS_REQUIRE_PROOF=1` after both versions that send
fresh proof are available in the stores. The switch applies to creates, including octet-stream
requests with a valid legacy pass.

**`POST /api/proof/challenge?for=create`** (no body) returns `200`.

    {"challenge":"c1.<expiry>.<random>.<mac>","expires":"2026-11-25T18:08:22Z","create":true,"android":{"project":"123456789012"}}

The challenge is valid for five minutes and signed with `LINKS_PASS_SECRET` (at least 32
characters). Its signature is separate from the legacy challenge signature, so neither kind
can be used in the other flow. `android` appears when Play Integrity is configured and carries
its Cloud project number as a string. The endpoint returns `503 unavailable` without a signing
secret or configured storage.

Build this UTF-8 string with literal line feeds and no trailing line feed.

    POST /api/b
    <challenge>
    <base64url without padding of SHA-256(locked bytes)>

The locked bytes are decoded from the `locked` field before hashing. For iOS, `clientDataHash`
is SHA-256 of this string. For Android, `requestHash` is the same digest encoded as base64url
without padding.

**iOS, first use or after a key pass is refused or expires**

    {"platform":"ios","challenge":"…","keyId":"<base64 from App Attest>","attestation":"<base64>"}

The server verifies the App Attest certificate chain to Apple's root, the leaf nonce, the key
id and credential id against SHA-256 of the leaf P-256 public key, the app id hash for
`7R77MUH4FF.dev.summitstudio.uponThyHead`, a zero counter, and the production AAGUID.
`APP_ATTEST_ALLOW_DEVELOPMENT=1` also accepts the development and sandbox AAGUIDs outside Vercel production.
On `201` the server returns a signed `key` containing the verified key id and public key, and
`keyExpires` in UTC to the second. The app keeps the key id and the opaque key pass on the device.
A 30-day pass avoids repeated attestation calls to Apple during ordinary use and bounds how
long an attestation can authorize assertions.

**iOS, with a current key pass**

    {"platform":"ios","challenge":"…","keyId":"…","key":"<key pass>","assertion":"<base64>"}

The server opens the signed key pass, checks its expiry and key id, and reads Apple's CBOR
assertion (`signature` and `authenticatorData`). It checks `rpIdHash` and computes the nonce as
SHA-256(`authenticatorData` ‖ `clientDataHash`). It verifies the DER P-256 signature with ES256
over that nonce and also accepts a signature using the nonce directly as the ECDSA digest. Both
checks require the same attested key and bind the same request. The single-use challenge prevents
replay. The server stores no per-device assertion counter, key id, or public key.

**Android**

    {"platform":"android","challenge":"…","token":"<Play Integrity standard request token>"}

The server asks Google to `decodeIntegrityToken`. It requires the package
`dev.summitstudio.uponthyhead`, a matching `requestHash`, a timestamp within the challenge's
lifetime, `PLAY_RECOGNIZED`, and `MEETS_DEVICE_INTEGRITY`.
Set `PLAY_INTEGRITY_PROJECT_NUMBER` and `PLAY_INTEGRITY_SERVICE_ACCOUNT` (the service account
JSON or its base64 encoding) to enable this flow.

A challenge is claimed atomically after verification and before the locked copy is stored.
A submission with a bad proof does not consume the challenge. After the claim, retrying a
create needs a new challenge even if storage or the daily budget prevented the copy from being
written. The claim stores only the hash of the challenge with its expiry.

**Legacy pass (for old store builds during rollout)**

`POST /api/proof/challenge` without `?for=create` returns the legacy challenge and expiry,
with `android` when configured. `POST /api/proof` accepts up to 32 KiB of JSON in the iOS
attestation or Android token shape above. Both bind to the legacy challenge string alone.
It returns `200 {"pass":"p1.<id>.<expiry>.<mac>","expires":"<UTC expiry>"}`. The pass is good
for seven days and the app sends it in `Blessing-Pass` on an octet-stream create. Repeating a
legacy proof gives the same pass id. A valid legacy pass is limited to 10 creates in 10 minutes,
40 in a day and 3 MiB in a day, on top of the network's limits. With `LINKS_REQUIRE_PROOF=1`, `/api/proof`
returns `403 proof` before verification.

**`GET /api/status`** gives the owner today's and yesterday's link and byte totals, allowances,
and aggregate counters. `CRON_SECRET` must be set. Use `Authorization: Bearer <CRON_SECRET>`
unless `STATUS_SECRET` is set, in which case use that as the bearer here. `GET /api/sweep`
always requires `CRON_SECRET` as the bearer. Counters include `links:proven`,
`links:request_proven`, `links:unproven`, `links:refused_no_proof`, `pass:refused`,
`proof:<ios|android>:ok`, `proof:<ios|android>:failed`, `proof:<ios|android>:failed:<reason>`,
`proof:android:not_set_up`, and `warned:<links|bytes>:<50|90>`. Invalid and expired challenges
are counted under `challenge`. The counters carry no identity.

**Warnings:** when the day's links or bytes pass 50% and again 90% of the allowance, the owner gets
one email per threshold per day through Resend (`RESEND_API_KEY`, `ALERT_TO`, `ALERT_FROM`), with
counts only. It is sent after the link's answer has gone, and a failure to send changes nothing.

### What the server keeps, and for how long

For each link, exactly three things: the locked bytes, the expiry, and the SHA-256 of the stop
token. Nothing else: no address, no device, no account, no time of reading, no count of reads.
The copy is erased when it is stopped, when it is asked for after its expiry, and by the clean-up
(`/api/sweep`) that runs once a day. Upstash Redis also erases a key at the moment of expiry; Neon
Postgres, the store in use, does not, so an expired copy nobody asks for waits there, never served,
until that day's clean-up.

Per UTC day it also keeps two totals for everyone together (how many links, how many bytes), to
enforce the day's budget, and the named counts listed under `GET /api/status`. They carry no
identity and are dropped after three days. A successful claim keeps a SHA-256 challenge hash
and its expiry, unassociated with a link or device. The marker lasts one minute past the
challenge's deadline to allow for differences between server and storage clocks. Redis expires
it at that time. Other stores remove expired claim markers during the daily sweep.
The service keeps no raw proof,
key pass, or legacy pass.

To count requests per network, the address a request came from is mixed with a secret made new each
time the server starts. Only that mix is held in memory. The rate-limit window lasts at most a day.
Expired entries are dropped in a once-a-minute cleanup. The hash is never written to storage or
to a log by this code. Vercel, as the host,
keeps its own request logs (address, path, time) for a period set by the plan; those contain a
link's id but never its key.

## 5. Limits, and why

- **524,288 bytes (512 KiB) for a locked copy** (65,536 until 2026-11-18). A 2,500-word blessing
  with its changes is about 17 KB; an ordinary blessing about 2–4 KB, so a whole ring of 100–150
  blessings fits. The app still keeps one blessing to 65,536 bytes (so older apps open it); only a
  ring uses more. An app made before rings refuses a copy over 65,536 bytes as `damaged`.
  It is small enough that the service is useless as file hosting: no photo, video or program of
  any size fits. A record over the cap is sent as a file instead.
- **30 days**, then erased.
- **One network:** 10 links in 10 minutes and 40 in a day; 120 reads a minute; 30 stops a minute.
- Networks with no active counter for an operation share a per-instance ceiling of 120 creates
  and 3,000 reads a minute. A refused newcomer can try again after the window.
- **One client, per UTC day:** 3 MiB of copies made (about six of the largest rings).
- **Everyone together, per UTC day:** 1,000 links and 12 MiB (6 MiB until 2026-11-18). Thirty such days fit inside the free
  size of the store, so the worst case costs nothing and fills nothing.

### An open "store my bytes" endpoint will be abused. What is done now

- The cap, the 30 days, the per-network limits and the daily budget above bound what anyone can
  take: at most about 360 MiB at any time, all of it gone in 30 days.
- A copy is only ever served back as `application/octet-stream` with `nosniff`, a
  `Content-Security-Policy: default-src 'none'; sandbox`, and `Cross-Origin-Resource-Policy:
  same-origin`, with no CORS. A browser will not run it, show it, or let another site embed or
  fetch it. It can only be downloaded as opaque bytes by something that already knows the id.
- The first byte must be `0x01`. This is no proof of anything; it only refuses the laziest misuse.
- The per-network counter lives in each server instance's memory. Before enabling storage,
  stage a Vercel Firewall rule at 300 requests per minute per IP, returning `429`, for
  `POST /api/b` or `GET` on paths starting `/api/b/`. The edge rule and the store's daily
  budget apply across instances.

### Proof request limits

- Per network, both kinds of challenges share a limit of 20 in 10 minutes. The legacy proof
  endpoint allows 10 in 10 minutes. Create attempts count against the network's request limits
  before the body is read, and valid locked copies also count toward the per-network byte limit.
- Challenge requests and legacy proof requests share a 300-newcomer-per-minute ceiling per
  instance. After a challenge's MAC and expiry are checked, legacy and create verification share
  a separate 300-per-minute work ceiling. Each network gets up to 40 Google decode attempts per
  instance in a 24-hour window across both proof paths.
- On Vercel the limiter uses the edge-supplied `x-vercel-forwarded-for` address, grouped by IPv6
  /64 where applicable. Local requests share one allowance. Vercel Firewall and the shared
  storage budget are the controls across instances.

## 6. Opening the link in the app

- iOS: `https://uponthyhead.app/.well-known/apple-app-site-association` claims `/b/*` for
  `7R77MUH4FF.dev.summitstudio.uponThyHead`. The app needs the Associated Domains entitlement
  `applinks:uponthyhead.app`, and reads the link from `NSUserActivity.webpageURL`
  (`scene(_:continue:)`, and `connectionOptions.userActivities` at a cold launch).
  **To check on a device: that `webpageURL` still has the `#<key>`.** It is expected to, but it has
  not been tested here, and the whole feature rests on it.
- Android: `/.well-known/assetlinks.json` is served, empty, until the package name and signing
  certificate exist; `app/.well-known/assetlinks.json/route.ts` says exactly what goes in.
- Someone without the app gets the page at `/b/<id>`, which does §3 in the browser.

## 7. What this does and does not protect

Anyone who has the whole link can read the blessing until it stops: it can be forwarded, and it
sits in the message thread, in backups of it, and in browser history. This is not end-to-end
encryption between two people.

Someone who took over the server, or the storage, **could**:

- see how many links exist, each one's id, size (so roughly how long the blessing is) and expiry
  (so when it was made), and, through the host's request logs, the addresses that made and opened
  them;
- erase copies, refuse to serve them, or keep them past their 30 days;
- **change the page's script so that it sends the key somewhere when a link is opened in a browser
  from then on.** This is the real limit of unlocking in a web page: the page that does the
  unlocking is served by the same server. From that moment they could read every blessing opened in
  a browser.

They **could not**:

- read any blessing from what is stored, at any time, including everything stored before they got
  in: the keys are not there and never were;
- read a blessing opened only in the app, which does the unlocking with its own code;
- change a blessing or pass off another in its place: any changed copy fails to open;
- stop a link they do not hold the stop token for by using the service as designed (though with
  control of storage they could simply erase it).

## 8. Test vectors

`protocol-vectors.json`, made by `scripts/make-vectors.mjs` with Node's own AES-256-GCM (not the
page's code):

- `vectors`: for each, `key`, `nonce`, the `record`, its `plaintext` (as text and base64), the
  `locked` bytes (base64, length, SHA-256), an `id`, the whole `link`, and what must be `shown`
  (the title, the polished words, how many changes are kept). **Locking `plaintext` under `key`
  and `nonce` must give exactly `locked`. Opening `locked` with `key` must give `plaintext`.**
- `refusals`: locked copies with the error each must give (wrong key, a changed byte in the tag,
  the words and the nonce, a later or zero version byte, cut short).
- `fragments`: things after `#` that are not a key.
- `records`: copies that open but whose record must be refused.

The first vector's third change has `kept: false`: the spoken words ("and, uh, He wants") must
stand there, while the first two changes apply.

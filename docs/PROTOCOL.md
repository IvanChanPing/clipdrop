# ClipDrop wire protocol — v0

The contract between the **iOS App Clip sender** (`ios/AppClip/FileSender.swift`) and the receiver
(the Python reference in `tools/reference_receiver.py`, and later the Android `ServerSocket`). Both
sides implement THIS file; do not reverse-engineer either implementation.

Transport: a single TCP connection over the Wi-Fi the clip joined (Android LocalOnlyHotspot). Bytes
only; no TLS in v0 (TLS-PSK is v1 — see IOS_IMPL_PLAN item 18). Foreground-only (App Clips have no
background networking).

## Framing
Two kinds of bytes on the wire:
- **Control frame** = `[4-byte big-endian unsigned length N][N bytes payload]`. Used for HELLO, META,
  DONE, and the receiver's replies. A frame with `N == 0` is the **DONE** marker.
- **File data** = a raw blob of exactly `size` bytes (NOT framed), sent immediately after that file's
  META frame. The receiver reads exactly `size` bytes, then reads the next control frame.

All integers big-endian. All text UTF-8.

## Sequence
1. **HELLO** — sender sends one control frame: ascii `HI:<code>` (e.g. `HI:428913`). `<code>` is the
   one-time code carried in the App Clip invocation URL and shown/known to the receiver.
2. **HELLO reply** — receiver sends one control frame. **The reply is DEFERRED until the recipient
   CONSENTS** (accepts on-screen / makes the confirming second NFC tap — the O+ "hold near to send"
   step). The sender blocks up to 120 s (`helloReplyTimeout`) and shows its waiting state meanwhile:
   - `OK`  → code accepted AND recipient consented; proceed.
   - `ERR:badcode` → code rejected (checked IMMEDIATELY, before waiting for consent); both sides close,
     zero file bytes transferred.
   - `ERR:declined` → code was valid but the recipient declined (or the consent timed out); both sides
     close, nothing transferred.
   This consent gate is NORMATIVE: the receiver MUST NOT send the HELLO `OK` until the recipient has
   accepted — never auto-`OK` on connect — or the consent step is lost.
3. **Per file** (repeated 0..count times), sender sends:
   - a **META** control frame = UTF-8 JSON, then
   - the file's **raw `size` bytes**.
   META JSON fields:
   ```json
   {"v":0,"name":"IMG_0001.heic","mime":"image/heic","size":123456,"index":0,"count":3}
   ```
   - `v`     : protocol version, `0`.
   - `name`  : suggested filename. The clip has no original filename without photo-library auth, so it
               generates `IMG_%04d.<ext>` where `<ext>` = `supportedContentTypes.first?.preferredFilenameExtension`.
   - `mime`  : `preferredMIMEType` (fallback `application/octet-stream`).
   - `size`  : exact byte count of the raw blob that follows.
   - `index`,`count` : 0-based file index and total — REQUIRED in every META and enforced (see Limits).
4. **DONE** — sender sends a control frame with `N == 0`.
5. **DONE reply** — receiver sends one control frame:
   - `OK` → all files received and saved. Only now may the sender show "Done".
   - `ERR:<reason>` → receiver failed (e.g. `ERR:disk`, `ERR:short`); sender surfaces the error, does
     NOT claim success.

## Limits (normative — both sides enforce)
- A control frame length `N` MUST be ≤ 65536 (64 KiB). Reject a larger `N` — including the HELLO
  frame, *before* the code is checked — and do not allocate it.
- `size` MUST be a non-negative integer (not a bool) with `0 ≤ size ≤ 4 GiB`. Reject otherwise.
- A session carries at most 10000 files; reject beyond that.
- The receiver sets a read timeout (reference: 30 s) so a stalled peer cannot hang it.
- The receiver MUST sanitize `name`: strip control chars and `\`, take the basename, cap it at 255
  UTF-8 BYTES (encoded length, not characters — truncate without splitting a multibyte code point),
  replace an empty/`.`/`..` result with a generated name, and de-dupe against existing files —
  never trust the sender's path. Any de-dupe suffix MUST be included in the same 255-byte basename
  cap so collision handling cannot create an over-long final filename.
- `index`/`count` are REQUIRED in every META and ENFORCED: both MUST be integers (not bools) with
  `0 < count ≤ 10000` and `0 ≤ index < count`; `index` MUST equal the number of files already
  received this session (i.e. monotonically increasing from 0); `count` MUST be identical in every
  META of the session; and the receiver rejects DONE unless exactly `count` files arrived. `name`
  MUST be a JSON string (any other JSON type is rejected, never coerced); `mime`, when present,
  MUST be a string ≤ 255 chars; an over-long `name` is truncated to 255 bytes by the sanitizer.
- The receiver MUST stream to a temporary file and atomically rename it onto the final path only after
  exactly `size` bytes arrive — a truncated/aborted transfer leaves no file under the real name.
  This is per-file atomicity, not a per-session transaction. If a session aborts with `ERR`, files
  already fully received remain on disk; there is no session rollback.
- The sender MUST transmit exactly `size` bytes as measured at META time (a file that changes size
  mid-send desyncs the stream).
- The code comparison SHOULD be constant-time (`hmac.compare_digest`). A bad-code HELLO closes only
  that CONNECTION — never the listener — so the legitimate sender can always reconnect and retry
  (a global bad-code lockout would let an attacker's 5 guesses deny service to the real sender).
  Consequently v0 does NOT fully rate-limit the 10^6 code space: a hotspot peer can reconnect and
  keep guessing. That residual is accepted for a trusted, one-shot LAN transfer.
- `ERR:<reason>` strings are informational only; the sender branches on `OK` vs not-`OK`.
- v0 has NO per-file integrity check (no sha256): accepted because the transfer is a single, trusted,
  one-shot exchange over the receiver-hosted hotspot and TCP guards transport corruption. v1 adds a
  per-file sha256 in META + a FILE_OK ACK.

## Receiver algorithm (normative)
```
set a read timeout on the connection
read HELLO control frame (N ≤ 64 KiB); if payload != "HI:"+expected_code: send "ERR:badcode"; close.
WAIT for the recipient to accept (on-screen / second NFC tap). if declined or consent times out:
    send "ERR:declined"; close.                # the CONSENT GATE — do not skip
send "OK"                                      # only AFTER consent — never auto-OK on connect
loop:
    read 4-byte length N
    if N == 0:                             # DONE
        reject unless files_received == count from META (zero-file session: OK); break
    if N > 64 KiB: send "ERR:badmeta"; close
    meta = json.loads(read N bytes); require meta.v == 0 and 0 <= meta.size <= 4 GiB
    require: meta.index/meta.count integers (REQUIRED), count stable across the session,
        index == files_received_so_far, 0 <= index < count <= 10000; meta.name is a string;
        len(meta.mime) <= 255 (when present)
    name = utf8_truncate_255_bytes(basename(meta.name)); if name in ("", ".", ".."): name = generated
    STREAM exactly meta.size bytes to a temp file, then atomically rename onto a de-duped <=255-byte basename path
        (never buffer in RAM; no partial file ever appears under the real name)
send "OK" (or "ERR:<reason>" on failure)
```

## Sender obligations
- Read the HELLO reply and abort on `ERR:badcode` before sending any file.
- After DONE, read the reply frame and only report success on `OK` (`.contentProcessed` ≠ delivered).
- Chunk the raw `size` bytes as it likes (e.g. 64 KB reads from disk); the receiver just consumes
  `size` bytes, so chunk boundaries are invisible on the wire.

## Test vectors
`tools/reference_receiver.py` + `tools/mimic_sender.py` implement v0 exactly;
`python3 tools/test_protocol.py` runs a loopback happy-path (sha256 byte-compare, incl. a zero-byte
file), a wrong-code case (`ERR:badcode`), a zero-file session, META violation cases (out-of-order
index, missing index/count), multibyte-name 255-byte-cap cases including duplicate-name suffixing,
and a bad-code-then-good-code retry proving the listener stays up. That harness is the executable
spec the Android receiver is
tested against.

# ClipDrop wire protocol — v1 (authenticated-encryption, map-first)

**Status:** byte-exact SPEC + golden vectors. No production code implements it yet; per master plan §15 this
map is frozen BEFORE implementation. This SUPERSEDES the earlier "v1 = TLS-PSK" note (that idea is dropped):
v1 is **application-layer authenticated encryption over the same TCP transport**, mandatory on every control /
metadata / data / ack / DONE frame, because the link layer (WPA/NAN) is defense-in-depth only.

## v1 suite (FROZEN 2026-08-12)

`suite_id = 0x0001` = **X25519 (ephemeral ECDH) + HKDF-SHA256 + ChaCha20-Poly1305**, per-direction counter
nonces. iOS = CryptoKit (`Curve25519.KeyAgreement`, `HKDF<SHA256>`, `ChaChaPoly`, all first-party — no
third-party crypto in the App Clip). Android = **JCA `Cipher.getInstance("ChaCha20-Poly1305")` with an explicit
12-byte nonce** — NOT Tink's high-level `Aead` (it refuses caller-supplied nonces and prepends a 5-byte key tag,
which breaks counter nonces). Rationale + rejected alternatives (Secure-Enclave P-256, Noise, HPKE-for-session):
`reference_clipdrop_protocol_v1_crypto_2026_08_12`. Executable spec: `tools/protocol_v1_vectors.py`.

Authentication semantics (state honestly): **Android is authenticated to iOS** — its ephemeral X25519 public key
rides the out-of-band Tap-1 URL + BLE proof, and only the private-key holder can complete the ECDH and produce
valid AEAD frames. **iOS is cryptographically anonymous** (inherent to the no-install flow); the receiver-side
Accept UI is the mitigation. v1 does NOT claim mutual auth.

## Canonical encoding (pin these — cross-platform interop killers)

- **Every field is length-prefixed binary:** `uint32_be(len) || raw_bytes`. A transcript/AAD tuple is the ordered
  concatenation of such fields. NEVER JSON for transcript/AAD (key order, whitespace, unicode normalization
  diverge across platforms). All lengths/counters big-endian.
- **X25519 keys = raw 32-byte** RFC 7748 representation (CryptoKit `rawRepresentation` / `public_bytes_raw`).
  No SPKI/DER/PEM/X9.63 anywhere. Reject wrong length and an all-zero shared secret (low-order point).

## Key schedule

```
th  = SHA256( canon( "clipdrop-v1", suite_id, sid, attemptId, transport,
                     tap1UrlBytes, androidEphPub, iosEphPub, androidNonce, iosNonce ) )
prk = HKDF-Extract( salt = th, IKM = ECDH(iosEphPriv, androidEphPub) )
```
Each key/nonce-prefix is a separate labeled expand, `info = canon("clipdrop-v1", suite_id, <purpose>)` (version +
suite bound into every label ⇒ keys are automatically independent per sid/attempt/transport):

| key | purpose label | len |
|---|---|---|
| `K_c2s`  | `key ios->android`   | 32 | iOS→Android payload/control |
| `K_s2c`  | `key android->ios`   | 32 | Android→iOS acks |
| `K_boot` | `key bootstrap`      | 32 | one-shot WKWebView bootstrap body (same suite; NOT HPKE) |
| `K_conf_ios` / `K_conf_and` | `confirm ios` / `confirm android` | 32 | handshake finished-confirmations |
| `NP_c2s` / `NP_s2c` / `NP_boot` | `nonce-prefix …` | 4 | per-direction nonce prefixes |

**Nonce** (12 B) = `NP_dir (4 B) || uint64_be(counter)`, counter from 0, strictly monotonic per key/direction.
Receiver prechecks the counter (reject duplicate/out-of-window/overflow) BEFORE decrypting, and advances replay
state only AFTER successful authentication. Hard-fail on counter overflow; never wrap or reset without fresh keys.

## Frame format

`AEAD_seal(key = K_dir, nonce = NP_dir||counter, aad = canon("<dir>", frameType, counter, plaintextLen, th), pt)`
→ on the wire: **`ciphertext || 16-byte tag`** only. The nonce is reconstructed from (direction, counter), never
serialized; never use CryptoKit's `.combined` form. Frame types: `HELLO 0x01`, `CHALLENGE 0x02`, `READY 0x03`,
`OFFER 0x04`, `ACCEPT 0x05`, `META 0x06`, `DATA 0x07`, `FILE_OK 0x08`, `DONE 0x09`, `OK 0x0A`, `ERR 0x0B`.

## Connection transcript (order is normative — master plan §15)

1. Transport ready. 2. iOS→ `HELLO` {version, sid, attemptId, role `ios-sender`, transcript proof}. 3. Android
verifies proof → `CHALLENGE`/`READY` or exact `ERR`. 4. iOS→ `OFFER` {file count, total bytes, per-file
name/MIME/size/**sha256**}. 5. Android validates bounds, shows Accept/Decline. 6. Android withholds `ACCEPT`
until the user accepts (the consent gate). 7. iOS→ per file `META` then exactly `size` DATA bytes. 8. Android
streams to a pending MediaStore row while hashing. 9. Android→ `FILE_OK` only after hash matches + commit. 10.
iOS→ `DONE` after every `FILE_OK`. 11. Android→ final `OK` after expected count/bytes verified. 12. Both close.
Encrypted `server_finished`/`client_finished` confirmations (under `K_conf_*`) MUST validate before any app frame.

## Bootstrap body (hotspot branch, ≤4 KB, one-shot)

POST `/clipdrop/v1/bootstrap` body = `version(1) || attemptId(4) || nonce(12 = NP_boot||counter) ||
AEAD_seal(K_boot, nonce, aad = canon("boot", attemptId, th), plaintext)`. Plaintext = `canon(sid, listenerPort,
bootstrapToken, transcriptBinding)`. Android decrypts under `K_boot`, validates session/attempt/nonce/TTL,
derives the iPhone address from the accepted HTTP socket source only, consumes atomically, returns `202` once.

## Downgrade / fail-closed

`version || suite_id` is inside BOTH `th` and every HKDF `info`. A peer that offers a different version/suite
derives different keys, so every frame fails AEAD — fail-closed falls out of the key schedule, not a skippable
comparison. No silent downgrade to v0/plaintext.

## Golden vectors (real, generated by `tools/protocol_v1_vectors.py --check`)

Fixed test inputs (NOT secrets — they only pin the format): `iosEphPriv = 00..1f`, `androidEphPriv = 20..3f`,
`sid = 0123456789abcdef0123456789abcdef`, `attemptId = 00000001`, `transport = "hotspot"`,
`iosNonce = 0xA1×32`, `androidNonce = 0xB2×32`, `tap1UrlBytes = "https://clip.example/s?sid=0123456789abcdef&aq=1"`.

```
ios_eph_pub  8f40c5adb68f25624ae5b214ea767a6ec94d829d3d7b5e1ad1ba6f3e2138285f
and_eph_pub  358072d6365880d1aeea329adf9121383851ed21a28e3b75e965d0d2cd166254
TH           ee8a58078598f3dfe4793ee63685255abae73e49e657bea36135b2e64e9098d8
PRK          29d6ee6eb8d06995d07156063f8a145ddbcabf3402437a9152f51b96f10d9a39
K_c2s        cd4a5bfae19575eed5b22005a8ad92dbfc02c574c278eab2e834528a15ce1c81
K_s2c        c46f6e57fc104cc8ab84a0709e83f461dfb3a669b9fcd0f6b28e23287371abf1
K_boot       05cf0424669be7dfe3430486faeb4e2123c19ba1ecde2fd566abf4df17d0c1c5
K_conf_ios   ed2f8538a9437e18379923e78d034dd9c36778313790d17d2d84131d7cfde703
K_conf_and   7d98dca4c851d7f968c6b67e80bd97400fe27a630417bcd1f7265bc39e0b9a69
NP_c2s       6c1ea900   NP_s2c  fd3e1aa8   NP_boot  2adfad73
# sample first iOS->Android HELLO frame (counter=0):
frame_nonce           6c1ea9000000000000000000
frame_aad             000000036332730000000101000000080000000000000000000000040000002200000020ee8a58078598f3dfe4793ee63685255abae73e49e657bea36135b2e64e9098d8
frame_plaintext       01010123456789abcdef0123456789abcdef7472616e7363726970742d70726f6f66
frame_ciphertext_tag  a35bf29411cd13b166ea06ab32176d058d693f82c8eef8f36b785da96fcdac373039b3952b7de293b82437882e09e37fbf9b
```
Both platforms MUST reproduce these bytes exactly (primitive, derivation, and frame layers). CryptoKit cannot
inject a fixed "ephemeral", so construct the test keys from the fixed raw bytes above.

## Still open (needs the frozen key-exchange TRANSCRIPT-PROOF detail before code)

The HELLO `transcript proof` / `CHALLENGE` exact bytes (how iOS proves liveness and binds Tap-1, and how Android
proves possession of the Tap-1 private key) are sketched, not byte-frozen here — the BLE-delivered envelope and
the Tap-1 key format (§10–§11) must be pinned in the same pass. Gates BLE-1 / HOT-0A/B/C / TAP-2 / WA-1 / Gate B
remain hardware-only.

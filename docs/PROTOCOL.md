# ClipDrop wire protocol — v0

The contract between the **iOS App Clip sender** (`ios/AppClip/FileSender.swift`) and the receiver
(the Python reference in `tools/reference_receiver.py`, and later the Android `ServerSocket`). Both
sides implement THIS file; do not reverse-engineer either implementation.

Transport: a single TCP connection over the Wi-Fi the clip joined (Android LocalOnlyHotspot). Bytes
only; no TLS in v0 (TLS-PSK is v1 — see IOS_IMPL_PLAN item 18). Foreground-only (App Clips have no
background networking).

## Android NFC activation and AID ownership

Android exposes one standard NFC Forum Type-4 NDEF front door for both product flows. The
`SharedNdefHceService` component owns only `D2760000850101` in `CATEGORY_OTHER`; it is enabled only
while ClipDrop has a fully prepared invocation URL or Bridge Share's send sheet is open. ClipDrop's
reliable closed-UI path is therefore: grant nearby-Wi-Fi once, tap the ClipDrop Quick Settings tile,
wait for the foreground notification to say **Ready**, then hold the iPhone near the Android phone.
No launcher activity is opened for that normal path. The authenticated sender retires the one-shot
NFC URL when it reaches consent; the result remains visible for 10 seconds, then the receiver stops
unless a newer session has already begun. A later receive therefore needs one new tile tap.

Bridge Share's proprietary reader-mode AID `F04C53574F4F4453` remains in a separate, session-enabled
`CredsHceService`. If both product flows are active, the intentional Bridge Share sender route owns
the standard NDEF response until its send sheet closes, after which the prepared ClipDrop URL resumes.
Neither service declares `CATEGORY_PAYMENT`, requests the wallet role, or calls `setPreferredService`.
Their AIDs do not overlap Google Wallet payment AIDs or the verified Quick Share AIDs. A separate app
that also registers the standard `D2760000850101` AID can still trigger Android's normal duplicate-AID
chooser; session-scoped enablement minimizes that unavoidable standards-level collision.

A cold HCE callback alone does not create the hotspot: APDU handling runs on the main thread and must
return immediately, while LocalOnlyHotspot setup is asynchronous. The Quick Settings arm step is the
reliable one-click preparation that keeps the full app UI closed and makes the dynamic URL ready before
the iPhone reads it.

## App Clip reverse rendezvous

Apple App Clips cannot initiate a local-network TCP connection. The installed iOS app may still dial
Android's protocol listener directly, but the App Clip uses this ordered route:

1. Android starts its normal protocol-v0 listener and a separate ephemeral HTTP bootstrap listener.
2. The invocation URL carries `bp` (bootstrap port), `ba` (16-byte lowercase-hex attempt ID), and `bt`
   (32-byte unpadded base64url secret). These are fresh for each hotspot session and MUST NOT be logged.
3. After joining the hotspot, iOS opens a one-connection non-Bonjour `NWListener` on Wi-Fi.
4. A nonpersistent `WKWebView` POSTs exactly 54 bytes to `http://<host>:<bp>/clipdrop/v0/bootstrap`:
   `ascii("CDB0") || attemptId(16) || listenerPort(uint16_be) || HMAC-SHA256(secret, preceding 22 bytes)`.
5. Android bounds the HTTP header/body, checks method/path, attempt, port, and MAC, then atomically consumes
   the attempt. Invalid requests do not consume it. A second valid use receives 409.
6. Android returns HTTP 202, derives the iPhone address only from the accepted HTTP socket, and connects
   that address to the authenticated listener port. The App Clip proceeds only after it has both the 202
   response and one accepted TCP connection whose remote IP equals a bootstrap candidate; unrelated
   inbound sockets are rejected and cannot win the rendezvous race. All cancellation/timeout/error paths
   close both resources.
7. The accepted TCP connection then runs protocol v0 below. In `mode=recv`, iOS pushes after Android's
   consent-gated OK. In `mode=send`, iOS sends HI, Android replies OK and pushes META/raw/DONE; iOS
   returns final OK only after all declared files are atomically committed.

The bearer secret authenticates this one-shot rendezvous, not the file stream. Protocol v0 retains its
documented trusted-hotspot security boundary; protocol v1 remains the future encrypted file-stream upgrade.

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

## Receive sub-mode (`mode=send`, normative)

The TCP initiator remains iOS and Android remains the hotspot/listener. Data direction alone reverses:
`iOS -> HI:<code>`; `Android -> OK`; for each file Android sends META then exactly `size` raw bytes;
Android sends DONE (`uint32_be(0)`); iOS validates count/size/index and atomically commits each file,
then sends final `OK`. A bad code returns `ERR:badcode` without consuming the offer. The direct listener
and App Clip reverse listener share one atomic offer claim; a second authenticated connection receives
`ERR:busy`. Zero-file offers are not emitted by the Android Sharesheet entry point.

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
th  = SHA256( canon( "clipdrop-v1", suite_id, sid, attemptId, transport, role,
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

## Plaintext client-init (required before key derivation)

The iOS ephemeral key and nonce cannot be encrypted under keys that depend on them. Therefore the first
TCP record is exactly 92 plaintext bytes:
`ascii("CDV1",4) || version(1) || suite_id(2) || sid(16) || attemptId(4) || role(1) ||
iosEphPub(32) || iosNonce(32)`. `role=0x01` means iOS sends; `0x02` means iOS receives. Android rejects
every wrong magic/version/suite/length/session/attempt/role before ECDH. The complete client-init bytes,
including the role, are bound into `th` and both finished proofs, so they are not trusted until those proofs pass.

## Encrypted record format

`AEAD_seal(key = K_dir, nonce = NP_dir||counter, aad = canon("<dir>", frameType, counter, plaintextLen, th), pt)`
→ encrypted body `ciphertext || 16-byte tag`. One TCP record is exactly
`uint32_be(1 + 8 + ciphertextTagLen) || frameType(1) || counter(8) || ciphertextTag`.
The 12-byte nonce is reconstructed from the direction prefix plus the serialized counter and is never itself
serialized; never use CryptoKit's `.combined` form. The receiver rejects a body shorter than 25 bytes, a body
over 64 KiB, a non-next counter, or a ciphertext whose tag fails before exposing plaintext. Frame types:
`HELLO 0x01`, `CHALLENGE 0x02`, `READY 0x03`,
`OFFER 0x04`, `ACCEPT 0x05`, `META 0x06`, `DATA 0x07`, `FILE_OK 0x08`, `DONE 0x09`, `OK 0x0A`, `ERR 0x0B`.

## Finished proofs and connection transcript (order is normative — master plan §15)

After parsing client-init and deriving keys, Android computes
`server_finished = HMAC-SHA256(K_conf_and, canon("clipdrop-v1", suite_id, "server finished", th, clientInitBytes))`.
iOS verifies the encrypted value, then computes
`client_finished = HMAC-SHA256(K_conf_ios, canon("clipdrop-v1", suite_id, "client finished", th,
clientInitBytes, server_finished))`. Comparisons are constant-time.

1. Transport ready. 2. iOS→ plaintext client-init. 3. Android→ encrypted `CHALLENGE` carrying exactly
`server_finished` as s2c counter 0. 4. iOS verifies it, then sends encrypted `READY` carrying exactly
`client_finished` as c2s counter 0. 5. Android verifies it; only now may either side process app frames.
6. iOS→ `HELLO` at c2s counter 1 with plaintext `canon(version, suite_id, sid, attemptId, role)`.
7. The active role selects the data branch: for role 0x01 iOS→ `OFFER` {file count, total bytes, per-file
name/MIME/size/**sha256**}. 8. Android validates bounds, shows Accept/Decline, and withholds `ACCEPT`
until the user accepts. 9. iOS→ per file `META` then exactly `size` DATA bytes. 10. Android streams to a
pending MediaStore row while hashing. 11. Android→ `FILE_OK` only after hash matches + commit. 12. iOS→
`DONE` after every `FILE_OK`. 13. Android→ final `OK` after expected count/bytes verified. For role 0x02,
Android sends OFFER/META/DATA/DONE under s2c and iOS sends ACCEPT/FILE_OK/final OK under c2s with the same
validation and commit ordering. 14. Both close. Counters continue from 1 independently in each direction.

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
`role = 01`, `iosNonce = 0xA1×32`, `androidNonce = 0xB2×32`,
`tap1UrlBytes = "https://clip.example/s?sid=0123456789abcdef&aq=1"`.

```
ios_eph_pub  8f40c5adb68f25624ae5b214ea767a6ec94d829d3d7b5e1ad1ba6f3e2138285f
and_eph_pub  358072d6365880d1aeea329adf9121383851ed21a28e3b75e965d0d2cd166254
TH           7eba30fba1407c83cf4946f6f7f9d75eb33e42d7879bf30f21b71b067e76593c
PRK          d5352b95ad61a2700719ca30b81575db398f25a427361d091e74a1ea3a8c753c
K_c2s        c8d5be3aebe635e3fcdf0b846010f782fcaf43cb47c113d9e9745a62f04d78f7
K_s2c        68b0ebc36ec19ab2ffeb1d2d612d635b1362a49ecd87ddbf175a12d39612282b
K_boot       8c949d9bb27b2ff5844ce240c86bb0fffac0e9f6ca955494d048f32565f45172
K_conf_ios   c8f0822643467ab65f868c9a1c06aa538410ece3f710072be743766259987479
K_conf_and   171448721b8cf6db3170ff72eeb3e4d1d6193014364de80444f8741962206097
NP_c2s       c0e61bb6   NP_s2c  a8b4face   NP_boot  810cfc11
client_init          434456310100010123456789abcdef0123456789abcdef00000001018f40c5adb68f25624ae5b214ea767a6ec94d829d3d7b5e1ad1ba6f3e2138285fa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1
server_finished      6566c25419f35b3bf9f247c05617d1090fb6b6ed516d827bd7ad21102f606ce9
client_finished      8866589420c0a0026fc7070f988aa231e8ccca4014c83e0175ecad1052f72152
# sample first application HELLO frame (c2s counter=1; READY consumed counter=0):
frame_nonce           c0e61bb60000000000000001
frame_aad             000000036332730000000101000000080000000000000001000000040000002c000000207eba30fba1407c83cf4946f6f7f9d75eb33e42d7879bf30f21b71b067e76593c
frame_plaintext       0000000101000000020001000000100123456789abcdef0123456789abcdef00000004000000010000000101
frame_ciphertext_tag  ecc37032f73e06544ae00d594730e79eb3f35a07e309e9b272ed7dceb6f741818a4b817a3c1a4a2ef00ce61e9bf8a54678810b545e05756a2f3733f3
frame_wire            00000045010000000000000001ecc37032f73e06544ae00d594730e79eb3f35a07e309e9b272ed7dceb6f741818a4b817a3c1a4a2ef00ce61e9bf8a54678810b545e05756a2f3733f3
```
Both platforms MUST reproduce these bytes exactly (primitive, derivation, and frame layers). CryptoKit cannot
inject a fixed "ephemeral", so construct the test keys from the fixed raw bytes above.

## Remaining implementation/device gates

The key-exchange record order, proof inputs, roles, and TCP envelopes are byte-frozen above. Production v1 code
is still absent. The concrete Tap-1 URL field names/base64url spelling and BLE carrier envelope must reproduce
the same raw `sid`, `attemptId`, `transport`, Android key/nonce, and exact `tap1UrlBytes`; those carrier schemas
remain a deployment-format gate, not an undefined cryptographic proof. BLE-1 / HOT-0A/B/C / TAP-2 / WA-1 /
Gate B remain hardware-only.

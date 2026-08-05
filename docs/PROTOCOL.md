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

## v1 (future, not implemented)
HELLO becomes `CDP1:` and the raw code no longer travels — a TLS-PSK handshake (PSK =
HKDF-SHA256(code, salt, ssid)) authenticates; add per-file sha256 in META + a per-file `FILE_OK` ACK
and an `OFFER`/`ACCEPT` step. See IOS_IMPL_PLAN item 18.

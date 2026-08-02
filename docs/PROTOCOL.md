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
2. **HELLO reply** — receiver sends one control frame:
   - `OK`  → code accepted, proceed.
   - `ERR:badcode` → code rejected; both sides close. (Wrong code is rejected here with zero file bytes
     transferred.)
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
   - `index`,`count` : 0-based file index and total, for receiver-side progress.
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
  bytes, replace an empty/`.`/`..` result with a generated name, and de-dupe against existing files —
  never trust the sender's path. `index`/`count` are advisory (progress only), not enforced.
- The receiver MUST stream to a temporary file and atomically rename it onto the final path only after
  exactly `size` bytes arrive — a truncated/aborted transfer leaves no file under the real name.
- The sender MUST transmit exactly `size` bytes as measured at META time (a file that changes size
  mid-send desyncs the stream).
- The code comparison SHOULD be constant-time (`hmac.compare_digest`).
- `ERR:<reason>` strings are informational only; the sender branches on `OK` vs not-`OK`.
- v0 has NO per-file integrity check (no sha256): accepted because the transfer is a single, trusted,
  one-shot exchange over the receiver-hosted hotspot and TCP guards transport corruption. v1 adds a
  per-file sha256 in META + a FILE_OK ACK.

## Receiver algorithm (normative)
```
set a read timeout on the connection
read HELLO control frame (N ≤ 64 KiB); if payload != "HI:"+expected_code: send "ERR:badcode"; close.
send "OK"
loop:
    read 4-byte length N
    if N == 0: break                       # DONE
    if N > 64 KiB: send "ERR:badmeta"; close
    meta = json.loads(read N bytes); require meta.v == 0 and 0 <= meta.size <= 4 GiB
    name = basename(meta.name); if name in ("", ".", ".."): name = generated
    STREAM exactly meta.size bytes to a temp file, then atomically rename onto a de-duped path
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
`python3 tools/test_protocol.py` runs a loopback happy-path (sha256 byte-compare), a wrong-code case
(`ERR:badcode`), and a zero-byte file. That harness is the executable spec the Android receiver is
tested against.

## v1 (future, not implemented)
HELLO becomes `CDP1:` and the raw code no longer travels — a TLS-PSK handshake (PSK =
HKDF-SHA256(code, salt, ssid)) authenticates; add per-file sha256 in META + a per-file `FILE_OK` ACK
and an `OFFER`/`ACCEPT` step. See IOS_IMPL_PLAN item 18.

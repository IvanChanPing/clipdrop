# App-Group Receive Handoff Contract (R1)

When the iPhone RECEIVES (mode=send), files land in the shared App Group container
`group.com.example.clipdrop` (placeholder — `ios/configure.sh` rewrites it). Both targets already carry the
`com.apple.security.application-groups` entitlement (Parent.entitlements, AppClip.entitlements).

## Layout
```
<container>/Inbox/<sessionID>/
    files/<sanitized-name>            # one atomically-renamed file per received file
    manifest.json                     # ReceiveManifest (below)
```

## manifest.json  (ReceiveManifest, ISO-8601 dates)
```json
{ "sender": "Pixel 8", "date": "2026-08-04T...Z",
  "files": [ { "name": "IMG_0001.heic", "mime": "image/heic", "size": 123456, "index": 0 } ] }
```
Fields mirror PROTOCOL.md v0 META (no integrity/sha field in v0). `name` is the FINAL on-disk name after
sanitize+de-dupe, not the sender's suggestion.

## Rules (enforced by AppGroupStore / ReceiveCoordinator, mirroring PROTOCOL.md Limits)
- Names sanitized: strip control chars + `\`, basename only, cap 255 UTF-8 bytes, empty/`.`/`..`→`file`, de-dupe
  with a ` (n)` suffix kept within the 255-byte cap.
- Each file streams to a temp file; atomically renamed onto the real name ONLY after exactly `size` bytes —
  a truncated/aborted transfer leaves no file under the real name.
- Manifest is (re)written after each committed file, so an aborted session still describes what landed.

## Who writes / who reads
- WRITER: the receive side (full app today, D-OQ4; the clip receive-preview may also write, D-OQ7).
- READER: the full app's inbox importer (R5) → Photos (add-only) / Files, deleting the session only after a
  confirmed save. The two may be different code versions, so this file is the frozen contract.

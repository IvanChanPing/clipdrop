# ClipDrop iOS — per-item implementation plan (grounded in the real spike source, 2026-08-01)

Companion to `docs/IOS_CHECKLIST.md`. Every plan below is written against the **actual** files read
this session: `ios/AppClip/{FileSender,ClipSendView,HotspotJoiner,Invocation,ClipApp}.swift`,
`ios/project.yml`, `ios/AppClip/{Info.plist,AppClip.entitlements}`, `ios/build-on-mac.sh`,
`aasa/apple-app-site-association`. Line refs are to those files as they stand at commit `9b7f005`.

Legend: `[on-box]` doable now on Linux · `[Mac]` needs Xcode · `[user]` user prerequisite · `[device]` needs iPhone+Android.

---

## Phase 0 — Harden the spike source (code review only) `[on-box]`

### 1. `FileSender.connect()` double-resume guard  **(#1 spike-killer)**
**What's wrong (verified, FileSender.swift:20-32):** `stateUpdateHandler` resumes the single
`CheckedContinuation` on `.ready` **and** on `.failed`/`.waiting`. NWConnection can legally emit
`.preparing → .waiting(err) → .ready` (the exact settle after an `NEHotspotConfiguration` join), so the
continuation resumes twice → `SWIFT TASK CONTINUATION MISUSE` runtime trap. Also `.waiting` is a
transient "no route yet" state, not a terminal failure, but the code throws on it.

**APIs/flags:** `NWConnection.stateUpdateHandler`, `os_unfair_lock` (or an `actor`) for the one-shot
flag, `DispatchQueue.asyncAfter` for the timeout, `NWConnection.stateUpdateHandler = nil` to detach.

**Steps (in order):**
1. Introduce a connect-scoped one-shot resolver. The state handler runs serially on the connection
   queue, **but the timeout fires on a different queue**, so the flag needs synchronization — use
   `os_unfair_lock` (or wrap the whole connect in an `actor`). A bare `Bool` captured in the closure is
   NOT enough because of the cross-queue timeout race.
2. Map states: `.ready` → resume success **once**; `.failed(e)` → resume(throwing: e) **once**;
   `.waiting(e)` → **log + keep waiting** (do not resume); `.cancelled` → resume(throwing:
   `CancellationError`) once; default → ignore.
3. Add a connect timeout (e.g. 10 s): `asyncAfter` → if not yet resolved, `conn.cancel()` +
   resume(throwing: a `.timedOut` error).
4. On the first resolve, set `conn.stateUpdateHandler = nil` so no late state can call a spent continuation.
5. Keep the `rawSend(HELLO)` (line 31) AFTER connect resolves ready.

**Edge cases:** join settle producing `.waiting` then `.ready`; hotspot never routes → timeout path;
user backgrounds the clip mid-connect (`.cancelled`); `.failed` after `.ready` (post-connect drop — not
this continuation's concern, surfaces on the next `send`).

**Verify:** compiles green in CI (item 8); reasoning walk-through of the `.waiting→.ready` sequence; the
Python reference receiver (item 9) accepts the resulting HELLO. Cannot run Swift on-box → no runtime proof here.

### 2. Route-pin the connection to Wi-Fi
**What's wrong (verified, FileSender.swift:15-17):** `NWConnection(host:port:using: .tcp)` uses default
`NWParameters` — iOS may route the TCP over **cellular**, where the hotspot's gateway IP is unreachable,
so `NEHotspotConfiguration.apply` succeeds yet `connect()` fails or hangs. Join-OK ≠ traffic-on-that-Wi-Fi.

**APIs/flags:** `NWParameters(tls: nil, tcp: NWProtocolTCP.Options())`,
`params.requiredInterfaceType = .wifi`, `params.prohibitedInterfaceTypes = [.cellular]`,
optionally `params.preferNoProxies = true`.

**Steps:** build `NWParameters` as above; pass `using: params` to `NWConnection`. In `ClipSendView.send()`
(lines 43-48 vs 57-70) the two `catch` blocks already separate **join failure** from **connect/send
failure** — tighten the copy so the connect-failure message reads "Joined Wi-Fi but couldn't reach
<host>:<port>" so a route problem is distinguishable from a join problem on-screen.

**Edge cases:** the hotspot interface must classify as `.wifi` (it does for an `NEHotspotConfiguration`
join); if a future build also needs the local link, do NOT set `requiredInterfaceType` on a loopback path.

**Verify:** CI compile; on-device this is closed by §6 step (e).

### 3. Receiver ACK before declaring "Done"
**What's wrong (verified, FileSender.swift:36-39):** `finish()` sends the 0-length DONE frame then
immediately `conn.cancel()`. `send(completion: .contentProcessed)` only means "handed to the TCP stack,"
not "peer received/accepted." A wrong `code` or a receiver write error is silently reported as success.

**APIs/flags:** `NWConnection.receive(minimumIncompleteLength:maximumLength:completion:)`.

**Steps:**
1. Add a `receiveFrame() async throws -> Data` helper: read exactly 4 bytes (length prefix, big-endian),
   then read exactly `len` bytes (loop `receive` until satisfied — TCP can short-read).
2. In `finish()`: send DONE, then `let reply = try await receiveFrame()`; interpret `OK` → success,
   `ERR:<reason>` → throw a descriptive error; only then `conn.cancel()`.
3. Gives the wrong-`code` rejection path: receiver that rejects HELLO closes or replies `ERR:code` →
   surfaced instead of a false "Done."

**Edge cases:** peer closes connection instead of replying (`receive` returns `isComplete`/nil) → treat as
failure with "connection closed before acknowledgement"; partial length prefix; reply larger than a small
cap (bound the read to e.g. 256 B for the ACK).

**Verify:** Python reference receiver (item 9) sends `OK`/`ERR`; CI compile.

### 4. Stream photos one at a time (kill the jetsam risk)
**What's wrong (verified, ClipSendView.swift:50-55):** `var files: [Data] = []` loads **every** picked
item into memory before the send loop. A handful of HEIC/large images or a video → memory ceiling → jetsam
kills the clip (clips have a tighter footprint than full apps).

**APIs/flags:** `PhotosPickerItem.loadTransferable(type: Data.self)`; Swift ARC scoping (no `autoreleasepool`
needed — just don't retain across iterations).

**Steps:** delete the pre-load loop (51-55). In the send loop, per item: `guard let data = try await
item.loadTransferable(type: Data.self) else { skip/count }`; build+send the META frame (item 5); send the
DATA frame; update `progress`/`status`; let `data` fall out of scope before the next iteration so peak
memory ≈ one photo.

**Edge cases:** `loadTransferable` returns nil (unsupported/iCloud-not-downloaded) → increment a
`skipped` counter, continue, report "sent X, skipped Y"; a giant video still spikes for one item (item 18's
chunked framing removes even that); empty selection guard stays.

**Verify:** CI compile; reasoning on peak-memory; on-device Instruments (Allocations) at §6 time.

### 5. Per-file metadata frame + `docs/PROTOCOL.md` v0
**What's wrong:** the wire (FileSender header comment lines 4-7) is HELLO → raw photo frames → DONE. There
is **no name/mime/size**, so Android cannot `MediaStore`-insert with a correct display name / MIME. Framing
has no room to add it later without a version break — define it now.

**Wire format v0 (position-based, no type byte):** every frame is `[4-byte BE length][body]`.
- Frame 1 — **HELLO**: body = ASCII `"HI:" + code` (unchanged, FileSender.swift:31).
- Then, per file, **two** frames: **META** = UTF-8 JSON `{"name":<string>,"mime":<string>,"size":<int>}`,
  immediately followed by **DATA** = exactly `size` raw bytes.
- **DONE**: a 0-length frame **where a META frame would begin** (position disambiguates it from a
  0-length DATA — a real DATA always follows a META that declared its size).
- **ACK** (item 3): receiver → sender, one frame, body `OK` or `ERR:<reason>`.

**Deriving the metadata from `PhotosPickerItem`:** MIME + extension via
`item.supportedContentTypes.first` → `UTType` → `.preferredMIMEType` and `.preferredFilenameExtension`.
`PhotosPickerItem` does not reliably expose the original filename → synthesize
`IMG_<index+1>.<ext>` (or use `item.itemIdentifier` if present). `size` = `data.count`.

**Steps:** write `docs/PROTOCOL.md` v0 with the frame table above and a worked byte example; add a
`sendMeta(name:mime:size:)` that JSON-encodes and frames; call META-then-DATA in the item-4 loop.

**Edge cases:** UTF-8 name normalization; unknown UTType → `application/octet-stream` + `.bin`; note in
PROTOCOL.md that v1 (item 18) switches to an explicit 1-byte type tag + chunked DATA.

**Verify:** the Python receiver (item 9) parses META JSON + reads exactly `size` bytes; round-trip a file.

### 6. Stuck "Opening…" timeout + parse-failure diagnostics
**What's wrong (verified, ClipApp.swift:19-24, WaitingView 28-35):** if no invocation arrives,
`WaitingView` shows "Opening…" forever; and when an activity **does** arrive but `Invocation(url:)`
returns nil (URL missing a required param), ClipApp.swift:20-22 silently drops it — indistinguishable
on-screen from "no activity."

**Steps:**
1. Add `@State private var diag: String?` and `@State private var sawActivity = false` to `ClipApp`.
2. In `onContinueUserActivity` (and the item-7 `onOpenURL`): set `sawActivity = true`; if
   `Invocation(url:)` succeeds set `invocation`; else set `diag = "Invocation URL missing/!bad params:
   \(url.absoluteString)"` (parse-failure path, now distinct).
3. In `WaitingView.onAppear` start a ~5 s timer; on fire, if `invocation == nil`: show
   `diag ?? "No invocation received — check the Local Experience URL prefix (Settings ▸ Developer)"`.
4. **Observability caveat (honest):** a clip on the Android hotspot has **no internet**, so the imelog
   auto-upload bridge can't reach the box during the transfer. This one diagnostic is **on-screen only**;
   the user reads it off the phone. (All other logging that fires while the phone still has internet —
   e.g. before the hotspot join — can and should use the imelog bridge.)

**Edge cases:** activity arrives after the timeout (late universal-link delivery) → the `invocation`
setter still swaps the view in; distinguish "Safari opened instead of the card" (clip never launches at
all → nothing to show) from "clip launched, no params."

**Verify:** local-experience test at §6 with a deliberately malformed URL (drop `&code=`) → expect the
parse-failure copy, not "Opening…".

### 7. Small same-pass fixes
- **`onOpenURL` as well as `onContinueUserActivity`** (ClipApp.swift:19): add
  `.onOpenURL { if let inv = Invocation(url: $0) { invocation = inv } else { diag = … } }` so a direct
  URL open (not only a browsing-web activity) also routes.
- **Remove the force-unwrap** (FileSender.swift:16): `NWEndpoint.Port(rawValue: port)!` traps if `port == 0`.
  Make `init?` failable or guard `port != 0`; `Invocation` already parses `UInt16(portS)` so also reject 0
  there (Invocation.swift:19).
- **Images-only, stated in UI** (ClipSendView PhotosPicker uses `matching: .images`): add a caption
  "Photos only for now" so the spike scope is explicit.

---

## Phase 1 — Kill "Mac-build-UNVERIFIED" for free + reference receiver `[on-box]`

### 8. GitHub Actions macOS-runner CI
**Goal:** compile the 5 Swift files with no account/device/signing → green badge replaces
"Mac-build-UNVERIFIED" (which appears in every source header + the journal).

**File:** `.github/workflows/ios-build.yml`.
```yaml
name: iOS build
on: [push, pull_request]
jobs:
  build:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - run: brew install xcodegen
      - working-directory: ios
        run: xcodegen
      - working-directory: ios
        run: >
          xcodebuild build
          -project ClipDrop.xcodeproj -scheme ClipDropClip
          -destination 'generic/platform=iOS'
          CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```
**Edge cases:** `macos-14` ships Xcode 15/16 — pin with `xcode-select` / `maxim-lobanov/setup-xcode` if a
specific toolchain matters; entitlements (`HotspotConfiguration`, `associated-domains`,
`parent-application-identifiers`) are **not** validated at compile with signing off, so this stays green
even before item 10/11 — but do item 10 first so a later `-allowProvisioningUpdates` build is possible.
`generic/platform=iOS` avoids needing a simulator runtime.

**Verify:** push branch, open Actions, confirm the job is green; add the badge to README.

### 9. Python ~60-line reference receiver (executable spec)
**File:** `tools/reference_receiver.py`. Implements PROTOCOL.md v0: bind `host:port`, `accept`, read
framed messages (`recvall(4)` → length → `recvall(len)`), assert first frame is `HI:<code>` and equals the
expected code (else reply `ERR:code`, close), then loop META(JSON)→DATA(size bytes) writing each to an
output dir, stop on the 0-length DONE, reply `OK`.

**Steps:** implement `recvall(n)` (loop until n bytes or EOF); JSON-parse META; `f.write(recvall(size))`;
final ACK. It is the §6 test listener (better than `nc` — it does framing + code-check + ACK) and the
contract the future Android receiver (item 20) is tested against.

**Edge cases:** short reads (TCP), oversized `size` (cap/validate), client disconnect mid-DATA,
wrong code, IPv4 vs IPv6 bind.

**Verify (on-box, legitimate — protocol/backend only, NOT UI):** write a tiny `tools/reference_client.py`
that speaks the same frames and loop it against the receiver over `127.0.0.1` → prove HELLO+META+DATA+DONE+ACK
round-trips and files land byte-identical. This proves the **protocol**, not the iPhone UI.

### 10. Spike entitlement fix (so auto-signing can succeed on a Mac)
**What's wrong (verified, project.yml:14-24 + AppClip.entitlements):** the spike target is
`type: application` (a plain app), but `AppClip.entitlements` declares
`com.apple.developer.parent-application-identifiers`, `application-groups`, and `appclips:` associated
domains — all of which require a **registered parent app / group / domain**. A standalone spike can't be
granted them → `-allowProvisioningUpdates` auto-signing fails.

**Steps:**
1. Add `ios/AppClip/AppClipSpike.entitlements` containing **only**
   `com.apple.developer.networking.HotspotConfiguration = true`. (Local-experience testing needs neither
   the `appclips:` associated-domain nor the parent-app id nor the app-group — the card is registered by
   **bundle id + URL prefix** in Settings ▸ Developer, not via AASA.)
2. Point the spike target at it: in `project.yml`, `ClipDropClip.entitlements.path:
   AppClip/AppClipSpike.entitlements`.
3. Keep the full `AppClip.entitlements` for the production clip target created in item 11.

**Edge cases:** if you want to test the *real* AASA path on the spike you'd need the domain+entitlement —
out of scope for the spike; local experience is the intended spike path (MAKE_OR_BREAK §1, §6).

**Verify:** on a Mac, `xcodebuild -allowProvisioningUpdates` produces a signed spike; on-box, CI still green.

---

## Phase 2 — Make it a REAL App Clip `[Mac]` (config; verify on Mac)

### 11. Add a parent app target; flip the clip to app-clip type  **(#1 structural gap)**
**What's wrong (verified, project.yml:14-16 + comment lines 1-3):** `ClipDropClip` is
`type: application` — a plain app, not a clip. A shippable App Clip must be `application.on-demand-install-capable`
**embedded in a parent app** via the "Embed App Clips" copy phase.

**Steps (XcodeGen `project.yml`):**
1. Add parent target `ClipDrop` (`type: application`, its own `Sources/`, `Info.plist`, and
   `ClipDrop.entitlements` with `associated-domains = [applinks:<domain>]` + the app-group).
2. Change the clip target to `type: application.on-demand-install-capable`; keep `sources: [AppClip]`,
   full `AppClip.entitlements`.
3. Embed: give the parent `dependencies: [{ target: ClipDropClip, embed: true }]` so XcodeGen emits the
   App Clip embed build phase (clip lands in `<App>.app/AppClips/`).
4. Parent app can be near-empty (one SwiftUI view) — it is also the future **receive-phase host** (item 21).

**Edge cases:** clip bundle id must be `<parent>.Clip` (prefix rule enforced by Apple);
`CFBundleVersion`/`ShortVersionString` must match between parent and clip; the clip's Info.plist keeps its
`NSAppClip` dict (Info.plist:15-19).

**Verify:** Xcode shows the clip nested under the app; `xcodebuild -scheme ClipDrop build` embeds it; the
`.app` contains `AppClips/ClipDropClip.app`.

### 12. Replace ALL placeholders in one pass
**Every placeholder location (verified this session):**
| File:line | Placeholder | Replace with |
|---|---|---|
| project.yml:6 | `bundleIdPrefix: com.example.clipdrop` | `com.<domain>.clipdrop` |
| project.yml:11 | `DEVELOPMENT_TEAM: TEAMID` | your 10-char Team ID |
| project.yml:24 | `PRODUCT_BUNDLE_IDENTIFIER: com.example.clipdrop.Clip` | `com.<domain>.clipdrop.Clip` |
| AppClip.entitlements:8 | `$(AppIdentifierPrefix)com.example.clipdrop` | `$(AppIdentifierPrefix)com.<domain>.clipdrop` |
| AppClip.entitlements:17 | `appclips:example.com` | `appclips:<domain>` |
| AppClip.entitlements:23 | `group.com.example.clipdrop` | `group.com.<domain>.clipdrop` |
| aasa:5 | `TEAMID.com.example.clipdrop` | `<TeamID>.com.<domain>.clipdrop` |
| aasa:8 | `TEAMID.com.example.clipdrop.Clip` | `<TeamID>.com.<domain>.clipdrop.Clip` |
| build-on-mac.sh:22-24 | `example.com` / URL prefix | real `<domain>` |

**Steps:** one scripted `sed` pass over the four files + AASA + build script with a fixed
`TEAMID`/`<domain>` substitution table; then `grep -rn 'example\.com\|TEAMID' ios aasa` must return **empty**
(that grep is the verification, same command). The Invocation URL param names (`ssid/pass/host/port/code/name`,
Invocation.swift:18-20) stay — they're the protocol, not placeholders.

**Verify:** the grep returns nothing; XcodeGen regenerates; a signed build resolves the App Group + associated domain.

### 13. Measure clip size ≤ limit from the real thinning report
**Constraint (MAKE_OR_BREAK §2):** clip ≤ **15 MB** uncompressed thinned (100 MB only if digital-invocation-only).
Our clip links only system frameworks (SwiftUI, PhotosUI, Network, NetworkExtension) → expected tiny, but
**measure, don't assume**.

**Steps:** archive the parent+clip (`xcodebuild archive`), `-exportArchive` with an export options plist
setting `<key>thinning</key><string><thin-for-all-variants></string>`, then read **`App Thinning Size
Report.txt`** in the export dir — record the clip's thinned size. (Xcode Organizer shows the same number.)

**Edge cases:** asset catalogs / a bundled QR image count; if a future dep pushes it over, the 100 MB tier
requires the invocation be digital-only (no physical NFC/QR card) — a product tradeoff to flag.

**Verify:** the report number is < 15 MB.

---

## Phase 3 — Provisioning + the §6 device test = GO/NO-GO `[user]` `[device]`

### 14. Provisioning prerequisites (user)
- **Apple Developer Program** membership.
- **Mac + Xcode** (a cloud Mac is fine for *building*; a **physical Mac + iPhone** is required for the §6
  device test — a hotspot join can't be exercised in the Simulator).
- **App IDs:** parent `com.<domain>.clipdrop` with **Associated Domains** + **App Groups** enabled; clip
  `com.<domain>.clipdrop.Clip` with **App Clip**, **Associated Domains**, and **Hotspot Configuration**
  capabilities enabled.
- **App Group** `group.com.<domain>.clipdrop` created and assigned to both.
- Automatic signing via `-allowProvisioningUpdates`.

**Verify:** Xcode "Signing & Capabilities" shows both profiles resolved with the three clip capabilities.

### 15. Run §6 a–e (the make-or-break) `[device]`
Order (MAKE_OR_BREAK §6): build+install the clip to the iPhone via Xcode; on Android start a
LocalOnlyHotspot + the item-9 reference listener, note ssid/pass/gateway-IP/port; Settings ▸ Developer ▸
**Local Experience** register URL prefix `https://<domain>/s` → the clip; make a QR of
`https://<domain>/s?ssid=…&pass=…&host=…&port=…&code=…&name=Pixel`; scan with Camera.
**PROVE:** (a) App Clip **card** appears (not Safari); (b) Open launches the clip with the params;
(c) PhotosPicker returns photos; (d) `NEHotspotConfiguration` **joins** the Android hotspot;
(e) `NWConnection` connects and the length-prefixed HELLO/META/DATA frames arrive intact + `OK` ACK.

**Make-or-break unknown to watch (d):** newer Android `LocalOnlyHotspot` may advertise **WPA3/SAE** or
**OWE transition mode**; `NEHotspotConfiguration(ssid:passphrase:isWEP:false)` is WPA2-PSK. If the join
fails here, that's R2 — force the Android hotspot to WPA2-PSK (item 20) or evaluate fallbacks (item 16).

**Verify:** all of a–e observed on the real phones; capture on-screen status + the receiver's written files.

### 16. Decision gate
Green (a–e) → Phase 4. If (d) or (e) is red → evaluate fallbacks **before any Android build**: QR →
web-upload (phone hosts a tiny HTTPS upload page the iPhone opens in Safari — no clip hotspot needed), or
require the full app (no App Clip magic). Record the decision in the journal.

---

## Phase 4 — Harden to a product (post-green only) `[Mac]`

### 17. Real domain + AASA
**Steps:** host `apple-app-site-association` at `https://<domain>/.well-known/apple-app-site-association`,
served as `application/json`, **no redirect**, valid TLS. Use the item-12 real
`<TeamID>.com.<domain>.clipdrop` (applinks) + `<TeamID>.com.<domain>.clipdrop.Clip` (appclips), components
path `/s`. Re-verify the card fires from a **real** universal link and from an **NFC tag** (NDEF URI record
holding the same `https://<domain>/s?…` URL).

**Edge cases:** Apple's CDN caches AASA — allow propagation; validate with `swcutil dl -d <domain>` /
`swcutil verify` on the Mac; the `appclips` key format (`TEAMID.bundleID`, no `applinks:` prefix) is
separately failable from `applinks`; NFC needs the tag URL to match the registered prefix exactly.

**Verify:** `swcutil` shows the domain approved; a fresh scan produces the card via the live link, not Safari.

### 18. Protocol v1 (TLS-PSK + chunked streaming)
**Steps:** derive a PSK from `code` (HKDF-SHA256(code) → key + a fixed PSK identity); build
`NWProtocolTLS.Options`, call `sec_protocol_options_add_pre_shared_key(opts, keyDispatchData, identityData)`;
pass via `NWParameters(tls: tlsOpts, tcp: tcpOpts)` (composes with item 2's interface pinning). Add a
protocol **version** byte to HELLO; switch META/DATA to an explicit **1-byte type tag** + **chunked DATA**
frames (removes the per-photo memory ceiling from item 4 entirely and gives resume a foothold); add
receiver **accept/decline** before bytes flow and explicit **completion + failure** ACKs.

**Android side (item 20 must match):** BoringSSL/Conscrypt PSK cipher suite
`TLS_PSK_WITH_AES_128_GCM_SHA256` with the same HKDF derivation.

**Edge cases:** PSK identity/cipher-suite mismatch = handshake failure (test against a PSK-enabled
receiver first); version negotiation for forward compat; chunk size vs throughput.

**Verify:** a PSK-enabled reference receiver completes the handshake and round-trips; wrong `code` → PSK
handshake fails cleanly.

### 19. Product UX
**Steps:** per-file progress + **cancel/retry** (wire `NWConnection.cancel()` + a re-send path);
`UIApplication.shared.isIdleTimerDisabled = true` for the duration of `send()` (prevents auto-lock killing
the foreground-only transfer — R3), reset in `defer`; post-send **`SKOverlay`**
(`SKOverlay.AppClipConfiguration`) promoting the full app; human error copy; App Clip **card** assets —
header image 1800×1200, action verb limited to **View/Open/Play**, App Store link is unremovable
(MAKE_OR_BREAK §2).

**Edge cases:** lock still possible if the user manually locks — small batches + resume (item 18) are the
real mitigation; `SKOverlay` only shown after a successful send.

**Verify:** on-device: screen stays awake through a multi-photo send; overlay appears; cancel aborts cleanly.

---

## Phase 5 — Android receiver (on-box, AFTER send is green) `[on-box]`

### 20. Android LocalOnlyHotspot receiver
**Steps:** a foreground `Service` calling `WifiManager.startLocalOnlyHotspot()` →
`reservation.softApConfiguration` gives `ssid`/`passphrase`; open a `ServerSocket` on `port`; pick a random
`code`; compute `host` = the hotspot **gateway IP** (typically `192.168.x.1`, read from the AP interface).
Emit `{ssid,pass,host,port,code,name}` as the `https://<domain>/s?…` URL via a **QR** (ZXing) and/or **NFC**
(NDEF tag / HCE). Implement PROTOCOL.md (v0 then v1): read frames, verify `code` (reply `ERR:code` on
mismatch), META→DATA, **MediaStore** insert (`MediaStore.Images.Media` / `Downloads`) using META
name/mime, reply `OK`.

**Edge cases (R2):** pin the hotspot to **WPA2-PSK** so the iPhone `NEHotspotConfiguration` join
(WPA2) succeeds — do not let the OEM default to WPA3/OWE transition; MediaStore scoped-storage on
API 29+; foreground-service type `connectedDevice`/`dataSync` + notification; restore the phone's Wi-Fi on
teardown.

**Verify:** run the Android receiver against the **same** item-9 Python *client* framing to prove
compatibility on-box before any iPhone is involved; then the real iPhone→Android transfer.

---

## Phase 6 — Receive-to-iPhone (parked) `[Mac]`
### 21. Clip → App Group → full app
**Verified (MAKE_OR_BREAK §2, §7):** a clip **cannot** persist to Photos (PhotoKit "no runtime") or Files
→ the durable inbound path is clip → **App Group container** (`group.com.<domain>.clipdrop`, already staged
in AppClip.entitlements:21-24) → **full app**. Re-research the user-recalled "save workaround" when building
receive (`UIActivityViewController`/share-sheet from a clip is the first candidate to test). **Does not
affect send** — do not block the make-or-break on it.

---

## Cross-item findings surfaced while reading the real source
- **Item 1's flag needs cross-queue synchronization**, not a bare `Bool` — the connect timeout fires off
  the connection queue. Easy to get subtly wrong.
- **Protocol framing (item 5) is chosen position-based for v0** (META-then-DATA, 0-length-at-META = DONE)
  to avoid a type byte now; item 18 adds an explicit type tag. PROTOCOL.md must state this so the Android
  side (item 20) parses v0 correctly.
- **Items 1–5, 7 are all in files already read** (`FileSender.swift`, `ClipSendView.swift`, `ClipApp.swift`,
  `Invocation.swift`) — they can be written in one Phase-0 pass and land together in CI (item 8).
- **Local-experience testing needs NO AASA/domain/app-group/parent-id** — that's why item 10's stripped
  spike entitlements (HotspotConfiguration only) is the correct spike path and unblocks a Mac build before
  the domain exists.
```

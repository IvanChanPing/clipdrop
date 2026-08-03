# ClipDrop — per-item implementation plans for IOS_CHECKLIST.md (2026-08-01)

Grounded in a full read of the current spike source this session. Verification honesty: on this Linux
box nothing Network-framework-based can *run* (Apple-only framework); "verify" for Phase 0 items =
compiles in Phase-1 CI + logic exercised by the Python reference receiver semantics + the §6 device
test. Chat copy of this plan delivered 2026-08-01.

---

## Phase 0 — harden the spike source

### 1. FileSender.connect() double-resume guard
**Files:** `ios/AppClip/FileSender.swift:20-32`.
**Change:**
- Add a stored serial queue `private let queue = DispatchQueue(label: "clipdrop.sender")` and use it
  in `conn.start(queue:)` instead of `.global(qos:)`. One serial queue = stateUpdateHandler, timeout
  block, and cancel delivery are mutually serialized → the one-shot flag needs no lock.
- Rewrite `connect(timeout: TimeInterval = 20)`:
  - `final class Once { var done = false }` captured by the handler.
  - `.ready` → `once.done = true; cont.resume()`.
  - `.failed(let e)` → one-shot `cont.resume(throwing: e)`.
  - `.waiting(let e)` → **do not resume**; `NSLog` it and keep waiting (this is the
    post-hotspot-join settle: `.preparing → .waiting(noRouteToHost) → .ready`).
  - `.cancelled` → one-shot `cont.resume(throwing:)` a timeout error.
  - After `conn.start`, `queue.asyncAfter(.now()+timeout) { if !once.done { conn.cancel() } }` —
    cancel delivers `.cancelled` on the same serial queue → the timeout path reuses the one-shot.
  - Set `conn.stateUpdateHandler = nil` after resuming (drop the continuation capture).
**Edge cases:** `.waiting` forever (timeout fires); `.failed` arriving after `.ready` (guard drops it);
double `.waiting`; cancel racing ready (serial queue prevents).
**Verify:** compiles in CI (item 8); runtime path exercised by §6(e) — including the deliberate
"start connect ~2s before the listener is up" variant against the Python receiver on a Mac.

### 2. Route-pin to Wi-Fi
**Files:** `FileSender.swift:13-18` (init), `ClipSendView.swift:56-70` (status strings).
**Change:** in `init`, build `let params = NWParameters.tcp; params.requiredInterfaceType = .wifi;
params.prohibitedInterfaceTypes = [.cellular]` and pass `using: params`. In `ClipSendView.send()`,
the two failure domains are already separate `catch` blocks — make the copy explicit:
"Joined Wi-Fi but couldn't reach \(host):\(port)" vs "Wi-Fi join failed". With the pin, a
cellular-preferred route becomes a `.waiting` (handled by item 1's timeout) instead of a silent
wrong-interface connect.
**Edge cases:** hotspot subnet is IPv4-only (host is an IPv4 literal from the URL — fine);
Wi-Fi Assist can't bypass the pin; if the iPhone drops the hotspot mid-send the pinned connection
fails fast instead of migrating to cellular.
**Verify:** CI compile; §6(e) with cellular ON is the proving run (traffic must still arrive).

### 3. Receiver ACK before "Done"
**Files:** `FileSender.swift` (new receive path), `ClipSendView.swift:66-67`, `docs/PROTOCOL.md`.
**Change:**
- Add `private func receiveExact(_ n: Int) async throws -> Data` looping
  `conn.receive(minimumIncompleteLength: n, maximumLength: n)` until n bytes or error.
- Add `func awaitReply(timeout: TimeInterval = 30) async throws`: read 4-byte BE length, then
  payload; `"OK"` → return; `"ERR:<reason>"` → throw `SendError.rejected(reason)`; anything else →
  `SendError.protocolViolation`. Wrap in a timeout task that `conn.cancel()`s.
- `finish()` becomes: send 0-length DONE → `try await awaitReply()` → `conn.cancel()`.
- ALSO: read the reply to HELLO (receiver replies `OK` for good code, `ERR:code` for bad) **before**
  streaming any file bytes — this is the wrong-`code` rejection path with zero wasted transfer.
**Edge cases:** receiver closes without reply (receive returns error → surfaced, not "Done");
partial 4-byte header split across TCP segments (receiveExact loops); reply timeout.
**Verify:** Python reference receiver (item 9) implements both OK and ERR paths; §6(e).

### 4. Stream photos one at a time (kill `var files: [Data]`)
**Files:** `ClipSendView.swift:40-71`.
**Design decision (foresight):** loading inside the send loop happens *after* the hotspot join, and
the hotspot has **no internet** — iCloud-offloaded originals would fail `loadTransferable` there.
So: **two-phase**:
1. **Stage (before join, internet available):** for each `PhotosPickerItem`, `loadTransferable(type:
   Data.self)` and immediately write to `FileManager.default.temporaryDirectory` (unique filename);
   keep only `[(url: URL, size: Int64, ext, mime)]` — never all bytes in RAM. Status: "Preparing
   i/N…". A failed item is skipped and counted ("2 couldn't be loaded").
2. **Stream (after join+connect):** per file, open `FileHandle`, send META (item 5), then read+send
   64 KB chunks until EOF, releasing each chunk. Progress = bytesSent/totalBytes across all files.
3. `defer` cleanup: delete temp files; keep `HotspotJoiner.remove` defer as-is.
**Edge cases:** zero successfully staged items → abort before joining the hotspot at all; disk-full
on stage (surface error); duplicate selection.
**Verify:** CI compile; on-device memory check in §6 by sending 20+ large HEICs (no jetsam).

### 5. Per-file metadata frame + PROTOCOL.md v0
**Files:** new `docs/PROTOCOL.md`; `FileSender.swift`; `ClipSendView.swift`.
**PROTOCOL.md v0 (the shared contract — write it FIRST, then make Swift + Python match it):**
- Transport: TCP. Every message is a frame: `[4-byte big-endian length][payload]`.
- `HELLO` = first frame, ascii `HI:<code>`. Receiver replies frame `OK` or `ERR:code` + close.
- Per file: `META` frame = UTF-8 JSON
  `{"v":0,"name":"IMG_0001.heic","mime":"image/heic","size":123456,"index":0,"count":3}`,
  then one or more `DATA` frames (chunks, ≤1 MB each) whose concatenated length == `size`.
  Receiver knows DATA-vs-META by position: after META it consumes exactly `size` bytes of DATA
  frames, then expects the next META or DONE.
- `DONE` = 0-length frame. Receiver replies `OK` (all files persisted) or `ERR:<reason>`.
- `name`/`mime`: `PhotosPickerItem.supportedContentTypes.first` →
  `preferredFilenameExtension`/`preferredMIMEType`, fallbacks `jpg`/`application/octet-stream`;
  names generated `IMG_%04d.<ext>` (PhotosPickerItem exposes no original filename without
  photo-library auth, which the clip avoids).
**Verify:** the Python receiver (item 9) is written strictly from PROTOCOL.md and MediaStore-style
saves the files with correct names/sizes; cross-check sha256 of sent vs received in the §6 run.

### 6. Stuck-"Opening…" timeout + diagnostics
**Files:** `ClipApp.swift` (`WaitingView` + state), `Invocation.swift`.
**Change:**
- Replace `@State private var invocation: Invocation?` with
  `enum LaunchState { case waiting, launched(Invocation), noActivity, parseFailed(String) }`.
- `WaitingView` gets `.task { try? await Task.sleep(for: .seconds(5)); if still .waiting →
  .noActivity }` → copy: "No invocation received — check the Local Experience URL prefix matches
  the QR exactly (https://\<domain\>/s)."
- In both activity handlers: if URL arrives but `Invocation(url:)` is nil → `.parseFailed(desc)`
  showing the received URL **with `pass` redacted** and which key was missing (make `Invocation.init`
  return a typed error or log the first missing key instead of bare nil).
- **Diagnostics auto-upload:** buffer all NSLog-level breadcrumbs in a small in-memory `DiagLog`
  array; on send completion/failure AND after `HotspotJoiner.remove` (internet restored), POST the
  buffer to `https://204-168-163-118.sslip.io/imelog/clipdrop-send` (fire-and-forget, bounded,
  URLSession — allowed in a clip). While ON the hotspot nothing can upload — flush points are
  pre-join failures and post-remove. Xcode console remains the live view during §6.
**Verify:** §6(a/b): scan a QR with a wrong prefix → noActivity copy; QR missing `code` param →
parseFailed copy; then `curl imelog/` on the box shows the uploaded breadcrumbs.

### 7. Small pass: onOpenURL, force-unwrap, images-only copy
**Files:** `ClipApp.swift:19-23`, `FileSender.swift:16`, `ClipSendView.swift`.
- Add `.onOpenURL { url in handle(url) }` alongside `.onContinueUserActivity` (shared `handle(_:)`).
- `FileSender.init`: `port: NWEndpoint.Port(integerLiteral: port)` (non-optional for UInt16) —
  removes the `!`.
- `ClipSendView`: keep `matching: .images`; add caption "Photos only (videos come later)".
**Verify:** CI compile; §6(b) via both invocation routes.

---

## Phase 1 — CI + reference receiver + spike entitlements

### 8. GitHub Actions macOS build CI
**Files:** new `.github/workflows/ios-build.yml`.
**Precondition:** repo must exist on GitHub (push needs explicit user approval + git-push-proxy).
**Workflow:** `runs-on: macos-15`; steps: checkout → `brew install xcodegen` →
`cd ios && xcodegen generate` → `xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip
-destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
DEVELOPMENT_TEAM=""`. Scheme name == target name (xcodegen default). Trigger: push + PR on paths
`ios/**`. README badge replaces "Mac-build-UNVERIFIED" comments (scrub those per the
no-hedging-in-public-repos rule).
**Edge cases:** Xcode version on the runner vs iOS 16 deployment target (fine); entitlements are
inert with signing off; after item 11 lands, build the **parent** scheme so the clip embed phase
compiles too.
**Verify:** green run on GitHub; then delete the "Mac-build-UNVERIFIED" markers in the same commit.

### 9. Python reference receiver
**Files:** new `tools/reference_receiver.py` (+ `tools/reference_sender.py` test client).
**Receiver:** argparse `--port --code --out DIR [--reject-code] [--fail-save]`; stdlib `socket`;
`recv_exact(n)` loop; parse frames per PROTOCOL.md v0: HELLO → compare code → reply OK/ERR:code;
loop META(JSON) → consume exactly `size` bytes of DATA frames → write `out/<sanitized name>`
(strip path separators, dedupe with `(1)` suffix); DONE → reply OK; log every frame to stdout.
**Sender (test client):** same framing, sends 2 generated files; asserts OK replies.
**Verify ON-BOX (same command):** run receiver in background → run sender → diff sha256 of sent vs
received files → run again with `--reject-code` and assert the sender gets `ERR:code`. This is the
executable spec the Android receiver (item 20) is later tested against.

### 10. Spike entitlement fix
**Files:** new `ios/AppClip/AppClipSpike.entitlements`; `ios/project.yml:20-21`.
**Change:** `AppClipSpike.entitlements` contains ONLY
`com.apple.developer.networking.HotspotConfiguration = true`. A standalone (non-embedded) target
cannot be granted `parent-application-identifiers`, and associated-domains/app-groups aren't needed
for the Local-Experience spike. Point the spike target's `entitlements.path` at the Spike variant;
`AppClip.entitlements` (full set) moves to the real clip target in item 11.
**Verify:** on the Mac, `xcodebuild … -allowProvisioningUpdates` auto-signs without the
"provisioning profile doesn't include entitlement" failure; CI stays green.

---

## Phase 2 — real App Clip structure `[Mac]`

### 11. Parent app target + real clip type
**Files:** `ios/project.yml`; new `ios/Parent/{ParentApp.swift, Info.plist, Parent.entitlements}`.
**Change:**
- New target `ClipDrop`: `type: application`, sources `[Parent]`, bundle id
  `com.example.clipdrop`, near-empty SwiftUI app ("Install ClipDrop to receive files" placeholder —
  future receive-phase host). Parent entitlements: associated domains
  `applinks:<domain>` + the app group.
- Flip `ClipDropClip` to `type: application.on-demand-install-capable`; entitlements back to the
  full `AppClip.entitlements`; bundle id must be parent + `.Clip`.
- Embed: on the parent target, `dependencies: [{target: ClipDropClip, embed: true}]` — xcodegen
  places an app-clip-type dependency into the `AppClips/` embed phase for on-demand-install targets
  (confirm in generated pbxproj on the Mac: `PBXCopyFilesBuildPhase` dst `$(CONTENTS_FOLDER_PATH)/AppClips`).
- Clip `Info.plist` keeps the `NSAppClip` dict; parent plist doesn't get one.
**Verify:** `xcodebuild -scheme ClipDrop … build` on Mac/CI; `ClipDrop.app/AppClips/ClipDropClip.app`
exists in products; Xcode "Embedded App Clips" section shows the clip.

### 12. Replace all placeholders in one pass
**Files:** `ios/project.yml` (TEAMID, `bundleIdPrefix`, PRODUCT_BUNDLE_IDENTIFIER),
`AppClip.entitlements` (parent id :8, `appclips:example.com` :17, `group.com.example.clipdrop` :23),
`aasa/apple-app-site-association` (TEAMID + both ids), `build-on-mac.sh` (example URLs/bundle id),
parent target files from item 11.
**How:** one `ios/configure.sh <TEAMID> <bundle-prefix> <domain>` doing the seds **with read-back
greps in the same run** (self-verifying), refusing to run twice (greps for leftover `example.com`
/`TEAMID` first, exits telling you what's already set).
**Edge cases:** app-group id must match the portal exactly; `appclips:` (no `https://`) format in
entitlements; AASA appIDs are `TEAMID.bundleid` (prefix = team id for normal accounts).
**Verify:** `grep -rn 'example.com\|TEAMID\|com.example' ios/ aasa/` returns nothing.

### 13. Measure clip size from the thinning report
**Steps (Mac):** `xcodebuild archive -scheme ClipDrop …` → `xcodebuild -exportArchive` with
`ExportOptions.plist` containing `thinning: <thin-for-all-variants>` → read
`App Thinning Size Report.txt` in the export dir; the clip's uncompressed variant size must be
≤ 15 MB (≤ 100 MB only if digital-invocation-only — we use QR/NFC, so 15 MB budget applies; the
report is authoritative, don't eyeball the .app).
**Verify:** the report line for `ClipDropClip` — commit the number into docs/JOURNAL.md.

---

## Phase 3 — provisioning + device test `[user]` `[device]`

### 14. Accounts, App IDs, capabilities
**User steps, in order:** (1) Apple Developer Program enrollment; (2) Mac + Xcode (cloud Mac fine
for building; the §6 test needs the physical Mac↔iPhone cable/Wi-Fi debugging); (3) portal: explicit
App IDs `com.<x>.clipdrop` (capabilities: Associated Domains, App Groups) and
`com.<x>.clipdrop.Clip` (App Clip = parent association, Associated Domains, Hotspot Configuration,
App Groups); (4) create the app group id; (5) in Xcode, automatic signing with
`-allowProvisioningUpdates` generates profiles. Then run `ios/configure.sh` (item 12).
**Verify:** both targets sign; `codesign -d --entitlements - <app>` shows the granted entitlements.

### 15. Run §6 a–e
Follow MAKE_OR_BREAK.md §6 verbatim with these additions:
- Android listener for (e) = `tools/reference_receiver.py` in Termux (not `nc`) — it validates
  framing, code, META, ACK.
- Record per-step evidence: (a) screenshot of the card; (b) parseFailed/launched state on screen;
  (c) staged-file count; (d) Settings→Wi-Fi shows the LOHS SSID joined; (e) receiver stdout +
  sha256 diff. R2 watch: note the Android version and whether the LOHS came up WPA2 or
  WPA3/transition (visible in the receiver helper's SoftApConfiguration dump).
- Post-run: `curl https://204-168-163-118.sslip.io/imelog/` — the clip's DiagLog flush (item 6)
  gives me the on-box trace with zero user courier work.

### 16. Decision gate
Green = a–e all pass → proceed to Phase 4/5. If (d) fails (join): capture the exact
`NEHotspotConfigurationError`; evaluate forcing WPA2 on the Android LOHS side first (item 20 note)
before declaring the route dead. If (e) fails (connect): item 1/2 diagnostics distinguish
route-vs-listener. Fallbacks to evaluate BEFORE any Android build: (A) QR web-upload — Android runs
hotspot + HTTP server, iPhone joins Wi-Fi manually and uploads via Safari (no clip at all);
(B) full-app-required. Write the decision + evidence into docs/JOURNAL.md.

---

## Phase 4 — productization (post-green) `[Mac]`

### 17. Domain + AASA
- Host `aasa/apple-app-site-association` at `https://<domain>/.well-known/apple-app-site-association`:
  content-type `application/json`, HTTPS, no redirects, <128 KB.
- Tighten `applinks.details[0].components` from `/*` to `[{"/": "/s*"}]` so only the send path
  deep-links; `appclips.apps` unchanged.
- Apple fetches via its CDN — check propagation with
  `curl https://app-site-association.cdn-apple.com/a/v1/<domain>` (cache delay is a real,
  separately-failable step; don't debug the card until this returns the file).
- Register the production App Clip experience (App Store Connect → App Clip → advanced experience
  for the `/s` URL) — required for the card from a *real* link outside Local Experience.
- NFC: write the same URL as an NDEF URI record; test card-from-tag separately from QR.
**Verify:** fresh iPhone (no Local Experience registered) scans QR → card fires, not Safari.

### 18. Protocol v1 (TLS-PSK + versioning + resume hooks)
**Files:** `docs/PROTOCOL.md` (v1 section), `FileSender.swift`, receiver implementations.
- **PSK:** derive `psk = HKDF-SHA256(ikm: code, salt: "clipdrop-v1", info: ssid, 32 bytes)`
  (CryptoKit on iOS). iOS: `NWParameters(tls: tlsOpts, tcp: tcpOpts)`;
  `sec_protocol_options_add_pre_shared_key(sec, pskDispatchData, identityDispatchData)` +
  `sec_protocol_options_append_tls_ciphersuite(sec, tls_ciphersuite_t(rawValue:
  TLS_PSK_WITH_AES_128_GCM_SHA256)!)` and pin `min/max TLS 1.2` (Network-framework PSK is a TLS 1.2
  ciphersuite path — confirm the exact ciphersuite constant compiles on the Mac; this is the one
  API detail to re-verify in Xcode). Python reference: `ssl.SSLContext.set_psk_server_callback`
  (3.13+ stdlib). Android: conscrypt/BouncyCastle PSK — resolve when item 20 hardens.
- **Versioning:** HELLO becomes `CDP1:<code-proof>` where code never travels raw once TLS-PSK is on
  (the PSK handshake itself authenticates); keep `HI:` acceptance for v0 receivers during transition.
- **Frames added:** `OFFER` (file manifest) → receiver `ACCEPT`/`DECLINE` before any bytes;
  per-chunk `DATA` already in v0 → add running sha256 in META and per-file `FILE_OK` ACK (resume
  foothold: receiver can answer `HAVE:<index>:<bytes>` on reconnect).
**Verify:** Python v1 receiver first (stdlib PSK), loopback-test sender-vs-receiver logic in CI-run
pytest for the framing/HKDF (pure-python mirror), then §6-style device re-run.

### 19. UX pass
- `UIApplication.shared.isIdleTimerDisabled = true` while `sending` (reset in defer).
- Per-file rows: name, size, progress, per-file retry on failure; Cancel button → cancel the send
  `Task`, `conn.cancel()`, temp cleanup, hotspot remove.
- Post-success `SKOverlay(configuration: SKOverlayAppClipConfiguration(position: .bottom))` to
  offer the full app.
- Error copy table mapping: NEHotspot errors (invalid/userDenied/…), connect timeout, `ERR:code`,
  mid-transfer disconnect.
- Card assets in ASC when the advanced experience is registered (item 17): image, title, subtitle,
  action verb limited to Open/View/Play — confirm exact pixel/character limits in ASC at entry time.

---

## Phase 5 — Android receiver `[on-box]` (item 20)
Modules in `android/`: (1) foreground service: `WifiManager.startLocalOnlyHotspot` (permission:
NEARBY_WIFI_DEVICES on 13+/location before), read
`reservation.softApConfiguration` for ssid/passphrase, log the security type (R2 evidence), get the
gateway IP from the LOHS interface (`LinkProperties` of the ap interface / DhcpInfo fallback);
(2) `ServerSocket` on a fixed port implementing PROTOCOL.md exactly (code check → OK/ERR, META/DATA,
DONE→OK after MediaStore commit); (3) MediaStore save: `RELATIVE_PATH=Pictures/ClipDrop`,
`IS_PENDING=1` → write → clear pending; (4) QR render (ZXing) + NFC NDEF push of the invocation URL.
**Test on-box:** run the app's receiver class as a plain JVM unit where possible + drive it with
`tools/reference_sender.py`; byte-level parity with the Python receiver via sha256.

## Phase 6 — receive-to-iPhone (parked, item 21)
No build work. Single research task when picked up: verify whether `UIActivityViewController`
(share sheet → "Save Image") is invocable from a clip (HIG/entitlement docs + a device probe),
since PhotoKit-direct is verified blocked. Durable path stays clip → App Group container → full app.

## 2026-08-02 — Fix-list pass complete (VERIFY-PASS + PROTOCOL-PASS)
All 13 docs/FIX_LIST.md items satisfied. This turn closed the two failing ones:
- FIX-4: receiver now ENFORCES META index/count (integer non-bool, 0<=index<count<=MAX_FILES, index==files-received-so-far i.e. monotonic, count stable per session, DONE rejected unless exactly count files when count sent) + MAX_MIME=255 bound; PROTOCOL.md Limits/algorithm made normative (advisory sentence superseded).
- FIX-11: kept hmac.compare_digest AND added real brute-force guard — MAX_BAD_HELLOS=5, receiver stops listening after 5 bad-code HELLOs; documented in PROTOCOL.md Limits.
Also: dropped dead reject param from test harness (FIX-12 tail); added 2 test cases (META out-of-order index -> ERR, 5-bad-code lockout -> receiver exits). VERIFIED: python3 tools/verify_fixes.py -> VERIFY-PASS; python3 tools/test_protocol.py -> PROTOCOL-PASS (loopback protocol-level proof; no device UI involved).

> **Correction 2026-08-03:** The FIX-11 `MAX_BAD_HELLOS=5` lockout note above is superseded and must not be implemented. The frozen v0 contract is no global bad-code listener lockout: `docs/PROTOCOL.md:69-72` rejects it as a DoS vector, `tools/test_protocol.py:161-169` asserts a good code succeeds after five bad-code attempts, and `tools/reference_receiver.py:192-199` keeps accepting connections with no `MAX_BAD_HELLOS` state. Android must implement the no-lockout behavior.


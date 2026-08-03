# ClipDrop — Master Project Roadmap

One document, executed top-to-bottom. Written 2026-08-03, grounded in files read this session:
`docs/PROTOCOL.md` (FROZEN v0), `docs/UX_SOURCE.md` (HARD UX rule), `docs/UI_REUSE_ROADMAP.md`
(asset inventory), `docs/IOS_IMPL_PLAN.md`, `docs/IOS_CHECKLIST.md`, `docs/MAKE_OR_BREAK.md`,
`docs/DEVICE_TEST.md`, `docs/PLACEHOLDERS.md`, `ios/project.yml`, `ios/AppClip/*.swift`,
`ios/configure.sh`, `.github/workflows/ios-build.yml`, `tools/reference_receiver.py`,
`tools/test_protocol.py`.

## Non-negotiable constraints (do not re-litigate inside any step)

1. **UX = O+ Connect.** Every visual value comes from `docs/UX_SOURCE.md` (extracted from the
   decompile at `/root/agent-work/projects/oneplus_share_fixed/res/`). Inventing UI is forbidden.
   If a needed value is missing, extract it from the decompile and add it to UX_SOURCE.md **first**.
2. **Protocol v0 is FROZEN** (`docs/PROTOCOL.md`). `tools/reference_receiver.py` +
   `tools/test_protocol.py` are the executable spec. The Android receiver matches them **exactly**
   — including: 64 KiB frame cap, 4 GiB size cap, 10000-file cap, 255-BYTE name sanitizer with
   de-dupe-inside-the-cap, per-file temp-then-atomic-rename, constant-time code compare, and
   **no listener lockout on bad codes** (bad code closes only that connection —
   `tools/test_protocol.py:161-169` proves the listener stays up; the "MAX_BAD_HELLOS lockout"
   note at `docs/IOS_IMPL_PLAN.md:300` is STALE and superseded by the frozen PROTOCOL.md).
3. **iPhone SENDS. No direction flip.** The App Clip is the sender; the full (parent) app ships
   because a clip cannot exist without one, and hosts the future receive phase.
4. **Compile ≠ works.** macOS CI proves compilation only. Anything user-visible is "device-UNVERIFIED"
   until `docs/DEVICE_TEST.md` runs on hardware. No step below may claim more than its Verification
   line proves.
5. **Animations:** tween + easing only; physics bounce specs forbidden (project rule).

**Gating legend:** `[on-box]` doable now on this Linux box · `[CI]` verifiable only by the macOS
GitHub Actions run (needs a push, which needs user approval + git-push-proxy) · `[Mac]` needs
Mac/Xcode · `[device]` needs real iPhone/Android hardware · `[user]` needs the user (Apple account,
Team ID, domain, or a decision).

---

## Phase 1 — iOS SharedUI foundation (assets + tokens) `[on-box → CI]`

### Step 1.1 — Create the SharedUI source group and wire it into all three targets
- **Goal:** one UI module compiled by parent app, App Clip, and Spike, so the O+ UI is written once.
- **Files:** EDIT `ios/project.yml`; CREATE directory `ios/SharedUI/` (first file lands in 1.4).
- **Contents:** change `sources: [Parent]` → `sources: [Parent, SharedUI]` (line 17),
  `sources: [AppClip]` → `sources: [AppClip, SharedUI]` (lines 32 and 44). `@main` files stay where
  they are (`Parent/ParentApp.swift`, `AppClip/ClipApp.swift`); SharedUI contains no `@main`.
- **Depends on:** nothing.
- **Verification:** CI (`.github/workflows/ios-build.yml`) runs `xcodegen generate` + both unsigned
  builds; green run = the wiring is valid. (xcodegen itself is not installed on this box.)
- **Gating:** `[on-box]` edit, `[CI]` verify.

### Step 1.2 — Asset conversion pipeline (Android vector XML → iOS-consumable)
- **Goal:** mechanically convert the DECISION-GATED (see D1) subset of O+ drawables into an asset
  catalog, with provenance recorded per asset.
- **Files:** CREATE `tools/convert_oplus_assets.py`; CREATE `ios/SharedUI/Assets.xcassets/` (script
  output: one `.imageset` per asset + `Contents.json`); CREATE `ios/SharedUI/OPLUS_ASSET_MANIFEST.md`.
- **Contents:**
  - `tools/convert_oplus_assets.py`: reads an explicit asset list (paths under
    `/root/agent-work/projects/oneplus_share_fixed/res/drawable*/`), converts Android
    `<vector>`/`<path android:pathData>` XML to SVG (the pathData grammar is SVG path syntax;
    map `viewportWidth/Height` → SVG viewBox, `fillColor`/`strokeColor`/`fillAlpha`,
    `autoMirrored` noted in the manifest), writes each SVG into an `.imageset` with
    `"preserves-vector-representation": true`, and appends a manifest row
    `(ios asset name, source path, byte size, conversion notes)`. Copies Lottie JSON
    (`device_not_found.json`, `anim_send_complete_for_ios.json`) verbatim into
    `ios/SharedUI/Lottie/` as data resources. Ends by printing total copied bytes vs the
    15 MB clip budget (`docs/MAKE_OR_BREAK.md:27`).
  - Minimum asset set (from `docs/UI_REUSE_ROADMAP.md` §A, send-path only): `icon_arrow_back`,
    `oshare_has_closed` (+night), `device_not_found.json`, `anim_send_complete_for_ios.json`,
    `icon_mobile`, `icon_pad`, `icon_macbook`, `icon_imac` (+night variants),
    `oshare_icon_default`/`_bg` plus the receiver-brand families the Android app will report
    (at minimum `oshare_icon_brandplus*`, `oshare_icon_oppo*`), `card_bg`-equivalent values
    (rebuilt in code, not copied — it's a shape), `tips_icon_ios`, `tips_icon_info`.
  - `user_pic_mask` is rebuilt in SwiftUI (`Circle()`), per `UI_REUSE_ROADMAP.md:38`.
- **Depends on:** **D1 decision** (per-asset ship/substitute) for anything that leaves the box;
  the converter itself and a dry-run can be built/run now.
- **Verification (same command):** `python3 tools/convert_oplus_assets.py --list ... && find
  ios/SharedUI/Assets.xcassets -name '*.svg' | wc -l && python3 -c "<svg wellformedness check>"` —
  plus visual spot-check by rendering converted SVGs to PNG on-box (e.g. `rsvg-convert`/Playwright
  screenshot) and eyeballing against the Android source rendered the same way. Fidelity on an
  actual iOS build remains `[Mac]`.
- **Gating:** `[on-box]` build+run; `[user]` D1 before shipping; `[Mac]` final fidelity.

### Step 1.3 — Lottie strategy (decision-gated)
- **Goal:** render `device_not_found.json` (searching state) and `anim_send_complete_for_ios.json`
  (success tick) per D2.
- **Files:** if D2 = dependency: EDIT `ios/project.yml` (add
  `packages: {Lottie: {url: https://github.com/airbnb/lottie-ios, from: <pinned>}}` + per-target
  `dependencies: [package: Lottie]`), CREATE `ios/SharedUI/LottieView.swift`
  (`UIViewRepresentable` wrapping `LottieAnimationView`, loop mode parameterized — the searching
  animation loops per `ShareActivity.smali:1785-1786`, the success tick plays once). If D2 = no
  dependency: CREATE `ios/SharedUI/StaticAnimFrame.swift` rendering the first frame exported as a
  static asset by `tools/convert_oplus_assets.py --first-frame`.
- **Depends on:** 1.1, 1.2; **D2 decision**.
- **Verification:** CI compile; the added dependency size is measured in Step 10.2's thinning
  report before it is accepted as final.
- **Gating:** `[user]` decision, `[on-box]` code, `[CI]` compile, `[Mac]` size.

### Step 1.4 — `OShareTokens.swift` — the design-token table
- **Goal:** every dimen/colour/font from UX_SOURCE.md §1–§3 as named Swift constants; no magic
  numbers anywhere else in SharedUI.
- **Files:** CREATE `ios/SharedUI/OShareTokens.swift`.
- **Contents:** `enum OShareTokens` with nested `Dimens` (e.g. `shareContentHeight: CGFloat = 222`,
  `progressCircleWidth = 62`, `deviceIcon = 64`, `deviceIconPadding = 6`, `deviceIconAnim = 20`,
  `subscriptRadius = 28`, `subscriptAngleDeg = 135`, `deviceNameMaxWidth = 70`, `scanWidth = 161`,
  `scanHeight = 115`, `helpButtonWidth = 220`, margins/paddings from §1), `Colors` as
  light/dark pairs via dynamic `Color` (e.g. `titleText = #d9000000 / dark from values-night`,
  `subtitle = #8c000000 / #73ffffff`, `panelBackground = #ffffffff / #ff1e1e1e`,
  `progressTrack = #2c000000`, `tipsClick = #ff0066ff`), and `Fonts`
  (`title = system 18 medium`, `subtitle = 14`, `scanning = 16 medium`, `tip = 12`,
  `deviceStatus = 10` — mapping `sans-serif-medium` → `.medium` weight). Every constant carries a
  comment naming its Android resource (`share_content_height`, `help_usage_color`, …).
- **Depends on:** 1.1.
- **Verification:** CI compile; value audit = side-by-side grep of this file vs UX_SOURCE.md §1–§2.
- **Gating:** `[on-box]` write, `[CI]` compile.

### Step 1.5 — `OShareStrings.swift` — verbatim copy table
- **Goal:** all UI copy from UX_SOURCE.md §4, verbatim, keyed by the original Android string names.
- **Files:** CREATE `ios/SharedUI/OShareStrings.swift`.
- **Contents:** `enum OShareStrings` with one `static let` per §4 row used on the send path:
  `mainOshareStateWaitingSend = "Pending"`, `iosHotspotConnecting = "Connecting…"`,
  `hasReceivedPercent = "%1$s received"` (exposed as a `func hasReceived(_ s: String)` doing the
  positional substitution), `oshareCanceling`, `mainOshareStateCancel`, `connectInterruption`,
  `iosShareCurrentDevice` (2-arg func), `myDevice`, `iosShareOtherDevice`, `searchingDevice`,
  `sharePanelTitle`, `iosTipsHint`, `cancel`, `cannotSend`. No new copy may be written; anything
  missing goes into UX_SOURCE.md first (extract from `strings.xml`).
- **Depends on:** 1.1. **Verification:** CI compile + grep-diff against UX_SOURCE.md §4.
- **Gating:** `[on-box]`, `[CI]`.

---

## Phase 2 — iOS UI modules (the O+ panel + tile) `[on-box → CI]`

### Step 2.1 — `OShareProgressRing.swift`
- **Goal:** SwiftUI stand-in for `COUICircleProgressBar` (62 pt ring, track `#2c000000`, progress
  in the accent colour), determinate 0–1.
- **Files:** CREATE `ios/SharedUI/OShareProgressRing.swift`.
- **Contents:** `Circle().stroke(track)` under `Circle().trim(from: 0, to: progress).stroke(...)`
  rotated −90°; animation `tween`-equivalent (`.easeInOut` / explicit `Animation.timingCurve`) —
  never a physics spec. Sizes from `OShareTokens`.
- **Depends on:** 1.4. **Verification:** CI compile; geometry audit vs UX_SOURCE §2.
- **Gating:** `[on-box]`, `[CI]`.

### Step 2.2 — `OShareDeviceTile.swift`
- **Goal:** the core visual — avatar plate + glyph inside the progress ring, 135°/28 pt subscript
  badge, name + status lines (UX_SOURCE §2).
- **Files:** CREATE `ios/SharedUI/OShareDeviceTile.swift`.
- **Contents:** `struct OShareDeviceTile: View` with inputs
  `(name: String, deviceType: OShareDeviceType, state: TransferState, progress: Double)`.
  ZStack: `OShareProgressRing` (62) around a 64×64 plate (`oshare_icon_*_bg` asset) + glyph
  (`oshare_icon_*` asset, 6 pt padding); success overlay = 20×20 Lottie
  `anim_send_complete_for_ios` (or static frame per D2); badge = `icon_mobile`/`icon_pad`/
  `icon_macbook`/`icon_imac` positioned at angle 135°, radius 28 pt
  (`x = r·cos(135°), y = r·sin(135°)` from centre). Below: name `Text` (10 pt, maxWidth 70,
  single-line, tail truncation) and status `Text` fed from `TransferState` (2.4).
  `enum OShareDeviceType { case phone, pad, macbook, imac }` maps to badge + glyph asset names.
- **Depends on:** 1.2–1.5, 2.1. **Verification:** CI compile; `#Preview` blocks included so a Mac
  session can screenshot-compare against `device_adapter.xml` metrics later.
- **Gating:** `[on-box]`, `[CI]`; visual fidelity `[Mac]`.

### Step 2.3 — `OSharePanel.swift`
- **Goal:** the share panel shell (UX_SOURCE §1): title bar, fixed-222 pt content area with three
  mutually exclusive states, pinned tips row.
- **Files:** CREATE `ios/SharedUI/OSharePanel.swift`.
- **Contents:**
  - `struct OSharePanelTitleBar`: back-arrow (`icon_arrow_back` asset, 12 pt padding, action
    closure), VStack of `app_name` (18 pt medium, `#d9000000`) and device line
    (`OShareStrings.iosShareCurrentDevice(deviceName, deviceModel)`, 14 pt, subtitle colour,
    single-line tail-truncated); background `panelBackground`; paddings 2/16 from tokens.
  - `enum OSharePanelContent { case deviceList([OShareDeviceTileModel]), searching, sharingOff }` —
    content area fixed at `shareContentHeight` (222):
    `deviceList` = "My device" / "Other devices" sections (labels 12-ish per token, colour
    `#8c000000`, leading margin 30) each a horizontal `ScrollView`+`LazyHStack` of tiles
    (list margins 16, top 8, recent bottom 24);
    `searching` = 161×115 `device_not_found` animation + `searching_device` label
    (16 pt medium, 16 pt top margin);
    `sharingOff` = `oshare_has_closed` image at 161×115 + label + 220 pt-wide filled button.
  - `struct OShareTipsRow`: `share_panel_title` ("Device not found?") 12 pt at leading,
    `ios_tips_hint` ("Quick guide") in `#ff0066ff` at trailing (hidden by default), margins 16/8.
- **Depends on:** 1.2–1.5, 2.2. **Verification:** CI compile + `#Preview` per state.
- **Gating:** `[on-box]`, `[CI]`; visual `[Mac]`.

### Step 2.4 — `TransferState.swift` — the O+ state machine
- **Goal:** one enum both apps use, mapped 1:1 to the §4 state strings, replacing free-text status.
- **Files:** CREATE `ios/SharedUI/TransferState.swift`.
- **Contents:** `enum TransferState: Equatable { case idle, pending, connecting,
  sending(receivedPercent: Int), canceling, canceled, done, disconnected(reason: String) }` with
  `var statusText: String` returning EXACTLY: idle → "" ; pending →
  `main_oshare_state_waiting_send` "Pending"; connecting → `ios_hotspot_connecting` "Connecting…";
  sending(p) → `has_received_percent` "\(p)% received"; canceling → `oshare_canceling`
  "Canceling…"; canceled → `main_oshare_state_cancel` "Canceled"; disconnected →
  `connect_interruption` "Disconnected"; done → drives the success Lottie, no status string
  invented. Also `var isTerminal: Bool` and mapping helpers used by ClipSendView.
- **Depends on:** 1.5. **Verification:** CI compile; string-for-string grep vs UX_SOURCE §4.
- **Gating:** `[on-box]`, `[CI]`.

---

## Phase 3 — Wire the clip + build the parent app `[on-box → CI]`

### Step 3.1 — Re-skin `ClipSendView` with the O+ presentation (behaviour preserved)
- **Goal:** replace the invented UI (`ClipSendView.swift:33-81`) with `OSharePanel` + one
  `OShareDeviceTile` representing the Android receiver; keep the send pipeline
  (`send()` at `ClipSendView.swift:87-190`: stage-before-join, hotspot join, route-pinned connect,
  HELLO-ack, META/raw/DONE, DONE-ack, cancel, retry, idle-timer hold, DiagLog) byte-identical in
  behaviour.
- **Files:** EDIT `ios/AppClip/ClipSendView.swift` (body + state only — `send()` logic untouched
  except: `status: String` state becomes `transferState: TransferState` + progress; the string
  assignments inside `send()` map to states, e.g. "Joining…" → `.connecting`, chunk loop →
  `.sending(percent)`, cancel catch → `.canceled`, connect error → `.disconnected(reason)`).
- **Contents:** body = `OSharePanelTitleBar` (back arrow = cancel-and-dismiss; device line shows
  the iPhone's own name via `ProcessInfo`/fixed "iPhone" — clips get no `UIDevice.name`, note it),
  content = `.deviceList([receiver tile])` where the tile's name = `invocation.name`, type =
  `.phone`, state = `transferState`, ring progress = batch byte progress; PhotosPicker and the
  Send affordance are presented inside the panel frame using token styling (the O+ flow's
  tap-the-tile-to-send maps to: tile tap triggers `send()` when picks are staged). Cancel while
  sending = the §4 "Canceling…" path; retry after failure re-runs `send()`. Keep
  `.appStoreOverlay` after success. Keep all DiagLog lines.
- **Depends on:** Phase 2 complete. **Verification:** CI compile of `ClipDropClip` + `ClipDropSpike`;
  behavioural invariants re-checked by reading the diff (no change inside the protocol calls);
  real click-path remains `[device]` via DEVICE_TEST.md.
- **Gating:** `[on-box]` edit, `[CI]` compile, `[device]` behaviour.

### Step 3.2 — Real parent app (full iOS app deliverable)
- **Goal:** turn the 15-line placeholder into the full app: same O+ panel family, explains
  receive-is-coming, hosts the App-Group handoff surface for the future receive phase.
- **Files:** EDIT `ios/Parent/ParentApp.swift` (route `WindowGroup` to the new home view);
  CREATE `ios/Parent/ParentHomeView.swift`; CREATE `ios/Parent/AppGroupInbox.swift`.
- **Contents:** `ParentHomeView` = `OSharePanelTitleBar` (app name + current-device line) over an
  `OSharePanel` in `.searching` state as the idle presentation, plus a tips row; copy strictly
  from `OShareStrings` (e.g. `ios_share_sharing_page` for the explainer). `AppGroupInbox`: reads
  `FileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.com.example.clipdrop")`
  and lists any files the clip parked there (empty today; the receive phase fills it) — this is
  the documented clip→full-app durable path (`docs/MAKE_OR_BREAK.md` §7). No send code in the
  parent (sending stays the clip's job; the parent can present the same panel later if the user
  asks — do not build it unasked).
- **Depends on:** Phase 2. **Verification:** CI parent-scheme build (already in
  `.github/workflows/ios-build.yml:23-27`).
- **Gating:** `[on-box]`, `[CI]`.

### Step 3.3 — CI additions: size print + Swift file coverage
- **Goal:** make CI catch what it can: all three targets compile; approximate clip payload printed.
- **Files:** EDIT `.github/workflows/ios-build.yml`.
- **Contents:** add a `ClipDropSpike` build step (same unsigned flags); add a step after the clip
  build: `du -sk` of the built `.app` in DerivedData + `find ios/SharedUI -type f -exec du -ch {}`
  summary, echoed into the job log with the 15 MB budget line. (The authoritative number stays the
  Step 10.2 thinning report — this is an early-warning proxy only, and the step must say so.)
- **Depends on:** 1.1. **Verification:** green CI run showing the size lines.
- **Gating:** `[on-box]` edit, `[CI]` run.

---

## Phase 4 — Android receiver: scaffold + protocol core `[on-box]`

### Step 4.1 — Gradle project scaffold
- **Goal:** a building Android app, Kotlin, minSdk 26 / target 34, package `io.clipdrop.receive`
  (D3 if the user wants another id), no UI yet.
- **Files:** CREATE `android/settings.gradle.kts`, `android/build.gradle.kts`,
  `android/gradle.properties`, `android/gradle/libs.versions.toml`,
  `android/gradle/wrapper/gradle-wrapper.properties` (+ wrapper jar/scripts `android/gradlew`,
  `android/gradlew.bat`), `android/app/build.gradle.kts`,
  `android/app/src/main/AndroidManifest.xml`,
  `android/app/src/main/java/io/clipdrop/receive/MainActivity.kt` (empty shell),
  `android/app/src/main/res/values/themes.xml`. EDIT `android/README.md` (replace the 5-line stub
  with build instructions).
- **Contents:** version catalog pinned to an AGP/Kotlin pair known-good with the box's JDK 21 +
  `/opt/android-sdk` (use the same matrix as the box's other green projects); manifest declares
  `INTERNET`, `NEARBY_WIFI_DEVICES` (33+, `usesPermissionFlags="neverForLocation"`),
  `ACCESS_FINE_LOCATION` (maxSdk 32, LOHS pre-33), `POST_NOTIFICATIONS`,
  `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `NFC` (optional feature).
- **Depends on:** nothing (parallel to Phases 1–3).
- **Verification (one command):** `cd android && ./gradlew assembleDebug && ls -l ../clipdrop-debug.apk`
  (the place-apk hook copies the artifact to the repo top level — the deliverable APK lives at
  `clipdrop-debug.apk` beside `README.md`; every green build re-verifies that).
- **Gating:** `[on-box]`.

### Step 4.2 — Protocol core, pure JVM (the exact PROTOCOL.md port)
- **Goal:** the receiver logic with zero Android dependencies so it runs under plain JVM tests on
  this box and matches `tools/reference_receiver.py` exactly.
- **Files:** CREATE under `android/app/src/main/java/io/clipdrop/receive/protocol/`:
  - `WireFormat.kt` — constants mirroring the reference: `MAX_FRAME = 65536`,
    `MAX_SIZE = 4L * 1024 * 1024 * 1024`, `MAX_FILES = 10000`, `MAX_MIME = 255`,
    `NAME_CAP_BYTES = 255`, `READ_TIMEOUT_MS = 30_000`; `readFrame(DataInputStream)` /
    `writeFrame` (4-byte BE length; N==0 = DONE; reject N>MAX_FRAME **before** allocating).
  - `NameSanitizer.kt` — port of the reference sanitizer: strip control chars and `\`, basename,
    UTF-8 truncate to 255 bytes without splitting a code point, `""`/`"."`/`".."` → generated
    name, de-dupe suffix kept inside the same 255-byte cap.
  - `MetaValidator.kt` — META JSON checks exactly as `docs/PROTOCOL.md` Limits: `v == 0`;
    `size` integer non-bool `0..4GiB`; `index`/`count` REQUIRED integer non-bool,
    `0 < count ≤ 10000`, `0 ≤ index < count`, `index == filesReceivedSoFar`, `count` stable per
    session; `name` must be a JSON string; `mime` (when present) string ≤255. Use `org.json` or
    kotlinx-serialization `JsonElement` — whichever distinguishes bool-vs-int like Python does;
    write the bool-check explicitly.
  - `ReceiverSession.kt` — one connection: read timeout; HELLO (`HI:<code>`, constant-time compare
    via `MessageDigest.isEqual` on the UTF-8 bytes) → `OK`/`ERR:badcode`+close; loop
    META→stream exactly `size` bytes to a **temp file in the same directory** then atomic rename
    onto the de-duped final name (via a `FileSink` — 4.4); DONE → reject unless
    `filesReceived == count` (zero-file session OK) → `OK` / `ERR:<reason>`.
  - `ReceiverServer.kt` — `ServerSocket` accept-loop; a bad-code or errored connection NEVER stops
    the listener (frozen-contract requirement); stop() closes the socket cleanly.
- **Depends on:** 4.1. **Verification:** 4.3.
- **Gating:** `[on-box]`.

### Step 4.3 — Parity harness: the Python test suite drives the Kotlin receiver
- **Goal:** byte-level proof the Android core equals the normative receiver.
- **Files:** CREATE `android/app/src/test/java/io/clipdrop/receive/protocol/ProtocolCoreTest.kt`
  (JVM unit tests: sanitizer vectors incl. multibyte 255-byte cap + de-dupe-in-cap, validator
  reject cases, frame cap pre-allocation); CREATE `tools/test_android_receiver.py`; CREATE
  `android/app/src/test/java/io/clipdrop/receive/protocol/CliReceiverMain.kt` (a `main()` that
  runs `ReceiverServer` with `--port --code --out`, same CLI shape as the reference).
- **Contents:** `tools/test_android_receiver.py` = the same scenario list as
  `tools/test_protocol.py` (happy path with sha256 byte-compare + zero-byte file, `ERR:badcode`,
  zero-file session, out-of-order index, missing index/count, multibyte name cap + duplicate
  suffixing, 5-bad-codes-then-good-code with listener still up) but launching the Kotlin CLI
  receiver (`java -cp <test classpath> ...CliReceiverMain`) instead of the Python one, reusing
  `tools/mimic_sender.py` framing helpers. Print `ANDROID-PARITY-PASS` on success.
- **Depends on:** 4.2.
- **Verification (one command):** `cd android && ./gradlew :app:testDebugUnitTest && cd .. &&
  python3 tools/test_android_receiver.py` → both suites green.
- **Gating:** `[on-box]`.

### Step 4.4 — `FileSink` abstraction (Directory now, MediaStore later)
- **Goal:** keep the protocol core JVM-testable while the device build saves via MediaStore.
- **Files:** CREATE `android/app/src/main/java/io/clipdrop/receive/protocol/FileSink.kt`
  (interface: `openTemp(name) → handle`, `commit(handle, finalName)` with atomic semantics,
  `exists(name)` for de-dupe) and `DirectoryFileSink.kt` (plain `java.io.File` + `renameTo`,
  used by tests and the CLI receiver).
- **Depends on:** 4.2 (extracted during it). **Verification:** covered by 4.3.
- **Gating:** `[on-box]`.

---

## Phase 5 — Android system integration `[on-box code; device verify]`

### Step 5.1 — Hotspot controller + manual-endpoint degrade
- **Goal:** LocalOnlyHotspot lifecycle on hardware; a manually-entered-IP mode so everything else
  is testable on redroid (no Wi-Fi radio on this box — design requirement from the brief).
- **Files:** CREATE `android/app/src/main/java/io/clipdrop/receive/net/HotspotController.kt`;
  CREATE `.../net/EndpointMode.kt`.
- **Contents:** `HotspotController.start(callback)` wraps
  `WifiManager.startLocalOnlyHotspot(LocalOnlyHotspotCallback)`; on `onStarted` read
  `reservation.softApConfiguration` → SSID/passphrase + **log the security type** (WPA2 vs
  WPA3/transition — the R2 evidence `docs/IOS_CHECKLIST.md:84-85` needs); resolve the gateway IP
  from the AP interface (`ConnectivityManager`/`LinkProperties`, `DhcpInfo` fallback).
  `EndpointMode` = sealed: `Hotspot(ssid, pass, hostIp, port)` |
  `Manual(hostIp, port)` — Manual skips the hotspot entirely and serves on the current network
  interface; the UI exposes it as a debug row (this is the ONLY on-box-exercisable mode; say so in
  a code comment).
- **Depends on:** 4.1. **Verification:** compile via `assembleDebug`; Hotspot path is
  radio-dependent → `[device]`; Manual path exercised in Phase 7.
- **Gating:** `[on-box]` code, `[device]` hotspot behaviour.

### Step 5.2 — Foreground receive service
- **Goal:** hold the hotspot + `ReceiverServer` alive with a visible notification, per-transfer
  progress events to the UI.
- **Files:** CREATE `.../ReceiveService.kt`; EDIT `android/app/src/main/AndroidManifest.xml`
  (service with `foregroundServiceType="connectedDevice"`); CREATE `.../TransferEvents.kt`
  (a `StateFlow<ReceiverUiState>` singleton the service writes and the UI collects: searching /
  incoming-offer(name, count, firstFile) / receiving(percent, fileIndex) / done / error / canceled).
- **Contents:** service starts EndpointMode, generates the 6-digit `code`
  (`SecureRandom`, 000000–999999 zero-padded), starts `ReceiverServer` on a fixed port (9999 to
  match the runbooks), publishes the invocation parameters to the UI, stops hotspot + listener on
  completion/cancel. Progress hook: `ReceiverSession` gets an optional progress callback
  (bytes/file index) — additive, does not change wire behaviour.
- **Depends on:** 4.2, 5.1. **Verification:** `assembleDebug`; behaviour in Phase 7.
- **Gating:** `[on-box]` code.

### Step 5.3 — MediaStore sink
- **Goal:** received files land in the gallery, atomically, per the frozen per-file semantics.
- **Files:** CREATE `.../net/MediaStoreFileSink.kt`.
- **Contents:** implements `FileSink`: insert with
  `RELATIVE_PATH = Pictures/ClipDrop`, `IS_PENDING = 1`, stream bytes, on commit clear
  `IS_PENDING` (this IS the temp→atomic-visible equivalent; a partial file stays pending and is
  deleted on abort — mirror the reference's "no partial file under the real name"); de-dupe by
  display-name query, suffix inside the 255-byte cap via `NameSanitizer`. Non-image mimes go to
  `Download/ClipDrop` via the Downloads collection.
- **Depends on:** 4.4, 5.2. **Verification:** compile on-box; content check in Phase 7 via
  `adb shell content query --uri content://media/external/images/media`.
- **Gating:** `[on-box]` code, `[device]`/redroid check.

### Step 5.4 — Invocation URL builder + QR
- **Goal:** emit EXACTLY what `ios/AppClip/Invocation.swift` parses:
  `https://<domain>/s?ssid=..&pass=..&host=..&port=..&code=..&name=..` (port ≠ 0; all six keys;
  `name` optional with iOS-side default).
- **Files:** CREATE `.../net/InvitationUrl.kt`; CREATE `.../ui/QrView.kt`; EDIT
  `android/gradle/libs.versions.toml` + `android/app/build.gradle.kts` (add `com.google.zxing:core`).
- **Contents:** `InvitationUrl.build(endpoint, code, deviceName, domain)` URL-encodes each query
  value (SSID/passphrase can contain spaces/`&`); unit test CREATE
  `android/app/src/test/java/io/clipdrop/receive/net/InvitationUrlTest.kt` asserting a
  Swift-parse-equivalent regex accepts it and that decoding round-trips. `QrView` renders the URL
  with zxing `QRCodeWriter` into a `Bitmap`.
- **Depends on:** 5.2. **Verification:** `./gradlew :app:testDebugUnitTest` (URL tests) +
  `assembleDebug`; the QR is visually checked in Phase 7 (screenshot + decode it on-box with
  `zbarimg`/Python zxing to close the loop without a phone).
- **Gating:** `[on-box]`.

### Step 5.5 — NFC emit (research-gated)
- **Goal:** dynamic tap invocation: the Android phone presents the invocation URL as an NFC NDEF
  tag the iPhone's background tag reader launches the clip from (repo position: needs no domain
  or AASA — commit `bc42943`).
- **Files:** FIRST extend `docs/RESEARCH_FINDINGS.md` with a sourced section answering: does iOS
  background NFC reading accept an **HCE-emulated Type 4 NDEF tag** from an Android
  `HostApduService` (Android Beam is gone, so HCE-NDEF is the only dynamic route; static physical
  tags cannot carry per-session ssid/pass/code). Sources: Apple Core NFC docs, NFC Forum T4T spec,
  Android HCE docs. THEN CREATE `.../nfc/NdefHostApduService.kt` + manifest
  `<service>` with `HOST_APDU_SERVICE` intent filter and an `apduservice.xml` AID resource
  (NDEF Tag Application AID `D2760000850101`), serving the URL as an NDEF URI record via the
  T4T CC/NDEF file read sequence.
- **Depends on:** 5.4; the research outcome (if documentation proves iPhone-side impossible,
  record that in RESEARCH_FINDINGS.md and ship QR-only — do NOT build the dead end).
- **Verification:** research = citations in the doc; code = `assembleDebug`; the actual tap is
  `[device]` (iPhone NFC reader behaviour is only observable on hardware, and only after the
  documentation pass is exhausted).
- **Gating:** `[on-box]` research+code, `[device]` tap.

### Step 5.6 — DiagLog auto-upload (receiver observability)
- **Goal:** I read the receiver's logs myself — the user is never the courier (standing rule).
- **Files:** CREATE `.../DiagLog.kt`.
- **Contents:** the standard bounded-queue template (per the auto-log-upload recipe): buffer
  level-filtered lines, POST to `https://204-168-163-118.sslip.io/imelog/clipdrop-android`
  (`X-Device` header), bound the queue (drop-oldest), bind the upload to a validated-INTERNET
  `Network` so the hotspot interface can't steal the route, flush on transfer end + service stop.
  Instrument: hotspot start (incl. security type — the R2 evidence), listener start, HELLO
  ok/bad, per-file save, DONE, MediaStore commit, every error.
- **Depends on:** 5.2. **Verification:** `assembleDebug`; a Phase 7 run followed by
  `curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-android` on the box showing the lines.
- **Gating:** `[on-box]`.

---

## Phase 6 — Android receiver UI (native O+ reuse) `[on-box]`

The Android side can reuse the decompiled resources **directly** (same platform): vector drawables,
Lottie JSON (via lottie-android), strings, dimens — gated by the same D1/D2 decisions. COUI widgets
(`COUIRecyclerView`, `COUIButton`, `COUICircleProgressBar`, `EffectiveAnimationView`) are not
reusable; rebuild them with standard widgets styled by the exact tokens.

### Step 6.1 — Import the resource subset
- **Files:** CREATE (copies, decision-gated by D1) under `android/app/src/main/res/`:
  `drawable/icon_arrow_back.xml`, `drawable/oshare_has_closed.xml` (+`drawable-night/`),
  `drawable/icon_mobile.xml` etc. (badge set), `drawable/oshare_icon_apple.xml` + `_bg` (the
  sender tile shows an iPhone), `raw/device_not_found.json`, `raw/anim_send_complete.json`
  (Android→Android branch asset — the receive side uses the non-iOS tick per
  `UI_REUSE_ROADMAP.md:36`); CREATE `android/app/src/main/res/values/oshare_dimens.xml`,
  `values/oshare_colors.xml` + `values-night/oshare_colors.xml`, `values/oshare_strings.xml` —
  each value copied verbatim from the decompile paths already cited in UX_SOURCE.md §1–§4;
  CREATE `android/OPLUS_ASSET_MANIFEST.md` (same provenance format as the iOS one).
- **Depends on:** D1. **Verification (same command):** `./gradlew assembleDebug` (aapt validates
  every copied XML) + a diff script comparing copied values to the decompile source.
- **Gating:** `[on-box]`, `[user]` D1.

### Step 6.2 — Receive panel screen
- **Goal:** the §1 panel as the receiver's main screen: title bar, 222 dp content
  (searching state while waiting = the scan animation; device list once a sender connects),
  tips row; plus the QR prominently displayed (this replaces O+'s BLE discovery — our discovery
  IS the QR/NFC tap, state the substitution in a comment, not new visual language).
- **Files:** CREATE `.../ui/ReceivePanelActivity.kt` (or keep `MainActivity.kt` and CREATE
  `.../ui/ReceivePanelView.kt`), CREATE `android/app/src/main/res/layout/receive_panel.xml`
  (structure mirroring `share.xml`: title bar / 222 dp `FrameLayout` with `layout_device`,
  `view_empty` states / tips container — using the imported dimens/strings; `RecyclerView` for
  the device sections; lottie-android `LottieAnimationView` for the scan animation); CREATE
  `.../ui/DeviceTileView.kt` + `res/layout/device_tile.xml` (mirror of `device_adapter.xml`:
  62 dp progress ring — a standard `ProgressBar` with a custom circular drawable or a small
  custom-drawn view matching track `#2c000000` — 64 dp avatar layers, 20 dp badge at 135°/28 dp,
  name/status lines 10 sp).
- **Contents:** collects `TransferEvents.StateFlow`; sender tile = `oshare_icon_apple` glyph,
  status line driven by the same §4 machine (receiver-side wording: `receive_ack_wait` "Pending",
  `has_received_percent`, `main_oshare_state_cancel`, `connect_interruption`). All animations
  tween/`ValueAnimator` with easing — no physics.
- **Depends on:** 5.2, 5.4, 6.1. **Verification:** `assembleDebug`; rendered check in Phase 7
  screenshots.
- **Gating:** `[on-box]`.

### Step 6.3 — Accept/decline gate
- **Goal:** O+'s consent step before bytes land: when HELLO succeeds, show
  `receive_ack_message_one` ("%1$s would like to send you…") with `receive_ack_positive` Accept /
  `receive_ack_negative` Decline.
- **Files:** CREATE `.../ui/AcceptDialog.kt`; EDIT `.../protocol/ReceiverSession.kt` — **carefully**:
  the frozen v0 wire has no OFFER/ACCEPT frame (that's v1), so the gate must be implemented
  WITHOUT changing the wire: hold the session after the HELLO `OK` **before reading the first
  META** until the user accepts (the 30 s read timeout applies to the sender side, not us;
  document the chosen hold semantics in a comment), or Decline = close the connection (sender
  surfaces "Disconnected"). NO new frames, NO reply-string changes.
- **Depends on:** 6.2. **Verification:** parity suite (4.3) MUST still pass unmodified with
  auto-accept as the test default — proving the wire is untouched; the dialog itself checked in
  Phase 7.
- **Gating:** `[on-box]`.

---

## Phase 7 — On-box integration proof (redroid, honest limits) `[on-box]`

### Step 7.1 — Install + manual-endpoint end-to-end on the emulator
- **Goal:** the closest to end-to-end this box allows: real APK, real UI rendered, real TCP, real
  MediaStore — but **no Wi-Fi radio and no real iPhone**, so it is explicitly NOT the device test.
- **Files:** CREATE `tools/redroid_receiver_test.sh`.
- **Contents:** script: start the x86_64 redroid container → `adb install -r clipdrop-debug.apk` →
  launch `ReceivePanelActivity` → drive Manual mode via real UI input (`adb shell input tap/text`
  on the debug row) → `adb forward tcp:9999 tcp:9999` → run
  `python3 tools/mimic_sender.py --host 127.0.0.1 --port 9999 --code <code>` with sample files →
  assert receiver UI reached done state (screenshot via `adb exec-out screencap` + pixel/UIAutomator
  dump check), assert files via `adb shell content query` + `adb pull` + sha256 compare → pull
  screenshots of searching/receiving/done states for visual audit against UX_SOURCE §1–§2.
- **Depends on:** Phases 4–6. **Verification:** script exits 0 printing `REDROID-E2E-PASS`;
  screenshots reviewed. **Honest label:** this proves the Android app's UI + protocol + MediaStore
  on emulator with a scripted sender. Hotspot join, NFC, and the real iPhone clip remain
  UNVERIFIED until Phase 9.
- **Gating:** `[on-box]`.

### Step 7.2 — Update the device runbook to use the real app
- **Files:** EDIT `docs/DEVICE_TEST.md` — Step 3 gains the primary path "install
  `clipdrop-debug.apk`, tap Start receiving; the app shows SSID/QR itself" with the Termux
  reference receiver demoted to fallback; add step 6: verify the received photos appear in the
  Android gallery (MediaStore) and that `curl …/imelog/clipdrop-android` shows the receiver trace.
- **Depends on:** 7.1. **Verification:** doc review (grep for the stale Termux-only path).
- **Gating:** `[on-box]`.

---

## Phase 8 — Configuration + provisioning `[user]` `[Mac]`

### Step 8.1 — User supplies the three values; run configure.sh
- **Files:** EDIT (via existing `ios/configure.sh <TEAMID> [bundle-root] [domain]`):
  `ios/project.yml`, `ios/AppClip/AppClip.entitlements`, `ios/Parent/Parent.entitlements`,
  `ios/build-on-mac.sh`, `aasa/apple-app-site-association` — the exact inventory in
  `docs/PLACEHOLDERS.md`. Also pass the chosen domain into the Android side: EDIT
  `.../net/InvitationUrl.kt` default (or a BuildConfig field in `android/app/build.gradle.kts`).
- **Depends on:** user provides Apple Developer Team ID (+ optional bundle root/domain).
- **Verification:** configure.sh's built-in read-back (`grep` for leftovers exits non-zero);
  `grep -rn 'example.com\|TEAMID\|com.example' ios/ aasa/` → empty.
- **Gating:** `[user]`, `[on-box]` execution.

### Step 8.2 — Portal + Xcode signing (per docs/IOS_IMPL_PLAN.md item 14)
- App IDs (parent + `.Clip`) with App Clip / Associated Domains / Hotspot Configuration /
  App Groups; app group created; `cd ios && ./build-on-mac.sh`, open the project, Cmd-R
  `ClipDropClip` onto the iPhone.
- **Files:** none new. **Verification:** `codesign -d --entitlements -` shows the granted set.
- **Gating:** `[user]` `[Mac]`.

---

## Phase 9 — THE device test (go/no-go) `[device]`

### Step 9.1 — Run docs/DEVICE_TEST.md (as updated in 7.2)
- iPhone: Local Experience registered → NFC tag or QR → card → clip → pick → send.
  Android: the real app in Hotspot mode. PROVE §6 a–e; I read both DiagLog streams on the box
  (`curl …/imelog/clipdrop-appclip` and `…/clipdrop-android`) — the user only runs the flow.
- **Verification:** a–e green + sha256 parity of received files + both log streams captured into
  `docs/JOURNAL.md`.
- **Gating:** `[device]` `[user]`.

### Step 9.2 — Decision gate (frozen criteria from IOS_IMPL_PLAN item 16)
- All green → Phase 10. (d) hotspot-join red → capture the exact `NEHotspotConfigurationError`,
  evaluate forcing WPA2 on the LOHS (`SoftApConfiguration.Builder.setPassphrase(..., WPA2)` via
  the reservation config — investigate on the Android side first). (e) red → the item-1/2
  diagnostics separate route-vs-listener. Fallbacks (QR web-upload / full-app-required) are
  evaluated BEFORE more building. Decision + evidence → `docs/JOURNAL.md`.
- **Gating:** `[user]` decision on any red.

---

## Phase 10 — Production hardening (post-green) `[Mac]` `[user]`

### Step 10.1 — Domain + AASA + public App Clip experience
- **Files:** EDIT `aasa/apple-app-site-association` (tighten `applinks.details[0].components` to
  `/s*`); host it at `https://<domain>/.well-known/apple-app-site-association`
  (content-type `application/json`, no redirect). App Store Connect: advanced App Clip experience
  for the `/s` URL + card image/title/verb (Open/View only).
- **Verification:** `curl https://app-site-association.cdn-apple.com/a/v1/<domain>` returns the
  file; a FRESH iPhone (no Local Experience) gets the card, not Safari.
- **Gating:** `[user]` (domain, ASC), `[device]` re-test.

### Step 10.2 — Authoritative clip size
- `xcodebuild archive` + `-exportArchive` with thinning → read `App Thinning Size Report.txt`;
  the clip's uncompressed variant MUST be ≤ 15 MB (QR/NFC invocation ⇒ the 15 MB budget applies,
  not 100 MB). Record the number in `docs/JOURNAL.md`. If over: first casualty is the Lottie
  dependency (revisit D2), then unused asset families from 1.2.
- **Gating:** `[Mac]`.

### Step 10.3 — Release housekeeping
- **Files:** EDIT `README.md` (badges, quickstart for both apps), `CHANGELOG.md` (every phase
  lands entries as it merges — ongoing obligation, not just here); strip the Claude co-author
  trailers before any GitHub push (standing rule).
- **Gating:** `[on-box]`.

---

## Phase 11 — Protocol v1 (FUTURE — only by explicit user decision to unfreeze)

Not scheduled. Scope is already written at `docs/PROTOCOL.md` §v1 and `docs/IOS_IMPL_PLAN.md`
item 18: TLS-PSK (HKDF-SHA256 of the code), `CDP1:` hello, per-file sha256 + `FILE_OK`,
OFFER/ACCEPT on the wire (which would let Step 6.3's UI gate move into the protocol properly).
Touches: `docs/PROTOCOL.md`, `ios/AppClip/FileSender.swift`, `tools/reference_receiver.py`,
`android/.../protocol/*`, `tools/test_protocol.py`. Do not start any of it without the user
unfreezing v0.

---

## File tree after completion (new files marked ★, edited ✎)

```
clipdrop/
├── CHANGELOG.md ✎
├── README.md ✎
├── clipdrop-debug.apk ★            (top-level Android deliverable, per place-apk rule)
├── aasa/
│   └── apple-app-site-association ✎ (10.1; values via configure.sh in 8.1)
├── android/
│   ├── README.md ✎
│   ├── OPLUS_ASSET_MANIFEST.md ★
│   ├── settings.gradle.kts ★  build.gradle.kts ★  gradle.properties ★
│   ├── gradlew ★  gradlew.bat ★
│   ├── gradle/
│   │   ├── libs.versions.toml ★
│   │   └── wrapper/gradle-wrapper.{properties,jar} ★
│   └── app/
│       ├── build.gradle.kts ★
│       └── src/
│           ├── main/
│           │   ├── AndroidManifest.xml ★
│           │   ├── java/io/clipdrop/receive/
│           │   │   ├── MainActivity.kt ★
│           │   │   ├── DiagLog.kt ★
│           │   │   ├── protocol/
│           │   │   │   ├── WireFormat.kt ★  MetaValidator.kt ★  NameSanitizer.kt ★
│           │   │   │   ├── ReceiverSession.kt ★  ReceiverServer.kt ★
│           │   │   │   ├── FileSink.kt ★  DirectoryFileSink.kt ★
│           │   │   │   └── CliReceiverMain.kt ★ (test/CLI entry, src/test source set)
│           │   │   ├── net/
│           │   │   │   ├── HotspotController.kt ★  EndpointMode.kt ★
│           │   │   │   ├── MediaStoreFileSink.kt ★  InvitationUrl.kt ★
│           │   │   ├── nfc/
│           │   │   │   └── NdefHostApduService.kt ★ (research-gated, 5.5)
│           │   │   ├── ReceiveService.kt ★  TransferEvents.kt ★
│           │   │   └── ui/
│           │   │       ├── ReceivePanelActivity.kt ★  ReceivePanelView.kt ★
│           │   │       ├── DeviceTileView.kt ★  QrView.kt ★  AcceptDialog.kt ★
│           │   ├── res/
│           │   │   ├── layout/{receive_panel.xml ★, device_tile.xml ★}
│           │   │   ├── drawable/  drawable-night/   (D1-gated O+ copies ★)
│           │   │   ├── raw/{device_not_found.json ★, anim_send_complete.json ★}
│           │   │   ├── values/{themes.xml ★, oshare_dimens.xml ★, oshare_colors.xml ★, oshare_strings.xml ★}
│           │   │   ├── values-night/oshare_colors.xml ★
│           │   │   └── xml/apduservice.xml ★ (5.5)
│           └── test/java/io/clipdrop/receive/
│               ├── protocol/ProtocolCoreTest.kt ★
│               └── net/InvitationUrlTest.kt ★
├── docs/
│   ├── ROADMAP.md ★ (this file)   DEVICE_TEST.md ✎   RESEARCH_FINDINGS.md ✎ (NFC section, 5.5)
│   └── (all existing docs unchanged)
├── ios/
│   ├── project.yml ✎ (SharedUI sources; D2 Lottie package; configure.sh values)
│   ├── configure.sh   build-on-mac.sh ✎(8.1)
│   ├── AppClip/
│   │   ├── ClipSendView.swift ✎ (3.1 re-skin; behaviour preserved)
│   │   └── (ClipApp, FileSender, HotspotJoiner, Invocation, DiagLog, plists, entitlements unchanged)
│   ├── Parent/
│   │   ├── ParentApp.swift ✎   ParentHomeView.swift ★   AppGroupInbox.swift ★
│   │   └── (Info.plist, Parent.entitlements ✎ via configure.sh)
│   └── SharedUI/ ★
│       ├── OShareTokens.swift  OShareStrings.swift  TransferState.swift
│       ├── OShareProgressRing.swift  OShareDeviceTile.swift  OSharePanel.swift
│       ├── LottieView.swift (D2) | StaticAnimFrame.swift (¬D2)
│       ├── Assets.xcassets/ (converted O+ assets)
│       ├── Lottie/{device_not_found.json, anim_send_complete_for_ios.json} (D1/D2)
│       └── OPLUS_ASSET_MANIFEST.md
├── tools/
│   ├── convert_oplus_assets.py ★  test_android_receiver.py ★  redroid_receiver_test.sh ★
│   └── (reference_receiver.py, test_protocol.py, mimic_sender.py, verify_fixes.py — FROZEN, unchanged)
└── .github/workflows/ios-build.yml ✎ (3.3)
```

## Decision points for the user (nothing below is decided silently)

- **D1 — Shipping OnePlus proprietary artwork.** Steps 1.2 and 6.1 copy/convert OnePlus vectors
  and Lottie JSON verbatim (full list: `docs/UI_REUSE_ROADMAP.md` §E). Per-asset choice:
  copy verbatim / trace-convert / substitute. Building the pipeline and testing on-box is fine;
  nothing ships or pushes publicly without this call.
- **D2 — `lottie-ios` dependency** (iOS): adds real binary size against the 15 MB clip budget
  (measured only at 10.2). Alternative: static first frames. **D2b — `lottie-android`**
  (Android side, no clip budget; smaller stakes but still a new dependency).
- **D3 — Android applicationId.** Roadmap assumes `io.clipdrop.receive`; say if you want another.
- **D4 — Every GitHub push** (needed for each `[CI]` verification) requires your approval and
  goes via the git-push-proxy, with Claude trailers stripped at push time.
- **D5 — NFC emit route.** If the 5.5 documentation pass shows iPhone background reading of
  HCE-emulated tags is not viable, the choice is QR-only vs physical pre-written tag (static
  params ⇒ would require pinning hotspot credentials — a real trade-off, yours to make).
- **D6 — Accept/decline hold semantics** (6.3): consent gate holds the connection open pre-META
  within frozen v0. If you prefer no gate in v0 (auto-accept like the reference receiver),
  Step 6.3 shrinks to a notification.

## Open risks / cannot be verified on-box

- **R-device (the big one):** App Clip card invocation, PhotosPicker-in-clip, NEHotspotConfiguration
  vs Android LOHS (WPA2/WPA3-transition — R2), clip foreground transfer window, NFC tap — all
  closed only by Phase 9 on hardware. Everything before it is compile/emulator/protocol evidence.
- **R-emulator:** redroid has no Wi-Fi/BLE radio → `HotspotController`'s real path is untestable
  on-box; Manual mode is the stand-in and could mask hotspot-specific bugs (gateway-IP
  resolution, interface binding).
- **R-fidelity:** Android-vector→SVG conversion can drift (fill rules, clip paths). On-box PNG
  spot-checks reduce but do not close this; final check is `[Mac]`/`[device]` screenshots vs the
  decompile renders.
- **R-size:** the 15 MB clip ceiling is only authoritatively measured at 10.2 (thinning report).
  CI's `du` proxy (3.3) is early warning only.
- **R-CI-cadence:** every `[CI]` checkpoint needs a user-approved push; batching phases into
  fewer pushes trades verification granularity for fewer approvals — flag per batch.
- **R-legal:** OnePlus artwork provenance (D1) is a user decision; this roadmap only stages it.
- **R-stale-doc:** `docs/IOS_IMPL_PLAN.md:300` (MAX_BAD_HELLOS lockout) contradicts frozen
  PROTOCOL.md; PROTOCOL.md + the test suite win. (Noted here; fix the stale line when that doc
  is next touched.)

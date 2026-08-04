# PLAN — NFC tap flow + iPhone RECEIVE (App-Group handoff): ordered implementation steps

Written 2026-08-04. Grounded ONLY in files read this session:
`docs/ROADMAP.md` (constraints 6 at :28-36, 7 at :37-42, step 26 at :1001-1037),
`docs/NFC_FLOW_ROADMAP.md` (§C ordered steps :245-351, §D risks :354-381),
`docs/UX_SOURCE.md`, `docs/PROTOCOL.md` (FROZEN v0), `ios/project.yml`,
`ios/AppClip/{Invocation,FileSender,ClipApp,ClipSendView,HotspotJoiner,DiagLog}.swift`,
`ios/AppClip/AppClip.entitlements`, `ios/Parent/Parent.entitlements`, `ios/configure.sh`,
the `ios/SharedUI` tree and `ios/SharedCore/README.md`.

This plan REFINES `docs/NFC_FLOW_ROADMAP.md` §C — where §C already specifies a step fully, this
file references it and adds only the file-level reconciliation against what is actually built.
Gating legend as in ROADMAP: `[on-box]` `[CI]` `[Mac]` `[device]` `[user]`.

---

## 0. Reconciliation — what EXISTS vs what must be CREATED (verified this session)

**Exists (reuse, do not rebuild):**
- `ios/SharedUI/` — Phase 1 complete: `OShareTokens.swift`, `OShareStrings.swift`,
  `LottieView.swift`, full `Assets.xcassets` (13 imagesets incl. dark variants),
  `Animations/{device_not_found,anim_send_complete_for_ios}.json`. macOS-CI-compiling
  (memory `project-phase1-sharedui-foundation`).
- `ios/AppClip/*.swift` — the working send spike: `Invocation.swift` (parses
  `ssid/pass/host/port/code/name`, :14-25 — **no `mode` yet**), `FileSender.swift`
  (v0 sender; HELLO is sent *inside* `connect()` at :83-85; reply timeout is a hardcoded
  30 s default at `awaitReply(timeout:)` :156), `ClipApp.swift` (LaunchState routing;
  `onContinueUserActivity` + `onOpenURL` **already wired**, :31-40 — but `handle()` just
  overwrites `launch`; there is no repeat-invocation-equals-GO logic), `ClipSendView.swift`
  (invented UI, superseded per UX_SOURCE §5; `appStoreOverlay` pattern at :78-80; idle-timer
  hold at :93), `HotspotJoiner.swift`, `DiagLog.swift` (auto-uploads to
  `imelog/clipdrop-appclip`).
- **App Group entitlement already present on BOTH targets** (`AppClip.entitlements` and
  `Parent.entitlements` both carry `group.com.example.clipdrop`) and `ios/configure.sh`
  rewrites it — receive-phase plumbing needs no new entitlement work.
- `ios/project.yml` — 3 targets already source `SharedCore` + `SharedUI`; Lottie SPM wired.
  **No test target exists** (→ OQ5).

**Does NOT exist yet (create):**
- `ios/SharedCore/` is only a README — ROADMAP step 11 (move spike files into SharedCore +
  `PhotoStager`/`SendCoordinator`) is **not done** and is a prerequisite (P1 below).
- `ios/SharedUI` panel/tile views (`OSharePanelView`, `OShareDeviceTile`, …) — ROADMAP
  steps 9-10, not done; the tap-flow UI states render through them.
- `android/` is a README stub — ROADMAP steps 20-25 (Gradle project, Kotlin v0 receiver,
  service, LOHS controller, URL builder/QR) are prerequisites for every Android NFC step.
- `docs/INVOCATION_URL.md`, all `nfc/` and `tap/` Kotlin files, all receive-phase Swift files.

**Prerequisite chain (already planned elsewhere; not duplicated here):**
P1 = ROADMAP step 11 (SharedCore move) · P2 = ROADMAP steps 9-10 (SharedUI panel/tile) ·
P3 = ROADMAP steps 20-25 (Android scaffold → receiver → LOHS → URL/QR). NFC steps below state
which P they need; several are independent and can proceed in parallel.

---

## PART A — NFC tap flow

### N1. Freeze the invocation-URL grammar with `mode` `[on-box]`
*(= NFC §C Step 1, refined)*
- **Files:** create `docs/INVOCATION_URL.md`; edit `ios/AppClip/Invocation.swift` (or its
  post-P1 home `ios/SharedCore/Invocation.swift` — do P1 first to avoid editing a file that
  is about to move).
- **What:** document the full grammar
  `https://<domain>/s?ssid&pass&host&port&code&name&mode[&n][&bytes]`; `mode=recv` (default,
  today's behaviour = iPhone sends) / `mode=send` (Android sends, iPhone receives);
  `n`/`bytes` optional payload summary for the incoming-confirm sheet. Parser: add `mode`
  with default `.recv` so every existing URL keeps parsing (backward-compatible — the
  current init at `Invocation.swift:18-21` requires only ssid/pass/host/port/code).
- **Depends:** P1 (file location only).
- **Verify:** `rg -n 'mode' ios/SharedCore/Invocation.swift docs/INVOCATION_URL.md`; parser
  unit test per mode once OQ5's test target exists; `[CI]` compile.

### N2. `TapSession` state machine + `InvocationRouter` `[on-box]` `[CI]`
*(= NFC §C Step 2, reconciled with the real ClipApp.swift)*
- **Files:** create `ios/SharedCore/TapSession.swift`
  (`.launched → .picking → .ready → .transferring → .done`), `ios/SharedCore/InvocationRouter.swift`;
  edit `ios/AppClip/ClipApp.swift`, `ios/AppClip/ClipSendView.swift` (or its step-12
  successor `AppClipSendScreen.swift`).
- **What:** route BOTH existing delivery paths (`onContinueUserActivity` and `onOpenURL`,
  `ClipApp.swift:31-40`) through the router: first URL ⇒ `.launched`; same/updated URL while
  `.ready` ⇒ commit (GO); while `.picking` ⇒ ignore + toast. Today `handle()`
  (`ClipApp.swift:53-63`) blindly resets `launch` — that must become router-mediated so a
  second invocation cannot restart the screen. Keep the on-screen primary button wired to the
  *same* commit entry point (Route 3 free).
- **Depends:** N1.
- **Verify:** unit test — two invocations in `.ready` commit exactly once (needs OQ5);
  `[CI]` compile.

### N3. Route-0 sender side: withhold-HELLO tolerance + "tap again" state `[on-box]` `[CI]`
*(= iOS half of NFC §C Step 8b)*
- **Files:** edit `ios/SharedCore/FileSender.swift` (post-P1), `ios/SharedCore/SendCoordinator.swift`
  (created by P1), the send screen.
- **What:** split HELLO-reply waiting out of the connect happy path:
  `connect()` currently sends `HI:` and immediately awaits the reply with the default 30 s
  timeout (`FileSender.swift:83-85`, `:156`). Add `helloReplyTimeout` constant (~120 s) used
  ONLY for the HELLO reply, and a `waitingForSecondTap` callback fired after `HI:` is written
  so the UI can show the tap-again state while the Android receiver deliberately withholds
  `OK` until GO. **No wire change** — PROTOCOL.md step 2 lets the receiver reply whenever it
  chooses. DONE-reply timeout stays 30 s; connect timeout stays 20 s.
- **Depends:** P1; N2 (state machine consumes the callback).
- **Verify:** `rg -n 'helloReplyTimeout|waitingForSecondTap' ios/SharedCore`; on-box loopback:
  run a copy of `tools/reference_receiver.py` modified with a `--hold-hello <seconds>` flag
  (test-rig only, reference file itself stays frozen) and confirm `tools/mimic_sender.py`
  semantics match; `[CI]` compile.

### N4. "Tap again to send" UI state — O+ copy extraction FIRST `[on-box]`
- **Files:** edit `docs/UX_SOURCE.md` (add extracted string), then the send screen + panel model.
- **What:** UX_SOURCE §4 (read in full this session) contains **no** "tap again" string.
  Constraint 1 (ROADMAP :12-14) requires extracting a real O+ string from
  `/root/agent-work/projects/oneplus_share_fixed/res/values/strings.xml` before rendering the
  state — grep it for tap/touch/`碰一碰`-style keys first. If the decompile genuinely has none
  → OQ1 (user decision), do not invent copy silently.
- **Depends:** N3, P2 (panel exists to host the state).
- **Verify:** the string appears in UX_SOURCE.md with its resource key BEFORE any Swift
  references it: `rg -n '<new key>' docs/UX_SOURCE.md ios/SharedUI/OShareStrings.swift`.

### N5. Parent app handles every invocation `[on-box]` `[CI]`
*(= NFC §C Step 5)*
- **Files:** edit `ios/Parent/ParentApp.swift` (today a stub, per UX_SOURCE :14) + the
  ROADMAP-step-14 parent views.
- **What:** the parent uses the same `InvocationRouter`/`TapSession` and the same send screen
  (S2: "the full app must handle all invocations"). Without this, installing the app breaks
  the tap flow (NFC §A Q3a).
- **Depends:** N2; ROADMAP step 14.
- **Verify:** `rg -n 'InvocationRouter' ios/Parent ios/AppClip` shows both; CI builds the
  `ClipDrop` scheme.

### N6. Android: role UI + `TapSessionController` `[on-box]`
*(= NFC §C Step 6)*
- **Files:** `android/app/src/main/java/io/clipdrop/receive/tap/ShareRole.kt`,
  `.../tap/TapSessionController.kt`; edit the home screen from ROADMAP step 27.
- **What:** explicit **Send** / **Receive** actions; controller owns
  role → LOHS up → port/code → URL → arm emitter → disarm. **Send stays disabled with an
  honest explanation until D-NFC1** (NFC §C Step 12).
- **Depends:** P3.
- **Verify:** `cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest`.

### N7. Android: URL builder gains `mode`/`n`/`bytes` `[on-box]`
*(= NFC §C Step 7, extends ROADMAP step 25)*
- **Files:** `.../invocation/InvocationUrlBuilder.kt`, `InvocationPayload.kt`, test.
- **What:** emit exactly the N1 grammar; round-trip unit test incl. spaces/`&` in SSID.
- **Depends:** P3 (step 25), N1.
- **Verify:** `./gradlew :app:testDebugUnitTest`.

### N8. Android: HCE Type-4 NDEF emitter — the make-or-break `[on-box]` code, `[device]` proof
*(= NFC §C Step 8; canonical per ROADMAP step 26 preamble :1003-1009)*
- **Files:** `.../nfc/NdefHostApduService.kt`, `.../nfc/Type4NdefEmulator.kt`,
  `.../nfc/NdefUrlRecord.kt`, `android/app/src/main/res/xml/apduservice.xml`; manifest edits
  (`NFC` permission, service with `android:permission="android.permission.BIND_NFC_SERVICE"`,
  `HOST_APDU_SERVICE` intent filter).
- **What:** SELECT-by-AID `D2760000850101`, CC file `E103`, NDEF file `E104`, `ReadBinary`
  paging; payload = **one** RTD-`U` URI record (single record — Safari-fallback suspect #1,
  NFC §A Q1). Emulator is pure-JVM-testable behind the service.
- **Depends:** N7 (URL to emit); P3 only for wiring into the session controller.
  The `Type4NdefEmulator`/`NdefUrlRecord` classes themselves have **no** Android-scaffold
  dependency and can be built + unit-tested first.
- **Verify (on-box):** unit tests drive `processCommandApdu` with a recorded APDU script and
  byte-compare CC/NDEF responses against the NFC Forum T4T layout.
  **(device):** a second Android phone reading with `NfcAdapter` sees exactly our URL — proves
  the emulator before any iPhone is involved. Then iPhone tap-1 = risk R-NFC1.

### N9. Route-0 wiring: tap-2 detected on Android, GO gates the HELLO reply `[on-box]` code, `[device]` proof
*(= NFC §C Step 8b, Android half)*
- **Files:** edit `.../tap/TapSessionController.kt` (phase machine
  `IDLE → ARMED (tap 1) → GO (tap 2) → TRANSFER`, fed by the AID-select callback, with a
  debounce window — R-NFC8), edit `.../protocol/ClipDropReceiver.kt` + `ReceiverService.kt`
  (a `goGate` latch: after validating `HI:<code>`, suspend before writing `OK` until GO).
  Frozen v0 untouched: the receiver may answer whenever it likes.
- **What:** phase transitions visible in UI + DiagLog (never silent — R-NFC8 failure mode is
  a transfer starting on tap 1).
- **Depends:** N6, N8, P3 (steps 21/23).
- **Verify (on-box):** JVM test drives synthetic AID selects → exactly one GO;
  `python3 tools/mimic_sender.py` against the JVM receiver blocks on HELLO and completes only
  after a simulated tap 2. **(device):** DiagLog shows `waiting → HELLO ok → files sent`, no
  banner, no scan sheet.

### N10. Physical NTAG215/216 tag fallback `[on-box]` + `[device]` `[user]`
*(= NFC §C Step 9 + ROADMAP step 26 file list :1013-1017)*
- **Files:** `.../nfc/NfcTagWriter.kt`, `.../nfc/NfcWriteActivity.kt`, reuse `NdefUrlRecord.kt`
  from N8; `NdefUrlRecordTest.kt`.
- **What:** rewrite a physical tag at arm time with the same URL (tag content is per-session
  because LOHS credentials are OS-generated — NFC §A Q4). First-class fallback if HCE→iOS
  fails (R-NFC1). Limitation: no tap-2 detection on a passive sticker → Route 1/3 there.
- **Depends:** N7; N8's record builder.
- **Verify:** `NdefUrlRecordTest` byte-compares writer output against the HCE emulator's NDEF
  file. Hardware: needs NTAG215/216 stickers (→ OQ7).

### N11. Route-2 portal probe, then conditional Core-NFC re-reader `[user]` `[Mac]` `[device]`
*(= NFC §C Steps 3-4, unchanged — §C suffices; summary only)*
Portal check whether *NFC Tag Reading* is offerable on the **clip's** App ID (doc-silent,
R-NFC3); only if yes, create `ios/SharedCore/SecondTapReader.swift` (`NFCNDEFReaderSession`,
started only in `.ready`; mutually exclusive with Route-1 background reading). Record result
in `docs/MAKE_OR_BREAK.md`. Nothing on-box.

### N12. Device rigs + size gate
*(= NFC §C Steps 10, 11, 14 — §C suffices; not repeated)*
Local Experience registration + Control-Center NFC reader (`docs/DEVICE_TEST.md`) `[device]`
`[user]`; second-tap route matrix appended to DEVICE_TEST.md `[device]`; CI assertion that the
thinned clip is **< 15 MB** `[CI]`/`[Mac]` (the 100 MB tier is unavailable because our URL
needs query params — NFC §A Q1; receive-phase code in Part B counts against the same budget,
so re-measure after R4/R5 land in the clip target).

---

## PART B — iPhone RECEIVE via the App-Group handoff (ROADMAP constraint 7)

**Structural fact that orders this whole part:** *how the bytes reach the iPhone* is gated on
**D-NFC1** (`docs/NFC_FLOW_ROADMAP.md` §A Q4: iPhone-receives flips the TCP roles — iOS
`NWListener` + Android dials out, or a v1 pull verb; both are declared protocol changes and
need an explicit user decision; v0 stays frozen). Everything EXCEPT the wire transport —
container plumbing, preview UI, install-to-keep, full-app import — is buildable now against an
injected-bytes fake and is sequenced first.

### R1. `AppGroupStore` — the shared container contract `[on-box]` `[CI]`
- **Files:** create `ios/SharedCore/AppGroupStore.swift`; create `docs/APP_GROUP_HANDOFF.md`.
- **What:** wraps
  `FileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.com.example.clipdrop")`
  (placeholder rewritten by `ios/configure.sh`; entitlement already on both targets —
  verified this session). Layout: `Inbox/<sessionID>/files/*` + `Inbox/<sessionID>/manifest.json`
  (sender name, date, per-file name/mime/size, per-file sha? — **no**: v0 has no integrity
  field; manifest mirrors META fields only). Writes are temp-then-atomic-rename, mirroring
  PROTOCOL.md's per-file atomicity. `docs/APP_GROUP_HANDOFF.md` records the layout as the
  clip↔full-app contract (they may be different versions of the code).
- **Depends:** P1 (SharedCore exists).
- **Verify:** unit tests for manifest round-trip + atomic-write against a temp dir standing in
  for the container (the real container URL only resolves on device); `[CI]` compile.

### R2. `ReceiveCoordinator` with a pluggable byte source `[on-box]` `[CI]`
- **Files:** create `ios/SharedCore/ReceiveCoordinator.swift`,
  `ios/SharedCore/ReceiveByteSource.swift` (protocol: async stream of
  (meta, byte-chunks) — deliberately shaped like v0 META+raw so the eventual D-NFC1 transport
  drops in without touching the UI or store).
- **What:** drives `incoming → previewing → stored → handedOff` states; enforces the same
  caps as PROTOCOL.md Limits (64 KiB control, 4 GiB size, 10000 files, 255-byte sanitized
  names — reuse the sanitizer rules verbatim) so the iPhone side never becomes the lax one;
  writes through `AppGroupStore`.
- **Depends:** R1.
- **Verify:** unit test with a `FakeByteSource` streaming two files + a truncated third →
  exactly two committed, no partial under a real name.

### R3. Wire transport — **GATED, build nothing until D-NFC1** `[user]`, then `[on-box]` `[CI]` `[device]`
- **Files (option i):** `ios/SharedCore/FileReceiverListener.swift` (`NWListener` on the
  hotspot subnet implementing the v0 receiver algorithm, PROTOCOL.md :79-97) + Android-side
  dial-out sender. **Files (option ii):** protocol v1 work — Phase 11 territory.
- **What:** D-NFC1 decision first (NFC §C Step 12). Until then the Android **Send** button
  stays disabled (N6) and R2's coordinator is exercised only by the fake source.
- **Verify:** post-decision: loopback test of the chosen listener against
  `tools/mimic_sender.py` (option i keeps the v0 frames byte-identical, so the existing
  Python sender is the test vector).

### R4. Clip receive-preview screen `[on-box]` `[CI]` `[Mac]` `[device]`
- **Files:** create `ios/AppClip/AppClipReceiveScreen.swift`; edit the router (N2) to route
  `mode=send` invocations here; edit `ios/AppClip/ClipApp.swift` switch.
- **What:** O+ panel shell (P2 views) in "incoming" state: sender tile + UX_SOURCE §4 copy —
  the accept/decline strings **exist**: `receive_ack_message_one`
  ("%1$s would like to send you %3$s files including "%2$s". %4$s files in total"),
  `Accept`/`Decline`, `Pending`, `%1$s received` for progress. Preview received images with
  QuickLook/`Image` from the container (system frameworks, no size cost). After store:
  the install offer — reuse the exact `appStoreOverlay` +
  `SKOverlay.AppClipConfiguration(position: .bottom)` pattern from `ClipSendView.swift:78-80`
  (Apple system UI, not invented UI). Any *caption* text above it needs an O+ source → OQ6.
  Keep idle-timer hold during receive (same rationale as `ClipSendView.swift:91-93`).
- **Depends:** R2, N2, P2; transfer only live after R3.
- **Verify:** `[CI]` compile; screenshot vs UX_SOURCE on Mac/simulator with the fake source;
  real receive is `[device]` + R3.

### R5. Full app: inbox import → Photos/Files `[on-box]` `[CI]` `[device]`
- **Files:** create `ios/Parent/ReceiveInboxView.swift`,
  `ios/SharedCore/InboxImporter.swift`; edit `ios/Parent/Info.plist`
  (`NSPhotoLibraryAddUsageDescription` — add-only PHPhotoLibrary access); supersede ROADMAP
  step 14's `ReceivePlaceholderView.swift` (keep the file until this lands, then replace).
- **What:** on parent-app launch (and foreground), scan `Inbox/*` sessions via
  `AppGroupStore`; images/videos → `PHPhotoLibrary.shared().performChanges` add-only; other
  mime → app Documents + share-sheet export to Files; delete the inbox session only after the
  save is confirmed; show per-session result with O+ copy (`%1$s received`). This is the
  "full app reads the container and saves" half of constraint 7 (ROADMAP :37-42).
- **Depends:** R1; ROADMAP step 14 shell.
- **Verify:** `[CI]` compile; unit test importer against temp-dir container; the actual
  Photos save + real clip→app handoff (install replaces clip, container persists) is
  `[device]` — add cases to `docs/DEVICE_TEST.md`.

### R6. Receive diagnostics `[on-box]`
- **Files:** touch `ios/SharedCore/ReceiveCoordinator.swift`, `ios/Parent/ReceiveInboxView.swift`.
- **What:** every phase (source connect, per-file commit, container write, import result)
  logs via the existing `DiagLog` (endpoint `imelog/clipdrop-appclip` already live,
  `DiagLog.swift:8`); flush after hotspot teardown exactly as the send path does. No new
  infrastructure.
- **Verify:** `rg -n 'DiagLog' ios/SharedCore/Receive* ios/Parent/ReceiveInboxView.swift`;
  runtime: `curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-appclip`.

### R7. Device test additions `[device]` `[user]`
- **Files:** edit `docs/DEVICE_TEST.md` / `docs/FULL_DEVICE_TEST.md` (ROADMAP step 31).
- **What:** combination-3 (full app receives) and combination-4 (clip receives → preview →
  install → full app finds the inbox) rows; the R-NFC6 product behaviour (preview + install
  prompt vs app-required) per OQ4's answer.

---

## Buildable ON THIS BOX now (no Mac, no device, no user input)

In dependency order: **P1** (SharedCore move) → **N1, N2, N3** (URL grammar, TapSession,
sender withhold-tolerance) → **R1, R2** (AppGroupStore + ReceiveCoordinator with fake source)
→ **N8's `Type4NdefEmulator`/`NdefUrlRecord` + APDU unit tests** (pure JVM, no Android
scaffold needed) → with P3 done: **N6, N7, N9, N10** (Kotlin session controller, URL builder,
GO-gate, tag writer) → **R6**. Swift compile proof remains `[CI]` (push needs user approval +
git-push-proxy). Everything tagged `[Mac]`/`[device]`/`[user]` above is not claimable from
this box.

---

## OPEN QUESTIONS / DECISIONS FOR THE USER

1. **OQ1 — "Tap again to send" copy.** UX_SOURCE §4 has no such string. I will first grep the
   O+ decompile (`res/values*/strings.xml`) for one (N4); if none exists, you must approve
   either a specific O+ string repurposed or a one-line addition — inventing it silently is
   forbidden by constraint 1.
2. **OQ2 — D-NFC1 (iPhone-receives wire direction).** Option (i) iOS `NWListener` + Android
   dials out (v0 frames unchanged, only the TCP connect direction flips) vs option (ii) v1
   pull verb (unfreezes v0). R3/N6-Send are blocked on this. My recommendation: option (i) —
   it keeps every v0 byte and the Python test vectors intact.
3. **OQ3 — Route-2 portal check.** 5-minute check in the Developer portal: is *NFC Tag
   Reading* offerable on the clip's App ID? (NFC §C Step 3; do not build `SecondTapReader`
   before this.)
4. **OQ4 — Combination 4 product call (R-NFC6).** Clip receive ships as preview +
   "Install to keep" (this plan's default), or is declared app-required?
5. **OQ5 — iOS unit-test target.** `ios/project.yml` has no test target; N1/N2/R1/R2
   verification wants one (`ClipDropTests`, sources `[Tests, SharedCore]`). Approve adding it?
   (Pure XCTest, CI-run, no product impact.)
6. **OQ6 — Install-offer caption.** The overlay itself is Apple system UI; any caption line
   above it ("Install ClipDrop to keep these") has no O+ source string. Same options as OQ1.
7. **OQ7 — Hardware.** NTAG215/216 rewritable stickers for the N10 fallback, plus the second
   Android NFC phone for N8's device proof.

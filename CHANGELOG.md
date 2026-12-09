# Changelog

- Records the true final Xcode CI boundary: GitHub run 34709451268 passed at head `32ff387de6547ba0bdedefd1e76a671e504e9cbb`; generated metadata assertions printed launch dictionaries, all four orientations, App Clip local-network true, and both App Clip prompt flags false; unsigned App Clip and parent+embedded builds passed; 26 tests passed with 0 failures; 14 screenshots uploaded with byte-identical payload hashes to the prior visually inspected set. Node20, launch configuration, and interface-orientation warnings are gone; only informational AppIntents metadata-skip lines remain. Android build, signed-device App Clip invocation, real NFC/hotspot transfer, and production AASA remain unverified/not authorized.

- Records the true final ClipDrop Xcode CI boundary: GitHub run 34709451268 passed at 32ff387de6547ba0bdedefd1e76a671e504e9cbb with generated metadata assertions, unsigned App Clip and parent plus embedded clip builds, 26 tests with 0 failures, and 14 screenshot upload with byte-identical payload hashes to the prior visually inspected set. Node20, launch configuration, and interface-orientation warnings are gone; only informational AppIntents metadata-skip lines remain. Android build, signed App Clip invocation, real NFC/hotspot transfer, and production AASA remain unverified.

- 2026-12-09 22:20 Android: new "Show QR code" button under "Receive from iPhone". It shows the same link as the NFC tag as a QR code (layout taken from O+ Connect's QR dialog) and starts the Wi-Fi right away, because scanning a QR can't tell the phone anything. A grey line under the Wi-Fi options now says whether this phone can use Wi-Fi Aware (used first) or uses Wi-Fi Direct. Built, 50 checks pass, lint clean; not yet tried on the emulator.

- 2026-12-09 22:15 Android code check (lint) is clean: 51 errors fixed, 0 left. Two were real bugs: the little vibration on an NFC tap never worked (the app was missing the vibrate permission, and the error was hidden), and the app asked for precise location without also asking for approximate location, which Android 12 and later require together. Also: the Wi-Fi Direct, Wi-Fi Aware and hotspot steps now check the nearby-devices / location permission themselves and say so if it is missing; the Quick Settings tile uses the AndroidX helper that picks the right Android 14 call; the glow and ripple effects say clearly that they only run on Android 13 and up. 50 checks pass; not yet run on the emulator.

- 2026-12-09 22:00 The count now says what was really sent: "3 photos" only when every file is a photo, "2 videos" when every file is a video, otherwise "3 files". Before, the iPhone said "3 photos received" even when one file was not a photo. The iPhone checks the real file types when the transfer finishes; the Android also tells the iPhone up front ("kind" in the link) so the "wants to send…" line is right before Accept. The iPhone send screen ("3 photos sent") uses the same rule for what you picked. Android checks pass (50); the iPhone part is not built yet (needs the Mac build on GitHub).

- 2026-12-09 21:30 Android fixes from the emulator test: the main screen now scrolls on small screens; if the iPhone gives up just as you tap Accept, the app no longer gets stuck on "Receiving…" (it ends the request and is ready again); after a transfer, Wi-Fi Direct starts again reliably (it now waits for the old network to close first, and retries once); opening the app while a "Receive files?" request is waiting shows the receive sheet, and the status line no longer repeats the request; a request nobody answers now says "No answer — the request expired"; the app is called ClipDrop everywhere (permission dialogs, settings, share sheet). Built + 49 checks pass; not yet re-run on the emulator.

- 2026-12-09 20:30 New test setup for the Android app: a GitHub Android emulator session driven by hand from the box (one tap at a time, a screenshot after each), with a stand-in iPhone that sends files to the app so the "Receive files?" prompt, progress and saving can be tried without phones. Started by hand only.

- 2026-12-09 19:30 Testing without phones. Android: 9 new checks for the receive prompt (Accept, Decline, stop during a transfer, what a late-opened screen shows); 46 checks pass. A code check (lint) found that the "does this phone have Wi-Fi Aware" test was marked Android-14-only although it runs on Android 10 and up; it now works on every version, and Wi-Fi Aware checks the nearby-devices permission right before it starts. iPhone, in the Simulator with every tap done by hand: the App Clip sent 2 photos to a stand-in Android ("Sent") and received 3 files ("3 photos received"); its log shows the new start check choosing Wi-Fi Direct, as it should without Wi-Fi Aware. Still not tested: Wi-Fi Aware itself (needs real phones) and the Android receive screens on a running Android.

- 2026-12-09 17:50 One check at the start decides how the phones connect: Wi-Fi Aware only when both phones have it and are already paired, otherwise Wi-Fi Direct. Only that one way is tried, so a transfer never fails on one and then starts over on the other.

- 2026-12-09 17:30 Wi-Fi Aware as the main way to connect, with the Wi-Fi Direct network as the backup (first piece). Android publishes ClipDrop over Wi-Fi Aware and shows a pairing code the first time; the iPhone app and App Clip try a paired Wi-Fi Aware connection first and fall back to joining the network. A small "Pair with Android" button appears on iPhones that support Wi-Fi Aware. Android built + tested here; iPhone side compiles in CI only; not yet tried on phones (needs the Apple Wi-Fi Aware capability and an Android with Wi-Fi Aware pairing).

- 2026-12-09 16:40 Android: new setting "Wi-Fi for iPhone transfers" — start it when an iPhone taps (saves battery, default) or keep it on all the time (connects faster). The "Receive files?" prompt now uses the receive card the app already had (floating card when "Display over other apps" is allowed, otherwise a pop-up notification that opens the receive sheet), with live progress, a working stop button, and Open for the received file. Wi-Fi Aware was looked into and not added: the iPhone side needs an Apple-approved permission and a one-time pairing step. Built + 36 tests pass; not yet tried on phones.

- 2026-12-09 16:10 Android "Receive from iPhone" (tap to receive, piece 3): one on/off setting (app button + Quick Settings tile, re-armed after reboot) keeps ClipDrop listening; while idle it puts a fresh session in the NFC tag (Wi-Fi Direct name "DIRECT-xy-<phone>", password, code, ports, session ID) with no Wi-Fi started; when an iPhone reads the tag the phone starts that Wi-Fi Direct network and its listeners, asks Accept/Decline, saves, then re-arms with new values. Also fixed the Android app not compiling (launcher pointed at a class that never existed). New log stream imelog/clipdrop-android. Built + 35 JVM tests pass; NOT yet tried on real phones.

- 2026-12-09 iPhone screens rebuilt to the approved design: send screen with photo thumbnails above a filling ring and a green "Sent"; receive screen with the dark banner (offer → "42% received" → "ClipDrop Complete") and thumbnails above the ring; app Home "Ready to Send" with Files | Photos (dimmed until the phones touch). Picker fallback button now says "Choose Photos".

- 2026-12-08 20:40 Design (mockups only, no app change): docs/design/ios-flows/ — 17 screens for full-app home/send, clip send, receive banner, saving received photos (install card, reminder notification, welcome, Received list), plus DESIGN_FLOWS.md with decisions, Android receive-by-default + tap/QR session-ID plan, and open questions.

- 2026-12-08 17:55 Final test run: brought Codex reliability fixes into claude/appclip-sim-transfer; send tests wait 30 s (not 2 s) for the fake hotspot join; send UI test saves a screenshot + screen labels when the picker does not open by itself.

- 2026-12-08 14:25 Harden ClipDrop transfer persistence, no-overwrite filenames, receive cleanup/deadlines and send cancellation; preserve production presentation; add 25 regressions and fail missing screenshot renders. Syntax and host protocol checks passed; Mac Swift/runtime/UI validation pending.

## 2026-09-12 — Final generated-metadata Xcode CI verification
- GitHub Xcode run 34709451268 succeeded at head `32ff387de6547ba0bdedefd1e76a671e504e9cbb`.
- Generated metadata assertions passed and printed empty `UILaunchScreen` dictionaries, four orientations for Parent/AppClip, App Clip `NSAllowsLocalNetworking=true`, and both `NSAppClip` prompt flags `false`.
- Unsigned App Clip build, unsigned parent plus embedded clip build, simulator suite 26 tests/0 failures, and 14 screenshot upload passed. Handoff reports the 14 screenshot payload hashes were byte-identical to the prior visually inspected set.
- Verification boundary: Node20, launch configuration, and interface-orientation warnings are gone. Only informational Xcode AppIntents metadata-skip lines remain; no AppIntents source usage was found and no supported Apple build-setting opt-out was recorded, so no unused AppIntents framework was added. Android build remained prohibited/not run; signed-device App Clip invocation, real Android-to-iPhone NFC/hotspot transfer, and production AASA remain unverified.

- Moves iOS launch/orientation and App Clip metadata into XcodeGen ownership after GitHub run 34708903795 proved the Node 24 action refresh was green but XcodeGen-generated plists still lost the checked-in launch/orientation and App Clip keys. `ios/project.yml` now defines complete Parent/AppClip/Spike generated plist contracts, and CI asserts them with PlistBuddy after generation. Local YAML contract validation and `git diff --check` passed; new GitHub Xcode CI is pending.

- Preserves generated iOS plist metadata under XcodeGen: complete Parent/AppClip/Spike info.properties now carry UILaunchScreen, all four orientations, and App Clip local-network/prompt metadata, with workflow PlistBuddy assertions after generation. GitHub run 34708903795 succeeded with 26 tests, 0 failures, and 14 screenshots while revealing why checked-in plist edits were discarded. Local YAML contract validation and git diff --check passed; new GitHub Xcode CI is pending.

## 2026-09-12 — XcodeGen plist contract assertions
- Recorded GitHub run 34708903795: `actions/checkout@v6` and `actions/upload-artifact@v6` ran successfully, 26 tests passed with 0 failures, and 14 screenshots uploaded; the prior Node 20 action warning was removed.
- Moved generated Parent, AppClip, and ClipDropSpike plist metadata into `ios/project.yml`, including `UILaunchScreen`, all four `UISupportedInterfaceOrientations`, App Clip local-network allowance, and disabled App Clip ephemeral/location prompts where applicable.
- Added a post-XcodeGen PlistBuddy assertion step in `.github/workflows/ios-build.yml` so CI fails before build if generated plist metadata is missing again.
- Verification boundary: local YAML workflow contract validation PASS; `git diff --check` PASS. New GitHub Xcode CI remains pending; device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

- Refreshes the iOS CI workflow for GitHub Actions Node 24 by moving checkout to `actions/checkout@v6` and screenshot upload to `actions/upload-artifact@v6`, and adds native `UILaunchScreen` plus all four supported orientations to the parent app and App Clip Info plists. Python `plistlib` parsed both plists and `git diff --check` passed; GitHub Xcode CI rerun is pending.

- Refreshes the iOS CI workflow for GitHub Actions Node 24 by moving checkout to actions/checkout@v6 and screenshot upload to actions/upload-artifact@v6, and adds native UILaunchScreen plus all four supported orientations to the parent app and App Clip Info plists. Python plistlib parsed both plists and git diff --check passed; GitHub Xcode CI rerun is pending.

## 2026-09-12 — Node 24 actions and iOS launch/orientation metadata
- Updated `.github/workflows/ios-build.yml` from `actions/checkout@v4` to `actions/checkout@v6` and from `actions/upload-artifact@v4` to `actions/upload-artifact@v6`.
- Added native `UILaunchScreen` plus Portrait, PortraitUpsideDown, LandscapeLeft, and LandscapeRight to `ios/Parent/Info.plist` and `ios/AppClip/Info.plist`.
- Verification boundary: Python `plistlib` parsed both plists and confirmed the launch-screen key plus all four orientations; `git diff --check` PASS. GitHub Xcode CI rerun remains pending; device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

- Records the successful Xcode 16.4 CI boundary: GitHub run 34708337801 passed at commit `dcdcef6319b28e3d91b2f70da3591823affff62c` with XcodeGen, unsigned App Clip and parent+embedded-clip builds, 26 simulator tests/0 failures, xcresult extraction, and 14 screenshot artifact upload. Main visually inspected all 14 screenshots; device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, and Android compile remain unverified/not authorized.

- Final Xcode 16.4 CI rerun passed after the NetworkReceiveByteSource cancellation/gate fix and explicit AppClipReverseConnector host conversion. Remaining gaps are signed-device App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA.

- Disambiguates AppClipReverseConnector host conversion for Xcode 16.4 after GitHub run 34708033784 confirmed the prior NetworkReceiveByteSource fix compiled and then failed on ambiguous init; the source now maps candidate hosts with an explicit NWEndpoint.Host closure. Host git diff --check passed; next GitHub rerun remains pending.

- Records the successful ClipDrop Xcode CI verification: GitHub run 34708337801 passed at dcdcef6319b28e3d91b2f70da3591823affff62c with XcodeGen, unsigned App Clip and parent+embedded-clip builds, 26 simulator tests with 0 failures, xcresult extraction, and 14 screenshot artifact upload. Screenshot visual inspection passed in main handoff; device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA remain unverified/not authorized.

## 2026-09-12 — Xcode 16.4 stream cancellation compatibility
- Updated `NetworkReceiveByteSource.events()` to remove the unsupported `AsyncThrowingStream(unfolding:onCancel:)` call and preserve cancellation through `withTaskCancellationHandler`.
- Added `ConnectionStartGate` so `@Sendable` `NWConnection` state callbacks resume the checked continuation at most once under a lock.
- Follow-up CI run 34708033784 confirmed the cancellation/gate fix compiled, then failed at `ios/AppClip/AppClipReverseConnector.swift:51` with Xcode 16.4 `ambiguous use of init`; `AppClipReverseConnector` now uses `request.candidates.compactMap { $0.host }.map { NWEndpoint.Host($0) }` with no signature or behavior change found by caller/owner review.
- Final CI boundary: GitHub macos-15/Xcode 16.4 run 34708337801 PASS at `dcdcef6319b28e3d91b2f70da3591823affff62c`; XcodeGen, unsigned App Clip build, unsigned parent app plus embedded clip build, simulator suite 26 tests/0 failures, xcresult extraction, and 14 screenshot artifact upload succeeded. Main downloaded and visually inspected all 14 screenshots; new send/receive states rendered with legible controls and no observed clipping. Device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

- Adds the Bridge Share Android launcher UI: launcher icon opens a translucent Send/Receive card, Send uses Android's document picker and existing sender path, Receive permission-gates and starts the existing receiver path, and diagnostics move behind non-exported `MainActivity`. Static checks passed; Android compile/APK/device/UI/NFC validation remains pending.

## 2026-09-12 — Bridge Share Android launcher UI
- Added `BridgeShareLauncherActivity` as the launcher surface: a compact Bridge Share-styled translucent bottom card with only Send and Receive, leaving developer diagnostics out of the launcher path.
- Send uses `ACTION_OPEN_DOCUMENT`, handles single and multiple selections, no-op cancel/empty selections, URI deduplication, and the existing max-file limit before calling `ClipDropService.startSending`. Receive requests the needed nearby-Wi-Fi/location permission and then calls the existing `ClipDropService.start` path. Startup failures display user-facing errors.
- Retained `MainActivity` as an internal non-exported diagnostics/control surface. App, tile, and sharesheet branding now present as Bridge Share and were swept into existing HEAD `98f53d6` by a prior finalize.
- Verification boundary: static checks 17/17 PASS; `git diff --check` PASS. Android compilation, APK build, physical device launcher UI, document picker, transfer, and NFC/App Clip testing were not authorized or run.

- Adds Android-to-iPhone v0 streaming through direct and authenticated reverse sockets, routes App Clip receive mode, closes acknowledgment/atomicity/lifecycle gaps, freezes the v1 handshake transcript and record envelope, and makes production identity substitution complete. Host protocol/vector/XML/shell checks passed; Android/Xcode/device validation remains pending.

## 2026-09-12 — Bidirectional ClipDrop source transport and v1 transcript
- Implemented source-side protocol-v0 Android-to-iPhone receive sub-mode with Android Sharesheet entry, foreground-service/hotspot direct and authenticated reverse listeners, atomic one-shot offer claim, Android streaming sender, iOS pull-based/backpressured receive source, App Clip `mode=send` routing, and final-OK only after coordinator count/byte/atomic-commit validation.
- Closed lifecycle/protocol/config gaps: central 10-second generation-checked teardown, protocol-v1 plaintext client-init, role binding, finished proofs, encrypted TCP record envelope, updated golden vectors, and `ios/configure.sh` replacement of real Team ID, bundle root, and production domain across iOS/App Group/AASA plus Android domain.
- Verification boundary: `tools/test_protocol.py` PASS; `protocol_v1_vectors.py --check` PASS; XML parse PASS; shell syntax PASS; `git diff --check` clean. Android compilation was explicitly unauthorized; `xcodebuild` and `swiftc` are unavailable here; Android/JVM new sender test execution, Swift/Xcode compile, signed device/UI/NFC/hotspot transfer, and production AASA hosting remain unverified. Next action: run `./ios/configure.sh <TEAM_ID> <BUNDLE_ROOT> <DOMAIN>` after the real values are supplied.

- Freeze protocol-v1 authenticated-encryption spec in docs/PROTOCOL.md (Suite 1: X25519 + HKDF-SHA256 + ChaCha20-Poly1305, counter nonces), superseding the TLS-PSK stub, and update docs/JOURNAL.md with session state and device-test/crypto findings

- Add Android v0 hotspot receiver: ClipDropService (connectedDevice FGS with Accept/Decline consent), ClipDropHostController (LocalOnlyHotspot + code + server bring-up), and MediaStoreSink for atomic file publish.

## 2026-09-12 — Receive path fails closed without transport or App Group storage
- Production parent-app invocation receives no longer complete through a zero-file `FakeByteSource`. Unavailable real receive transport now uses `UnavailableByteSource`, which throws before any event, and `ReceiveCoordinator` rejects a missing `AppGroupStore` before consuming a source or reporting DONE.
- Added tests for unavailable transport and missing App Group storage while preserving the existing fake-source success and truncation coverage.
- Verification boundary: source/readback assertions PASS; protocol-v0 Python suite PASS; protocol-v1 golden vector check PASS; `verify_fixes` 13/13 PASS; `git diff --check` PASS. Swift/Xcode compile and tests were not run on this box; Android/APK compilation remains unauthorized. Real receive transport R3/D-NFC1, protocol-v1 byte-frozen transcript proof, real Apple/team/bundle/domain/AASA values, signed-device App Clip, Android callback, physical UI, and end-to-end transfer remain unverified.

## 2026-08-12 — iOS reverse-connection infrastructure and App Clip safety cleanup
- Split connection establishment from `FileSender`; the coordinator now creates a fresh provider per attempt so cancellation and **Try again** cannot reuse a terminal listener.
- Added a single-connection App Clip `NWListener` provider and a nonpersistent, exact-origin `WKWebView` bootstrap client. Bootstrap bytes remain opaque and must come from the future authenticated Android/iOS session contract; the active App Clip is not wired to this provider yet.
- Made the App Clip chooser send-only, removed the unused duplicate send screen, removed the photo-library permission text, added only `NSAllowsLocalNetworking`, and removed the whole-file `Data` staging fallback.
- Diagnostics now persist a bounded queue, retry automatically until HTTP 2xx, flush on the next launch, use `/imelog/clipdrop-appclip-reverse`, and redact connection/session/file identifiers.
- Local verification: XML/plist parsing, `git diff --check`, call-site/security scans, and a live collector POST/GET round trip passed. Swift compilation and signed App Clip/UI behavior remain unverified because this box has no Swift/Xcode toolchain or attached Apple devices.

- Logs the first green macOS CI run: App Clip, parent app + clip embed, and ClipDropTests all compile.

- Update JOURNAL with green CI test+screenshot run, screenshot fidelity findings, and the ImageRenderer ScrollView/Lottie snapshot limitations

- Updates the ClipDrop task journal with Phase 0 (Android fork builds green) state and the Phase 1 next step.

- Update task journal to Phase 1 GREEN with verified protocol-core test results and the Phase 2 next step

## 2026-08-04 — First CI compile verification GREEN (steps 4–5)
- ParentApp is now the real O+ routing host; send stack (FileSender/HotspotJoiner/ClipSendCoordinator) moved to SharedCore; offersInstall flag.
- Parent home = the O+ share/discovery panel (O+ has no launcher; per user steer, rebuilt from decompile).
- Added placeholder AppIcon (full-app target requires it; clip does not).
- CI (ios-build.yml): added build-for-testing step. Run 30943395329 GREEN: App Clip + parent app + clip embed + ClipDropTests all COMPILE on macOS. Compile-verified only; tests not yet executed, UI not yet rendered.


- Adds the iPhone receive spine — app-group inbox store with atomic file writes and manifest, v0-shaped byte-source protocol with a fake source, a receive coordinator enforcing protocol limits, a Parent receive view, and unit tests covering sanitizing, atomic commit, and truncated-transfer handling.

## 2026-08-04 — Receive spine R1/R2/R6 (step 3)
- ios/SharedCore/AppGroupStore.swift: group container layout (Inbox/<session>/files + manifest.json), atomic ReceiveFileWriter, PROTOCOL.md name sanitizer, manifest r/w. + docs/APP_GROUP_HANDOFF.md.
- ios/SharedCore/ReceiveByteSource.swift: v0-shaped event protocol + FakeByteSource (truncated-tail mode).
- ios/SharedCore/ReceiveCoordinator.swift: @MainActor receive driver, enforces PROTOCOL.md Limits, atomic per-file commit, emits OShareReceiveScreenState, DiagLog (R6).
- ios/Parent/ReceiveRootView.swift: wires OShareReceiveScreen to the coordinator.
- ios/Tests/ReceiveTests.swift: sanitizer/atomic/manifest + 2-of-3-on-truncation + all-complete-done.
- Moved DiagLog.swift AppClip→SharedCore (Parent target needs it). Compile-UNVERIFIED (no Mac).


- Adds a ClipDropTests unit-test target with tests for Invocation parsing, InvocationRouter routing, TapSession.commitGo idempotency, OShareTransferState status/progress mapping, and TapPhase-SendPhase parity.

## 2026-08-04 — ClipDropTests target + pure-map tests (step 2)
- Added ClipDropTests (bundle.unit-test) target + ClipDrop scheme test action to ios/project.yml.
- ios/Tests/CoreInvocationTests.swift: Invocation parsing, InvocationRouter routing, TapSession.commitGo idempotency (N2).
- ios/Tests/UIStateTests.swift: OShareTransferState.statusText→OShareStrings + ringProgress; TapPhase↔SendPhase parity. COMPILE-UNVERIFIED (no Mac).


- Rebuild the O+ share leaf views from decompiled COUI values — borderless `.plain` button, receive alert-dialog accept surface, status text sourced only from OShareTransferState, and corrected section-label/install-card type sizes.

## 2026-08-04 — UI design-debt batch (step 1 of fable next-steps)
- OShareButton `.plain` = real Widget.COUI.Button.Large.Borderless (label ?couiColorLabelPrimary, disabled couiBtnSecondaryTextColorDisable) — Decline/Cancel no longer bare text.
- Receive accept surface rebuilt as the O+ receive.xml COUI alert dialog (164² thumbnail + receive_ack_message + Accept/Decline on 22pt coui_color_surface, scrimmed), replacing the tip-card.
- Removed free-form `statusLine`; UI status now sourced only from OShareTransferState (§4 enum); added `waitingForSecondTap` hint flag; coordinator diagnostics → DiagLog.
- Section labels → couiTextAppearanceSmallButton (12sp medium); install-card title → 18sp medium (IntroTitleStyle).
- New tokens: labelPrimary, labelPrimaryDisabled, dialogSurface, dialogContentText, sectionLabel/introTitle fonts, receiveThumbSize/receiveThumbMarginBottom/dialogCornerRadius.
- Files: OShareTokens, OShareButton, OShareDeviceListView, OShareInstallOfferCard, OShareUIState, OShareSendScreen, OShareReceiveScreen, ClipSendCoordinator. Compile+visual UNVERIFIED (no Mac).


- 2026-08-04: Add docs/PLAN_NFC_RECEIVE_STEPS.md — ordered file-level implementation plan for the NFC tap flow (N1–N12: mode grammar, TapSession/InvocationRouter, Route-0 withhold-HELLO sender tolerance, Android HCE Type-4 emitter + GO-gate, NTAG fallback, Route-2 probe, device rigs/size gate) and iPhone receive via App-Group handoff (R1–R7: AppGroupStore, ReceiveCoordinator with pluggable byte source, D-NFC1-gated wire transport, clip preview screen, full-app inbox import, diagnostics, device tests), reconciled against the built ios/SharedUI + AppClip send spike; journal updated.

- Add ClipDrop scaffold: README, task journal, iOS App Clip send-flow spike, make-or-break spec, AASA template, and deferred Android receiver notes

- Add docs/IOS_IMPL_PLAN.md with per-item implementation plans for all 21 iOS checklist items and update the journal's next-step tracks.

- Update JOURNAL.md NEXT STEP to reference the ordered EXECUTION_PLAN A0–A6 on-box steps

- Add ClipDrop iOS checklist, implementation plan, research findings, PROTOCOL.md v0, and Python protocol tools (reference receiver, mimic sender, tests)

- Harden protocol receiver with frame/size limits, read timeout, streamed-to-disk writes, and 0-file support; document the limits as normative

- Harden the reference receiver and mimic sender (atomic .part rename, name sanitization, MAX_FILES/bool-size rejection, constant-time code check) and document the v0 limits in PROTOCOL.md

- Reference receiver enforces required META index/count, byte-safe 255-byte name/dedupe caps, mime validation, and unique mkstemp temp files, with PROTOCOL.md and tests updated to match.

- Terminate the receiver subprocess when it fails to come up and drain its stderr in the protocol test; note per-file (non-transactional) atomicity in PROTOCOL.md.

- Document NFC-tag App Clip invocation via local experience and correct the docs that wrongly required a domain + AASA for it

- Add docs/ROADMAP.md with an 11-phase master build plan, D1–D6 decision points, and a corrected no-lockout protocol note.

- Adds ios/SharedUI (asset catalog, Lottie animations, tokens, strings, LottieView) plus tools/convert_oplus_vector_assets.py and docs/ASSET_POLICY.md, and wires SharedCore+SharedUI and lottie-spm into the three targets in ios/project.yml

- Add NFC tap flow and iPhone App-Group receive path as ROADMAP constraints 6 and 7, retarget step 26 to the HCE emitter with the tag writer as fallback, and record the merge in the task journal.

- Add docs/PLAN_NFC_RECEIVE_STEPS.md — ordered file-level plan for the NFC tap flow (N1–N12) and iPhone receive via App-Group handoff (R1–R7), with journal next-step update.

- Log OQ1–OQ7 decisions in docs/JOURNAL.md and update NEXT STEP to the P1→N3 build chain

- Add shared `Invocation`/`ShareMode` parsing (mode, n, bytes) and a 120 s HELLO-reply wait with a second-tap waiting callback in `FileSender`

- Fix receive sub-mode flag naming in DECISIONS.md and add the missing Combine import to TapSession.

- Adds a journal entry for the UI-first build plan and the five UX_SOURCE/token/asset gaps blocking Phase A

- Add OShareUIState state tree, the tipTitle font token, and four install-offer/receive strings, resolving UI plan gaps GAP-1 and GAP-2

- Render the real O+ plate and device glyph assets in OShareDeviceTile, replacing the SF Symbol placeholder and its invented sizing values

- Adds OShareDeviceListView, OShareTipCard, and OShareTipsContainer plus an optional device-tile subscript badge, and corrects the panel title bar's trailing margin.

- Fold Fable review4 into the O+ share leaf views: subscript badge angle now token-derived, explicit Foundation import, and stand-in/divergence notes for the device-row inset and Quick guide link font.

- Add O+ colorful button tokens and restyle the sharing-off CTA, plus coined clip_* picker/retry strings

- Switches the App Clip launched state from ClipSendView to the coordinator-driven ClipSendRootView

- Corrects O+ share button states, device tile badge geometry, dark-mode token values, and tip-link tap targets against the decompiled COUI sources

- Adds a JOURNAL entry capturing the design-review quick wins folded in and the six open structural design-debt items.

- Wrap O+ share send/receive screens in OSharePanelSheet with sheet bottom inset and no panel Spacer

## 2026-08-03 — Master project roadmap
- Added `docs/ROADMAP.md`: 11-phase dependency-ordered master build plan (iOS SharedUI from O+ Connect decompile, clip re-skin, parent app, Android receiver with exact PROTOCOL.md parity harness, redroid integration proof, device test, production hardening). Every step names exact files + verification + gating tag. Decision points D1–D6 recorded. Resolved stale MAX_BAD_HELLOS note (PROTOCOL.md no-lockout wins, tools/test_protocol.py:161-169).

## 2026-08-03 — Phase 1 iOS SharedUI foundation (ROADMAP steps 4–8)
- D1/D2 recorded in `docs/ASSET_POLICY.md` (copy-verbatim-for-private-builds; Lottie approved).
- New `tools/convert_oplus_vector_assets.py`: deterministic O+ Android-vector-XML→SVG→PDF converter
  (rsvg-convert), refuses missing sources/unknown vector features, regenerates
  `ios/SharedUI/OnePlusAssetManifest.md` with per-source sha256. `CONVERT-CHECK-PASS`/`CONVERT-PASS` on-box.
- New `ios/SharedUI/Assets.xcassets`: 11 imagesets from the real decompile (icon_arrow_back,
  oshare_has_closed, icon_mobile/pad/macbook/imac, oshare_icon_default(+_bg), card_bg,
  tips_icon_ios/info) incl. drawable-night dark variants; PDFs render-verified via pdftoppm.
- New `ios/SharedUI/Animations/`: device_not_found.json + anim_send_complete_for_ios.json (byte copies).
- New `ios/SharedUI/OShareTokens.swift` + `OShareStrings.swift` (every value cited to
  dimens/colors/styles/strings.xml) and `LottieView.swift` (OShareLottieView wrapper).
- `ios/project.yml`: ClipDrop/ClipDropClip/ClipDropSpike now compile SharedCore+SharedUI; lottie-spm 4.6.1
  package added. Swift compile still CI-gated (no Mac on-box).

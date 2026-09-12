# ClipDrop — Task Journal

<!--HK:NOW-->
> **NOW (2026-09-12 18:03):** GitHub Xcode run 34709451268 succeeded at head `32ff387de6547ba0bdedefd1e76a671e504e9cbb`: generated metadata assertion passed and printed empty `UILaunchScreen` dictionaries, four orientations for Parent/AppClip, App Clip `NSAllowsLocalNetworking=true`, and both `NSAppClip` prompt flags `false`; unsigned App Clip build, unsigned parent plus embedded clip build, 26 tests/0 failures, and 14 screenshot upload passed. Handoff reports 14 screenshot payload hashes were byte-identical to the prior visually inspected set. Node20, launch configuration, and interface-orientation warnings are gone; only informational Xcode AppIntents metadata-skip lines remain, with no AppIntents source usage found.  ·  **NEXT:** continue with real Apple Team ID, bundle root, production domain/AASA, authorized Android compile, and signed physical App Clip/hotspot/NFC transfer validation.
<!--/HK:NOW-->

## CURRENT STATE / NEXT STEP  (updated 2026-09-12 18:03 UTC)

- **GOAL:** Preserve the completed bidirectional ClipDrop source transport/protocol-v1 transcript work and prepare the next Xcode CI rerun with current GitHub Actions majors plus explicit iOS launch/orientation metadata.
- **DONE / VERIFIED:** GitHub macos-15/Xcode 16.4 CI run 34707618545 failed compiling `ios/SharedCore/NetworkReceiveByteSource.swift` because Xcode 16.4's `AsyncThrowingStream(unfolding:)` initializer has no `onCancel` parameter.
- **DONE / VERIFIED:** `NetworkReceiveByteSource.events()` now wraps `run.nextEvent()` in `withTaskCancellationHandler`, and `V0ReceiveRun.start(_:)` now uses lock-backed `ConnectionStartGate` so `@Sendable` `NWConnection` state callbacks resume the checked continuation at most once.
- **DONE / VERIFIED:** GitHub run 34708033784 confirmed the prior cancellation/gate fix compiled, then failed at `ios/AppClip/AppClipReverseConnector.swift:51` with Xcode 16.4 `ambiguous use of init`.
- **DONE / VERIFIED:** `AppClipReverseConnector` now disambiguates host conversion with `request.candidates.compactMap { $0.host }.map { NWEndpoint.Host($0) }`; host `git diff --check` passed and caller/owner review found no signature or behavior change.
- **DONE / VERIFIED:** GitHub run 34708337801 succeeded at commit `dcdcef6319b28e3d91b2f70da3591823affff62c`; live run metadata/logs show XcodeGen, unsigned App Clip build, unsigned parent app plus embedded clip build, simulator suite 26 tests/0 failures, xcresult extraction, and 14 screenshot artifact upload all completed successfully.
- **DONE / VERIFIED (main handoff):** All 14 screenshots were downloaded and visually inspected; the new send/receive states rendered with legible controls and no observed clipping.
- **DONE / VERIFIED:** GitHub run 34708903795 succeeded with `actions/checkout@v6` and `actions/upload-artifact@v6`; live metadata/logs show 26 tests/0 failures and 14 screenshot files uploaded.
- **DONE / VERIFIED (handoff discovery):** The Node 20 warning was removed, but launch/orientation warnings remained because XcodeGen rewrites every `info.path` plist and `ios/project.yml` previously had no `info.properties`, also discarding the App Clip's checked-in `NSAppTransportSecurity`/`NSAppClip` metadata.
- **DONE / VERIFIED:** `ios/project.yml` now owns complete generated plist contracts for Parent, AppClip, and ClipDropSpike; `.github/workflows/ios-build.yml` now asserts generated `UILaunchScreen`, all four orientations, App Clip local networking, and disabled App Clip ephemeral/location prompts immediately after XcodeGen.
- **DONE / VERIFIED:** Local YAML workflow contract validation passed and `git diff --check` passed.
- **DONE / VERIFIED:** GitHub Xcode run 34709451268 succeeded at head `32ff387de6547ba0bdedefd1e76a671e504e9cbb`; the generated metadata assertion printed empty `UILaunchScreen` dictionaries, four orientations for Parent/AppClip, App Clip `NSAllowsLocalNetworking=true`, and both `NSAppClip` prompt flags `false`.
- **DONE / VERIFIED:** Run 34709451268 passed unsigned App Clip build, unsigned parent plus embedded clip build, 26 tests/0 failures, and 14 screenshot upload. Handoff reports the 14 screenshot payload hashes were byte-identical to the prior visually inspected set.
- **DONE / VERIFIED:** Node20, launch configuration, and interface-orientation warnings are gone. Only informational Xcode AppIntents metadata-skip lines remain; repo grep found no AppIntents source usage, and the handoff records no supported Apple build-setting opt-out was found, so no unused AppIntents framework was added.
- **IN PROGRESS / NOT RUN:** Device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.
- **NEXT STEP:** Continue with real Apple Team ID, bundle root, production domain/AASA, authorized Android compile, and signed physical App Clip/hotspot/NFC transfer validation.
- **KEY PATHS:** Generated plist contract and CI assertion: `ios/project.yml`, `.github/workflows/ios-build.yml`. Swift CI fixes: `ios/SharedCore/NetworkReceiveByteSource.swift`, `ios/AppClip/AppClipReverseConnector.swift`. Broader receive/route: `ios/AppClip/`, `ios/SharedCore/`, `ios/SharedUI/ClipHomeView.swift`. Protocol/config: `docs/PROTOCOL.md`, `tools/protocol_v1_vectors.py`, `ios/configure.sh`. Bookkeeping: `docs/JOURNAL.md`, `CHANGELOG.md`.

### 2026-09-12 18:03 — Final generated-metadata Xcode CI boundary

- **VERIFIED (GitHub):** Xcode run 34709451268 succeeded at head `32ff387de6547ba0bdedefd1e76a671e504e9cbb`.
- **VERIFIED (GitHub log):** The generated metadata assertion passed and printed empty `UILaunchScreen` dictionaries, four orientations for Parent/AppClip, App Clip `NSAllowsLocalNetworking=true`, and both `NSAppClip` prompt flags `false`.
- **VERIFIED (GitHub log):** Unsigned App Clip build, unsigned parent plus embedded clip build, simulator suite 26 tests/0 failures, and 14 screenshot upload passed.
- **VERIFIED (handoff):** The 14 screenshot payload hashes were byte-identical to the prior visually inspected set.
- **VERIFIED (GitHub log and source grep):** Node20, launch configuration, and interface-orientation warnings are gone. Only informational Xcode AppIntents metadata-skip lines remain; no AppIntents source usage was found, and the handoff records no supported Apple build-setting opt-out was found, so no unused framework was added.
- **NOT RUN / OPEN:** Android build remained prohibited/not run. Signed-device App Clip invocation, real Android-to-iPhone NFC/hotspot transfer, and production AASA remain unverified.

### 2026-09-12 17:49 — XcodeGen-generated plist contract and CI assertion

- **VERIFIED (GitHub):** Run 34708903795 succeeded with 26 tests/0 failures and 14 screenshot files uploaded; `actions/checkout@v6` and `actions/upload-artifact@v6` ran successfully, removing the prior Node 20 action warning.
- **VERIFIED (handoff discovery):** Launch/orientation warnings remained because XcodeGen rewrites every `info.path` plist and `ios/project.yml` previously had no `info.properties`, also discarding the App Clip's checked-in `NSAppTransportSecurity`/`NSAppClip` metadata.
- **VERIFIED (source diff):** `ios/project.yml` now defines complete generated plist contracts for Parent, AppClip, and ClipDropSpike, including launch screen, all four orientations, App Clip local networking, and disabled App Clip ephemeral/location prompts where applicable.
- **VERIFIED (source diff):** `.github/workflows/ios-build.yml` now runs post-generation PlistBuddy assertions for the generated launch/orientation keys plus App Clip local-network and App Clip prompt metadata before building.
- **VERIFIED (host):** Local YAML workflow contract validation passed and `git diff --check` passed.
- **NOT RUN / OPEN:** New GitHub Xcode CI rerun is pending. Device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

### 2026-09-12 17:38 — Node 24 action refresh and iOS launch/orientation metadata

- **VERIFIED (source diff):** `.github/workflows/ios-build.yml` now uses `actions/checkout@v6` and `actions/upload-artifact@v6`.
- **VERIFIED (source diff):** `ios/Parent/Info.plist` and `ios/AppClip/Info.plist` now declare native `UILaunchScreen` plus all four `UISupportedInterfaceOrientations`.
- **VERIFIED (host):** Python `plistlib` parsed both plists and confirmed `UILaunchScreen`, `UIInterfaceOrientationPortrait`, `UIInterfaceOrientationPortraitUpsideDown`, `UIInterfaceOrientationLandscapeLeft`, and `UIInterfaceOrientationLandscapeRight`.
- **VERIFIED (host):** `git diff --check` passed.
- **NOT RUN / OPEN:** GitHub Xcode CI rerun is pending. Device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

### 2026-09-12 17:35 — Successful Xcode 16.4 CI and screenshot artifact boundary

- **VERIFIED (GitHub):** macos-15/Xcode 16.4 run 34708337801 succeeded at commit `dcdcef6319b28e3d91b2f70da3591823affff62c`.
- **VERIFIED (GitHub job/log):** XcodeGen, unsigned App Clip build, unsigned parent app plus embedded clip build, simulator test run, xcresult screenshot extraction, and screenshot artifact upload all completed successfully.
- **VERIFIED (GitHub log):** The simulator suite executed 26 tests with 0 failures, and the upload step reported 14 screenshot files in the artifact.
- **VERIFIED (main handoff):** Main downloaded and visually inspected all 14 screenshots; the new send/receive states rendered with legible controls and no observed clipping.
- **NOT RUN / OPEN:** Device-signed App Clip invocation, real Android-to-iPhone transfer, hotspot/NFC, Android compile, and production AASA hosting remain unverified/not authorized.

### 2026-09-12 17:26 — Xcode 16.4 reverse connector host conversion CI fix

- **VERIFIED (GitHub CI handoff):** Run 34708033784 confirmed the prior `NetworkReceiveByteSource` cancellation/gate fix compiled, then failed at `ios/AppClip/AppClipReverseConnector.swift:51` with Xcode 16.4 `ambiguous use of init`.
- **VERIFIED (source diff):** `AppClipReverseConnector` now uses `request.candidates.compactMap { $0.host }.map { NWEndpoint.Host($0) }`, preserving the same host values while giving Xcode 16.4 an explicit conversion closure.
- **VERIFIED (review handoff):** Caller/owner review found no signature or behavior change.
- **VERIFIED (host):** `git diff --check` passed after the host-conversion edit.
- **NOT RUN / OPEN:** Next GitHub rerun remains pending until finalize. Runtime reverse-connector host matching, Android compilation/JVM sender tests, signed UI/NFC/hotspot transfer, and production AASA hosting remain unverified.

### 2026-09-12 17:20 — Xcode 16.4 stream cancellation CI fix

- **VERIFIED (GitHub CI handoff):** macos-15/Xcode 16.4 CI run 34707618545 failed compiling `ios/SharedCore/NetworkReceiveByteSource.swift` because Xcode 16.4's `AsyncThrowingStream(unfolding:)` initializer has no `onCancel` parameter.
- **VERIFIED (source diff):** `NetworkReceiveByteSource.events()` now keeps cancellation behavior by wrapping `run.nextEvent()` in `withTaskCancellationHandler`.
- **VERIFIED (source diff):** `V0ReceiveRun.start(_:)` now uses lock-backed `ConnectionStartGate` so `@Sendable` `NWConnection` state callbacks resume the checked continuation at most once instead of mutating a captured `var`.
- **VERIFIED (host):** `git diff --check` passed after the Swift compatibility edit.
- **NOT RUN / OPEN:** GitHub rerun remains pending until finalize. Swift/Xcode compile, runtime connection transitions, Android compilation/JVM sender tests, signed UI/NFC/hotspot transfer, and production AASA hosting remain unverified.

### 2026-09-12 — Receive path fails closed when transport or storage is unavailable

- **VERIFIED (source-change handoff):** Production `ParentApp` invocation receive routes previously used `FakeByteSource` with zero files, so Accept could reach DONE without receiving bytes. `ReceiveCoordinator` also optional-chained a nil `AppGroupStore`, allowing source/report completion without persisted files.
- **VERIFIED (source-change handoff):** The fix adds `UnavailableByteSource`, wires `ReceiveCoordinator.forInvocation` to it for unavailable real receive transport, and adds a checked missing-store precondition before source consumption. No source event is consumed, no byte/file is deleted, and this is deterministic precondition rejection rather than termination of an in-flight operation.
- **VERIFIED (source-change handoff):** `testUnavailableTransportNeverReportsDone` and `testMissingAppGroupNeverConsumesOrReportsDone` cover the fail-closed behavior; existing `FakeByteSource` success/truncation paths remain unchanged.
- **VERIFIED (source-change handoff):** Source/readback assertions PASS; protocol-v0 Python suite PASS; protocol-v1 golden vector check PASS; `verify_fixes` 13/13 PASS; `git diff --check` PASS.
- **NOT RUN / OPEN:** Swift/Xcode compile and tests were not run because the toolchain is unavailable here. Android/APK compilation remains unauthorized. Real receive transport R3/D-NFC1, byte-frozen protocol-v1 transcript proof, real Apple/team/bundle/domain/AASA values, signed-device App Clip, Android callback, physical UI, and end-to-end transfer remain open.

### 2026-09-12 — Android receiver entrypoint source bookkeeping

- **VERIFIED (source-change handoff):** The previously caller-free `ClipDropService` now has a permission-gated launcher entrypoint in `MainActivity` and a separate stateless `ClipDropTileService` Quick Settings action; the tile opens `MainActivity` when hotspot permission is absent.
- **VERIFIED (source-change handoff):** Bridge Share `MainActivity` mode controls, `ReceiveTileService`, `ReceivePrefs`, and `ReceiveService` calls remain separate and unchanged.
- **VERIFIED (source-change handoff):** Manifest and strings XML parse; manifest service/action/binding permission/icon assertions; exact caller/isolation assertions; permission fallback and API 34 `PendingIntent` guard assertions; source documentation assertions; and `git diff --check` all passed.
- **NOT RUN / OPEN:** Android/APK compilation and real Android launcher/QS tile taps remain unverified. The next authorized step is Android compile, device install, nearby-permission grant, launcher button tap, QS tile add/tap, foreground-notification check, and App Clip transfer-path verification. Real Apple IDs/domain/AASA placeholders remain open.

### 2026-09-12 — Remaining-work audit bookkeeping

- **VERIFIED (parent audit handoff):** The read-only audit did not change source files and reported these passing gates: protocol-v0 Python suite; protocol-v1 vector check; `verify_fixes` 13/13; four plist parses; `git diff --check`.
- **VERIFIED (current git status):** Branch `hk/add-per-item-ios-implementation-plan-and...origin/main` is ahead 45 with the reverse-bootstrap source/config changes still uncommitted; this bookkeeping update is limited to `docs/JOURNAL.md` plus Codex memory/index files.
- **VERIFIED (remaining blockers from parent audit handoff):** Current source/config still contains `DEVELOPMENT_TEAM=TEAMID`, `com.example.clipdrop` bundle/app-group IDs, `appclips:`/`applinks:` example.com values, and Android `InvocationUrl` `LINK_DOMAIN` example.invalid. Superseded by the receive fail-closed source change above: `ParentApp` no longer completes production receives through a zero-file fake source, but real transport R3/D-NFC1 is still absent.
- **SUPERSEDED 2026-09-12 (receiver-entrypoint source change):** This audit's prior `ClipDropService.start/stop` no-product-caller finding no longer applies; Android now has the launcher button and Quick Settings tile entrypoints recorded above.
- **NOT RUN / OPEN:** Current signed-device App Clip, LocalOnlyHotspot, reverse WebKit/NWListener path, Android callback, and physical UI path remain unverified. Android/APK compilation was explicitly unauthorized this turn. Protocol v1 remains vectors/spec only and is not production code.
- **NEXT SOURCE TASK (SUPERSEDED 2026-09-12):** The Android start/stop product entrypoint source task has been wired; the next step is authorized compile/device entrypoint testing plus real Apple Team ID, bundle root, domain, and AASA values.

### 2026-09-12 — Reverse App Clip rendezvous source wiring

- **VERIFIED (Apple boundary):** Apple TN3179 says App Clips cannot initiate local-network operations, but incoming TCP acceptance and `WKWebView`-origin local traffic do not require local-network access. This is the basis for routing the App Clip through WebKit bootstrap plus Android callback instead of direct App Clip outbound private-IP networking.
- **VERIFIED (source change):** Android now emits `bp`/`ba`/`bt` invocation fields, owns an authenticated one-shot bootstrap server, atomically consumes the bootstrap envelope, and then connects back to the iOS listener. iOS now builds the 54-byte `CDB0 || attempt || listenerPort || HMAC` body in a nonpersistent `WKWebView`, runs an `NWListener`, accepts only the authenticated candidate IP, and redacts secret-bearing URLs on errors.
- **VERIFIED (security/compatibility):** The rendezvous uses a fresh 16-byte attempt and 32-byte secret, rejects replay by atomic consumption, has no clock dependency, and preserves the installed full-app outbound send path.
- **VERIFIED (host/static gates):** Protocol-v0 Python suite passed; protocol-v1 vector check passed; `verify_fixes` passed 13/13; custom reverse-bootstrap static/contract checks passed 7/7; plist parse passed 4/4; `git diff --check` passed.
- **NOT RUN / OPEN:** Android/APK compilation was expressly not run. No Xcode build, signed-device UI, or Android-hotspot physical test was run. Shipping still needs real Apple team/bundle/domain/AASA values and a signed iPhone App Clip test against the Android hotspot.

### 2026-08-25 — Linked upstream drafts and exact-SHA CI completion

- **VERIFIED (GitHub):** Upstream drafts are open and linked: `https://github.com/localsend/localsend/pull/3369` at `f82d092d5fd506d45ec0ee789d4929c5b55ce6c0` and `https://github.com/localsend/website/pull/185` at `20e943b028a58dfcc01394b41a91a34a7d994100`. Both local branches are clean and match their fork remotes.
- **VERIFIED (app CI):** Fork-local run `32860726169` passed all full LocalSend CI jobs. Fork-local run `32860726044` passed the native App Clip build/protocol tests and the installed Runner fallback simulator compile on Xcode 26 at exact final head `f82d092d`. The final hygiene commit removed three whitespace-only additions from generated Dart output; `git diff --check` then passed for the complete app feature diff.
- **CI CORRECTIONS:** The first macOS run exposed an explicit Swift continuation type inference error, corrected in `a7096a9a`. Xcode 16.4 then exposed the existing `device_info_plus 12.4.0` iOS 26.1 SDK requirement, so the new workflow moved to GitHub's documented `macos-26` image in `c6672d40`. Runner's iOS 13 target then required the shared iOS 16 leaf view and transfer server to carry their existing call-chain availability contract; `37f6f508` and `7151a981` added those annotations. The exact final SHA passed both workflows.
- **VERIFIED (website CI/browser):** Fork-local website head `20e943b` passed its generation/verifier workflow and the previously recorded real Chromium query-scrub/card/fallback-click path. The website source includes AASA, card metadata, no-referrer/no-store headers, and deployment verification.
- **EXTERNAL GATES:** Upstream workflows remain maintainer-approval gated because the contributor account has pull but not push/maintain permission. Live checks still return HTTP 404 for `https://localsend.org/clip` and `https://localsend.org/.well-known/apple-app-site-association`; they cannot become live until `localsend/website#185` merges and deploys. Apple portal/App Store Connect setup and signed physical-device behavior remain outside repository automation.
- **CLEANUP:** Temporary fork-local PRs `IvanChanPing/localsend#1` and `IvanChanPing/website#1` were closed after their exact-head checks passed. The upstream app PR body now records final head `f82d092d` and its exact-SHA CI evidence.
- **TITLE UPDATE (verified live):** Upstream app PR `localsend/localsend#3369` was retitled to `use app clip to allow tap to share with iPhone without installing app`; a post-mutation `gh pr view` returned that exact title while the PR remained open.
- **PR DESCRIPTION CORRECTION (verified live):** Apple documents QR-code and NFC invocation for configured App Clip experiences, including URL parameters for the default associated-website and advanced-experience paths. PR #3369 now links that official evidence, explicitly links the real open website PR `localsend/website#185`, and ends only with `This feature is untested on iOS.` The requested `localsend/website#1857` was checked live and does not exist, so no dead link was inserted.
- **IMPLEMENTATION STATUS CLARIFICATION (verified live):** PR #3369 is an implementation PR, not an instructions-only proposal: 52 changed files, 5,844 additions, and 93 deletions include native Swift App Clip/server/UI code, Xcode targets/tests, installed Runner integration, Android HCE/hotspot receiver code, Flutter UI/bridge code, and Rust reverse-download APIs. Exact head `f82d092d` passed `xcodebuild test` for the `LocalSendClip` scheme and `flutter build ios --simulator --debug --no-codesign` on macOS 26, plus full LocalSend CI. This proves compilation and simulator tests, not signed physical-iPhone NFC/QR/hotspot transfer; Android Gradle/JVM compilation also remains unrun.

### 2026-08-25 — Production invocation configuration correction and risk pass

- **USER CORRECTION / SCOPE:** The deliverable must set up everything necessary for the base URL to be configured; leaving the URL/domain as a maintainer-only placeholder is insufficient.
- **VERIFIED (live):** `https://localsend.org` is the official project website. As checked this turn, both `https://localsend.org/clip` and `https://localsend.org/.well-known/apple-app-site-association` return HTTP 404.
- **VERIFIED (source):** The official website is generated from `localsend/website`, a Nuxt 4 static site whose `public/` files copy directly to deployment. Fork `IvanChanPing/website` now exists and its mounted clone is `/root/agent-work/projects/localsend-website-appclip`, branch `feat/app-clip-invocation`, starting at `266402066b9b11712ac2ec921fcd852b63684c63`.
- **VERIFIED (Apple contracts):** A custom invocation domain must appear in Associated Domains on both the full app and App Clip. The website must serve an AASA file naming the App Clip identifier. A default App Clip experience is mandatory; website/App Clip card support uses the `apple-itunes-app` meta tag. The installed full app replaces the clip for invocations and must handle the same URL.
- **DECISION:** Configure `https://localsend.org/clip` as the source default, keep build-time override support, serve AASA for Team ID `3W7H4PYMCV` and bundle `org.localsend.localsendApp.Clip`, add the `/clip` card/fallback page, and compile the shared native sender into Runner with a custom Flutter scene delegate.
- **SECURITY:** The invocation query is an ephemeral bearer capability containing hotspot credentials and a session key. The fallback web page must never inspect or persist it and must immediately remove the query from browser history. CDN/origin request logging remains a deployment consideration and will be documented; no claim that URL secrets are invisible to Apple/hosting infrastructure is permitted.
- **ENTRY POINTS:** Android Gradle resource; App Clip and Runner Xcode settings/Info/entitlements; App Clip SwiftUI root; Runner scene continuation; website `public/.well-known`, `/clip` page/head metadata, response headers, package verifier, CI; Developer Portal and App Store Connect checklist.
- **VERIFICATION:** Linux can parse/generate the website and statically validate plists/PBX/YAML. Xcode compilation moves to macOS CI after proxy push. Portal/App Store configuration, deployed HTTP behavior, signed NFC/QR launch, hotspot join, and physical transfer remain external gates.

### 2026-08-25 — Production invocation implementation and browser verification

- **VERIFIED (app configuration):** All six Runner/App Clip Xcode configurations use `https://localsend.org/clip` and `appclips:localsend.org`; Android uses the same production prefix with `-PappClipInvocationBaseUrl` override support. Runner and App Clip Info plists consume the build setting. Runner now uses a `FlutterSceneDelegate` subclass that validates and presents the shared iOS 16+ sender for cold and continuing universal-link invocations.
- **VERIFIED (website source/build):** The website branch contains the exact `3W7H4PYMCV.org.localsend.localsendApp.Clip` AASA entry, complete App Store/App Clip meta value, `/clip` fallback, no-referrer/no-store headers, CI, and a verifier that checks both source and generated AASA/page/header output. `pnpm run generate` and `pnpm run verify:app-clip -- --dist` exited 0.
- **BROWSER FINDING / CORRECTION:** Mobile-sized headless Chromium proved that `onMounted` ran before Nuxt finished restoring the requested URL, causing the query to reappear. Reading Nuxt 4.4.6 source showed `onNuxtReady` waits for hydration/app suspense and schedules its callback afterward. Moving the scrub to that lifecycle fixed the issue. The repeated real-browser run reached clean `/clip`, found the exact Smart App Banner metadata, clicked the fallback App Store link, rendered without browser errors, and was visually inspected from the saved screenshot.
- **SELF-REVIEW CORRECTION:** The App Clip's five-second missing-invocation task previously swallowed cancellation and continued. It now returns on cancellation, preventing a dismissed view from mutating launch state.
- **VERIFIED (static project):** All 136 PBX object references resolve; delimiters balance; Runner/App Clip/test source membership is exact; four plist/entitlement files and all shared schemes parse. Swift/Xcode compilation remains macOS-CI-only, and signed/device behavior remains explicitly unverified.

### 2026-08-25 — LocalSend Android host pre-build risk pass

- **VERIFIED:** LocalSend's Android app targets API 37, compiles against API 36, uses Java 17/Kotlin 2.2.0, and centralizes native calls in `MainActivity` on `org.localsend.localsend_app/localsend`. The current manifest has no NFC/HCE/hotspot service or hotspot permissions.
- **VERIFIED:** Android's official HCE contract requires an exported `HostApduService` protected by `BIND_NFC_SERVICE`, an AID metadata XML, the `NFC` permission, and immediate/nonblocking APDU responses. The standard NDEF Type-4 application AID is already fixed in `APP_CLIP_DESIGN.md` as `D2760000850101`.
- **VERIFIED:** Android's official LocalOnlyHotspot contract requires `NEARBY_WIFI_DEVICES` for apps targeting API 33+, while older OS versions use fine-location access; API 34+ requires a `connectedDevice` foreground-service declaration and `FOREGROUND_SERVICE_CONNECTED_DEVICE` permission.
- **VERIFIED:** The previous ClipDrop host cannot be transplanted: its invocation contract differs, its domain is `example.invalid`, it logs the secret-bearing URL, and its host lookup falls back to a guessed address. Only its directly read Type-4 APDU framing and OS hotspot credential-access pattern are reusable reference material.
- **ASSUMPTIONS:** The configured production App Clip URL will be supplied by LocalSend maintainers/App Store setup. Startup must fail visibly while it is absent or invalid; source must not embed a substitute domain.
- **UNKNOWN / DEVICE GATE:** LocalOnlyHotspot interface publication timing and iPhone stock-NFC reading of Android HCE remain physical-device gates. The source will qualify newly appearing private IPv4 interfaces with a bounded timeout and expose an explicit failure instead of guessing an address.
- **PRECONDITIONS:** API 26+, hotspot support, nearby-Wi-Fi or legacy location permission as applicable, notification permission where applicable, foreground launch, a valid configured App Clip HTTPS URL, and no competing direct-transfer session. Each native failure is returned as a redacted state/error.
- **ENTRY POINTS:** Android manifest/resources; pure Kotlin protocol and Type-4 state machine; `AppClipHostService`; `AppClipNdefService`; bootstrap listener; `MainActivity` method/event channels; Dart channel wrapper; Android-only Receive action and controller. These are the complete first-host-unit seams.
- **CROSS-CUTTING:** one-shot/replay semantics, constant-time MAC checks, main-thread safety, activity recreation, process death, timeout teardown, permission/API gates, hotspot restoration, and keeping ordinary LocalSend sessions untouched.
- **OBSERVABILITY:** Use secret-free event-channel state plus foreground notification text. Do not add diagnostic logging; therefore no new auto-upload channel is required and the user is not made a log courier.
- **VERIFICATION REACHABILITY:** Pure protocol fixtures can be authored and independently byte-derived on Linux. Android compilation and JVM test execution are explicitly forbidden this turn, so those results must remain unclaimed until a later authorized CI/source-validation step; real NFC/hotspot behavior remains device-UI unverified.

### 2026-08-25 — Android host source implementation and Flutter lifecycle corrections

- **VERIFIED (source):** Android now has pure Kotlin protocol/HMAC/URL and Type-4 NDEF state machines; a one-shot, fixed-size HTTP bootstrap listener; a connected-device foreground service that owns LocalOnlyHotspot; optional HCE; a redacted Flutter event bridge; exact permissions/services/resources; and an `appClipInvocationBaseUrl` build property with no placeholder fallback.
- **VERIFIED (source):** The Flutter Receive tab exposes the flow only on Android. Its controller requests applicable runtime permissions, shows NFC/QR readiness, authenticates the reverse-download manifest, validates image/video-only bounds, accepts or declines the whole offer, saves through LocalSend's existing file-target implementation, supports failed-file retry, updates receive history, and tears down hotspot/HCE on terminal paths.
- **SELF-REVIEW FINDING / CORRECTION:** The first retry implementation re-entered the one-shot bootstrap acknowledgment and iterated completed files. It now acknowledges once, retains the original save context, retries only failed files, and reopens only their prior targets.
- **SELF-REVIEW FINDING / CORRECTION:** Decline, navigation, failure, and `dispose` could issue duplicate teardown. Teardown is now idempotent. Native `unavailable`/unexpected `idle` states and platform/setup exceptions now produce visible terminal failure and revoke the session rather than leaving a stale QR screen.
- **VERIFIED (tool):** Slang regenerated the established English localization output. Targeted Dart analysis reports no issues. The repeat full Flutter test returned exit 0 with all 71 tests passing. Android/JVM tests were authored but remain unrun because Android compilation is forbidden this turn.

### 2026-08-25 — Native iOS App Clip pre-build risk pass

- **VERIFIED:** LocalSend's Xcode project currently contains only `Runner` and `ShareExtension`; the parent embeds the extension through an existing copy-files/dependency pattern. Runner targets iOS 13 and ShareExtension iOS 16. The App Clip therefore needs a new native on-demand-install target embedded in Runner, not a Flutter engine inside the clip.
- **VERIFIED:** LocalSend v2 reverse download requires `POST /api/localsend/v2/prepare-download?pin=…`, returns `info`, `sessionId`, and a map of `FileDto`, then serves `GET /api/localsend/v2/download?sessionId=…&fileId=…`; cancellation is `POST /api/localsend/v2/cancel?sessionId=…`. Android's new client consumes exactly that contract.
- **VERIFIED REUSE:** ClipDrop's actual source provides the directly read `PhotosPickerItem` disk-staging pattern, ephemeral `NEHotspotConfiguration` join/removal, App Clip URL delivery through both universal-link activity and `onOpenURL`, and a nonpersistent exact-origin `WKWebView` POST. Its old custom file framing and invocation grammar are not reusable.
- **ASSUMPTIONS / CONFIG:** A production associated domain and App Clip experience URL must be supplied by maintainers. Source and build settings must expose a single configurable value and fail visibly while absent; no example domain may ship as a functional fallback.
- **PRECONDITIONS:** Stage all media while internet is available; image/video only; hotspot entitlement and user approval; Wi-Fi route; native HTTP listener readiness; authenticated bootstrap accepted by one Android host; foreground execution. Cleanup must remove the temporary files, listener, and ephemeral hotspot configuration on success, cancel, or failure.
- **SECURITY / BOUNDS:** Strict unique query fields; canonical private IPv4 hosts only; 16-byte session ID; 32-byte key; 75-byte bootstrap body; constant-time HMAC; bounded HTTP headers/request count; pin-gated one receiver IP/session; exact file IDs/sizes; no path reads outside staged files; no secret logging or persistence.
- **VERIFICATION:** Pure protocol fixtures and project/plist structure can be inspected on Linux. Swift compilation, App Clip archive-size measurement, signed invocation, PhotosPicker staging, hotspot joining, WebKit local POST, and UI transfer remain unverified until macOS CI and physical iPhone/Android tests.

### 2026-08-25 — Linux Xcode-project parser attempt

- **VERIFIED:** This box has no `swiftc`, `plutil`, Python PBX/OpenStep parser, or preinstalled Ruby `xcodeproj`. App Clip plist, entitlement, and shared-scheme XML parse successfully with Python; all 43 new PBX object IDs are defined/referenced; the required App Clip product type and `$(CONTENTS_FOLDER_PATH)/AppClips`/subfolder-spec-16 embed phase are present.
- **BLOCKED APPROACH:** Installing Ruby `xcodeproj` into mounted `/root/agent-work/tools/ruby-gems` stopped before installation because its `nkf` native extension requires missing Ruby development headers (`ruby.h`). The repo was untouched. Do not claim the PBX was opened by Xcode or a complete OpenStep parser on Linux; macOS CI remains the authoritative project/build gate.

### 2026-08-25 — LocalSend upstream PR pre-build risk pass

- **ASSUMPTIONS:** VERIFIED — Apple permits an App Clip target inside the parent app's Xcode project; Flutter documents both Flutter-rendered App Clips and native iOS extension targets. VERIFIED — LocalSend's current Runner already embeds a Share Extension, so another embedded target has a concrete project precedent. UNVERIFIED — a Flutter-rendered App Clip plus LocalSend's engine/plugins/Rust core fits Apple's App Clip size ceiling; do not choose that architecture without an archive-size measurement.
- **UNKNOWNS / FEASIBILITY:** ClipDrop's authenticated bootstrap and active reverse connector are not yet product-wired or device-proven. LocalSend's Rust reverse-download server creates its own listener; no existing API adopting an already-accepted `NWConnection` has been found. These block a truthful default-on integration and must be resolved in the ordered design before implementation.
- **PRECONDITIONS:** Apple signing/capabilities, an App Clip experience URL, Android NFC/hotspot support, staged files before leaving internet, explicit receiver acceptance, and authenticated bootstrap material. Each absent precondition must produce a visible terminal state rather than a silent stall.
- **ENTRY POINTS:** iOS Runner/AppDelegate and Xcode targets; App Clip invocation router; Flutter `HomeTab.send` and selected-file state; `sendProvider.startSession`; `serverProvider` web-download mode; Rust v2 client/server bindings; Android NFC/hotspot launch/receive path. All must be mapped before the first product edit.
- **CROSS-CUTTING:** App Clip binary-size ceiling, iOS local-network/privacy behavior, hotspot lifecycle, listener teardown, cancellation/retry, app-group handoff, file staging, TLS/authentication, Android API/OEM hotspot behavior, and no regression to ordinary LAN transfers.
- **OBSERVABILITY:** Reuse explicit LocalSend transfer state and user-visible errors. If diagnostic logging is added, it must auto-upload to the existing box-readable sink; user-carried logs are forbidden.
- **VERIFICATION REACHABILITY:** Linux can run Rust/Dart/static tests but not Xcode. Add deterministic protocol tests and an upstream macOS/iOS CI lane; final NFC invocation, hotspot join, acceptance, transfer, retry, and cancellation require real iPhone + Android UI use before any end-to-end claim.
- **UPSTREAM PROCESS RISK:** `CONTRIBUTING.md` says AI-generated contributions are accepted only for bug fixes, very small changes, or when expertise is demonstrated; it also requires documentation and tests. The PR therefore needs a narrow architecture, a complete security/transport rationale, and concrete test evidence.

### 2026-08-25 — Fork created and first binding discovery

- **VERIFIED:** `IvanChanPing/localsend` was created as a GitHub fork, cloned to the mounted data volume through the required residential proxy, and placed on clean branch `feat/ios-app-clip` at `daa652708fa44261b6805d37802a989e68ad7c7d`. `origin` and `upstream` point to the fork and canonical repository respectively.
- **VERIFIED:** LocalSend Rust `HttpClientV2` implements `prepare_download`, `download`, and `download_to_writer`; its server emits `WebDownloadEvent::PrepareDownload` and `WebDownloadEvent::FileDownload` and enforces accepted-session/IP/file checks.
- **VERIFIED:** A repository-wide search found no current Dart call to the reverse-download client methods. The Flutter app currently uses the server-side web-download state/controller for browser receivers. Whether code generation can expose these methods without a new wrapper remains under trace.

### 2026-08-25 — Rust/Dart and Android integration seams resolved

- **VERIFIED:** The app-facing Rust bridge is `packages/localsend_isolates/rust/src/api/http.rs`, generated into `packages/localsend_isolates/lib/rust/frb_generated.dart`. Its `RsHttpClient` currently exposes register, prepare-upload, upload, and cancel, but not the core client's reverse-download methods. Therefore the receiver-side addition belongs in this wrapper plus generated bindings, not in a duplicate HTTP stack in Flutter.
- **VERIFIED:** The existing server bridge already maps reverse-download mode and events (`WebMode::Download`, `WebPrepareDownload`, `WebFileDownload`, response methods), proving the LocalSend app can host reverse-download sessions through its normal Rust server.
- **VERIFIED:** Android native operations are centralized in `MainActivity` on method channel `org.localsend.localsend_app/localsend`, with Dart wrappers in `app/lib/util/native/channel/android_channel.dart`. App-Clip hotspot startup/status belongs on that established channel (or a narrowly scoped companion event channel), while long-lived hotspot/HCE ownership still requires an Android service.
- **VERIFIED:** ClipDrop's current Android host is not directly upstreamable: it logs the full invocation URL containing hotspot credentials, uses a placeholder domain, assumes a fallback gateway address, and drives a custom framing protocol. The LocalSend port must remove credential logging, discover/validate the real interface address, and use LocalSend's reverse-download API.

### 2026-08-25 — Upstream issue direction and App Clip persistence boundary

- **VERIFIED:** Upstream issue `localsend/localsend#3255` already exists, was opened by `IvanChanPing`, remains open with label `enhancement`, and has no comments or maintainer direction. The issue text asks to send *to* iOS without installing LocalSend.
- **VERIFIED:** ClipDrop's recorded Apple-capability analysis and canonical decisions say an App Clip cannot durably save received files through PhotoKit or Files/File Provider UI. Its receive-only compromise is preview + App Group staging + install the full app to keep the files. ClipDrop's implemented and make-or-break direction is the opposite: the no-install iPhone selects/stages its own files and sends them to Android.
- **DECISION:** The first upstream PR must be scoped and named as an **iOS App Clip sender** (iPhone without LocalSend installed sends to a LocalSend Android receiver). It may reference issue #3255 as related no-install work, but must not claim to close the issue's literal durable-receive request. Receive-preview/install handoff is a later, separately reviewed feature.
- **VERIFIED:** The App-Clip NDEF emitter described by ClipDrop's canonical roadmap is not implemented in the `com.clipdrop` Phase-2 host. The older Bridge `CredsHceService` implements Type-4 NDEF HCE but emits multiple records including an Android Application Record. The LocalSend path needs a new single URI-record NDEF emitter and APDU tests; copying the old service would violate the one-record App Clip invocation requirement.

### 2026-08-25 — Ordered design complete; Rust transport implementation started

- **VERIFIED:** `docs/APP_CLIP_DESIGN.md` now records the complete 21-step direction/role/channel/format sequence and the security, lifecycle, platform, and verification contracts before product code changes.
- **VERIFIED:** The first Rust source pass adds a v2 download target abstraction for paths and owned Android file descriptors, exact declared/actual byte-count enforcement, truncation, cancellation, progress, bridge response/event types, and tests for success, mismatch, invalid destination, and pre-cancel.
- **VERIFICATION STATUS:** `git diff --check` passed. The first Cargo gate did not compile source because the pinned toolchain lacks its formatter component. The subsequent Cargo run was stopped after it selected the forbidden root-backed default cache; a mounted-volume Cargo home is being prepared before tests resume. No Android or iOS build has run.
- **SELF-REVIEW BOUNDARY:** The exact current diff and all call sites were inspected. Generated Dart bindings are still absent and are a required part of this unit, not a later optional step.
- **TOOLCHAIN DISCOVERY:** Mounted tools now verified on `/dev/sdc`: Flutter 3.41.9/Dart 3.11.5 at `/root/agent-work/tools/flutter`, `flutter_rust_bridge_codegen` 2.12.0 at `/root/agent-work/tools/frb-codegen/bin/flutter_rust_bridge_codegen`, `PUB_CACHE=/root/agent-work/pub-cache`, and `CARGO_HOME=/root/agent-work/cargo-home`. FRB 2.12 invokes `cargo expand` and automatically installs it when absent. Rust 1.97.1 lacks rustfmt on this box; installed toolchain 1.95.0 provides rustfmt 1.9.0 and formatted the handwritten changes successfully.
- **SELF-REVIEW FINDING / CORRECTION:** The first Android descriptor target stored a bare `RawFd` and wrapped it only after the HTTP response. Pre-cancel, connection failure, or HTTP rejection could therefore return without closing the transferred descriptor. The target now captures an `OwnedFd` in the bridge immediately; all early returns close it automatically, and the writer converts it safely to `File` only after response validation.
- **SELF-REVIEW FINDING / CORRECTION:** The first bridge exposed cancellation only after the manifest was accepted. A stalled or user-cancelled `prepare-download` request could remain pending. Core now retains its backward-compatible method and adds `prepare_download_with_cancel`; the App bridge requires the same cancellation token for preparation and file transfer, with a deterministic pre-cancel test.
- **VERIFICATION HARDENING:** A gated test server now sends one byte and blocks without a timer. The test waits for that byte's progress event, cancels the token while the response body remains stalled, and requires `ClientError::Cancelled`; this proves mid-stream cancellation independently of scheduler timing.
- **FINAL TRANSPORT GATES:** `cargo test --features full --test v2_web_download` passed 13/13; `cargo check --package rust_lib_localsend_app` and host `cargo build` passed; exact CI `cargo clippy --features full --all-targets` exited 0 with existing warnings only; generated bridge symbols were read back on both Rust and Dart sides; Flutter package tests passed 20 with one Linux skip caused by an existing `.dylib`-only test path. Handwritten-file `git diff --check` passed; generator-owned whitespace is excluded exactly as upstream CI already excludes `frb_generated.rs` from rustfmt.

---

## PRIOR STATE / NEXT STEP  (updated 2026-08-12 13:25 UTC)

- **THIS SESSION (2026-08-12, Claude):** Reviewed Codex's uncommitted reverse-transport split and closed the actionable gaps:
  - **Fix (partial-stage silent drop):** `ClipSendCoordinator.startSending` now fails visibly (`.disconnected`) if any selected photo/file can't be staged, instead of dropping items and still showing Done. No new UI (no status-line field exists; frozen plan forbids O+ send-UI redesign).
  - **Fix (parent picker stale):** parent-only `ClipSendRootView` PhotosPicker widened `.images` → `.any(of: [.images, .videos])` to match the clip's `ClipHomeView`.
  - **Plist review (no change):** removing `NSPhotoLibraryUsageDescription` and adding `NSAllowsLocalNetworking` are both CORRECT per the frozen plan — TN3179 says an inbound `NWListener` needs no Local Network permission (§3.1 "Do NOT add Local Network entitlement/usage text"), PhotosPicker is out-of-process. Codex's plist is right.
  - **Committed + pushed:** `825d2a9` (sole author IvanChanPing, NO Claude trailer) staged the ios diff + the 190-file Android fork source (build artifacts gitignored) and pushed via the Decodo proxy to `origin/hk/add-per-item-ios-implementation-plan-and`. Remote tip == local HEAD.
  - **Item 3 CI = GREEN:** run `31601160361` completed/success, `build` job success, zero non-success steps — the reverse-transport split + fixes 4a/4b + `ReverseBootstrapRequest` tests compile (unsigned ClipDropClip + parent) and simulator tests pass on macos-15.
  - **Item 1 (wire reverse connector as active provider):** DEFERRED to land with item 2 — hard dependency: the App Clip's active factory can only be `AppClipReverseConnector` once the authenticated `bodyForListenerPort` factory exists, and that factory needs the BLE handshake (item 2 remainder). Wiring it now would fabricate the opaque bytes (forbidden).
  - **Item 2 crypto suite FROZEN (user-ratified after fable+sol+web research):** **Suite 1 = X25519 + HKDF-SHA256 + ChaCha20-Poly1305, per-direction counter nonces** (CryptoKit iOS / JCA Android). Bootstrap body = **same suite** (bespoke `K_boot`-derived key, NOT HPKE). Rejected Secure-Enclave-P256 + Noise. Rationale + 9 byte-exact interop pitfalls (Tink-nonce trap etc.) = memory `reference_clipdrop_protocol_v1_crypto_2026_08_12`.
  - **Item 2 map-first artifact WRITTEN (on-box):** `docs/PROTOCOL.md` now has the byte-exact **protocol-v1** section (supersedes the old TLS-PSK stub): suite, key schedule (`th`/HKDF-Extract+Expand labels), canonical length-prefixed binary AAD, 12-byte nonce = `NP_dir||uint64 counter`, frame `ct||tag`, §15 transcript order, ≤4KB bootstrap body, downgrade/fail-closed. `tools/protocol_v1_vectors.py --check` generates + self-verifies REAL golden vectors (cryptography 48; frame decrypts+authenticates).

  - **ANDROID v0 hotspot receiver FINISHED (compile-verified, BUILD SUCCESSFUL):** built the Phase-2 receiver that pairs with the live CI-green iOS outbound path. NEW files: `android/.../proto/MediaStoreSink.kt` (production `FileSink` → MediaStore IS_PENDING, Pictures/Movies/Download/ClipDrop, atomic publish/abort), `android/.../host/ClipDropHostController.kt` (LocalOnlyHotspot bring-up → reads SSID/passphrase [SoftApConfiguration API30+ / WifiConfiguration API29] → mints code → starts `ClipDropServer` ephemeral port with per-connection sink+`LatchConsentGate` → builds App Clip invocation URL), `android/.../host/ClipDropService.kt` (connectedDevice FGS owning the controller; consent surfaced as **Accept/Decline notification actions**; logs invocation URL under tag `ClipDrop`). Registered `ClipDropService` in AndroidManifest. `./gradlew assembleDebug` = **BUILD SUCCESSFUL** (fresh `clipdrop-android-debug.apk`). Fixed one compile error (unqualified `WifiManager.LocalOnlyHotspotCallback.ERROR_*` constants). DEVICE-ONLY UNVERIFIED: actual hotspot bring-up, TCP accept, MediaStore write (no radio here).

- **NEXT STEP:** (a) wire a UI trigger — one `ClipDropService.start(ctx, deviceName)` call from a Receive action + `stop()` (not wired into the inherited bridge UI, to avoid scope sprawl); (b) render the invocation URL as a QR (QrEncoder exists) on-screen; (c) device test the make-or-break v0 flow (real iPhone App Clip → this Android). SEPARATELY, item 2 product remainder still gated: pin the HELLO `transcript-proof`/`CHALLENGE` + BLE `TransferBootstrapEnvelope` + Tap-1 key bytes (§10–§11) BEFORE any BLE/HCE/protocol-v1 code, behind hardware gates BLE-1/HOT-0A/B/C/TAP-2/WA-1/Gate B.

---

## PRIOR STATE / NEXT STEP  (updated 2026-08-12 01:03 UTC)

- **GOAL:** Finish the iOS parent/App Clip implementation without treating unpassed signed-device gates as functional.
- **DONE (verified):** In the mounted-volume worktree, the device-independent iOS slice is implemented and statically reviewed: injected per-attempt connection providers, one-shot App Clip listener, nonpersistent exact-candidate WebKit bootstrap, send-only chooser, disk-only picker staging, narrow ATS, bounded persistent automatic diagnostics, request validation tests, documentation, and removal of the caller-free duplicate send screen. Plist parsing, `git diff --check`, caller/security scans, raw delimiter checks on new Swift files, and a real collector POST/GET round trip passed. Prior history also proves the established no-local-Swift workflow: user-approved proxy push → macOS-15 XcodeGen/Xcode CI → failed-log repair → simulator tests/XCResult screenshots → visual corrections. Unrelated Android work remains untouched.
- **IN PROGRESS:** None locally. The changes remain uncommitted and Swift-uncompiled; the active App Clip still defaults to the legacy outbound provider because the authenticated Android BLE envelope/protocol-v1 body factory is absent.
- **NEXT STEP:** With explicit push authorization, publish only this scoped iOS/docs diff through the GitHub proxy and run the existing macOS CI compile/tests before any active reverse-provider wiring.
- **KEY PATHS:** `ios/AppClip`, `ios/SharedCore`, `ios/SharedUI`, `ios/Tests`, `ios/project.yml`; frozen plans in `/root/Documents/Codex/2026-08-08-find-the-ios-app-clip-project/`.

### 2026-08-12 00:23 UTC — iOS continuation risk pass

- **VERIFIED:** The live worktree exists on the mounted `/dev/sdc` volume and has HEAD `ee8d555`; `git status` shows unrelated Android modifications/untracked files, while `git diff 90f401c..HEAD -- ios` is empty.
- **VERIFIED:** `ClipApp → ClipHomeView → ClipSendCoordinator` remains the active App Clip path. `ClipSendCoordinator` calls `HotspotJoiner.join` and constructs `FileSender(host:port:code:)`; `FileSender` opens outbound Wi-Fi-pinned TCP. `ClipSendView` is an unused duplicate with the same blocked route.
- **VERIFIED:** The frozen hotspot plan requires Android-initiated TCP into an App Clip `NWListener`, with a real `WKWebView` bootstrap carrying an opaque authenticated body. The authenticated BLE bootstrap envelope and protocol-v1 crypto are Android/iOS shared contracts and are not present in source.
- **ASSUMPTIONS:** Network/WebKit API signatures and delegate behavior must be re-read from current official Apple contracts before dependent code is written. No assumption is made that the signed App Clip combination succeeds on hardware.
- **RISKS:** one-shot continuation races; cancel/background listener leaks; main-actor WebKit ownership; staging memory fallback; stale parent/App Clip callers; diagnostics lost before 2xx; UI states that imply transport success before Android acceptance.
- **DECISION:** Implement only the contract-independent iOS infrastructure and cleanup now. Keep opaque authenticated bootstrap bytes as an injected input and do not invent BLE credentials, encryption, host discovery, or Aware field mappings.

### 2026-08-12 00:31 UTC — First verification and retry-lifecycle correction

- **VERIFIED:** `command -v swiftc` returned no path and `swiftc --version` failed with `command not found`; this box cannot compile or even parser-check Swift. Plist/static/call-site checks remain reachable locally; real compilation requires the existing macOS CI.
- **VERIFIED:** The first implementation pass added the provider split, reverse-listener/WebKit infrastructure, send-only App Clip chooser, disk-only picker staging, narrow ATS key, request-bound tests, and removed the caller-free duplicate `ClipSendView.swift`.
- **SELF-REVIEW FINDING:** `AppClipReverseConnector` is a one-shot provider, but the coordinator initially retained one provider across retries. That would make **Try again** fail immediately after the first terminal attempt.
- **CORRECTED:** `ClipSendCoordinator` now stores a provider factory, creates one provider per send attempt, cancels only the current instance, and clears it during teardown.

### 2026-08-12 00:39 UTC — Diagnostics and destination hardening

- **VERIFIED:** Plist parsing, `git diff --check`, call-site scans, and a POST/GET round trip to `/imelog/clipdrop-appclip-reverse` passed; the collector returned HTTP 200 and the exact probe appeared in its readable log.
- **SELF-REVIEW FINDING:** The first `ReverseBootstrapRequest` validation accepted arbitrary HTTP hosts. That could let a malformed authenticated envelope point WebKit at a nonlocal origin, contrary to the no-relay contract.
- **CORRECTED:** The connector now admits only literal RFC1918 IPv4 candidates with exact path/port and HTTP 202; hostnames, public, loopback, link-local, IPv6, query, fragment, credentials, and non-HTTP URLs are rejected. IPv6 remains deliberately gated on HOT-0A evidence.
- **SELF-REVIEW FINDING:** Persistent events loaded on a new launch but were not automatically flushed until the next transfer teardown.
- **CORRECTED:** Both App Clip and parent launch paths now call `DiagLog.flush()` before hotspot work. The bounded queue retains events until a 2xx response, retries while alive, and persists for later launches.
- **VERIFIED BOUNDARY:** `rg` finds no construction of `AppClipReverseConnector` in the active App Clip. This is intentional: source lacks the authenticated Android BLE envelope and protocol-v1 body factory. The active coordinator therefore still defaults to the legacy outbound provider; the invalid App Clip production route is not claimed fixed.
- **SELF-REVIEW FINDING/CORRECTION:** Persisting snapshots captured by concurrent `log()` callers could enqueue a newer snapshot before an older one and leave stale disk state. Persistence now reads the latest bounded queue inside the serial I/O worker before each atomic write.
- **SELF-REVIEW FINDING/CORRECTION:** Decimal IPv4 components with leading zeros can be interpreted inconsistently by URL/network stacks. Candidate validation now requires canonical decimal octets, and a regression fixture rejects `010.0.0.1`.

### 2026-08-12 00:47 UTC — Final local self-review boundary

- **VERIFIED:** The exact tracked diff was inspected; new source hashes are `AppClipReverseConnector.swift` `0fd92c1c…bf15`, `WebKitBootstrapClient.swift` `6900b5ff…fef2`, and `SendConnectionProvider.swift` `13381971…092a`. New files have no trailing whitespace and balanced raw delimiter counts.
- **VERIFIED:** No Swift call site retains `FileSender(host:...)` or constructs deleted `ClipSendView`; coordinator ownership is factory → `provider.acquire()` → `FileSender(connection:code:)`. No App Clip plist contains photo/local-network permission text or arbitrary-load ATS keys.
- **VERIFIED:** No Swift compiler, SourceKit, Xcode, `plutil`, or tree-sitter Swift parser is installed on this box. Therefore the new Swift source is not compile-verified, and no UI/device claim is made.
- **BLOCKER:** Active App Clip reverse wiring requires the complete authenticated Android BLE bootstrap envelope and protocol-v1 body factory, followed by macOS compilation and signed physical HCE/BLE/hotspot/WebKit/listener tests. Inventing those fields from the legacy credential URL is explicitly rejected.
- **DECISION:** Do not finalize or push automatically. Routine manual commits are prohibited here, Claude-owned finalize tooling is forbidden to Codex, and GitHub publication requires explicit user authorization.

### 2026-08-12 01:03 UTC — Mengram/history check: how Claude built iOS without local Swift

- **VERIFIED:** Claude's saved `reference_clipdrop_ios_cistate_2026_08_02.md`, the live workflow, project journal, and local commits all agree: Claude wrote/reviewed Swift on Linux, then—after the user explicitly approved **push to CI now**—pushed through the residential GitHub proxy and used `macos-15`, XcodeGen, unsigned Xcode 16.4 builds, simulator tests, XCResult screenshot extraction, and artifact review.
- **VERIFIED:** The CI loop caught real issues that static Linux review missed: `try?` double-unwrapping and Sendable ownership (`c4725ef`), missing parent AppIcon (`4fa72ea`), public initializer/internal parameter visibility (`a1950c8`), and a screenshot-test local redeclaration (`2e4e02c`). Later CI screenshots drove visual fixes (`e1b7e06`, then `90f401c`).
- **VERIFIED:** The workflow currently still performs both unsigned target builds, real simulator tests, `xcparse screenshots`, and artifact upload. Therefore absence of local Swift is not the blocker to compilation; explicit authorization to publish the current scoped diff is the remaining gate to reuse the proven CI loop.

---

## PREVIOUS STATE  (rewritten 2026-08-05, Phase 1 GREEN)

**2026-08-05 (PHASE 1 DONE — protocol receiver core + JVM tests GREEN):** VERIFIED: wrote the 8-file
pure-Kotlin `com.clipdrop.proto` receiver core (ClipDropProtocol, FrameIO, NameSanitizer, Meta/
MetaParser, FileSink/DirectoryFileSink, ConsentGate/Auto/Latch, ClipDropSession, ClipDropServer),
transcribed 1:1 from `tools/reference_receiver.py`. Wrote `ProtocolSessionTest` + `NameSanitizerTest`
under src/test. `./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.*'` → **BUILD SUCCESSFUL,
20/20 tests pass** (NameSanitizerTest 7, ProtocolSessionTest 13, 0 failures/errors) — mirrors every
test_protocol.py case (happy 3-file sha256, ERR:badcode, zero-file, out-of-order index, missing
index/count, 5-bad-then-good retry, multibyte 255-byte cap, duplicate-name cap) PLUS additions
(consent decline→ERR:declined, unsigned 0xFFFFFFFF length reject, bool size reject, non-string name
reject) AND the `mimic_sender.py` interop test (ran for real — python3 present — server received
files, sha256 matched). VERIFIED FACT: `testImplementation 'org.json:json'` correctly shadows the
android.jar org.json stub in unit tests (Meta.kt uses org.json in main; no "Stub!" error).
This is the frozen wire contract, 100% provable on this box; on-device transport still UNVERIFIED.

**NEXT STEP:** Phase 2 — `ClipDropHostController` (reuse `HotspotConnection.startHost`), `InvocationUrl`
(single LINK_DOMAIN TODO), `QrEncoder` (zxing), `ClipDropService` (ReceiveService FGS pattern),
runtime-permission gate before `startLocalOnlyHotspot`. JVM-test the URL round-trip + newCode();
hotspot itself is physical-phone-only (imelog `CLIPDROP hotspot: UP …`).

---

## PREVIOUS STATE  (rewritten 2026-08-05, Phase 0 GREEN)

**2026-08-05 (PHASE 0 DONE — fork builds green):** VERIFIED: forked `bridge-share-direct` →
`clipdrop/android/` (rsync, excluded build/.gradle/.git/apk/local.properties). Edited `build.gradle`
(applicationId `com.clipdrop.app`, deleted the engine flavor block, `ENGINE="HOTSPOT"` in
defaultConfig, `ANDROID_SEND_ENABLED` debug=true/release=false, added zxing+junit+org.json deps),
`settings.gradle` (root `clipdrop-android`), `strings.xml` (app_name ClipDrop), wrote
`local.properties` (sdk.dir=/opt/android-sdk). `src/` has ONLY `main` (no flavor source sets — safe
to collapse). `./gradlew assembleDebug --no-daemon` → **BUILD SUCCESSFUL in 1m3s** (only warnings in
pre-existing OverlayReceiver.kt). APK = `build/outputs/apk/debug/clipdrop-android-debug.apk` (9.2 MB),
`aapt` confirms `package: name='com.clipdrop.app'`. Gradle 8.7, AGP 8.5.2, Kotlin 1.9.24, JDK 17,
compileSdk 35, android-35 platform present, debug keystore present. GOTCHA: my post-build verify
chain exited 1 (apk-path glob) so the bg task showed "failed" — the gradle build itself was green.

**NEXT STEP:** Phase 1 — write the 8-file pure-Kotlin `com.clipdrop.proto` receiver core +
JUnit suite, matching `tools/reference_receiver.py` byte-for-byte (constants, framing, sanitizer,
META enforcement). Read reference_receiver.py + test_protocol.py + mimic_sender.py FIRST (in
progress this turn), then write once. Gate: `./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.*'`
green incl. the mimic_sender.py interop test.

---

## PREVIOUS STATE  (rewritten 2026-08-05, Fable fork plan)

**2026-08-05 (SONNET-GRADE ANDROID FORK PLAN → `docs/ANDROID_FORK_PLAN.md`):**
Fable (read-only planning agent) READ the BridgeShare source and produced a grounded, copy-this-in
fork plan. Key VERIFIED discoveries (file+line cited in the plan):
- Fork target `bridge-share-direct` already has a REAL `HotspotConnection.startHost` doing
  `WifiManager.startLocalOnlyHotspot` (not a stub), an `engine` flavor incl. `hotspot`, ALL required
  perms + `foregroundServiceType="connectedDevice"` + `RECEIVE_BOOT_COMPLETED`, a `BootReceiver`, a
  `ReceiveService` FGS pattern, a `BridgeRadioCoordinator` + radio-helper, and a `DiagLog.java` that
  ALREADY implements the imelog constraint (bounded queue, validated-Network bind, X-Device) — only
  ENDPOINT (L45) + DEFAULT_ENABLED (L51) need changing.
- BridgeShare's live wire is SHAREit HTTP (`ShareHttpServer` :2999); its `proto/BSHR` framing is dead
  code; NEITHER is PROTOCOL v0 → the ClipDrop receiver is written FRESH.
- No Compose / no coroutines in the fork; core is blocking threads (matches reference receiver).
- **Fork strategy DECIDED**: copy to `clipdrop/android/`, new `applicationId com.clipdrop.app`, keep
  `namespace com.bridge.share`, delete the flavor dimension, hard-code `ENGINE=HOTSPOT`. NOT a 4th
  flavor (would ship a 2nd launcher app — ONE-app rule). Must keep the debug keystore (radio-helper
  signature bind).
- 7 phases with exact file paths/signatures + per-phase acceptance gates. Phase 1 (pure-Kotlin
  `com.clipdrop.proto`, 8 files) is 100% JVM-verifiable here against `tools/test_protocol.py`
  (green this session) + a `mimic_sender.py` interop JUnit test.
- Answer to "is it Sonnet-grade?": YES for phases 0–1 (buildable + provable on this box); device
  phases 2–6 are exact on files but carry a per-item imelog line so ONE physical run closes each.
- Honest gaps flagged IN the plan: invocation-URL domain NOT FOUND (placeholder + TODO); the
  `mode=send` reply choreography NOT FOUND (Sonnet must read `ReceiveCoordinator.swift` +
  `ReceiveByteSource.swift` first); Compose-compiler↔Kotlin version pairing UNVERIFIED (resolves at
  first gradle run); iPhone-reads-Android-HCE-NDEF UNVERIFIED (may ship QR-only).

**NEXT STEP:** user's call to start building. Day-1 = Phase 0 (fork copy + `applicationId`/flavor
edits + `assembleDebug` green) then Phase 1 (the 8-file `com.clipdrop.proto` core + JUnit suite
mirroring `test_protocol.py` + the python interop test → `./gradlew testDebugUnitTest` green). All
direction-independent and device-free.

---

## PREVIOUS STATE  (rewritten 2026-08-05, C-F resolved)

**2026-08-05 (C-F RESOLVED — both directions, Android-send behind a disable flag):**
Owner's decision: the final app does **both sending and receiving**, but Android-side sending is
**gated behind a flag we can disable**. Consequences, now written into `docs/ANDROID_PLAN.md` C-F:
- PROTOCOL v0 is UNCHANGED. Both directions are already expressible via the invocation URL's `mode`
  field (`recv` = iPhone sends / `send` = iPhone receives), which the iOS side already parses.
- Build order unchanged: the RECEIVE path ships first (it's the flagship no-install flow);
  Android-send is built after, behind the flag.
- Flag: one `BuildConfig.ANDROID_SEND_ENABLED` (release=false, debug=true) read through a SINGLE
  `SendAvailability.kt` — mirroring the tracker-app's proven `BuildConfig.APPLE_ENABLED` +
  `AppleAvailability.kt` pattern. No scattered inline BuildConfig checks (one path goes stale).
- The "floating image + edge glow → flick up to send" gesture belongs to the Android-SEND path, so
  it is flag-gated and NOT on the critical path for the first shippable build.
- ONE-APP rule: one applicationId with a gated entry point — NOT a second launcher activity.

**NEXT STEP:** nothing is blocked now. Start Android phase 0-3 from `docs/ANDROID_PLAN.md`: Gradle
skeleton, then the pure-Kotlin protocol core (`ProtocolConstants` / `ControlFrame` / `ProtocolParser`
/ `ProtocolWriter`) with JVM tests run against the existing executable spec
`tools/test_protocol.py` + `tools/reference_receiver.py`. That work is direction-independent and
needs no device. Apply corrections C-A (FINE_LOCATION is a required dangerous permission) and C-B
(API 34 `foregroundServiceType="connectedDevice"`) when phases 4/9 land.

---

## PREVIOUS STATE  (rewritten 2026-08-05, Android planning)

**2026-08-05 (ANDROID PLAN drafted by gpt-oss-120b via Groq → `docs/ANDROID_PLAN.md`):**
Ran the frozen PROTOCOL v0 + iOS state + the owner's UX direction through `openai/gpt-oss-120b`
(`/root/.claude/skills/ask-groq/ask_groq.py`, `--reasoning medium --max-tokens 12000`). Its 12-phase
plan is saved verbatim, with a **CORRECTIONS** section appended. **Do not follow the plan without
reading the corrections** — six issues, three of them VERIFIED-wrong:
- **C-A VERIFIED WRONG**: plan says LocalOnlyHotspot needs no runtime permission. AOSP source
  (`packages/modules/Wifi` → `WifiManager.java` ~L5980) reads
  `@RequiresPermission(allOf = {CHANGE_WIFI_STATE, ACCESS_FINE_LOCATION, NEARBY_WIFI_DEVICES},
  conditional = true)` + javadoc "callers without the permissions will trigger a SecurityException".
  FINE_LOCATION is dangerous and IS required.
- **C-B GAP (verified)**: no mention of the Android 14 / API 34 `android:foregroundServiceType`
  requirement. Needs `connectedDevice` + `FOREGROUND_SERVICE_CONNECTED_DEVICE` or the service
  won't start on 34+.
- **C-C RULE VIOLATION**: plan's diagnostics end in `adb pull` + a non-existent
  `logs.clipdrop.com`. Must use the existing imelog collector (auto-upload, bounded queue).
- **C-D**: `adb shell settings put clipdrop float_ms` is invalid (no such namespace) → use the
  polled live `config.json` pattern.
- **C-E**: `onTaskRemoved` ≠ reboot survival (needs `RECEIVE_BOOT_COMPLETED`); and whether it
  SHOULD auto-start on boot is an undecided product question.
- **C-F — THE BLOCKER**: PROTOCOL v0 has iPhone=sender / Android=receiver, but the owner's
  "flick the image up to send" UX is the **Android sending**. The invocation URL already has a
  `mode` field (`recv`/`send`) the iOS side parses. Which direction the flick drives is UNDECIDED
  and changes what phases 5-7 build.

**NEXT STEP:** settle **C-F** with the owner (flick-up = Android→iPhone `mode=send`, or just
"arm hotspot + show QR" on the existing iPhone→Android path). Everything else in the Android plan
is buildable once that's fixed; the day-one item (pure-Kotlin protocol parser + JVM tests against
`tools/test_protocol.py`) is direction-independent and can start immediately either way.

---

## PREVIOUS STATE  (rewritten 2026-08-05, later)

**2026-08-05 (C2 + C6 FIXED, radar widened — CI run 30976616601 green on 90f401c):**
- **C2 FIXED** (was: every picked file pulled through `Data` in RAM → App Clip jetsam risk on big
  videos). New `StagedPickerFile: Transferable` in `ClipSendCoordinator.swift` uses
  `FileRepresentation(contentType: .item)`; the importing closure copies `received.file`
  disk-to-disk, so RAM stays flat. **API shape VERIFIED 2026-08-05** from Apple's Transferable docs
  + a working sample (`FileRepresentation(contentType:exporting:importing:)`, URL at
  `received.file`, destination must not already exist). The old `Data` path is kept as an explicit
  FALLBACK because whether PhotosPicker vends `.item` for every asset type is **device-UNVERIFIED**;
  DiagLog prints `staged via file-url` vs `staged via data-fallback` so one device run settles it.
  Document-picker path now uses `FileManager.copyItem` + `fileSize(at:)` instead of
  `Data(contentsOf:)` + write.
- **C6 FIXED** (was: ring could read 100% while bytes were still in flight, because `sentBytes`
  counts `.contentProcessed` = bytes NWConnection accepted, NOT bytes the receiver stored). Ring is
  now capped at 99; 100%/`.done` only after `finish()` gets the DONE OK. A true delivered-byte
  count would need per-file ACKs in PROTOCOL v0 — NOT done, and the Android receiver doesn't exist yet.
- **Radar widened**: dropped the 16pt horizontal padding, height 420→460, so the outer ring runs
  near edge-to-edge like the O+ shot. **VERIFIED by viewing the CI render.**
- **NOT done, deliberately:** the connecting halo is still a flat grey circle. The O+ screenshot
  isn't clear enough to tell whether it's flat or a soft gradient, and guessing was refused.

**NEXT STEP:** user's call — (a) the O+ completed-screen shot + the halo treatment (needs a clearer
reference), or (b) start the Android side: BridgeShare UI + the superdrop/namedrop tap animation,
then the O+-style floating image with edge glow that you flick up to send.

---

## PREVIOUS STATE  (rewritten 2026-08-05)

**2026-08-05 (O+ SEND FLOW BUILT + FIRST RENDER REVIEWED; fable #1/#6/#7 closed):**
The invented chooser→ring flow is REPLACED by the real O+ send flow, rebuilt from the user's 8
(upside-down, flipped via PIL into `/tmp/oplus_flip/`) screenshots of the actual O+ Connect iOS app.
- **New files:** `ios/SharedUI/OShareRadarPicker.swift` (PairDrop-style concentric-ring recipient
  picker + the shared `OShareSendHeader` "Send files" bar), `ios/SharedUI/OSharePeerLinkView.swift`
  (waiting-to-accept / connecting peer-link screens), `ios/SharedCore/AppLinks.swift`.
- **Flow now:** ClipHomeView (AirDrop glyph, text UNDER the icon) → photo picker fires immediately →
  `OShareRadarPicker` (tap a device) → waiting-accept → connecting → progress ring → completed
  (Done + "Keep sending" → back to the picker).
- **VERIFIED (CI run 30974253337 green, screenshots viewed):** picker/waiting/connecting all render.
  Defects found by LOOKING at them and fixed in **e1b7e06**: device captions truncated
  ("iPhone 1…") → 2-line + minimumScaleFactor + 110pt column; connecting halo off-centre → offset
  -14pt; radar frame 380→420 + peer caption `.fixedSize()`.
- **fable whole-flow findings closed in 9959b8a:** #1 receive cover dead end → `ReceiveRootView`
  `onClose` + back chevron that declines then dismisses; #6 stale coordinator on repeat invocation →
  `ClipApp` `.id(inv)` + same-link repeat ignored (Invocation/ShareMode now Hashable); #7 dead
  "How to install?" → `AppLinks.fullApp` opened via `openURL`.
- **STILL OPEN:** fable #8/#9 (receive-side 0-file placeholder offer; cancel can't interrupt mid-file)
  are R3/transport-gated. Connection findings **C2** (whole-file RAM staging → jetsam risk) and **C6**
  (progress counts `.contentProcessed`, i.e. buffered, not delivered bytes). Clip still has no
  `TapSession`, so full `InvocationRouter` phase routing (ready→commitGo, transferring→ignore) is
  not wired. The fable **O+ decompile feature-mapping** output (task bmcq6fn1k) is still unread.
- **EVERYTHING here is compile/CI-verified ONLY.** No Mac, no iPhone on this box → nothing is
  device-verified. The #1 device-unknown remains whether `PhotosPicker` actually works inside an
  App Clip (memory says it's a workaround, never blessed by Apple).

**NEXT STEP:** read the CI screenshots from the run for **9959b8a** (downloading to `/tmp/shots7`),
confirm the caption/halo fixes rendered, send them to the user; then either (a) add the O+ completed
screen shot + fix C2/C6, or (b) start the Android side (BridgeShare UI + the superdrop/namedrop tap
animation, then the O+-style floating image with edge glow you flick up to send).

---

## PREVIOUS STATE  (rewritten 2026-08-04)

**2026-08-04 (CLIP CHOOSER GREEN + RENDERED — Send files / Receive):** ClipHomeView pushed (a1950c8,
after fixing `public init`+internal-Invocation → made ClipHomeView internal). CI run 30950134985 GREEN:
App Clip + parent both compile; screenshot captured + sent. VIEWED: "ClipDrop" title + "Send or receive
files" + blue **Send files** capsule + **Receive** borderless — clean (title mid-screen, buttons pinned
bottom; could tighten spacing later). Send→picker→recipient-select+progress; Receive→connect/accept+progress
(existing screens). **NEXT STEP: user feedback on the chooser (layout tweak?), then wire + screenshot the
next screens in the flow (send recipient-select+progress; receive connect+progress) so the whole path is
visible. Also pending: real-app simctl screenshots for the ScrollView/Lottie screens (tiles + animations).**

**2026-08-04 (CLIP FLOW settled — chooser → connection → progress; NOT pushed, awaiting confirm):** User
refined: the clip is a SMALL Send/Receive app (built ClipHomeView chooser in ios/SharedUI, uncommitted).
FULL FLOW both directions END on the progress circle: **Send:** chooser → tap Send → system photo picker →
**choose recipient** (device-select screen — my OShareSendScreen device-list, titled "Send") → **transfer
w/ the progress ring** → done. **Receive:** chooser → tap Receive → **connection screen** (incoming device
connecting / accept — my OShareReceiveScreen) → **transfer w/ the progress ring** → done. KEY: the
connection + progress screens ARE the ones already built (device-list panel + OShareDeviceTile ring;
receive/accept + ring) — the chooser just routes into them (ClipHomeView→ClipSendRootView / ReceiveRootView
already does this). Nothing wasted. User REJECTED the push of ClipHomeView — wants the whole flow confirmed
first. **NEXT STEP: confirm the flow with the user, then push to compile + screenshot the whole path
(chooser → send-select+progress / receive-connect+progress). Files staged-not-committed: ClipHomeView.swift
(SharedUI, new), ReceiveRootView moved Parent→SharedUI, ReceiveCoordinator.forInvocation, ClipApp→chooser,
ClipSendRootView autoPickOnAppear, OShareStrings clipSend/clipReceive, ScreenshotTests clip-home shots.**

**2026-08-04 (MAJOR DESIGN PIVOT — iPhone app = the iOS O+ Connect app, from user screenshots):** After
seeing the CI screenshots the user gave 3 corrections + reference images of the REAL iOS O+ Connect app
(uploads: `/root/.claude/uploads/15c25bc7-34ce-4e05-b7f1-c021be492e07/` — 39b8c7b1 App-Clip system cards;
38fef635 O+ Connect SEND tab; f2aa9f1e ACCEPT tab "Waiting for sender"; 389849cf + e9b437af RECEIVE
"Receive files" connecting + Wi-Fi-join dialog; 5964b2a4 BT-permission over Accept). **KEY CORRECTIONS:**
(1) the App Clip's FIRST screen is Apple's SYSTEM card (hero image + Open + "Powered by") — I do NOT design
it; my UI starts after Open. (2) After Open the clip IS the O+ Connect app — NOT a "Send to iPhone?" device
picker. The real iOS O+ Connect is a TWO-TAB app: **Send tab** ("O+ Connect" header + gear; phone+blue-radar
illustration; "Ask the recipient to turn on OPPO Share, OnePlus Share, or realme Share in Quick Settings.";
"Select files to send"; two cards **Photos or videos** [Apple Photos icon] + **Files** [blue folder]) and
**Accept tab** (concentric radar rings with THIS device icon+name in center; "Waiting for sender to send
files…"; "Ask the sender to send files using 'Share with iPhone'.") with a bottom **tab bar: Accept · Send**;
plus a **Receive-files connecting** sub-screen (back + "Receive files"; iPhone…link…OPPO device row; system
Wi-Fi-join dialog; "Connecting… You are connecting to the other party's hotspot."). (3) "Send to iPhone?" →
just **"Send"**. NOTE: the iOS IPA is FairPlay-encrypted (no layouts) so THESE SCREENSHOTS are the spec, not
the Android share.xml I built from. User LIKES the visual polish of my screens (searching-for-devices, send)
— keep the type/buttons/colors, restructure to the tab app. App Clip = full-screen scene after the card
(can't float as a bottom sheet over another app). **NEXT STEP: map the tab-app spec from the screenshots
(done above), CONFIRM with user, then rebuild: (a) Accept·Send bottom tab bar, (b) Send tab (illustration +
hint + Photos/Files picker cards), (c) Accept tab (radar + waiting), (d) Receive-connecting screen — reuse
the working PhotosPicker + HotspotJoiner + FileSender/ReceiveCoordinator. Supersedes the share-panel-as-entry
approach (OShareSendScreen device-list). The O+ share-panel views may still serve the full app, TBD.**


**2026-08-04 (STEP 5 FIRED — PUSH to macOS CI, Opus):** User approved "push to CI now". Committed step 4
(a468b46→4bc59bb after trailer strip), added a `build-for-testing` step to ios-build.yml so CI also
COMPILES ClipDropTests (was build-only), stripped all 18 Claude co-author trailers (sole-author-on-GitHub
rule), pushed branch `hk/add-per-item-ios-implementation-plan-and` via git-push-proxy (residential IP
37.212.32.98) → new remote branch, tip 4bc59bb. CI run **30943039443** (workflow ios-build, macos-15)
IN_PROGRESS on 4bc59bb: brew xcodegen → xcodegen generate → xcodebuild ClipDropClip + ClipDrop + tests,
all unsigned. **CI RUN 1 (30943039443, sha 4bc59bb): App Clip BUILT CLEAN ✓** — the whole SharedCore (Invocation,
TapSession, InvocationRouter, AppGroupStore, ReceiveByteSource, ReceiveCoordinator, FileSender,
HotspotJoiner, ClipSendCoordinator, DiagLog) + SharedUI O+ shell + AppClip all COMPILE (first real
verification). **Parent target FAILED — one error only, NOT Swift:** `Assets.xcassets: None of the input
catalogs contained a matching app icon set named "AppIcon"` (actool). The app target requires an AppIcon
set; the clip doesn't. No Swift errors → step-4 ParentApp/ReceiveRootView compile fine. FIX: added
`ios/SharedUI/Assets.xcassets/AppIcon.appiconset` (Contents.json single 1024 slot + opaque 8-bit-RGB
#006aff placeholder, real art TODO); committed 4fa72ea, pushed. **CI RUN 2 (30943395329, sha 4fa72ea) = GREEN ✓✓** — ALL steps success: xcodegen generate, Build App
Clip, Build parent app + clip embed, Compile tests (build-for-testing). FIRST REAL VERIFICATION: the entire
blind-written iOS codebase COMPILES on real macOS/Xcode — both targets (ClipDrop + ClipDropClip) + the
ClipDropTests target. PRECISE STATUS: compile-verified only. NOT yet: tests are COMPILED but not EXECUTED
(build-for-testing, not `test` — no simulator run step); UI NOT rendered/seen (no screenshots). **NEXT STEP
= DONE both at once. Added `ios/Tests/ScreenshotTests.swift` (ImageRenderer → XCTAttachment(.keepAlways)
for home/send/receive/install screens, light+dark) and swapped the CI `build-for-testing` step for a real
`xcodebuild test` on a simulator picked by UDID (`simctl list devices available | grep iPhone`) with
`-resultBundlePath TestResults.xcresult`, then `xcparse screenshots` → upload-artifact `screenshots`.
This ONE run both RUNS the logic tests and PRODUCES the UI screenshots (user asked to see UI then run
tests). Pushed fdf387a; CI run 3 (30944610292) = GREEN — tests PASSED (Core/UIState/Receive all ran) and 7
screenshots captured + uploaded + downloaded + sent to the user. **FIDELITY READ (I viewed them):** static
UI is FAITHFUL — title bars, labels, O+ colorful capsule buttons, the receive COUI alert dialog (scrim +
164² thumbnail + message + Decline/Accept), back arrow, "3 selected"/Start-sending/hint all correct.
**TWO apparent defects are ImageRenderer SNAPSHOT LIMITATIONS, not app bugs** (saved
[[reference-imagerenderer-cannot-snapshot-scrollview-lottie]]): (1) device tiles live in a horizontal
`ScrollView` → ImageRenderer renders scroll content blank (tiles absent on send/receive); (2) the searching
graphic is a Lottie `UIViewRepresentable` → ImageRenderer dumps raw layer contents as a giant yellow/red
shape instead of the 161×115 animation. Assets DO resolve (arrow rendered). **NEXT STEP to truly SEE the
tiles + animations = real-app simctl screenshots: boot sim, install the app, add a debug launch-env screen
selector to ParentApp, `simctl launch` per screen, `simctl io booted screenshot`. Then continue O+ screens
(intro/QR/settings). Tests are green; UI static-verified; ScrollView+Lottie need the real-app capture.**

**2026-08-04 (STEP 4 DONE — ParentApp real + send stack shared, Opus; keep-going):** Made the full app a
real routing host. MOVED the send stack AppClip→SharedCore (git mv: FileSender.swift, HotspotJoiner.swift,
ClipSendCoordinator.swift) so ONE send flow drives both the clip and the full app (mirrors TapSession/
InvocationRouter/DiagLog already shared). Added `offersInstall: Bool` to ClipSendCoordinator/ClipSendRootView
(clip=true default → post-send install offer; full app passes false → suppressed). Rewrote
`ios/Parent/ParentApp.swift` (was a 15-line stub): handles BOTH invocation routes (onOpenURL +
onContinueUserActivity/NSUserActivityTypeBrowsingWeb) → parses+routes via InvocationRouter (S2 hard rule:
an installed app MUST handle the same link) → mode=recv shows OShareSendScreen (offersInstall:false),
mode=send shows ReceiveRootView; normal launch shows ParentHomeView; bad link → warning view. PER USER
STEER ("the main app should be mostly what the original o+ was — rebuild from the decompile"): VERIFIED O+
Connect has NO launcher activity (no MAIN/LAUNCHER intent-filter in the decompile manifest) — its only UI is
the share panel (share.xml) + dialogs. So ParentHomeView is NOT a coined landing; it renders the O+
share/discovery panel (OSharePanelSheet + OShareSharePanel, "searching for nearby devices" state). Saved to
memory [[project-oshare-no-launcher-main-is-panel]]. SUPERSEDED 2026-09-12: the parent's production receive byte
source now fails closed through UnavailableByteSource until R3 (real transport, D-NFC1-gated), so Accept no
longer completes through zero-byte FakeByteSource. The parent would need the HotspotConfiguration entitlement
to actually send on-device (compiles without). Fixed a
double-`.replace()` bug that had injected a stray offersInstall field into ClipSendRootView. project.yml
needs no edit (dir-glob sources auto-pick the moved files). ClipApp untouched (default offersInstall=true).
Compile UNVERIFIED (no Mac). **ALL ON-BOX iOS WORK (steps 1–4) IS DONE. NEXT STEP = fable step 5: the
USER-GATED PUSH to macOS CI (git-push-proxy, strip Claude trailer) — one approval retires the entire
compile-unverified pile (SharedUI shell, both coordinators, receive spine, tests). Awaiting user's OK.**

**2026-08-04 (STEP 3 DONE — receive spine R1/R2/R6, Opus; keep-going):** Built the iPhone RECEIVE spine
against a fake source (real transport R3 stays gated on D-NFC1). NEW: `ios/SharedCore/AppGroupStore.swift`
(R1 — group.com.example.clipdrop container, Inbox/<session>/files/* + manifest.json, ReceiveFileWriter
temp→atomic-rename, PROTOCOL.md name sanitizer [strip ctrl+backslash, basename, 255-byte cap, ./..→file,
de-dupe], manifest read/write; injectable inboxRoot for temp-dir tests) + `docs/APP_GROUP_HANDOFF.md`
(the clip↔app contract). `ios/SharedCore/ReceiveByteSource.swift` (R2 — v0-shaped event protocol
hello/fileStart/fileChunk/fileEnd/done + FakeByteSource with a truncated-tail mode).
`ios/SharedCore/ReceiveCoordinator.swift` (R2/R6 — @MainActor ObservableObject; enforces Limits [64KiB
control, 0..4GiB size, ≤10000 files, monotonic index, consistent count, DONE-needs-count, sanitized names];
streams each file to a temp, commits atomically only at exactly `size` bytes → truncated leaves no real
file; emits OShareReceiveScreenState + keeps the sender tile ring in sync; DiagLog every phase, flush at
end; `.demo()` factory). `ios/Parent/ReceiveRootView.swift` wires OShareReceiveScreen←coordinator.
`ios/Tests/ReceiveTests.swift`: sanitizer, atomic-commit, manifest round-trip, and the R2 verify (2 files +
truncated 3rd → exactly 2 committed, transfer=.disconnected; all-complete → .done). CROSS-TARGET FIX: moved
`DiagLog.swift` AppClip→SharedCore (Parent target doesn't compile AppClip/, but SharedCore ReceiveCoordinator
needs DiagLog) — git mv, all targets still compile it. Compile+behaviour UNVERIFIED (no Mac); logic proven
only by the unit tests (which the step-5 CI run will actually execute). **NEXT STEP = fable step 4: make
ParentApp real — route onOpenURL/onContinueUserActivity through InvocationRouter + host OShareSendScreen
(reuse ClipSendCoordinator pattern) + ReceiveRootView; then step 5 = the user-gated PUSH to macOS CI.**

**2026-08-04 (STEP 2 DONE — ClipDropTests target + pure-map tests, Opus; keep-going):** Added the
`ClipDropTests` unit-test target (type bundle.unit-test, dep on ClipDrop) to ios/project.yml + a `ClipDrop`
scheme whose test action runs it (`xcodebuild test -scheme ClipDrop`). Two test files under ios/Tests/:
CoreInvocationTests (Invocation parse: mode default=recv, mode=send n/bytes, name default, reject
missing-field / port 0 / non-numeric port / unknown-mode→recv; InvocationRouter routing per phase;
TapSession.commitGo idempotency = the N2 "two GOs in .ready commit once") and UIStateTests
(OShareTransferState.statusText → OShareStrings for every case + ringProgress; TapPhase→SendPhase via a
compile-time-exhaustive switch = the real 1:1 guard). Verified every referenced symbol exists
(OShareStrings.pending/connecting/…/hasReceivedPercent, formatted(_:_:) variadic). Tests are
COMPILE-UNVERIFIED (no Mac) — they exist so the step-5 CI run verifies logic, not just syntax.
**NEXT STEP = fable step 3: R1 AppGroupStore (Inbox/<session>/manifest.json, temp→atomic) + R2
ReceiveCoordinator (ReceiveByteSource protocol, v0 caps, fake source) emitting OShareReceiveScreenState +
wire OShareReceiveScreen; add R6 DiagLog lines.**

**2026-08-04 (STEP 1 DONE — design-debt extraction batch, Opus; keep-going):** All 5 remaining design
items folded, every value pulled from the O+ decompile:
(1a) SECONDARY BUTTON — `.plain` OShareButton is now Widget.COUI.Button.Large.Borderless: transparent bg,
label = ?couiColorLabelPrimary #e6000000/#e6ffffff (NOT blue), disabled = couiBtnSecondaryTextColorDisable
#42000000/#28ffffff (new labelPrimary/labelPrimaryDisabled tokens + labelColor switch). Decline/Cancel no
longer bare text. (1b) RECEIVE SURFACE — replaced the tip-card with the O+ receive.xml COUI ALERT DIALOG:
centered 164² thumbnail (receive_dialog_* dimens, 24pt below) + receive_ack_message + Decline/Accept on a
22pt coui_color_surface (dialogCornerRadius 22, dialogSurface, dialogContentText tokens), over a scrim;
now a centered modal (ZStack) not an inline card. (1c) STATUSLINE — removed the free-form dev string
(`OShareSendScreenState.statusLine` deleted); UI status now comes ONLY from the tile's OShareTransferState
(§4 enum, O+ strings); added `waitingForSecondTap: Bool` to drive the transferring "hold near" hint;
ClipSendCoordinator's diagnostics rerouted to DiagLog (auto-upload, off-UI). (1d) SECTION LABELS —
couiTextAppearanceSmallButton 12sp sans-serif-medium (new sectionLabel font) replacing the flagged tips
stand-in. (1e) INSTALL-CARD TITLE — 18sp medium (IntroTitleStyle / ios_intro_title_text_size, new
introTitle font) replacing 14sp. Touched: OShareTokens, OShareButton, OShareDeviceListView,
OShareInstallOfferCard, OShareUIState, OShareSendScreen, OShareReceiveScreen, ClipSendCoordinator.
Compile+visual UNVERIFIED (no Mac). **NEXT STEP = fable step 2: add the ClipDropTests target (D-OQ5) +
the pure-map tests (Invocation mode parse, TapPhase→SendPhase, transfer→statusText, router idempotency).**

**2026-08-04 (PRIORITIZED NEXT-STEPS plan, fable):** Ordered execution list decided (full rationale in
the 2026-08-04 chat reply). Order: (1) on-box design-debt extraction batch — couiButtonColorfulWhiteStyle
secondary button, receive.xml accept/decline surface, enumerate statusLine, couiTextAppearanceSmallButton
size + inter-tile spacing, install-card 18sp; (2) ClipDropTests target (D-OQ5) + pure-map tests;
(3) R1 AppGroupStore + R2 ReceiveCoordinator (fake source) + ReceiveScreen wiring; (4) ParentApp real
shell (N5: router + 3 screens); (5) **PUSH → macOS CI compile gate** (needs user approval, git-push-proxy)
— one push carries the whole unverified pile; fix red until green; (6) CI simulator-screenshot job →
first VISUAL verification, fold fidelity diffs; (7) Android Phase 5 scaffold + Kotlin v0 receiver +
JVM tests (NOTE: ROADMAP step-20 gate says Android-after-device-test — recommend user overrules since
device test is hardware-blocked); (8) Android system layer: LOHS, URL builder w/ mode, HCE Type-4
emitter + APDU tests (N8), Route-0 GO-gate (N9), tag writer (N10), DiagLog (28); (9) Android O+ UI (27)
+ redroid mimic_sender proof (29); (10) user/hardware: Apple account+TeamID placeholders, Mac signed
build, Local Experience, DEVICE_TEST §6 clip-send; (11) full device matrix + NFC R-NFC1 proof + 15MB
size gate. **NEXT STEP = item 1: extract couiButtonColorfulWhiteStyle + receive.xml from the decompile.**

**2026-08-04 (DESIGN review by codex+fable, folded quick wins; keep-going):** User asked for a design-
perspective review from fable+codex. Both aligned: token/string discipline is genuinely good, but the
COMPOSITION + a few fidelity breaks give it away. **Folded (extracted values only):** P0 dark mode —
AppTheme forceDarkAllowed=true (styles.xml:204) so O+ auto-inverts black text in dark → gave
shareAppText/shareTitle/deviceLabelText/backgroundProgress inverted white-alpha dark values; ring arc
Color.accentColor→OShareColor.primary; tile PLATE now 52pt (=glyph) so the 62pt ring actually encircles
it; subscript badge fixed to ConstraintLayout angle (135° clockwise-from-top, x=r·sin y=-r·cos,
device_adapter.xml); success anim CENTRED; capsule .continuous→.circular; disabled dims LABEL 54% (keeps
fill); added OShareButtonPressStyle (press dim); ≥44pt tap targets on the two text links. Also DONE:
ClipSendCoordinator + ClipApp swap (ClipApp.launched→OShareSendScreen; ClipSendView superseded).
**STILL OPEN (structural design debt, extract-first):** (1) BOTTOM-SHEET CONTAINER — biggest coherence
gap: share.xml is transparent because it lives in a COUI bottom sheet (16dp top corners, coui popup
surface); build OSharePanelSheet + host both screens in it + drop OShareSharePanel's greedy Spacer
(fixes the send-screen void). (2) receive.xml EXISTS in the decompile — extract the real accept/decline
surface instead of the tip-card. (3) couiButtonColorfulWhiteStyle for the .plain secondary button
(Decline/Cancel are bare text). (4) enumerate statusLine (drop free-form dev copy). (5) extract
couiTextAppearanceSmallButton size + RecyclerView inter-tile spacing. (6) install-card title 18sp vs
14sp (GAP-4). Compile+visual UNVERIFIED (no Mac). **NEXT STEP:** build OSharePanelSheet (item 1).

**2026-08-04 (UI shell COMPLETE + O+ button styling, Opus; keep-going mode):** User steer: NO ugly
default-SwiftUI controls — must look like iOS/O+. Extracted the REAL COUI colorful button
(couiButtonColorfulDefaultStyle->Widget.COUI.Button.Large): fill primary #006aff/#1875f5, white 16sp,
44pt, 21.5 radius; tokens (primary/onPrimary/buttonHeight/Radius/HPadding/OShareFont.button) + built
`OShareButton` capsule (.colorful/.plain), re-skinned every button OFF `.borderedProminent`. Built
composites `OShareContentArea`+`OShareSharePanel`, Phase C `OShareSendScreen`/`OShareReceiveScreen`/
`OShareInstallOfferCard` (QRIntro deferred: GAP-4). Coined+flagged clip_* picker/retry strings.
**Fable review5 (foreground) NO compile blockers**; folded 1/2/4/5/6/8. Compile+visual UNVERIFIED (no Mac).
**NEXT STEP:** ClipApp swap + Phase D — `ClipApp.launched`->`OShareSendScreen` via a new
`ClipSendCoordinator` (absorbs ClipSendView.send, maps TapPhase->SendPhase), deleting ClipSendView's
`.borderedProminent` body (review5 finding 3 = last default control in the shipping path); then
ReceiveCoordinator + ClipDropTests (D-OQ5).

**2026-08-04 (Phase B leaves complete — build→review→fold loop, Opus):** Folded Fable review3 (leaf
batch 1, compile-clean): re-added `OShareDeviceTile.subscriptAsset` param + 135°/28pt badge slot;
`OSharePanelTitleBar` background now BEFORE the 16pt trailing margin (§1a margin, not padding); flagged
the sharing-off button stand-ins; fixed 2 stale comments. **Built remaining Phase B leaves:**
`OShareDeviceListView` (§1b My/Other device rows of tiles, driven by OShareDeviceTileState),
`OShareTipCard` (§3 card_bg-token card), `OShareTipsContainer` (§1c hint + quickGuide + card) — all
tokens/strings/real-assets, light+dark previews. Flagged stand-ins: section-label font
(couiTextAppearanceSmallButton size unextracted), inter-tile spacing (default), tipcard 8pt title
literal. Compile-UNVERIFIED (no Mac). **Fable review4 folded** (no blockers): badge angle now derives from deviceSubscriptAngleDegrees token, import Foundation added, quickGuide link font flagged, deviceRow inset noted.
**NEXT STEP:** read review4, fold blockers; then the composites `OShareContentArea` (222pt frame, 3-state
tween switch) + `OShareSharePanel` (TitleBar→ContentArea→TipsContainer); then Phase C screens
(OShareSendScreen/OShareReceiveScreen/OShareInstallOfferCard), then swap ClipApp `.launched` to the O+
screen (delete ClipSendView invented body), then Phase D wiring.

**2026-08-04 (UI review-fold + Phase B leaves 2-4, Opus builds → Fable reviews):** Folded Fable's
UI-review (review2): **tile REWIRED to real O+ assets** — `OShareDeviceTile` now renders
`Image("oshare_icon_default_bg")` + `Image(glyphAsset)` (glyphSystemName→glyphAsset), ring drawn OVER
the plate; removed 3 invented values (accent plate/opacity/glyph-size); only ring-stroke 3pt + accent
arc remain flagged stand-ins. Also folded: `.done`→"100% received" stand-in comment; receive-state
`transfer` marked AUTHORITATIVE (tile derives from it); UX_SOURCE §6 SUPERSEDED (assets ARE extracted).
**Built Phase B leaves:** `OSharePanelTitleBar` (§1a), `OShareSearchingView` (§1b view_empty),
`OShareSharingOffView` (§1b view_close) — each tokens/strings/real-assets only, with light+dark
PreviewProviders. Compile-UNVERIFIED (no Mac). **Fable leaf-review IN FLIGHT** (pid 3637431 →
/tmp/fable_review3.log). **NEXT STEP:** read review3, fold blockers; then remaining Phase B leaves —
`OShareDeviceListView` (uses OShareDeviceTile + state.glyphAsset), `OShareTipsContainer`+`OShareTipCard`,
then composites `OShareContentArea` + `OShareSharePanel`; then Phase C screens.

**2026-08-04 (UI BUILD — Phase A + B-1 done, Opus):** Executing `docs/UI_BUILD_PLAN.md`. **Phase A gaps
GAP-1/GAP-2 resolved from the decompile:** GAP-1 was a non-conflict — `TipsTitleStyle`=14sp
(`tip_title_text_size`, dimens.xml:2240) is DISTINCT from `TipsHintStyle`=12sp; added
`OShareFont.tipTitle`. GAP-2 — added the missing verbatim strings `introTitle2` (ios_intro_title2),
`introContent3` (ios_intro_content3), `saveReceivedFiles` (color_runtime_storage_permission_description)
+ the one COINED `clipTapAgainHint` (D-OQ1, flagged) to `OShareStrings.swift` and `UX_SOURCE.md §4`.
**Phase B-1 built:** `ios/SharedUI/OShareUIState.swift` — the single value-type state tree every view
renders from (OShareTransferState with the ONE statusText mapping + ringProgress; tile/panel/tips/
send/receive states), per plan §2. Also earlier this session built `OShareDeviceTile.swift` (§2 tile).
All Swift compile-UNVERIFIED (no Mac). GAP-3/4/5/6 (receive-sheet layout, intro/QR tokens, badge asset,
QR gen) deferred to their screens, flagged. **NEXT STEP:** Phase B leaves per plan — build
`OShareUIState` previews then `OSharePanelTitleBar`, `OShareSearchingView`, `OShareSharingOffView`,
`OShareDeviceListView` (map `glyphAsset`→tile — note tile currently takes an SF-Symbol placeholder),
`OShareTipsContainer`/`OShareTipCard`, `OShareContentArea`, `OShareSharePanel`, each with fake-state
PreviewProviders. Then Phase C screens, then Phase D wiring (fold Fable review findings 2-6).

**2026-08-04 (UI-FIRST PLAN LANDED → `docs/UI_BUILD_PLAN.md`, fable):** Complete UI-shell build plan
from UX_SOURCE: component inventory (9 new SharedUI views: panel title bar / 222pt content area with
its 3 states / tips container / tip card / share-panel shell / send+receive screens / install-offer
card / QR-intro), a single `OShareUIState` model (OShareTransferState covering
Pending→Connecting…→%received→Canceling/Canceled/Disconnected/done + panel searching/deviceList/
sharingOff + send SendPhase + receive Offer), clip-vs-parent composition, build order A(extract
gaps)→B(leaves+previews)→C(screens, delete ClipSendView presentation)→D(wiring seams:
SendScreenActions closures, ClipSendCoordinator emitting OShareSendScreenState,
InvocationRouter-only URL entry, ReceiveTransport protocol). VERIFIED gaps found while planning:
GAP-1 TipsTitleStyle 14sp (UX_SOURCE:94) vs 12sp (OShareTokens:152) CONFLICT; GAP-2 D-OQ1/D-OQ6
strings (clip_tap_again_hint, ios_intro_title2, ios_intro_content3, how_to_install) cited in
DECISIONS.md as "added to UX_SOURCE" but ABSENT from UX_SOURCE §4 and OShareStrings.swift; GAP-3
no receive-sheet layout extracted; GAP-4 intro/QR tokens missing; GAP-5 subscript-badge asset
missing. **NEXT STEP:** Phase A — resolve GAP-1..GAP-5 in the decompile, update UX_SOURCE +
tokens/strings, then build Phase B leaves per the plan.

**2026-08-04 (BUILD — Opus builds, Fable reviews; user-set split [[feedback_clipdrop_build_model_split_2026_08_04]]):**
Opus implemented the first on-box batch directly (Fable was NOT needed for the code): **N1** — added
`ShareMode` (`mode` recv/send) + optional `n`/`bytes` to `Invocation`; **P1** — `git mv` Invocation
into `ios/SharedCore/` so parent+clip+spike share it; **N2** — new `ios/SharedCore/TapSession.swift`
(@MainActor phase machine launched→picking→ready→transferring→done|failed) + `InvocationRouter.swift`
(pure static: repeat invocation → start/commitGo/ignore, idempotent via `commitGo()` guard); **N3** —
`FileSender` gained `helloReplyTimeout=120` + `onWaitingForSecondTap` and the HELLO await now uses the
long timeout (Route 0: receiver holds HELLO reply until tap-2). All Swift is **compile-UNVERIFIED**
(no Mac; CI gate needs a push). **Fable review IN FLIGHT** (pid 3184094 → /tmp/fable_review1.log) over
the 4 files. Finalize fired for the batch.
**NEXT STEP:** read Fable's review; fix any blockers; then wire N2 into `ClipApp.handle()` +
`ClipSendView` (router-mediated, render the `.ready` "Hold near the other device to send" state) and
proceed to R1/R2 (App-Group receive store). Codex still deferred for N8 (needs the Android gradle
scaffold first). Build order per `docs/PLAN_NFC_RECEIVE_STEPS.md`; directions per `docs/DECISIONS.md`.

**2026-08-04 (NFC + receive merge → fable planning):** Merged the doc-verified NFC tap flow and the
iPhone-receive "way" into the canonical `docs/ROADMAP.md`: added **constraint 6** (NFC tap flow =
`NFC_FLOW_ROADMAP.md`; tap-1 = one RTD-`U` URI record; tap-2 = ANDROID-side Route-0 HCE SELECT-AID +
withhold `HELLO` until GO; `mode` param; Core-NFC Route-2 = portal-gated fallback; NTAG215/216 =
hardware fallback; clip <15 MB) and **constraint 7** (iPhone RECEIVE = clip receive-preview → shared
**App Group container** → "Install ClipDrop to keep these" StoreKit overlay → full app reads container
+ saves to Photos/Files; the one documented durable clip-receive path, per memory
`reference_app_clip_card_editability_receive_2026_06_30`). Also retargeted **step 26** (HCE emitter
canonical, tag writer fallback) and step 14's `ReceivePlaceholderView` note. **fable is running now**
(bg pid recorded in shell; log `/tmp/fable_plan.log`) to write `docs/PLAN_NFC_RECEIVE_STEPS.md` — an
ordered, file-level build plan for both, reconciled with the built `ios/SharedUI` + send spike.
**2026-08-04 (later): `docs/PLAN_NFC_RECEIVE_STEPS.md` LANDED** (fable). Ordered file-level plan for
(A) the NFC tap flow (N1–N12, refining NFC_FLOW_ROADMAP §C against the real tree: Invocation.swift
has no `mode`; FileSender's 30 s reply timeout at :156 → `helloReplyTimeout` ~120 s +
`waitingForSecondTap`; ClipApp's `handle()` at :53-63 must become router-mediated; SharedCore is
still README-only so ROADMAP step 11 = prerequisite P1) and (B) iPhone receive via App-Group handoff
(R1–R7; App Group entitlement VERIFIED already on both targets; wire transport R3 hard-gated on
D-NFC1). Ends with 7 open questions (OQ1 tap-again copy missing from UX_SOURCE, OQ2 D-NFC1
direction, OQ3 portal probe, OQ4 combo-4 product call, OQ5 iOS test target, OQ6 install-caption
copy, OQ7 NTAG stickers + 2nd NFC Android).
**2026-08-04 (OQ1–OQ7 RESOLVED by research, not asking → `docs/DECISIONS.md`):** user: "do research to
find the best ways professionally, mostly sticking to how O+ did." All 7 resolved O+-grounded:
**D-OQ2 (direction) OVERTURNS fable's rec** — per the O+ iOS receive RE
(`reference_oshare_ios_receive_protocol.md`, decrypted binary), the iPhone RECEIVER is the **CLIENT
that dials the sender's hotspot-gateway** (no bind/listen on iPhone); fable had suggested an iOS
`NWListener`. Robustness reason: the host IP is always known, the joined DHCP IP is not. Decision:
**iPhone dials in BOTH directions**, Android is server in both; keep v0 framing + HELLO auth; the only
change is a v0 **receive sub-mode** where Android(sender) pushes after the iPhone dials+authenticates
(connection-initiator decoupled from data-direction) — minimum change, not a re-freeze, Python vectors
preserved. **D-OQ3:** Core-NFC clip entitlement NOT needed (Route 0 canonical) → removes a `[user]`
blocker. **D-OQ4:** iPhone-receive is app-required exactly like O+ (`ios_share_panel_message`); clip =
receive-preview + "Install to keep". **D-OQ1/OQ6:** copy taken verbatim from O+ strings (`Start
sending`, `Install "%1$s" on iPhone`, `How to install?`) + one O+-styled hint key. **D-OQ5:** add
`ClipDropTests` (yes). **D-OQ7:** NTAG stickers + 2nd NFC Android = hardware for device test, not a
build blocker (on-box APDU unit tests prove the emulator).
**NEXT STEP:** begin the unblocked on-box build chain **P1 (SharedCore, ROADMAP step 11) → N1
(Invocation `mode`) → N2 (TapSession/InvocationRouter) → N3** + N8's pure-JVM
`Type4NdefEmulator`/`NdefUrlRecord` APDU tests. Build order per `docs/PLAN_NFC_RECEIVE_STEPS.md`;
directions/roles per `docs/DECISIONS.md`.

**2026-08-03 (later):** ROADMAP **Phase 1 steps 4–8 implemented on-box** (fable). D1 (O+ artwork) +
D2 (Lottie) were APPROVED by the user → recorded in `docs/ASSET_POLICY.md`
(`copy-verbatim-for-private-builds`). Built: `tools/convert_oplus_vector_assets.py` (deterministic
Android-vector-XML→SVG→PDF pipeline via rsvg-convert, refuses missing sources, regenerates the
sha256 provenance manifest — `CONVERT-CHECK-PASS`/`CONVERT-PASS` both VERIFIED on-box);
`ios/SharedUI/Assets.xcassets` (11 imagesets from the REAL decompile incl. drawable-night dark
variants — converted PDFs rendered to PNG and visually inspected: art draws correctly);
`ios/SharedUI/Animations/` (both O+ Lottie JSONs, byte-copies); `ios/SharedUI/OShareTokens.swift`
+ `OShareStrings.swift` (every value cited to dimens/colors/styles/strings.xml);
`ios/SharedUI/LottieView.swift` (`OShareLottieView`, lottie-ios API verified against airbnb
sources); `ios/project.yml` wires SharedCore+SharedUI into ClipDrop/ClipDropClip/ClipDropSpike +
`lottie-spm` 4.6.1 package (YAML parse VERIFIED on-box). Swift is **compile-UNVERIFIED** (no Mac
here) — needs the macOS CI run after a user-approved push.
**NEXT STEP:** ROADMAP steps 9–10 (OShareDeviceTile / OSharePanelView + state views), then push →
CI compile gate for Phase 1 (codex cross-review per the build-order rule).

**2026-08-03 (NFC track, fable — parallel to the UI track):** `docs/NFC_FLOW_ROADMAP.md` exists (written
by a peer session) and I extended it surgically with four things from my own Apple/Android doc reads:
(1) **Route 0** — detect tap 2 on the ANDROID side via `HostApduService`'s AID-select callback and
deliver "go" by withholding the frozen-v0 `HELLO` reply (no iOS NFC entitlement, no banner, no wire
change; iOS side is just a reply-timeout constant + a waiting state) → new **Step 8b** + risk
**R-NFC8** (tap debounce); (2) the single-NDEF-record rule (forums 733048: multi-record → Safari);
(3) forums 724086 — a developer reports Core NFC reader sessions DO work inside an App Clip, and that
a clip invocation delivers only one record with `typeNameFormat == .empty` (URL only); (4) verbatim
`CardSession`/`com.apple.developer.nfc.hce` citations proving the iPhone can never be the tag (EEA +
restricted use cases) → Android is always the card. Nothing in the NFC track is device-verified.
**NFC NEXT STEP:** `[user]` decisions D-NFC1 (Android→iPhone direction needs a protocol addendum) and
the portal probe (Step 3: does an App Clip App ID offer NFC Tag Reading?), then Android Step 8/8b
on-box.

---

**GOAL:** ClipDrop = full iOS app + App Clip (clip does the SENDING) + Android receiver.
**UX RULE (HARD, user 2026-08-02):** the UI is **PULLED FROM OnePlus O+ Connect**. Designing ClipDrop
UI from scratch is FORBIDDEN ("you were bad at that"). Source of truth = `docs/UX_SOURCE.md`,
extracted from the decompile at `/root/agent-work/projects/oneplus_share_fixed/res/`.

**DONE + VERIFIED**
- Protocol v0 frozen; 13/13 machine gate (`tools/verify_fixes.py`); Python reference receiver + tests.
- macOS CI green 3x: `c4725ef`, `d6ce065`, `96d1b84` (Xcode 16.4) — the Swift COMPILES on real macOS.
- `docs/UX_SOURCE.md` written this turn: share panel + device tile + iPhone screens + every dimen,
  style, colour (incl. values-night) and verbatim string, each cited to the decompiled file.

**SUPERSEDED / DEBT**
- Commit `96d1b84` (`ClipSendView.swift`) UI was **invented by me** — a rule violation. Its BEHAVIOUR
  (cancel, retry, idle-timer hold, DONE-ack) is kept; its PRESENTATION must be replaced per UX_SOURCE.
- User correction: O+ Connect does BOTH directions — there is NO direction flip to apply.

**NEXT STEP (exact, superseded by 2026-08-03 merge):** execute `docs/ROADMAP.md` from Phase 0/1. The
first implementation unit is the O+ UI foundation: `ios/SharedUI`, `ios/SharedCore`, asset policy,
asset manifest/conversion, and replacement of the invented `ClipSendView.swift` presentation while
preserving its current send behavior. Do not build Android hotspot/product work until the App Clip
sender device test in `docs/DEVICE_TEST.md` is green or the user explicitly overrules that gate.

**BLOCKED ON USER:** Apple Developer account + Team ID + domain (`docs/PLACEHOLDERS.md`); a Mac +
iPhone + Android to run `docs/DEVICE_TEST.md` §6. DiagLog auto-uploads results to
`https://204-168-163-118.sslip.io/imelog/clipdrop-appclip` — the user is never the courier.

## 2026-08-03 — Master roadmap authored
- VERIFIED: created the prior master roadmap, later merged into canonical `docs/ROADMAP.md`, as a
  dependency-ordered build plan covering the full iOS app, App Clip sender, and Android receiver. It
  names exact repo-relative files per step, includes per-step verification commands/checks, gating
  tags, final file tree, user decision points, and on-box/device/CI risk separation.
- VERIFIED: roadmap was grounded by reading `docs/PROTOCOL.md`, `tools/reference_receiver.py`,
  `tools/test_protocol.py`, `docs/UX_SOURCE.md`, `docs/UI_REUSE_ROADMAP.md`, `ios/project.yml`,
  current App Clip/Parent Swift files, `docs/DEVICE_TEST.md`, `docs/PLACEHOLDERS.md`, and the existing
  project journal/memory notes.
- VERIFIED: `python3 tools/verify_fixes.py` prints `VERIFY-PASS: all 13 fix-list items satisfied`.
- DEAD END (tentative): `python3 tools/test_protocol.py` could not run in this sandbox because
  `socket.socket()` raised `PermissionError: [Errno 1] Operation not permitted`; rerun it in a shell
  profile that permits local TCP sockets before treating protocol loopback as passed for this turn.

## Open unknowns (need Mac + 2 devices — cannot close on this box)
- Does the App Clip **card** fire from our QR/NFC universal link vs Safari fallback (region/iOS/registration)?
- Can the clip **hold a hotspot TCP link** long enough to push N photos foreground, within the ≤15 MB clip size?
- Exact `NEHotspotConfiguration` behavior joining an Android LocalOnlyHotspot (WPA2) from a clip.

## Parked
- Receive-to-iPhone "save workaround" the user recalls — my verified read says clip save is blocked; re-research
  when building receive (does not affect send). See MAKE_OR_BREAK §7.
- Android receiver (foreground hotspot + ServerSocket + MediaStore + QR/NFC emitter) — build AFTER send is green.

## 2026-08-01 — Per-item implementation plans written (docs/IOS_IMPL_PLAN.md)
Read the full spike source this session (FileSender/ClipSendView/ClipApp/Invocation/HotspotJoiner,
project.yml, entitlements, Info.plist, build-on-mac.sh, aasa, MAKE_OR_BREAK §6) and wrote a concrete
plan for every IOS_CHECKLIST.md item 1–21 → docs/IOS_IMPL_PLAN.md. Key design decisions recorded there:
serial-queue one-shot continuation + connect timeout (item 1); stage-to-tmp-BEFORE-hotspot-join
(iCloud originals can't download once on the no-internet hotspot) then chunked streaming (item 4);
PROTOCOL.md v0 framing = HELLO/META(JSON)/DATA-chunks/DONE + OK|ERR ACKs incl. HELLO ACK (items 3/5);
DiagLog buffered + flushed to imelog after hotspot removal (item 6/15); AppClipSpike.entitlements
Hotspot-only variant (item 10); xcodegen parent target w/ on-demand-install-capable clip embed (11).
CURRENT STATE: plan only — no code changed. NEXT STEP: implement Phase 0 items 1–7 in ios/AppClip/
per the plan, then Phase 1 items 9–10 on-box (item 8 CI needs the repo on GitHub = user approval).

## 2026-08-02 — NEXT_STEPS items 1-11 applied on-box (this session)
VERIFIED (read-back greps + `python3 yaml.safe_load` on both YAMLs this session):
- `FileSender.swift`: one-shot connect on serial `DispatchQueue("clipdrop.sender")` + 20 s timeout,
  `.waiting` = log-only transient; Wi-Fi route pin (`requiredInterfaceType=.wifi`, cellular
  prohibited); `Port(integerLiteral:)` (force-unwrap removed); HELLO + DONE replies read via new
  `receiveExact`/`receiveFrame`/`awaitReply` (30 s reply timeout, 64 KiB frame cap); `sendMeta`
  ({v,name,mime,size,index,count} JSON) + `sendRaw` chunks; `SendError` enum.
- `ClipSendView.swift`: two-phase send — stage picks to temp files BEFORE hotspot join (iCloud
  originals need internet), abort if none staged, skipped-count surfaced; after join+connect send
  META then 64 KiB chunks per file from `FileHandle`; names `IMG_%04d.<ext>` 0-based (matches
  `tools/mimic_sender.py:54`); temp cleanup + hotspot remove in defers; "Photos only" caption;
  connect/send failure copy = "Joined Wi-Fi but couldn't reach host:port".
- `ClipApp.swift`: `LaunchState` waiting/launched/noActivity/parseFailed; 5 s no-invocation timeout
  → Local-Experience-prefix hint; parse-failure detail names the missing key with `pass` redacted;
  `.onOpenURL` + `.onContinueUserActivity` share `handle(_:)`; `DiagView` warning screen.
- `Invocation.swift`: guard now rejects `port == 0`.
- `ios/project.yml`: 3 targets — `ClipDrop` parent (sources `Parent/`, `dependencies: embed: true`
  on the clip), `ClipDropClip` flipped to `application.on-demand-install-capable` with full
  `AppClip.entitlements`, `ClipDropSpike` standalone using new `AppClipSpike.entitlements`
  (HotspotConfiguration only).
- NEW files: `ios/AppClip/AppClipSpike.entitlements`, `ios/Parent/{ParentApp.swift,Info.plist,
  Parent.entitlements}`, `.github/workflows/ios-build.yml` (macos-15; xcodegen; unsigned xcodebuild
  of schemes ClipDropClip AND ClipDrop; triggers push+PR on `ios/**`), `docs/PLACEHOLDERS.md`
  (grep-generated file:line inventory incl. the two NEW Parent-entitlement placeholders).
- `HotspotJoiner.swift`: intentionally unchanged — no NEXT_STEPS item touches it.
- Wire contract untouched: `docs/PROTOCOL.md` + `tools/` not edited (frozen).

UNVERIFIED / hypotheses (compile-gated on macOS CI after the user-approved GitHub push):
- All Swift syntax/type correctness (no Swift compiler here). Highest-risk spots: the
  `withCheckedThrowingContinuation` generic annotations, `NWEndpoint.Port(integerLiteral:)`,
  `while let chunk = try handle.read(upToCount:)`, `String(format:"IMG_%04d.%@")`.
- xcodegen embedding the on-demand-install-capable dependency into
  `$(CONTENTS_FOLDER_PATH)/AppClips` (IOS_IMPL_PLAN item 11: confirm in generated pbxproj on Mac).
- DiagLog/imelog auto-upload from IOS_IMPL_PLAN item 6 was NOT built (NEXT_STEPS item 6 scoped it
  to launch state + timeout + redacted parse diagnostics only) — flag for a future pass.

##  — MILESTONE: macOS CI GREEN (Swift compiles)
CI run 30756734256 conclusion=success on commit c4725ef. Phase 0 (Swift harden items 1-7) + Phase 1 (CI item 8) COMPILE-VERIFIED on real macOS (Xcode 16.4, unsigned generic/iOS). Killed "Mac-build-UNVERIFIED". Fixed: ClipSendView try? double-unwrap; Once @unchecked Sendable. Repo IvanChanPing/clipdrop (private), pushed via proxy. NEXT: DiagLog auto-upload (codex, in progress) -> commit+push+CI. Device test (§6) remains user/hardware-gated.

## 2026-08-02 — DiagLog auto-upload implemented on-box
VERIFIED by file read/diff on this Linux box:
- NEW `ios/AppClip/DiagLog.swift`: bounded in-memory buffer (500 lines, 2000 chars per line),
  timestamped lines, `NSLock` for any-actor callers, `NSLog` mirror, foreground-only
  `URLSession.shared.dataTask` POST to `https://204-168-163-118.sslip.io/imelog/clipdrop-appclip`
  with `X-Device` from `UIDevice.current.model` or `iPhone`; failures ignored by design.
- `ClipApp.swift`: logs invocation parsed, parse failed (pass redacted by existing detail helper),
  no-webpageURL activity, and no-activity timeout; failure paths flush immediately because no hotspot
  has been joined.
- `ClipSendView.swift`: one send-flow defer now removes the hotspot config first, logs removal, then
  flushes once. Logs send start, staging skipped/failed/complete, no-photos error, hotspot join ok/fail,
  connect ok, each file sent, DONE ok, and final ERR.
- `FileSender.swift`: logs NWConnection waiting/ready/failed/cancelled, HELLO ok, DONE ok, receiver
  ERR replies, and unexpected reply payloads.
- Untouched per user constraint: `docs/PROTOCOL.md` and `tools/`.

UNVERIFIED: Swift compile/type-check remains macOS CI-gated; this Linux box has no `swift`/`xcodebuild`.

## CURRENT STATE (2026-08-02, session end) — iOS on-box slice COMPLETE + CI-green
- Repo: github.com/IvanChanPing/clipdrop (PRIVATE, branch main). Workflow `.github/workflows/ios-build.yml` GREEN on commit d6ce065 (macOS Xcode 16.4, unsigned `xcodebuild build`). Push via git-push-proxy (Decodo). Classic PAT reinstalled 2026-08-02 (repo+workflow scopes).
- DONE + macOS-CI-compile-verified: Phase 0 Swift harden (NEXT_STEPS items 1-7), Phase 1 (CI item 8, Python receiver item 9, spike/prod entitlements split item 10), Phase 2 (parent+clip App-Clip-type project item 11, placeholder inventory item 12), + DiagLog buffered auto-upload (IMPL_PLAN item 6) -> POSTs to https://204-168-163-118.sslip.io/imelog/clipdrop-appclip after hotspot teardown.
- Protocol v0 (docs/PROTOCOL.md + tools/reference_receiver.py + test_protocol.py) FROZEN + verified (13/13 machine gate + codex/fable dual review SAFE-TO-MOVE-ON).
- Swift COMPILES on real macOS (proven). App WORKING is NOT proven — needs the §6 on-device test.
- BLOCKED ON USER (the only path left): Apple Developer account + Team ID + domain (DEVICE_TEST Step 0 placeholder fill), and a Mac + iPhone + Android for the §6 device test.
- NEXT (when user has hardware): run docs/DEVICE_TEST.md Steps 0-4, say "done"; I curl the imelog collector to read the go/no-go. All-green -> build the real Android receiver (Phase 4).

## 2026-08-02 — NFC Local-Experience plan (no App Store) delivered
VERIFIED on disk this session: parent+clip targets real (`project.yml` clip = application.on-demand-install-capable), entitlements split done, CI builds both schemes, DiagLog + UX item 19 committed (96d1b84). Remaining for NFC tap test = placeholder substitution (TEAMID + bundle root only; domain NOT needed), portal App IDs/app-group/capabilities, Mac build+install, Local Experience registration, NDEF URI tag write (URL must string-prefix-match the registered prefix). Doc correction: MAKE_OR_BREAK §5 "Domain + AASA needed for the real NFC invocation" is WRONG for local-experience NFC — AASA only for Safari banner/Messages/production App-Store path. Plan delivered in chat 2026-08-02.

### 2026-08-02 — UX source corrected to O+ Connect
VERIFIED (read this session): decompiled OnePlus Share at /root/agent-work/projects/oneplus_share_fixed/res has the full iPhone-share UX (share.xml, device_adapter.xml, ios_qr_dialog.xml, view_single_tap_with_apple.xml + ios_* strings). Extracted to docs/UX_SOURCE.md with dimens/styles/colours/strings cited. DECISION (user): no direction flip; build BOTH full app and App Clip; clip sends. DEBT: 96d1b84's invented UI must be replaced.

### 2026-08-04 — Fable review of Opus UI batch (OShareUIState/OShareDeviceTile/Tokens/Strings/UX_SOURCE §4)
Verdict: statically compile-clean, no blockers. Findings (full list in review reply): (1) real glyph/plate PDFs ALREADY in Assets.xcassets (manifest rows 22-31) — SF-Symbol placeholder premise stale; fix glyphAsset seam by rendering real assets in the tile; (2) plate 53pt derivation invented — use deviceIconWidth-2*deviceIconPadding=52; (3) unflagged invented opacity 0.12 + glyph 24pt; (4) done→"100% received" = defensible stand-in, flag as such; (5) OShareReceiveScreenState.transfer duplicates tile transfer — pick one source of truth; (6) UX_SOURCE §6 asset list stale. statusText all 6 §4 strings correct; TapPhase↔SendPhase 1:1 verified; GAP-2 strings verified vs strings.xml:118/264/282.

## 2026-08-04 — Fable review: connect+transfer vs O+ choreography
VERIFIED (from PROTOCOL.md + FileSender/HotspotJoiner/ClipSendCoordinator as pasted in-session):
- Order matches O+ skeleton (descriptor→join→consent→transfer→ack); missing steps: versionNegotiation, manifest-based consent (OFFER/ACCEPT), status/progress feedback. Push-vs-pull role inversion is deliberate.
- C1 Spec divergence: deferred HELLO reply (Route 0 second-tap, 120s) implemented in FileSender but ABSENT from PROTOCOL.md's normative receiver algorithm — Android receiver built from spec would reply instantly, consent gate vanishes.
- C2 Staging buffers whole files in RAM (loadTransferable Data / Data(contentsOf:)) — App Clip jetsam risk on large files.
- C3 No stall watchdog on the transfer loop (only connect 20s / HELLO 120s / replies 30s).
- C4 cancelRequested never checked in staging loops (sender nil then) — cancel during staging proceeds to hotspot+send.
- C5 User cancel during connect throws SendError.timeout ("Timed out").
- C6 Progress counts .contentProcessed (buffered) bytes, not delivered.
Suggestions: OFFER step w/ manifest before consent; hotspot-join timeout; verify NEHotspotConfiguration App Clip entitlement (Mac-build-UNVERIFIED); SSID check (NEHotspotNetwork.fetchCurrent) since requiredInterfaceType pins type not network; UTType-derived mime for Files picks.
NEXT STEP: fix C1 (spec the deferred reply in PROTOCOL.md) before Android receiver work; then C2-C5 in FileSender/coordinator.

### 2026-08-12 — Device-test route: no desk Mac required; CoreBluetooth clarified

- **VERIFIED (Apple doc, `appclip/testing-the-launch-experience-of-your-app-clip` via r.jina.ai):**
  "local experiences only launch an App Clip that's signed for Development, Ad Hoc, or **TestFlight**
  distribution." Local experiences are triggered by "an App Clip Code, QR code, or NFC tag."
  ⇒ A **TestFlight-installed** clip can still be launched by an **NFC tag** through a Local Experience.
  That removes the desk-Mac requirement from `docs/DEVICE_TEST.md` Step 1: macOS is only needed to
  BUILD+UPLOAD, and the repo already has a macOS GitHub Actions runner (`ios-build.yml`).
  Step 1 becomes: add signing to CI → upload to App Store Connect → install via TestFlight on the
  iPhone. Steps 2–5 (Local Experience, receiver, NFC tag, DiagLog) are unchanged.
- **VERIFIED (`appclip/choosing-the-right-functionality-for-your-app-clip`):** CoreBluetooth is **NOT**
  in the "provide no functionality at runtime" list (that list: App Intents, Assets Library, Background
  Tasks, CallKit, CareKit, Contacts(+UI), Core Motion, EventKit(+UI), File Provider(+UI), HealthKit,
  HomeKit, Media Player, Messages/Message UI, Nearby Interaction, PhotoKit, ResearchKit, SensorKit,
  Speech). The only BT restriction is "the ability to maintain Bluetooth connections while the App Clip
  isn't in use" ⇒ **foreground BLE in a clip is allowed**; background BLE is not. This SUPERSEDES the
  blanket "Bluetooth unavailable" phrasing in `reference_appclip_capabilities_clipdrop_2026_08_01`.
- **VERIFIED (Apple forum 702302 + Apple free-provisioning docs):** a free Apple ID / Personal Team
  cannot sign an App Clip — "Personal development teams … do not support the On Demand Install Capable
  capability." Paid Apple Developer Program is required either way.
- **UNVERIFIED / next unknown:** the CI currently builds UNSIGNED (`CODE_SIGNING_ALLOWED=NO`). Adding
  distribution signing + an App Store Connect API-key upload step to `ios-build.yml` has not been done
  or tested.

### 2026-08-12 — Can the $99 be deferred? NO for the clip axis (definitive)

- **VERIFIED** by scraping `developer.apple.com/help/account/reference/supported-capabilities-ios/`
  (curl + parse `<td>` for `figure.icon-checksolid`; the jina reader renders the table EMPTY):
  **On Demand Install Capable (= App Clips) is ADP-ONLY** (paid; not Enterprise, not free), and
  **Hotspot** and **NFC Tag Reading** are ADP+ADEP only. The FREE Personal Team gets exactly nine
  capabilities: App groups, Background modes, Data protection, HealthKit, HomeKit, Inter-App Audio,
  Keychain sharing, Maps, Wireless Accessory Configuration.
- **CONSEQUENCE:** all three make-or-break device risks (clip runs at all / `NEHotspotConfiguration`
  joins the Android LOHS / CoreNFC) are behind the $99. No free-tier route de-risks them.
- **VERIFIED:** the ADP fee is **non-refundable** (Apple Developer Help renewal page + forum threads
  658808 / 122976 / 80313). Fee waivers exist only for nonprofit/edu/government.
- **STILL FREE-TESTABLE, and worth doing first** (plain app, free Personal Team, or even the
  Simulator): PhotosPicker returning bytes, and `FileSender`/`NWConnection` streaming PROTOCOL v0
  against `tools/reference_receiver.py` over an ordinary shared Wi-Fi LAN. That retires risks (1)
  and (3) and the whole Android receiver side for $0, leaving only the hotspot-join + clip-launch
  axis to buy.
- **DECISION PENDING (user):** pay $99 now, or first spend the free pass on the picker+protocol proof.

## 2026-08-12 — Crypto-suite recommendation for protocol-v1 (advisory turn)
RECOMMENDED: Suite 1 (X25519 ephemeral ECDH + HKDF-SHA256 + ChaCha20-Poly1305, per-direction counter nonces) for the session channel; HPKE (RFC 9180, DHKEM-X25519/HKDF-SHA256/ChaCha20-Poly1305) for the one-shot <=4KB WKWebView bootstrap body. NOT Suite 2 (Secure Enclave is P-256-only and worthless for ephemeral per-session keys; App Clip context), NOT Suite 3 (no first-party Noise on CryptoKit; Swift Noise ecosystem fragmented/unaudited — verified via search 2026-08-12).
VERIFIED this session (web): CryptoKit HPKE exists iOS 17+ incl. Curve25519_SHA256_ChachaPoly suite; Tink supports DHKEM_X25519_HKDF_SHA256 + CHACHA20_POLY1305 HPKE; Tink high-level Aead REFUSES caller-supplied nonces and adds 5-byte key prefix (RAW templates omit prefix) -> counter-nonce AEAD on Android must use JCA/Conscrypt ChaCha20-Poly1305 or Tink subtle layer.
UNVERIFIED residuals: CryptoKit HPKE auth-mode availability; exact Android API level (28 vs 29) for JCA ChaCha20/Poly1305; Tink subtle InsecureNonceChaCha20Poly1305 exact class name. Close before spec freeze.
Full rationale + pitfall list delivered in chat 2026-08-12.

## HK LOG
- 2026-09-12 17:11 — source-side protocol-v0 Android-to-iPhone receive sub-mode implemented with Android Sharesheet entry, foreground-service/hotspot direct and authenticated reverse listeners, atomic one-shot offer claim, Android streaming sender, iOS pull/backpressured receive source, App Clip mode=send routing, final-OK gated by coordinator count/bytes/atomic commit, central 10-second generation-checked teardown, protocol-v1 plaintext client-init/role binding/finished proofs/encrypted TCP record envelope/golden vectors, and complete production identity substitution script. Verified: tools/test_protocol.py PASS; protocol_v1_vectors.py --check PASS; XML parse PASS; shell syntax PASS; git diff --check clean. Unverified: Android compilation/JVM sender tests, Swift/Xcode compile, signed device/UI/NFC/hotspot transfer. Blocked on real Apple Team ID, bundle root, and production domain/AASA hosting. / next: Obtain the real Apple Team ID, bundle root, and production domain; run ios/configure.sh with all three, then run authorized Android tests/build plus Xcode/signing and physical two-device App Clip transfer.

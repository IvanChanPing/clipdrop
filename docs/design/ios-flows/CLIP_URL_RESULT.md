# App Clip web-address implementation result

## CURRENT STATE / NEXT STEP

2026-12-10 02:52 — Repository implementation and local checks complete within the authorized scope. Android unit suite: 59 tests, zero failures/errors/skips. Five strict Swift tests added but not executed (no iOS compiler here). Full design read and re-read; final SHA-256 unchanged: 36c255b0f0146925db2cfe2d219287dda7a726171348d9ee6f570bad6f2aecc4. Next: on a Mac run ClipDropTests, then provision deployment identities and perform real clip/NFC/camera acceptance checks. Parent-target association requirement is deliberately not implemented under the current no-Parent-edit rule. No commits or pushes.

## 2026-12-10 02:38 — Scope, reuse and pre-build risk pass

- Reuse InvocationUrl.build/URLEncoder, Invocation(url:), ReverseBootstrapParameters, existing bootstrap request and launch callback convergence. Keep typed/direct parsing, transfer protocol, coordinators and saving unchanged.
- Required envelope: explicitly configured HTTPS host, exact /s, 1024 serialized bytes, unique UTF-8 query keys, canonical private IPv4, bounded fields and complete reverse bootstrap. Preserve mode roles, defaults and invocation equality.
- Catch publication validation errors before NFC/QR publication; guard send byte-total overflow; report field identifiers only. Existing ClipLog/DiagLog already deliver diagnostics to the box.
- No production host, signed identifier prefix or App Store numeric ID is selected by the design. Configuration must remain explicit and fail closed, without choosing a deployment domain.
- Current user instructions override design section 4's parent-target entitlement changes: do not edit ios/Parent/* or the Parent block of ios/project.yml. Parent web handlers/associations stay absent. Apple documents installed-parent replacement of a clip; source routing cannot override that OS behavior.
- Preserve pre-existing dirty journals, design/spec files and tools/__pycache__. Do not edit android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md. Exact pre-edit bytes retained under ignored android/build/clip-url-baseline.
- Android test route: /opt/gradle-8.7/bin/gradle -p android testDebugUnitTest, ANDROID_HOME=/opt/android-sdk, reuse android/build/manual-connect-checks/{gradle-home,android-home,tmp}. iOS cannot be compiled here; Swift tests will be added for a Mac run.

## Files changed

- docs/design/ios-flows/CLIP_URL_RESULT.md — early report and living implementation ledger.
- android/build.gradle — explicit clipLinkHost Gradle property generates BuildConfig.CLIP_LINK_HOST; empty default prevents publication.
- android/src/main/java/com/clipdrop/host/InvocationUrl.kt — bounded canonical builder, explicit host validation, complete bootstrap, private IPv4, summary checks, scalar-safe display-name truncation, checked byte sum and ASCII code generation.
- android/src/main/java/com/clipdrop/host/ArmedCredentials.kt — explicit fixture-host injection while retaining preset session credentials.
- android/src/main/java/com/clipdrop/host/ClipDropHostController.kt — checked send-offer byte aggregation in the existing URL error path.
- android/src/main/java/com/clipdrop/host/ClipDropService.kt — catch arming URL validation, show a credential-free error, and share one URL between NFC and the QR display.
- android/src/test/java/com/clipdrop/host/InvocationUrlTest.kt — canonical fixture/order, UTF-8/scalar limits, invalid formats, private ranges, non-Latin locale, overflow and pure-raster QR round-trip cases.
- android/src/test/java/com/clipdrop/host/ManualConnectTextTest.kt — valid strict-builder fixtures while preserving exact six-field display assertions.
- android/src/test/java/com/clipdrop/host/ArmedCredentialsTest.kt — explicit test host; same preset-field assertions.
- ios/SharedCore/Invocation.swift — separate strict App Clip entry result (landing/session/invalid), exact authority/path and field validation; shared initializer and typed factory unchanged.
- ios/AppClip/ClipApp.swift — converge both callbacks on strict entry, explain bare-prefix launch, and report only field identifiers; identical-session suppression and reverse connector retained.
- ios/AppClip/Info.plist — custom trusted-host validation setting only; no URL registration or scheme.
- ios/AppClip/AppClip.entitlements — configured appclips host and parity with canonical existing Wi-Fi Aware capability; preserve parent/group/hotspot.
- ios/project.yml — ClipDropClip validation host metadata/build setting and generated association; mirror only the custom plist value in the spike because both generate AppClip/Info.plist. Spike capabilities and notification flags unchanged. Concurrent Parent camera additions belong to the other Codex and are preserved.
- ios/Tests/CoreInvocationTests.swift — five strict entry tests covering both modes, identity, default/legacy summary, envelopes, encoding, duplicates, canonical formats, bounds and authenticated bootstrap; legacy tests retained.
- aasa/apple-app-site-association — use explicit signed Application Identifier Prefix placeholder; pre-existing parent applinks block preserved per design.
- aasa/s.html — static query-preserving banner-card fallback template without scripts, redirects, external requests or credential reflection.
- aasa/README.md — exact resource routes, headers, query-log handling and deployment inputs; records the forbidden Parent-target change separately.
- android/src/test/java/com/bridge/share/trigger/SharedNdefHceServiceTest.java — exact 254/255-byte URI transition and 1024-byte URI NLEN/file/payload assertions.

## Test results

2026-12-10 02:52 — Final Android testDebugUnitTest PASS: 59 tests in 11 suites; zero failures, errors or skips. Final log: android/build/manual-connect-checks/clip-url-tests-verified.log. JUnit XML: android/build/test-results/testDebugUnitTest. Build succeeded in 38 seconds. YAML/plist/JSON/banner static checks and git diff --check PASS. Five new strict Swift tests are present alongside the retained legacy/manual/bootstrap tests; no iOS compile/test or real UI/device exercise was performed.

## 2026-12-10 02:49 — Implementation and verification in progress

- VERIFIED: YAML, JSON and both plist files parse. Checked-in clip entitlement dictionary equals project.yml's canonical clip properties; Parent associated domains remain absent.
- VERIFIED: complete design re-read after implementation; SHA-256 remains 36c255b0f0146925db2cfe2d219287dda7a726171348d9ee6f570bad6f2aecc4.
- Android testDebugUnitTest launched with all Gradle/Android homes and Java/worker temp under the worktree, using the prior successful cache. Build session 10109; log android/build/manual-connect-checks/clip-url-tests.log.
- User's concurrent QR implementation has changed ParentApp.swift, Parent/Info.plist and the Parent camera plist key. None of those changes are ours; no overlapping patch was applied.
- No production deployment/account changes. Production host remains empty by design. The standalone spike and notification flags are unchanged.

## 2026-12-10 02:47 — First test results and environment contract

- VERIFIED: retry Gradle log reports BUILD SUCCESSFUL in 1m 37s; JUnit XML reports 57 tests, zero failures/errors/skips. Android Kotlin/Java source compiled.
- Initial run stopped at AndroidLocationsBuildService.AndroidDirectoryCreator before compilation. Installed common-31.5.2 resolver and Android source show ANDROID_USER_HOME takes the preference folder directly, whereas ANDROID_PREFS_ROOT appends .android. Do not assign both to the same folder.
- Removing the deprecated preference variable let the suite run; the analytics library then reported a blocked attempt at /root/.android/analytics.settings. Its installed AnalyticsPaths implementation uses ANDROID_PREFS_ROOT or user.home, so the final run will explicitly place JVM user.home and Android preferences inside the worktree as well.
- Added exact NDEF boundary/full-budget assertions and a ZXing matrix detect/decode check for the same URL at 220/440 pixels. These are byte/matrix tests, not physical NFC or camera tests.
- VERIFIED: shared Invocation stored fields, typed factory, legacy initializer and reverse-bootstrap implementation remain byte-identical to the captured baseline.

## 2026-12-10 02:51 — Review and QR test boundary

- Expanded suite: 59 tests ran; NDEF boundary/full-budget assertions passed. The added default ZXing Detector matrix test threw NotFoundException. No production QR encoder was changed. That result does not establish a physical iPhone camera failure or success.
- Read ZXing 3.5.3 QRCodeReader/DecodeHintType/RGBLuminanceSource and installed signatures: PURE_BARCODE is the documented route for a perfectly aligned generated monochrome raster. The final regression test uses that route with the exact production UTF-8/M/margin settings at 220/440 pixels. Preserve the default-detector failure as a release validation gap rather than equating a raster decode with camera reliability.
- A JShell local-execution probe could not load ZXing (NoClassDefFoundError), so no QR claims rely on it. Use the existing Gradle dependency/test route; no tool installation or production change followed that dead end.
- Parser review: decode query names once after separating items, then validate lowercase ASCII unreserved names and reject duplicate decoded names. Unknown future_2 remains ignored; encoded duplicate %73sid cannot override ssid.

## 2026-12-10 02:52 — Final verification and handoff

- VERIFIED command: ANDROID_HOME=/opt/android-sdk /opt/gradle-8.7/bin/gradle -p android --no-daemon --max-workers=2 -Pkotlin.compiler.execution.strategy=in-process testDebugUnitTest. Exit 0; BUILD SUCCESSFUL; 59/59 passed across 11 JUnit suites.
- Final environment: GRADLE_USER_HOME=android/build/manual-connect-checks/gradle-home; ANDROID_USER_HOME=android/build/manual-connect-checks/android-home; TMPDIR and JVM java.io.tmpdir=android/build/manual-connect-checks/tmp; JVM user.home=the same worktree Android home; JAVA_TOOL_OPTIONS also disables JVM perf-data files. ANDROID_PREFS_ROOT and ANDROID_SDK_HOME unset to avoid conflicting preference resolution. All paths are absolute under this mounted worktree when invoked. Final log has no root-home metrics write warning.
- NDEF tests prove the 254/255-byte URI representation transition, exact URI payload, NLEN and 1034-byte file at the 1024-byte cap. Pure-raster tests round-trip the regular/full-budget URLs at 220 and 440 pixels. Earlier default-detector failure is retained above and does not become a physical scan claim.
- Self-review checked every changed URL caller, credential-free error messages, preset NFC/QR URL parity, private IPv4/bootstrap formats, Unicode byte boundaries, locale behavior, overflow, generated metadata ownership and unchanged shared typed/bootstrap code. No transfer/coordinator/storage implementation changes. No Parent files or peer-created QR tests were edited by this task; project Parent camera changes belong to the concurrent QR task.
- Final design fingerprint matches the complete document re-read during implementation. No latest-design changes were observed.
- Deployment is intentionally incomplete: supply the controlled public host, real signed Application Identifier Prefix/bundle IDs, numeric App Store app ID, signing/provisioning and Apple experience configuration. Serve the static resources with aasa/README.md's exact routes/headers/log policy; verify Apple's CDN and a real iPhone with the parent absent. The design's Parent appclips entitlement instruction conflicts with the explicit no-Parent-edit scope and was left untouched.
- The full app retains no web handlers or associated domains in the inspected configuration. Apple nevertheless documents installed-parent replacement of App Clip invocations; source changes here cannot guarantee OS behavior that contradicts that platform rule.
- No APK assembled; no iOS build attempted; no deployment, commit, push or disabled link-workflow run.

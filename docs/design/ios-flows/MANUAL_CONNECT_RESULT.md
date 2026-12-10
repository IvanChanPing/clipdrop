# Manual connect result

## CURRENT STATE / NEXT STEP
2026-12-10 02:26 — Implementation complete. Android JVM tests: 52 passed, zero failures/errors. Static plist/YAML/routing checks passed. Next: run ClipDropTests and exercise the manual form/transfer on a Mac/iPhone. No local iOS compilation or real UI testing; no commits or pushes.

## 2026-12-10 02:19 — Inspection and pre-build risk pass
- Read MANUAL_CONNECT_SPEC.md. ParentApp currently routes URL invocations to existing ClipHomeView / ReceiveRootView; reuse these screens and coordinators without transfer changes.
- Parent associated domains exist in Parent.entitlements and project.yml; remove both parent entries, preserving App Clip entries.
- Invocation requires SSID, password, host, nonzero UInt16 port and code. Mode chooses direction. Name and incoming summary have defaults.
- MainActivity.showReceiveQr is the only QrEncoder caller; show decoded fields from its exact URL, without bootstrap secrets.
- Validate missing/malformed typed fields visibly; preserve password bytes; never log codes/passwords. Reuse DiagLog and ClipLog upload paths.
- Use scrolling native forms/dialogs so fields remain reachable on small screens.
- Android unit tests authorized with ANDROID_HOME=/opt/android-sdk. No local iOS compiler or Mac; no iOS build attempted.
- Existing dirty journal files, the supplied spec and tools/__pycache__ are unrelated and will not be edited or committed.

## Files changed
- ios/Parent/ParentApp.swift — icon-only typed form, field errors, credential-free logs and existing mode routing.
- ios/SharedCore/Invocation.swift — typed validation and canonical parser reuse; URL parser unchanged.
- ios/Parent/Parent.entitlements — remove parent associated domains; enable existing hotspot join path.
- ios/Parent/Info.plist — explain parent local-network access.
- ios/project.yml — preserve those parent-only metadata changes across XcodeGen generation.
- android/src/main/java/com/clipdrop/host/InvocationUrl.kt — readable six-field rendering from the exact QR URL.
- android/src/main/java/com/bridge/share/ui/MainActivity.java — scrollable QR dialog with selectable 18sp connection fields and existing ClipLog event.
- ios/Tests/ManualInvocationTests.swift — seven typed-input tests covering modes/defaults/encoding/errors/boundaries.
- ios/Tests/ScreenshotTests.swift — supply the new home callback in the light/dark screenshot fixtures.
- android/src/test/java/com/clipdrop/host/ManualConnectTextTest.kt — two JVM tests for readable field parity and secret exclusion.
- docs/design/ios-flows/MANUAL_CONNECT_RESULT.md — early result, risk pass and ongoing evidence.

## Checks
- Android Gradle 8.7 testDebugUnitTest: PASS, 52 tests in 11 suites, zero failures/errors; includes both new ManualConnectTextTest cases.
- Static parent routing, plist/YAML, unchanged App Clip/transfer owners, protected-block audit and git diff --check: PASS.
- Seven added Swift unit tests are present but were not executed: this environment has no Swift/Xcode/Mac. Neither platform UI was driven.

## 2026-12-10 02:24 — Canonical prerequisites and field contract
- VERIFIED: HotspotJoiner joins through NEHotspotConfigurationManager; parent target has no HotspotConfiguration entitlement or local-network purpose string. Add these parent-only prerequisites alongside removal of associated domains.
- Search 1: "site.developer.apple.com NEHotspotConfiguration apply hotspot configuration entitlement required"; opened https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.hotspotconfiguration.md and https://developer.apple.com/documentation/networkextension/nehotspotconfigurationmanager.md — capability required.
- Search 2: "site:developer.apple.com local network Wi-Fi configuration permissions usage description"; opened https://developer.apple.com/documentation/bundleresources/information-property-list/nslocalnetworkusagedescription.md — direct connections to local hosts also require a purpose string.
- Search 3 derived from that direct-unicast discovery: "site:developer.apple.com TN3179 direct unicast NSLocalNetworkUsageDescription local network"; opened https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy.md — outgoing TCP requires access; permission behavior cannot be tested in Simulator.
- Typed contract: six fields SSID, Password, Host (Android IPv4 address), Port, Code, Mode (recv/send from Android's perspective). Defaults: name=device; incoming summary absent; direct existing connection; no reverse-bootstrap fields or Aware advertisement needed.
- Format differences handled: preserve literal SSID/password and URL-special characters; trim surrounding whitespace only from numeric/address/mode fields; reject missing values, invalid IPv4, invalid port, malformed six-digit code and unknown mode.
- Exact pre-edit source bytes retained in .manual-connect-baseline for structural rollback.

## 2026-12-10 02:26 — Implementation and static review
- Added typed Invocation factory with explicit field errors; reuses URLComponents and existing Invocation parser, preserving App Clip parsing.
- Parent home is a scrolling native form with six matching fields and Connect. Valid input routes to the existing shared send/receive screens; validation errors stay on the form.
- Removed both parent web handlers and parent associated-domain declarations; App Clip source/entitlement paths untouched.
- Added parent-only hotspot capability and local-network purpose string in both checked-in metadata and XcodeGen source.
- Android QR dialog now includes decoded fields as selectable 18sp text, scrollable on small displays. It uses exactly the URL encoded into the QR.
- Existing DiagLog logs typed attempt/rejection/routing and flushes automatically; existing coordinators retain network/result logging. ClipLog records Android display without credential values.
- Added 7 iOS validation tests and 2 Android text tests (both modes, escaping, leading zeroes, omission of reverse secrets).
- Static assertions PASS: parent web handlers absent, correct mode routing, entitlement/plist parsing, XcodeGen parent/clip separation, no App Clip source changes, no protected blocks in changed owners; git diff --check PASS.
- Android test preparation: default Gradle version probe failed to load libnative-platform.so. Official Gradle issue 8107 documents writable-user-home isolation; dependency_caching docs specify compatible modules-2 cache copies without lock/gc files. Running isolated testDebugUnitTest in session 95773 with all writable caches/temp under .manual-connect-build.

## 2026-12-10 02:26 — Caller reconciliation
- Found both ScreenshotTests home constructors still used the old no-argument signature. Updated the two fixtures to explicitly pass no-op callbacks, preserving screenshot names and light/dark coverage.
- Contract research: exact query "site:docs.swift.org Swift memberwise initializer missing argument closure parameter", broad "site:docs.swift.org closure function argument syntax", derived "site:docs.swift.org Swift closure inferring type from context unused parameter underscore". Read official swiftlang/swift-book Initialization.md (memberwise initializer section), Closures.md (context inference), and Expressions.md; explicit callback matches the stored function type.
- Parsed project.yml with PyYAML: parent domains absent, hotspot capability present, shared group unchanged; clip appclips domain preserved.

## 2026-12-10 02:26 — Transfer ownership audit
- VERIFIED ReceiveCoordinator.forInvocation defaults missing offer count/bytes to zero and uses OutboundSendConnectionProvider for the full app. NetworkReceiveByteSource still owns join/handshake/receive; outbound provider remains pinned to Wi-Fi.
- Shared send/receive coordinators, byte source, connection providers, protocol and storage are unchanged (scoped git diff empty). Existing diagnostics own connection/transfer outcomes after the typed validation/routing event.
- Seven new Swift tests and two new Kotlin tests inventoried. All ParentHomeView call sites reconciled.
- Gradle 8.7 starts successfully with isolated writable cache; build progressing through Android resource/compile tasks.

## 2026-12-10 02:26 — Final verification
- VERIFIED command: ANDROID_HOME=/opt/android-sdk /opt/gradle-8.7/bin/gradle -p android --no-daemon --max-workers=2 -Pkotlin.compiler.execution.strategy=in-process testDebugUnitTest (isolated GRADLE_USER_HOME, ANDROID_USER_HOME, TMPDIR and JVM temp directory inside this worktree). BUILD SUCCESSFUL, exit 0.
- JUnit XML: 52 tests / 11 suites / 0 failures / 0 errors; ManualConnectTextTest 2/2 pass. Reports: android/build/test-results/testDebugUnitTest. Build log: android/build/manual-connect-checks/android-tests.log.
- Retained disposable build support under ignored android/build/manual-connect-checks; exact pre-edit snapshots under ignored android/build/manual-connect-baseline. Earlier paths in this log describe their locations at execution time.
- Self-review reconciled source callers, credential-free logs, direct shared transfer routing, parent network prerequisites, scrollability, metadata regeneration, and preservation of App Clip/protocol/coordinator/storage files.
- Remaining validation: on a Mac run xcodebuild test -scheme ClipDrop after XcodeGen; then open the full app from its icon, test blank/invalid fields, enter Android QR values and send/receive using the existing screens. Verify web links never open the full app and App Clip invocation still uses its existing route.
- No APK assembled; no iOS build attempted; no real UI exercise; no commits or pushes. Unrelated dirty files preserved.

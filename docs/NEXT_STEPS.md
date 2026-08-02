# ClipDrop iOS Next Steps

STATE: Phase-1 protocol work is done: `docs/PROTOCOL.md` defines v0, and `tools/reference_receiver.py` + `tools/test_protocol.py` are the executable spec the Swift sender must match on the wire. Make-or-break is the iOS App Clip sender: harden Swift, compile it in macOS CI, then run the real iPhone-to-Android device test.

## Ordered On-Box Actions

1. **FileSender connect one-shot + timeout.**
   - File/change: `ios/AppClip/FileSender.swift:20-32` currently resumes the same continuation from `.ready`, `.failed`, and `.waiting`; replace `connect()` with a serial `DispatchQueue`-backed one-shot resolver, keep `.waiting` as transient logging, resume only on `.ready`/`.failed`/`.cancelled`/timeout, detach `stateUpdateHandler` after resume, and start the connection on that queue instead of `.global(qos:)` at `ios/AppClip/FileSender.swift:29`.
   - Why: checklist item 1 says `.waiting(err) -> .ready` can double-resume and trap (`docs/IOS_CHECKLIST.md:7-10`); the implementation plan requires one serial queue plus timeout (`docs/IOS_IMPL_PLAN.md:12-31`).
   - Verify: grep/read-back for the serial queue, timeout, `.waiting` no-resume branch, and handler detach. Compile verification can ONLY happen in macOS CI after a GitHub push; runtime verification is §6(e) on devices.

2. **Pin TCP routing to Wi-Fi and sharpen failure copy.**
   - File/change: `ios/AppClip/FileSender.swift:13-18` currently constructs `NWConnection(... using: .tcp)`; replace it with `NWParameters.tcp`, set `requiredInterfaceType = .wifi` and `prohibitedInterfaceTypes = [.cellular]`, then pass `using: params`. In `ios/AppClip/ClipSendView.swift:57-70`, keep join failure separate from connect/send failure and change the connect/send catch copy to "Joined Wi-Fi but couldn't reach \(invocation.host):\(invocation.port): ...".
   - Why: checklist item 2 says `NEHotspotConfiguration` success does not prove traffic uses that Wi-Fi (`docs/IOS_CHECKLIST.md:11-13`); current `HotspotJoiner.join` only applies the Wi-Fi config (`ios/AppClip/HotspotJoiner.swift:7-20`) and does not control the TCP route.
   - Verify: grep/read-back for `requiredInterfaceType = .wifi`, `.cellular`, and the new joined-but-connect-failed copy. Compile verification can ONLY happen in macOS CI after a GitHub push; route behavior is closed by §6(e).

3. **Read HELLO and DONE acknowledgements before success.**
   - File/change: `ios/AppClip/FileSender.swift:31` currently sends `HI:<code>` and never reads the HELLO reply; add `receiveExact`, `receiveFrame`, and `awaitReply`, then read an `OK`/`ERR:*` frame immediately after HELLO. `ios/AppClip/FileSender.swift:36-39` currently sends DONE and cancels; replace it with send DONE, await `OK`/`ERR:*`, then cancel. Keep `ios/AppClip/ClipSendView.swift:66-67` from setting Done until `finish()` returns.
   - Why: protocol v0 requires HELLO reply and DONE reply (`docs/PROTOCOL.md:20-44`), and sender obligations require reading both before proceeding/reporting success (`docs/PROTOCOL.md:99-103`). Current `.contentProcessed` only proves local handoff, not receiver acceptance (`docs/IOS_CHECKLIST.md:14-15`).
   - Verify: grep/read-back for `receiveFrame`, HELLO reply handling, and DONE reply handling. Wire semantics are matched against `tools/reference_receiver.py` and `tools/test_protocol.py`, but Swift compile verification can ONLY happen in macOS CI after a GitHub push.

4. **Stage photos before hotspot join, then stream from temp files.**
   - File/change: `ios/AppClip/ClipSendView.swift:40-71` currently joins Wi-Fi first, then loads every selected item into `var files: [Data]` at `ios/AppClip/ClipSendView.swift:50-55`, then sends retained `Data` values at `ios/AppClip/ClipSendView.swift:61-67`. Replace this with: before `HotspotJoiner.join`, load each `PhotosPickerItem` to a temp file, keep only metadata `(url, size, ext, mime)`, abort before joining if none staged, then after join/connect open each temp file and send chunks, deleting temp files in `defer`.
   - Why: checklist item 4 flags the `[Data]` accumulator as a jetsam risk (`docs/IOS_CHECKLIST.md:16-17`); `docs/IOS_IMPL_PLAN.md:61-75` adds the stronger current design: stage before hotspot join because iCloud-backed originals need internet.
   - Verify: grep/read-back for removal of `var files: [Data]`, temp-file staging before `HotspotJoiner.join`, chunked file reads, and cleanup. Compile verification can ONLY happen in macOS CI after a GitHub push; memory behavior is device-verified in §6.

5. **Make Swift emit PROTOCOL.md v0 META/raw-data frames.**
   - File/change: do not rewrite `docs/PROTOCOL.md`; it already exists. Replace `ios/AppClip/FileSender.swift:34` single `sendFrame(_ payload:)` usage with explicit helpers for control frames, `sendMeta(name:mime:size:index:count:)`, and raw byte/file sending. In `ios/AppClip/ClipSendView.swift:61-63`, replace each raw photo frame with META first, then exactly `size` bytes of file data, with generated names `IMG_%04d.<ext>` and MIME/extension from `PhotosPickerItem.supportedContentTypes`.
   - Why: protocol v0 requires HELLO, HELLO `OK`, per-file META JSON, raw file bytes, DONE, DONE `OK` (`docs/PROTOCOL.md:20-44`), with required `index` and `count` fields (`docs/PROTOCOL.md:57-62`). Current FileSender comment and code still say one raw frame per photo (`ios/AppClip/FileSender.swift:4-7`, `ios/AppClip/FileSender.swift:34`).
   - Verify: grep/read-back for `"v":0`, `index`, `count`, generated `IMG_`, and raw byte sending after META. On-box wire contract is already executable via `tools/test_protocol.py`, but Swift compile verification can ONLY happen in macOS CI after a GitHub push.

6. **Replace the indefinite Opening state with launch diagnostics.**
   - File/change: `ios/AppClip/ClipApp.swift:8-23` currently has only `@State private var invocation: Invocation?` and silently drops parse failures; replace it with a small `LaunchState` or equivalent `diag`/`sawActivity` state, route both successful and failed URL parses through one handler, and show parse-failure details with the password redacted. `ios/AppClip/ClipApp.swift:28-35` currently shows `Opening...` forever; add a few-second timeout that displays "No invocation received - check the Local Experience URL prefix..." when no URL arrives.
   - Why: checklist item 6 calls out stuck Opening and distinct parse-failure diagnostics (`docs/IOS_CHECKLIST.md:20-22`); current `Invocation.init` returns nil for missing `ssid/pass/host/port/code` at `ios/AppClip/Invocation.swift:14-24`.
   - Verify: grep/read-back for launch state, timeout copy, redaction, and missing-param diagnostics. Compile verification can ONLY happen in macOS CI after a GitHub push; malformed-URL behavior is device-verified in §6.

7. **Small same-pass Swift fixes: onOpenURL, port validation, and images-only UI copy.**
   - File/change: add `.onOpenURL` beside `ios/AppClip/ClipApp.swift:19-23` and call the same URL handler. Replace `NWEndpoint.Port(rawValue: port)!` at `ios/AppClip/FileSender.swift:16` with a non-trapping construction or a guarded throwing/failable initializer, and reject `port == 0` where `Invocation` parses the port at `ios/AppClip/Invocation.swift:19-20`. Add a short "Photos only" caption near the `.images` picker at `ios/AppClip/ClipSendView.swift:18-23`.
   - Why: checklist item 7 lists exactly these smaller fixes (`docs/IOS_CHECKLIST.md:23-24`), and the current UI already filters images only without saying so (`ios/AppClip/ClipSendView.swift:18`).
   - Verify: grep/read-back for `.onOpenURL`, no `rawValue: port)!`, `port != 0`, and the photos-only caption. Compile verification can ONLY happen in macOS CI after a GitHub push.

8. **Author macOS CI workflow, but mark running as push-gated.**
   - File/change: create `.github/workflows/ios-build.yml` with push/PR triggers for `ios/**`, checkout, `brew install xcodegen`, `cd ios && xcodegen generate`, and `xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""` or `DEVELOPMENT_TEAM=""`.
   - Why: checklist item 8 says macOS CI is the way to compile the Swift without account/device/signing (`docs/IOS_CHECKLIST.md:26-29`), and the execution plan states CI is gated on GitHub push (`docs/EXECUTION_PLAN.md:65-73`).
   - Verify: YAML presence and path filters can be read back on-box. The build result can ONLY be compile-verified by macOS CI after a GitHub push.

9. **Split spike entitlements from production App Clip entitlements.**
   - File/change: create `ios/AppClip/AppClipSpike.entitlements` containing only `com.apple.developer.networking.HotspotConfiguration = true`, copied from the current key at `ios/AppClip/AppClip.entitlements:11-12`. Change `ios/project.yml:20-21` from `AppClip/AppClip.entitlements` to `AppClip/AppClipSpike.entitlements` for the standalone spike target. Keep the full `ios/AppClip/AppClip.entitlements:5-24` for the production clip in item 10.
   - Why: current `ios/project.yml:14-16` builds a plain application target, while `ios/AppClip/AppClip.entitlements:5-24` includes parent, associated-domain, and app-group entitlements; checklist item 10 says a standalone spike cannot hold those (`docs/IOS_CHECKLIST.md:33-35`).
   - Verify: plist read-back for only the hotspot entitlement, project.yml read-back for the new entitlement path, and YAML parse. Signing behavior can ONLY be verified by macOS CI/Mac signing after push and Apple account setup.

10. **Add parent app target and flip the clip target to real App Clip type.**
    - File/change: in `ios/project.yml:13-25`, replace the single standalone `ClipDropClip` shape with a parent `ClipDrop` target (`type: application`, near-empty SwiftUI parent files under a new parent source folder, parent bundle id `com.example.clipdrop`) and change `ClipDropClip` from `type: application` at `ios/project.yml:15` to `type: application.on-demand-install-capable`, using full `AppClip/AppClip.entitlements`. Add a parent dependency that embeds `ClipDropClip` into `$(CONTENTS_FOLDER_PATH)/AppClips`. Keep `ios/AppClip/Info.plist:15-19` on the clip only.
    - Why: checklist item 11 says the current `project.yml` builds a plain app, not a real App Clip, and needs a parent app plus clip embed (`docs/IOS_CHECKLIST.md:37-41`); the implementation plan gives the exact XcodeGen target shape (`docs/IOS_IMPL_PLAN.md:165-179`).
    - Verify: project.yml YAML parse and grep/read-back for `application.on-demand-install-capable`, parent target, and embedded dependency. XcodeGen/project correctness can ONLY be compile-verified by macOS CI after a GitHub push.

11. **Create placeholder inventory before substitution.**
    - File/change: create `docs/PLACEHOLDERS.md` with grep-generated file:line inventory for current placeholders: `ios/project.yml:6` (`com.example.clipdrop`), `ios/project.yml:11` (`TEAMID`), `ios/project.yml:24` (`com.example.clipdrop.Clip`), `ios/AppClip/AppClip.entitlements:8` parent id, `ios/AppClip/AppClip.entitlements:17` `appclips:example.com`, `ios/AppClip/AppClip.entitlements:23` app group, `aasa/apple-app-site-association:4` parent appID, `aasa/apple-app-site-association:8` clip appID, and `ios/build-on-mac.sh:22-24` Local Experience placeholders.
    - Why: checklist item 12 requires replacing all placeholders across project.yml, entitlements, Info.plist, AASA, and the Mac build script (`docs/IOS_CHECKLIST.md:42-44`), but actual substitution is blocked until the user supplies Team ID, bundle-id root, and domain.
    - Verify: `rg -n 'TEAMID|com\\.example\\.clipdrop|example\\.com|appclips:example\\.com|group\\.com\\.example\\.clipdrop' ios aasa` output matches the inventory. No CI is needed for the inventory itself; later substitution/signing compile checks need macOS CI/Mac signing.

## Blocked On User

- GitHub push approval: needed to run the macOS CI that compile-verifies all Swift and XcodeGen/project.yml changes (`docs/EXECUTION_PLAN.md:94-96`).
- Apple Developer account, Team ID, real bundle-id root, domain, App IDs, app group, and associated-domain setup: needed for placeholder substitution and signing (`docs/IOS_CHECKLIST.md:48-51`, `docs/IOS_IMPL_PLAN.md:181-191`).
- Physical Mac + iPhone + Android: needed for the §6 device test: App Clip card, URL params, PhotosPicker, hotspot join, and frames arriving at the reference receiver (`docs/IOS_CHECKLIST.md:52-55`, `docs/IOS_IMPL_PLAN.md:214-223`).

MAKE-OR-BREAK: nothing iOS is compile-proven until the macOS CI runs, and the CI needs the GitHub push.

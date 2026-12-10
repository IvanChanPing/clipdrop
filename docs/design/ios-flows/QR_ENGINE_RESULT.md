# QR engine implementation result

## CURRENT STATE / NEXT STEP

2026-12-10 02:38 UTC — Step 2 source implementation complete across the seven files listed below.
Scan QR decodes one code, parses it and fills the six boxes; Connect remains a separate user action.
Configuration parsing, parent-target isolation, source assertions and whitespace checks passed.
Next: on a Mac run ClipDropTests, then exercise permission, scanning, cancellation and Connect on an
iPhone. iOS compilation, XCTest execution and camera UI execution were not performed here.
No commit or push was performed.

## Scope and pre-build risk pass

- Reuse: `ParentHomeView` owns all six fields; `Invocation.typed` remains the Connect validator;
  `DiagLog.log` and `flush` retain ownership of bounded automatic diagnostic delivery.
- Format: preserve existing four-space Swift indentation, native SwiftUI form, XCTest conventions,
  plist XML and XcodeGen YAML. Parent and test directories are already target source roots.
- Parser: first `: ` separator only; preserve credential bytes and leading zeroes; accept CRLF and
  blank lines; reject unknown, duplicate, malformed, missing labels and invalid modes without logging payloads.
- Camera: request video access; report denied/restricted/unavailable camera and configuration errors;
  deliver one result; stop capture when the sheet closes; keep blocking session work off the UI thread.
- Entry points: Scan QR populates fields atomically; existing Connect alone starts the transfer.
- Metadata: camera purpose string must match in parent plist and parent XcodeGen properties.
- Verification: iOS compilation and camera UI execution are unavailable on this Linux host. Source,
  configuration, scope and test-case checks will be recorded separately from execution results.
- Concurrency: re-read `ios/project.yml` immediately before its bounded parent-only patch; leave all
  App Clip, shared invocation, Android and pre-existing dirty files untouched.

## File ledger

- `docs/design/ios-flows/QR_ENGINE_RESULT.md`: created early as the requested living result and task log.
- `ios/Parent/ParentApp.swift`: adds Scan QR sheet, atomic six-field population and private status logs;
  keeps Connect manual and preserves fields on parsing/camera failure.
- `ios/Parent/QRTextEngine.swift`: pure labelled-text parser, structured private errors and reuse of
  typed connection validation; preserves credentials, separators, string port and leading-zero code.
- `ios/Parent/QRScanView.swift`: native video-only single-result QR scanner with permission handling,
  serial capture work, visible errors, cancellation, preview layout and lifecycle teardown.
- `ios/Parent/Info.plist`: adds full-app camera usage explanation.
- `ios/project.yml`: adds identical camera usage explanation only in parent target properties.
- `ios/Tests/QRTextEngineTests.swift`: adds nine XCTest methods covering the six requested cases,
  send mode/order, ambiguous labels, empty/malformed input and existing typed validation.

## Evidence log

2026-12-10 02:34 UTC — VERIFIED: `git status --short` showed two pre-existing Android journal edits,
untracked CLIP_URL_DESIGN.md, QR_ENGINE_SPEC.md and tools/__pycache__. Project is on `/dev/sdc`.
`ios/project.yml` includes Parent in ClipDrop and Tests in ClipDropTests. No Swift compiler/tool path
was returned by `command -v swift swiftc swift-format swiftlint xcodegen`.

2026-12-10 02:34 UTC — DECISION: use native AVFoundation metadata output, no new dependencies.
Apple session documentation requires serial background startRunning; authorization documentation
requires a camera purpose string and checking/requesting video permission on camera entry.
Sources: https://developer.apple.com/documentation/avfoundation/avcapturesession.md,
https://developer.apple.com/documentation/avfoundation/avcapturemetadataoutput.md,
https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media.md.
Contract variations handled: permission denied/not determined, absent camera/unsupported output,
duplicate callbacks and a late permission response after sheet dismissal. No raw scanned values or
underlying camera errors are logged. Exact pre-edit source bytes retained outside the repo under
`/mnt/HC_Volume_105518598/tmp/qr-engine-baseline/`.

2026-12-10 02:38 UTC — VERIFIED: Python plistlib and yaml.safe_load parsed the parent plist and
project YAML. Camera purpose strings match. Removing only the new parent property produced a
configuration equal to the pre-edit baseline, including all App Clip/spike/test targets.
`git diff --check -- ios/Parent ios/project.yml ios/Tests/QRTextEngineTests.swift` passed.
Source assertions passed for all six field assignments, no Connect call from fillFromQR, fixed QR
status-only diagnostic strings, capture queue and dismantle stop wiring, and nine test methods.
These are source/configuration checks, not Swift parsing, compilation or executed XCTest results.

2026-12-10 02:38 UTC — REVIEW: inspected the complete added scanner/parser/tests and exact tracked
diff. Permission callbacks and decoded results return to main and are gated by visible/completed;
session work and teardown are serialized; runtime errors have a fixed visible message; permission
denial and absent camera preserve the form. Parser errors do not echo values. Only the explicit
Connect action invokes routing. Existing diagnostic uploader is reused without modification.
The new files are included by the existing Parent and Tests source roots; no dependency was added.

2026-12-10 02:38 UTC — VERIFICATION NOTE: a repository-wide changed-path assertion failed because
additional Android paths appeared during concurrent work (git output, command chunk cdb441).
No QR source test failed. Replaced that ownership assumption with checks of the explicit QR paths
and baseline comparison of project.yml; these passed (command chunk b95569). Other sessions' Android,
App Clip/web-address files and result documents were not edited by this implementation.

## Mac / iPhone verification sequence

1. Generate the existing Xcode project and run the ClipDrop scheme's ClipDropTests, including
   QRTextEngineTests and ManualInvocationTests.
2. Launch the full app from its icon, tap Scan QR, allow Camera and scan the six-line sample from
   QR_ENGINE_SPEC.md with real Android credentials. Check all six fields, including leading-zero Code.
3. Confirm the scanner closes and the app waits for Connect; then tap Connect to use the existing flow.
4. Repeat with CRLF, surrounding blank lines and `: ` inside SSID/password. Check values are preserved.
5. Scan missing/unknown/duplicate labels and a bad Mode; check the red inline error and unchanged fields.
6. Cancel scanning; deny Camera and reopen scanning; check dismissal and the visible permission message.
7. Rotate the scanner, dismiss while permission is pending and reopen; check capture release and one result.
8. Read the existing DiagLog collector for `qr-scan started`, `qr-scan parsed ok`, `qr-scan parse error`;
   confirm no QR password, code or payload appears in these events.

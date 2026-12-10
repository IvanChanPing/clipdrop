# Step 4 — hidden connection controls and automatic Connect

## CURRENT STATE / NEXT STEP

2026-12-10 04:37 UTC — Step 4 source implementation and self-review complete. Six manual controls
and Connect are retained but hidden; successful scans fill all six state values then call the same
Connect action. Four tests added; all thirteen QR test methods await XCTest execution on a Mac.
Python source assertions and git diff --check passed. No iOS compilation or real UI test was run.
Next: run the Mac/iPhone verification sequence below. No commit or push was performed or authorized.

## Reuse check and pre-build risk pass

2026-12-10 04:33 UTC — VERIFIED from ParentApp.swift, QRTextEngine.swift, QRScanView.swift,
Invocation.swift, DiagLog.swift, QRTextEngineTests.swift, ManualInvocationTests.swift,
ScreenshotTests.swift and project.yml:

- Reuse ParentHomeView's six state properties and connect() callback, QRTextEngine.parse,
  Invocation.typed, native AVFoundation single-result delivery, and bounded automatic DiagLog upload.
- Keep existing four-space Swift indentation, SwiftUI Form and XCTest conventions.
  No formatter configuration or Swift toolchain was found through tracked-file/tool checks.
- Remaining gap: the home currently exposes manual rows and waits for Connect after scanning.
  Hide those controls while keeping their code/state; route successful scans through connect().
- Parse precedes all six assignments. Parse errors preserve state; Connect errors remain inline.
  The Scan QR action clears the old error for a new attempt.
- Validation remains centralized in Invocation.typed. Tests will exercise parsed fields through
  the same pure invocation adapter used by Connect, including both modes and rejected fields.
- Main-queue callbacks and existing one-result camera gates are preserved. No new asynchronous
  work, terminal state decision, permissions, dependencies, or connection/transfer/storage code.
- Keep existing diagnostic events and add a fixed auto-connect event without credentials.
  Update camera error copy that otherwise offers manual controls which are now hidden.
- Home signature stays ParentHomeView(onConnect:); ScreenshotTests fixtures need no edit.
- iOS compilation is unavailable here and prohibited by the specification. XCTest and real
  camera/UI actions cannot run here; permitted source checks will be recorded separately.
- Exact pre-edit source bytes are retained under the mounted data volume:
  /mnt/HC_Volume_105518598/tmp/qr-step4-baseline/.
- Only ios/Parent/*, ios/Tests/* and this result are in scope. Existing Android journal edits,
  the untracked specification and tools/__pycache__ are outside this implementation.

## File ledger

2026-12-10 04:33 UTC — docs/design/ios-flows/QR_STEP4_RESULT.md: created early as the required
implementation summary and task journal. Source changes and check outcomes will be added below.

## Implementation and verification evidence

2026-12-10 04:37 UTC — CHANGED:
- ios/Parent/ParentApp.swift: conditionally excludes six manual rows and Connect from the form,
  keeping their code, state and identifiers. Shows only the short Android instruction, Scan QR
  and inline errors. Successful scanning fills all six values before calling the same connect()
  action as the retained button. Existing logs remain; adds fixed qr-scan auto-connect.
- ios/Parent/QRTextEngine.swift: Fields.invocation() delegates to Invocation.typed. Both the
  parser's existing validation and home Connect use that adapter; parsing rules stay unchanged.
- ios/Parent/QRScanView.swift: updates flow documentation and camera error copy to offer rescanning
  rather than controls that are now hidden. Capture/session/callback behavior is unchanged.
- ios/Tests/QRTextEngineTests.swift: adds four tests for both modes, credential preservation,
  numeric normalization and leading-zero code, parse/validation rejection then successful rescan,
  and direct validation of invalid hidden fields. Thirteen methods total; original nine retained.
- docs/design/ios-flows/QR_STEP4_RESULT.md: early summary, risk pass, file ledger and evidence log.

2026-12-10 04:37 UTC — VERIFIED by Python source assertions: all six controls and the retained Connect
are inside the disabled presentation branch; errors are outside it; all six assignments precede
one automatic connect() call; that action uses Fields.invocation -> Invocation.typed -> onConnect.
All six previous diagnostic events are preserved and exactly one fixed event is added. The app
route owner is byte-identical to baseline. Camera controller behavior is byte-identical after
accounting for the two intended error-string substitutions. Home signature and snapshot fixtures
are compatible without editing ScreenshotTests.

2026-12-10 04:37 UTC — REVIEW: exact source diff inspected. No new blocking work, asynchronous path,
permissions, lifecycle behavior or dependency. Parsing remains before field mutation; a parse
failure preserves fields, a Connect failure keeps its inline error, and Scan QR clears errors
for retry. No connection, transfer, storage, Android, App Clip or shared-core source changed.
Owner-adjacent documentation updated for home, scan callback, Connect, invocation adapter,
scanner view and test contract.

2026-12-10 04:37 UTC — CHECK LIMITS: these are source checks, not Swift parsing/type checking, executed
XCTest or real UI testing. No Swift compiler, Swift formatter or installed tree-sitter Swift
parser was found. iOS compilation is expressly excluded by the spec; no build was attempted.
No commit or push was performed.

2026-12-10 04:37 UTC — VERIFIED: git diff --check passed for ios/Parent, ios/Tests and this result.

2026-12-10 04:37 UTC — HARNESS NOTE: the first source audit's unchanged-route assertion included the
following home documentation and failed on its intentional comment edits (command 129146).
A read-only line diff isolated those comments (8c68f8); the corrected check uses the complete
ParentApp owner boundary and passed. No source repair or structural/parser failure occurred.

## iOS verification sequence

2026-12-10 04:37 UTC — Follow-up on a Mac/iPhone:
1. Run ClipDropTests including all thirteen QRTextEngineTests and ManualInvocationTests.
2. Launch the full app: only instruction, Scan QR and any error appear; manual controls are absent.
3. Scan valid recv and send QR payloads. Confirm scanner dismissal and entry into the existing
   send/receive route without another tap; allow the normal Wi-Fi/Local Network prompts.
4. Scan malformed text and invalid connection values; confirm visible errors and successful retry.
5. Cancel scanning or deny Camera; confirm no connection, visible permission guidance on denial,
   and rescanning after Camera is allowed in Settings.
6. Read the existing diagnostic collector directly for qr-scan auto-connect and typed-connect
   events, without scanned credentials appearing in them.

# Tap opens the installed full app — implementation result

## CURRENT STATE / NEXT STEP

2026-12-10 13:25 UTC — Requested source implementation and self-review complete.
AASA matches the reference shape; parent claims the configured host and routes browsing-web activities
through the existing Invocation parser and connect(_:). Parse failures use the home validation row.
Next: COMPLETE for this source-only request. No builds, test runs, commits or pushes were performed.
Swift compilation, XCTest execution and real UI/link opening were excluded by the specification.

## Reuse check and pre-build risk pass

2026-12-10 13:22 UTC — VERIFIED from ParentApp.swift, Parent.entitlements, Parent/Info.plist,
project.yml, Invocation.swift, ClipApp.swift, DiagLog.swift, CoreInvocationTests.swift,
ManualInvocationTests.swift, ScreenshotTests.swift and aasa/README.md:

- Reuse Invocation(url:), ParentApp.connect(_:), the home red validation row and DiagLog.log/flush.
  The shared logger already bounds, queues and automatically uploads events; no new sink or logger.
- Preserve existing four-space Swift, two-space plist and XCTest conventions. No Swift formatter,
  compiler or XcodeGen executable was found. iOS compilation is expressly excluded by the spec.
- XcodeGen regenerates entitlements: add the parent association in both canonical project properties
  and the checked-in entitlement. Define the same empty CLIPDROP_LINK_HOST setting as the clip.
- Share validation state between parent and home so missing/invalid activity URLs show the existing
  error row and Scan QR can clear errors as before. Keep parser, QR callbacks and connect routing.
- No new network operation, transfer path, storage path, asynchronous timer or permission prompt.
  Logs contain only fixed event labels, never URLs, fields or credentials.
- The AASA keeps the existing placeholder application-identifier prefix. Signing, a configured host
  and hosting remain deployment prerequisites; no deployment or simulator experiment is requested.
- The current spec supersedes the older BUILD_JOURNAL.md decision against parent web entry solely
  for this O+Connect-shaped exception. No onOpenURL, custom scheme or developer-mode mechanism.
- Exact pre-edit bytes, including any dirty state, were copied and byte-compared under
  /mnt/HC_Volume_105518598/tmp/tap-full-app-baseline/.
- Existing dirty Android journals, BUILD_JOURNAL.md, untracked spec and tools/__pycache__ are outside
  this change. Do not edit android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md.

## File ledger

2026-12-10 13:22 UTC — docs/design/ios-flows/TAP_OPENS_FULL_APP_RESULT.md created early as the
required per-file result and this task's living journal. Source ledger and review follow below.

2026-12-10 13:25 UTC — Changed files:

- aasa/apple-app-site-association: exact reference keys, empty applinks.apps, one parent appID,
  wildcard paths and the existing placeholder prefix shared with the clip identity.
- aasa/README.md: describes the shared-domain installed-app/clip routing, both host settings,
  placeholder signing identities and the authorized exception; removes obsolete icon-only guidance.
- ios/Parent/Parent.entitlements: adds only the applinks host association; keeps HotspotConfiguration
  and the App Group intact.
- ios/project.yml: adds the same parent association to generated entitlements and defines the same
  empty CLIPDROP_LINK_HOST default as the clip. Updates the stale parent-routing comment only in
  the clip section; no clip target behavior or setting changed.
- ios/Parent/ParentApp.swift: attaches onContinueUserActivity to WindowGroup content, extracts
  webpageURL through a small testable adapter to Invocation(url:), then calls existing connect(_:).
  Missing/invalid URLs return home with the existing generic validation message. Fixed diagnostics
  are exactly universal-link opened / universal-link parse error, flushed through existing DiagLog.
  Validation state moves to the parent and is bound into home; all QR actions and callbacks stay
  unchanged and can still clear or replace the same error row. Owner notes describe these contracts.
- ios/Tests/ScreenshotTests.swift: supplies a constant nil validation binding at the two home
  fixtures to preserve their constructor compatibility; no screenshot or test behavior changed.
- ios/Tests/UniversalLinkTests.swift: three new test declarations: a valid tag activity yields the
  clip's identical Invocation in both modes; missing/malformed URLs reject; AASA JSON equals the
  complete reference dictionary. The JSON test reads the repository file relative to #filePath.
- docs/design/ios-flows/TAP_OPENS_FULL_APP_RESULT.md: early summary, risk pass, full file ledger,
  review evidence and final source-only state.

## Review and evidence

2026-12-10 13:25 UTC — VERIFIED by command 85f761: python3 -m json.tool parses the AASA;
plistlib parses the parent entitlement with the added association and preserved existing values;
yaml.safe_load parses project.yml and readback shows the parent and clip use identical empty host
defaults, with applinks for parent and unchanged appclips for clip. git diff --check passed.
These are configuration syntax and whitespace checks, not test runs.

2026-12-10 13:25 UTC — VERIFIED by exact diff and caller review (6c0e15, 85f761): all three
ParentHomeView constructor sites supply the binding. The parent connect mode branch and coordinator
calls are unchanged. Scan QR's fill/connect/error/clear callbacks are unchanged apart from the shared
validation property's ownership. The new adapter performs no I/O. Invalid activities never call
connect, and the callback logs no URL or credentials. Existing DiagLog flush is asynchronous and
bounded. No onOpenURL, custom scheme, timer, dependency or additional transfer implementation added.

2026-12-10 13:25 UTC — SELF-REVIEW: reviewed the exact patch for error handling, home error clearing,
constructor compatibility, lifecycle and main-thread work, parser parity, preserved entitlements,
XcodeGen regeneration and scope. No App Clip source, Android source, transfer or saving code changed.
The pre-existing dirty Android journals, BUILD_JOURNAL.md, spec and tools/__pycache__ are not part
of this patch. No production AASA, Caddy configuration or signing identity was changed.

2026-12-10 13:25 UTC — LIMITS: no Swift parser/compiler/formatter or XcodeGen executable is installed
on this box (command f73e85); source review cannot establish Swift type checking or actual UI/link
behavior. No build, test suite, simulator experiment, deployment, commit or push was attempted,
as expressly required by the spec. The three XCTest declarations await any separately authorized
Mac execution. Placeholder prefix and empty host require deployment-time configuration.

2026-12-10 13:25 UTC — TOOL NOTE: the first acknowledgment command was rejected by the batch
inventory hook before execution; subsequent bootstrap explicitly waived a separate acknowledgment.
An over-broad instruction-file search outside the repo produced permission-denied output and was
not used as evidence about this implementation. A bounded repo/ancestor instruction check followed;
ps -C find (a42668) showed no remaining find process. No source repair arose from these tool events.

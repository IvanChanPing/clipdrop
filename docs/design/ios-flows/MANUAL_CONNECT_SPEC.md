# ClipDrop full app: connect by typing (spec, 2026-12-10)

## Rules from the user
- iOS must NEVER open the full ClipDrop app from a web address. The full app is opened only by tapping its icon.
- The App Clip is the product. The full app must do exactly what the clip does (send, receive, saving to storage
  first), with one difference: instead of a tap, the user types what the Android phone shows.
- No new features, no new ways of transferring. Reuse the clip's existing code paths. Least code, least that can fail.

## What exists today (read these first)
- ios/Parent/ParentApp.swift: `handle(url)` turns an invocation into `.send` (ClipHomeView) or `.receive`
  (ReceiveRootView), the same screens and coordinators the clip uses. ParentHomeView is the idle home screen.
- ios/SharedCore/Invocation.swift: the fields a connection needs (ssid, pass, host, port, code, name, mode, ...).
- android/src/main/java/com/clipdrop/host/InvocationUrl.kt builds those same fields on Android;
  MainActivity.showReceiveQr() shows them as a QR dialog ("Show QR code").

## Build
1. Full app (iOS): remove every way a web address can open it: the applinks/associated-domains entry in
   ios/Parent/Parent.entitlements (and its project.yml wiring if any) and the onOpenURL / onContinueUserActivity
   web-link handling in ParentApp. Do NOT touch the App Clip target's invocation path.
2. Full app home screen: fields to type what the Android shows, plus a Connect button. Build an `Invocation` from
   the typed values and route it exactly like `handle(url)` did (mode decides send vs receive). Pick the smallest
   set of typed fields that Invocation needs; everything else comes from defaults. Show a clear message if a field
   is missing or wrong instead of failing silently.
3. Android: wherever the app shows the QR for the iPhone, also show the same values as plain readable text
   (each field on its own line, large enough to type from) so the user can type them on the iPhone.
4. Logging: use the existing DiagLog (iOS) and the existing Android logging/upload path; log the typed-connect
   attempt and its result. No new logging system.
5. Tests: add/adjust unit tests for building an Invocation from typed fields (iOS Tests/) and for the Android text.
   Keep all existing tests passing.

## Don'ts
- Do not edit android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md. Do not commit or push (Claude commits).
- Do not change the transfer protocol, coordinators, saving, or the App Clip's behavior.
- Write only inside this worktree. Put a short summary of every file changed and why in
  docs/design/ios-flows/MANUAL_CONNECT_RESULT.md.

# Step 2 — QR-to-text engine for the full app (spec, 2026-12-10)

User's plan: (1) typed boxes in the full app [done, 069d3ee]; (2) an engine whose only job is to turn a QR code
into text and put that text into those boxes; (3) Android makes a QR of that same text; (4) the boxes are hidden
and the engine fills them and presses Connect in the background.

## Build now (step 2 only)
- Full app home (ios/Parent/ParentApp.swift, ParentHomeView): add a "Scan QR" button. It opens the camera,
  reads one QR code, and passes the decoded text to the engine.
- Engine: a pure function that takes the QR text and returns the six box values. Text format (exactly what
  Android already shows under its QR, InvocationUrl.manualConnectText):
      SSID: <ssid>
      Password: <password>
      Host: <ipv4>
      Port: <port>
      Code: <6 digits>
      Mode: <recv|send>
  One field per line, label + ": " + value; values may contain spaces/colons (split on the FIRST ": " only).
  Tolerate \r\n and surrounding blank lines. Missing/unknown label -> clear error shown on screen.
- The engine puts the values into the six boxes. The user still presses Connect (step 4 will automate that).
- Camera permission string for the full app (NSCameraUsageDescription) in ios/Parent/Info.plist AND the parent
  target's `properties` in ios/project.yml (XcodeGen regenerates Info.plist from it).
- Logging: existing DiagLog only (scan started / parsed ok / parse error), never log the password or code.
- Tests: unit tests for the engine (good text, CRLF, extra blank lines, value with ": ", missing field, bad mode).

## Don'ts
- Only edit: ios/Parent/ParentApp.swift, new files under ios/Parent/ (e.g. QRScanView.swift, QRTextEngine.swift),
  ios/Parent/Info.plist, the PARENT target block of ios/project.yml, new tests under ios/Tests/, and
  docs/design/ios-flows/QR_ENGINE_RESULT.md. Another Codex is editing the App Clip / web-address files
  (Invocation.swift, InvocationUrl.kt, AppClip/*, the AppClip block of project.yml) at the same time — do not touch them,
  and re-read project.yml immediately before patching it.
- Do not edit android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md. Do not commit or push.

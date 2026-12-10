# Step 4 — hidden boxes, engine fills them and presses Connect (spec, 2026-12-10)

In the full app home (ios/Parent/ParentApp.swift, ParentHomeView): hide the six boxes and the Connect button from
the user's view (keep them in code, same state, same validation). The screen shows only the Scan QR button (plus a
short line telling the user to tap "Show QR code" on Android, and any error message). After Scan QR, the engine
(QRTextEngine) fills the six hidden values exactly as now and then triggers the SAME Connect action the button
uses (Invocation.typed -> onConnect) automatically, with no extra tap. If the text does not parse or Connect
validation fails, show the error on screen and let the user scan again. Nothing about the connection, transfer,
saving, Android, or the App Clip changes. Keep existing DiagLog lines (add "auto-connect" with no secrets).
Update/add tests for the scan->fill->auto-connect path where it can be unit tested (e.g. a pure function that takes
QR text and returns an Invocation or an error). Update ScreenshotTests fixtures only if the home view signature changes.
Only edit ios/Parent/*, ios/Tests/*, and docs/design/ios-flows/QR_STEP4_RESULT.md. Do not commit or push.
iOS cannot be compiled here. Write the summary to docs/design/ios-flows/QR_STEP4_RESULT.md early and update it.

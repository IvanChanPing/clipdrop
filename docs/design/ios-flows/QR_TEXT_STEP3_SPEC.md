# Step 3 — Android QR carries the six-line text (spec, 2026-12-10)

Change ONLY what the QR shown by MainActivity.showReceiveQr() encodes: instead of the invocation URL, encode exactly
InvocationUrl.manualConnectText(armedUrl) — the same six lines already printed under the QR
(SSID/Password/Host/Port/Code/Mode). The iPhone full app's Scan QR engine (ios/Parent/QRTextEngine.swift) parses
exactly that text. Keep the six readable lines under the QR. Do NOT change the NFC tag (it still publishes the URL
for the App Clip), the URL builder, the transfer, or any iOS file. Make sure the QR encoder handles newlines and
UTF-8 (byte mode) and that the code is still scannable at the current size (pick an error-correction level/size that fits).
Add/adjust a JVM test that the QR payload equals manualConnectText for both modes. Run the Android unit tests
(export ANDROID_HOME=/opt/android-sdk; /opt/gradle-8.7/bin/gradle -p android testDebugUnitTest, reuse the isolated
caches under android/build/manual-connect-checks as before). Do not edit android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md.
Do not commit or push. Write a summary to docs/design/ios-flows/QR_TEXT_STEP3_RESULT.md early and update it.

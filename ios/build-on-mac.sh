#!/bin/bash
# Run ON A MAC with Xcode + an Apple Developer account. This box is Linux and CANNOT build iOS.
# Prereqs: `xcode-select --install`, `brew install xcodegen`, an iPhone connected & trusted,
#          your DEVELOPMENT_TEAM set in project.yml, and the App ID + App Clip created in the portal.
set -euo pipefail
cd "$(dirname "$0")"

echo "==> generating Xcode project"
xcodegen                                   # reads project.yml -> ClipDrop.xcodeproj

echo "==> listing schemes"
xcodebuild -list -project ClipDrop.xcodeproj

# Build for a connected device (replace with your device id from `xcrun xctrace list devices`):
#   xcodebuild -project ClipDrop.xcodeproj -scheme ClipDropClip \
#     -destination 'platform=iOS,name=<Your iPhone>' -allowProvisioningUpdates build
#
# Then run from Xcode onto the phone (Cmd-R) so the clip installs with dev signing.
#
# To test the App Clip card WITHOUT App Store review or a live domain:
#   iPhone Settings -> Developer -> App Clips Testing / Local Experience:
#     URL prefix: https://example.com/s
#     Bundle ID:  com.example.clipdrop.Clip
#   Invocation URL: https://example.com/s?ssid=..&pass=..&host=..&port=..&code=..&name=Pixel
#   Trigger it either way -- both work off the local experience, no domain/AASA/review:
#     QR  : make a QR of that URL, scan with the Camera app
#     NFC : write that URL to a tag as a single NDEF URI record (RTD 'U'), tap the iPhone to it
#   -> the App Clip card should appear (NOT a Safari page).
echo "==> see docs/MAKE_OR_BREAK.md §6 for the full device test."

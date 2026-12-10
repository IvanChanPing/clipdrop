# Tap opens the installed full app — copied from O+Connect (spec, 2026-12-10)

User decision 2026-12-10: allow this ONE exception to "never open the full app from a web address", ONLY as an exact
copy of the real working O+Connect setup. No test runs, no new mechanisms.

## The real working reference (read live 2026-12-10, identical on connect.oppo.com and Apple's CDN)
    {"applinks":{"apps":[],"details":[
        {"appID":"4UW83339V3.com.heytap.oshare","paths":["*"]},
        {"appID":"4UW83339V3.com.heytap.oshare-export","paths":["*"]}]},
     "appclips":{"apps":["4UW83339V3.com.heytap.oshare.Clip","4UW83339V3.com.heytap.oshare-export.clip"]}}
One domain is claimed by BOTH the full app (applinks, every path) and the App Clip (appclips). The NFC tag carries one
URL on that domain. iOS opens the full app if installed, otherwise the clip.

## Build (copy that, nothing more)
1. aasa/apple-app-site-association: same shape as the reference —
   {"applinks":{"apps":[],"details":[{"appID":"<APP_IDENTIFIER_PREFIX>.com.example.clipdrop","paths":["*"]}]},
    "appclips":{"apps":["<APP_IDENTIFIER_PREFIX>.com.example.clipdrop.Clip"]}}
   (keep the existing placeholder prefix; update any aasa/README or Caddy note that describes the file).
2. Full app entitlement: add com.apple.developer.associated-domains = ["applinks:$(CLIPDROP_LINK_HOST)"] to
   ios/Parent/Parent.entitlements AND the PARENT target `entitlements.properties` in ios/project.yml (same host build
   setting the clip already uses; make sure the parent target defines/inherits CLIPDROP_LINK_HOST exactly like the clip).
   Keep every other parent entitlement.
3. ios/Parent/ParentApp.swift: add `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)` on the WindowGroup content:
   take activity.webpageURL, parse it with the existing `Invocation(url:)` (the same parser the clip uses), and on success
   call the existing `connect(_:)` (same send/receive routing as Scan QR). On failure stay on home and show the existing
   validation message. DiagLog: "universal-link opened" / "universal-link parse error" (no secrets).
   Do NOT add onOpenURL or a custom URL scheme. Scan QR stays as is.
4. Tests: a unit test that a valid tag URL routes to the same Invocation as the clip parses; and a JSON test (or script
   check) that the AASA has exactly the reference shape. Update ScreenshotTests only if needed to compile.
Don'ts: no App Clip behavior change, no Android change, no transfer/saving change, do not edit
android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md, do not commit or push. iOS cannot be compiled here.
Write a summary of every changed file to docs/design/ios-flows/TAP_OPENS_FULL_APP_RESULT.md early and update it.

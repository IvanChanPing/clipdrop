# ClipDrop — verified research findings (2026-08-01)

Facts gathered this session to de-risk the checklist. VERIFIED = read this session (Apple doc /
AOSP / web). RESIDUAL = attempted, narrowed, needs device.

## App Clip capabilities (VERIFIED — Apple "Choosing the right functionality for your App Clip", via reader proxy)
- App Clip **CAN** use the **Network framework** (`NWConnection`) + `URLSession`, and **CAN** use the
  **Hotspot Configuration Entitlement** (`com.apple.developer.networking.HotspotConfiguration`) to join
  Wi-Fi. Entitlement is **self-serve** (enable in Xcode, no Apple approval). → transport is Apple-blessed.
- App Clip **CANNOT** use PhotoKit (listed "no functionality at runtime") and cannot access Photos-app
  data. Also disabled: BackgroundTasks, CallKit, Contacts, EventKit, HealthKit, HomeKit, MediaPlayer,
  Messages, NearbyInteraction, Speech, etc. **Background networking + Bluetooth are unavailable** →
  transfer is FOREGROUND-only (validates isIdleTimerDisabled + small batches; lock-mid-send kills it).
- **PhotosPicker nuance:** it is backed by the out-of-process `PHPickerViewController`, which returns
  user-picked items WITHOUT Photos permission / PhotoKit — so it is NOT the banned path and should work
  in a clip. Apple doesn't explicitly bless it → **#1 device-test confirmation is "PhotosPicker returns
  bytes inside a clip."** (Saved: memory reference_appclip_capabilities_clipdrop_2026_08_01.)

## App Clip structure (VERIFIED — Apple entitlement docs)
- Clip MUST embed in a parent app: clip has `parent-application-identifiers` (1 entry = parent appID);
  parent has `associated-appclip-app-identifiers` (= clip appID); Xcode adds an embed build phase, copy
  destination `$(CONTENTS_FOLDER_PATH)/AppClips`. Standalone spike target can't hold
  parent-application-identifiers → strip spike entitlements to just HotspotConfiguration.
- Own-URL invocation needs a domain hosting `/.well-known/apple-app-site-association` + `appclips:<domain>`
  Associated Domains (skippable only for the default ASC-generated clip URL / Local Experience testing).

## NWConnection state semantics (VERIFIED — Apple NWConnection.State docs + forums)
- Flow: `.setup → .preparing → .ready`; `.preparing` can sit a long time then go to `.waiting(error)`.
- **`.cancelled` and `.failed` are TERMINAL**; **`.waiting` is TRANSIENT** (waiting for a network path).
  → item 1 fix confirmed correct: resume the continuation only on `.ready`/`.failed`/`.cancelled`; on
  `.waiting` log + keep waiting (with a timeout). A connect timeout that calls `conn.cancel()` delivers
  `.cancelled` → reuses the one-shot resume. Use ONE serial DispatchQueue for start+handler+timeout so a
  bare Bool one-shot flag is race-free.

## PhotosPickerItem file naming (VERIFIED — PhotosUI usage + forums)
- `item.supportedContentTypes.first?.preferredFilenameExtension` gives the extension (and
  `.preferredMIMEType` the mime). **No original filename is exposed without photo-library auth** (which
  the clip avoids) → generate names `IMG_%04d.<ext>` in the META frame. Fallbacks `jpg` /
  `application/octet-stream`.

## GitHub Actions unsigned iOS build (VERIFIED — CI gists + Apple forums)
- `xcodebuild build -destination 'generic/platform=iOS' CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO
  CODE_SIGNING_ALLOWED=NO` compiles without signing on a `macos-15` runner. All THREE flags needed
  (CODE_SIGNING_ALLOWED=NO alone can miss; add IDENTITY="" + REQUIRED=NO). No Apple account/device.

## Android LocalOnlyHotspot security (VERIFIED — AOSP source.android.com + WebSearch)
- **Android 13+ defaults LOHS to WPA3-SAE**; older = WPA2. `startLocalOnlyHotspot` accepts a custom
  `SoftApConfiguration` (API 33+; some fields via the spieglt gist reflection workaround) where
  `setSecurityType(SECURITY_TYPE_WPA2_PSK)` (or WPA3-SAE-transition) can be forced. `SoftApCallback`
  reports whether SAE is supported + the running band/security.

## NEHotspotConfiguration ↔ WPA3 (RESIDUAL — Apple init doc 404'd; search iOS-inconclusive)
- Confirmed general: WPA3-Personal uses SAE with a passphrase (no PSK on the wire). iOS
  `NEHotspotConfiguration(ssid:passphrase:isWEP:false)` joins WPA/WPA2-Personal with certainty; whether
  it reliably joins a **WPA3-SAE-only** AP is UNVERIFIED (Apple init page 404'd this session; search gave
  only vendor/Cisco WPA3 material, no iOS specifics).
- **DECISION (makes the residual moot):** the Android host forces the LOHS to **WPA2-PSK** (or
  WPA3-SAE-transition) via a custom SoftApConfiguration — a security type iOS joins with certainty — so
  the design does not depend on the unverified WPA3-SAE-only path. To fully close later: read Apple's
  live NEHotspotConfiguration page or test on a WPA3-only AP.

## Net
Every load-bearing item for the on-box Phase 0/1 work is now grounded: the continuation/timeout/route-pin
fixes, the framing, the CI flags, the PhotosPicker path, and the Android security mitigation. The only
true device-gated unknowns remain PhotosPicker-in-a-clip and the hotspot-join, which are exactly the §6
go/no-go steps.

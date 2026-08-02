# iOS App Clip — Make-or-Break (SEND flow) — spec, spike, and the device test that closes it

**Focus:** iPhone (App Clip, no install) grabs its own photos and SENDS them to a nearby Android device.
If this works on a real iPhone, the project is green. If it doesn't, there is no point building Android.

Grounded in Apple docs read in full 2026-06-30 (HIG *App Clips*; *Configuring App Clip experiences*;
*Choosing the right functionality for your App Clip*; *Sharing data between your App Clip and your full app*).
Anything marked **[device]** needs a real Mac + iPhone + Android to close; docs can't.

---

## 1. What an App Clip is ALLOWED to do (verified) — the send flow only touches allowed APIs
- **PhotosPicker / PHPicker (PhotosUI)** — user picks photos/videos. ✅ NOT blocked in a clip.
- **Network framework** (`NWConnection`, `URLSession`) — outbound bytes. ✅
- **`NEHotspotConfiguration`** — join a specific Wi-Fi (the Android phone's hotspot). ✅ (clip Wi-Fi-join entitlement)
- Launch with **`?key=value` params** on the invocation URL (Option A default experience) — bootstrap data
  reaches the clip on launch. ✅
- **Local-experience dev preview** (Settings → Developer → Local Experience) — test the App Clip card + URL
  **without App Store review and without owning the domain yet**. ✅ ← this is how we test the make-or-break early.

## 2. What a clip CANNOT do (verified) — none of these are on the send path
- Save to Photos (PhotoKit "no runtime") / save to Files (File Provider + document picker "no runtime"). ❌ → **receive-to-iPhone is a full-app feature.**
- Background execution, background URLSession, keep BLE alive while not in use. ❌ → send must complete **foreground**.
- Raw Bonjour / CFSocket / POSIX sockets. ❌ → use `NWConnection` only (fine for send).
- `UIDevice.name` / `identifierForVendor` return empty. → carry device id in the invocation URL instead.
- Card is **static per URL**, action verb only **View/Play/Open**, App Store link **unremovable**.
- Size **≤ 15 MB** (or 100 MB if digital-invocation-only). → keep clip deps tiny (no big frameworks).

## 3. The seamless flow (Direction A) — end to end
1. **Android** starts a LocalOnlyHotspot → gets `{ssid, pass}`; starts a `ServerSocket` on `port`; picks a random `code`.
2. Android renders a **QR (and/or NFC)** encoding a universal link:
   `https://<domain>/s?ssid=<ssid>&pass=<pass>&host=<gatewayIP>&port=<port>&code=<code>&name=<AndroidName>`
3. iPhone taps/scans → **App Clip card** → user taps **Open** → clip launches with those params (`NSUserActivity.webpageURL`).
4. Clip UI: "Send photos to **\<name\>**" + **PhotosPicker**. User selects photos.
5. Clip `NEHotspotConfiguration(ssid, pass)` **joins** the Android hotspot.
6. Clip `NWConnection(host, port)` → sends `HELLO{code}` then length-prefixed photo frames.
7. Android verifies `code`, receives frames, saves via MediaStore; on done, closes hotspot; iPhone auto-rejoins its network.

## 4. The make-or-break SPIKE (smallest thing that proves it) — in `ios/AppClip/`
- `Invocation.swift` — parse the launch URL → `{ssid, pass, host, port, code, name}`.
- `ClipApp.swift` — `@main`, receives the invocation `NSUserActivity`, routes to the send view.
- `ClipSendView.swift` — PhotosPicker + a "Send" button + progress/status text.
- `HotspotJoiner.swift` — `NEHotspotConfiguration` apply/remove.
- `FileSender.swift` — `NWConnection` connect + `HELLO` + length-prefixed frames.
- `project.yml` (XcodeGen) + `Info.plist` + `AppClip.entitlements` + `build-on-mac.sh`.
- Receiver for the test: any TCP listener that starts a hotspot (a throwaway is fine; the real Android
  receiver comes later). A 30-line macOS/Linux script won't reproduce the *hotspot-join*, so the honest
  test needs the Android hotspot — see §6.

## 5. Provisioning the spike needs (one-time, user)
- **Apple Developer Program** membership (for App Clip entitlements: Associated Domains, Hotspot
  Configuration, App Groups) + an **App ID** `com.example.clipdrop` with an **App Clip** `...clip`.
- A **Mac + Xcode** to build/sign/run on a real iPhone (dev provisioning, no App Store review needed for the
  local-experience test).
- **Domain + AASA** are **NOT** needed for the NFC-tag / QR / App Clip Code invocation. Apple: a registered
  **local experience** launches from a tag/QR/Clip Code with no Associated Domains entitlement and no website
  association. AASA is required only for the Safari Smart App Banner / website / Messages routes (which also
  need App Store review + release). Ship `aasa/apple-app-site-association` when the domain exists.

## 6. THE DEVICE TEST that closes the make-or-break **[device]**
Order, on a Mac with a real iPhone + a real Android phone:
1. Build the App Clip (`build-on-mac.sh`), install to the iPhone via Xcode (dev signing).
2. Android phone: start a LocalOnlyHotspot manually (or a tiny helper) and a `nc -l <port>` style listener;
   note ssid/pass/gateway IP/port.
3. iPhone Settings → Developer → **Local Experience**: register URL prefix `https://<domain>/s` → your clip.
4. Make a QR of `https://<domain>/s?ssid=…&pass=…&host=…&port=…&code=…&name=Pixel`; scan with the iPhone camera.
5. **PROVE:** (a) the App Clip **card** appears (not Safari); (b) tapping Open launches the clip with the params;
   (c) PhotosPicker returns photos; (d) `NEHotspotConfiguration` **joins** the Android hotspot; (e) `NWConnection`
   connects to the listener and the bytes arrive intact.
- **Green** = all of a–e. **Residual risks to watch:** card firing vs Safari fallback (region/iOS/registration);
  clip holding the hotspot TCP link long enough to push N photos foreground; total clip size ≤ 15 MB.
- If (d) or (e) fail → the no-install send is not viable as designed; fall back options (QR-only web upload, or
  requiring the full app) get evaluated before any Android build.

## 7. Parked (receive phase, do NOT block send on it)
User recalls "a workaround to actually save files as an App Clip." My verified read = Photos/Files save is
blocked at runtime; the only durable handoff is clip → App Group → **full app** (needs install). Re-research the
specific workaround (e.g. share-sheet/`UIActivityViewController`, `SKOverlay`, quick-look "save") when we build
receive — it does not affect the send make-or-break.

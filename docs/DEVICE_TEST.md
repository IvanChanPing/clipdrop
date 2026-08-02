# ClipDrop — App Clip SEND device test (the make-or-break go/no-go)

This is the ordered runbook that closes the make-or-break: does the iOS App Clip actually pick photos,
join the Android hotspot, and stream them to a receiver on a real iPhone + real Android? Everything on
the box is done and **compile-verified by the macOS CI** (GitHub `IvanChanPing/clipdrop`, workflow
`ios-build.yml`); this file is the part only YOU can run because it needs hardware.

Grounded in the actual code: invocation URL contract = `ios/AppClip/Invocation.swift`; wire protocol =
`docs/PROTOCOL.md` + `tools/reference_receiver.py`; diagnostics = `ios/AppClip/DiagLog.swift`.

## What you need (one-time)
- **Apple Developer Program** membership; an **App ID** (parent, e.g. `com.example.clipdrop`) + an **App
  Clip** App ID (`....Clip`) with capabilities: **App Clips**, **Associated Domains**, **Hotspot
  Configuration**, **App Groups**. (Associated Domains is needed only because `AppClip.entitlements`
  names `appclips:example.com`; the tag/QR local-experience path itself does not use it — you may drop
  that entitlement block for a dev build. You do **not** need to own the domain.)
- A **Mac + Xcode**, an **iPhone** (dev-trusted), and an **Android phone** that can start a hotspot.
- `brew install xcodegen`.

## Step 0 — fill in the placeholders
`docs/PLACEHOLDERS.md` lists every `TEAMID` / `com.example.clipdrop*` / `example.com` with file:line.
Replace them with your real Team ID, bundle-id root, and domain across `ios/project.yml`,
`ios/AppClip/AppClip.entitlements`, `ios/Parent/Parent.entitlements`, `ios/AppClip/Info.plist`,
`aasa/apple-app-site-association`, `ios/build-on-mac.sh`. (For the **Local Experience** test below you do
NOT need to own the domain yet — only the bundle id + Team ID matter.)

## Step 1 — build + install the clip on the iPhone
```
cd ios && ./build-on-mac.sh          # xcodegen -> ClipDrop.xcodeproj, lists schemes
open ClipDrop.xcodeproj              # then Cmd-R onto the connected iPhone (scheme: ClipDropClip)
```
Xcode installs the clip on the phone with dev signing (no App Store review needed).

## Step 2 — register a Local Experience (tests the card + URL, no live domain)
iPhone **Settings → Developer → Local Experiences → Register Local Experience**:
- **URL prefix:** `https://example.com/s`  (use your domain if you have one)
- **Bundle ID:** `com.example.clipdrop.Clip`
- Title/subtitle/action: anything; action verb is View/Open only.

## Step 3 — stand up the Android receiver + hotspot
The **frozen reference receiver** IS the contract the future Android app must match, and it runs today in
**Termux** on the Android phone (or on any box behind the hotspot):
```
# on the Android phone in Termux (pkg install python), AFTER you start its hotspot:
python3 reference_receiver.py --host 0.0.0.0 --port 9999 --code 428913 --out ~/clipdrop_in
# it prints "listening ..." then logs each HELLO / file / DONE.
```
Note the hotspot's **SSID, passphrase, and gateway IP** (LocalOnlyHotspot gateway is typically
`192.168.x.1`). Pick any 6-digit `code` (must match `--code`).

Build the invocation URL (this is exactly what `Invocation.swift` parses) and make a **QR** of it:
```
https://example.com/s?ssid=<SSID>&pass=<PASS>&host=<GATEWAY_IP>&port=9999&code=428913&name=Pixel
```
Then trigger it **either** way — both launch the same local experience, no domain / AASA / review:
- **NFC (the intended trigger):** write that URL to a tag as a **single NDEF URI record (RTD `U`)** — e.g.
  "NFC Tools" ▸ Write ▸ URL. Use NTAG215/216 (NTAG213's ~132 usable bytes is tight for this URL). The tag
  URL must **string-prefix-match** the registered URL prefix; the query params ride through untouched.
- **QR:** `qrencode -o clip.png "<that URL>"`, or any QR site.

## Step 4 — run the test (§6 a–e)
**Tap the tag** to the top of the iPhone (unlocked, screen on) — or scan the QR with the **Camera app** — then:
- **(a)** an **App Clip card** appears (NOT a Safari page). ← if Safari instead, the Local Experience
  prefix/bundle-id is wrong.
- **(b)** tap **Open** → the clip launches showing "Send photos to Pixel" (proves the URL params parsed).
- **(c)** tap **Choose photos**, pick a few → count shows (proves PhotosPicker returns bytes inside a clip).
- **(d)** tap **Send** → status goes "Joining <ssid>…" then "Connecting…" (proves `NEHotspotConfiguration`
  joined the WPA2 hotspot — the top per-OEM risk).
- **(e)** status reaches "Done — sent N photo(s)" AND the Termux receiver printed each file + `DONE -> OK`
  and the files are in `~/clipdrop_in` (proves `NWConnection` + the length-prefixed frames arrive intact).

## Step 5 — how I read the result (you are NOT the courier)
`DiagLog` buffers every step and **auto-POSTs** to the collector after the hotspot is removed (internet is
back). You do nothing but run the flow. I read it on the box with:
```
curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-appclip
```
So after you run Step 4 once, tell me "done" and I pull the log — it shows join ok/fail, connect ok/fail,
each file sent, and the final OK/ERR, with the exact failure reason if any.

## Go / no-go
- **All of a–e green →** the make-or-break is proven; build the real Android receiver (Phase 4).
- **(d) or (e) red →** capture which; evaluate fallbacks (QR web-upload, or full-app-required) **before**
  any Android build. The DiagLog line tells us exactly where it broke.

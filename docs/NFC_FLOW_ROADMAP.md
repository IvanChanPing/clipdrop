# ClipDrop NFC Flow — Roadmap

Written 2026-08-03. Every claim below is either (a) quoted from an Apple/Android doc I fetched **this
session** (Apple DocC JSON API — `https://developer.apple.com/tutorials/data/documentation/<path>.json`
— because the HTML pages are JS-rendered), (b) a file:line in this repo / the decompiles, or (c)
explicitly labelled UNVERIFIED. Nothing here contradicts `docs/PROTOCOL.md` (FROZEN v0) or
`docs/ROADMAP.md` without saying so.

Sources fetched this session (cached at `/tmp/appledoc/*.json`):
- S1 `appclip/choosing-the-right-functionality-for-your-app-clip`
- S2 `appclip/configuring-the-launch-experience-of-your-app-clip`
- S3 `appclip/responding-to-invocations`
- S4 `appclip/testing-the-launch-experience-of-your-app-clip`
- S5 `corenfc` (framework overview)
- S6 `corenfc/adding-support-for-background-tag-reading`
- S7 `corenfc/nfcndefreadersession`
- S8 `bundleresources/entitlements/com.apple.developer.nfc.readersession.formats`
- S9 developer.android.com `develop/connectivity/nfc/hce` (Host-based card emulation)

---

## A. FEASIBILITY VERDICT

### Q1 — Can an NFC tag launch an App Clip, and in what NDEF format? **YES, documented.**

- S2 lists the invocations that launch an App Clip, first bullet: *"Scanning an App Clip Code, NFC
  tag, or QR code at a physical location."* S2's invocation matrix gives **"NFC tags = Yes"** for all
  four experience types (default link, default + associated website, demo link, advanced experience).
- **Required NDEF format** (S6, "Process Scanned Tags"): the system inspects the tag's NDEF message
  for a **URI record** — `TNF` = well-known, type = **`"U"`**; *"If the NDEF message contains more
  than one URI record, the system uses the first one. The URI record must contain either a universal
  link or a supported URL scheme."* S6 also states: *"Background tag reading doesn't support custom
  URL schemes. Use universal links instead."*
  → **One NDEF URI record (RTD `U`) carrying our `https://…/s?…` URL.** This matches what
  `docs/DEVICE_TEST.md:56-57` already prescribes. No Android Application Record, no multi-record
  payload (and per memory `project_oconnect_ios_nfc_is_vendor_privileged_2026_08_03`, the
  multi-record folklore is *not* what OnePlus does either).
- **Emit exactly ONE record.** Community-reported, not Apple-documented: Apple Developer Forums thread
  733048 — *"if the tag contains ONLY one NDEF URL Record, the App Clip appears. But if there are more
  fields (URL record still first), App Clip is not started, iOS tries to open URL in Safari."*
  Unanswered by Apple; treat as a design rule, and as the first suspect if the card falls to Safari.
- **No domain/AASA needed for development.** S4 verbatim: *"you don't need to configure the
  Associated Domains Entitlement or associate the App Clip with your website to launch a local
  experience from App Clip Codes, QR codes, or NFC tags."* Production (App Store) invocation from our
  own URL does need the domain + AASA + review.
- **Derived hard constraint — 15 MB, not 100 MB.** S1: the 100 MB iOS-17 budget applies only if
  *"The App Clip doesn't support physical invocations such as App Clip Codes, QR codes, or NFC tags."*
  The demo link lifts that, **but** S2 says *"App Clip demo links can't contain URL parameters."* Our
  invocation URL **is** query parameters (`ssid/pass/host/port/code/name`,
  `ios/AppClip/Invocation.swift:14-27`). Therefore ClipDrop's clip **must stay under 15 MB** — the
  demo-link escape hatch is unavailable to us. (`docs/ROADMAP.md:732` already budgets 15 MB; this is
  now a proven requirement, not a precaution.)

### Q2 — "Tap again to go" while the clip is already open. **Achievable. Four routes, ranked.**

**Route 0 (RECOMMENDED — detect tap 2 on the ANDROID side; zero iOS cost).** The iPhone does not have
to notice tap 2 at all. When the Android is the HCE emitter (Step 8), S9 states that on every tap
*"the first APDU an NFC reader sends to your device is a `SELECT AID` APDU… Android extracts that AID
from the APDU, resolves it to an HCE service, and then forwards that APDU to the resolved service"*,
and `onDeactivated()` fires when the field drops. So **our own Android service is notified, silently
and instantly, every time the iPhone is held to it** — no banner, no scan sheet, no Core NFC
entitlement, no clip/full-app difference.
- The iPhone learns "go" over the link it has **already** joined: the Android receiver simply
  **withholds the v0 `HELLO` reply until tap 2**. That is legal under the frozen `docs/PROTOCOL.md`
  (the receiver may answer whenever it chooses); the only code change is a **sender-side reply-timeout
  constant** in `ios/AppClip/FileSender.swift` (today 30 s → ~120 s) plus a "waiting for the second
  tap" UI state. **No wire-format change.**
- Tap-2 = the *second* AID select after `ARMED`, with a debounce window (one physical tap can raise
  several selects; a long hold can look like two) — tuning is device work, see R-NFC8.
- **Limitation:** this route requires HCE. With the Step 9 passive-sticker fallback the Android gets no
  callback and cannot see tap 2 at all → fall back to Route 1/3 there.

**Route 1 (no Core NFC needed): the second tap is a second App Clip invocation.**
- S6 lists exactly when background tag reading is unavailable: *"The device has never been unlocked /
  A Core NFC reader session is in progress / Apple Pay Wallet is in use / The camera is in use /
  Airplane mode is enabled."* **"An app is in the foreground" is not on that list** — so a second tap
  while our clip is open is not documented to be blocked.
- S3 documents that a running/suspended clip receives the new invocation: *"On the first launch, the
  system calls `scene(_:willConnectTo:options:)`. If the app or App Clip is suspended in memory and
  the user launches it, the system calls `scene(_:willContinueUserActivityWithType:)`"* (SwiftUI:
  `onContinueUserActivity(_:perform:)`).
- **Honest cost:** S6 also says *"The system displays a pop-up notification each time it reads a new
  tag. After the user taps the notification, the system delivers the tag data to the appropriate
  app."* So tap #2 costs the user one banner tap. It is a **tap-then-confirm**, not a pure tap.

**Route 2: the clip runs Core NFC itself (`NFCNDEFReaderSession`) and detects the second tap.**
- Core NFC is **not** on S1's exclusion list. S1 verbatim: *"App Clips … have access to the same
  frameworks as your full app. However, the following frameworks provide no functionality at
  runtime: App Intents, Assets Library, Background Tasks, CallKit, CareKit, Contacts, Contacts UI,
  Core Motion, EventKit, EventKit UI, File Provider, File Provider UI, HealthKit, HomeKit, Media
  Player, Messages, Message UI, Nearby Interaction, PhotoKit, CareKit, SensorKit, and Speech."*
  Core NFC is absent → doc-permitted.
- S5's only exclusion is: *"Core NFC isn't available for use in app extensions."* An App Clip is an
  **app target** (`type: application.on-demand-install-capable`, `ios/project.yml:47`), not an
  extension → the clause does not bite.
- S8: the entitlement is `com.apple.developer.nfc.readersession.formats`, added by *"enable the Near
  Field Communication Tag Reading capability in Xcode."*
- **First-hand developer report that it works** (not Apple-official): Apple Developer Forums thread
  724086 — *"I have also implemented full NFC reader functionality within the App Clip which does
  retrieve all the records from the tag, but of course requires the user to tap the same tag twice."*
  The same post records what the *invocation* itself hands a clip: **one record with
  `typeNameFormat == .empty`** (i.e. the URL only, never the tag's NDEF payload) — unlike the full app,
  which gets the whole `NFCNDEFMessage`. Design accordingly: everything we need must be in the URL.
- **UNVERIFIED residual:** I found **no Apple doc** stating whether the *NFC Tag Reading capability
  can be enabled on an App Clip App ID in the Developer portal*. Absence from S1's disabled list is
  strong but is not the same statement. This is a 5-minute `[user]` check in the portal (Step 3
  below) — do not build on it before that check.
- Cost: a reader session shows Apple's system "Ready to Scan" sheet, and S7 notes only one NDEF
  session can be active system-wide.

**Route 3 (always-works fallback): the second tap becomes an on-screen confirm.** The clip shows the
O+ "ready to send" state with a single primary button; the user taps the *screen* instead of the
phones. Faithful to intent (nothing transfers until an explicit second deliberate action), zero
platform risk. Ship this as the guaranteed path and treat Routes 1/2 as the upgrade.

**What is NOT possible:** the iPhone cannot be the thing that gets tapped. `CoreNFC/CardSession` (DocC,
read this session) *"supports host card emulation (HCE) transactions for in-store payments, car keys,
closed-loop transit, corporate badges, hotel keys, merchant loyalty/rewards and event tickets **in the
European Economic Area (EEA)**"*, and its entitlement page (`com.apple.developer.nfc.hce`) says the app
*"must have this entitlement or else initializing a `CardSession` raises"* an error, with a separate
application process. → not available to ClipDrop; **Android is always the card, the iPhone always the
reader/invokee**, and Android can never detect an iPhone by NFC.

### Q3 — How one tag drives all four combinations

- **(a) iPhone with the full app installed vs (b) clip only** — decided by Apple, not by us and not
  by the payload. S2: *"When people install the corresponding app for an App Clip, the full app
  replaces the App Clip. Every invocation from that moment on launches the full app instead of the
  App Clip. As a result, the full app must handle all invocations and offer the same functionality."*
  Production routing is the AASA dual declaration (`applinks` + `appclips` on **one** domain) — the
  same trick OnePlus uses (live AASA fetch of `connect.oppo.com`, recorded in memory
  `project_oconnect_ios_nfc_is_vendor_privileged_2026_08_03`). Our entitlements already encode it:
  `ios/AppClip/AppClip.entitlements` has `appclips:example.com`; `ios/Parent/Parent.entitlements`
  has `applinks:example.com`.
  → **Consequence for the code:** the parent app must implement the *same* invocation handling as the
  clip. Today `ios/Parent/ParentApp.swift` does not; that is Step 5.
- **(c) Android as sender / (d) Android as receiver** — the Android **is** the tag, so it never
  resolves anything. Role is chosen **in the Android UI before the tap** and encoded into the URL it
  emits (`&mode=recv` = Android receives, iPhone sends; `&mode=send` = Android sends). The Android
  app's home screen gets two explicit actions ("Send files" → pick first, then arm; "Receive" → arm
  immediately). This is exactly the owner's "direction on the Android side is decided on the Android
  side". The tag payload is therefore **dynamic**, which forces the HCE question in Q4/Step 8.

### Q4 — Where the hotspot credentials come from

- **Android always hosts the Wi-Fi**, in both directions. It is the only side that can bring an AP up
  programmatically (`WifiManager.startLocalOnlyHotspot`; the iPhone's Personal Hotspot cannot be
  toggled by a third-party app, and `NEHotspotConfiguration` only *joins*). PROTOCOL v0's transport
  assumption is unchanged.
- **The tag carries the credentials.** `ssid/pass/host/port/code/name` come from the
  `LocalOnlyHotspotReservation`'s `SoftApConfiguration` plus the receiver's listening port and the
  one-time code, and are placed in the invocation URL query — the exact fields
  `ios/AppClip/Invocation.swift:19-27` already parses. This is *better* than OnePlus's tag, which
  carries no secret at all and needs a BLE handshake.
  → Because LOHS credentials are OS-generated **per session**, the tag content changes every session
  → the emitter must be **dynamic** (Android HCE) or a physical tag **rewritten each session** by the
  Android app.
- **If the Android is the RECEIVER:** nothing flips. Android = AP + TCP listener + PROTOCOL v0
  receiver; iPhone joins and sends. This is the already-frozen, already-spiked path.
- **If the Android is the SENDER (iPhone receives): the Wi-Fi topology does NOT flip, but the TCP
  roles must — and PROTOCOL v0 does not cover it.** v0 has the *receiver* listening
  (`docs/PROTOCOL.md`, "Receiver algorithm"). With the iPhone receiving, either (i) the iPhone runs an
  `NWListener` on the hotspot subnet and the Android dials out, or (ii) v0 gains a pull/OFFER verb.
  **Both are protocol changes → user decision D-NFC1; do not implement silently.**
- **Hard blocker on "the iPhone receives into the App Clip":** an App Clip **cannot durably save the
  received files.** S1: PhotoKit and File Provider / File Provider UI *"provide no functionality at
  runtime"*, and clips *"can't access … Data from apps like Calendar, Contacts, Files, Health,
  Messages, Reminders, and Photos"*; the only documented clip→outside persistence is the shared App
  Group container consumed by the **full app** (memory
  `reference_app_clip_card_editability_receive_2026_06_30`, verified against the same Apple docs).
  → A clip can pull bytes in and *display/preview* them, but "keep this photo" requires installing the
  app. **The owner's "iPhone opens the clip and just waits to receive" is deliverable only as
  receive-and-preview + "Install to keep".** Full-fidelity iPhone receive = the **full app**.

### Q5 — Entitlements / capabilities

| Capability | Where | Needed for | Self-serve? |
|---|---|---|---|
| App Clips (`application.on-demand-install-capable` target + `parent-application-identifiers` on clip, `associated-appclip-app-identifiers` on parent) | clip + parent | existence of a clip at all | yes (portal App IDs) `[user]` |
| Associated Domains — `appclips:<domain>` (clip), `applinks:<domain>` (parent) | clip + parent | production NFC/QR/Safari invocation + installed-vs-clip routing | yes, but needs a **domain + AASA** `[user]` |
| Hotspot Configuration (`com.apple.developer.networking.HotspotConfiguration`) | clip + parent | `NEHotspotConfiguration` join. S1 verbatim: *"App Clips may configure Wi-Fi networks using the Hotspot Configuration Entitlement."* | yes |
| App Groups | clip + parent | clip→full-app handoff (receive phase) | yes |
| **NFC Tag Reading** (`com.apple.developer.nfc.readersession.formats`) | clip (+parent) | **only if Route 2** | portal availability for a *clip* App ID = **UNVERIFIED** `[user]` |
| Android: `android.permission.NFC`; service guarded by `android.permission.BIND_NFC_SERVICE`; `<meta-data android.nfc.cardemulation.host_apdu_service>` → `res/xml/apduservice.xml` | Android | HCE emitter | **public API, no system privilege** (S9) |

User-provided prerequisites: Apple Developer Program membership + Team ID; bundle IDs
(`com.example.clipdrop*` placeholders in `ios/project.yml` must be replaced); a Mac with Xcode for
signing; a domain with `/.well-known/apple-app-site-association` **for production only**; an App Store
Connect record + review for real (non-local-experience) invocations.

**Android HCE is public API and needs no OEM privilege** (S9: extend `HostApduService`, register AIDs
in `apduservice.xml`; `BIND_NFC_SERVICE` is declared *on* the service so only the OS can bind it —
it is not a permission we must hold). This is the crucial difference from OnePlus's path, which is
gated by their `com.oplus.oshare.permission.OSHARE_SWITCH` signature permission.

---

## B. END-TO-END TAP SEQUENCES

Preconditions common to all: Android app open with NFC + Wi-Fi on; iPhone unlocked, screen on, camera
not in use, not in Apple Pay (S6).

### 1. Android RECEIVES, iPhone has only the clip (the flagship no-install flow)
1. Android user taps **Receive**. App starts `LocalOnlyHotspot`, reads ssid/pass from the reservation,
   binds the PROTOCOL-v0 `ServerSocket`, generates the 6-digit `code`, and builds
   `https://<domain>/s?ssid=…&pass=…&host=…&port=…&code=…&name=…&mode=recv`.
2. App arms the HCE service with that URL as its Type-4 NDEF payload (or writes it to the physical
   tag). Screen shows the O+ "hold phones together" state.
3. **Tap 1.** iPhone reads the URI record → App Clip card → user taps the action verb (Open — S4/HIG
   allow only View/Play/Open) → clip launches with the invocation URL; `Invocation.swift` parses it.
4. Clip shows the O+ picker (PhotosPicker/PHPicker — *not* PhotoKit). User selects files, reaches the
   armed "ready to send" state. **Nothing has been sent.**
5. **Tap 2** → Route 1: banner → tap → `onContinueUserActivity` fires with the same/updated URL →
   clip treats a repeat invocation in `.ready` state as **GO**. (Route 3: user taps the on-screen
   primary button.)
6. Clip joins the hotspot (`NEHotspotConfiguration`), opens `NWConnection`, runs PROTOCOL v0
   (`HI:<code>` → META+bytes per file → DONE), shows the O+ progress + completion Lottie.
7. Android saves via MediaStore, tears down the hotspot, disarms HCE.

### 2. Android RECEIVES, iPhone has the full app installed
Identical, except at step 3 the system launches the **full app** instead of the clip (S2: the full app
replaces the clip for every invocation). The full app must run the *same* invocation → picker → send
code path (shared `SharedCore`), and may skip the App Clip card entirely (universal-link behaviour).

### 3. Android SENDS, iPhone receives — full app installed
1. Android user taps **Send**, picks files, then arms: LOHS up, URL built with `&mode=send`
   (+ file count/size for the confirm sheet), HCE armed.
2. **Tap 1** → universal link → full app opens in "incoming" state showing sender name + payload
   summary.
3. **Tap 2** (or on-screen Accept) → app joins the hotspot and **listens**/or dials per D-NFC1 →
   receives → saves to Photos/Files (full app has both).

### 4. Android SENDS, iPhone receives — clip only
Steps 1–3 as above, but the clip **cannot save**. The clip displays the received items and offers
"Install ClipDrop to keep these" (App Group handoff to the full app). If the product refuses that
compromise, this combination must be declared **app-required** and the clip should show
"Install to receive" at step 2 rather than pretending.

Role selection recap: **Android decides** (Send/Receive buttons) and encodes it in `mode`; the iPhone
never chooses a role — it obeys the URL. If the iPhone user "does nothing but open the clip", that is
exactly combination 3/4: the Android was set to Send.

---

## C. IMPLEMENTATION STEPS (ordered)

Gating legend as in `docs/ROADMAP.md`: `[on-box]` `[CI]` `[Mac]` `[device]` `[user]`.

**Step 1 — Freeze the invocation-URL grammar with `mode`.** `[on-box]`
Create `docs/INVOCATION_URL.md`; edit `ios/AppClip/Invocation.swift` to parse `mode` (default
`recv`, i.e. today's behaviour) plus optional `n`/`bytes` for the incoming summary.
*Verify:* `rg -n 'mode' ios/AppClip/Invocation.swift docs/INVOCATION_URL.md` and a new
`ios/Tests/InvocationTests.swift` case per mode. (`[CI]` for the compile.)

**Step 2 — State machine for "second invocation = GO".** `[on-box]` code, `[CI]` compile.
Create `ios/SharedCore/TapSession.swift` (`.launched → .picking → .ready → .transferring → .done`)
and `ios/SharedCore/InvocationRouter.swift` (same URL arriving while `.ready` ⇒ commit; while
`.picking` ⇒ ignore + toast). Edit `ios/AppClip/ClipApp.swift` to add
`.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)` (S3) and `ios/AppClip/ClipSendView.swift` to
drive off `TapSession`. Keep the on-screen primary button wired to the *same* commit entry point
(Route 3 is then free).
*Verify:* unit test that two invocations in `.ready` commit exactly once (idempotent).

**Step 3 — Portal capability probe (settles Route 2).** `[user]` + `[Mac]`
In the Developer portal, open the **clip's** App ID and check whether *NFC Tag Reading* is offerable;
try adding `com.apple.developer.nfc.readersession.formats` to `ios/AppClip/AppClip.entitlements` and
signing. Record the result in `docs/MAKE_OR_BREAK.md`.
*Verify:* a signed clip build with the entitlement, or a documented portal refusal.

**Step 4 — (conditional on Step 3) Core NFC second-tap reader.** `[Mac]`/`[device]`
Create `ios/SharedCore/SecondTapReader.swift` (`NFCNDEFReaderSession`, started only in `.ready`,
stopped on commit/cancel). Note S6: an active reader session **suppresses background tag reading** —
so Routes 1 and 2 are mutually exclusive at runtime; pick one per session and log which.
*Verify:* on device, a tap in `.ready` commits without a notification banner.

**Step 5 — Parent app must handle every invocation.** `[on-box]`/`[CI]`
Edit `ios/Parent/ParentApp.swift` to use the same `InvocationRouter` + send/receive UI (S2's
"the full app must handle all invocations"). Without this, combination 2 breaks the moment anyone
installs the app.
*Verify:* CI builds `ClipDrop` scheme; a unit test asserts parent and clip share the router.

**Step 6 — Android: role UI + session controller.** `[on-box]`
Create `android/app/src/main/java/io/clipdrop/receive/tap/ShareRole.kt`,
`.../tap/TapSessionController.kt`; edit the home screen to add explicit **Send** / **Receive**
actions. `TapSessionController` owns: role → LOHS up → port/code → URL → arm emitter → disarm.
*Verify:* `cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest`.

**Step 7 — Android: invocation URL builder (extend Step 25 of `docs/ROADMAP.md`).** `[on-box]`
Edit `.../invocation/InvocationUrlBuilder.kt` + `InvocationPayload.kt` for `mode`/`n`/`bytes`; unit
test round-trip against `docs/INVOCATION_URL.md` including spaces/`&` in SSID.
*Verify:* `./gradlew :app:testDebugUnitTest`.

**Step 8 — Android: HCE Type-4 NDEF emitter (the make-or-break).** `[on-box]` code, `[device]` proof
Create `android/app/src/main/java/io/clipdrop/receive/nfc/NdefHostApduService.kt` (extends
`HostApduService`, S9), `.../nfc/Type4NdefEmulator.kt` (SELECT-by-AID `D2760000850101`, CC file
`E103`, NDEF file `E104`, `ReadBinary` paging), `.../nfc/NdefUrlRecord.kt` (RTD `U` record, S6), and
`android/app/src/main/res/xml/apduservice.xml`; edit the manifest (`NFC` permission, service with
`android:permission="android.permission.BIND_NFC_SERVICE"`, `HOST_APDU_SERVICE` intent filter).
*Verify (on-box):* unit tests drive `processCommandApdu` with a recorded APDU script and byte-compare
the CC/NDEF responses against the NFC Forum T4T layout. *Verify (device):* a second Android reading
it with `NfcAdapter` sees exactly our URL — this proves the emulator before any iPhone is involved.

**Step 8b — Route 0 wiring: tap 2 detected on Android, "go" delivered over the existing link.**
`[on-box]` code, `[device]` proof
Android: `.../receive/tap/TapSessionController.kt` gains the phase machine
`IDLE → ARMED (tap 1) → GO (tap 2) → TRANSFER`, fed by `NdefHostApduService`'s AID-select callback with
a debounce window; the PROTOCOL-v0 receiver **holds the `HELLO` reply until `GO`** (legal under the
frozen spec — the receiver may answer whenever it likes; **no wire change**).
iOS: `ios/AppClip/FileSender.swift` — turn the 30 s reply timeout into a `helloReplyTimeout` constant
(~120 s) and surface a `waitingForSecondTap` callback; `ios/AppClip/ClipSendView.swift` renders the
"Tap again to send" state from it and keeps the on-screen button wired to the same commit path.
*Verify (on-box):* JVM test drives synthetic AID selects and asserts exactly one `GO`;
`python3 tools/mimic_sender.py` blocks on `HELLO` and completes only after a simulated tap 2.
*Verify (device):* Android log shows the second select; the clip's DiagLog upload shows
`waiting → HELLO ok → files sent` with no banner and no scan sheet.

**Step 9 — Physical-tag fallback path.** `[on-box]` + `[device]`
Keep `docs/ROADMAP.md` step 26's `NfcTagWriter.kt` and make it **first-class**: if HCE→iOS fails on
hardware, the Android app rewrites an NTAG215/216 at arm time with the same URL. Same URL grammar, so
no iOS change.
*Verify:* `NdefUrlRecordTest` byte-compares writer output against the HCE emulator's NDEF file.

**Step 10 — Local Experience test rig.** `[device]` + `[user]`
Update `docs/DEVICE_TEST.md`: register Settings ▸ Developer ▸ Local Experiences with URL prefix
`https://<domain>/s` + the clip bundle ID (S4 — no AASA needed); enable Control Center's **NFC Tag
Reader** (S4 explicitly tells you to add it) so a manual read is available when passive background
reading doesn't fire.
*Verify:* tap 1 raises the App Clip card from (a) an NTAG sticker and (b) the Android HCE emitter —
recorded separately, because they can fail independently.

**Step 11 — Second-tap device matrix.** `[device]`
Record for each of Route 1 / Route 2 / Route 3: does tap 2 fire while the clip is foreground; is a
banner required; latency; does it fire from HCE as well as from a sticker.
*Verify:* results table appended to `docs/DEVICE_TEST.md`; `docs/MAKE_OR_BREAK.md` updated.

**Step 12 — Direction D-NFC1 (iPhone receives).** `[user]` decision, then `[on-box]`
Only after Steps 10–11: choose (i) iOS `NWListener` + Android dials out, or (ii) PROTOCOL v1 pull
verb. Requires unfreezing v0 — an explicit user decision. Ship nothing for combinations 3/4 until it
is made; until then the Android **Send** button must be disabled with an honest explanation.

**Step 13 — Production domain + AASA.** `[user]` + `[on-box]`
Host one AASA with **both** `applinks` and `appclips` for `<domain>`; replace `example.com` /
`TEAMID` / `com.example.clipdrop` placeholders (`ios/project.yml`, both `.entitlements`).
*Verify:* `curl -s https://<domain>/.well-known/apple-app-site-association | jq '.applinks,.appclips'`
shows both keys — the exact shape verified live on OnePlus's `connect.oppo.com`.

**Step 14 — Size gate.** `[CI]`
Add a CI assertion that the thinned clip is **< 15 MB** (Q1 proves the 100 MB tier is unavailable to
us because we need URL parameters).
*Verify:* CI fails the build above the threshold.

---

## D. OPEN RISKS / HARDWARE-ONLY

- **R-NFC1 (make-or-break): does an iPhone read an Android HCE Type-4 NDEF emulation?** Public
  evidence is contradictory — working reports (e.g. `MichaelsPlayground/NfcHceNdefEmulator`,
  `underwindfall/NFCAndroid`, which exist specifically to do this) versus failure reports
  (`revtel/react-native-nfc-manager#603`, whose actual error was *"Missing required entitlement"* —
  a provisioning fault, not proof of protocol incompatibility). **No Apple doc addresses it**; S9
  never mentions NDEF emulation at all. Only Step 8 + Step 10 on real hardware settles it. Mitigation
  is already in the plan: Step 9's rewritable sticker.
- **R-NFC2: does *background* tag reading (as opposed to a Control-Center/foreground reader session)
  trigger against HCE, and does it trigger while our clip is foregrounded?** S6's unavailability list
  does not include "an app is foregrounded", which is encouraging but is an argument from silence.
  Device-only.
- **R-NFC3: Route-2 entitlement on a clip App ID.** Doc-silent (Q2). Portal check, Step 3.
- **R-NFC4: the banner tap.** If Route 1 is the shipped path, tap 2 is "tap + tap the banner". The
  owner should see that on hardware before we call the UX done.
- **R-NFC5: LOHS security type.** Android 13+ defaults LOHS to WPA3-SAE; `NEHotspotConfiguration`
  is happiest with WPA2. Step 24 of `docs/ROADMAP.md` already requires forcing WPA2/transition and
  logging the actual type — keep that; it is a silent-failure candidate.
- **R-NFC6: clip cannot save received files** (Q4). Not a risk to be tested away — it is a documented
  platform limit that shapes the product. Decide now whether combination 4 ships as
  preview+install-prompt or as app-required.
- **R-NFC8: tap-2 debounce (Route 0).** One physical tap can raise several `SELECT AID` calls and a
  long hold can look like two taps; the ARMED→GO window and de-bounce interval can only be tuned on
  hardware (Step 8b). Failure mode is a transfer that starts on tap 1 — make the phase transition
  visible in both UIs and in the logs so it is never silent.
- **R-NFC7: 15 MB with Lottie + O+ assets.** Step 14 exists because this can silently break physical
  invocation.

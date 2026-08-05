# Android side — implementation plan (drafted by gpt-oss-120b via Groq, 2026-08-05)

> Source: `openai/gpt-oss-120b` given the frozen PROTOCOL.md v0, the iOS state, and the owner's
> UX direction. **Read the CORRECTIONS section at the bottom before following any of it** — three
> claims in the plan are wrong and one violates a standing project rule.

Below is a **complete, step‑by‑step implementation plan** that you can hand to a team of Android engineers.  
Everything is broken into **phases** (each phase produces a buildable, testable artefact), with **exact file / class names**, the **order they must be written**, and the **dependencies between them**.  
After the phases you will find the **protocol‑receiver design**, the **permission matrix**, the **animation‑architecture**, a **risk register**, and finally the **“one‑day‑first‑thing”** you should ship.

---

## 1️⃣ PHASED, ORDERED BUILD PLAN  

| Phase | Goal (shippable unit) | Files / Classes (package‑wise) | What is built / verified in this phase |
|-------|----------------------|--------------------------------|----------------------------------------|
| **0 – Project bootstrap** | Gradle + CI skeleton, common utilities | `build.gradle.kts` (app module) <br>`settings.gradle.kts` <br>`common/Log.kt` (wrapper around Timber) <br>`common/Constants.kt` | Verify the project compiles on the CI VM (redroid) and that `./gradlew test` runs. |
| **1 – Core networking & protocol parser** | Pure‑Kotlin, JVM‑only, unit‑testable protocol implementation | `network/ProtocolConstants.kt` (magic numbers, limits) <br>`network/ControlFrame.kt` (data class) <br>`network/ProtocolParser.kt` (state‑machine that reads from a `ByteReadChannel`) <br>`network/ProtocolWriter.kt` (helper for sending frames) <br>`network/ProtocolException.kt` | Write JUnit5 tests that feed byte arrays from `tools/test_protocol.py` (run the Python harness against a local socket). All framing, length limits, and error handling must be covered. |
| **2 – File‑sanitisation & storage abstraction** | Pure‑Kotlin, no Android APIs yet (so testable on JVM) | `storage/FileNameSanitizer.kt` <br>`storage/FileMeta.kt` (data class mirroring the JSON META) <br>`storage/TempFileManager.kt` (creates temp files in `java.io.tmpdir`) <br>`storage/AtomicFileSaver.kt` (renames temp → final) | Unit‑test each rule in the spec (max 255‑byte UTF‑8, strip control chars, de‑dup, etc.). Use JUnit + Parameterized tests. |
| **3 – Server socket & connection handling** | Android‑agnostic core that can be started from a Service | `network/ProtocolServer.kt` (starts a `ServerSocket` on a configurable port, launches a coroutine per client) <br>`network/ClientConnection.kt` (holds the socket, runs the parser, calls a `ProtocolListener` interface) <br>`network/ProtocolListener.kt` (callbacks: `onHello(code)`, `onMeta(meta)`, `onFileChunk`, `onDone`, `onError`) | Run a **head‑less JVM test** that starts `ProtocolServer` on `localhost`, connects with a Python client (the reference harness) and asserts the callbacks fire in the correct order. |
| **4 – Hotspot manager (Android only)** | Starts a `LocalOnlyHotspot`, reports SSID / password / generated 6‑digit code | `hotspot/HotspotManager.kt` (wraps `WifiManager.startLocalOnlyHotspot`) <br>`hotspot/HotspotCallback.kt` (interface for UI) <br>`hotspot/HotspotState.kt` (sealed class: `Idle`, `Starting`, `Running`, `Failed`) | On a **real device** verify that the hotspot comes up, that the generated code is stored in `SharedPreferences` and survives a reboot. On redroid you can only unit‑test the state‑machine (mock `WifiManager`). |
| **5 – QR / NFC payload generator** | Turns hotspot data + code into a URL, renders QR, writes NFC (optional) | `ui/QrGenerator.kt` (uses `com.google.zxing:core`) <br>`ui/NfcWriter.kt` (uses `NfcAdapter` – guarded by `if (NfcAdapter.getDefaultAdapter(context) != null)`) <br>`ui/InvitationPayload.kt` (data class: `ssid`, `pass`, `host`, `port`, `code`) | Unit‑test that the URL string matches the spec (`clipdrop://share?ssid=…&pass=…&host=…&port=…&code=123456`). UI test on emulator to verify QR bitmap is generated. |
| **6 – UI – Main flow (Compose)** | Screens that the owner already has (BridgeShare) + new “sender‑init” UI | `ui/MainActivity.kt` (hosts a `ComponentActivity`) <br>`ui/BridgeShareScreen.kt` (existing UI, unchanged) <br>`ui/HotspotSetupScreen.kt` (shows QR + “Tap to share” button) <br>`ui/ConsentSheet.kt` (modal bottom‑sheet with Accept / Decline) <br>`ui/FloatingImageComposable.kt` (the animated image) <br>`ui/AnimationSpec.kt` (tween + CubicBezierEasing) | Run on redroid: all composables render, navigation works, QR bitmap appears. No network required yet. |
| **7 – Consent gate integration** | Wire the `ConsentSheet` into the `ProtocolListener` | Extend `ProtocolListener` with `requestConsent(code): Boolean` (suspend). <br>`ui/ConsentSheet.kt` implements a `suspend fun awaitUserDecision(): Boolean` using `CompletableDeferred`. <br>`network/ClientConnection.kt` calls `listener.requestConsent(code)` **before** replying to HELLO. | Unit‑test by mocking the listener to return `true` / `false` and asserting the correct response frames (`OK` / `ERR:declined`). |
| **8 – MediaStore file saver (Android)** | Persist received files to the public media collection | `android/MediaStoreSaver.kt` (uses `ContentResolver.insert` with `IS_PENDING` flag, writes via `openOutputStream`, then clears flag) <br>`android/MediaStoreSaverImpl.kt` (real implementation) <br>`android/MediaStoreSaverFake.kt` (in‑memory fake for JVM tests) | Write an instrumentation test that runs the whole receiver stack on a device, sends a small JPEG from the Python harness, and asserts the file appears in the Gallery. |
| **9 – Foreground service & lifecycle** | Keep hotspot + server alive while UI is backgrounded | `service/ClipDropService.kt` (extends `LifecycleService`, starts hotspot, starts `ProtocolServer`, posts a persistent notification) <br>`service/ServiceBinder.kt` (exposes `HotspotManager` and `ProtocolServer` to UI) | Verify on a real device that the service survives a screen‑off event, that the notification is shown, and that the service stops cleanly when the user presses “Stop Sharing”. |
| **10 – Observability & log upload** | Automatic, non‑intrusive diagnostics | `logging/ClipLogger.kt` (wrapper around Timber, adds session‑id, timestamps) <br>`logging/LogUploader.kt` (uses WorkManager to POST JSON to `https://logs.clipdrop.com/ingest`) <br>`logging/LogUploaderWorker.kt` (retry policy, exponential back‑off) | Unit‑test that a log entry is queued, that the worker runs even when the app is killed, and that failures are reported to Crashlytics (fallback). |
| **11 – Final UI polish & animation tuning** | Make the “float‑over‑glow → flick‑up” interaction tunable without a rebuild | `ui/FloatingImageComposable.kt` reads its timing parameters from `SharedPreferences` (or a `DataStore` key) – e.g. `floatDurationMs`, `glowAlpha`, `flickDistancePx`. <br>`ui/AnimationConfigProvider.kt` (singleton that watches the prefs and exposes a `StateFlow<AnimationConfig>`). | On redroid you can change the prefs via `adb shell am broadcast …` or via a hidden debug screen, then verify the animation changes instantly. |
| **12 – Release‑candidate QA** | End‑to‑end test on a physical phone + iPhone (owner) | No new code – run the full flow: hotspot → QR → iOS App Clip → file transfer → MediaStore. Capture logs, verify upload. | – |

> **Note:** Each phase ends with a **CI gate** (`./gradlew test` + optional `connectedAndroidTest` on a device farm). Only when the gate passes do you move to the next phase.

---

## 2️⃣ PROTOCOL‑RECEIVER DESIGN (Android side)

### 2.1 Class diagram (package `network`)

```
ProtocolServer
   └─ launches → ClientConnection (one per socket)
          └─ uses → ProtocolParser
          └─ calls → ProtocolListener (implemented by ReceiverCoordinator)
ReceiverCoordinator (in package `receiver`)
   ├─ implements ProtocolListener
   ├─ holds HotspotManager (for code validation)
   ├─ holds ConsentGate (suspend function that shows ConsentSheet)
   ├─ holds FileNameSanitizer + TempFileManager
   └─ onMeta → creates TempFile, registers expected size
   └─ onFileChunk → writes to the open temp file
   └─ onDone → verifies count & indices, calls MediaStoreSaver
```

### 2.2 Threading / Coroutine model

| Component | CoroutineScope | Dispatcher | Reason |
|-----------|----------------|------------|--------|
| `ProtocolServer` | `CoroutineScope(Dispatchers.IO + SupervisorJob())` | `IO` | Blocking `ServerSocket.accept()` runs on a dedicated thread pool. |
| `ClientConnection` | child of server scope (`launch { … }`) | `IO` | All socket reads/writes are non‑blocking via `socket.asChannel()` (Kotlinx‑io). |
| `ProtocolParser` | pure functions, no coroutine | — | Stateless, can be called from any thread. |
| `ReceiverCoordinator` | `MainScope` (UI) **or** a dedicated `receiverScope` (`Dispatchers.Default`) | `Default` for heavy file I/O, `Main` only for UI callbacks (consent sheet). | File writes go to `Dispatchers.IO`. Consent sheet is shown on the main thread via `suspendCancellableCoroutine`. |
| `MediaStoreSaver` | `Dispatchers.IO` | `IO` | ContentResolver I/O. |
| `LogUploaderWorker` | WorkManager (background) | `IO` | System‑managed. |

**Cancellation flow:**  
If the client disconnects or a timeout occurs, `ClientConnection` cancels its child coroutines, which automatically closes the socket and deletes any partially‑written temp file.

### 2.3 Unit‑testing strategy (JVM)

1. **Mock socket pair** – use `java.net.ServerSocket` bound to `localhost:0`, then `SocketChannel.open` from the test to act as the client.  
2. **Start `ProtocolServer`** in the test’s `runBlocking` scope.  
3. **Drive the connection** with the **Python reference harness** (`python tools/reference_receiver.py`) pointed at the same port.  
4. **Inject a fake `ProtocolListener`** (`FakeReceiverCoordinator`) that records every callback into a thread‑safe list.  
5. **Assertions** – after the harness finishes, compare the recorded callbacks with the expected sequence (HELLO → META × N → DONE).  
6. **Edge‑case tests** – feed malformed frames (oversized length, bad JSON, wrong index) and assert that `onError` is called and the socket is closed.  
7. **Timeout test** – use a `TestDispatcher` (kotlinx‑coroutines‑test) to advance time and verify the 30 s read timeout triggers a `ProtocolException`.

All of the above runs on the JVM, no Android device required.

---

## 3️⃣ PERMISSIONS & API‑LEVEL MATRIX  

| Feature | Android Manifest Permission | Runtime Permission (if needed) | Minimum API | Notes / Failure Modes |
|---------|-----------------------------|--------------------------------|-------------|-----------------------|
| **LocalOnlyHotspot** | `<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>` (required for Wi‑Fi APIs from API 26) <br>`<uses-permission android:name="android.permission.CHANGE_WIFI_STATE"/>` | **None** (location permission is *normal* for hotspot start) | 26 (Android 8.0) | Failure → `HotspotManager` receives `onFailed` callback; UI shows “Wi‑Fi not allowed”. |
| **Nearby Wi‑Fi Devices** (to be able to discover the hotspot on Android 13+) | `<uses-permission android:name="android.permission.NEARBY_WIFI_DEVICES"/>` | **Runtime** (dangerous) | 33 (Android 13) | If denied, the QR code still works (iPhone connects via SSID), but the “Nearby devices” list in BridgeShare will be empty. |
| **Foreground Service** (keep hotspot + server alive) | `<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>` | **None** | 28 (Android 9) | Must call `startForeground()` within 5 s or the service is killed. |
| **Write to MediaStore (public collection)** | No manifest permission needed on API 29+ (scoped storage). <br>For API 28 and below: `<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"/>` | **Runtime** for API 28‑ (dangerous) | 21 (min) – but we target 23+ | Failure → `MediaStoreSaver` throws `SecurityException`; catch and surface “Cannot save files – storage permission denied”. |
| **Read NFC** (optional) | `<uses-permission android:name="android.permission.NFC"/>` | **None** (normal) | 19 | If device has no NFC, `NfcWriter` simply becomes a no‑op. |
| **Internet** (for log upload) | `<uses-permission android:name="android.permission.INTERNET"/>` | **None** | any | Failure → logs are queued locally; WorkManager will retry when connectivity returns. |
| **Access Network State** (to detect hotspot up/down) | `<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>` | **None** | any | Failure → UI may not reflect hotspot status correctly. |

### Failure‑mode handling (built‑in)

* **Hotspot start timeout** → `HotspotManager` posts `HotspotState.Failed(reason)`. UI shows a retry button and logs the error.
* **Permission denied** → `PermissionHelper` (single‑ton) shows a **non‑dismissable** dialog explaining why the permission is mandatory; the dialog’s “Open Settings” button launches `Intent.ACTION_APPLICATION_DETAILS_SETTINGS`.
* **MediaStore write failure** → `MediaStoreSaver` returns a `Result.Failure` that bubbles up to `ReceiverCoordinator`, which then sends `ERR:savefailed` to the iPhone and logs the exact exception.
* **Foreground‑service kill** → `ClipDropService` implements `onTaskRemoved` to restart itself via `AlarmManager` (single‑shot) – this satisfies the “no‑re‑setup after reboot” rule because the hotspot is re‑started automatically.

---

## 4️⃣ ANIMATION & INTERACTION ARCHITECTURE  

### 4.1 Public composable

```kotlin
@Composable
fun FloatingImage(
    imageUri: Uri,
    onFlickedUp: () -> Unit,
    modifier: Modifier = Modifier
)
```

* **Parameters** are pure – no side‑effects.  
* The composable reads an `AnimationConfig` from a `StateFlow` provided by `AnimationConfigProvider`.

### 4.2 `AnimationConfigProvider`

```kotlin
object AnimationConfigProvider {
    private val dataStore = context.dataStore // PreferenceDataStore
    val config: StateFlow<AnimationConfig> = dataStore.data
        .map { prefs ->
            AnimationConfig(
                floatDurationMs = prefs[KEY_FLOAT_MS] ?: 800,
                glowAlpha = prefs[KEY_GLOW_ALPHA] ?: 0.6f,
                flickDurationMs = prefs[KEY_FLICK_MS] ?: 300,
                overshootEasing = CubicBezierEasing(0.34f, 1.6f, 0.64f, 1.0f)
            )
        }
        .stateIn(
            scope = CoroutineScope(Dispatchers.Main + SupervisorJob()),
            started = SharingStarted.Eagerly,
            initialValue = AnimationConfig.DEFAULT
        )
}
```

* Changing any of the keys (`float_ms`, `glow_alpha`, …) via **adb shell** or a hidden debug screen instantly updates the animation because `FloatingImage` reads `config` as a `collectAsState()`.

### 4.3 Interaction flow

1. **User taps “Tap to share”** → UI shows `FloatingImage` with the selected bitmap.  
2. **Floating phase** – `animateFloat` from `0f` to `1f` over `floatDurationMs` using the `overshootEasing`. The glow is a `Box` with `alpha = glowAlpha * progress`.  
3. **User flicks up** – a `pointerInput` detects a vertical drag > `flickThresholdPx`. When released, `onFlickedUp` is called and a second animation (`offsetY` from `0` to `‑screenHeight`) runs over `flickDurationMs`.  
4. **When the second animation ends** → `ReceiverCoordinator.startTransfer()` is invoked (the iPhone is already connected; this just tells the UI “ready”).  

All timings are **data‑driven**, so a single `adb shell` command can change them without rebuilding:

```bash
adb shell "settings put clipdrop float_ms 1200"
adb shell "settings put clipdrop glow_alpha 0.8"
```

---

## 5️⃣ RISKS & UNKNOWNS  

| # | Description | Category | Resolve‑by‑Docs? | Resolve‑by‑Physical‑Phone? | Instrumentation needed for a single test run |
|---|-------------|----------|------------------|----------------------------|----------------------------------------------|
| 1 | **LocalOnlyHotspot start latency / failure on OEM‑specific ROMs** | Platform variance | ✅ (read AOSP & OEM docs, check `WifiManager.startLocalOnlyHotspot` return codes) | ❌ (real device) | Log `HotspotState` with timestamp, SSID, password, and the exact `onFailed` reason. |
| 2 | **NFC write succeeds on device but not on redroid** (cannot test) | Hardware | ✅ (NFC API docs) | ❌ (real device) | Log `NfcAdapter.isEnabled`, result of `NdefMessage` write, and any `IOException`. |
| 3 | **iOS App Clip can join the hotspot** (does it need location permission on iPhone?) | Cross‑platform | ✅ (Apple docs) | ❌ (real iPhone) | Not needed on Android side – just ensure the hotspot SSID/password are correctly encoded in the QR URL. |
| 4 | **Wi‑Fi channel selection causing “No internet” on some devices** | Radio | ✅ (WifiManager docs) | ❌ (real device) | Record the channel (`WifiInfo.frequency`) and whether the iPhone reports “connected”. |
| 5 | **Large file (> 500 MiB) causes OOM in temp file handling** | Memory | ✅ (check `java.io.tmpdir` size, use streaming) | ❌ (real device with limited storage) | Log `tempFile.path`, `availableSpace` before each file, and any `IOException`. |
| 6 | **Permission flow on Android 13 (NEARBY_WIFI_DEVICES) blocks hotspot start** | Permissions | ✅ (Android 13 permission guide) | ❌ (real device) | Log `ActivityResult` of the permission request and the subsequent `HotspotState`. |
| 7 | **MediaStore insert fails on Android 10+ due to scoped‑storage quirks** | Storage API | ✅ (MediaStore docs, IS_PENDING flag) | ❌ (real device) | Log the `ContentValues` used, the returned `Uri`, and any `SecurityException`. |
| 8 | **Foreground‑service killed by OEM battery‑optimiser** | Lifecycle | ✅ (Battery Optimizer docs) | ❌ (real device) | Log `onTaskRemoved` and `onDestroy` timestamps; also log `Service.startForeground` success. |
| 9 | **Animation jitter on low‑end GPUs** | UI performance | ✅ (Compose performance docs) | ❌ (real device) | Use `androidx.compose.ui.test.junit4.createComposeRule` to capture frame times; also log `Choreographer` frame callbacks. |
|10| **Log uploader fails on flaky network** | Observability | ✅ (WorkManager retry policies) | ❌ (real device) | Log each `LogUploaderWorker` attempt, HTTP response code, and back‑off delay. |

**How to answer the “only‑real‑phone” items in a single test run:**  
Create a **“diagnostic mode”** flag (e.g., `BuildConfig.DEBUG && System.getProperty("clipdrop.diagnostic") == "true"`). When enabled, the app writes a **JSON dump** (`/data/data/…/files/diagnostic_<timestamp>.json`) containing:

```json
{
  "hotspot": {"state":"Running","ssid":"ClipDrop_123456","freqMHz":2412},
  "permissions": {"location":true,"nearbyWifi":false},
  "nfc": {"available":true,"writeResult":"success"},
  "mediaStore": {"lastInsertUri":"content://media/external/images/media/12345"},
  "logUpload": {"lastAttempt":"2026-08-05T12:34:56Z","status":"retrying"},
  "animation": {"floatMs":800,"glowAlpha":0.6}
}
```

The owner can pull this single file (`adb pull …`) after the test, and every unknown is answered.

---

## 6️⃣ WHAT TO BUILD **FIRST** (ONE‑DAY PLAN)

1. **Create the Gradle module skeleton** (`android/app`), add Timber, Kotlinx‑coroutines, Kotlinx‑serialization, and the ZXing dependency. Verify `./gradlew assembleDebug` works on the CI box.  
2. **Implement `ProtocolParser` + `ControlFrame`** (pure Kotlin). Write the **full suite of JUnit tests** that cover every framing rule, length limits, and error cases. Run them locally – they give you **instant feedback** without any Android device.  
3. **Add a tiny “reference‑server” test harness** (`ProtocolServer` + a fake `ProtocolListener` that just logs callbacks). Run it against the existing Python reference harness to prove the state machine works end‑to‑end on the JVM.  
4. **Commit & push** – this gives you a **working, test‑covered core** that the rest of the team can start building on (hotspot, UI, MediaStore).  

All other phases depend on this parser being correct; getting it done on day‑one guarantees that the **hardest, non‑UI part** (the frozen wire protocol) is already verified before you ever touch a hotspot or a real device.

--- 

### TL;DR Checklist (what you hand to the devs)

- **Phase 0‑3** = pure‑Kotlin, 100 % JVM testable.  
- **Phase 4‑9** = Android‑only, but each step has a **fallback unit‑test** (state‑machine, fake MediaStore).  
- **Permissions** are fully mapped per API level; every failure path logs and shows a user‑friendly dialog.  
- **Animation** is data‑driven via `DataStore` → instant tuning without rebuild.  
- **Risks** are split into “doc‑resolvable” vs “real‑device‑only”; a single diagnostic JSON dump covers the latter.  
- **Day‑1** = parser + protocol‑server + test harness → green CI.

Follow the table, respect the ordering, and you will have a **shippable Android side** that can be exercised completely on redroid **except** for the hotspot/NFC hardware, which are isolated and instrumented for a single on‑device run. Good luck!

---

# CORRECTIONS (verified 2026-08-05 — the plan above is WRONG on these)

## C-A. Permission matrix for LocalOnlyHotspot — WRONG in the plan
The plan's table says `startLocalOnlyHotspot` needs `ACCESS_FINE_LOCATION` + `CHANGE_WIFI_STATE`
with **"Runtime Permission: None (location permission is normal for hotspot start)"**.

**VERIFIED from AOSP source** (`platform/packages/modules/Wifi`,
`framework/java/android/net/wifi/WifiManager.java`, line ~5980):
```java
@RequiresPermission(allOf = {CHANGE_WIFI_STATE, ACCESS_FINE_LOCATION, NEARBY_WIFI_DEVICES},
        conditional = true)
public void startLocalOnlyHotspot(LocalOnlyHotspotCallback callback, ...)
```
and the javadoc above it: *"following permissions: CHANGE_WIFI_STATE and ACCESS_FINE_LOCATION.
Callers without the permissions will trigger a SecurityException."*

So: `ACCESS_FINE_LOCATION` **is a dangerous runtime permission and IS required** — it is not
"normal", and it must be requested at runtime or the hotspot start throws `SecurityException`.
`NEARBY_WIFI_DEVICES` is also in the `allOf` set (`conditional = true` — it substitutes for
location on API 33+ when the app declares `neverForLocation`). The plan's claim that
NEARBY_WIFI_DEVICES only affects a "nearby devices list" is not supported by this annotation.

## C-B. Missing: Android 14 foreground-service type — GAP in the plan
The plan lists only `FOREGROUND_SERVICE` (API 28) and never mentions the service **type**.
**VERIFIED** (developer.android.com, Foreground service types): from **Android 14 / API 34** a
foreground service MUST declare `android:foregroundServiceType`, AND the app must hold the
matching type permission in addition to `FOREGROUND_SERVICE`. For a hotspot + TCP receiver the
fitting type is `connectedDevice` ("interactions with external devices that require a Bluetooth,
NFC, IR, USB, or network connection"):
```xml
<service android:name=".ClipDropService" android:foregroundServiceType="connectedDevice"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_CONNECTED_DEVICE"/>
```
Without this the service will not start on API 34+.

## C-C. The diagnostic story VIOLATES a standing project rule
The plan's answer to "how do we resolve the device-only unknowns" is a JSON dump the owner
retrieves with `adb pull`, and a `LogUploader` posting to `https://logs.clipdrop.com/ingest`
(a domain that does not exist).

**Standing rule: logging must auto-upload to a sink the developer can read, with ZERO user
action. The user is never the courier.** Use the existing collector on this box instead:
`https://204-168-163-118.sslip.io/imelog/` (Caddy → 127.0.0.1:8772), POST the log body,
namespace by path (e.g. `/imelog/clipdrop-android`), set an `X-Device` header, fire-and-forget on
a background thread bound to a VALIDATED-INTERNET `Network`, with a BOUNDED queue (an unbounded
one OOM-crashed a previous app). Read back with `curl -s https://204-168-163-118.sslip.io/imelog/`.

## C-D. The live-tuning command does not work as written
The plan proposes `adb shell settings put clipdrop float_ms 1200`. `settings put` only accepts the
`system` / `secure` / `global` namespaces — `clipdrop` is not a valid namespace and the command
fails. Use the house pattern instead: a polled live `config.json` (`cfg.int("floatMs", 800)` etc.)
so timings AND delays are tunable without a rebuild. Hook every literal, not just duration —
a hardcoded delay is what forced a rebuild on a previous project.

## C-E. Reboot claim is wrong
The plan says restarting via `onTaskRemoved` + AlarmManager "satisfies the no-re-setup-after-reboot
rule". `onTaskRemoved` fires on task swipe, not on reboot; surviving a reboot needs
`RECEIVE_BOOT_COMPLETED`. Separately — whether a hotspot receiver SHOULD auto-start on boot is a
product question, not a given. Decide it deliberately.

## C-F. RESOLVED 2026-08-05 by the owner — build BOTH directions, ship with Android-send OFF

**Owner's decision:** the final app has **both sending and receiving**, but Android-side **sending
is gated behind a flag we can disable**. Consequences:
- **PROTOCOL v0 stays as-is** — no direction change, no re-spec. Both `mode=recv` (iPhone sends,
  Android receives) and `mode=send` (Android sends, iPhone receives) are already expressible in the
  invocation URL, and the iOS side already parses `mode`.
- **Build order unchanged**: the RECEIVE path (phases 1-9) is the flagship no-install flow and ships
  first. Android-send is built after, behind the flag, and can be switched off for a release without
  ripping out code.
- **Flag design** — follow the pattern already proven in the tracker-app (`BuildConfig.APPLE_ENABLED`
  + a single `AppleAvailability.kt` owning `isEnabled` / `gateClick` / `applyDisabledLook`): one
  `BuildConfig.ANDROID_SEND_ENABLED` (release=false, debug=true) read through ONE
  `SendAvailability.kt`. Every entry point asks that object — never inline `if (BuildConfig…)`
  scattered across composables, or one path goes stale while the others are updated.
- **The "floating image + edge glow → flick up to send" gesture belongs to the Android-SEND path**,
  so it is flag-gated and NOT on the critical path for the first shippable build. Phases 5-7 build
  the receive UI (QR/NFC + consent sheet); the flick gesture becomes a later, separately-gated phase.
- **ONE-APP rule applies**: one applicationId with the send entry point gated — NOT a second
  launcher activity, NOT a separate app.

### (original wording of the C-F concern, kept for context)
PROTOCOL v0 has the **iPhone as sender, Android as receiver**. But the owner's requested UX —
"the image floats with a glow after the first tap, then you flick it up and it sends" — is the
**Android phone SENDING**. Those are different directions and v0's invocation URL has a `mode`
field (`recv` = iPhone sends, `send` = iPhone receives) that the iOS side already parses.
Before any Android UI work: decide whether the flick-up gesture drives (a) the Android→iPhone
`mode=send` path, or (b) merely the local "arm the hotspot and show the QR" step of the existing
iPhone→Android path. The plan silently assumes (b). This must be settled first — it changes what
Phase 5-7 build.

# ClipDrop — ANDROID FORK PLAN (fork of bridge-share-direct)

> Author: Claude Fable 5 (read-only planning agent), 2026-08-05. Grounded in a direct read of the
> BridgeShare source — every **VERIFIED** item cites file paths + line numbers read this session;
> **UNVERIFIED** / **NOT FOUND** are labeled honestly. This supersedes the greenfield
> `ANDROID_PLAN.md` (kept for the gpt-oss draft + the C-A…C-F corrections). Fork strategy + phases here.

---

## 1. VERIFIED MAP of the fork target `/root/agent-work/projects/bridge-share-direct/`

### 1.1 Engine/transport seam — VERIFIED
- **Interface**: `src/main/java/com/bridge/share/conn/Connection.java` (52 lines). Contract (L15–52):
  - `enum Variant { WIFI_DIRECT, WIFI_AWARE, HOTSPOT }` (L17)
  - `Variant variant()`; `boolean isSupported(Context ctx)`
  - `void startHost(String body, Listener cb)` — host brings up link, publishes a `ConnDescriptor` out-of-band
  - `void join(ConnDescriptor desc, Listener cb)`; `void stop()` (idempotent)
  - `interface Listener { onCredsReady(ConnDescriptor); onConnected(Endpoint); onFailed(String); onLog(String) }` — all callbacks posted on the **main thread**.
- **Selection**: `src/main/java/com/bridge/share/conn/ConnectionFactory.kt` L16–20 — `object ConnectionFactory { @JvmStatic fun create(ctx): Connection }` switches on `BuildConfig.ENGINE` (`"WIFI_AWARE"` / `"HOTSPOT"` / default WIFI_DIRECT).
- **Facade**: `src/main/java/com/bridge/share/BridgeEngine.java` (246 lines) composes `Connection` + `ShareChannel` + BLE/NFC `trigger.*`. Note L62–63: the SHAREit HTTP channel is **hard-wired in the constructor** — the engine is inseparable from the Android↔Android transfer protocol.

### 1.2 Does the `hotspot` flavor actually stand up a LocalOnlyHotspot? — VERIFIED: YES, real, not a stub
`src/main/java/com/bridge/share/conn/HotspotConnection.java`:
- `startHost(...)` L78–141 calls **`wifi.startLocalOnlyHotspot(new WifiManager.LocalOnlyHotspotCallback(){...}, main)`** at L87; reads SSID/passphrase from `res.getSoftApConfiguration()` on API 30+ (L97–100) or `WifiConfiguration` on API 29 (L104–108, quote-strip helper L239); host IP from `gatewayIp(wifi)` (DhcpInfo, fallback constant `LOHS_GATEWAY = "192.168.43.1"` L46); fires `onCredsReady(desc)` **and** `onConnected(Endpoint)` immediately (L121–127).
- Joiner side `join(...)` L148–197 uses `WifiNetworkSpecifier` + `requestNetwork` (irrelevant to ClipDrop — the iPhone is the joiner).
- `stop()` L204–217 closes the reservation + unregisters the callback, idempotent.
- Flavor: `build.gradle` L22 — `hotspot { applicationIdSuffix ".hotspot"; buildConfigField "String","ENGINE","\"HOTSPOT\"" }`.

**This is exactly the host-side ClipDrop needs; ClipDrop reuses `HotspotConnection.startHost` unchanged.**

### 1.3 BridgeShare's on-the-wire framing — VERIFIED: two protocols exist, NEITHER is ClipDrop's
- **The live wire is HTTP**: `src/main/java/com/bridge/share/channel/ShareHttpServer.java` — a SHAREit-reconstruction HTTP server on **`DEFAULT_PORT = 2999`** with `GET /msg/collection` (JSON manifest) and `GET /download?recordid=..&position=N` (raw bytes). Driven by `ShareChannel.java` + `DownloadClient.java`; wired by `BridgeEngine.startHostShare` (L83 `channel.startHost(items)`).
- **A second, DORMANT framing** exists in `src/main/java/com/bridge/share/proto/`: `BridgeProtocol.java` (magic `'BSHR'` | version | type byte | 4-byte BE length), `FrameReader.java`, `BridgeSender/BridgeReceiver`. **VERIFIED unused**: `grep -l` for these symbols hits only the `proto/` package itself. It is NOT ClipDrop's protocol either (ClipDrop v0 has no magic/type bytes — just `[4-byte BE length][payload]`). **Do not reuse or extend either; ClipDrop's protocol core is written fresh from PROTOCOL.md.**

### 1.4 UI / device-picker / tap flow / launcher / service — VERIFIED
- **No Compose, no XML layouts.** `src/main/res/` has no `layout/` dir; UI is **programmatic Java Views** + custom views: `ui/fx/GlowView.java`, `ui/fx/ripple/RippleView.java`, `ui/RingProgressView.java`, `ui/RoundedProgressBar.java`, `ui/DraggableSheetLayout.java`, `ui/OverlayCard.kt`, plus Lottie (`build.gradle` L66–67). Dependencies are only appcompat + lottie + Shizuku — **no kotlinx-coroutines, no Compose, no zxing**.
- **Launcher**: `ui/MainActivity.java` (321 lines, manifest L58–65) — a single settings page (Off / Always-on / On-for-10-min receive modes, overlay/island/battery/diag buttons), builds its `LinearLayout` in `onCreate`.
- **Foreground service**: `ui/ReceiveService.java` (760 lines; manifest L120–123 `foregroundServiceType="connectedDevice"`). `static start(Context)` L89 (`startForegroundService`), `onStartCommand` L159+, `startForeground(NOTIF_ID, buildNotification(mode), ...)` L224–227 with refusal fallback (`armOsOnly` L123–128), `onTaskRemoved` restart L266–270.
- **Tap flow**: `ui/NfcLaunchActivity.java` (manifest L71–84, `NDEF_DISCOVERED` on `https://bridgeshare.app`) → transparent activity → glow FX + BLE receive. Accept sheet: `ui/TransferAcceptActivity.java` + `ReceiveBottomSheetActivity.java` (translucent, manifest L104–118). Send: `ui/SendSheetActivity.java` (ACTION_SEND/SEND_MULTIPLE). QS tile: `ui/ReceiveTileService.java` (manifest L137–149).

### 1.5 Radio-helper + boot path — VERIFIED
- **Radio-helper**: `src/main/java/com/bridge/share/radio/BridgeRadioCoordinator.kt` (276 lines) — refcounted singleton; `acquireReceive`/`releaseReceive` from `ReceiveService`, `acquireSend`/`releaseSend` from `EngineSendController`. Routes through `dev/superdrop/radiohelper/client/RadioHelperClient.kt` (bind = SIGNATURE permission `dev.superdrop.radiohelper.permission.BIND_RADIO`, manifest L40–44; **same-signing-key requirement documented in build.gradle L28–42** — standard debug keystore `androiddebugkey`). Shizuku in-app fork via `radio/shizuku/ShizukuRadio.kt` when available. Graceful no-op if helper absent.
- **Boot**: `ui/BootReceiver.java` L10–15 — on `BOOT_COMPLETED`, `if (ReceivePrefs.getMode(ctx) == ALWAYS_ON) ReceiveService.start(ctx)`. `ReceivePrefs.java`: `enum Mode { OFF, ALWAYS_ON, TIMED }`, only ALWAYS_ON survives reboot, TIMED = 10 min.
- **Diagnostics**: `src/main/java/com/bridge/share/diag/DiagLog.java` (338 lines) — **already implements the whole imelog constraint pattern**: bounded queue (`MAX_QUEUE = 4000` L56), background uploader thread with exponential backoff (L246–280), POST with `X-Device`/`X-Engine`/`X-Session` headers (L294–297), **upload bound to a VALIDATED-INTERNET `Network`** (`internetNetwork()` L313–332), crash capture + replay (L96–137), per-process logcat self-capture. **BUT**: `ENDPOINT` L45 is a stale cloudflared quick-tunnel URL, and `DEFAULT_ENABLED = false` L51.

### UNVERIFIED (in the fork target)
- `docs/ENGINE_SPEC.md`, `ReceiveService` L340–760, `EngineSendController`, `IslandA11yService` internals, radio-helper module internals, `diagserver/` — not read this session. Nothing in the plan depends on them beyond the verified call sites above.
- Whether the repo builds green right now (`build/` and a committed `bridge-share-direct-debug.apk` exist at repo root, suggesting yes, but Gradle was NOT run).

### VERIFIED (ClipDrop side)
- `docs/PROTOCOL.md` read in full; `tools/reference_receiver.py` + `tools/test_protocol.py` read in full (constants, sanitizer, test cases below transcribed from them, not invented). `test_protocol.py` was NOT re-run in the agent (caller ran it: PROTOCOL-PASS).
- `ios/SharedCore/Invocation.swift`: invocation URL = `https://<domain>/s?ssid=..&pass=..&host=..&port=..&code=..&name=..&mode=..&n=..&bytes=..`; required keys `ssid,pass,host,port(≠0),code`; `name` defaults `"device"`; `mode` ∈ {`recv`,`send`}, default `recv`; `n`/`bytes` only used for `mode=send` confirm sheet. **In BOTH modes the iPhone is the TCP client** (Invocation.swift header comment).
- `ios/SharedCore/FileSender.swift`: HELLO reply timeout **120 s** (`helloReplyTimeout`), other replies 30 s; per-send stall watchdog 30 s; sender aborts on `ERR:*`.
- **NOT FOUND — the invocation-URL domain.** `aasa/apple-app-site-association` uses placeholder `TEAMID.com.example.clipdrop`. Sonnet must put the domain in ONE constant (`InvocationUrl.LINK_DOMAIN`) with a `TODO(domain)` and must NOT invent one.

---

## 2. Fork strategy: NEW-applicationId FORK (not a 4th engine flavor)

**Decision: copy the repo to `/root/agent-work/projects/clipdrop/android/` (replacing the placeholder README dir), new `applicationId "com.clipdrop.app"`, keep `namespace com.bridge.share`, delete the flavor dimension and hard-code `ENGINE = "HOTSPOT"`.**

Reasoning from the code:
1. The `engine` flavor dimension varies ONLY the link layer (`ConnectionFactory.kt` L16–20). Everything ClipDrop must change — wire protocol (`ShareChannel`/`ShareHttpServer` hard-wired in `BridgeEngine` L63), the BLE/NFC `trigger` stack, and the entire UI — is **shared across flavors**, so a "clipdrop" flavor would need per-flavor source sets duplicating most of the app. That's a fork wearing a flavor costume.
2. Flavors here also carry `applicationIdSuffix` (build.gradle L20–22), so a flavor would ship as `com.bridge.share.directapp.clipdrop` — a second launcher app alongside BridgeShare on the same phone, which the ONE-app rule forbids. ClipDrop is ONE app: one `applicationId`, receive always-on, send behind `ANDROID_SEND_ENABLED`.
3. Keeping `namespace com.bridge.share` means every reused class (`HotspotConnection`, `DiagLog`, `BridgeRadioCoordinator`, `BootReceiver` pattern, `ReceiveService` pattern, `GlowView`) compiles untouched and `BuildConfig` stays at `com.bridge.share.BuildConfig`. New ClipDrop code goes in new packages `com.clipdrop.*` under the same source root.
4. Signing must stay the standard debug keystore (`androiddebugkey`) or the radio-helper bind dies (build.gradle L28–42) — a fork inherits that for free.

Keep (Phase 0): all of `conn/` (dead variants are harmless; `HotspotConnection` is the payload), `diag/`, `radio/`, `radiohelper/client/`, `ui/fx/`, service/boot/tile patterns. The SHAREit `channel/`, `trigger/`, and A2A engine can stay compiled-but-unreferenced initially (lowest-risk fork) and be pruned in Phase 7.

---

## 3. Phased plan

Conventions: all paths relative to the fork root `/root/agent-work/projects/clipdrop/android/`. "JVM" = verifiable on this box; "PHONE" = physical-phone-only, with the exact imelog line specified. Every ClipDrop imelog line starts `CLIPDROP <area>`.

### Phase 0 — Fork bootstrap (JVM)

1. Copy `/root/agent-work/projects/bridge-share-direct/` → `/root/agent-work/projects/clipdrop/android/` **excluding** `build/`, `local.properties`, `bridge-share-direct-debug.apk`, `.gradle` (preserve `gradlew`, `gradle/`, `radio-helper/` untouched — the helper stays a separate already-shipped APK; do not rebuild it).
2. `build.gradle`:
   - `applicationId 'com.clipdrop.app'`; keep `namespace 'com.bridge.share'`; keep minSdk 29 / compileSdk 35 / targetSdk 35, AGP 8.5.2, Kotlin 1.9.24.
   - Delete `flavorDimensions` + `productFlavors` block entirely; add to `defaultConfig`: `buildConfigField "String", "ENGINE", "\"HOTSPOT\""`.
   - Per-buildType: `debug { buildConfigField "boolean", "ANDROID_SEND_ENABLED", "true" }`, `release { buildConfigField "boolean", "ANDROID_SEND_ENABLED", "false" }`.
   - Add deps: `implementation 'com.google.zxing:core:3.5.3'`; `testImplementation 'junit:junit:4.13.2'`; `testImplementation 'org.json:json:20240303'` (the android.jar `org.json` stubs throw in JVM unit tests — required or Phase 1 tests fail).
   - **Compose (only if Phase 6 UI uses it)**: `buildFeatures { compose true }`, `composeOptions { kotlinCompilerExtensionVersion '1.5.14' }`, BOM `androidx.compose:compose-bom:2024.06.00`, `activity-compose:1.9.0`. **UNVERIFIED**: the 1.9.24↔1.5.14 mapping is from memory; acceptance = it compiles; if it errors, the error names the required version.
   - Keep the debug-keystore `signingConfigs` block verbatim (radio-helper signature requirement).
3. `settings.gradle`: rename root project to `clipdrop-android` (read it first; NOT read this session — trivial).
4. `src/main/res/values/strings.xml`: `app_name` → "ClipDrop" (Sonnet locates `app_name` there).
5. `src/main/AndroidManifest.xml`: no permission changes needed (everything required is already declared — §1.5). NFC intent host changes in Phase 4.

**Acceptance (JVM)**: `cd android && ./gradlew assembleDebug` → BUILD SUCCESSFUL; `unzip -p` the APK manifest shows `package="com.clipdrop.app"`. Install on redroid, launcher opens (old MainActivity for now — fine).

### Phase 1 — Pure-Kotlin PROTOCOL v0 receiver core (JVM — the crown jewel)

New package `com.clipdrop.proto` under `src/main/java/com/clipdrop/proto/`. **No Android imports** (enforced by the JVM tests compiling it). No coroutines — the fork has none; house style + reference receiver are blocking threads. Model: one accept thread, one blocking session at a time (mirrors `reference_receiver.py` `listen(1)`).

**File 1 — `ClipDropProtocol.kt`** — the 8 constants (values from `tools/reference_receiver.py` L24–28 + PROTOCOL.md):
```kotlin
object ClipDropProtocol {
    const val MAX_CTRL = 64 * 1024                    // max control-frame length N
    const val MAX_FILE = 4L * 1024 * 1024 * 1024      // 4 GiB per-file size cap
    const val MAX_FILES = 10_000                      // max files per session
    const val MAX_NAME_BYTES = 255                    // sanitized basename cap, UTF-8 BYTES
    const val MAX_MIME = 255                          // max mime string length (chars)
    const val READ_TIMEOUT_MS = 30_000                // per-connection SO_TIMEOUT
    const val CONSENT_TIMEOUT_MS = 110_000L           // < iOS helloReplyTimeout (120 s, FileSender.swift)
    const val HELLO_PREFIX = "HI:"                    // HELLO payload = "HI:<code>"
    const val REPLY_OK = "OK"; const val ERR_BADCODE = "ERR:badcode"
    const val ERR_DECLINED = "ERR:declined"
}
```
**File 2 — `FrameIO.kt`**:
```kotlin
object FrameIO {
    @Throws(IOException::class) fun readExact(inp: InputStream, n: Int): ByteArray  // loop, EOFException on short read
    @Throws(IOException::class) fun readLen(inp: InputStream): Long                 // 4-byte BE UNSIGNED -> 0..0xFFFFFFFF
    @Throws(IOException::class) fun readFrame(inp: InputStream): ByteArray          // len>MAX_CTRL -> ProtocolException; len==0 -> EMPTY (DONE)
    @Throws(IOException::class) fun writeFrame(out: OutputStream, payload: ByteArray) // 4-byte BE + payload + flush
}
class ProtocolException(val errReply: String, message: String) : IOException(message)
```
(Length is *unsigned* 32-bit — read into Long, never Int, so 0xFFFFFFFF doesn't go negative and slip past the cap. `test_protocol.py` doesn't cover this; add a test.)

**File 3 — `NameSanitizer.kt`** — ORDERED algorithm (1:1 with `reference_receiver.py` `sanitize_name`/`fit_deduped_name`/`unique_path` L54–88):
```kotlin
object NameSanitizer {
    fun utf8Truncate(text: String, maxBytes: Int): String
    fun sanitize(rawName: String, fallbackIndex: Int): String
    fun fitDedupedName(stem: String, suffix: String, ext: String): String
    fun uniqueName(exists: (String) -> Boolean, name: String): String   // exists-predicate, so JVM+MediaStore reusable
}
```
`sanitize` order (deviating breaks parity):
1. Drop every char whose `Character.getType(c) == Character.CONTROL` (category Cc — iterate by code point, not Char, so astral chars survive).
2. Replace `'\'` with `'/'`.
3. `trim()`.
4. Basename: `substringAfterLast('/')`.
5. `utf8Truncate(·, 255)`: encode UTF-8, cut at ≤255 bytes, decode with a `CharsetDecoder` on `CodingErrorAction.IGNORE` (drops a split code point — byte-identical to Python `decode("utf-8","ignore")`).
6. If result ∈ {`""`,`"."`,`".."`} → `"file_$fallbackIndex"`.
Dedupe (`uniqueName`): split stem/ext at the LAST `'.'` (mirror `os.path.splitext`: a leading-dot-only name like `.part` has empty stem in Python — replicate); try suffix `""`, `" (1)"`, `" (2)"`…; `fitDedupedName` budgets bytes exactly as Python: suffix first, then ext truncated into remaining budget, then stem into what's left.

**File 4 — `Meta.kt`**:
```kotlin
data class Meta(val name: String, val mime: String?, val size: Long, val index: Int, val count: Int)
object MetaParser {
    /** Throws ProtocolException("ERR:badmeta", ...). */
    fun parse(payload: ByteArray, filesReceived: Int, expectedCount: Int?): Meta
}
```
Enforcement (each a `test_protocol.py`-mirrored case): JSON object with `v == 0` (strict int, not bool); `size` int-not-bool, `0 ≤ size ≤ MAX_FILE`; `count` int-not-bool, `0 < count ≤ MAX_FILES`, equal to `expectedCount` when non-null; `index` int-not-bool, `== filesReceived`, `0 ≤ index < count`; `name` must be a JSON *string* (reject arrays/numbers — never coerce); `mime` absent or string with `length ≤ MAX_MIME`. org.json note: check `is Boolean` explicitly BEFORE `is Number`, and reject `Double` (a JSON `1.5` must fail).

**File 5 — `FileSink.kt`** (the seam that lets Phase 1 use plain files and Phase 3 swap in MediaStore):
```kotlin
interface FileSink {
    interface PendingFile { val out: OutputStream; fun commit(): String /* final display name */; fun abort() }
    fun begin(sanitizedName: String, mime: String?, sizeHint: Long): PendingFile
}
class DirectoryFileSink(private val dir: File) : FileSink   // ".clipdrop_*.part" temp + Files.move ATOMIC_MOVE on commit; delete on abort
```

**File 6 — `ConsentGate.kt`**:
```kotlin
interface ConsentGate { fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean } // BLOCKING on session thread
class AutoAcceptGate : ConsentGate            // tests only
class LatchConsentGate : ConsentGate { fun accept(); fun decline() }  // CountDownLatch + volatile decision
```

**File 7 — `ClipDropSession.kt`** — the normative receiver algorithm (PROTOCOL.md L85–105) verbatim:
```kotlin
class ClipDropSession(
    private val expectedCode: String,
    private val sink: FileSink,
    private val consent: ConsentGate,
    private val events: Events,
) {
    interface Events {  // all ON THE SESSION THREAD; UI must post itself
        fun onHello(remote: String)
        fun onFileStart(meta: Meta); fun onFileProgress(meta: Meta, done: Long)
        fun onFileDone(meta: Meta, finalName: String)
        fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?)
    }
    /** @return true iff HELLO was rejected (badcode) — mirrors reference handle(). */
    fun handle(inp: InputStream, out: OutputStream, remote: String): Boolean
}
```
`handle`: read HELLO frame (cap enforced BEFORE code check); **constant-time compare** `MessageDigest.isEqual(hello, "HI:$expectedCode".toByteArray())`; bad → `ERR:badcode`, return true (connection-only reject). Then `consent.awaitConsent(...)`; declined/timeout → `ERR:declined`, return false. Then `OK`. Loop: `readLen`; 0 → verify `filesReceived == expectedCount` (null = zero-file session = OK) → reply `OK`; else parse META, sanitize, `sink.begin(...)`, stream exactly `size` bytes in ≤64 KiB chunks (`onFileProgress` per chunk), `commit()` only after all bytes; any exception → `abort()` + `ERR:<ExceptionSimpleName>` + `onSessionResult(false,...)`. Never buffer a file in RAM.

**File 8 — `ClipDropServer.kt`**:
```kotlin
class ClipDropServer(private val port: Int /*0=ephemeral*/, private val sessionFactory: () -> ClipDropSession) {
    fun start(bindAddr: InetAddress? = null): Int   // ServerSocket(reuseAddr), Thread("clipdrop-accept"); returns bound port
    fun stop()                                       // close ServerSocket -> accept loop exits
}
```
Accept loop: `soTimeout = READ_TIMEOUT_MS`, `tcpNoDelay = true`, run `session.handle(...)`, close socket, loop — **the listener survives badcode/ERR sessions** (retry test depends on this).

**Acceptance gate (JVM), Phase 1** — `ProtocolSessionTest.kt` + `NameSanitizerTest.kt` mirroring `tools/test_protocol.py` case-for-case:
1. happy: 3 files (200 KB, 3 MB, 0-byte) → sha256 sent==saved, order preserved;
2. wrong code → `ERR:badcode`, zero file bytes read;
3. zero-file session → `OK`;
4. first META `index=1` → `ERR:*`;
5. META missing index/count → `ERR:*`;
6. 5 bad codes then good code on the SAME server → succeeds (listener up);
7. `"é".repeat(300)` name → saved ≤255 UTF-8 bytes, decodable, content intact;
8. two duplicate 300-é names → both saved, both ≤255 bytes, contents `a`/`b`;
plus: N=0xFFFFFFFF rejected without allocation; consent-decline → `ERR:declined`; bool `size:true` rejected; non-string `name` rejected; abort mid-file leaves no non-`.part` file.
Then the **interop gate** — `@Test fun pythonMimicSenderInterop`: start `ClipDropServer` on an ephemeral localhost port with `AutoAcceptGate`, run `ProcessBuilder("python3","/root/agent-work/projects/clipdrop/tools/mimic_sender.py","--host","127.0.0.1","--port",port,"--code","428913","--files",f1,f2,f0)`, assert stdout==`OK` + sha256 match. Guard `assumeTrue(File("/usr/bin/python3").exists())`.
Command: `./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.*'` → green. **100 % verifiable on this box.**

### Phase 2 — Host controller: hotspot + server + invocation URL + QR (JVM partial / PHONE)
- `com/clipdrop/host/ClipDropHostController.kt`: `sealed class State { Idle; Starting; Armed(invocationUrl, ssid, code, hostIp, port); Failed(reason) }`; `fun start(mode, listener)`; `fun stop()`; `companion { const PORT = 9999; fun newCode() = "%06d".format(SecureRandom().nextInt(1_000_000)) }`. Internally reuse `HotspotConnection(ctx).startHost("clipdrop", listener)` DIRECTLY (not via ConnectionFactory/BridgeEngine — ignore `desc.port`/ShareHttpServer coupling, use our own `PORT`); on `onCredsReady(desc)` → code, start `ClipDropServer(PORT)` on all interfaces, build URL from `desc.ssid/psk/hostIp`, emit `Armed`.
- `com/clipdrop/host/InvocationUrl.kt`: `const LINK_DOMAIN = "example.invalid" // TODO(domain): NOT FOUND, AASA is placeholder`; `fun build(...) = "https://$LINK_DOMAIN/s?ssid=..&pass=..&host=..&port=..&code=..&name=..&mode=.."` (+`&n=&bytes=` iff `mode=="send"`); `URLEncoder.encode(v,"UTF-8")` each value.
- `com/clipdrop/host/QrEncoder.kt`: `fun encode(text, sizePx): Bitmap` via zxing `QRCodeWriter` (EC level M).
- `com/clipdrop/host/ClipDropService.kt`: modeled line-for-line on `ReceiveService`'s foreground pattern (static start/stop, notif channel, `startForeground` with try/catch refusal fallback, `onTaskRemoved` restart, `BridgeRadioCoordinator.acquireReceive` on success / `releaseReceive` on teardown — Wi-Fi must be ON for LOHS). Owns one `ClipDropHostController`. Manifest: `<service android:name="com.clipdrop.host.ClipDropService" android:exported="false" android:foregroundServiceType="connectedDevice"/>`.
- Runtime perms: `ACCESS_FINE_LOCATION` (+`NEARBY_WIFI_DEVICES` 33+, `POST_NOTIFICATIONS`) MUST be granted before `startLocalOnlyHotspot` or `SecurityException` (ANDROID_PLAN C-A). MainActivity has a `requestNeededPermissions()` (~L75, body UNVERIFIED — Sonnet reads it).

imelog: `CLIPDROP hotspot: startLocalOnlyHotspot requested (fineLoc=%b nearby=%b sdk=%d)` / `CLIPDROP hotspot: UP ssid=%s pskLen=%d ip=%s` / `CLIPDROP hotspot: FAILED reason=%s` / `CLIPDROP server: listening 0.0.0.0:%d code=%s` / `CLIPDROP url: %s` (debug only — contains the PSK).

**Acceptance**: JVM — unit tests for `InvocationUrl.build` (round-trip parse with `java.net.URI`, assert every key survives percent-encoding of an SSID with spaces/`&`/emoji; `mode=recv` default; n/bytes presence rules match Invocation.swift L35–45) + `newCode()` (always 6 digits, zero-padded). Redroid — app arms, hotspot FAILS (no radio) → verify the `FAILED` failure-state UI; verify server+QR via a debug "fake hotspot" flag (config ssid/psk) so redroid shows a QR and receives from `mimic_sender.py` over `adb forward tcp:9999 tcp:9999`. PHONE — one run reads back `curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-android` for `hotspot: UP` with real SSID/ip.

### Phase 3 — Consent gate UI + progress + MediaStore save (redroid partial / PHONE)
- `com/clipdrop/ui/ConsentActivity.kt` — translucent activity (manifest copied from `TransferAcceptActivity`: exported=false, excludeFromRecents, taskAffinity="", singleTop, `Theme.Translucent.NoTitleBar`). Launched by `ClipDropService` on `Events.onHello` (session thread → `startActivity` + high-priority notification fallback). Accept → `LatchConsentGate.accept()`; Decline/timeout → `.decline()`. Keep it **View-based** for receive; any animation here uses `ValueAnimator` + `PathInterpolator(0.34f,1.56f,0.64f,1f)` — no physics.
- `com/clipdrop/storage/MediaStoreSink.kt` implements `FileSink`: Images/Video/Audio by mime prefix else Downloads; insert with `DISPLAY_NAME=sanitizedName`, `RELATIVE_PATH="Download/ClipDrop"`, **`IS_PENDING=1`**; `commit()` clears IS_PENDING (MediaStore equivalent of temp-then-rename — per-file atomicity); `abort()` deletes the row. Dedupe via `NameSanitizer.uniqueName(exists = { queryDisplayNameExists(...) }, ...)`.
- `com/clipdrop/ui/ReceiveProgressUi.kt` — reuse `RoundedProgressBar`/`RingProgressView`; O+ Connect pixel-cloning is a later pass (read `clipdrop/docs/UI_BUILD_PLAN.md`/`UX_SOURCE.md` first — NOT read this session).

imelog: `CLIPDROP consent: shown sender=%s` / `CLIPDROP consent: %s after %dms` / `CLIPDROP save: begin name=%s mime=%s size=%d collection=%s` / `CLIPDROP save: committed uri=%s finalName=%s` / `CLIPDROP session: result ok=%b files=%d err=%s`.

**Acceptance**: Redroid — full loop WITHOUT hotspot (fake-hotspot debug + `adb forward` + `mimic_sender.py`): (a) consent sheet appears and HELLO reply is genuinely withheld until Accept (sender blocks, visible in mimic timing), (b) Decline → sender prints `ERR:declined`, (c) Accept → files in `content://media` (`adb shell content query --uri content://media/external/downloads`). PHONE — only the LOHS+iPhone leg remains.

### Phase 4 — Boot + QS tile + NFC invocation tag (PHONE mostly)
- New `com/clipdrop/host/ClipDropBootReceiver.kt`: on BOOT_COMPLETED, if `ClipDropPrefs.mode == ALWAYS_ON` → `ClipDropService.start(ctx)`; `acquireReceive` first; imelog `CLIPDROP boot: rearm mode=%s hotspotResult=%s`. Retarget the existing manifest receiver (L129–135).
- QS tile: retarget `ReceiveTileService` → toggle ClipDropService (label "ClipDrop").
- NFC: iPhone-facing tag = NDEF **URI record of the invocation URL**. Route (a): HCE Type-4 NDEF via existing `CredsHceService` + `res/xml/apduservice.xml`, rewritten to serve a standard NDEF tag app (D2 AID `D2760000850101`). **UNVERIFIED whether an iPhone background-reads an Android HCE NDEF tag — known-flaky.** Route (b): QR only. Build (a) behind a debug toggle, PHONE-verify one tap. imelog `CLIPDROP nfc-hce: SELECT AID=%s` / `CLIPDROP nfc-hce: NDEF READ served %d bytes` — READ line present = route works; only SELECT = ship QR-only.

### Phase 5 — Diagnostics retarget (JVM + PHONE smoke)
Edit `com/bridge/share/diag/DiagLog.java` two lines only: L45 `ENDPOINT = "https://204-168-163-118.sslip.io/imelog/clipdrop-android"`; L51 `DEFAULT_ENABLED = BuildConfig.DEBUG` (debug on; release keeps the user toggle — always-on ANR'd real phones per the L49–51 comment). Everything else already satisfies the constraint — **no new code**. Acceptance: run on redroid 30 s, `curl -s .../imelog/clipdrop-android | tail` shows the start banner. (UNVERIFIED collector subpath semantics — one curl test first; if 404, fall back to `/imelog/` + `X-App: clipdrop-android`.)

### Phase 6 — Flag-gated Android-SEND (mode=send) + floating-image/edge-glow/flick-up (JVM partial / PHONE)
- `com/clipdrop/send/SendAvailability.kt` — THE single gate (mirrors tracker-app AppleAvailability; C-F): `val isEnabled get() = BuildConfig.ANDROID_SEND_ENABLED`; `fun gateClick(ctx, onEnabled)`; `fun applyDisabledLook(view)`. Every send entry point calls ONLY this — never inline BuildConfig.
- `com/clipdrop/send/ClipDropSendSession.kt` — Android still **listens**; the iPhone dials in and sends HELLO (iPhone is always TCP client). After code check + send-direction consent, Android writes META+raw bytes per file, DONE, reads reply. **NOT FOUND — the exact mode=send reply choreography: Sonnet MUST read `ios/SharedCore/ReceiveCoordinator.swift` + `ReceiveByteSource.swift` before writing this class**, and add matching cases to JVM tests via a Kotlin iPhone-receiver double. URL gains `mode=send&n=<count>&bytes=<total>`.
- Gesture UI (Compose — where the animation constraint bites): `FloatingSendScreen.kt` + `EdgeGlow.kt` + `Motion.kt`:
```kotlin
object Motion {
    val Overshoot = CubicBezierEasing(0.34f, 1.56f, 0.64f, 1f)   // y1>1 overshoot, NO spring()
    val FloatUp = tween<Float>(450, easing = Overshoot)
    val Settle  = tween<Float>(250, easing = FastOutSlowInEasing)
    val Flick   = tween<Float>(300, easing = CubicBezierEasing(0.3f, 0f, 0.8f, 0.15f))
}
```
  Rule: every animated value uses `Animatable.animateTo(target, tween(...))` or `animateFloatAsState(..., animationSpec = tween(...))` — never omit `animationSpec` (default is physics), never `spring()`, never `animate*AsState` defaults. Flick: `detectVerticalDragGestures` + manual `VelocityTracker`, `FLICK_MIN_VELOCITY_PX_S = 2500f`, then a tween-driven exit (not fling physics). Durations read via the house live-config (`cfg.int("floatMs",450)` etc.). View-based `GlowView.java` is a look reference (params UNVERIFIED — read before cloning).

**Acceptance**: JVM — send-session tests against a Kotlin iPhone-receiver double + `SendAvailability` gate test (release variant sees `isEnabled==false`). Redroid — gesture renders + completes over adb-forwarded TCP with a python receiver (only if mode=send choreography matches `reference_receiver.py` — verify vs Swift first). PHONE+iPhone — flagship one-run.

### Phase 7 — Prune + O+ Connect UI polish
Delete now-unreferenced `channel/`, `trigger/`, `EngineSendController`/`EngineReceiveController`, A2A pieces of `ReceiveService`; run the UI-clone pass from `clipdrop/docs/UI_BUILD_PLAN.md`/`UX_SOURCE.md` (unread — do not start without reading). Acceptance: `assembleDebug` green, Phase 1 tests still green, apk size drops.

---

## 4. RISK / UNKNOWN register

### (a) Resolved by reading now
| # | Question | Resolution |
|---|---|---|
| 1 | Is the hotspot flavor a stub? | NO — real `startLocalOnlyHotspot`, `HotspotConnection.java` L87. |
| 2 | Reuse BridgeShare's wire code? | NO — live wire is SHAREit HTTP (`ShareHttpServer` :2999); `proto/BSHR` is dead; ClipDrop core is fresh. |
| 3 | New permissions? | NO — manifest already has every required one incl. FGS_CONNECTED_DEVICE, RECEIVE_BOOT_COMPLETED, NEARBY_WIFI_DEVICES. |
| 4 | Diagnostics infra? | `DiagLog.java` already implements imelog; only ENDPOINT (L45) + default-on-debug change. |
| 5 | Coroutines? | Repo has none; core uses blocking threads (matches reference receiver). |
| 6 | Signing? | Keep `androiddebugkey` or radio-helper bind fails (build.gradle L28–42). |
| 7 | TCP client in mode=send? | iPhone, always (Invocation.swift) — Android "send" is still server-side. |

### (b) Physical-phone-only — with the imelog line that closes each in ONE run
| # | Unknown | Closing imelog line |
|---|---|---|
| P1 | LOHS starts on the owner's ROM; SSID/PSK/IP; gateway really 192.168.43.1 | `CLIPDROP hotspot: UP ssid=%s pskLen=%d ip=%s` |
| P2 | iPhone App Clip joins the LOHS + TCP-dials in | `CLIPDROP server: accepted remote=%s` then `CLIPDROP session: HELLO ok remote=%s` |
| P3 | Consent-deferred HELLO reply survives real latency (iOS 120 s) | `CLIPDROP consent: accepted after %dms` (< 110000) |
| P4 | Throughput/stalls over LOHS (iOS 30 s per-send watchdog) | `CLIPDROP session: file %d/%d done bytes=%d ms=%d MBps=%.1f` |
| P5 | MediaStore save visible in real gallery | `CLIPDROP save: committed uri=%s` |
| P6 | Boot re-arm re-hosts (Wi-Fi state at boot) | `CLIPDROP boot: rearm mode=%s hotspotResult=%s` |
| P7 | iPhone reads Android HCE NDEF tag | `CLIPDROP nfc-hce: NDEF READ served %d bytes` (absence w/ SELECT present = route dead → QR-only) |
| P8 | FGS + Doze keep server alive screen-off | `CLIPDROP alive: uptime=%ds screenOff=%b` (1/min heartbeat while armed) |
| P9 | Radio-helper present/binds on the owner's phone | `CLIPDROP radio: helper connect=%b shizuku=%b` |

Also UNVERIFIED (resolves at first `gradlew` run here): Compose compiler 1.5.14↔Kotlin 1.9.24 pairing; org.json test dependency; imelog subpath behavior (one curl).

---

## 5. What to build FIRST (one day)
1. **Phase 0 fork + `assembleDebug` green** (~1 h — mechanical).
2. **All of Phase 1** (`com.clipdrop.proto`: 8 files) + the JUnit suite mirroring `test_protocol.py` + the `mimic_sender.py` interop test. Day-end gate: `./gradlew testDebugUnitTest` green including python interop. This is the frozen contract, 100 % provable on this box, and every later phase plugs into the `FileSink`/`ConsentGate` seams designed today.
3. If time: Phase 5's two-line DiagLog retarget + one redroid run + one `curl` of imelog — so the very first physical session already self-reports.

---

### Critical files for implementation
- `bridge-share-direct/src/main/java/com/bridge/share/conn/HotspotConnection.java` (reused LOHS host; startHost L78–141)
- `bridge-share-direct/src/main/java/com/bridge/share/conn/Connection.java` (engine seam contract)
- `clipdrop/docs/PROTOCOL.md` (frozen wire contract; `tools/reference_receiver.py` + `tools/test_protocol.py` = executable spec)
- `bridge-share-direct/src/main/java/com/bridge/share/diag/DiagLog.java` (imelog pipeline; change L45 + L51 only)
- `bridge-share-direct/src/main/java/com/bridge/share/ui/ReceiveService.java` (FGS/boot/radio-acquire pattern for ClipDropService)
- `clipdrop/ios/SharedCore/Invocation.swift` (invocation-URL generation contract)

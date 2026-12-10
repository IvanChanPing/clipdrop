// ClipDropService.kt — ClipDrop Android receive foreground service (Phase 2)
//
// WHAT: the foreground service that runs both ClipDrop transfer directions. ACTION_START hosts the
// iPhone-to-Android receiver; ACTION_SEND_FILES resolves shared URIs off-main and hosts an Android offer.
// Both drive `ClipDropHostController` (LocalOnlyHotspot + direct/reverse listeners). Receive consent is
// surfaced as a heads-up notification with **Accept**/**Decline** actions (ACTION_ACCEPT/DECLINE) —
// so the normative PROTOCOL.md consent step is honoured with NO extra activity. WHY: `ClipDropServer`/
// `ClipDropHostController` is a plain object with no Android lifecycle; a foreground service is the
// documented way to keep the hotspot + accept loop alive while the screen is on. HOW INVOKED:
// `ClipDropService.start(context, deviceName)` (a Receive UI action / QS tile will call this);
// stop via `ClipDropService.stop(context)`. Once the controller reports ready, this service publishes
// the dynamic URL to SharedNdefHceService. An authenticated sender retires that one-shot URL at the
// consent boundary; the result stays visible for 10 seconds before an unchanged session stops.
// STATUS: source/static checked; the hotspot bring-up, reverse TCP accept, and MediaStore write are
// device-only — UNVERIFIED here. Secret-bearing invocation URLs are never written to logs.
// TAP-TO-RECEIVE (piece 3, 2026-12-09, DESIGN_FLOWS.md "Android side"): with "Receive from iPhone" ON
// (setReceiveByDefault / QS tile / app button; BootReceiver re-arms after reboot) the service stays as one
// quiet foreground service. ACTION_ARM mints ArmedCredentials (DIRECT- name, passphrase, code, ports, sid)
// and publishes their URL in the NFC tag with NO radio on. The iPhone reading the tag (SharedNdefHceService
// TapListener) starts the Wi-Fi Direct group + listeners (ClipDropHostController.startArmed); every session
// end re-arms with fresh values. All steps log to ClipLog (box collector imelog/clipdrop-android).
// 2026-12-09 (user): "Wi-Fi for iPhone transfers" setting — start the Wi-Fi Direct network on the tap (default)
// or keep it on all the time while receiving is on (networkAlways / setNetworkAlways; ACTION_REARM applies a
// change, after a running transfer if one is in progress). The consent step now uses the receive screens we
// already built (user rule: never a new one): ClipDropReceiveController drives Bridge Share's floating card
// (OverlayReceiver, needs "Display over other apps") or, without that permission, a heads-up notification
// whose tap opens ReceiveBottomSheetActivity (a service may not start an activity from the background). The
// card's stop button really cancels (the servers' stop() closes the live socket); callbacks from a stopped
// controller are ignored (controller !== owner).
// 2026-12-09 (user): Wi-Fi Aware is the MAIN path, Wi-Fi Direct the fallback. armNow marks the credentials aware
// when ClipAwareSupport.isSupported (tag carries aw=1); the host controller then publishes over Wi-Fi Aware next to
// the Wi-Fi Direct group, and the first-time pairing code is shown as a heads-up ("Pair with iPhone").
package com.clipdrop.host

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.service.quicksettings.TileService
import android.util.Log
import android.net.Uri
import android.provider.OpenableColumns
import com.bridge.share.trigger.SharedNdefHceService
import com.bridge.share.ui.IncomingTransfer
import com.bridge.share.ui.OverlayReceiver
import com.bridge.share.ui.ReceiveBottomSheetActivity
import com.bridge.share.ui.ReceiveUi
import com.clipdrop.proto.LatchConsentGate
import java.util.concurrent.atomic.AtomicLong
import com.clipdrop.proto.OutgoingFile

class ClipDropService : Service() {

    private var controller: ClipDropHostController? = null
    private var pendingGate: LatchConsentGate? = null
    private val main = Handler(Looper.getMainLooper())
    private var released = false
    /** Tap-to-receive credentials currently inside the NFC tag; null when not armed. */
    private var armed: ArmedCredentials? = null
    private val sessionGeneration = AtomicLong(0L)
    /** The receive card/sheet for the current consent request (Bridge Share's existing receive UI). */
    private var prompt: ClipDropReceiveController? = null
    /** From the consent request until the session ends (a Wi-Fi setting change waits for it). */
    private var inTransfer = false
    /** All-the-time Wi-Fi: failures in a row; at MAX_NETWORK_FAILURES the next round waits for a tap instead. */
    private var networkFailures = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_STOP && intent?.action != ACTION_DISARM) {
            active = true
            if (intent?.action == ACTION_START || intent?.action == ACTION_SEND_FILES) {
                sessionGeneration.incrementAndGet()
            }
            requestTileRefresh(this)
        }
        when (intent?.action) {
            ACTION_STOP, ACTION_DISARM -> { teardown(); return START_NOT_STICKY }
            ACTION_ARM -> { networkFailures = 0; armNow(); return START_STICKY }
            ACTION_REARM -> { rearmForSettingChange(); return START_STICKY }
            // QR start (2026-12-09): the main screen is showing the armed link as a QR code. Scanning a QR can't tell
            // this phone anything, so showing it counts as the tap: start the network now (DESIGN_FLOWS "Tap or QR").
            ACTION_SHOW_QR -> { ClipLog.log("qr", "QR shown -> start network like a tap"); onTap(); return START_STICKY }
            ACTION_ACCEPT -> {
                prompt?.accept() ?: run { pendingGate?.accept(); pendingGate = null; updateStatus("Receiving…") }
                return START_STICKY
            }
            ACTION_DECLINE -> {
                prompt?.decline() ?: run { pendingGate?.decline(); pendingGate = null; updateStatus("Declined") }
                return START_STICKY
            }
            ACTION_SEND_FILES -> startSending(
                intent.getStringExtra(EXTRA_NAME) ?: (Build.MODEL ?: "Android"),
                intent.getParcelableArrayListExtra(EXTRA_URIS) ?: arrayListOf(),
            )
            else -> if (intent == null && receiveByDefault(this)) armNow()   // sticky restart while armed
                else startReceiving(intent?.getStringExtra(EXTRA_NAME) ?: (Build.MODEL ?: "Android"))
        }
        return START_STICKY
    }

    /** Resolve shared content metadata off-main, then host one visible Android-to-iPhone offer. */
    private fun startSending(deviceName: String, uris: List<Uri>) {
        if (controller != null) return
        ensureChannel()
        startInForeground(buildStatus("Preparing ${uris.size} file(s)…"))
        Thread({
            try {
                val files = uris.map(::outgoingFile)
                main.post { startSendController(deviceName, files) }
            } catch (t: Throwable) {
                main.post {
                    updateStatus("Unable to share: ${t.message ?: "invalid file"}")
                    settleThenTeardown()
                }
            }
        }, "clipdrop-offer-metadata").start()
    }

    private fun outgoingFile(uri: Uri): OutgoingFile {
        var name = uri.lastPathSegment ?: "file"
        var size = -1L
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                c.getColumnIndex(OpenableColumns.DISPLAY_NAME).takeIf { it >= 0 }?.let { name = c.getString(it) ?: name }
                c.getColumnIndex(OpenableColumns.SIZE).takeIf { it >= 0 && !c.isNull(it) }?.let { size = c.getLong(it) }
            }
        }
        require(size in 0..com.clipdrop.proto.ClipDropProtocol.MAX_FILE) { "file size unavailable or unsupported" }
        return OutgoingFile(name, contentResolver.getType(uri), size) {
            contentResolver.openInputStream(uri) ?: throw java.io.FileNotFoundException(uri.toString())
        }
    }

    private fun startSendController(deviceName: String, files: List<OutgoingFile>) {
        if (controller != null) return
        val c = ClipDropHostController(this)
        controller = c
        c.startSending(deviceName, files, object : ClipDropHostController.Listener {
            override fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {
                SharedNdefHceService.publishClipDrop(this@ClipDropService, invocationUrl)
                updateStatus("Ready — tap iPhone to receive ${files.size} file(s)")
            }
            override fun onSendProgress(name: String, sent: Long, total: Long) {
                val pct = if (total > 0) (sent * 100 / total) else 100
                updateStatus("Sending $name — $pct%")
            }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                main.post {
                    val completedGeneration = sessionGeneration.incrementAndGet()
                    SharedNdefHceService.clearClipDrop(this@ClipDropService)
                    updateStatus(if (ok) "Sent $filesSaved file(s)" else "Failed: ${error ?: "error"}")
                    settleThenTeardown(completedGeneration)
                }
            }
            override fun onError(message: String) { main.post { updateStatus("Error: $message"); settleThenTeardown() } }
            override fun onLog(line: String) { Log.d(TAG, line) }
        })
    }

    /** Central terminal gate: keep the result visible, then re-confirm the unchanged generation and
     * active controller before ending the session (re-arm or stop, see [finishSession]). A new session
     * invalidates the decision. */
    private fun settleThenTeardown(observedGeneration: Long = sessionGeneration.incrementAndGet()) {
        main.postDelayed({
            if (active && sessionGeneration.get() == observedGeneration) finishSession()
        }, RESULT_VISIBLE_MS)
    }

    /** End of any session: with "Receive from iPhone" on, drop the network/listeners and re-arm with fresh
     * credentials (the service stays); otherwise stop the service as before. */
    private fun finishSession() {
        if (!receiveByDefault(this)) { teardown(); return }
        try { controller?.stop() } catch (_: Exception) {}
        controller = null
        pendingGate = null
        endPrompt()
        getSystemService(NotificationManager::class.java).cancel(CONSENT_NOTIF_ID)
        getSystemService(NotificationManager::class.java).cancel(AWARE_PIN_NOTIF_ID)
        ClipLog.log("session", "ended -> re-arm")
        armNow()
    }

    /** Purpose: publish a fresh validated session with no radio on, sharing exact bytes with the QR.
     * Invocation: receive-by-default arming/re-arming.
     * Contract: validate before publishing or retaining credentials; a field-only error remains visible
     * in the existing status notification and auto-uploaded ClipLog. Never publish an invalid fallback.
     * Verification: builder/armed URL JVM tests; notification interaction requires Android UI. */
    private fun armNow() {
        ClipLog.init(this)
        ensureChannel()
        try {
            startInForeground(buildStatus(READY_TEXT))
        } catch (t: RuntimeException) {
            // A START_STICKY restart is not on the documented background-start exemption list, so Android
            // may refuse; log it instead of crashing (the tag still works while the process lives).
            ClipLog.log("arm", "startForeground refused: ${t.javaClass.simpleName} ${t.message}")
        }
        if (controller != null) { ClipLog.log("arm", "busy (session running), not re-arming"); return }
        val creds = ArmedCredentials.mint(Build.MODEL ?: "Android", aware = ClipAwareSupport.isSupported(this))
        val url = try { creds.invocationUrl() } catch (e: IllegalArgumentException) {
            armed = null
            armedUrl = null
            SharedNdefHceService.clearClipDrop(this)
            updateStatus("Unable to publish App Clip link: ${e.message}")
            ClipLog.log("arm", "URL validation rejected: ${e.message}")
            return
        }
        armed = creds
        armedUrl = url
        SharedNdefHceService.setTapListener { main.post { onTap() } }
        SharedNdefHceService.publishClipDrop(this, url)
        val always = networkAlways(this)
        ClipLog.log("arm", "armed $creds wifi=${if (always) "all-the-time" else "on-tap"} wifiPermission=${hasWifiPermission()} wifiAware=[${ClipAwareSupport.supportSummary(this)}]")
        if (!always) return
        if (networkFailures >= MAX_NETWORK_FAILURES) {
            ClipLog.log("arm", "Wi-Fi failed $networkFailures times in a row -> this round starts it on the tap instead")
            return
        }
        startNetwork(creds, "all-the-time", withTimeout = false)
    }

    /** The iPhone read the tag: start the Wi-Fi Direct group + listeners for the published credentials. */
    private fun onTap() {
        val creds = armed ?: run { ClipLog.log("tap", "ignored: not armed"); return }
        if (controller != null) {
            ClipLog.log("tap", if (networkAlways(this)) "Wi-Fi already on (all-the-time)" else "ignored: a session is already running")
            return
        }
        if (!hasWifiPermission()) {
            ClipLog.log("tap", "blocked: nearby-devices/location permission missing")
            updateStatus("Open ClipDrop and allow Nearby devices to receive from iPhone")
            return
        }
        updateStatus("iPhone tapped — starting Wi-Fi…")
        startNetwork(creds, "tap", withTimeout = true)
    }

    /** Bring up the Wi-Fi Direct group + listeners for the credentials already in the tag: on the tap, or at
     * arm time in all-the-time mode. Only the tap path has the 2-minute "no iPhone joined" timeout. */
    private fun startNetwork(creds: ArmedCredentials, reason: String, withTimeout: Boolean) {
        if (!hasWifiPermission()) { ClipLog.log("net", "$reason: blocked, nearby-devices/location permission missing"); return }
        ClipLog.log("net", "$reason: start network sid=${creds.sessionId}")
        val generation = sessionGeneration.incrementAndGet()
        val c = ClipDropHostController(this)
        controller = c
        c.startArmed(creds, receiveListener(armedFlow = true, owner = c))
        if (!withTimeout) return
        main.postDelayed({
            if (controller === c && pendingGate == null && !inTransfer && sessionGeneration.get() == generation) {
                ClipLog.log("tap", "timeout: no iPhone connected within ${CONNECT_TIMEOUT_MS / 1000}s")
                updateStatus("No iPhone connected")
                finishSession()
            }
        }, CONNECT_TIMEOUT_MS)
    }

    private fun hasWifiPermission(): Boolean = checkSelfPermission(
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) android.Manifest.permission.NEARBY_WIFI_DEVICES
        else android.Manifest.permission.ACCESS_FINE_LOCATION
    ) == android.content.pm.PackageManager.PERMISSION_GRANTED

    private fun startReceiving(deviceName: String) {
        if (controller != null) return
        ensureChannel()
        startInForeground(buildStatus("Starting…"))
        val c = ClipDropHostController(this)
        controller = c
        c.start(deviceName, receiveListener(armedFlow = false, owner = c))
    }

    /** iPhone-to-Android receive callbacks, shared by the classic hotspot flow and tap-to-receive. [owner] is the
     * controller these belong to: once it is no longer `controller` (canceled / replaced) its callbacks are ignored. */
    private fun receiveListener(armedFlow: Boolean, owner: ClipDropHostController) = object : ClipDropHostController.Listener {
            override fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {
                if (controller !== owner) return
                if (armedFlow) {
                    networkFailures = 0
                    ClipLog.log("net", "network + listeners ready ssid=$ssid port=$port")
                    updateStatus(if (networkAlways(this@ClipDropService)) READY_ALWAYS_TEXT else "Waiting for the iPhone to join $ssid…")
                    return
                }
                SharedNdefHceService.publishClipDrop(this@ClipDropService, invocationUrl)
                Log.i(TAG, "invocation ready length=${invocationUrl.length}")
                updateStatus("Ready — tap iPhone to send (code $code)")
            }
            override fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {
                ClipLog.log("consent", "sender connected, asking the user")
                main.post {
                    if (controller !== owner) { ClipLog.log("consent", "stale session -> declined"); gate.decline(); return@post }
                    sessionGeneration.incrementAndGet()
                    pendingGate = gate
                    SharedNdefHceService.clearClipDrop(this@ClipDropService)
                    showPrompt(gate)
                }
            }
            override fun onReceiveProgress(percent: Int) {
                main.post {
                    if (controller !== owner) return@post
                    prompt?.postProgress(percent)
                    updateStatus("Receiving — $percent%")
                }
            }
            override fun onAwarePin(pin: String) {
                main.post {
                    if (controller !== owner) return@post
                    ClipLog.log("aware", "pairing code shown on the phone")
                    notifyAwarePin(pin)
                }
            }
            override fun onFileDone(finalName: String) { updateStatus("Saved $finalName") }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                ClipLog.log("result", "ok=$ok files=$filesSaved error=$error")
                main.post {
                    if (controller !== owner) { ClipLog.log("result", "stale session result ignored"); return@post }
                    if (ok) prompt?.postComplete(filesSaved) else prompt?.postCanceled()
                    val completedGeneration = sessionGeneration.get()
                    updateStatus(when {
                        ok -> "Done — $filesSaved file(s)"
                        error == "timeout" -> "No answer — the request expired"
                        else -> "Failed: ${error ?: "error"}"
                    })
                    settleThenTeardown(completedGeneration)
                }
            }
            override fun onError(message: String) {
                ClipLog.log("error", message)
                main.post {
                    if (controller !== owner) return@post
                    if (armedFlow && !inTransfer) networkFailures++
                    prompt?.postCanceled()
                    updateStatus("Error: $message")
                    settleThenTeardown()
                }
            }
            override fun onLog(line: String) { Log.d(TAG, line); ClipLog.log("host", line) }
        }

    /** Consent: show the receive screens we already built (Bridge Share's) — never a new one. With "Display over
     * other apps" the floating card; otherwise a heads-up notification whose tap opens the bottom sheet (Android
     * blocks a service from starting an activity in the background; a notification tap is allowed). */
    private fun showPrompt(gate: LatchConsentGate) {
        endPrompt()
        val rc = ClipDropReceiveController(gate, promptEvents)
        prompt = rc
        inTransfer = true
        rc.postIncoming(IncomingTransfer(ClipDropReceiveController.PEER, 0, 0L, null))
        // Not the request text again (2026-12-09 emulator: the status line + "Receive files?" read as two prompts).
        updateStatus("Waiting for your answer")
        if (ReceiveUi.overlayEnabled(this) && OverlayReceiver.show(this, rc)) {
            ClipLog.log("ui", "prompt: floating card (draw-over-apps granted)")
        } else {
            ReceiveUi.stage(rc)
            notifyConsent()
            ClipLog.log("ui", "prompt: notification, tap opens the receive sheet (no draw-over-apps permission)")
        }
    }

    private fun endPrompt() {
        prompt?.let { ReceiveUi.unstage(it) }
        prompt = null
        inTransfer = false
    }

    private val promptEvents = object : ClipDropReceiveController.Events {
        override fun onAccepted() {
            ClipLog.log("consent", "accepted")
            pendingGate = null
            getSystemService(NotificationManager::class.java).cancel(CONSENT_NOTIF_ID)
            getSystemService(NotificationManager::class.java).cancel(AWARE_PIN_NOTIF_ID)
            updateStatus("Receiving…")
        }
        override fun onDeclined() {
            ClipLog.log("consent", "declined")
            pendingGate = null
            getSystemService(NotificationManager::class.java).cancel(CONSENT_NOTIF_ID)
            updateStatus("Declined")
        }
        override fun onCancelRequested() { cancelTransfer() }
    }

    /** The card's stop button: close the live connection, show "Canceled", then end the session as usual. */
    private fun cancelTransfer() {
        val c = controller ?: return
        ClipLog.log("session", "canceled by the user")
        controller = null   // late callbacks from c are ignored from here on
        try { c.stop() } catch (_: Exception) {}
        prompt?.postCanceled()
        updateStatus("Canceled")
        settleThenTeardown()
    }

    /** "Wi-Fi for iPhone transfers" changed while receiving is on: apply it now, or after a running transfer. */
    private fun rearmForSettingChange() {
        networkFailures = 0
        if (inTransfer) { ClipLog.log("arm", "Wi-Fi setting changed; applies after this transfer"); return }
        ClipLog.log("arm", "Wi-Fi setting changed -> re-arm (${if (networkAlways(this)) "all-the-time" else "on-tap"})")
        finishSession()
    }

    private fun teardown() {
        releaseReceiver()
        active = false
        requestTileRefresh(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) stopForeground(STOP_FOREGROUND_REMOVE) else @Suppress("DEPRECATION") stopForeground(true)
        stopSelf()
    }

    /** Single release gate shared by explicit stop, settled session completion, and destruction. */
    private fun releaseReceiver() {
        if (released) return
        released = true
        sessionGeneration.incrementAndGet()
        SharedNdefHceService.clearClipDrop(this)
        SharedNdefHceService.setTapListener(null)
        armed = null
        armedUrl = null
        try { controller?.stop() } catch (_: Exception) {}
        controller = null
        pendingGate = null
        endPrompt()
    }

    override fun onDestroy() {
        releaseReceiver()
        active = false
        requestTileRefresh(this)
        super.onDestroy()
    }

    // ---- notifications ----
    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL_ID, "ClipDrop transfer", NotificationManager.IMPORTANCE_LOW))
            // HIGH so the receive request pops up (heads-up); the status channel stays quiet.
            nm.createNotificationChannel(NotificationChannel(CONSENT_CHANNEL_ID, "ClipDrop receive requests", NotificationManager.IMPORTANCE_HIGH))
        }
    }

    private fun startInForeground(n: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    private fun buildStatus(text: String): Notification = baseBuilder()
        .setContentTitle("ClipDrop")
        .setContentText(text)
        .setSmallIcon(android.R.drawable.stat_sys_download)
        .setOngoing(true)
        .addAction(0, "Stop", servicePi(ACTION_STOP, 1))
        .build()

    private fun updateStatus(text: String) {
        getSystemService(NotificationManager::class.java).notify(NOTIF_ID, buildStatus(text))
    }

    /** Receive request without draw-over-apps: heads-up on the HIGH channel. Accept/Decline act directly; tapping
     * the body opens the existing receive sheet, which adopts the staged ClipDropReceiveController. */
    private fun notifyConsent() {
        val sheet = PendingIntent.getActivity(this, 4,
            Intent(this, ReceiveBottomSheetActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = Notification.Builder(this, CONSENT_CHANNEL_ID)
            .setContentTitle("Receive files?")
            .setContentText("\"${ClipDropReceiveController.PEER}\" would like to send you files")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentIntent(sheet)
            .addAction(0, "Accept", servicePi(ACTION_ACCEPT, 2))
            .addAction(0, "Decline", servicePi(ACTION_DECLINE, 3))
            .build()
        getSystemService(NotificationManager::class.java).notify(CONSENT_NOTIF_ID, n)
    }

    /** Wi-Fi Aware first pairing: heads-up with the code the iPhone user types into Apple's pairing screen. */
    private fun notifyAwarePin(pin: String) {
        val n = Notification.Builder(this, CONSENT_CHANNEL_ID)
            .setContentTitle("Pair with iPhone")
            .setContentText("Enter ${pin.take(3)} ${pin.drop(3)} on the iPhone")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setTimeoutAfter(120_000L)
            .build()
        getSystemService(NotificationManager::class.java).notify(AWARE_PIN_NOTIF_ID, n)
    }

    private fun baseBuilder(): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(this, CHANNEL_ID)
        else @Suppress("DEPRECATION") Notification.Builder(this)

    private fun servicePi(action: String, reqCode: Int): PendingIntent {
        val i = Intent(this, ClipDropService::class.java).setAction(action)
        return PendingIntent.getService(this, reqCode, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    companion object {
        private const val TAG = "ClipDrop"
        private const val CHANNEL_ID = "clipdrop_receive"
        private const val CONSENT_CHANNEL_ID = "clipdrop_consent"
        private const val NOTIF_ID = 4201
        private const val CONSENT_NOTIF_ID = 4202
        private const val AWARE_PIN_NOTIF_ID = 4203
        private const val RESULT_VISIBLE_MS = 10_000L
        const val ACTION_START = "com.clipdrop.host.action.START"
        const val ACTION_STOP = "com.clipdrop.host.action.STOP"
        const val ACTION_ACCEPT = "com.clipdrop.host.action.ACCEPT"
        const val ACTION_DECLINE = "com.clipdrop.host.action.DECLINE"
        const val ACTION_SEND_FILES = "com.clipdrop.host.action.SEND_FILES"
        const val ACTION_ARM = "com.clipdrop.host.action.ARM"
        const val ACTION_DISARM = "com.clipdrop.host.action.DISARM"
        const val ACTION_REARM = "com.clipdrop.host.action.REARM"
        const val ACTION_SHOW_QR = "com.clipdrop.host.action.SHOW_QR"
        /** The link in the NFC tag right now (null when not armed) — the QR dialog shows the same link. */
        @JvmStatic @Volatile var armedUrl: String? = null
            private set
        private const val KEY_NETWORK_ALWAYS = "network_all_the_time"
        private const val MAX_NETWORK_FAILURES = 3
        private const val READY_ALWAYS_TEXT = "Ready — Wi-Fi on; hold an iPhone near this phone to receive"
        private const val PREFS = "clipdrop"
        private const val KEY_RECEIVE_DEFAULT = "receive_by_default"
        private const val CONNECT_TIMEOUT_MS = 120_000L
        private const val READY_TEXT = "Ready — hold an iPhone near this phone to receive"
        const val EXTRA_NAME = "device_name"
        const val EXTRA_URIS = "content_uris"
        @Volatile private var active = false

        fun start(context: Context, deviceName: String) {
            val i = Intent(context, ClipDropService::class.java).setAction(ACTION_START).putExtra(EXTRA_NAME, deviceName)
            active = true
            requestTileRefresh(context)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(i) else context.startService(i)
            } catch (t: RuntimeException) {
                active = false
                requestTileRefresh(context)
                throw t
            }
        }

        fun stop(context: Context) {
            active = false
            requestTileRefresh(context)
            context.stopService(Intent(context, ClipDropService::class.java))
        }

        fun startSending(context: Context, deviceName: String, uris: ArrayList<Uri>) {
            require(uris.isNotEmpty()) { "no files selected" }
            val i = Intent(context, ClipDropService::class.java)
                .setAction(ACTION_SEND_FILES)
                .putExtra(EXTRA_NAME, deviceName)
                .putParcelableArrayListExtra(EXTRA_URIS, uris)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            active = true
            requestTileRefresh(context)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(i)
                else context.startService(i)
            } catch (t: RuntimeException) {
                active = false
                requestTileRefresh(context)
                throw t
            }
        }

        @JvmStatic fun isRunning(): Boolean = active

        /** "Receive from iPhone" (receive by default). Persisted; re-armed after reboot by BootReceiver. */
        @JvmStatic fun receiveByDefault(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_RECEIVE_DEFAULT, false)

        /** Turn receive-by-default on (arm now, from a user action) or off (stop the service). */
        @JvmStatic fun setReceiveByDefault(context: Context, on: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putBoolean(KEY_RECEIVE_DEFAULT, on).apply()
            if (on) arm(context) else stop(context)
        }

        /** "Wi-Fi for iPhone transfers": false = start the Wi-Fi Direct network when an iPhone taps (default, saves
         * battery); true = keep it on all the time while receiving is on (no wait after the tap). */
        @JvmStatic fun networkAlways(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_NETWORK_ALWAYS, false)

        /** Called from the app screen (foreground), so a plain startService is allowed. */
        @JvmStatic fun setNetworkAlways(context: Context, on: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_NETWORK_ALWAYS, on).apply()
            ClipLog.init(context)
            ClipLog.log("settings", "Wi-Fi for iPhone transfers = ${if (on) "all the time" else "on tap"}")
            if (!receiveByDefault(context)) return
            try {
                context.startService(Intent(context, ClipDropService::class.java).setAction(ACTION_REARM))
            } catch (t: RuntimeException) {
                ClipLog.log("settings", "re-arm failed: ${t.javaClass.simpleName} ${t.message}")
            }
        }

        /** BOOT_COMPLETED: re-arm with no user step (connectedDevice FGS is allowed from boot, Android 15 list). */
        @JvmStatic fun rearmAfterBoot(context: Context) {
            if (!receiveByDefault(context)) return
            ClipLog.init(context)
            try { arm(context); ClipLog.log("boot", "re-armed after reboot") }
            catch (t: RuntimeException) { ClipLog.log("boot", "re-arm failed: ${t.javaClass.simpleName} ${t.message}") }
        }

        private fun arm(context: Context) {
            val i = Intent(context, ClipDropService::class.java).setAction(ACTION_ARM)
            active = true
            requestTileRefresh(context)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(i) else context.startService(i)
            } catch (t: RuntimeException) {
                active = false
                requestTileRefresh(context)
                throw t
            }
        }

        private fun requestTileRefresh(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                TileService.requestListeningState(
                    context.applicationContext,
                    ComponentName(context, ClipDropTileService::class.java),
                )
            }
        }
    }
}

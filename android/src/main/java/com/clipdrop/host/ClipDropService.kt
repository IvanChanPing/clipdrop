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
            ACTION_ARM -> { armNow(); return START_STICKY }
            ACTION_ACCEPT -> { pendingGate?.accept(); pendingGate = null; updateStatus("Receiving…"); return START_STICKY }
            ACTION_DECLINE -> { pendingGate?.decline(); pendingGate = null; updateStatus("Declined"); return START_STICKY }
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
        getSystemService(NotificationManager::class.java).cancel(CONSENT_NOTIF_ID)
        ClipLog.log("session", "ended -> re-arm")
        armNow()
    }

    /** Receive by default: publish a fresh tag (credentials chosen now) with no radio on. Never reuses a URL. */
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
        val creds = ArmedCredentials.mint(Build.MODEL ?: "Android")
        armed = creds
        SharedNdefHceService.setTapListener { main.post { onTap() } }
        SharedNdefHceService.publishClipDrop(this, creds.invocationUrl())
        ClipLog.log("arm", "armed $creds wifiPermission=${hasWifiPermission()}")
    }

    /** The iPhone read the tag: start the Wi-Fi Direct group + listeners for the published credentials. */
    private fun onTap() {
        val creds = armed ?: run { ClipLog.log("tap", "ignored: not armed"); return }
        if (controller != null) { ClipLog.log("tap", "ignored: a session is already running"); return }
        if (!hasWifiPermission()) {
            ClipLog.log("tap", "blocked: nearby-devices/location permission missing")
            updateStatus("Open ClipDrop and allow Nearby devices to receive from iPhone")
            return
        }
        ClipLog.log("tap", "start network sid=${creds.sessionId}")
        updateStatus("iPhone tapped — starting Wi-Fi…")
        val generation = sessionGeneration.incrementAndGet()
        val c = ClipDropHostController(this)
        controller = c
        c.startArmed(creds, receiveListener(armedFlow = true))
        main.postDelayed({
            if (controller === c && pendingGate == null && sessionGeneration.get() == generation) {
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
        c.start(deviceName, receiveListener(armedFlow = false))
    }

    /** iPhone-to-Android receive callbacks, shared by the classic hotspot flow and tap-to-receive. */
    private fun receiveListener(armedFlow: Boolean) = object : ClipDropHostController.Listener {
            override fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {
                if (armedFlow) {
                    ClipLog.log("net", "network + listeners ready ssid=$ssid port=$port")
                    updateStatus("Waiting for the iPhone to join $ssid…")
                    return
                }
                SharedNdefHceService.publishClipDrop(this@ClipDropService, invocationUrl)
                Log.i(TAG, "invocation ready length=${invocationUrl.length}")
                updateStatus("Ready — tap iPhone to send (code $code)")
            }
            override fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {
                ClipLog.log("consent", "sender connected, asking the user")
                main.post {
                    sessionGeneration.incrementAndGet()
                    pendingGate = gate
                    SharedNdefHceService.clearClipDrop(this@ClipDropService)
                    notifyConsent(senderRemote)
                }
            }
            override fun onFileDone(finalName: String) { updateStatus("Saved $finalName") }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                ClipLog.log("result", "ok=$ok files=$filesSaved error=$error")
                main.post {
                    val completedGeneration = sessionGeneration.get()
                    updateStatus(if (ok) "Done — $filesSaved file(s)" else "Failed: ${error ?: "error"}")
                    settleThenTeardown(completedGeneration)
                }
            }
            override fun onError(message: String) {
                ClipLog.log("error", message)
                main.post { updateStatus("Error: $message"); settleThenTeardown() }
            }
            override fun onLog(line: String) { Log.d(TAG, line); ClipLog.log("host", line) }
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
        try { controller?.stop() } catch (_: Exception) {}
        controller = null
        pendingGate = null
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

    private fun notifyConsent(senderRemote: String) {
        val n = baseBuilder()
            .setContentTitle("Receive files?")
            .setContentText("A nearby device wants to send you files")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .addAction(0, "Accept", servicePi(ACTION_ACCEPT, 2))
            .addAction(0, "Decline", servicePi(ACTION_DECLINE, 3))
            .build()
        getSystemService(NotificationManager::class.java).notify(CONSENT_NOTIF_ID, n)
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
        private const val NOTIF_ID = 4201
        private const val CONSENT_NOTIF_ID = 4202
        private const val RESULT_VISIBLE_MS = 10_000L
        const val ACTION_START = "com.clipdrop.host.action.START"
        const val ACTION_STOP = "com.clipdrop.host.action.STOP"
        const val ACTION_ACCEPT = "com.clipdrop.host.action.ACCEPT"
        const val ACTION_DECLINE = "com.clipdrop.host.action.DECLINE"
        const val ACTION_SEND_FILES = "com.clipdrop.host.action.SEND_FILES"
        const val ACTION_ARM = "com.clipdrop.host.action.ARM"
        const val ACTION_DISARM = "com.clipdrop.host.action.DISARM"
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

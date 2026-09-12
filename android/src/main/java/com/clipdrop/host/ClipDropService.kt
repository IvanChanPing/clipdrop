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
    private val sessionGeneration = AtomicLong(0L)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_STOP) {
            active = true
            if (intent?.action == ACTION_START || intent?.action == ACTION_SEND_FILES) {
                sessionGeneration.incrementAndGet()
            }
            requestTileRefresh(this)
        }
        when (intent?.action) {
            ACTION_STOP -> { teardown(); return START_NOT_STICKY }
            ACTION_ACCEPT -> { pendingGate?.accept(); pendingGate = null; updateStatus("Receiving…"); return START_STICKY }
            ACTION_DECLINE -> { pendingGate?.decline(); pendingGate = null; updateStatus("Declined"); return START_STICKY }
            ACTION_SEND_FILES -> startSending(
                intent.getStringExtra(EXTRA_NAME) ?: (Build.MODEL ?: "Android"),
                intent.getParcelableArrayListExtra(EXTRA_URIS) ?: arrayListOf(),
            )
            else -> startReceiving(intent?.getStringExtra(EXTRA_NAME) ?: (Build.MODEL ?: "Android"))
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
     * active controller before releasing hotspot/listeners. A new session invalidates the decision. */
    private fun settleThenTeardown(observedGeneration: Long = sessionGeneration.incrementAndGet()) {
        main.postDelayed({
            if (active && sessionGeneration.get() == observedGeneration) teardown()
        }, RESULT_VISIBLE_MS)
    }

    private fun startReceiving(deviceName: String) {
        if (controller != null) return
        ensureChannel()
        startInForeground(buildStatus("Starting…"))
        val c = ClipDropHostController(this)
        controller = c
        c.start(deviceName, object : ClipDropHostController.Listener {
            override fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {
                SharedNdefHceService.publishClipDrop(this@ClipDropService, invocationUrl)
                Log.i(TAG, "invocation ready length=${invocationUrl.length}")
                updateStatus("Ready — tap iPhone to send (code $code)")
            }
            override fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {
                main.post {
                    sessionGeneration.incrementAndGet()
                    pendingGate = gate
                    SharedNdefHceService.clearClipDrop(this@ClipDropService)
                    notifyConsent(senderRemote)
                }
            }
            override fun onFileDone(finalName: String) { updateStatus("Saved $finalName") }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                main.post {
                    val completedGeneration = sessionGeneration.get()
                    updateStatus(if (ok) "Done — $filesSaved file(s)" else "Failed: ${error ?: "error"}")
                    settleThenTeardown(completedGeneration)
                }
            }
            override fun onError(message: String) {
                main.post { updateStatus("Error: $message"); settleThenTeardown() }
            }
            override fun onLog(line: String) { Log.d(TAG, line) }
        })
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

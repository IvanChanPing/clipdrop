// ClipDropService.kt — ClipDrop Android receive foreground service (Phase 2)
//
// WHAT: the foreground service that runs the make-or-break RECEIVE flow. On ACTION_START it shows a
// connectedDevice foreground notification, then drives a `ClipDropHostController` (LocalOnlyHotspot +
// ClipDropServer + MediaStore sink). When a sender connects with the right code, the consent gate is
// surfaced as a heads-up notification with **Accept**/**Decline** actions (ACTION_ACCEPT/DECLINE) —
// so the normative PROTOCOL.md consent step is honoured with NO extra activity. WHY: `ClipDropServer`/
// `ClipDropHostController` are plain objects with no Android lifecycle; a foreground service is the
// documented way to keep the hotspot + accept loop alive while the screen is on. HOW INVOKED:
// `ClipDropService.start(context, deviceName)` (a Receive UI action / QS tile will call this);
// stop via `ClipDropService.stop(context)`.
// STATUS: compiles against android.jar; the hotspot bring-up, TCP accept, and MediaStore write are
// device-only — UNVERIFIED here. The invocation URL is logged (tag "ClipDrop") for on-box readback.
package com.clipdrop.host

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import com.clipdrop.proto.LatchConsentGate

class ClipDropService : Service() {

    private var controller: ClipDropHostController? = null
    private var pendingGate: LatchConsentGate? = null
    private val main = Handler(Looper.getMainLooper())
    private var lastUrl: String? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> { teardown(); return START_NOT_STICKY }
            ACTION_ACCEPT -> { pendingGate?.accept(); pendingGate = null; updateStatus("Receiving…"); return START_STICKY }
            ACTION_DECLINE -> { pendingGate?.decline(); pendingGate = null; updateStatus("Declined"); return START_STICKY }
            else -> startReceiving(intent?.getStringExtra(EXTRA_NAME) ?: (Build.MODEL ?: "Android"))
        }
        return START_STICKY
    }

    private fun startReceiving(deviceName: String) {
        if (controller != null) return
        ensureChannel()
        startInForeground(buildStatus("Starting…"))
        val c = ClipDropHostController(this)
        controller = c
        c.start(deviceName, object : ClipDropHostController.Listener {
            override fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {
                lastUrl = invocationUrl
                Log.i(TAG, "invocation url=$invocationUrl")           // on-box readback of the QR payload
                updateStatus("Ready — scan to send (code $code)")
            }
            override fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {
                pendingGate = gate
                main.post { notifyConsent(senderRemote) }
            }
            override fun onFileDone(finalName: String) { updateStatus("Saved $finalName") }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                updateStatus(if (ok) "Done — $filesSaved file(s)" else "Failed: ${error ?: "error"}")
            }
            override fun onError(message: String) { updateStatus("Error: $message") }
            override fun onLog(line: String) { Log.d(TAG, line) }
        })
    }

    private fun teardown() {
        try { controller?.stop() } catch (_: Exception) {}
        controller = null
        pendingGate = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) stopForeground(STOP_FOREGROUND_REMOVE) else @Suppress("DEPRECATION") stopForeground(true)
        stopSelf()
    }

    // ---- notifications ----
    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL_ID, "ClipDrop receive", NotificationManager.IMPORTANCE_LOW))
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
        const val ACTION_START = "com.clipdrop.host.action.START"
        const val ACTION_STOP = "com.clipdrop.host.action.STOP"
        const val ACTION_ACCEPT = "com.clipdrop.host.action.ACCEPT"
        const val ACTION_DECLINE = "com.clipdrop.host.action.DECLINE"
        const val EXTRA_NAME = "device_name"

        fun start(context: Context, deviceName: String) {
            val i = Intent(context, ClipDropService::class.java).setAction(ACTION_START).putExtra(EXTRA_NAME, deviceName)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) context.startForegroundService(i) else context.startService(i)
        }

        fun stop(context: Context) {
            context.startService(Intent(context, ClipDropService::class.java).setAction(ACTION_STOP))
        }
    }
}

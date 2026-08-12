// ClipDropHostController.kt — ClipDrop Android host orchestration (Phase 2)
//
// WHAT: the on-device receiver brain for the make-or-break SEND flow (iPhone App Clip → Android).
// It (1) brings up a LocalOnlyHotspot, (2) reads its SSID/passphrase + gateway host IP, (3) mints a
// one-time code, (4) starts a `ClipDropServer` (PROTOCOL.md v0 listener) bound to an ephemeral port
// with a per-connection MediaStore sink + consent gate, and (5) builds the App Clip invocation URL
// (shown as a QR / written to NFC) the iPhone scans to join + dial in. WHY: `ClipDropServer` +
// `MediaStoreSink` + `InvocationUrl` existed as isolated pieces; this is the controller that wires
// them into one lifecycle, matching the iOS `ClipSendCoordinator` outbound path that CI already
// compiles. HOW IT FITS: owned by `ClipDropService` (the foreground service). Callbacks in `Listener`
// fire on the hotspot/session threads — the UI listener MUST re-post to main.
// STATUS: compiles against android.jar; the actual LocalOnlyHotspot bring-up + TCP accept are
// device-only (no radio here) — UNVERIFIED. NOTE: host-IP uses the framework LOHS gateway default,
// which the reverse-TCP product plan (§14) replaces with interface qualification; acceptable for the
// v0 hotspot SPIKE this controller serves.
package com.clipdrop.host

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.clipdrop.proto.ClipDropServer
import com.clipdrop.proto.ClipDropSession
import com.clipdrop.proto.ConsentGate
import com.clipdrop.proto.LatchConsentGate
import com.clipdrop.proto.MediaStoreSink
import com.clipdrop.proto.Meta

class ClipDropHostController(context: Context) {
    private val appCtx = context.applicationContext
    private val wifi = appCtx.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val main = Handler(Looper.getMainLooper())

    private var reservation: WifiManager.LocalOnlyHotspotReservation? = null
    private var server: ClipDropServer? = null
    @Volatile private var started = false

    /** All callbacks may arrive off the main thread; a UI listener must re-post. */
    interface Listener {
        fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {}
        /** A sender connected with the right code; call [LatchConsentGate.accept]/[decline] to resolve. */
        fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {}
        fun onFileDone(finalName: String) {}
        fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {}
        fun onError(message: String) {}
        fun onLog(line: String) {}
    }

    /** Bring up the hotspot + listener. Idempotent: a second call while running is a no-op. */
    fun start(deviceName: String, listener: Listener) {
        if (started) return
        started = true
        listener.onLog("startLocalOnlyHotspot…")
        try {
            wifi.startLocalOnlyHotspot(object : WifiManager.LocalOnlyHotspotCallback() {
                override fun onStarted(res: WifiManager.LocalOnlyHotspotReservation) {
                    reservation = res
                    try {
                        val (ssid, pass) = readCreds(res)
                        val host = gatewayIp()
                        val code = InvocationUrl.newCode()
                        val srv = ClipDropServer(port = 0, sessionFactory = { newSession(code, listener) })
                        val port = srv.start()
                        server = srv
                        val url = InvocationUrl.build(ssid, pass, host, port, code, deviceName, mode = "recv")
                        listener.onLog("hotspot up ssid=$ssid host=$host port=$port")
                        listener.onHotspotUp(url, ssid, code, port)
                    } catch (t: Throwable) {
                        listener.onError("host setup failed: ${t.message}")
                        stop()
                    }
                }
                override fun onFailed(reason: Int) {
                    started = false
                    listener.onError("hotspot failed: ${reasonStr(reason)}")
                }
                override fun onStopped() { listener.onLog("hotspot stopped") }
            }, main)
        } catch (t: Throwable) {
            started = false
            listener.onError("startLocalOnlyHotspot threw: ${t.message}")
        }
    }

    /** One fresh session per inbound connection: fresh consent gate (published to the UI) + MediaStore sink. */
    private fun newSession(code: String, listener: Listener): ClipDropSession {
        val gate = LatchConsentGate()
        val consent = object : ConsentGate {
            override fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean {
                main.post { listener.onConsentRequest(gate, senderName ?: "?") }
                return gate.awaitConsent(senderName, timeoutMs)
            }
        }
        val events = object : ClipDropSession.Events {
            override fun onFileDone(meta: Meta, finalName: String) { listener.onFileDone(finalName) }
            override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                listener.onSessionResult(ok, filesSaved, error)
            }
        }
        return ClipDropSession(code, MediaStoreSink(appCtx), consent, events)
    }

    fun stop() {
        started = false
        try { server?.stop() } catch (_: Exception) {}
        try { reservation?.close() } catch (_: Exception) {}
        server = null
        reservation = null
    }

    /** SSID + passphrase from the reservation: SoftApConfiguration on API 30+, else the deprecated
     *  WifiConfiguration on API 29. */
    private fun readCreds(res: WifiManager.LocalOnlyHotspotReservation): Pair<String, String> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val sac = res.softApConfiguration
            val ssid = unquote(sac.ssid ?: "")
            val pass = sac.passphrase ?: ""
            if (ssid.isNotEmpty()) return ssid to pass
        }
        @Suppress("DEPRECATION")
        val wc = res.wifiConfiguration ?: throw IllegalStateException("no hotspot config exposed")
        @Suppress("DEPRECATION")
        return unquote(wc.SSID ?: "") to (wc.preSharedKey?.let { unquote(it) } ?: "")
    }

    /** The host's own LOHS gateway (what the iPhone dials). DhcpInfo if exposed, else framework default. */
    private fun gatewayIp(): String {
        @Suppress("DEPRECATION")
        val dhcp = wifi.dhcpInfo
        val sa = dhcp?.serverAddress ?: 0
        if (sa != 0) return "%d.%d.%d.%d".format(sa and 0xff, (sa shr 8) and 0xff, (sa shr 16) and 0xff, (sa shr 24) and 0xff)
        return "192.168.43.1"
    }

    private fun unquote(s: String): String =
        if (s.length >= 2 && s.startsWith("\"") && s.endsWith("\"")) s.substring(1, s.length - 1) else s

    private fun reasonStr(reason: Int): String = when (reason) {
        WifiManager.LocalOnlyHotspotCallback.ERROR_NO_CHANNEL -> "no channel"
        WifiManager.LocalOnlyHotspotCallback.ERROR_GENERIC -> "generic"
        WifiManager.LocalOnlyHotspotCallback.ERROR_INCOMPATIBLE_MODE -> "incompatible mode"
        WifiManager.LocalOnlyHotspotCallback.ERROR_TETHERING_DISALLOWED -> "tethering disallowed"
        else -> "reason $reason"
    }
}

// ClipDropHostController.kt — ClipDrop Android host orchestration (Phase 2)
//
// WHAT: the on-device hotspot brain for both ClipDrop directions (iPhone→Android and Android→iPhone).
// It (1) brings up a LocalOnlyHotspot, (2) reads its SSID/passphrase + gateway host IP, (3) mints a
// one-time code, (4) starts the installed-app `ClipDropServer` plus an authenticated one-shot HTTP
// bootstrap that makes Android dial the App Clip's listener, and (5) builds the invocation URL.
// WHY: App Clips cannot initiate local-network connections; accepting Android's reverse TCP connection
// is permitted, while the installed full app keeps its direct route. `ClipDropServer` +
// `MediaStoreSink`/ClipDropSendSession + `InvocationUrl` are wired into one lifecycle. HOW IT FITS:
// owned by `ClipDropService` (the foreground service). Callbacks in `Listener`
// fire on the hotspot/session threads — the UI listener MUST re-post to main.
// STATUS: source/static checked; Android compilation was intentionally not run this turn. Actual
// LocalOnlyHotspot + reverse TCP are device-UNVERIFIED. Host-IP still uses the framework LOHS fallback.
package com.clipdrop.host

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.clipdrop.proto.ClipDropServer
import com.clipdrop.proto.ClipDropSession
import com.clipdrop.proto.ClipDropSendSession
import com.clipdrop.proto.ConsentGate
import com.clipdrop.proto.LatchConsentGate
import com.clipdrop.proto.MediaStoreSink
import com.clipdrop.proto.Meta
import com.clipdrop.proto.OutgoingFile
import com.bridge.share.conn.WiDiNetworkManager
import java.util.concurrent.atomic.AtomicBoolean

class ClipDropHostController(context: Context) {
    private val appCtx = context.applicationContext
    private val wifi = appCtx.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val main = Handler(Looper.getMainLooper())

    private var reservation: WifiManager.LocalOnlyHotspotReservation? = null
    private var server: ClipDropServer? = null
    private var bootstrapServer: ReverseBootstrapServer? = null
    private var p2p: WiDiNetworkManager? = null
    /** Wi-Fi Aware publisher (the main path) when the armed credentials say aware=true. */
    private var aware: ClipAwareHost? = null
    @Volatile private var started = false

    /** All callbacks may arrive off the main thread; a UI listener must re-post. */
    interface Listener {
        fun onHotspotUp(invocationUrl: String, ssid: String, code: String, port: Int) {}
        /** A sender connected with the right code; call [LatchConsentGate.accept]/[decline] to resolve. */
        fun onConsentRequest(gate: LatchConsentGate, senderRemote: String) {}
        fun onFileDone(finalName: String) {}
        /** Receive progress 0..100 across all files (session thread; changes only). */
        fun onReceiveProgress(percent: Int) {}
        /** Wi-Fi Aware first pairing: show this code on the phone; the iPhone user types it. Main thread. */
        fun onAwarePin(pin: String) {}
        fun onSendProgress(name: String, sent: Long, total: Long) {}
        fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {}
        fun onError(message: String) {}
        fun onLog(line: String) {}
    }

    /**
     * Host a prepared Android offer. iOS remains the TCP client in the installed-app path; the
     * App Clip uses the authenticated reverse listener. Both listeners share one atomic claim so
     * only one connection can consume the selected files.
     * Contract: sum sizes with overflow detection before URL publication; URL errors use the existing
     * onError path without including secret-bearing arguments. Verification: InvocationUrlTest.
     */
    fun startSending(deviceName: String, files: List<OutgoingFile>, listener: Listener) {
        if (started) return
        require(files.isNotEmpty()) { "no files selected" }
        started = true
        // startLocalOnlyHotspot needs NEARBY_WIFI_DEVICES (13+) or ACCESS_FINE_LOCATION (<=12); callers check first,
        // but the user can revoke it meanwhile -> fail with a clear message (lint MissingPermission, 2026-12-09).
        val wifiPermission = if (android.os.Build.VERSION.SDK_INT >= 33)
            appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES) == android.content.pm.PackageManager.PERMISSION_GRANTED
        else appCtx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (!wifiPermission) { started = false; listener.onError("nearby-devices/location permission missing"); return }
        listener.onLog("startLocalOnlyHotspot for send…")
        try {
            wifi.startLocalOnlyHotspot(object : WifiManager.LocalOnlyHotspotCallback() {
                override fun onStarted(res: WifiManager.LocalOnlyHotspotReservation) {
                    reservation = res
                    try {
                        val (ssid, pass) = readCreds(res)
                        val host = gatewayIp()
                        val code = InvocationUrl.newCode()
                        val claimed = AtomicBoolean(false)
                        fun session() = ClipDropSendSession(code, files, claimed,
                            object : ClipDropSendSession.Events {
                                override fun onProgress(name: String, sent: Long, total: Long) =
                                    listener.onSendProgress(name, sent, total)
                                override fun onResult(ok: Boolean, filesSent: Int, error: String?) =
                                    listener.onSessionResult(ok, filesSent, error)
                            })
                        val srv = ClipDropServer(port = 0, sessionFactory = ::session)
                        val port = srv.start()
                        server = srv
                        val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
                        val reverse = ReverseBootstrapServer(attempt, secret, ::session, listener::onError)
                        val bootstrapPort = reverse.start()
                        bootstrapServer = reverse
                        val url = InvocationUrl.build(
                            ssid, pass, host, port, code, deviceName, mode = "send",
                            n = files.size, bytes = InvocationUrl.totalBytes(files.map { it.size }),
                            bootstrapPort = bootstrapPort, bootstrapAttempt = attempt,
                            bootstrapSecret = secret,
                            kind = InvocationUrl.kindOf(files.map { it.mime }),
                        )
                        listener.onLog("send offer ready host=$host port=$port bootstrapPort=$bootstrapPort files=${files.size} kind=${InvocationUrl.kindOf(files.map { it.mime }) ?: "files"}")
                        listener.onHotspotUp(url, ssid, code, port)
                    } catch (t: Throwable) {
                        listener.onError("send host setup failed: ${t.message}")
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

    /** Bring up the hotspot + listener. Idempotent: a second call while running is a no-op. */
    fun start(deviceName: String, listener: Listener) {
        if (started) return
        started = true
        // startLocalOnlyHotspot needs NEARBY_WIFI_DEVICES (13+) or ACCESS_FINE_LOCATION (<=12); callers check first,
        // but the user can revoke it meanwhile -> fail with a clear message (lint MissingPermission, 2026-12-09).
        val wifiPermission = if (android.os.Build.VERSION.SDK_INT >= 33)
            appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES) == android.content.pm.PackageManager.PERMISSION_GRANTED
        else appCtx.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (!wifiPermission) { started = false; listener.onError("nearby-devices/location permission missing"); return }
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
                        val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
                        val reverse = ReverseBootstrapServer(
                            attempt,
                            secret,
                            sessionFactory = { newSession(code, listener) },
                            onError = listener::onError,
                        )
                        val bootstrapPort = reverse.start()
                        bootstrapServer = reverse
                        val url = InvocationUrl.build(
                            ssid, pass, host, port, code, deviceName, mode = "recv",
                            bootstrapPort = bootstrapPort,
                            bootstrapAttempt = attempt,
                            bootstrapSecret = secret,
                        )
                        listener.onLog("hotspot up ssid=$ssid host=$host port=$port bootstrapPort=$bootstrapPort")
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

    /**
     * Tap-to-receive (piece 3): the NFC tag already holds [creds]'s URL. Bring up a Wi-Fi Direct group with
     * exactly that name + passphrase (2.4 GHz), then bind the direct listener and the App Clip reverse
     * bootstrap on the ports already in the URL, with the code/attempt/secret minted while idle.
     * [Listener.onHotspotUp] = network + listeners ready. Callbacks arrive on the main thread.
     * 2026-12-09: the listeners bind FIRST (all interfaces), so they serve whichever link the iPhone uses: the Wi-Fi
     * Aware link (ClipAwareHost, main path, when creds.aware) or the Wi-Fi Direct group (fallback). While Aware is
     * running, a Wi-Fi Direct failure is only logged; without Aware it ends the session as before.
     */
    fun startArmed(creds: ArmedCredentials, listener: Listener) {
        if (started) return
        started = true
        try {
            val srv = ClipDropServer(port = creds.port, sessionFactory = { newSession(creds.code, listener) })
            srv.start()
            server = srv
            val reverse = ReverseBootstrapServer(
                creds.bootstrapAttempt,
                creds.bootstrapSecret,
                sessionFactory = { newSession(creds.code, listener) },
                onError = listener::onError,
            )
            reverse.start(creds.bootstrapPort)
            bootstrapServer = reverse
            listener.onLog("listeners up port=${creds.port} bp=${creds.bootstrapPort}")
        } catch (t: Throwable) {
            listener.onError("listeners failed: ${t.message}")
            return
        }
        if (creds.aware && Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val host = ClipAwareHost(appCtx, object : ClipAwareHost.Events {
                override fun onLog(line: String) = listener.onLog(line)
                override fun onPin(pin: String) = listener.onAwarePin(pin)
                override fun onLinkUp() = listener.onLog("aware: link ready for the iPhone")
            })
            aware = host
            host.start()
        }
        listener.onLog("tap: createGroup $creds")
        val manager = WiDiNetworkManager(appCtx)
        p2p = manager
        var groupReported = false
        try {
            manager.startWithCredentials(object : WiDiNetworkManager.Callback {
                override fun onGroupReady(networkName: String?, passphrase: String?, groupOwnerIp: String?) {
                    if (groupReported) return   // CONNECTION_CHANGED repeats when a client joins
                    groupReported = true
                    listener.onLog("group ready nameMatches=${networkName == creds.ssid} " +
                        "passMatches=${passphrase == creds.passphrase} goIp=$groupOwnerIp")
                    if (groupOwnerIp != ArmedCredentials.GROUP_OWNER_IP) {
                        listener.onLog("WARN group owner ip $groupOwnerIp != URL host ${creds.host}")
                    }
                    listener.onHotspotUp(creds.invocationUrl(), creds.ssid, creds.code, creds.port)
                }
                override fun onGroupFailed(reason: String?) {
                    if (aware != null) listener.onLog("WARN Wi-Fi Direct fallback failed: $reason (Wi-Fi Aware still up)")
                    else listener.onError("wifi direct group failed: $reason")
                }
                override fun onGroupLost() {
                    if (aware != null) listener.onLog("WARN Wi-Fi Direct fallback ended (Wi-Fi Aware still up)")
                    else listener.onError("wifi direct group ended")
                }
            }, creds.ssid, creds.passphrase, false)
        } catch (t: Throwable) {
            listener.onError("createGroup threw: ${t.javaClass.simpleName} ${t.message}")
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
            override fun timedOut(): Boolean = gate.timedOut()
        }
        val events = object : ClipDropSession.Events {
            private var lastPct = -1
            override fun onFileProgress(meta: Meta, delivered: Long) {
                if (meta.count <= 0) return
                val part = if (meta.size > 0) delivered.toDouble() / meta.size else 1.0
                val pct = ((meta.index + part) * 100.0 / meta.count).toInt().coerceIn(0, 100)
                if (pct != lastPct) { lastPct = pct; listener.onReceiveProgress(pct) }
            }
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
        try { bootstrapServer?.stop() } catch (_: Exception) {}
        try { reservation?.close() } catch (_: Exception) {}
        try { p2p?.stop() } catch (_: Exception) {}
        p2p = null
        // aware is only ever set on Android 14+ (startArmed); the check keeps this Android-14-only call off older
        // releases for lint (NewApi) as well.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            try { aware?.stop() } catch (_: Exception) {}
        }
        aware = null
        server = null
        bootstrapServer = null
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

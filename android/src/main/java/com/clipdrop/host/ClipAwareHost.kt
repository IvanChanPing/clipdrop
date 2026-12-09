// ClipAwareHost.kt — ClipDrop receive over Wi-Fi Aware, the MAIN path (Wi-Fi Direct = fallback) — 2026-12-09
//
// WHAT: publishes the ClipDrop Wi-Fi Aware service "_clipdrop._tcp" with Wi-Fi Aware pairing turned on, shows the
// 6-digit pairing code the iPhone user types into Apple's device picker (first time only; afterwards the pairing is
// cached and verified silently), and asks Android for the Wi-Fi Aware data link to the paired iPhone. The ClipDrop
// listeners (ClipDropServer on the tag's port) are already bound on all interfaces, so the iPhone's connection over
// the Aware link reaches the same receiver/consent/save path as the Wi-Fi Direct one.
// WHY: user 2026-12-09 "Wi-Fi Aware as the main option and the other as the fallback". Reused: this app's
// com.bridge.share.conn.WifiAwareConnection (attach/publish/requestNetwork shape). Added: Android 14 Aware pairing
// (AwarePairingConfig, onPairingSetupRequestReceived -> acceptPairingRequest), which no app of ours had, because the
// iPhone side (Apple WiFiAware) only connects to PAIRED devices (DeviceDiscoveryUI DevicePicker).
// HOW INVOKED: ClipDropHostController.startArmed when the armed credentials say aware=true (ClipAwareSupport, below,
// decides that at arm time on any Android version).
// OBSERVABILITY: every step goes to Events.onLog -> ClipLog (imelog/clipdrop-android).
// STATUS: compiles; nothing here has run on a phone. MAKE-OR-BREAK (device-only): the data link is requested OPEN —
// Android's public API cannot derive link keys from the pairing (AOSP WifiAwareDataPathStateManager never uses the
// pairing key) — and whether the iPhone accepts that link is unknown until the first real test. Any failure leaves
// the Wi-Fi Direct fallback running.
package com.clipdrop.host

import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.aware.AttachCallback
import android.net.wifi.aware.AwarePairingConfig
import android.net.wifi.aware.Characteristics
import android.net.wifi.aware.DiscoverySessionCallback
import android.net.wifi.aware.PeerHandle
import android.net.wifi.aware.PublishConfig
import android.net.wifi.aware.PublishDiscoverySession
import android.net.wifi.aware.WifiAwareManager
import android.net.wifi.aware.WifiAwareNetworkInfo
import android.net.wifi.aware.WifiAwareNetworkSpecifier
import android.net.wifi.aware.WifiAwareSession
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import java.security.SecureRandom

@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class ClipAwareHost(context: Context, private val events: Events) {

    /** All calls arrive on the main thread. */
    interface Events {
        fun onLog(line: String)
        /** Show this code; the iPhone user types it in Apple's pairing screen (first pairing only). */
        fun onPin(pin: String)
        fun onLinkUp()
    }

    private val appCtx = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val manager: WifiAwareManager? = appCtx.getSystemService(WifiAwareManager::class.java)
    private val cm: ConnectivityManager? = appCtx.getSystemService(ConnectivityManager::class.java)
    private var session: WifiAwareSession? = null
    private var publish: PublishDiscoverySession? = null
    private val linkCallbacks = mutableListOf<ConnectivityManager.NetworkCallback>()
    private var pin: String? = null
    private var stopped = false

    fun start() {
        val mgr = manager ?: run { events.onLog("aware: no WifiAwareManager"); return }
        events.onLog("aware: attach")
        mgr.attach(object : AttachCallback() {
            override fun onAttached(s: WifiAwareSession) {
                if (stopped) { s.close(); return }
                session = s
                publish(s, mgr)
            }
            override fun onAttachFailed() { events.onLog("aware: attach failed") }
        }, main)
    }

    private fun publish(s: WifiAwareSession, mgr: WifiAwareManager) {
        // publish() needs NEARBY_WIFI_DEVICES on Android 13+ (SDK annotations: WifiAwareSession.publish
        // @RequiresPermission). ClipDropService checks it before arming, but the user can revoke it while the
        // attach is pending, so check again here; without it the Wi-Fi Direct fallback keeps running alone.
        if (appCtx.checkSelfPermission(android.Manifest.permission.NEARBY_WIFI_DEVICES) !=
            PackageManager.PERMISSION_GRANTED) {
            events.onLog("aware: nearby-devices permission missing, not publishing")
            return
        }
        val suites = mgr.characteristics?.supportedPairingCipherSuites ?: 0
        val pairing = AwarePairingConfig.Builder()
            .setPairingSetupEnabled(true)
            .setPairingVerificationEnabled(true)
            .setPairingCacheEnabled(true)
            .setBootstrappingMethods(AwarePairingConfig.PAIRING_BOOTSTRAPPING_PIN_CODE_DISPLAY or
                AwarePairingConfig.PAIRING_BOOTSTRAPPING_OPPORTUNISTIC)
            // No setSupportedCipherSuites: it is API 36 (compileSdk is 35); the Builder's default is
            // NCS_PK_PASN_128 (AOSP AwarePairingConfig), the same suite pairingSuite() prefers.
            .build()
        val config = PublishConfig.Builder()
            .setServiceName(SERVICE_NAME)
            .setPairingConfig(pairing)
            .build()
        events.onLog("aware: publish $SERVICE_NAME pairingCipherSuites=$suites")
        s.publish(config, object : DiscoverySessionCallback() {
            override fun onPublishStarted(session: PublishDiscoverySession) {
                if (stopped) { session.close(); return }
                publish = session
                events.onLog("aware: publishing")
            }
            override fun onSessionConfigFailed() { events.onLog("aware: publish config failed") }
            override fun onSessionTerminated() { events.onLog("aware: publish ended") }
            override fun onMessageReceived(peerHandle: PeerHandle, message: ByteArray) {
                events.onLog("aware: message from a peer (${message.size} bytes)")
                requestLink(peerHandle, "message")
            }
            override fun onBootstrappingSucceeded(peerHandle: PeerHandle, method: Int) {
                events.onLog("aware: bootstrapping ok method=$method")
                if (method != AwarePairingConfig.PAIRING_BOOTSTRAPPING_OPPORTUNISTIC) {
                    val code = newPin()
                    pin = code
                    events.onPin(code)
                }
            }
            override fun onBootstrappingFailed(peerHandle: PeerHandle) { events.onLog("aware: bootstrapping failed") }
            override fun onPairingSetupRequestReceived(peerHandle: PeerHandle, requestId: Int) {
                val p = publish ?: return
                val suite = pairingSuite(manager?.characteristics?.supportedPairingCipherSuites ?: 0)
                events.onLog("aware: pairing request id=$requestId suite=$suite " +
                    if (pin != null) "with the shown code" else "opportunistic")
                // password null/empty = opportunistic pairing (DiscoverySession.acceptPairingRequest doc).
                p.acceptPairingRequest(requestId, peerHandle,
                    "iphone-" + java.lang.Long.toString(System.currentTimeMillis(), 36), suite, pin)
            }
            override fun onPairingSetupSucceeded(peerHandle: PeerHandle, alias: String) {
                events.onLog("aware: paired alias=$alias")
                requestLink(peerHandle, "paired")
            }
            override fun onPairingSetupFailed(peerHandle: PeerHandle) { events.onLog("aware: pairing failed") }
            override fun onPairingVerificationSucceed(peerHandle: PeerHandle, alias: String) {
                events.onLog("aware: known iPhone verified alias=$alias")
                requestLink(peerHandle, "verified")
            }
            override fun onPairingVerificationFailed(peerHandle: PeerHandle) {
                events.onLog("aware: pairing verification failed")
            }
        }, main)
    }

    /** Ask for the Aware data link to [peer] (responder side). OPEN: see the STATUS note in the header. */
    private fun requestLink(peer: PeerHandle, why: String) {
        val p = publish ?: return
        val c = cm ?: return
        val spec = WifiAwareNetworkSpecifier.Builder(p, peer).build()
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI_AWARE)
            .setNetworkSpecifier(spec)
            .build()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                events.onLog("aware: link up ($why)")
                events.onLinkUp()
            }
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                val info = caps.transportInfo as? WifiAwareNetworkInfo ?: return
                events.onLog("aware: link peer=${info.peerIpv6Addr} port=${info.port}")
            }
            override fun onUnavailable() { events.onLog("aware: link unavailable ($why)") }
            override fun onLost(network: Network) { events.onLog("aware: link lost") }
        }
        linkCallbacks += cb
        events.onLog("aware: requesting link ($why, open)")
        try {
            c.requestNetwork(request, cb, main)
        } catch (t: Throwable) {
            events.onLog("aware: requestNetwork threw ${t.javaClass.simpleName} ${t.message}")
        }
    }

    fun stop() {
        stopped = true
        for (cb in linkCallbacks) { try { cm?.unregisterNetworkCallback(cb) } catch (_: Exception) {} }
        linkCallbacks.clear()
        try { publish?.close() } catch (_: Exception) {}
        try { session?.close() } catch (_: Exception) {}
        publish = null
        session = null
        pin = null
    }

    companion object {
        /** Must equal the iPhone's Info.plist WiFiAwareServices key (Apple: "_name._tcp", name <= 15 chars). */
        const val SERVICE_NAME = "_clipdrop._tcp"

        private fun pairingSuite(supported: Int): Int = when {
            supported and Characteristics.WIFI_AWARE_CIPHER_SUITE_NCS_PK_PASN_128 != 0 ->
                Characteristics.WIFI_AWARE_CIPHER_SUITE_NCS_PK_PASN_128
            supported and Characteristics.WIFI_AWARE_CIPHER_SUITE_NCS_PK_PASN_256 != 0 ->
                Characteristics.WIFI_AWARE_CIPHER_SUITE_NCS_PK_PASN_256
            else -> Characteristics.WIFI_AWARE_CIPHER_SUITE_NCS_PK_PASN_128
        }

        private fun newPin(): String = "%06d".format(SecureRandom().nextInt(1_000_000))
    }
}

/**
 * ClipAwareSupport — "can this phone use Wi-Fi Aware for ClipDrop right now?", callable on every Android version.
 * Kept OUT of ClipAwareHost on purpose: that class is @RequiresApi(34), which also covers its companion, while
 * ClipDropService asks this on Android 10+ when it arms (lint NewApi, 2026-12-09). Each Android 14 call below sits
 * behind its own SDK_INT check.
 */
object ClipAwareSupport {
    /** Wi-Fi Aware + Aware pairing present and enabled right now (Android 14+); the tag's aw=1 comes from this. */
    @JvmStatic
    fun isSupported(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return false
        if (!ctx.packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI_AWARE)) return false
        val m = ctx.getSystemService(WifiAwareManager::class.java) ?: return false
        return m.isAvailable && m.characteristics?.isAwarePairingSupported == true
    }

    /** Why Wi-Fi Aware is or isn't used on this phone, for the log. */
    @JvmStatic
    fun supportSummary(ctx: Context): String {
        val feature = ctx.packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI_AWARE)
        val m = if (feature) ctx.getSystemService(WifiAwareManager::class.java) else null
        val pairing = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
            m?.characteristics?.isAwarePairingSupported else null
        return "sdk=${Build.VERSION.SDK_INT} feature=$feature available=${m?.isAvailable} pairing=$pairing"
    }
}

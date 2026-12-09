// InvocationUrl.kt — ClipDrop Android host (Phase 2)
//
// WHAT: builds the App Clip INVOCATION URL the Android side shows as a QR / writes to an NFC tag —
// the iPhone scans it, joins the hotspot, and dials host:port. Keys + defaults are the exact contract
// the iOS `Invocation.swift` parser reads: required ssid/pass/host/port(!=0)/code, optional
// name(default "device")/mode(default "recv")/n/bytes plus App Clip reverse fields bp/ba/bt. Also mints
// the 6-digit code and high-entropy bootstrap credentials. WHY: this out-of-band handshake must
// match the iOS parser or the clip can't connect. PURE KOTLIN (java.net + java.security) -> the
// build + code logic is JVM-unit-testable (InvocationUrlTest); only the QR bitmap is Android.
// STATUS: URL round-trip + newCode JVM-tested; the domain is a PLACEHOLDER (no App-Clip listing yet).
package com.clipdrop.host

import java.net.URLEncoder
import java.security.SecureRandom
import java.util.Base64

object InvocationUrl {
    // TODO(domain): the Associated-Domains host for the App Clip experience is NOT decided yet
    // (aasa/apple-app-site-association is a placeholder). Set this to the real domain before shipping.
    const val LINK_DOMAIN = "example.invalid"
    const val PATH = "/s"

    /** Percent-encode a query VALUE for a real URI: URLEncoder emits '+' for space, but iOS
     *  URLComponents does NOT decode '+' as space (only %20), so normalize '+' -> %20. A literal '+'
     *  in data is already encoded to %2B by URLEncoder, so this is lossless. */
    private fun enc(v: String): String = URLEncoder.encode(v, "UTF-8").replace("+", "%20")

    fun build(
        ssid: String,
        pass: String,
        host: String,
        port: Int,          // the ClipDrop TCP server port the iPhone dials (NOT BridgeShare's 2999)
        code: String,
        name: String,
        mode: String = "recv",
        n: Int? = null,
        bytes: Long? = null,
        bootstrapPort: Int? = null,
        bootstrapAttempt: String? = null,
        bootstrapSecret: String? = null,
        sessionId: String? = null,   // tap-to-receive session id (piece 3); iOS parser ignores unknown keys
        aware: Boolean = false,      // Wi-Fi Aware + pairing available here (2026-12-09) -> "aw=1", iPhone tries it first
    ): String {
        val sb = StringBuilder("https://$LINK_DOMAIN$PATH?")
        sb.append("ssid=").append(enc(ssid))
        sb.append("&pass=").append(enc(pass))
        sb.append("&host=").append(enc(host))
        sb.append("&port=").append(port)
        sb.append("&code=").append(enc(code))
        sb.append("&name=").append(enc(name))
        sb.append("&mode=").append(enc(mode))
        if (mode == "send") {
            if (n != null) sb.append("&n=").append(n)
            if (bytes != null) sb.append("&bytes=").append(bytes)
        }
        if (bootstrapPort != null && bootstrapAttempt != null && bootstrapSecret != null) {
            sb.append("&bp=").append(bootstrapPort)
            sb.append("&ba=").append(enc(bootstrapAttempt))
            sb.append("&bt=").append(enc(bootstrapSecret))
        }
        if (sessionId != null) sb.append("&sid=").append(enc(sessionId))
        if (aware) sb.append("&aw=1")
        return sb.toString()
    }

    /** A fresh 6-digit one-time code, zero-padded (matches PROTOCOL.md's "HI:<code>"). */
    fun newCode(): String = "%06d".format(SecureRandom().nextInt(1_000_000))

    /** Purpose: mint high-entropy, URL-safe credentials for one authenticated reverse rendezvous.
     * Invocation: ClipDropHostController creates one set per hotspot session.
     * Contract: 16-byte attempt ID + 32-byte HMAC secret; neither value is logged.
     * Verification: length/alphabet checks live in InvocationUrlTest; device transport is UNVERIFIED. */
    fun newBootstrapCredentials(): Pair<String, String> {
        val random = SecureRandom()
        val attempt = ByteArray(16).also(random::nextBytes)
        val secret = ByteArray(32).also(random::nextBytes)
        return attempt.joinToString("") { "%02x".format(it) } to
            Base64.getUrlEncoder().withoutPadding().encodeToString(secret)
    }
}

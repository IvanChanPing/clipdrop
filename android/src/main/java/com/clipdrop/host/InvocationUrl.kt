// InvocationUrl.kt — ClipDrop Android host (Phase 2)
//
// WHAT: builds the App Clip INVOCATION URL the Android side shows as a QR / writes to an NFC tag —
// the iPhone scans it, joins the hotspot, and dials host:port. Keys + defaults are the exact contract
// the iOS `Invocation.swift` parser reads: required ssid/pass/host/port(!=0)/code, optional
// name(default "device")/mode(default "recv")/n/bytes (n & bytes only for mode=send). Also mints the
// 6-digit one-time `code`. WHY: this is the out-of-band handshake that pairs the two phones; it must
// match the iOS parser or the clip can't connect. PURE KOTLIN (java.net + java.security) -> the
// build + code logic is JVM-unit-testable (InvocationUrlTest); only the QR bitmap is Android.
// STATUS: URL round-trip + newCode JVM-tested; the domain is a PLACEHOLDER (no App-Clip listing yet).
package com.clipdrop.host

import java.net.URLEncoder
import java.security.SecureRandom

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
        return sb.toString()
    }

    /** A fresh 6-digit one-time code, zero-padded (matches PROTOCOL.md's "HI:<code>"). */
    fun newCode(): String = "%06d".format(SecureRandom().nextInt(1_000_000))
}

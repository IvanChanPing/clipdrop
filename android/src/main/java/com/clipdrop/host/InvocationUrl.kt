// InvocationUrl.kt — ClipDrop Android host (Phase 2)
//
// WHAT: builds the App Clip INVOCATION URL the Android side shows as a QR / writes to an NFC tag —
// the iPhone scans it, joins the hotspot, and dials host:port. Keys + defaults are the exact contract
// the iOS `Invocation.swift` parser reads: required ssid/pass/host/port(!=0)/code, optional
// name(default "device")/mode(default "recv")/n/bytes plus App Clip reverse fields bp/ba/bt. Also mints
// the 6-digit code and high-entropy bootstrap credentials. WHY: this out-of-band handshake must
// match the iOS parser or the clip can't connect. PURE KOTLIN (java.net + java.security) -> the
// build + code logic is JVM-unit-testable (InvocationUrlTest); only the QR bitmap is Android.
// STATUS: bounded URL round-trip + newCode JVM-tested; deployment requires explicit clipLinkHost configuration.
package com.clipdrop.host

import java.net.URLEncoder
import java.net.URI
import java.net.URLDecoder
import java.security.SecureRandom
import java.util.Base64
import com.bridge.share.BuildConfig

object InvocationUrl {
    val LINK_DOMAIN: String get() = BuildConfig.CLIP_LINK_HOST
    const val PATH = "/s"
    const val MAX_INVOCATION_URL_BYTES = 1024

    /** Purpose: show precisely the QR's direct-connection fields for the icon-launched iPhone app.
     * Invocation: MainActivity.showReceiveQr; one readable line per field, in the iPhone form's order.
     * Contract: decode the canonical URL, preserve spaces/plus/Unicode and leading code zeroes;
     * omit optional summary and reverse-bootstrap secrets. Never send this text to diagnostics.
     * Verification: ManualConnectTextTest compares both modes and encoded special-character values. */
    fun manualConnectText(url: String): String {
        val fields = URI(url).rawQuery.split('&').associate { item ->
            item.substringBefore('=') to URLDecoder.decode(item.substringAfter('='), "UTF-8")
        }
        return listOf("SSID" to "ssid", "Password" to "pass", "Host" to "host",
            "Port" to "port", "Code" to "code", "Mode" to "mode")
            .joinToString("\n") { (label, key) -> "$label: ${fields.getValue(key)}" }
    }

    /** Percent-encode a query VALUE for a real URI: URLEncoder emits '+' for space, but iOS
     *  URLComponents does NOT decode '+' as space (only %20), so normalize '+' -> %20. A literal '+'
     *  in data is already encoded to %2B by URLEncoder, so this is lossless. */
    private fun enc(v: String): String = URLEncoder.encode(v, "UTF-8")
        .replace("+", "%20").replace("*", "%2A")

    /** Purpose: build the one bounded HTTPS session URL shared by ordinary NFC and QR.
     * Invocation: ArmedCredentials and both ClipDropHostController offer paths.
     * Contract: validate decoded bytes before encoding; require explicit website configuration and
     * complete bootstrap credentials; errors contain only field identifiers, never supplied values.
     * Android-relative mode=recv means iPhone sends; send summaries are paired and range checked.
     * Verification: InvocationUrlTest covers canonical formats, bounds, escaping and overflow. */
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
        kind: String? = null,        // mode=send only: "photos" / "videos" when every file is one kind (kindOf); else absent
        linkHost: String = LINK_DOMAIN,
    ): String {
        require(validLinkHost(linkHost)) { "invalid link host configuration" }
        require(validText(ssid) && ssid.toByteArray(Charsets.UTF_8).size in 1..32) { "invalid ssid" }
        require(pass.length in 8..63 && pass.all { it in ' '..'~' }) { "invalid pass" }
        require(privateIPv4(host)) { "invalid host" }
        require(port in 1..65535) { "invalid port" }
        require(code.matches(Regex("[0-9]{6}"))) { "invalid code" }
        require(mode == "recv" || mode == "send") { "invalid mode" }
        require(bootstrapPort != null && bootstrapPort in 1..65535 && bootstrapPort != port) { "invalid bp" }
        require(bootstrapAttempt != null && bootstrapAttempt.matches(Regex("[0-9a-f]{32}"))) { "invalid ba" }
        require(bootstrapSecret != null && canonicalSecret(bootstrapSecret)) { "invalid bt" }
        require(sessionId == null || sessionId.matches(Regex("[0-9a-f]{16}"))) { "invalid sid" }
        if (mode == "send") {
            require(n != null && n > 0) { "invalid n" }
            require(bytes != null && bytes >= 0) { "invalid bytes" }
            require(kind == null || kind in listOf("photos", "videos", "files")) { "invalid kind" }
        } else {
            require(n == null && bytes == null && kind == null) { "invalid receive summary" }
        }
        val displayName = boundedName(name)
        val sb = StringBuilder("https://$linkHost$PATH?")
        sb.append("ssid=").append(enc(ssid))
        sb.append("&pass=").append(enc(pass))
        sb.append("&host=").append(enc(host))
        sb.append("&port=").append(port)
        sb.append("&code=").append(enc(code))
        sb.append("&name=").append(enc(displayName))
        sb.append("&mode=").append(enc(mode))
        if (mode == "send") {
            if (n != null) sb.append("&n=").append(n)
            if (bytes != null) sb.append("&bytes=").append(bytes)
            if (kind != null) sb.append("&kind=").append(enc(kind))
        }
        if (bootstrapPort != null && bootstrapAttempt != null && bootstrapSecret != null) {
            sb.append("&bp=").append(bootstrapPort)
            sb.append("&ba=").append(enc(bootstrapAttempt))
            sb.append("&bt=").append(enc(bootstrapSecret))
        }
        if (sessionId != null) sb.append("&sid=").append(enc(sessionId))
        if (aware) sb.append("&aw=1")
        return sb.toString().also {
            require(it.toByteArray(Charsets.US_ASCII).size <= MAX_INVOCATION_URL_BYTES) { "invocation too long" }
        }
    }

    /** Purpose: validate the configured public DNS authority without accepting a URL or IP literal.
     * Invocation: build before publication. Contract: lowercase ASCII labels, <=63 total bytes,
     * rejects the old example.com/invalid placeholders; fixture hosts are supplied explicitly by tests.
     * Verification: InvocationUrlTest configuration cases. */
    fun validLinkHost(host: String): Boolean = host.length in 1..63 &&
        host.contains('.') && host.split('.').all {
            it.matches(Regex("[a-z0-9](?:[a-z0-9-]*[a-z0-9])?"))
        } && !host.all { it in '0'..'9' || it == '.' } &&
        host != "example.com" && !host.endsWith(".example.com") &&
        !host.endsWith(".invalid") && !host.endsWith(".localhost") && host != "localhost"

    private fun validText(text: String): Boolean = Charsets.UTF_8.newEncoder().canEncode(text) &&
        text.codePoints().noneMatch { Character.isISOControl(it) }

    private fun privateIPv4(host: String): Boolean {
        val parts = host.split('.')
        if (parts.size != 4) return false
        val octets = parts.map {
            if (!it.matches(Regex("0|[1-9][0-9]{0,2}"))) return false
            it.toInt().also { n -> if (n > 255) return false }
        }
        return octets[0] == 10 || octets[0] == 172 && octets[1] in 16..31 ||
            octets[0] == 192 && octets[1] == 168
    }

    private fun canonicalSecret(value: String): Boolean {
        if (!value.matches(Regex("[A-Za-z0-9_-]{43}"))) return false
        val decoded = Base64.getUrlDecoder().decode(value)
        return decoded.size == 32 && Base64.getUrlEncoder().withoutPadding().encodeToString(decoded) == value
    }

    private fun boundedName(name: String): String {
        require(Charsets.UTF_8.newEncoder().canEncode(name)) { "invalid name" }
        val clean = name.codePoints().filter { !Character.isISOControl(it) }.toArray()
        val result = StringBuilder()
        var size = 0
        for (scalar in clean) {
            val text = String(Character.toChars(scalar))
            val count = text.toByteArray(Charsets.UTF_8).size
            if (size + count > 64) break
            result.append(text)
            size += count
        }
        return result.toString().ifEmpty { "device" }
    }

    /** Purpose: sum offer sizes before building a send URL without wrapping Long.
     * Invocation: host-controller send offer. Contract: reject negative sizes/overflow with no data values.
     * Verification: InvocationUrlTest covers zero, Long.MAX_VALUE and overflow. */
    fun totalBytes(sizes: List<Long>): Long = sizes.fold(0L) { total, size ->
        require(size >= 0 && total <= Long.MAX_VALUE - size) { "invalid bytes" }
        total + size
    }

    /** The link's `kind` for the iPhone's offer label (2026-12-09, "make it match"): "photos" when every MIME is
     *  image/x, "videos" when every MIME is video/x, else null = "files" on the iPhone (also what an iPhone
     *  shows for an older link without `kind`). Same rule as iOS FlowItemKind.of(mimes:). */
    fun kindOf(mimes: List<String?>): String? {
        val m = mimes.map { it?.lowercase().orEmpty() }
        return when {
            m.isEmpty() -> null
            m.all { it.startsWith("image/") } -> "photos"
            m.all { it.startsWith("video/") } -> "videos"
            else -> null
        }
    }

    /** A fresh 6-digit one-time code, zero-padded (matches PROTOCOL.md's "HI:<code>"). */
    fun newCode(): String = SecureRandom().nextInt(1_000_000).toString().padStart(6, '0')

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

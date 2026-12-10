// InvocationUrlTest.kt — JVM unit tests for the invocation-URL builder (Phase 2 gate)
//
// WHAT: proves InvocationUrl.build produces a URL whose keys/values survive percent-encoding and
// decode back to the exact inputs (matching iOS Invocation.swift's URLComponents parse), that `mode`
// defaults to recv, that n/bytes appear ONLY for mode=send, and that newCode() is always 6 digits.
// WHY: the URL is the cross-platform handshake contract; a mis-encoded SSID/PSK breaks the pairing.
// Run: ./gradlew testDebugUnitTest --tests 'com.clipdrop.host.*'.
package com.clipdrop.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Test
import java.net.URLDecoder
import java.util.Locale

class InvocationUrlTest {
    // Inert cross-language fixtures; no deployment host or session credentials.
    private fun build(
        ssid: String = "DIRECT-ab-Pixel8", pass: String = "A1b2C3d4E5f6",
        host: String = "192.168.49.1", port: Int = 52171, code: String = "000123",
        name: String = "Pixel 8", mode: String = "recv", n: Int? = null, bytes: Long? = null,
        bootstrapPort: Int? = 52172, bootstrapAttempt: String? = "00112233445566778899aabbccddeeff",
        bootstrapSecret: String? = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
        sessionId: String? = null, aware: Boolean = false, kind: String? = null,
        linkHost: String = "clipdrop.example",
    ) = InvocationUrl.build(ssid, pass, host, port, code, name, mode, n, bytes,
        bootstrapPort, bootstrapAttempt, bootstrapSecret, sessionId, aware, kind, linkHost)

    /** Parse "k=v&k=v" query values the way iOS URLComponents does (percent-decoding, %20 -> space). */
    private fun query(url: String): Map<String, String> =
        url.substringAfter('?').split('&').associate {
            val k = it.substringBefore('=')
            k to URLDecoder.decode(it.substringAfter('='), "UTF-8")
        }

    @Test fun roundTripsTrickyValues() {
        val url = build(
            ssid = "My Net & Café 🚀", pass = "p@ss w/+&=", host = "192.168.43.1",
            port = 9999, code = "428913", name = "Pixel 8 Pro",
        )
        val q = query(url)
        assertEquals("My Net & Café 🚀", q["ssid"])
        assertEquals("p@ss w/+&=", q["pass"])
        assertEquals("192.168.43.1", q["host"])
        assertEquals("9999", q["port"])
        assertEquals("428913", q["code"])
        assertEquals("Pixel 8 Pro", q["name"])
        assertEquals("recv", q["mode"])                     // default
        assertFalse("n absent unless send", q.containsKey("n"))
        assertFalse("bytes absent unless send", q.containsKey("bytes"))
        assertTrue(url.startsWith("https://clipdrop.example/s?"))
    }

    @Test fun sendModeCarriesCountAndBytes() {
        val url = build(mode = "send", n = 3, bytes = 12_345_678L)
        val q = query(url)
        assertEquals("send", q["mode"])
        assertEquals("3", q["n"])
        assertEquals("12345678", q["bytes"])
    }

    @Test fun kindIsSentOnlyForOneKindSendBatches() {   // 2026-12-09 "make it match"
        assertEquals("photos", InvocationUrl.kindOf(listOf("image/png", "IMAGE/JPEG")))
        assertEquals("videos", InvocationUrl.kindOf(listOf("video/mp4")))
        assertEquals(null, InvocationUrl.kindOf(listOf("image/png", "application/octet-stream")))
        assertEquals(null, InvocationUrl.kindOf(listOf("image/png", null)))
        assertEquals(null, InvocationUrl.kindOf(emptyList()))
        val send = query(build(mode = "send", n = 2, bytes = 5, kind = "photos"))
        assertEquals("photos", send["kind"])
        val recv = query(build())
        assertFalse("kind only for mode=send", recv.containsKey("kind"))
        assertThrows(IllegalArgumentException::class.java) { build(kind = "photos") }
    }

    @Test fun newCodeIsSixDigits() {
        repeat(200) {
            val c = InvocationUrl.newCode()
            assertEquals(6, c.length)
            assertTrue(c.all { ch -> ch in '0'..'9' })
        }
    }

    @Test fun reverseBootstrapFieldsArePresentAndHighEntropySized() {
        val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
        val q = query(build(
            "s", "password", "192.168.43.1", 9999, "000001", "d",
            bootstrapPort = 8181, bootstrapAttempt = attempt, bootstrapSecret = secret,
        ))
        assertEquals("8181", q["bp"])
        assertEquals(32, q["ba"]?.length)
        assertEquals(16, q["ba"]?.chunked(2)?.size)
        assertEquals(32, java.util.Base64.getUrlDecoder().decode(q["bt"]).size)
    }

    @Test fun crossLanguageFixtureAndKeyOrder() {
        assertEquals("https://clipdrop.example/s?ssid=DIRECT-ab-Pixel8&pass=A1b2C3d4E5f6&host=192.168.49.1" +
            "&port=52171&code=000123&name=Pixel%208&mode=recv&bp=52172" +
            "&ba=00112233445566778899aabbccddeeff&bt=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA" +
            "&sid=0123456789abcdef", build(sessionId = "0123456789abcdef"))
        assertEquals(listOf("ssid","pass","host","port","code","name","mode","n","bytes","kind",
            "bp","ba","bt","sid","aw"), query(build(mode = "send", n = 3, bytes = 0, kind = "photos",
            sessionId = "0123456789abcdef", aware = true)).keys.toList())
    }

    @Test fun boundsAndEncodingUseUtf8BytesAndCompleteScalars() {
        val q = query(build(ssid = "🚀".repeat(8), pass = " ".repeat(63), name = "🚀".repeat(17)))
        assertEquals("🚀".repeat(8), q["ssid"])
        assertEquals(" ".repeat(63), q["pass"])
        assertEquals("🚀".repeat(16), q["name"])
        assertEquals("device", query(build(name = "\u0001"))["name"])
        val escaped = build(ssid = " +&=%#*~", name = "é".repeat(33))
        assertTrue(escaped.contains("ssid=%20%2B%26%3D%25%23%2A"))
        assertFalse(escaped.contains("+"))
        assertEquals("é".repeat(32), query(escaped)["name"])
        val maximal = build(ssid = "&".repeat(32), pass = "=".repeat(63), name = "#".repeat(64),
            mode = "send", n = Int.MAX_VALUE, bytes = Long.MAX_VALUE, kind = "photos",
            sessionId = "0123456789abcdef", aware = true, linkHost = "a".repeat(59) + ".com")
        assertTrue(maximal.toByteArray(Charsets.UTF_8).size <= InvocationUrl.MAX_INVOCATION_URL_BYTES)
        assertEquals("0", query(build(mode = "send", n = 1, bytes = 0))["bytes"])
    }

    @Test fun rejectsInvalidFieldFormatsWithoutEchoingInput() {
        val invalid = listOf<() -> String>(
            { build(linkHost = "") }, { build(linkHost = "https://clipdrop.example") },
            { build(linkHost = "Clipdrop.example") }, { build(linkHost = "192.168.1.1") },
            { build(linkHost = "a".repeat(60) + ".com") }, { build(linkHost = "-a.example") },
            { build(ssid = "") }, { build(ssid = "🚀".repeat(9)) }, { build(ssid = "a\u0000") },
            { build(ssid = "\uD800") }, { build(pass = "short") }, { build(pass = "é".repeat(8)) },
            { build(pass = "x".repeat(64)) }, { build(pass = "1234567\n") },
            { build(host = "8.8.8.8") }, { build(host = "127.0.0.1") }, { build(host = "169.254.1.1") },
            { build(host = "192.168.049.1") }, { build(host = "172.32.0.1") }, { build(host = "::1") },
            { build(port = 0) }, { build(port = 65536) }, { build(code = "١٢٣٤٥٦") },
            { build(code = "12345") }, { build(mode = "other") }, { build(n = 1) },
            { build(mode = "send", n = 1) }, { build(mode = "send", n = 0, bytes = 1) },
            { build(mode = "send", n = 1, bytes = -1) },
            { build(mode = "send", n = 1, bytes = 1, kind = "other") },
            { build(bootstrapPort = null) }, { build(bootstrapPort = 52171) },
            { build(bootstrapPort = 65536) }, { build(bootstrapAttempt = "A".repeat(32)) },
            { build(bootstrapSecret = "A".repeat(42) + "B") }, { build(sessionId = "ABC") },
        )
        invalid.forEach { action -> assertThrows(IllegalArgumentException::class.java) { action() } }
    }

    @Test fun privateRangesAndBoundaryPorts() {
        listOf("10.0.0.1", "172.16.0.1", "172.31.255.255", "192.168.0.1").forEach {
            assertEquals(it, query(build(host = it, port = 1, bootstrapPort = 65535))["host"])
        }
    }

    @Test fun codeIsAsciiInNonLatinLocaleAndSumCannotOverflow() {
        val saved = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("ar"))
            repeat(50) { assertTrue(InvocationUrl.newCode().matches(Regex("[0-9]{6}"))) }
        } finally { Locale.setDefault(saved) }
        assertEquals(Long.MAX_VALUE, InvocationUrl.totalBytes(listOf(0, Long.MAX_VALUE)))
        assertThrows(IllegalArgumentException::class.java) { InvocationUrl.totalBytes(listOf(Long.MAX_VALUE, 1)) }
        assertThrows(IllegalArgumentException::class.java) { InvocationUrl.totalBytes(listOf(-1)) }
    }

    /** Purpose: exercise the existing QR encoder's ZXing contract without Android Bitmap stubs.
     * Invocation: unit suite, fixture and full-budget URL at 220/440 pixel panels.
     * Contract: same UTF-8/M/one-module-margin settings as QrEncoder; decode the raster through
     * ZXing's documented PURE_BARCODE path for aligned generated images.
     * Verification: raster round-trip only; default detector rejected one fixture, so this does
     * not establish physical camera/display scan reliability (see CLIP_URL_RESULT.md). */
    @Test fun qrMatrixRoundTripsTheExactSessionAndFullBudget() {
        val regular = build()
        val prefix = regular + "&future="
        val maximal = prefix + "x".repeat(InvocationUrl.MAX_INVOCATION_URL_BYTES - prefix.length)
        val hints = mapOf(
            com.google.zxing.EncodeHintType.MARGIN to 1,
            com.google.zxing.EncodeHintType.ERROR_CORRECTION to com.google.zxing.qrcode.decoder.ErrorCorrectionLevel.M,
            com.google.zxing.EncodeHintType.CHARACTER_SET to "UTF-8",
        )
        for (url in listOf(regular, maximal)) {
            for (size in listOf(220, 440)) {
                val matrix = com.google.zxing.qrcode.QRCodeWriter().encode(
                    url, com.google.zxing.BarcodeFormat.QR_CODE, size, size, hints)
                val pixels = IntArray(size * size) { index ->
                    if (matrix.get(index % size, index / size)) 0xff000000.toInt() else 0xffffffff.toInt()
                }
                val image = com.google.zxing.BinaryBitmap(com.google.zxing.common.HybridBinarizer(
                    com.google.zxing.RGBLuminanceSource(size, size, pixels)))
                val decoded = com.google.zxing.qrcode.QRCodeReader().decode(image,
                    mapOf(com.google.zxing.DecodeHintType.PURE_BARCODE to true))
                assertEquals(url, decoded.text)
            }
        }
    }
}

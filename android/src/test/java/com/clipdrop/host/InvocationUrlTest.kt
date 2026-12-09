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
import org.junit.Test
import java.net.URLDecoder

class InvocationUrlTest {
    /** Parse "k=v&k=v" query values the way iOS URLComponents does (percent-decoding, %20 -> space). */
    private fun query(url: String): Map<String, String> =
        url.substringAfter('?').split('&').associate {
            val k = it.substringBefore('=')
            k to URLDecoder.decode(it.substringAfter('='), "UTF-8")
        }

    @Test fun roundTripsTrickyValues() {
        val url = InvocationUrl.build(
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
        assertTrue(url.startsWith("https://${InvocationUrl.LINK_DOMAIN}/s?"))
    }

    @Test fun sendModeCarriesCountAndBytes() {
        val url = InvocationUrl.build("s", "p", "h", 9999, "000001", "d", mode = "send", n = 3, bytes = 12_345_678L)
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
        val send = query(InvocationUrl.build("s", "p", "h", 9999, "000001", "d", mode = "send", n = 2, bytes = 5, kind = "photos"))
        assertEquals("photos", send["kind"])
        val recv = query(InvocationUrl.build("s", "p", "h", 9999, "000001", "d", kind = "photos"))
        assertFalse("kind only for mode=send", recv.containsKey("kind"))
    }

    @Test fun newCodeIsSixDigits() {
        repeat(200) {
            val c = InvocationUrl.newCode()
            assertEquals(6, c.length)
            assertTrue(c.all { ch -> ch.isDigit() })
        }
    }

    @Test fun reverseBootstrapFieldsArePresentAndHighEntropySized() {
        val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
        val q = query(InvocationUrl.build(
            "s", "p", "192.168.43.1", 9999, "000001", "d",
            bootstrapPort = 8181, bootstrapAttempt = attempt, bootstrapSecret = secret,
        ))
        assertEquals("8181", q["bp"])
        assertEquals(32, q["ba"]?.length)
        assertEquals(16, q["ba"]?.chunked(2)?.size)
        assertEquals(32, java.util.Base64.getUrlDecoder().decode(q["bt"]).size)
    }
}

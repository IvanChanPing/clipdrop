package com.clipdrop.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.URI
import java.net.URLDecoder
import java.security.SecureRandom

/** Tap-to-receive credentials: what goes in the NFC tag before the tap (piece 3, 2026-12-09). */
class ArmedCredentialsTest {

    private fun query(url: String): Map<String, String> =
        URI(url).rawQuery.split("&").associate {
            val (k, v) = it.split("=", limit = 2)
            k to URLDecoder.decode(v, "UTF-8")
        }

    @Test fun networkNameFollowsWifiDirectRule() {
        repeat(200) {
            val c = ArmedCredentials.mint("Pixel 8 Pro")
            assertTrue(c.ssid, c.ssid.matches(Regex("^DIRECT-[A-Za-z0-9]{2}-[A-Za-z0-9-]+$")))
            assertTrue(c.ssid.length <= 32)
            assertTrue(c.ssid.startsWith("DIRECT-") && c.ssid.endsWith("-Pixel-8-Pro"))
        }
    }

    @Test fun longOrOddDeviceNamesStayWithin32AsciiChars() {
        val r = SecureRandom()
        val long = ArmedCredentials.networkName("Samsung Galaxy S24 Ultra Enterprise Edition", r)
        assertTrue(long.length <= 32)
        assertFalse(long.endsWith("-"))
        assertTrue(ArmedCredentials.networkName("Ünïcødé ✨", r).matches(Regex("^DIRECT-[A-Za-z0-9]{2}-[A-Za-z0-9-]+$")))
        assertTrue(ArmedCredentials.networkName("   ", r).endsWith("-ClipDrop"))
    }

    @Test fun passphrasePortsAndSessionId() {
        val c = ArmedCredentials.mint("OnePlus 12")
        assertTrue(c.passphrase.matches(Regex("^[A-Za-z0-9]{12}$")))
        assertTrue(c.port in 40000..59999 && c.bootstrapPort in 40000..59999)
        assertNotEquals(c.port, c.bootstrapPort)
        assertTrue(c.sessionId.matches(Regex("^[0-9a-f]{16}$")))
        assertEquals("192.168.49.1", c.host)
    }

    @Test fun invocationUrlCarriesTheSessionAndThePresetNetwork() {
        val c = ArmedCredentials.mint("OnePlus 12")
        val q = query(c.invocationUrl("clipdrop.example"))
        assertEquals(c.ssid, q["ssid"])
        assertEquals(c.passphrase, q["pass"])
        assertEquals("192.168.49.1", q["host"])
        assertEquals(c.port.toString(), q["port"])
        assertEquals(c.code, q["code"])
        assertEquals("recv", q["mode"])
        assertEquals(c.bootstrapPort.toString(), q["bp"])
        assertEquals(c.bootstrapAttempt, q["ba"])
        assertEquals(c.bootstrapSecret, q["bt"])
        assertEquals(c.sessionId, q["sid"])
    }

    @Test fun toStringNeverLeaksSecrets() {
        val c = ArmedCredentials.mint("OnePlus 12")
        val s = c.toString()
        assertFalse(s.contains(c.passphrase))
        assertFalse(s.contains(c.bootstrapSecret))
        assertFalse(s.contains("code"))
    }

    @Test fun everyArmGetsFreshValues() {
        val a = ArmedCredentials.mint("x")
        val b = ArmedCredentials.mint("x")
        assertNotEquals(a.sessionId, b.sessionId)
        assertNotEquals(a.passphrase, b.passphrase)
        assertNotEquals(a.bootstrapSecret, b.bootstrapSecret)
    }

    @Test fun wifiAwareFlagIsInTheTagOnlyWhenSupported() {
        assertEquals("1", query(ArmedCredentials.mint("x", aware = true).invocationUrl("clipdrop.example"))["aw"])
        assertFalse(query(ArmedCredentials.mint("x").invocationUrl("clipdrop.example")).containsKey("aw"))
    }
}

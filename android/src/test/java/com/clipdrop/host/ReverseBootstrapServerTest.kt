package com.clipdrop.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Golden-vector coverage for the authenticated App Clip reverse-rendezvous envelope. */
class ReverseBootstrapServerTest {
    private fun hex(value: String): ByteArray =
        value.chunked(2).map { it.toInt(16).toByte() }.toByteArray()

    @Test fun authenticatesExactCrossPlatformVectorAndRejectsTampering() {
        val attempt = hex("00112233445566778899aabbccddeeff")
        val secret = ByteArray(32) { 0x5a }
        val body = hex("4344423000112233445566778899aabbccddeeffa8ca" +
            "7f3a1960066c23cc9d6c6a0b4d9ffa4209a6ec6c23fee2c4668e92ee13c63380")
        assertEquals(43210, authenticateBootstrapEnvelope(body, attempt, secret))
        assertNull(authenticateBootstrapEnvelope(body.clone().also { it[21] = 0 }, attempt, secret))
        assertNull(authenticateBootstrapEnvelope(body, ByteArray(16), secret))
    }
}

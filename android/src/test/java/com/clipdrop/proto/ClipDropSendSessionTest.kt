package com.clipdrop.proto

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicBoolean

/** Host-only byte tests for the v0 Android-to-iPhone receive sub-mode. */
class ClipDropSendSessionTest {
    private fun frame(bytes: ByteArray): ByteArray = ByteArrayOutputStream().also {
        FrameIO.writeFrame(it, bytes)
    }.toByteArray()

    @Test fun happyPathEmitsMetaRawDoneAndRequiresFinalOk() {
        val claim = AtomicBoolean(false)
        val file = OutgoingFile("a.txt", "text/plain", 3) { ByteArrayInputStream("abc".toByteArray()) }
        val input = ByteArrayInputStream(frame("HI:123456".toByteArray()) + frame("OK".toByteArray()))
        val output = ByteArrayOutputStream()
        val result = ClipDropSendSession("123456", listOf(file), claim).handle(input, output, "test")
        assertFalse(result)
        val wire = ByteArrayInputStream(output.toByteArray())
        assertEquals("OK", String(FrameIO.readFrame(wire)))
        val meta = JSONObject(String(FrameIO.readFrame(wire)))
        assertEquals(0, meta.getInt("index")); assertEquals(1, meta.getInt("count"))
        assertEquals("abc", String(FrameIO.readExact(wire, 3)))
        assertEquals(0L, FrameIO.readLen(wire))
        assertTrue(claim.get())
    }

    @Test fun badCodeDoesNotConsumeOffer() {
        val claim = AtomicBoolean(false)
        val output = ByteArrayOutputStream()
        val rejected = ClipDropSendSession("123456", emptyList(), claim).handle(
            ByteArrayInputStream(frame("HI:000000".toByteArray())), output, "test")
        assertTrue(rejected)
        assertEquals("ERR:badcode", String(FrameIO.readFrame(ByteArrayInputStream(output.toByteArray()))))
        assertFalse(claim.get())
    }
}

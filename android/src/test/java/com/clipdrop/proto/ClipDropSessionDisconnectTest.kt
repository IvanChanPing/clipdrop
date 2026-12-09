// ClipDropSessionDisconnectTest.kt — the receive session must always report its result (2026-12-09)
//
// WHAT: regression tests for the Android emulator finding of 2026-12-09 (run 48395286504): when the iPhone hangs up
// before the Android user taps Accept, the session's late "OK" write succeeds (first write to a closed peer), the
// next read fails, the error-reply write then throws (JDK-4493377: only the second write to a closed peer fails),
// and the exception escaped ClipDropSession.handle() -> onSessionResult never fired -> ClipDropService stayed on
// "Receiving…" and never re-armed. Also: a consent that timed out is reported as "timeout", not "declined".
// Run: ./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.ClipDropSessionDisconnectTest'.
package com.clipdrop.proto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.net.InetAddress
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class ClipDropSessionDisconnectTest {
    private val code = "428913"

    private fun tmpDir(tag: String): File =
        File(System.getProperty("java.io.tmpdir"), "clipdrop_${tag}_${System.nanoTime()}").apply { mkdirs() }

    private class Result : ClipDropSession.Events {
        val done = CountDownLatch(1)
        @Volatile var ok: Boolean? = null
        @Volatile var error: String? = null
        override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
            this.ok = ok; this.error = error; done.countDown()
        }
    }

    @Test fun senderLeavesBeforeAccept_resultIsStillReported() {
        val clientClosed = CountDownLatch(1)
        // Accept only after the "iPhone" is gone, like a user tapping Accept too late.
        val lateAccept = object : ConsentGate {
            override fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean {
                clientClosed.await(5, TimeUnit.SECONDS)
                Thread.sleep(200)
                return true
            }
        }
        val result = Result()
        val srv = ClipDropServer(0) { ClipDropSession(code, DirectoryFileSink(tmpDir("late")), lateAccept, result) }
        val port = srv.start(InetAddress.getByName("127.0.0.1"))
        try {
            Socket("127.0.0.1", port).use { s ->
                FrameIO.writeFrame(s.getOutputStream(), "HI:$code".toByteArray(Charsets.UTF_8))
            }
            clientClosed.countDown()
            assertTrue("onSessionResult must fire even though the sender is gone", result.done.await(10, TimeUnit.SECONDS))
            assertEquals(false, result.ok)
        } finally { srv.stop() }
    }
    @Test fun noAnswer_isReportedAsTimeout_wireStillDeclined() {
        val expired = object : ConsentGate {
            override fun awaitConsent(senderName: String?, timeoutMs: Long) = false
            override fun timedOut() = true
        }
        val result = Result()
        val srv = ClipDropServer(0) { ClipDropSession(code, DirectoryFileSink(tmpDir("expired")), expired, result) }
        val port = srv.start(InetAddress.getByName("127.0.0.1"))
        try {
            Socket("127.0.0.1", port).use { s ->
                s.soTimeout = 10_000
                FrameIO.writeFrame(s.getOutputStream(), "HI:$code".toByteArray(Charsets.UTF_8))
                assertEquals("ERR:declined", String(FrameIO.readFrame(s.getInputStream()), Charsets.UTF_8))
            }
            assertTrue(result.done.await(10, TimeUnit.SECONDS))
            assertEquals("timeout", result.error)
        } finally { srv.stop() }
    }

    @Test fun latchGate_timedOutOnlyWhenNobodyAnswered() {
        val g1 = LatchConsentGate()
        assertFalse(g1.awaitConsent(null, 20))
        assertTrue(g1.timedOut())
        val g2 = LatchConsentGate(); g2.decline()
        assertFalse(g2.awaitConsent(null, 20))
        assertFalse(g2.timedOut())
        val g3 = LatchConsentGate(); g3.accept()
        assertTrue(g3.awaitConsent(null, 20))
        assertFalse(g3.timedOut())
    }
}

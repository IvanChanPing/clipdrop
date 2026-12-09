package com.clipdrop.proto

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * 2026-12-09: the receive card's stop button cancels by stopping the controller, which must END a transfer
 * that is in progress — ClipDropServer.stop() now closes the live session socket, not only the listener.
 */
class ClipDropServerStopTest {

    @Test fun stopEndsASessionThatIsStillReading() {
        val reading = CountDownLatch(1)
        val ended = CountDownLatch(1)
        val server = ClipDropServer(0) {
            object : SocketSession {
                override fun handle(inp: InputStream, out: OutputStream, remote: String): Boolean {
                    try {
                        reading.countDown()
                        inp.read()          // blocks: the client never sends anything
                    } catch (_: Exception) {
                        // closed by stop() -> expected
                    } finally {
                        ended.countDown()
                    }
                    return false
                }
            }
        }
        val port = server.start(InetAddress.getLoopbackAddress())
        Socket(InetAddress.getLoopbackAddress(), port).use {
            assertTrue("session never started", reading.await(5, TimeUnit.SECONDS))
            server.stop()
            assertTrue("stop() left the live session running", ended.await(5, TimeUnit.SECONDS))
        }
    }
}

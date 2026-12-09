// ClipDropServer.kt — ClipDrop Android receiver core (PROTOCOL.md v0 listener)
//
// WHAT: a single blocking ServerSocket accept loop that runs one SocketSession per connection
// (single-threaded, mirroring reference_receiver.py's listen(1)). The listener SURVIVES a bad-code /
// ERR session so the legitimate sender can always reconnect and retry (PROTOCOL.md). WHY: the
// on-device TCP entry point the iPhone App Clip dials into after joining the hotspot; also the thing
// the JVM interop test drives with tools/mimic_sender.py. `sessionFactory` returns a FRESH session
// (receiver or one-shot sender) per connection. PURE KOTLIN (java.net). No Android imports so it runs
// under JVM unit tests. STATUS: JVM-tested; on-device accept path UNVERIFIED (no phone here).
package com.clipdrop.proto

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket

class ClipDropServer(
    private val port: Int,                       // 0 = ephemeral; the bound port is returned by start()
    private val sessionFactory: () -> SocketSession,
) {
    @Volatile private var running = false
    private var server: ServerSocket? = null
    /** The live session socket; stop() closes it so a user cancel/teardown really ends the transfer (2026-12-09). */
    @Volatile private var current: java.net.Socket? = null

    /** Bind + spawn the daemon accept thread; returns the actually-bound port. */
    fun start(bindAddr: InetAddress? = null): Int {
        val ss = ServerSocket()
        ss.reuseAddress = true
        ss.bind(InetSocketAddress(bindAddr ?: InetAddress.getByName("0.0.0.0"), port))
        server = ss
        running = true
        Thread({ acceptLoop(ss) }, "clipdrop-accept").apply { isDaemon = true; start() }
        return ss.localPort
    }

    private fun acceptLoop(ss: ServerSocket) {
        while (running) {
            val sock = try {
                ss.accept()
            } catch (e: Exception) {
                if (running) continue else break   // close() during accept() -> exit
            }
            current = sock
            if (!running) { try { sock.close() } catch (_: Exception) {}; break }
            try {
                sock.soTimeout = ClipDropProtocol.READ_TIMEOUT_MS
                sock.tcpNoDelay = true
                val remote = sock.remoteSocketAddress?.toString() ?: "?"
                sessionFactory().handle(
                    BufferedInputStream(sock.getInputStream()),
                    BufferedOutputStream(sock.getOutputStream()),
                    remote,
                )
            } catch (e: Exception) {
                // connection-level error — the listener stays up (bad-code/short/timeout are per-connection)
            } finally {
                current = null
                try { sock.close() } catch (_: Exception) {}
            }
        }
    }

    fun stop() {
        running = false
        try { server?.close() } catch (_: Exception) {}
        try { current?.close() } catch (_: Exception) {}
    }
}

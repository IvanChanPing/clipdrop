package com.clipdrop.host

import com.clipdrop.proto.ClipDropProtocol
import com.clipdrop.proto.SocketSession
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.Base64
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Purpose: one-shot authenticated HTTP rendezvous that makes Android dial the App Clip's TCP listener.
 * Invocation: ClipDropHostController starts it beside the legacy inbound ClipDropServer and publishes
 * its port/attempt/secret in the App Clip invocation URL.
 * Contract: accepts only POST /clipdrop/v0/bootstrap with the fixed 54-byte CDB0 envelope, validates
 * HMAC-SHA256, attempt ID, and atomic one-use, replies 202, then connects to
 * the HTTP peer address at the authenticated listener port and runs the selected protocol-v0 direction.
 * All socket work stays on daemon threads; invalid requests receive an error and cannot consume the token.
 * Verification: pure envelope verification is host-testable; Android hotspot routing is device-UNVERIFIED.
 */
class ReverseBootstrapServer(
    attemptHex: String,
    secretBase64URL: String,
    private val sessionFactory: () -> SocketSession,
    private val onError: (String) -> Unit = {},
) {
    private val expectedAttempt = attemptHex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private val secret = Base64.getUrlDecoder().decode(secretBase64URL)
    private val consumed = AtomicBoolean(false)
    @Volatile private var running = false
    private var server: ServerSocket? = null
    /** The live reverse session socket; stop() closes it (user cancel / teardown, 2026-12-09). */
    @Volatile private var active: Socket? = null

    /** [port] 0 = ephemeral (classic flow); tap-to-receive passes the port already written into the tag. */
    fun start(port: Int = 0): Int {
        check(expectedAttempt.size == 16 && secret.size == 32)
        val socket = ServerSocket().apply { reuseAddress = true; bind(InetSocketAddress(port)) }
        server = socket
        running = true
        Thread({ acceptLoop(socket) }, "clipdrop-bootstrap-accept").apply { isDaemon = true; start() }
        return socket.localPort
    }

    fun stop() {
        running = false
        try { server?.close() } catch (_: Exception) {}
        try { active?.close() } catch (_: Exception) {}
    }

    private fun acceptLoop(serverSocket: ServerSocket) {
        while (running && !consumed.get()) {
            val client = try { serverSocket.accept() } catch (_: Exception) { break }
            handle(client)
        }
    }

    private fun handle(client: Socket) {
        try {
            client.use { http ->
                http.soTimeout = 8_000
                val input = BufferedInputStream(http.getInputStream())
                val header = readHeader(input) ?: return@use respond(http, 400, "Bad Request")
                val lines = header.toString(Charsets.ISO_8859_1).split("\r\n")
                if (lines.firstOrNull() != "POST /clipdrop/v0/bootstrap HTTP/1.1") {
                    return@use respond(http, 404, "Not Found")
                }
                val length = lines.drop(1).firstNotNullOfOrNull { line ->
                    val split = line.indexOf(':')
                    if (split > 0 && line.substring(0, split).equals("Content-Length", true))
                        line.substring(split + 1).trim().toIntOrNull() else null
                }
                if (length != ENVELOPE_SIZE) return@use respond(http, 400, "Bad Request")
                val body = readExact(input, length) ?: return@use respond(http, 400, "Bad Request")
                val listenerPort = authenticate(body) ?: return@use respond(http, 403, "Forbidden")
                if (!consumed.compareAndSet(false, true)) return@use respond(http, 409, "Consumed")
                respond(http, 202, "Accepted")
                stop()
                runSession(http.inetAddress.hostAddress, listenerPort)
            }
        } catch (_: Exception) {
            // Per-request failure; the token remains usable unless authentication already consumed it.
            if (consumed.get()) onError("Authenticated reverse connection failed")
        }
    }

    internal fun authenticate(body: ByteArray): Int? =
        authenticateBootstrapEnvelope(body, expectedAttempt, secret)

    private fun runSession(host: String, port: Int) {
        val socket = Socket()
        active = socket
        try {
            socket.connect(InetSocketAddress(host, port), 8_000)
            socket.soTimeout = ClipDropProtocol.READ_TIMEOUT_MS
            socket.tcpNoDelay = true
            sessionFactory().handle(
                BufferedInputStream(socket.getInputStream()),
                BufferedOutputStream(socket.getOutputStream()),
                socket.remoteSocketAddress?.toString() ?: host,
            )
        } finally {
            active = null
            try { socket.close() } catch (_: Exception) {}
        }
    }

    private fun readHeader(input: BufferedInputStream): ByteArray? {
        val out = ByteArrayOutputStream()
        var matched = 0
        while (out.size() < MAX_HEADER_BYTES) {
            val byte = input.read()
            if (byte < 0) return null
            out.write(byte)
            matched = if (byte == HEADER_END[matched].toInt()) matched + 1 else if (byte == '\r'.code) 1 else 0
            if (matched == HEADER_END.size) return out.toByteArray()
        }
        return null
    }

    private fun readExact(input: BufferedInputStream, length: Int): ByteArray? {
        val body = ByteArray(length)
        var offset = 0
        while (offset < length) {
            val count = input.read(body, offset, length - offset)
            if (count < 0) return null
            offset += count
        }
        return body
    }

    private fun respond(socket: Socket, code: Int, reason: String) {
        val bytes = "HTTP/1.1 $code $reason\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
            .toByteArray(Charsets.ISO_8859_1)
        socket.getOutputStream().apply { write(bytes); flush() }
    }

    companion object {
        private val MAGIC = "CDB0".toByteArray(Charsets.US_ASCII)
        private val HEADER_END = byteArrayOf(13, 10, 13, 10)
        private const val ENVELOPE_SIZE = 54
        private const val MAX_HEADER_BYTES = 8 * 1024
    }
}

/** Purpose: byte-exact, side-effect-free verifier shared by the HTTP server and golden-vector tests.
 * Invocation: ReverseBootstrapServer calls it before consuming the one-shot attempt.
 * Contract: returns the authenticated nonzero listener port, otherwise null; no state changes occur.
 * Verification: ReverseBootstrapServerTest covers the cross-platform vector and tamper rejection. */
internal fun authenticateBootstrapEnvelope(
    body: ByteArray,
    expectedAttempt: ByteArray,
    secret: ByteArray,
): Int? {
    if (body.size != 54 || !body.copyOfRange(0, 4).contentEquals("CDB0".toByteArray(Charsets.US_ASCII))) return null
    if (expectedAttempt.size != 16 || secret.size != 32 ||
        !MessageDigest.isEqual(body.copyOfRange(4, 20), expectedAttempt)) return null
    val port = ByteBuffer.wrap(body, 20, 2).order(ByteOrder.BIG_ENDIAN).short.toInt() and 0xffff
    if (port == 0) return null
    val mac = Mac.getInstance("HmacSHA256").apply {
        init(SecretKeySpec(secret, "HmacSHA256"))
    }.doFinal(body.copyOfRange(0, 22))
    return if (MessageDigest.isEqual(mac, body.copyOfRange(22, 54))) port else null
}

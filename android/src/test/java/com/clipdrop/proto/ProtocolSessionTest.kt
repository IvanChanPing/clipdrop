// ProtocolSessionTest.kt — JVM loopback tests for the ClipDrop v0 receiver (Phase 1 gate)
//
// WHAT: drives a real ClipDropServer over 127.0.0.1 with a raw-socket client, mirroring
// tools/test_protocol.py case-for-case (happy 3-file sha256, wrong code, zero-file, out-of-order
// index, missing index/count, 5-bad-then-good retry, multibyte-255-cap, duplicate-name cap) plus
// additions (unsigned-length reject, consent decline, bool size, non-string name). Also an interop
// test that runs tools/mimic_sender.py against the server (skipped if python3 is absent). WHY: this
// IS the Phase-1 acceptance gate — the frozen wire contract, provable on this box with no device.
// Run: ./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.*'.
package com.clipdrop.proto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.net.InetAddress
import java.net.Socket
import java.security.MessageDigest

class ProtocolSessionTest {
    private val code = "428913"

    private fun tmpDir(tag: String): File =
        File(System.getProperty("java.io.tmpdir"), "clipdrop_${tag}_${System.nanoTime()}").apply { mkdirs() }

    private fun startServer(out: File, gate: ConsentGate = AutoAcceptGate()): ClipDropServer {
        val srv = ClipDropServer(0) { ClipDropSession(code, DirectoryFileSink(out), gate) }
        srv.start(InetAddress.getByName("127.0.0.1"))
        return srv
    }

    /** Reflect the bound port (start() returns it but we keep the server; re-query via a field-free
     *  approach: bind at 0 and read from the server by re-connecting to the returned port). */
    private fun startServerReturningPort(out: File, gate: ConsentGate = AutoAcceptGate()): Pair<ClipDropServer, Int> {
        val srv = ClipDropServer(0) { ClipDropSession(code, DirectoryFileSink(out), gate) }
        val port = srv.start(InetAddress.getByName("127.0.0.1"))
        return srv to port
    }

    private fun meta(name: String, size: Int, index: Int, count: Int, withIndexCount: Boolean = true): ByteArray {
        val ic = if (withIndexCount) ",\"index\":$index,\"count\":$count" else ""
        return "{\"v\":0,\"name\":\"$name\",\"mime\":\"application/octet-stream\",\"size\":$size$ic}"
            .toByteArray(Charsets.UTF_8)
    }

    /** Raw client: valid HELLO -> read reply; if OK, send (metaFrame + body) entries + optional DONE,
     *  return the final reply string (mirrors test_protocol.raw_session). */
    private fun session(port: Int, useCode: String, entries: List<Pair<ByteArray, ByteArray>>, done: Boolean = true): String {
        Socket("127.0.0.1", port).use { s ->
            s.soTimeout = 10_000
            val out = s.getOutputStream(); val inp = s.getInputStream()
            FrameIO.writeFrame(out, "HI:$useCode".toByteArray(Charsets.UTF_8))
            val reply = FrameIO.readFrame(inp)
            if (!reply.contentEquals(ClipDropProtocol.REPLY_OK.toByteArray())) return String(reply, Charsets.UTF_8)
            for ((m, body) in entries) { FrameIO.writeFrame(out, m); out.write(body) }
            if (done) { out.write(byteArrayOf(0, 0, 0, 0)) }
            out.flush()
            return String(FrameIO.readFrame(inp), Charsets.UTF_8)
        }
    }

    private fun sha(b: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(b).joinToString("") { "%02x".format(it) }
    private fun sha(f: File): String = sha(f.readBytes())

    // ---- cases mirroring tools/test_protocol.py ----

    @Test fun happyPath_threeFiles_shaMatch() {
        val out = tmpDir("happy"); val (srv, port) = startServerReturningPort(out)
        try {
            val f0 = ByteArray(200_000) { (it % 251).toByte() }
            val f1 = ByteArray(3_000_000) { ((it * 7) % 253).toByte() }   // multi-chunk
            val f2 = ByteArray(0)                                          // 0-byte edge
            val entries = listOf(
                meta("IMG_0000.jpg", f0.size, 0, 3) to f0,
                meta("IMG_0001.heic", f1.size, 1, 3) to f1,
                meta("IMG_0002.png", f2.size, 2, 3) to f2,
            )
            assertEquals("OK", session(port, code, entries))
            val got = out.listFiles()!!.sortedBy { it.name }
            assertEquals(3, got.size)
            assertEquals(sha(f0), sha(got[0])); assertEquals(sha(f1), sha(got[1])); assertEquals(sha(f2), sha(got[2]))
        } finally { srv.stop() }
    }

    @Test fun wrongCode_rejected() {
        val out = tmpDir("reject"); val (srv, port) = startServerReturningPort(out)
        try { assertEquals("ERR:badcode", session(port, "000000", emptyList())) } finally { srv.stop() }
    }

    @Test fun zeroFileSession_ok() {
        val out = tmpDir("zero"); val (srv, port) = startServerReturningPort(out)
        try { assertEquals("OK", session(port, code, emptyList())) } finally { srv.stop() }
    }

    @Test fun firstMetaIndexOne_rejected() {
        val out = tmpDir("idx"); val (srv, port) = startServerReturningPort(out)
        try {
            val r = session(port, code, listOf(meta("x.bin", 1, 1, 2) to byteArrayOf(9)), done = false)
            assertTrue("got $r", r.startsWith("ERR:"))
        } finally { srv.stop() }
    }

    @Test fun metaMissingIndexCount_rejected() {
        val out = tmpDir("miss"); val (srv, port) = startServerReturningPort(out)
        try {
            val r = session(port, code, listOf(meta("x.bin", 0, 0, 0, withIndexCount = false) to ByteArray(0)), done = false)
            assertTrue("got $r", r.startsWith("ERR:"))
        } finally { srv.stop() }
    }

    @Test fun fiveBadCodesThenGood_listenerStaysUp() {
        val out = tmpDir("retry"); val (srv, port) = startServerReturningPort(out)
        try {
            repeat(5) { assertEquals("ERR:badcode", session(port, "000000", emptyList())) }
            assertEquals("OK", session(port, code, listOf(meta("IMG_0000.jpg", 3, 0, 1) to "abc".toByteArray())))
        } finally { srv.stop() }
    }

    @Test fun multibyteName_cappedAt255Bytes() {
        val out = tmpDir("mb"); val (srv, port) = startServerReturningPort(out)
        try {
            val name = "é".repeat(300)
            assertEquals("OK", session(port, code, listOf(meta(name, 3, 0, 1) to "abc".toByteArray())))
            val names = out.listFiles()!!
            assertEquals(1, names.size)
            assertTrue(names[0].name.toByteArray(Charsets.UTF_8).size <= 255)
            assertEquals("abc", String(names[0].readBytes()))
        } finally { srv.stop() }
    }

    @Test fun duplicateLongNames_bothSaved_underCap() {
        val out = tmpDir("dupe"); val (srv, port) = startServerReturningPort(out)
        try {
            val name = "é".repeat(300)
            val entries = listOf(meta(name, 1, 0, 2) to "a".toByteArray(), meta(name, 1, 1, 2) to "b".toByteArray())
            assertEquals("OK", session(port, code, entries))
            val files = out.listFiles()!!
            assertEquals(2, files.size)
            assertTrue(files.all { it.name.toByteArray(Charsets.UTF_8).size <= 255 })
            assertEquals(listOf("a", "b"), files.map { String(it.readBytes()) }.sorted())
        } finally { srv.stop() }
    }

    // ---- additions beyond the python harness ----

    @Test fun consentDeclined_errDeclined() {
        val out = tmpDir("decline")
        val declineGate = object : ConsentGate { override fun awaitConsent(senderName: String?, timeoutMs: Long) = false }
        val srv = ClipDropServer(0) { ClipDropSession(code, DirectoryFileSink(out), declineGate) }
        val port = srv.start(InetAddress.getByName("127.0.0.1"))
        try { assertEquals("ERR:declined", session(port, code, emptyList())) } finally { srv.stop() }
    }

    @Test fun oversizedLength_rejectedWithoutHang() {
        val out = tmpDir("big"); val (srv, port) = startServerReturningPort(out)
        try {
            Socket("127.0.0.1", port).use { s ->
                s.soTimeout = 10_000
                val o = s.getOutputStream(); val i = s.getInputStream()
                FrameIO.writeFrame(o, "HI:$code".toByteArray())
                assertTrue(FrameIO.readFrame(i).contentEquals("OK".toByteArray()))
                o.write(byteArrayOf(-1, -1, -1, -1)); o.flush()          // N = 0xFFFFFFFF > MAX_CTRL
                assertTrue(String(FrameIO.readFrame(i)).startsWith("ERR:"))
            }
        } finally { srv.stop() }
    }

    @Test fun boolSize_rejected() {
        val out = tmpDir("bool"); val (srv, port) = startServerReturningPort(out)
        try {
            val m = "{\"v\":0,\"name\":\"x\",\"mime\":\"a/b\",\"size\":true,\"index\":0,\"count\":1}".toByteArray()
            assertTrue(session(port, code, listOf(m to ByteArray(0)), done = false).startsWith("ERR:"))
        } finally { srv.stop() }
    }

    @Test fun nonStringName_rejected() {
        val out = tmpDir("name"); val (srv, port) = startServerReturningPort(out)
        try {
            val m = "{\"v\":0,\"name\":[1,2],\"mime\":\"a/b\",\"size\":0,\"index\":0,\"count\":1}".toByteArray()
            assertTrue(session(port, code, listOf(m to ByteArray(0)), done = false).startsWith("ERR:"))
        } finally { srv.stop() }
    }

    // ---- interop with the reference sender (the true executable spec) ----

    @Test fun pythonMimicSenderInterop() {
        val py = File("/usr/bin/python3")
        assumeTrue("python3 not present", py.exists())
        val mimic = File("/root/agent-work/projects/clipdrop/tools/mimic_sender.py")
        assumeTrue("mimic_sender.py not found", mimic.exists())
        val out = tmpDir("interop"); val (srv, port) = startServerReturningPort(out)
        try {
            val a = File(out.parentFile, "send_a_${System.nanoTime()}.jpg").apply { writeBytes(ByteArray(123_456) { (it % 200).toByte() }) }
            val b = File(out.parentFile, "send_b_${System.nanoTime()}.bin").apply { writeBytes(ByteArray(0)) }
            val p = ProcessBuilder(py.path, mimic.path, "--host", "127.0.0.1", "--port", "$port",
                "--code", code, "--files", a.path, b.path).redirectErrorStream(true).start()
            val stdout = p.inputStream.bufferedReader().readText().trim()
            p.waitFor()
            assertEquals("mimic output: $stdout", "OK", stdout.lines().last().trim())
            val got = out.listFiles()!!.sortedBy { it.name }
            assertEquals(2, got.size)
            assertEquals(sha(a.readBytes()), sha(got[0]))
            a.delete(); b.delete()
        } finally { srv.stop() }
    }
}

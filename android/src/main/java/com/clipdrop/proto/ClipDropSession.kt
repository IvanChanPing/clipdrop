// ClipDropSession.kt — ClipDrop Android receiver core (PROTOCOL.md v0 receiver algorithm)
//
// WHAT: the normative receiver state machine for ONE connection, transcribed from PROTOCOL.md's
// "Receiver algorithm" and reference_receiver.py handle(): read HELLO -> constant-time code check
// (bad -> ERR:badcode, connection-only) -> WAIT for consent (declined/timeout -> ERR:declined) ->
// OK -> loop{ len==0 DONE (require exactly `count` files) ; else META -> sanitize -> stream exactly
// size bytes to a temp -> commit atomically } -> OK. Any failure -> ERR:<reason>, abort the partial.
// WHY: this is the frozen contract the iPhone App Clip sender talks to; it must byte-match the Python
// reference the JVM tests run against. `Events` fire ON THE SESSION THREAD — the UI must re-post.
// PURE KOTLIN (java.io + java.security). STATUS: JVM-tested against tools/test_protocol.py.
package com.clipdrop.proto

import java.io.EOFException
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest

class ClipDropSession(
    private val expectedCode: String,
    private val sink: FileSink,
    private val consent: ConsentGate,
    private val events: Events = NoopEvents,
) : SocketSession {
    /** All callbacks run ON THE SESSION THREAD; a UI listener must hop to the main thread itself. */
    interface Events {
        fun onHello(remote: String) {}
        fun onFileStart(meta: Meta) {}
        fun onFileProgress(meta: Meta, delivered: Long) {}
        fun onFileDone(meta: Meta, finalName: String) {}
        fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {}
    }
    object NoopEvents : Events

    /** Serve one connection. @return true iff the HELLO was rejected (bad code) — mirrors the
     *  Python reference so a caller can tally reject attempts. */
    override fun handle(inp: InputStream, out: OutputStream, remote: String): Boolean {
        val hello = FrameIO.readFrame(inp)
        val expected = (ClipDropProtocol.HELLO_PREFIX + expectedCode).toByteArray(Charsets.UTF_8)
        if (!MessageDigest.isEqual(hello, expected)) {   // length-safe, best-effort constant time
            FrameIO.writeFrame(out, ClipDropProtocol.ERR_BADCODE.toByteArray(Charsets.UTF_8))
            return true
        }
        events.onHello(remote)

        // CONSENT GATE — the HELLO OK is withheld until the recipient accepts (PROTOCOL.md, normative).
        if (!consent.awaitConsent(remote, ClipDropProtocol.CONSENT_TIMEOUT_MS)) {
            FrameIO.writeFrame(out, ClipDropProtocol.ERR_DECLINED.toByteArray(Charsets.UTF_8))
            events.onSessionResult(false, 0, "declined")
            return false
        }
        FrameIO.writeFrame(out, ClipDropProtocol.REPLY_OK.toByteArray(Charsets.UTF_8))

        var expectedCount: Int? = null
        var filesReceived = 0
        try {
            while (true) {
                val len = FrameIO.readLen(inp)
                if (len == 0L) {   // DONE
                    val ec = expectedCount
                    if (ec != null && filesReceived != ec) throw ProtocolException("ERR:short", "DONE after $filesReceived/$ec files")
                    break
                }
                if (len > ClipDropProtocol.MAX_CTRL) throw ProtocolException("ERR:badmeta", "meta frame too large: $len")
                if (filesReceived >= ClipDropProtocol.MAX_FILES) throw ProtocolException("ERR:toomany", "too many files")

                val meta = MetaParser.parse(FrameIO.readExact(inp, len.toInt()), filesReceived, expectedCount)
                if (expectedCount == null) expectedCount = meta.count

                val sanitized = NameSanitizer.sanitize(meta.name, filesReceived)
                events.onFileStart(meta)
                val pending = sink.begin(sanitized, meta.mime, meta.size)
                try {
                    streamExactly(inp, pending.out, meta)
                    val finalName = pending.commit()
                    filesReceived++
                    events.onFileDone(meta, finalName)
                } catch (e: Throwable) {
                    pending.abort()
                    throw e
                }
            }
        } catch (e: ProtocolException) {
            FrameIO.writeFrame(out, e.errReply.toByteArray(Charsets.UTF_8))
            events.onSessionResult(false, filesReceived, e.message)
            return false
        } catch (e: Exception) {
            FrameIO.writeFrame(out, ("ERR:" + e.javaClass.simpleName).toByteArray(Charsets.UTF_8))
            events.onSessionResult(false, filesReceived, e.message)
            return false
        }

        FrameIO.writeFrame(out, ClipDropProtocol.REPLY_OK.toByteArray(Charsets.UTF_8))
        events.onSessionResult(true, filesReceived, null)
        return false
    }

    /** Stream exactly meta.size bytes from the socket to [out] in <=64 KiB chunks — never buffers a
     *  whole file in RAM; a short read (peer closed mid-file) throws. */
    private fun streamExactly(inp: InputStream, out: OutputStream, meta: Meta) {
        val buf = ByteArray(64 * 1024)
        var remaining = meta.size
        while (remaining > 0) {
            val toRead = minOf(buf.size.toLong(), remaining).toInt()
            val r = inp.read(buf, 0, toRead)
            if (r < 0) throw EOFException("peer closed mid-file (${meta.size - remaining}/${meta.size})")
            out.write(buf, 0, r)
            remaining -= r
            events.onFileProgress(meta, meta.size - remaining)
        }
    }
}

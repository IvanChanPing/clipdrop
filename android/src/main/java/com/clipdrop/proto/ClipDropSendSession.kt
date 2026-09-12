package com.clipdrop.proto

import org.json.JSONObject
import java.io.EOFException
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean

/** One Android content item streamed by the protocol-v0 Android-to-iPhone sender. */
data class OutgoingFile(
    val name: String,
    val mime: String?,
    val size: Long,
    val open: () -> InputStream,
)

/**
 * Purpose: protocol-v0 receive sub-mode where iOS still connects but Android pushes selected bytes.
 * Invocation: ClipDropHostController supplies this session to both its direct and reverse listeners.
 * Contract: validates HI before atomically claiming the offer, emits byte-identical META/raw/DONE
 * framing, never buffers a complete file, and reports success only after iOS returns final OK.
 * Verification: host test source covers happy framing and bad-code non-consumption; execution awaits
 * an authorized Android test compile, and device/UI remains unverified.
 */
class ClipDropSendSession(
    private val expectedCode: String,
    private val files: List<OutgoingFile>,
    private val claimed: AtomicBoolean,
    private val events: Events = NoopEvents,
) : SocketSession {
    interface Events {
        fun onProgress(name: String, sent: Long, total: Long) {}
        fun onResult(ok: Boolean, filesSent: Int, error: String?) {}
    }
    object NoopEvents : Events

    override fun handle(inp: InputStream, out: OutputStream, remote: String): Boolean {
        val expected = (ClipDropProtocol.HELLO_PREFIX + expectedCode).toByteArray(Charsets.UTF_8)
        val hello = FrameIO.readFrame(inp)
        if (!MessageDigest.isEqual(hello, expected)) {
            FrameIO.writeFrame(out, ClipDropProtocol.ERR_BADCODE.toByteArray())
            return true
        }
        if (!claimed.compareAndSet(false, true)) {
            FrameIO.writeFrame(out, "ERR:busy".toByteArray())
            return false
        }

        var sentFiles = 0
        return try {
            require(files.size <= ClipDropProtocol.MAX_FILES) { "too many files" }
            require(files.all { it.size in 0..ClipDropProtocol.MAX_FILE }) { "invalid file size" }
            FrameIO.writeFrame(out, ClipDropProtocol.REPLY_OK.toByteArray())
            val total = files.sumOf { it.size }
            var delivered = 0L
            files.forEachIndexed { index, file ->
                val meta = JSONObject()
                    .put("v", 0).put("name", file.name).put("mime", file.mime ?: JSONObject.NULL)
                    .put("size", file.size).put("index", index).put("count", files.size)
                    .toString().toByteArray(Charsets.UTF_8)
                require(meta.size <= ClipDropProtocol.MAX_CTRL) { "metadata too large" }
                FrameIO.writeFrame(out, meta)
                file.open().use { source ->
                    val buffer = ByteArray(64 * 1024)
                    var remaining = file.size
                    while (remaining > 0) {
                        val read = source.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                        if (read < 0) throw EOFException("source shortened during send")
                        out.write(buffer, 0, read)
                        remaining -= read
                        delivered += read
                        events.onProgress(file.name, delivered, total)
                    }
                    if (source.read() >= 0) throw IllegalStateException("source grew during send")
                }
                out.flush()
                sentFiles++
            }
            FrameIO.writeFrame(out, ByteArray(0))
            val reply = FrameIO.readFrame(inp)
            check(MessageDigest.isEqual(reply, ClipDropProtocol.REPLY_OK.toByteArray())) { "receiver rejected transfer" }
            events.onResult(true, sentFiles, null)
            false
        } catch (t: Throwable) {
            try { FrameIO.writeFrame(out, ("ERR:" + t.javaClass.simpleName).toByteArray()) } catch (_: Throwable) {}
            events.onResult(false, sentFiles, t.message)
            false
        }
    }
}

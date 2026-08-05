// FrameIO.kt — ClipDrop Android receiver core (PROTOCOL.md v0 framing)
//
// WHAT: read/write the v0 wire framing — a control frame is [4-byte big-endian UNSIGNED length N][N
// bytes]; N==0 is the DONE marker; N is read into a Long so 0xFFFFFFFF can't wrap negative and slip
// past the 64 KiB cap. Mirrors reference_receiver.py recv_exact/recv_frame/send_frame. WHY: the one
// place that touches the socket byte stream, so ClipDropSession stays about protocol logic.
// PURE KOTLIN (java.io only). STATUS: JVM-tested; device UNVERIFIED.
package com.clipdrop.proto

import java.io.EOFException
import java.io.InputStream
import java.io.OutputStream

object FrameIO {
    /** Read exactly [n] bytes or throw EOFException (TCP may split a frame across segments). */
    fun readExact(inp: InputStream, n: Int): ByteArray {
        val buf = ByteArray(n)
        var off = 0
        while (off < n) {
            val r = inp.read(buf, off, n - off)
            if (r < 0) throw EOFException("peer closed with $off/$n bytes read")
            off += r
        }
        return buf
    }

    /** Read the 4-byte big-endian UNSIGNED length prefix as a Long (0..0xFFFFFFFF). */
    fun readLen(inp: InputStream): Long {
        val h = readExact(inp, 4)
        return ((h[0].toLong() and 0xFF) shl 24) or
               ((h[1].toLong() and 0xFF) shl 16) or
               ((h[2].toLong() and 0xFF) shl 8) or
               (h[3].toLong() and 0xFF)
    }

    /** Read one control frame; empty array == DONE (N==0). N>MAX_CTRL throws BEFORE allocating. */
    fun readFrame(inp: InputStream): ByteArray {
        val n = readLen(inp)
        if (n > ClipDropProtocol.MAX_CTRL) throw ProtocolException("ERR:badframe", "control frame too large: $n")
        return if (n > 0) readExact(inp, n.toInt()) else ByteArray(0)
    }

    /** Write one control frame: 4-byte big-endian length + payload, then flush. */
    fun writeFrame(out: OutputStream, payload: ByteArray) {
        val n = payload.size
        out.write(byteArrayOf((n ushr 24).toByte(), (n ushr 16).toByte(), (n ushr 8).toByte(), n.toByte()))
        out.write(payload)
        out.flush()
    }
}

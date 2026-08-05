// ClipDropProtocol.kt — ClipDrop Android receiver core (PROTOCOL.md v0)
//
// WHAT: the frozen wire constants for the ClipDrop TCP receive protocol, transcribed 1:1 from the
// executable spec `tools/reference_receiver.py` (MAX_CTRL/MAX_FILE/MAX_FILES/MAX_NAME/MAX_MIME) +
// PROTOCOL.md. WHY: single source of truth so FrameIO / MetaParser / NameSanitizer / ClipDropSession
// all agree with the Python reference the JVM tests run against. PURE KOTLIN — no Android imports, so
// the whole com.clipdrop.proto package is unit-testable on the JVM (gate: testDebugUnitTest).
// STATUS: JVM-tested against tools/test_protocol.py; on-device transport UNVERIFIED (no phone here).
package com.clipdrop.proto

object ClipDropProtocol {
    const val MAX_CTRL = 64 * 1024                 // max control-frame length N (reject bigger, incl. HELLO, before alloc)
    const val MAX_FILE = 4L * 1024 * 1024 * 1024   // 4 GiB per-file size cap
    const val MAX_FILES = 10_000                   // max files per session
    const val MAX_NAME = 255                       // sanitized basename cap, UTF-8 BYTES (not chars)
    const val MAX_MIME = 255                       // max META mime-string length (chars)
    const val READ_TIMEOUT_MS = 30_000             // per-connection SO_TIMEOUT (a stalled peer can't hang us)
    const val CONSENT_TIMEOUT_MS = 110_000L        // < iOS FileSender.helloReplyTimeout (120 s)

    const val HELLO_PREFIX = "HI:"                 // HELLO payload = "HI:<code>"
    const val REPLY_OK = "OK"
    const val ERR_BADCODE = "ERR:badcode"
    const val ERR_DECLINED = "ERR:declined"
}

/** Thrown by the receiver core; [errReply] is the exact control-frame reply to write on the wire
 *  (e.g. "ERR:badframe"). PROTOCOL.md: the ERR string is informational — the sender only branches
 *  OK vs not-OK. */
class ProtocolException(val errReply: String, message: String) : java.io.IOException(message)

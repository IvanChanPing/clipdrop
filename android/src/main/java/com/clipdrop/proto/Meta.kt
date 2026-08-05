// Meta.kt — ClipDrop Android receiver core (PROTOCOL.md v0 META frame)
//
// WHAT: the per-file META control frame (UTF-8 JSON: v/name/mime/size/index/count) + a strict parser
// that enforces every Limit from PROTOCOL.md, in the SAME order and with the SAME rules as
// reference_receiver.py (bool rejected though it's an int subclass in Python; index monotonic ==
// files-received; count stable per session; name must be a JSON string, never coerced). WHY: the
// sender is untrusted; a lax parse desyncs the byte stream or writes a bad file. Uses org.json
// (present in android.jar for main; the real jar is a testImplementation dep so JVM unit tests don't
// hit the android.jar stub). STATUS: JVM-tested against tools/test_protocol.py.
package com.clipdrop.proto

import org.json.JSONException
import org.json.JSONObject
import java.math.BigInteger

data class Meta(
    val name: String,
    val mime: String?,
    val size: Long,
    val index: Int,
    val count: Int,
)

object MetaParser {
    private fun bad(reason: String): Nothing = throw ProtocolException("ERR:badmeta", reason)

    /** A non-bool JSON integer as Long, else null (rejects Boolean/Double/String/null). A BigInteger
     *  above Long.MAX collapses to Long.MAX so the >MAX_FILE range check rejects it. */
    private fun asIntegerStrict(v: Any?): Long? = when (v) {
        is Boolean -> null
        is Int -> v.toLong()
        is Long -> v
        is BigInteger -> if (v.signum() >= 0 && v <= BigInteger.valueOf(Long.MAX_VALUE)) v.toLong() else Long.MAX_VALUE
        else -> null
    }

    /**
     * Parse + validate one META payload.
     * @param filesReceived count of files already fully received this session (index MUST equal it)
     * @param expectedCount  the `count` fixed by the first META (null before the first file)
     */
    fun parse(payload: ByteArray, filesReceived: Int, expectedCount: Int?): Meta {
        val obj = try {
            JSONObject(String(payload, Charsets.UTF_8))   // a JSON array/scalar throws -> bad META
        } catch (e: JSONException) {
            bad("not a JSON object: ${e.message}")
        }

        // v == 0
        if (asIntegerStrict(obj.opt("v")) != 0L) bad("bad or unversioned META")

        // size: int (not bool), 0..MAX_FILE
        val size = asIntegerStrict(obj.opt("size")) ?: bad("bad size type")
        if (size < 0 || size > ClipDropProtocol.MAX_FILE) bad("bad size: $size")

        // count: int (not bool), 0 < count <= MAX_FILES, stable across the session
        val cntL = asIntegerStrict(obj.opt("count")) ?: bad("bad count type")
        if (cntL <= 0 || cntL > ClipDropProtocol.MAX_FILES) bad("bad count: $cntL")
        val count = cntL.toInt()
        if (expectedCount != null && count != expectedCount) bad("count changed mid-session: $count != $expectedCount")

        // index: int (not bool), == filesReceived, 0 <= index < count
        val idxL = asIntegerStrict(obj.opt("index")) ?: bad("bad index type")
        if (idxL != filesReceived.toLong()) bad("bad index: $idxL (expected $filesReceived)")
        val index = idxL.toInt()
        if (index < 0 || index >= count) bad("index out of range: $index/$count")

        // mime: absent/null OK; else a string <= MAX_MIME
        val mimeRaw = obj.opt("mime")
        val mime: String? = when {
            mimeRaw == null || mimeRaw === JSONObject.NULL -> null
            mimeRaw is String && mimeRaw.length <= ClipDropProtocol.MAX_MIME -> mimeRaw
            else -> bad("bad mime")
        }

        // name: absent -> ""; present-and-string -> it; present-and-non-string (incl JSON null) -> reject
        val name: String = if (!obj.has("name")) "" else {
            val nv = obj.opt("name")
            if (nv is String) nv else bad("bad name type")
        }

        return Meta(name = name, mime = mime, size = size, index = index, count = count)
    }
}

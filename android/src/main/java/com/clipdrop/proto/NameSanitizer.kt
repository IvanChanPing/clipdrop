// NameSanitizer.kt — ClipDrop Android receiver core (PROTOCOL.md v0 filename safety)
//
// WHAT: the ordered filename-sanitizing + 255-UTF-8-BYTE cap + collision de-dupe, transcribed 1:1
// from reference_receiver.py (sanitize_name / utf8_truncate / fit_deduped_name / unique_path / the
// os.path.splitext leading-dot rule). WHY: the sender's `name` is untrusted — this prevents path
// escape, control chars, and over-long names, byte-for-byte matching the executable spec so the JVM
// tests pass. `uniqueName` takes an `exists` predicate (not a File) so the SAME logic serves the
// DirectoryFileSink (JVM) and the MediaStoreSink (Phase 3). PURE KOTLIN. STATUS: JVM-tested.
package com.clipdrop.proto

import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction

object NameSanitizer {
    private const val MAX = ClipDropProtocol.MAX_NAME

    /** Encode UTF-8, cut at <= maxBytes, decode dropping a split trailing code point
     *  (matches Python `.encode()[:n].decode("utf-8","ignore")`). */
    fun utf8Truncate(text: String, maxBytes: Int): String {
        if (maxBytes <= 0) return ""
        val bytes = text.toByteArray(Charsets.UTF_8)
        if (bytes.size <= maxBytes) return text
        val dec = Charsets.UTF_8.newDecoder()
            .onMalformedInput(CodingErrorAction.IGNORE)
            .onUnmappableCharacter(CodingErrorAction.IGNORE)
        return dec.decode(ByteBuffer.wrap(bytes, 0, maxBytes)).toString()
    }

    /** Drop Unicode control chars (category Cc), treat '\' as '/', trim, basename, cap at 255 bytes;
     *  empty/"."/".." -> "file_<fallbackIndex>". */
    fun sanitize(rawName: String, fallbackIndex: Int): String {
        val sb = StringBuilder()
        var i = 0
        while (i < rawName.length) {
            val cp = rawName.codePointAt(i)
            if (Character.getType(cp) != Character.CONTROL.toInt()) sb.appendCodePoint(cp)
            i += Character.charCount(cp)
        }
        val cleaned = sb.toString().replace('\\', '/').trim()
        val base = cleaned.substringAfterLast('/')   // substringAfterLast returns the whole string if no '/'
        var name = utf8Truncate(base, MAX)
        if (name == "" || name == "." || name == "..") name = "file_$fallbackIndex"
        return name
    }

    /** os.path.splitext: split at the LAST '.', but only if a non-dot char precedes it (so ".part"
     *  and "..x" have NO extension). Returns (stem, ext-with-dot). */
    private fun splitext(name: String): Pair<String, String> {
        val dot = name.lastIndexOf('.')
        if (dot > 0) {
            var j = 0
            while (j < dot) {
                if (name[j] != '.') return Pair(name.substring(0, dot), name.substring(dot))
                j++
            }
        }
        return Pair(name, "")
    }

    /** Build "stem+suffix+ext" fitting the 255-byte cap: suffix first, then ext into what's left,
     *  then stem into the remainder (matches fit_deduped_name). */
    fun fitDedupedName(stem: String, suffix: String, ext: String): String {
        val suffixBytes = suffix.toByteArray(Charsets.UTF_8).size
        if (suffixBytes >= MAX) return utf8Truncate(suffix, MAX)
        val extPart = utf8Truncate(ext, MAX - suffixBytes)
        val stemBudget = MAX - suffixBytes - extPart.toByteArray(Charsets.UTF_8).size
        return utf8Truncate(stem, stemBudget) + suffix + extPart
    }

    /** De-dupe against existing names: try "", " (1)", " (2)"… keeping each candidate inside the
     *  255-byte cap. `exists` is the collision predicate (File.exists on JVM, MediaStore query later). */
    fun uniqueName(exists: (String) -> Boolean, name: String): String {
        val (stem, ext) = splitext(name)
        var i = 0
        while (true) {
            val suffix = if (i == 0) "" else " ($i)"
            val candidate = fitDedupedName(stem, suffix, ext)
            if (!exists(candidate)) return candidate
            i++
        }
    }
}

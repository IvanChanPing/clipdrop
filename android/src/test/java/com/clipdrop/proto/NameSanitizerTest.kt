// NameSanitizerTest.kt — JVM unit tests for the filename sanitizer/dedupe (Phase 1 gate)
//
// WHAT: pure-function tests for NameSanitizer, mirroring reference_receiver.py's sanitize_name /
// utf8_truncate / fit_deduped_name / unique_path rules (255 UTF-8 BYTE cap, control-char drop, path
// escape, leading-dot splitext, collision suffixing inside the cap). WHY: proves the load-bearing
// safety logic without a socket. Run: ./gradlew testDebugUnitTest --tests 'com.clipdrop.proto.*'.
package com.clipdrop.proto

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NameSanitizerTest {
    private fun bytes(s: String) = s.toByteArray(Charsets.UTF_8).size

    @Test fun truncatesToUnder255Bytes_noSplitCodePoint() {
        val out = NameSanitizer.utf8Truncate("é".repeat(300), 255)   // é = 2 bytes; 600 -> <=255
        assertTrue("bytes=${bytes(out)}", bytes(out) <= 255)
        assertTrue(out.all { it == 'é' })                            // no half code point survived
        assertEquals(127, out.length)                                     // 127*2 = 254 (byte 255 would split)
    }

    @Test fun stripsPathAndBackslashToBasename() {
        assertEquals("passwd", NameSanitizer.sanitize("../../etc/passwd", 0))
        assertEquals("c.jpg", NameSanitizer.sanitize("a\\b\\c.jpg", 0))
    }

    @Test fun dropsControlChars() {
        assertEquals("ab.txt", NameSanitizer.sanitize("ab.txt", 0))
    }

    @Test fun emptyDotDotDotFallBackToGeneratedName() {
        assertEquals("file_5", NameSanitizer.sanitize("", 5))
        assertEquals("file_5", NameSanitizer.sanitize(".", 5))
        assertEquals("file_5", NameSanitizer.sanitize("..", 5))
    }

    @Test fun dedupeAppendsSuffix() {
        val taken = mutableSetOf("x.jpg")
        assertEquals("x (1).jpg", NameSanitizer.uniqueName({ it in taken }, "x.jpg"))
    }

    @Test fun leadingDotNameHasNoExtension() {
        // ".part" splitext -> stem=".part", ext="" ; a collision suffix goes AFTER the whole name
        val taken = mutableSetOf(".part")
        assertEquals(".part (1)", NameSanitizer.uniqueName({ it in taken }, ".part"))
    }

    @Test fun dedupedLongNameStaysUnder255Bytes() {
        val long = NameSanitizer.sanitize("é".repeat(300), 0)   // already <=255 bytes
        val taken = mutableSetOf(long)
        val deduped = NameSanitizer.uniqueName({ it in taken }, long)
        assertTrue("bytes=${bytes(deduped)}", bytes(deduped) <= 255)
        assertTrue(deduped != long)
    }
}

// FileSink.kt — ClipDrop Android receiver core (PROTOCOL.md v0 atomic file save)
//
// WHAT: the abstraction that receives each file's bytes and commits it atomically. `begin()` opens a
// hidden/temp stream; `commit()` de-dupes the name and atomically moves it into place; `abort()`
// discards the temp (a truncated/aborted transfer leaves NO file under the real name). WHY: this is
// the seam that lets the JVM tests use `DirectoryFileSink` (plain files, fully testable here) and the
// device use `MediaStoreSink` (Phase 3) with identical protocol code. Mirrors reference_receiver.py's
// mkstemp + os.replace. STATUS: DirectoryFileSink JVM-tested; MediaStoreSink is Phase 3.
package com.clipdrop.proto

import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.nio.file.Files
import java.nio.file.StandardCopyOption

interface FileSink {
    interface PendingFile {
        /** Stream the file's raw bytes here. */
        val out: OutputStream
        /** Atomically place the fully-received file; returns the final (possibly de-duped) display name. */
        fun commit(): String
        /** Discard the partial file (transfer cancelled/failed). */
        fun abort()
    }

    /** Reserve a target for one file. `sanitizedName` is already NameSanitizer.sanitize()d. */
    fun begin(sanitizedName: String, mime: String?, sizeHint: Long): PendingFile
}

/** Saves into a directory: writes to a unique ".clipdrop_*.part" temp, then ATOMIC_MOVE onto a
 *  de-duped 255-byte-capped name on commit. */
class DirectoryFileSink(private val dir: File) : FileSink {
    init { dir.mkdirs() }

    override fun begin(sanitizedName: String, mime: String?, sizeHint: Long): FileSink.PendingFile {
        val tmp = File.createTempFile(".clipdrop_", ".part", dir)
        val os = BufferedOutputStream(FileOutputStream(tmp))
        return object : FileSink.PendingFile {
            override val out: OutputStream = os
            override fun commit(): String {
                os.flush(); os.close()
                val finalName = NameSanitizer.uniqueName({ File(dir, it).exists() }, sanitizedName)
                Files.move(tmp.toPath(), File(dir, finalName).toPath(), StandardCopyOption.ATOMIC_MOVE)
                return finalName
            }
            override fun abort() {
                try { os.close() } catch (_: Exception) {}
                tmp.delete()
            }
        }
    }
}

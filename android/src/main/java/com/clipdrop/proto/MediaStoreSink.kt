// MediaStoreSink.kt — ClipDrop Android receiver core (PROTOCOL.md v0 production file save)
//
// WHAT: the production `FileSink` (the Phase-3 counterpart of `DirectoryFileSink`) that streams each
// received file into MediaStore atomically using IS_PENDING, so photos land in Pictures/ClipDrop,
// videos in Movies/ClipDrop, and everything else in Download/ClipDrop, visible in the gallery only
// AFTER the whole file arrives. WHY: `ClipDropSession` writes through the `FileSink` seam; the JVM
// tests use DirectoryFileSink, the device uses THIS. Mirrors DirectoryFileSink's temp-then-commit
// atomicity via MediaStore's pending flag (a truncated/aborted transfer publishes NO visible item).
// USED BY: ClipDropHostController's per-connection sessionFactory. STATUS: compiles against
// android.jar; on-device MediaStore write UNVERIFIED (no phone here). minSdk 29 → IS_PENDING +
// RELATIVE_PATH are available.
package com.clipdrop.proto

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import java.io.OutputStream

class MediaStoreSink(context: Context) : FileSink {
    private val resolver = context.applicationContext.contentResolver

    override fun begin(sanitizedName: String, mime: String?, sizeHint: Long): FileSink.PendingFile {
        val m = mime ?: "application/octet-stream"
        // Route by top-level MIME: image → Pictures, video → Movies, else → Download.
        val (collection, relativeDir) = when {
            m.startsWith("image/") ->
                MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) to
                    "${Environment.DIRECTORY_PICTURES}/ClipDrop"
            m.startsWith("video/") ->
                MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) to
                    "${Environment.DIRECTORY_MOVIES}/ClipDrop"
            else ->
                MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY) to
                    "${Environment.DIRECTORY_DOWNLOADS}/ClipDrop"
        }

        val pending = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, sanitizedName)  // MediaStore de-dupes name collisions
            put(MediaStore.MediaColumns.MIME_TYPE, m)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativeDir)
            put(MediaStore.MediaColumns.IS_PENDING, 1)                // hidden until commit()
        }
        val uri: Uri = resolver.insert(collection, pending)
            ?: throw java.io.IOException("MediaStore insert returned null for $sanitizedName")
        val os: OutputStream = resolver.openOutputStream(uri)
            ?: run { resolver.delete(uri, null, null); throw java.io.IOException("openOutputStream null for $uri") }

        return object : FileSink.PendingFile {
            override val out: OutputStream = os
            override fun commit(): String {
                os.flush(); os.close()
                resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
                lastSaved = uri to m   // the receive card's Open/View shows it (ClipDropReceiveController)
                // Report the actual stored display name (MediaStore may have de-duped it).
                return queryDisplayName(uri) ?: sanitizedName
            }
            override fun abort() {
                try { os.close() } catch (_: Exception) {}
                try { resolver.delete(uri, null, null) } catch (_: Exception) {}
            }
        }
    }

    companion object {
        /** Last committed file: content Uri + MIME (2026-12-09, opened by the receive card's Open/View). */
        @Volatile var lastSaved: Pair<Uri, String>? = null
            private set
    }

    private fun queryDisplayName(uri: Uri): String? =
        resolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        }
}

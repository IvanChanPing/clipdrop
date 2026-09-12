package com.clipdrop.host

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import com.bridge.share.BuildConfig

/**
 * Purpose: Android Sharesheet entry point for selecting the files ClipDrop pushes to an iPhone.
 * Invocation: “Share” → “Bridge Share to iPhone” for ACTION_SEND or ACTION_SEND_MULTIPLE.
 * Contract: preserves the caller's read grants, requires the hotspot permission before starting the
 * connected-device foreground service, rejects empty/oversized offers, and never reads bytes on main.
 * Visual: a transient permission dialog when required, then a toast directing the user to the persistent
 * foreground notification; this activity has no custom screen. Verification: source/static only;
 * Sharesheet, permission dialog, NFC, and transfer are device-unverified.
 */
class ClipDropShareActivity : Activity() {
    private var pending = arrayListOf<Uri>()

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (!BuildConfig.ANDROID_SEND_ENABLED) {
            Toast.makeText(this, "Sending to iPhone is not enabled in this build", Toast.LENGTH_LONG).show()
            finish()
            return
        }
        pending = collectUris(intent)
        if (pending.isEmpty() || pending.size > com.clipdrop.proto.ClipDropProtocol.MAX_FILES) {
            Toast.makeText(this, "Choose between 1 and 10,000 files", Toast.LENGTH_LONG).show()
            finish()
            return
        }
        if (checkSelfPermission(hostPermission()) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(hostPermission()), REQUEST_HOST)
        } else startOffer()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == REQUEST_HOST && results.firstOrNull() == PackageManager.PERMISSION_GRANTED) startOffer()
        else { Toast.makeText(this, "Nearby permission is required to create the private hotspot", Toast.LENGTH_LONG).show(); finish() }
    }

    private fun startOffer() {
        ClipDropService.startSending(this, Build.MODEL ?: "Android", pending)
        Toast.makeText(this, "Bridge Share is preparing — tap the iPhone when the notification says Ready", Toast.LENGTH_LONG).show()
        finish()
    }

    private fun hostPermission(): String = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
        Manifest.permission.NEARBY_WIFI_DEVICES else Manifest.permission.ACCESS_FINE_LOCATION

    @Suppress("DEPRECATION")
    private fun collectUris(source: Intent): ArrayList<Uri> {
        val result = arrayListOf<Uri>()
        source.clipData?.let { clip -> for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let(result::add) }
        if (source.action == Intent.ACTION_SEND_MULTIPLE) {
            source.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let(result::addAll)
        } else source.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let(result::add)
        return ArrayList(result.distinct())
    }

    companion object { private const val REQUEST_HOST = 4701 }
}

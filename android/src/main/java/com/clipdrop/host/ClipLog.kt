// ClipLog.kt — ClipDrop Android tap-to-receive diagnostics (piece 3, 2026-12-09)
//
// WHAT: a tiny bounded logger for the ClipDrop receive flow (arm, NFC tag read, Wi-Fi Direct group,
// listeners, consent, result). Every line goes to logcat AND is POSTed in batches to the standing box
// collector https://204-168-163-118.sslip.io/imelog/clipdrop-android, so the flow can be read on the box
// with no help from the phone's owner (rules/logging-auto-upload.md).
// WHY not DiagLog: DiagLog is default-OFF (its own note: shipping it ON pegged phone CPUs) and still points
// at a dead trycloudflare tunnel; it also pumps the whole process logcat. This logs only ClipDrop events.
// HOW: queue capped at MAX_QUEUE (drop-oldest) and MAX_LINE chars; one daemon thread uploads every 3 s;
// each POST is bound to a VALIDATED internet Network so the Wi-Fi Direct interface (no internet) can't
// take the route while this phone is a group owner. Never log passphrases, codes or bootstrap secrets.
// STATUS: compiles + JVM-free; real upload from a phone UNVERIFIED until a device runs this build.
package com.clipdrop.host

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.util.Log
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalTime
import java.util.concurrent.LinkedBlockingDeque
import java.util.concurrent.atomic.AtomicBoolean

object ClipLog {
    private const val ENDPOINT = "https://204-168-163-118.sslip.io/imelog/clipdrop-android"
    private const val MAX_QUEUE = 500
    private const val MAX_LINE = 600
    private const val BATCH = 200
    private const val PERIOD_MS = 3_000L

    private val queue = LinkedBlockingDeque<String>()
    private val started = AtomicBoolean(false)
    private val session = java.lang.Long.toHexString(System.currentTimeMillis())
    @Volatile private var appCtx: Context? = null

    /** Idempotent: remember the app context and start the uploader thread once per process. */
    @JvmStatic
    fun init(ctx: Context) {
        appCtx = ctx.applicationContext
        if (started.compareAndSet(false, true)) {
            Thread(::uploadLoop, "clipdrop-log-upload").apply { isDaemon = true; start() }
            log("log", "start session=$session device=${Build.MANUFACTURER}-${Build.MODEL} sdk=${Build.VERSION.SDK_INT}")
        }
    }

    /** Log one event. Safe from any thread; never blocks beyond a queue offer. */
    @JvmStatic
    fun log(tag: String, msg: String) {
        Log.i("ClipDrop/$tag", msg)
        val line = "${LocalTime.now()} $tag: $msg".take(MAX_LINE)
        while (queue.size >= MAX_QUEUE) queue.pollFirst()
        queue.offerLast(line)
    }

    private fun uploadLoop() {
        while (true) {
            try { Thread.sleep(PERIOD_MS) } catch (_: InterruptedException) { return }
            val ctx = appCtx ?: continue
            if (queue.isEmpty()) continue
            val batch = ArrayList<String>(BATCH)
            while (batch.size < BATCH) batch.add(queue.pollFirst() ?: break)
            if (!post(ctx, batch.joinToString("\n", postfix = "\n"))) {
                // Put the batch back (oldest first) within the cap; a later cycle retries.
                for (i in batch.indices.reversed()) {
                    if (queue.size >= MAX_QUEUE) break
                    queue.offerFirst(batch[i])
                }
            }
        }
    }

    private fun post(ctx: Context, body: String): Boolean = try {
        val net = internetNetwork(ctx)
        val url = URL(ENDPOINT)
        val conn = (net?.openConnection(url) ?: url.openConnection()) as HttpURLConnection
        conn.connectTimeout = 5_000
        conn.readTimeout = 5_000
        conn.requestMethod = "POST"
        conn.doOutput = true
        conn.setRequestProperty("X-Device", "${Build.MANUFACTURER}-${Build.MODEL}")
        conn.setRequestProperty("Content-Type", "text/plain; charset=utf-8")
        conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
        val ok = conn.responseCode in 200..299
        conn.disconnect()
        ok
    } catch (_: Exception) {
        false
    }

    /** A network that has internet and has been validated (never the Wi-Fi Direct group). */
    @Suppress("DEPRECATION")
    private fun internetNetwork(ctx: Context): Network? {
        val cm = ctx.getSystemService(ConnectivityManager::class.java) ?: return null
        fun good(n: Network?): Boolean {
            val caps = n?.let { cm.getNetworkCapabilities(it) } ?: return false
            return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
        }
        cm.activeNetwork.takeIf(::good)?.let { return it }
        return cm.allNetworks.firstOrNull(::good)
    }
}

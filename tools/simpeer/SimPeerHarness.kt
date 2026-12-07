// SimPeerHarness.kt — the REAL ClipDrop Android protocol code acting as the peer for the iOS Simulator test.
//
// WHAT: one JUnit "test" that, when CLIPDROP_SIM_PEER=1, assembles exactly what ClipDropHostController
// assembles on a phone — ReverseBootstrapServer + ClipDropSession (with a consent gate) or
// ClipDropSendSession + InvocationUrl.build — and serves ONE App Clip session, then writes a result JSON.
// WHY: the Python stand-in (tools/fake_android_peer.py) re-implements the protocol; this runs the app's own
// Kotlin so the iPhone clip is tested against real Android code. Only two device pieces are replaced:
// the LocalOnlyHotspot (the Mac's network is used; host comes from SIM_HOST) and MediaStore (DirectoryFileSink).
// HOW IT IS RUN: tools/simpeer/build.sh compiles this file + the app's pure-JVM sources (proto/*, InvocationUrl,
// ReverseBootstrapServer — no android.* imports) with kotlinc into simpeer.jar; clip-sim-transfer.yml runs
// `java -jar` it in the background with SIM_* env vars, waits for SIM_URL_FILE, then runs the clip-side UI test.
// Not a Gradle test: the app module does not compile right now (ClipDropTileService imports a missing
// BridgeShareLauncherActivity), and building only the protocol sources keeps this independent of that.
// ENV: SIM_MODE recv (Android receives) | send (Android sends); SIM_BEHAVIOR normal | decline (recv only);
//      SIM_HOST, SIM_NAME, SIM_OUT (received-files dir), SIM_SEND_FILES (':'-separated paths, send mode),
//      SIM_URL_FILE, SIM_RESULT, SIM_TIMEOUT (s), SIM_CONSENT_DELAY_MS (simulated tap on Accept).
// STATUS: written 2026-12-07; protocol-checked on the box against tools' stand-in clip before CI use.
package com.clipdrop.sim

import com.clipdrop.host.InvocationUrl
import com.clipdrop.host.ReverseBootstrapServer
import com.clipdrop.proto.ClipDropSendSession
import com.clipdrop.proto.ClipDropSession
import com.clipdrop.proto.ConsentGate
import com.clipdrop.proto.DirectoryFileSink
import com.clipdrop.proto.Meta
import com.clipdrop.proto.OutgoingFile
import com.clipdrop.proto.SocketSession
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.URLConnection
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

class SimPeerHarness {
    private val notes = JSONArray()
    private fun note(s: String) = synchronized(notes) { notes.put("${System.currentTimeMillis()} $s"); println("SIMPEER $s") }

    private fun sha256(f: File): String =
        MessageDigest.getInstance("SHA-256").digest(f.readBytes()).joinToString("") { "%02x".format(it) }

    fun serve() {
        val env = System.getenv()
        val mode = env["SIM_MODE"] ?: "recv"
        val behavior = env["SIM_BEHAVIOR"] ?: "normal"
        val host = env["SIM_HOST"] ?: "192.168.49.1"
        val outDir = File(env["SIM_OUT"] ?: "sim-out").also { it.mkdirs() }
        val urlFile = File(env.getValue("SIM_URL_FILE"))
        val resultFile = File(env.getValue("SIM_RESULT"))
        val timeoutS = (env["SIM_TIMEOUT"] ?: "300").toLong()
        val consentDelayMs = (env["SIM_CONSENT_DELAY_MS"] ?: "2000").toLong()

        val code = InvocationUrl.newCode()
        val done = CountDownLatch(1)
        val result = JSONObject().put("mode", mode).put("behavior", behavior).put("peer", "real-android-kotlin")
        val received = JSONArray()
        val sent = JSONArray()

        val sendFiles = (env["SIM_SEND_FILES"] ?: "").split(':').filter { it.isNotBlank() }.map { File(it) }
        val claimed = AtomicBoolean(false)
        val factory: () -> SocketSession = if (mode == "recv") {
            {
                // Same consent shape as ClipDropHostController.newSession, with the on-screen Accept replaced
                // by a delay (or a decline) — the HELLO OK is still withheld until it returns.
                val consent = object : ConsentGate {
                    override fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean {
                        note("consent requested by $senderName; deciding in ${consentDelayMs}ms ($behavior)")
                        Thread.sleep(consentDelayMs)
                        return behavior != "decline"
                    }
                }
                ClipDropSession(code, DirectoryFileSink(outDir), consent, object : ClipDropSession.Events {
                    override fun onHello(remote: String) = note("HELLO from $remote")
                    override fun onFileDone(meta: Meta, finalName: String) {
                        val f = File(outDir, finalName)
                        synchronized(received) {
                            received.put(JSONObject().put("name", finalName).put("size", f.length()).put("sha256", sha256(f)))
                        }
                        note("saved $finalName ${f.length()}B")
                    }
                    override fun onSessionResult(ok: Boolean, filesSaved: Int, error: String?) {
                        result.put("ok", ok).put("files", filesSaved).put("error", error ?: JSONObject.NULL)
                        note("session result ok=$ok files=$filesSaved error=$error")
                        done.countDown()
                    }
                })
            }
        } else {
            val files = sendFiles.map { f ->
                OutgoingFile(f.name, URLConnection.guessContentTypeFromName(f.name), f.length()) { f.inputStream() }
            }
            sendFiles.forEach { sent.put(JSONObject().put("name", it.name).put("size", it.length()).put("sha256", sha256(it))) }
            ({
                ClipDropSendSession(code, files, claimed, object : ClipDropSendSession.Events {
                    override fun onResult(ok: Boolean, filesSent: Int, error: String?) {
                        result.put("ok", ok).put("files", filesSent).put("error", error ?: JSONObject.NULL)
                        note("send result ok=$ok files=$filesSent error=$error")
                        done.countDown()
                    }
                })
            })
        }

        val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
        val reverse = ReverseBootstrapServer(attempt, secret, factory, onError = { note("bootstrap error: $it") })
        val bootstrapPort = reverse.start()
        val url = InvocationUrl.build(
            "ClipDropSim", "simhotspot1", host, 9999, code, env["SIM_NAME"] ?: "Real Android",
            mode = if (mode == "recv") "recv" else "send",
            n = if (mode == "send") sendFiles.size else null,
            bytes = if (mode == "send") sendFiles.sumOf { it.length() } else null,
            bootstrapPort = bootstrapPort, bootstrapAttempt = attempt, bootstrapSecret = secret,
        )
        urlFile.writeText(url)
        note("bootstrap listening on :$bootstrapPort mode=$mode (link written; secret not logged)")

        val finished = done.await(timeoutS, TimeUnit.SECONDS)
        reverse.stop()
        result.put("finished", finished).put("received", received).put("sent", sent).put("notes", notes)
        resultFile.writeText(result.toString(2))
        note("result written finished=$finished")
    }
}

fun main() = SimPeerHarness().serve()

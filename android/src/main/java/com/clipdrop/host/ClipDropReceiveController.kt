// ClipDropReceiveController.kt — ClipDrop receive prompt on the EXISTING Bridge Share receive UI (2026-12-09)
//
// WHAT: adapts one ClipDrop receive session (its LatchConsentGate + progress + result) to
// com.bridge.share.ui.ReceiveController, so the receive screens we already built show it: OverlayReceiver's
// floating card / island pill when "Display over other apps" is granted, otherwise ReceiveBottomSheetActivity,
// opened by tapping the consent notification (a service may not start an activity from the background).
// WHY: user rule 2026-12-09 — no new receive screen when several already exist.
// HOW: ClipDropService creates one per consent request. accept()/decline() resolve the gate once (the
// notification's Accept/Decline actions call the same methods). After Accept, decline() (the floating card's
// stop ring / close) and cancel() ask the service to stop the running transfer; after the result they do
// nothing. UI state is remembered
// and replayed in bind(), because the sheet binds later (when the notification is tapped).
// needsForegroundHop() = false: the ClipDrop network is already up and the iPhone is the client that joins,
// so no Wi-Fi Direct connect() has to run at Accept (TransferAcceptActivity exists for Bridge's joiner).
// THREADING: main thread only (the presenters and ClipDropService both call from main).
package com.clipdrop.host

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import com.bridge.share.ui.IncomingTransfer
import com.bridge.share.ui.ReceiveController
import com.clipdrop.proto.LatchConsentGate
import com.clipdrop.proto.MediaStoreSink

class ClipDropReceiveController(
    private val gate: LatchConsentGate,
    private val events: Events,
) : ReceiveController {

    /** Back to ClipDropService (main thread). */
    interface Events {
        fun onAccepted()
        fun onDeclined()
        fun onCancelRequested()
    }

    private var ui: ReceiveController.Ui? = null
    private var incoming: IncomingTransfer? = null
    private var percent = -1
    private var decided = false
    private var done = false
    private var canceled = false
    private var completeText: String? = null

    override fun bind(ui: ReceiveController.Ui) {
        this.ui = ui
        incoming?.let(ui::onIncoming)
        if (canceled) { ui.onCanceled(); return }
        if (percent >= 0) ui.onProgress(percent)
        if (done) ui.onComplete()
    }

    override fun accept() {
        if (decided) return
        decided = true
        gate.accept()
        events.onAccepted()
    }

    override fun decline() {
        if (!decided) {
            decided = true
            gate.decline()
            events.onDeclined()
            return
        }
        // After Accept the floating card's stop ring ends in dismiss() -> decline() (OverlayCard.cancelTransfer),
        // as does closing it: during the transfer that means stop; after the result it changes nothing.
        if (!done && !canceled) events.onCancelRequested()
    }

    override fun cancel() {
        if (done || canceled) return
        events.onCancelRequested()
    }

    override fun needsForegroundHop(): Boolean = false
    override fun appTitle(): String = "ClipDrop"
    override fun peerName(): String = PEER
    override fun incomingLine(): String = "Files from \"$PEER\""
    override fun completeLine(): String? = completeText

    /** "Open"/"View": the last file ClipDrop saved, else the Downloads screen. */
    override fun openReceived(ctx: Context) {
        val saved = MediaStoreSink.lastSaved
        val intent = if (saved != null) {
            Intent(Intent.ACTION_VIEW).setDataAndType(saved.first, saved.second)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        } else {
            Intent(DownloadManager.ACTION_VIEW_DOWNLOADS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            ctx.startActivity(intent)
            ClipLog.log("ui", "open received: ${if (saved != null) saved.second else "downloads"}")
        } catch (e: Exception) {
            ClipLog.log("ui", "open received failed: ${e.javaClass.simpleName}")
        }
    }

    // ---- ClipDropService -> UI ----
    fun postIncoming(t: IncomingTransfer) { incoming = t; ui?.onIncoming(t) }

    fun postProgress(p: Int) {
        if (p == percent || done || canceled) return
        percent = p
        ui?.onProgress(p)
    }

    fun postComplete(files: Int) {
        if (done || canceled) return
        done = true
        completeText = if (files == 1) "1 file received." else "$files files received."
        ui?.onComplete()
    }

    fun postCanceled() {
        if (done || canceled) return
        canceled = true
        ui?.onCanceled()
    }

    companion object {
        /** ClipDrop's HELLO carries no device name, and consent comes before the file list (PROTOCOL.md). */
        const val PEER = "iPhone"
    }
}

// ClipDropReceiveControllerTest.kt — JVM tests for the receive prompt's decision rules (2026-12-09)
//
// WHAT: ClipDropReceiveController adapts one ClipDrop receive session to the reused Bridge Share receive UI.
// These tests pin its rules: the first decision wins and resolves the consent gate once; a decline after Accept
// (floating card stop ring / close) asks the service to stop the transfer; after the result nothing is cancelled;
// a screen that binds late (sheet opened from the notification) is shown the state it missed.
// WHY: user 2026-12-09 "test as much as you can" — this logic had no test; no phone or emulator is needed for it.
// Run: ./gradlew testDebugUnitTest (openReceived is not called here: it needs a real Context).
package com.clipdrop.host

import com.bridge.share.ui.IncomingTransfer
import com.bridge.share.ui.ReceiveController
import com.clipdrop.proto.LatchConsentGate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ClipDropReceiveControllerTest {

    private class Counts : ClipDropReceiveController.Events {
        var accepted = 0; var declined = 0; var cancelRequested = 0
        override fun onAccepted() { accepted++ }
        override fun onDeclined() { declined++ }
        override fun onCancelRequested() { cancelRequested++ }
    }

    private class FakeUi : ReceiveController.Ui {
        val calls = mutableListOf<String>()
        override fun onIncoming(transfer: IncomingTransfer) { calls += "incoming:${transfer.fileCount}" }
        override fun onProgress(percent: Int) { calls += "progress:$percent" }
        override fun onComplete() { calls += "complete" }
        override fun onCanceled() { calls += "canceled" }
    }

    /** The gate's answer without waiting: true only if it was resolved with Accept. */
    private fun LatchConsentGate.answer() = awaitConsent(null, 0)

    @Test fun acceptResolvesTheGateOnceAndLaterDecisionsDoNotChangeIt() {
        val gate = LatchConsentGate(); val ev = Counts(); val c = ClipDropReceiveController(gate, ev)
        c.accept(); c.accept()
        assertTrue(gate.answer())
        assertEquals(1, ev.accepted)
        assertEquals(0, ev.declined)
    }

    @Test fun declineFirstMeansNoAndAnAcceptAfterItIsIgnored() {
        val gate = LatchConsentGate(); val ev = Counts(); val c = ClipDropReceiveController(gate, ev)
        c.decline(); c.accept()
        assertFalse(gate.answer())
        assertEquals(1, ev.declined)
        assertEquals(0, ev.accepted)
        assertEquals(0, ev.cancelRequested)
    }

    @Test fun declineAfterAcceptStopsTheRunningTransfer() {
        val gate = LatchConsentGate(); val ev = Counts(); val c = ClipDropReceiveController(gate, ev)
        c.accept(); c.decline()
        assertTrue("the gate keeps the first answer", gate.answer())
        assertEquals(1, ev.cancelRequested)
        assertEquals(0, ev.declined)
    }

    @Test fun afterTheResultDeclineAndCancelDoNothing() {
        val gate = LatchConsentGate(); val ev = Counts(); val c = ClipDropReceiveController(gate, ev)
        c.accept(); c.postComplete(2); c.decline(); c.cancel()
        assertEquals(0, ev.cancelRequested)
        assertEquals("2 files received.", c.completeLine())
    }

    @Test fun oneFileUsesTheSingularLine() {
        val c = ClipDropReceiveController(LatchConsentGate(), Counts())
        c.postComplete(1)
        assertEquals("1 file received.", c.completeLine())
    }

    @Test fun aLateScreenIsShownWhatItMissed() {
        val c = ClipDropReceiveController(LatchConsentGate(), Counts())
        c.postIncoming(IncomingTransfer("iPhone", 3, 1000L, null)); c.postProgress(42); c.postComplete(3)
        val ui = FakeUi(); c.bind(ui)
        assertEquals(listOf("incoming:3", "progress:42", "complete"), ui.calls)
    }

    @Test fun aLateScreenAfterCancelSeesOnlyTheCancel() {
        val c = ClipDropReceiveController(LatchConsentGate(), Counts())
        c.postIncoming(IncomingTransfer("iPhone", 2, 10L, null)); c.postProgress(30); c.postCanceled()
        val ui = FakeUi(); c.bind(ui)
        assertEquals(listOf("incoming:2", "canceled"), ui.calls)
    }

    @Test fun repeatedProgressIsSentOnceAndNothingFollowsACancel() {
        val ev = Counts(); val c = ClipDropReceiveController(LatchConsentGate(), ev)
        val ui = FakeUi(); c.bind(ui)
        c.postProgress(10); c.postProgress(10); c.postCanceled(); c.postProgress(50); c.postComplete(2); c.cancel()
        assertEquals(listOf("progress:10", "canceled"), ui.calls)
        assertEquals(0, ev.cancelRequested)
    }

    @Test fun promptTextsAreClipDropsNotBridgeShares() {
        val c = ClipDropReceiveController(LatchConsentGate(), Counts())
        assertEquals("ClipDrop", c.appTitle())
        assertEquals("iPhone", c.peerName())
        assertEquals("Files from \"iPhone\"", c.incomingLine())
        assertFalse(c.needsForegroundHop())
    }
}

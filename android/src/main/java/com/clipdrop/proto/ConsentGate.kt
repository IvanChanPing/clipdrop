// ConsentGate.kt — ClipDrop Android receiver core (PROTOCOL.md v0 consent gate)
//
// WHAT: the NORMATIVE consent gate — the receiver must NOT send the HELLO "OK" until the recipient
// accepts (PROTOCOL.md). `awaitConsent` BLOCKS the session thread until accept/decline/timeout.
// `AutoAcceptGate` is for tests; `LatchConsentGate` is the production one the UI thread resolves via
// accept()/decline() (Phase 3 wires it to the accept sheet). WHY: without this the O+ "hold near to
// send" consent step is lost and files transfer unasked. PURE KOTLIN (java.util.concurrent).
// STATUS: gate logic JVM-tested; the UI wiring is Phase 3.
package com.clipdrop.proto

import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

interface ConsentGate {
    /** BLOCKING; true = accepted, false = declined or timed out. */
    fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean

    /** True when the last [awaitConsent] returned false because nobody answered in time (not a Decline).
     *  Only the local result label uses it ("timeout"); the wire reply stays ERR:declined (PROTOCOL.md). */
    fun timedOut(): Boolean = false
}

/** Always accepts immediately — TEST ONLY. */
class AutoAcceptGate : ConsentGate {
    override fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean = true
}

/** Production gate: the session thread blocks in awaitConsent; the UI thread calls accept()/decline().
 *  First decision wins; a timeout counts as decline. */
class LatchConsentGate : ConsentGate {
    private val latch = CountDownLatch(1)
    @Volatile private var accepted = false
    @Volatile private var expired = false

    fun accept() { accepted = true; latch.countDown() }
    fun decline() { accepted = false; latch.countDown() }

    override fun awaitConsent(senderName: String?, timeoutMs: Long): Boolean {
        val decidedInTime = latch.await(timeoutMs, TimeUnit.MILLISECONDS)
        expired = !decidedInTime   // CountDownLatch.await: false = the waiting time elapsed first
        return decidedInTime && accepted
    }

    override fun timedOut(): Boolean = expired
}

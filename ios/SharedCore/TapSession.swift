import Foundation
import Combine   // ObservableObject / @Published live in Combine (not re-exported by Foundation)

/// TapSession — the lifecycle of ONE tap-to-share run, shared by the App Clip and the full app
/// (lives in SharedCore so both targets drive the identical flow; ROADMAP step 11 / P1).
///
/// WHAT: an observable phase machine (`launched → picking → ready → transferring → done|failed`).
/// WHY: it is what makes "tap again to send" work. The SECOND NFC tap arrives as a *repeat*
/// invocation of the same URL; `InvocationRouter` reads THIS phase to decide whether that repeat is
/// the "GO" gesture (only in `.ready`) or should be ignored. Per docs/DECISIONS.md D-OQ2 the second
/// tap is normally detected on the ANDROID side (Route 0), but the same `.ready → commit` transition
/// is also driven by the on-screen primary button (Route 3) and, if ever enabled, an iOS re-read
/// (Route 2) — one commit path, three possible triggers.
/// HOW TESTED: pure state, unit-tested via InvocationRouter (see docs/PLAN_NFC_RECEIVE_STEPS.md N2).
/// Mac-build-UNVERIFIED (no Xcode compile on this box).
enum TapPhase: Equatable {
    case launched      // opened from tap 1; invocation parsed, nothing staged yet
    case picking       // user is choosing files (send) or reviewing the incoming summary (receive)
    case ready         // staged + armed; waiting for GO (tap 2 / on-screen button)
    case transferring  // transfer in flight — further taps are ignored
    case done          // completed
    case failed        // ended without reaching done (error or user cancel)
}

@MainActor
final class TapSession: ObservableObject {
    /// The current run phase; UI observes this and InvocationRouter reads it to route repeat taps.
    @Published private(set) var phase: TapPhase = .launched
    /// The invocation this run is bound to (set when the run starts; nil before tap 1 is handled).
    @Published private(set) var invocation: Invocation?

    /// Bind a fresh run to an invocation (first tap, or a new run after done/failed).
    func start(_ inv: Invocation) {
        invocation = inv
        phase = .launched
    }

    /// Explicit phase transitions — kept as named methods so call sites read intent, not raw states.
    func beganPicking() { phase = .picking }
    func becameReady()  { phase = .ready }
    /// The GO gesture (tap 2 / button). Idempotent: only fires from `.ready`; returns whether it
    /// actually committed so a second GO in the same run is a no-op.
    @discardableResult
    func commitGo() -> Bool {
        guard phase == .ready else { return false }
        phase = .transferring
        return true
    }
    func finishedOK()   { phase = .done }
    func failed()       { phase = .failed }
}

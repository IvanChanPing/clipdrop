import Foundation

/// InvocationRouter — decides what an incoming invocation URL MEANS given the current run phase.
/// Shared by the App Clip and the full app (SharedCore; ROADMAP step 11 / P1). Pure and static so
/// it is trivially unit-testable (docs/PLAN_NFC_RECEIVE_STEPS.md N2 verify: two invocations in
/// `.ready` commit exactly once).
///
/// WHY: iOS delivers BOTH tap 1 and tap 2 (and any later taps) as the *same* universal-link
/// invocation — via `onContinueUserActivity`/`onOpenURL`. Nothing in the URL says "this is the
/// second tap"; only the app's own phase does. This router is the single place that disambiguates:
///   - first invocation (or a new run after done/failed) → START the flow
///   - a repeat while `.ready` → the GO gesture ("tap again to send")
///   - a repeat while `.picking`/`.transferring` → IGNORE (with a reason for a toast)
/// Per docs/DECISIONS.md D-OQ2 the GO is usually detected Android-side (Route 0); this router still
/// governs the iOS-visible cases (Route 2/3 and a foregrounded repeat invocation).
/// Mac-build-UNVERIFIED (no Xcode compile on this box).
enum InvocationOutcome: Equatable {
    case start(Invocation)   // begin a fresh run bound to this invocation
    case commitGo            // repeat while ready: this is the "go" tap
    case ignore(String)      // repeat that should be ignored; String = human reason for a toast/log
}

enum InvocationRouter {
    /// - Parameters:
    ///   - url: the invocation URL just delivered (tap 1, tap 2, or a stray re-open).
    ///   - phase: the current `TapSession.phase`.
    ///   - current: the invocation the active run is bound to (nil before any run).
    static func route(url: URL, phase: TapPhase, current: Invocation?) -> InvocationOutcome {
        guard let inv = Invocation(url: url) else {
            return .ignore("invalid invocation link")
        }
        switch phase {
        case .launched, .done, .failed:
            // No active run (or the last one finished) → start fresh on this invocation.
            return .start(inv)
        case .picking:
            return .ignore("still choosing files")
        case .ready:
            // The "tap again" GO. If it's somehow a different link mid-run, still treat as GO for the
            // run in progress (the URL carries the same session; a mismatch is not actionable here).
            _ = current
            return .commitGo
        case .transferring:
            return .ignore("already transferring")
        }
    }
}

import Foundation

/// Purpose: bounds a pending network operation without letting an obsolete timer close a newer one.
/// Invocation: V0ReceiveRun arms for connect/read/send and rearms a read only after actual byte progress.
/// Contract: main-actor ownership; monotonic time and generation are rechecked before expiry. The injected
/// scheduler/clock let tests advance time without waiting. Production uses a cancellable DispatchWorkItem.
/// Verification: TransferDeadlineTests covers early delivery, progress resets, cancellation and stale timers.
@MainActor
final class TransferDeadline {
    typealias Schedule = (TimeInterval, @escaping @MainActor () -> Void) -> DispatchWorkItem
    static let connectionTimeout: TimeInterval = 20  // Matches FileSender's establishment window.
    static let inactivityTimeout: TimeInterval = 30 // PROTOCOL.md receiver read timeout; also bounds writes.

    private let timeout: TimeInterval
    private let now: () -> TimeInterval
    private let schedule: Schedule
    private var generation: UInt64 = 0
    private var scheduled: DispatchWorkItem?

    init(timeout: TimeInterval,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         schedule: Schedule? = nil) {
        self.timeout = timeout
        self.now = now
        self.schedule = schedule ?? { delay, action in
            let work = DispatchWorkItem { Task { @MainActor in action() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    func arm(_ onTimeout: @escaping @MainActor () -> Void) {
        cancel()
        let expected = generation
        enqueue(generation: expected, expires: now() + timeout, onTimeout: onTimeout)
    }

    func cancel() {
        generation &+= 1
        scheduled?.cancel()
        scheduled = nil
    }

    private func enqueue(generation expected: UInt64, expires: TimeInterval,
                         onTimeout: @escaping @MainActor () -> Void) {
        scheduled = schedule(max(0, expires - now())) { [weak self] in
            guard let self, self.generation == expected else { return }
            // Reconfirm both operation ownership and its full minimum window at the terminal decision.
            guard self.now() >= expires else {
                self.enqueue(generation: expected, expires: expires, onTimeout: onTimeout)
                return
            }
            self.cancel()
            onTimeout()
        }
    }
}

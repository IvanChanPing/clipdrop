import XCTest
import Foundation
@testable import ClipDrop

/// Purpose: deterministic monotonic-time scheduler, including delivery of canceled/early callbacks.
/// Invocation: TransferDeadlineTests supplies this scheduler to the production deadline owner.
/// Contract: advancing time never waits or changes a system clock; actions run only when invoked by a test.
/// Verification: stale callbacks must remain harmless even if an executor has already dequeued them.
@MainActor
private final class DeadlineClock {
    var time: TimeInterval = 0
    var actions: [@MainActor () -> Void] = []
    func schedule(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> DispatchWorkItem {
        actions.append(action)
        return DispatchWorkItem {}
    }
    func deadline(_ timeout: TimeInterval = 30) -> TransferDeadline {
        TransferDeadline(timeout: timeout, now: { self.time }, schedule: { self.schedule($0, $1) })
    }
}

final class TransferDeadlineTests: XCTestCase {
    @MainActor func testEarlyCallbackCannotShortenMinimumWindow() {
        let clock = DeadlineClock(), deadline = clock.deadline()
        var expired = 0
        deadline.arm { expired += 1 }
        clock.time = 29; clock.actions[0]()
        XCTAssertEqual(expired, 0)
        clock.time = 30; clock.actions[1]()
        XCTAssertEqual(expired, 1)
        clock.actions[1]()
        XCTAssertEqual(expired, 1)
    }

    @MainActor func testProgressResetRejectsOlderTimer() {
        let clock = DeadlineClock(), deadline = clock.deadline()
        var expired = 0
        deadline.arm { expired += 1 }
        clock.time = 10; deadline.arm { expired += 1 }
        clock.time = 30; clock.actions[0]()
        XCTAssertEqual(expired, 0)
        clock.time = 40; clock.actions[1]()
        XCTAssertEqual(expired, 1)
    }

    @MainActor func testCancelRejectsAlreadyDequeuedTimer() {
        let clock = DeadlineClock(), deadline = clock.deadline()
        var expired = 0
        deadline.arm { expired += 1 }
        deadline.cancel()
        clock.time = 100; clock.actions[0]()
        XCTAssertEqual(expired, 0)
    }

    @MainActor func testConnectionUsesFullTwentySecondWindow() {
        let clock = DeadlineClock(), deadline = clock.deadline(TransferDeadline.connectionTimeout)
        var expired = false
        deadline.arm { expired = true }
        clock.time = 19; clock.actions[0]()
        XCTAssertFalse(expired)
        clock.time = 20; clock.actions[1]()
        XCTAssertTrue(expired)
        XCTAssertEqual(TransferDeadline.inactivityTimeout, 30)
    }
}

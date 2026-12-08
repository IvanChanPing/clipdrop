import XCTest
import Foundation
import Network
@testable import ClipDrop

private enum SendTestFailure: Error { case stopBeforeSocket }

@MainActor
private final class NoSocketProvider: SendConnectionProvider {
    var onStatus: ((SendConnectionStatus) -> Void)?
    var acquisitions = 0
    func acquire() async throws -> NWConnection {
        acquisitions += 1
        throw SendTestFailure.stopBeforeSocket
    }
    func cancel() {}
}

/// Purpose: holds the real coordinator exactly across hotspot-join's suspension boundary.
/// Invocation: injected joinHotspot closure; test continuations release only their own attempt.
/// Contract: no network or device setup changes; cancellation deliberately does not complete the join.
/// Verification: the coordinator must check retirement after the late callback returns.
@MainActor
private final class PausedHotspotJoin {
    var calls = 0
    var onStart: ((Int) -> Void)?
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func join() async {
        calls += 1
        print("DBG/sendrel join enter calls=\(calls) main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)")
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            print("DBG/sendrel join body calls=\(calls) onStartSet=\(onStart != nil) main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)")
            onStart?(calls)
            print("DBG/sendrel join onStart returned calls=\(calls)")
        }
        print("DBG/sendrel join resumed calls=\(calls) t=\(Date().timeIntervalSince1970)")
    }
    func release() { print("DBG/sendrel release waiting=\(waiting.count) t=\(Date().timeIntervalSince1970)"); waiting.removeFirst().resume() }
}

final class SendReliabilityTests: XCTestCase {
    private func file() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data([1, 2, 3]).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    @MainActor private func coordinator(_ provider: NoSocketProvider, _ join: PausedHotspotJoin) throws -> ClipSendCoordinator {
        let inv = Invocation(url: URL(string: "https://example.com/s?ssid=ClipDropTest&pass=password&host=192.168.49.1&port=1&code=123456")!)!
        let coord = ClipSendCoordinator(invocation: inv, connectionProviderFactory: { provider },
                                        joinHotspot: { _, _ in
                                            print("DBG/sendrel joinHotspot closure main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)")
                                            await join.join() })
        coord.pickedFiles([try file()])
        return coord
    }

    @MainActor func testCancelDuringJoinNeverAcquiresConnection() async throws {
        print("DBG/sendrel TEST testCancelDuringJoinNeverAcquiresConnection begin main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)"); defer { print("DBG/sendrel TEST testCancelDuringJoinNeverAcquiresConnection end t=\(Date().timeIntervalSince1970)") }
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        print("DBG/sendrel waiting started t=\(Date().timeIntervalSince1970)"); await fulfillment(of: [started], timeout: 2); print("DBG/sendrel wait returned t=\(Date().timeIntervalSince1970)")
        coord.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
        XCTAssertEqual(coord.state.phase, .failed)
        if case .deviceList(let my, _) = coord.state.panel.panel { XCTAssertEqual(my.first?.transfer, .canceled) }
        else { XCTFail("receiver tile missing") }
    }

    @MainActor func testResetRejectsLateJoinStateChanges() async throws {
        print("DBG/sendrel TEST testResetRejectsLateJoinStateChanges begin main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)"); defer { print("DBG/sendrel TEST testResetRejectsLateJoinStateChanges end t=\(Date().timeIntervalSince1970)") }
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        print("DBG/sendrel waiting started t=\(Date().timeIntervalSince1970)"); await fulfillment(of: [started], timeout: 2); print("DBG/sendrel wait returned t=\(Date().timeIntervalSince1970)")
        coord.reset(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
        XCTAssertEqual(coord.state.phase, .launched)
        XCTAssertEqual(coord.state.pickedCount, 0)
        if case .deviceList(let my, _) = coord.state.panel.panel { XCTAssertEqual(my.first?.transfer, .idle) }
        else { XCTFail("receiver tile missing") }
    }

    @MainActor func testDuplicateStartDoesNotDuplicateJoin() async throws {
        print("DBG/sendrel TEST testDuplicateStartDoesNotDuplicateJoin begin main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)"); defer { print("DBG/sendrel TEST testDuplicateStartDoesNotDuplicateJoin end t=\(Date().timeIntervalSince1970)") }
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        print("DBG/sendrel waiting started t=\(Date().timeIntervalSince1970)"); await fulfillment(of: [started], timeout: 2); print("DBG/sendrel wait returned t=\(Date().timeIntervalSince1970)")
        await coord.startSending()
        XCTAssertEqual(join.calls, 1)
        coord.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
    }

    @MainActor func testNewAttemptWaitsForRetiredJoinTeardown() async throws {
        print("DBG/sendrel TEST testNewAttemptWaitsForRetiredJoinTeardown begin main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)"); defer { print("DBG/sendrel TEST testNewAttemptWaitsForRetiredJoinTeardown end t=\(Date().timeIntervalSince1970)") }
        let firstStarted = expectation(description: "first join"), secondStarted = expectation(description: "second join")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { count in (count == 1 ? firstStarted : secondStarted).fulfill() }
        let coord = try coordinator(provider, join)
        let first = Task { await coord.startSending() }
        print("DBG/sendrel waiting firstStarted t=\(Date().timeIntervalSince1970)"); await fulfillment(of: [firstStarted], timeout: 2); print("DBG/sendrel wait first returned t=\(Date().timeIntervalSince1970)")
        coord.reset(); coord.pickedFiles([try file()])
        let second = Task { await coord.startSending() }
        join.release()
        await fulfillment(of: [secondStarted], timeout: 2)
        XCTAssertEqual(provider.acquisitions, 0)
        join.release()
        await first.value; await second.value
        XCTAssertEqual(join.calls, 2)
        XCTAssertEqual(provider.acquisitions, 1)
    }

    @MainActor func testCallerCancellationPropagatesToOwnedAttempt() async throws {
        print("DBG/sendrel TEST testCallerCancellationPropagatesToOwnedAttempt begin main=\(Thread.isMainThread) t=\(Date().timeIntervalSince1970)"); defer { print("DBG/sendrel TEST testCallerCancellationPropagatesToOwnedAttempt end t=\(Date().timeIntervalSince1970)") }
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        print("DBG/sendrel waiting started t=\(Date().timeIntervalSince1970)"); await fulfillment(of: [started], timeout: 2); print("DBG/sendrel wait returned t=\(Date().timeIntervalSince1970)")
        task.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
    }
}

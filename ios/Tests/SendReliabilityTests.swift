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
        await withCheckedContinuation { continuation in
            waiting.append(continuation)
            onStart?(calls)
        }
    }
    func release() { waiting.removeFirst().resume() }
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
                                        joinHotspot: { _, _ in await join.join() })
        coord.pickedFiles([try file()])
        return coord
    }

    @MainActor func testCancelDuringJoinNeverAcquiresConnection() async throws {
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        await fulfillment(of: [started], timeout: 30)
        coord.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
        XCTAssertEqual(coord.state.phase, .failed)
        if case .deviceList(let my, _) = coord.state.panel.panel { XCTAssertEqual(my.first?.transfer, .canceled) }
        else { XCTFail("receiver tile missing") }
    }

    @MainActor func testResetRejectsLateJoinStateChanges() async throws {
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        await fulfillment(of: [started], timeout: 30)
        coord.reset(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
        XCTAssertEqual(coord.state.phase, .launched)
        XCTAssertEqual(coord.state.pickedCount, 0)
        if case .deviceList(let my, _) = coord.state.panel.panel { XCTAssertEqual(my.first?.transfer, .idle) }
        else { XCTFail("receiver tile missing") }
    }

    @MainActor func testDuplicateStartDoesNotDuplicateJoin() async throws {
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        await fulfillment(of: [started], timeout: 30)
        await coord.startSending()
        XCTAssertEqual(join.calls, 1)
        coord.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
    }

    @MainActor func testNewAttemptWaitsForRetiredJoinTeardown() async throws {
        let firstStarted = expectation(description: "first join"), secondStarted = expectation(description: "second join")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { count in (count == 1 ? firstStarted : secondStarted).fulfill() }
        let coord = try coordinator(provider, join)
        let first = Task { await coord.startSending() }
        await fulfillment(of: [firstStarted], timeout: 30)
        coord.reset(); coord.pickedFiles([try file()])
        let second = Task { await coord.startSending() }
        join.release()
        await fulfillment(of: [secondStarted], timeout: 30)
        XCTAssertEqual(provider.acquisitions, 0)
        join.release()
        await first.value; await second.value
        XCTAssertEqual(join.calls, 2)
        XCTAssertEqual(provider.acquisitions, 1)
    }

    @MainActor func testCallerCancellationPropagatesToOwnedAttempt() async throws {
        let started = expectation(description: "join started")
        let provider = NoSocketProvider(), join = PausedHotspotJoin()
        join.onStart = { _ in started.fulfill() }
        let coord = try coordinator(provider, join)
        let task = Task { await coord.startSending() }
        await fulfillment(of: [started], timeout: 30)
        task.cancel(); join.release(); await task.value
        XCTAssertEqual(provider.acquisitions, 0)
    }
}

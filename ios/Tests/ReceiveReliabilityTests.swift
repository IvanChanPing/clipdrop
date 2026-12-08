import XCTest
import Foundation
@testable import ClipDrop

private enum StorageTestFailure: Error { case injected }

/// Purpose: regress real storage operations, including failures without exhausting or corrupting a device.
/// Invocation: existing ClipDropTests Xcode scheme discovers this file through the Tests directory.
/// Contract: each test owns an isolated temporary directory and removes only that directory afterward.
/// Verification: assertions cover persisted bytes, manifest readability and no-overwrite publication.
final class AppGroupStoreReliabilityTests: XCTestCase {
    private func store() -> AppGroupStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return AppGroupStore(inboxRoot: url)
    }

    func testTemporaryLookingNamesAreCommittedAndDeduplicated() throws {
        let s = store(); try s.createSession("S")
        for byte: UInt8 in [1, 2] {
            let w = try s.makeFileWriter(session: "S")
            try w.append(Data([byte]))
            _ = try w.commit(suggestedName: ".tmp-photo.jpg", existing: s.existingNames(session: "S"))
        }
        XCTAssertEqual(s.existingNames(session: "S"), [".tmp-photo.jpg", ".tmp-photo (1).jpg"])
        XCTAssertEqual(try Data(contentsOf: s.filesDir("S").appendingPathComponent(".tmp-photo.jpg")), Data([1]))
    }

    func testStaleNameSnapshotCannotOverwriteExistingFile() throws {
        let s = store(); try s.createSession("S")
        let first = try s.makeFileWriter(session: "S")
        try first.append(Data([1])); _ = try first.commit(suggestedName: "same.bin", existing: [])
        let next = try s.makeFileWriter(session: "S")
        defer { next.discard() }
        try next.append(Data([2]))
        XCTAssertThrowsError(try next.commit(suggestedName: "same.bin", existing: []))
        XCTAssertEqual(try Data(contentsOf: s.filesDir("S").appendingPathComponent("same.bin")), Data([1]))
    }

    func testLongExtensionIncludesDeduplicationSuffixInByteBudget() {
        let name = "a." + String(repeating: "x", count: 253)
        let result = AppGroupStore.sanitize(name, existing: [name])
        XCTAssertLessThanOrEqual(result.utf8.count, 255)
        XCTAssertNotEqual(result, name)
        XCTAssertTrue(result.contains(" (1)"))
    }

    func testMultibyteExtensionIncludesSuffixInByteBudget() {
        let name = AppGroupStore.sanitize("a." + String(repeating: "界", count: 100), existing: [])
        let result = AppGroupStore.sanitize(name, existing: [name])
        XCTAssertLessThanOrEqual(result.utf8.count, 255)
        XCTAssertNotEqual(result, name)
        XCTAssertNotNil(result.data(using: .utf8))
    }

    func testSynchronizationFailureDoesNotPublishFile() throws {
        let s = store(); try s.createSession("S")
        let w = try ReceiveFileWriter(filesDir: s.filesDir("S"), synchronize: { _ in throw StorageTestFailure.injected })
        defer { w.discard() }
        try w.append(Data([1]))
        XCTAssertThrowsError(try w.commit(suggestedName: "a.bin", existing: []))
        XCTAssertTrue(s.existingNames(session: "S").isEmpty)
    }

    func testCloseFailureDoesNotPublishFile() throws {
        let s = store(); try s.createSession("S")
        let w = try ReceiveFileWriter(filesDir: s.filesDir("S"), close: { _ in throw StorageTestFailure.injected })
        defer { w.discard() }
        try w.append(Data([1]))
        XCTAssertThrowsError(try w.commit(suggestedName: "a.bin", existing: []))
        XCTAssertTrue(s.existingNames(session: "S").isEmpty)
    }

    func testFailedManifestReplacementPreservesPreviousBytes() throws {
        let s = store()
        let first = ReceiveManifest(sender: "peer", date: Date(), files: [])
        try s.writeManifest(session: "S", first)
        let url = s.sessionDir("S").appendingPathComponent("manifest.json")
        let before = try Data(contentsOf: url)
        let failing = AppGroupStore(inboxRoot: s.inboxRoot, writeManifestData: { _, _ in throw StorageTestFailure.injected })
        XCTAssertThrowsError(try failing.writeManifest(session: "S", first))
        XCTAssertEqual(try Data(contentsOf: url), before)
        XCTAssertEqual(try s.readManifest(session: "S").sender, "peer")
    }

    func testAtomicManifestReplacementKeepsSchema() throws {
        let s = store()
        try s.writeManifest(session: "S", ReceiveManifest(sender: "first", date: Date(), files: []))
        let file = ReceivedFileMeta(name: "a.bin", mime: "application/octet-stream", size: 1, index: 0)
        try s.writeManifest(session: "S", ReceiveManifest(sender: "second", date: Date(), files: [file]))
        XCTAssertEqual(try s.readManifest(session: "S").files, [file])
        XCTAssertEqual(try s.readManifest(session: "S").sender, "second")
    }
}

/// Purpose: model the actual pull/ack boundary, so consumer failure must prevent the next ACK-producing pull.
/// Invocation: ReceiveReliabilityTests injects this source into the real ReceiveCoordinator.
/// Contract: counts starts and idempotent cleanup; the acknowledgment occurs only after DONE was consumed.
/// Verification: storage and validation failures assert acknowledgment is never requested.
@MainActor
private final class TrackingReceiveSource: ReceiveByteSource {
    let values: [ReceiveEvent]
    var starts = 0
    var cancellations = 0
    var acknowledged = false
    private var stopped = false

    init(_ values: [ReceiveEvent]) { self.values = values }
    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        starts += 1
        var index = 0
        return AsyncThrowingStream(unfolding: {
            if self.stopped { throw CancellationError() }
            guard index < self.values.count else {
                self.acknowledged = self.values.last == .done
                return nil
            }
            defer { index += 1 }
            return self.values[index]
        })
    }
    func cancel() {
        guard !stopped else { return }
        stopped = true; cancellations += 1
    }
}

@MainActor
private final class SuspendedReceiveSource: ReceiveByteSource {
    let started: XCTestExpectation
    var starts = 0
    var cancellations = 0
    private var continuation: CheckedContinuation<ReceiveEvent?, Error>?
    init(started: XCTestExpectation) { self.started = started }
    func events() -> AsyncThrowingStream<ReceiveEvent, Error> {
        starts += 1
        return AsyncThrowingStream(unfolding: {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                self.started.fulfill()
            }
        })
    }
    func cancel() {
        guard cancellations == 0 else { return }
        cancellations += 1
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }
}

/// Purpose: checks coordinator/storage/producer boundaries through the production coordinator.
/// Invocation: existing unit-test scheme; no Wi-Fi, Photos permission or physical device is required.
/// Contract: fake event sources replace transport only; file writes and the coordinator remain real.
/// Verification: these regressions require execution on the authorized Mac/Xcode test route.
final class ReceiveReliabilityTests: XCTestCase {
    private func root() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func events(count: Int = 1) -> [ReceiveEvent] {
        var result: [ReceiveEvent] = []
        for i in 0..<count {
            result += [.fileStart(.init(name: "\(i).bin", mime: "application/octet-stream", size: 1, index: i, count: count)),
                       .fileChunk(Data([UInt8(i)])), .fileEnd]
        }
        return result + [.done]
    }

    @MainActor private func coordinator(_ source: ReceiveByteSource, store: AppGroupStore?, count: Int = 1) -> ReceiveCoordinator {
        ReceiveCoordinator(senderName: "peer", source: source,
                           offer: .init(sender: "peer", firstFile: "", count: count, totalBytes: Int64(count)),
                           store: store, sessionID: "S")
    }

    @MainActor func testManifestFailureStopsBeforeAcknowledgmentAndRetainsFile() async {
        let s = AppGroupStore(inboxRoot: root(), writeManifestData: { _, _ in throw StorageTestFailure.injected })
        let source = TrackingReceiveSource(events())
        let coord = coordinator(source, store: s)
        await coord.accept()
        XCTAssertFalse(source.acknowledged)
        XCTAssertEqual(source.cancellations, 1)
        XCTAssertEqual(coord.state.transfer, .disconnected)
        XCTAssertEqual(s.existingNames(session: "S"), ["0.bin"])
    }

    @MainActor func testSecondManifestFailureRetainsFirstManifestAndBothFiles() async throws {
        var writes = 0
        let s = AppGroupStore(inboxRoot: root(), writeManifestData: { data, url in
            writes += 1
            if writes == 2 { throw StorageTestFailure.injected }
            try data.write(to: url, options: .atomic)
        })
        let source = TrackingReceiveSource(events(count: 2))
        await coordinator(source, store: s, count: 2).accept()
        XCTAssertFalse(source.acknowledged)
        XCTAssertEqual(s.existingNames(session: "S"), ["0.bin", "1.bin"])
        XCTAssertEqual(try s.readManifest(session: "S").files.map(\.name), ["0.bin"])
    }

    @MainActor func testSuccessCleansUpAndManifestWritesStayOffMainThread() async {
        var usedMainThread = false
        let s = AppGroupStore(inboxRoot: root(), writeManifestData: { data, url in
            usedMainThread = usedMainThread || Thread.isMainThread
            try data.write(to: url, options: .atomic)
        })
        let source = TrackingReceiveSource(events())
        let coord = coordinator(source, store: s)
        await coord.accept()
        XCTAssertTrue(source.acknowledged)
        XCTAssertFalse(usedMainThread)
        XCTAssertEqual(source.cancellations, 1)
        XCTAssertEqual(coord.state.transfer, .done)
    }

    @MainActor func testValidationFailureClosesProducerWithoutAcknowledgment() async {
        let source = TrackingReceiveSource([.fileStart(.init(name: "a", mime: "x", size: 1, index: 1, count: 1)), .done])
        let coord = coordinator(source, store: AppGroupStore(inboxRoot: root()))
        await coord.accept()
        XCTAssertFalse(source.acknowledged)
        XCTAssertEqual(source.cancellations, 1)
        XCTAssertEqual(coord.state.transfer, .disconnected)
    }

    @MainActor func testRepeatedAcceptStartsOnlyOneSource() async {
        let started = expectation(description: "receive waiting")
        let source = SuspendedReceiveSource(started: started)
        let coord = coordinator(source, store: AppGroupStore(inboxRoot: root()))
        let task = Task { await coord.accept() }
        await fulfillment(of: [started], timeout: 2)
        await coord.accept()
        coord.confirmCancel()
        await task.value
        XCTAssertEqual(source.starts, 1)
        XCTAssertEqual(source.cancellations, 1)
        XCTAssertEqual(coord.state.transfer, .canceled)
    }

    @MainActor func testMissingStorageNeverStartsProducer() async {
        let source = TrackingReceiveSource(events())
        let coord = coordinator(source, store: nil)
        await coord.accept()
        XCTAssertEqual(source.starts, 0)
        XCTAssertEqual(source.cancellations, 1)
        XCTAssertEqual(coord.state.transfer, .disconnected)
    }

    @MainActor func testDeclineCannotLaterStartTransfer() async {
        let source = TrackingReceiveSource(events())
        let coord = coordinator(source, store: AppGroupStore(inboxRoot: root()))
        coord.decline(); await coord.accept()
        XCTAssertEqual(source.starts, 0)
        XCTAssertEqual(coord.state.transfer, .canceled)
    }

    @MainActor func testZeroFileDoneStillPublishesManifest() async throws {
        let s = AppGroupStore(inboxRoot: root())
        let source = TrackingReceiveSource([.done])
        let coord = coordinator(source, store: s, count: 0)
        await coord.accept()
        XCTAssertTrue(source.acknowledged)
        XCTAssertTrue(try s.readManifest(session: "S").files.isEmpty)
    }
}

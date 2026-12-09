// ReceiveTests.swift — ClipDrop unit tests (docs/PLAN_NFC_RECEIVE_STEPS.md R1/R2 verify)
//
// WHAT: verifies AppGroupStore (name sanitizer, atomic commit, manifest round-trip) and the
// ReceiveCoordinator caps/atomicity (FakeByteSource: two files + a truncated third → exactly two committed,
// no partial under a real name), unavailable-transport fail-closed behavior, and missing-App-Group rejection.
// Uses a temp dir standing in for the App-Group container. Run via xcodebuild.
import XCTest
@testable import ClipDrop

final class AppGroupStoreTests: XCTestCase {
    private func tempStore() -> AppGroupStore {
        AppGroupStore(inboxRoot: FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdrop-test-\(UUID().uuidString)"))
    }

    func testSanitizeBasenameAndControl() {
        XCTAssertEqual(AppGroupStore.sanitize("a/b/c.jpg", existing: []), "c.jpg")
        XCTAssertEqual(AppGroupStore.sanitize("bad\\name.png", existing: []), "badname.png")
        XCTAssertEqual(AppGroupStore.sanitize("a\u{7f}b.txt", existing: []), "ab.txt")
        XCTAssertEqual(AppGroupStore.sanitize("..", existing: []), "file")
        XCTAssertEqual(AppGroupStore.sanitize("", existing: []), "file")
    }
    func testSanitizeDeDupe() {
        XCTAssertEqual(AppGroupStore.sanitize("x.jpg", existing: ["x.jpg"]), "x (1).jpg")
        XCTAssertEqual(AppGroupStore.sanitize("x.jpg", existing: ["x.jpg", "x (1).jpg"]), "x (2).jpg")
    }
    func testAtomicCommitOnlyAfterFullFile() throws {
        let store = tempStore(); try store.createSession("S")
        let w = try store.makeFileWriter(session: "S")
        try w.append(Data([1, 2, 3]))
        XCTAssertFalse(store.existingNames(session: "S").contains("a.bin"))   // not under real name yet
        let name = try w.commit(suggestedName: "a.bin", existing: [])
        XCTAssertEqual(name, "a.bin")
        XCTAssertTrue(store.existingNames(session: "S").contains("a.bin"))
    }
    func testManifestRoundTrip() throws {
        let store = tempStore(); try store.createSession("S")
        let files = [ReceivedFileMeta(name: "a.jpg", mime: "image/jpeg", size: 3, index: 0)]
        try store.writeManifest(session: "S", ReceiveManifest(sender: "Pixel", date: Date(), files: files))
        let read = try store.readManifest(session: "S")
        XCTAssertEqual(read.sender, "Pixel")
        XCTAssertEqual(read.files, files)
    }
}

final class ReceiveCoordinatorTests: XCTestCase {
    private func tempStore() -> AppGroupStore {
        AppGroupStore(inboxRoot: FileManager.default.temporaryDirectory
            .appendingPathComponent("clipdrop-test-\(UUID().uuidString)"))
    }
    private func file(_ name: String, _ idx: Int, _ count: Int, _ bytes: [UInt8]) -> FakeByteSource.File {
        FakeByteSource.File(meta: .init(name: name, mime: "image/jpeg", size: Int64(bytes.count),
                                        index: idx, count: count), data: Data(bytes))
    }

    @MainActor func testTwoOfThreeCommittedOnTruncation() async {
        let store = tempStore()
        let src = FakeByteSource(sender: "Pixel",
            files: [file("a.jpg", 0, 3, [1, 2, 3]), file("b.jpg", 1, 3, [4, 5])],
            truncatedTail: .init(name: "c.jpg", mime: "image/jpeg", size: 100, index: 2, count: 3),
            partialBytes: 50)
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "a.jpg", count: 3, totalBytes: 105)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: src, offer: offer,
                                       store: store, sessionID: "S1")
        await coord.accept()
        let names = store.existingNames(session: "S1")
        XCTAssertEqual(names, ["a.jpg", "b.jpg"])          // exactly two, no c.jpg
        XCTAssertEqual(coord.state.transfer, .disconnected) // never DONE — truncated tail
        XCTAssertEqual((try? store.readManifest(session: "S1"))?.files.count, 2)
    }

    @MainActor func testAllCommittedReachesDone() async {
        let store = tempStore()
        let src = FakeByteSource(sender: "Pixel",
            files: [file("a.jpg", 0, 2, [1, 2, 3]), file("b.jpg", 1, 2, [4, 5])])
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "a.jpg", count: 2, totalBytes: 5)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: src, offer: offer,
                                       store: store, sessionID: "S2")
        await coord.accept()
        XCTAssertEqual(store.existingNames(session: "S2"), ["a.jpg", "b.jpg"])
        XCTAssertEqual(coord.state.transfer, .done)
        XCTAssertEqual(coord.state.itemKind, .photos)   // link had no kind; two JPEGs arrived
    }

    /// 2026-12-09: a .bin in the batch said "3 photos received"; the real types now decide at DONE.
    @MainActor func testDoneLabelKindComesFromReceivedTypes() async {
        let store = tempStore()
        let bin = FakeByteSource.File(meta: .init(name: "blob.bin", mime: "application/octet-stream", size: 2,
                                                  index: 1, count: 2), data: Data([9, 9]))
        let src = FakeByteSource(sender: "Pixel", files: [file("a.jpg", 0, 2, [1, 2, 3]), bin])
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "", count: 2, totalBytes: 5,
                                                   kind: .photos)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: src, offer: offer,
                                       store: store, sessionID: "S9")
        XCTAssertEqual(coord.state.itemKind, .photos)   // the link's word until files arrive
        await coord.accept()
        XCTAssertEqual(coord.state.transfer, .done)
        XCTAssertEqual(coord.state.itemKind, .files)    // the real types win at DONE
    }

    @MainActor func testUnavailableTransportNeverReportsDone() async {
        let store = tempStore()
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "a.jpg",
                                                   count: 1, totalBytes: 3)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: UnavailableByteSource(),
                                       offer: offer, store: store, sessionID: "S3")
        await coord.accept()
        XCTAssertEqual(coord.state.transfer, .disconnected)
        XCTAssertTrue(store.existingNames(session: "S3").isEmpty)
    }

    @MainActor func testMissingAppGroupNeverConsumesOrReportsDone() async {
        let src = FakeByteSource(sender: "Pixel", files: [file("a.jpg", 0, 1, [1, 2, 3])])
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "a.jpg",
                                                   count: 1, totalBytes: 3)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: src, offer: offer,
                                       store: nil, sessionID: "S4")
        await coord.accept()
        XCTAssertEqual(coord.state.transfer, .disconnected)
    }

    @MainActor func testDoneMustMatchInvocationOfferSummary() async {
        let store = tempStore()
        let src = FakeByteSource(sender: "Pixel", files: [file("a.jpg", 0, 1, [1, 2, 3])])
        let offer = OShareReceiveScreenState.Offer(sender: "Pixel", firstFile: "a.jpg",
                                                   count: 2, totalBytes: 3)
        let coord = ReceiveCoordinator(senderName: "Pixel", source: src, offer: offer,
                                       store: store, sessionID: "S5")
        await coord.accept()
        XCTAssertEqual(coord.state.transfer, .disconnected)
    }
}

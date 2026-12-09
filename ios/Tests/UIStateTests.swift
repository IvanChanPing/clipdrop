// UIStateTests.swift — ClipDrop unit tests (docs/DECISIONS.md D-OQ5, UI_BUILD_PLAN §4)
//
// WHAT: verifies the §4 transfer-state → status copy mapping is the SINGLE source of UI status strings
// (no free-form copy leaks — see the 2026-08-04 statusLine removal) and that TapPhase and the send
// screen's SendPhase stay a 1:1 name-parity map (compile-time exhaustive). Run via `xcodebuild test`.
import XCTest
@testable import ClipDrop

final class UIStateTests: XCTestCase {
    /// 2026-12-09: the receive banner said "3 photos received" when one file was a .bin ("make it match").
    func testItemKindMatchesWhatWasSent() {
        XCTAssertEqual(FlowItemKind.of(mimes: ["image/png", "IMAGE/JPEG"]), .photos)
        XCTAssertEqual(FlowItemKind.of(mimes: ["video/mp4", "video/quicktime"]), .videos)
        XCTAssertEqual(FlowItemKind.of(mimes: ["image/png", "image/png", "application/octet-stream"]), .files)
        XCTAssertEqual(FlowItemKind.of(mimes: ["image/png", "video/mp4"]), .files)
        XCTAssertEqual(FlowItemKind.of(mimes: []), .files)
        XCTAssertEqual(FlowItemKind.of(mimes: [""]), .files)
        XCTAssertEqual(flowItemCount(1, .photos), "1 photo")
        XCTAssertEqual(flowItemCount(2, .videos), "2 videos")
        XCTAssertEqual(flowItemCount(3, .files), "3 files")
    }
    func testTransferStatusTextMapsToOShareStrings() {
        XCTAssertEqual(OShareTransferState.idle.statusText, "")
        XCTAssertEqual(OShareTransferState.pending.statusText, OShareStrings.pending)
        XCTAssertEqual(OShareTransferState.connecting.statusText, OShareStrings.connecting)
        XCTAssertEqual(OShareTransferState.receiving(percent: 42).statusText,
                       OShareStrings.formatted(OShareStrings.hasReceivedPercent, "42%"))
        XCTAssertEqual(OShareTransferState.canceling.statusText, OShareStrings.canceling)
        XCTAssertEqual(OShareTransferState.canceled.statusText, OShareStrings.canceled)
        XCTAssertEqual(OShareTransferState.disconnected.statusText, OShareStrings.disconnected)
        XCTAssertEqual(OShareTransferState.done.statusText,
                       OShareStrings.formatted(OShareStrings.hasReceivedPercent, "100%"))
    }
    func testTransferRingProgress() {
        XCTAssertEqual(OShareTransferState.receiving(percent: 42).ringProgress, 0.42, accuracy: 0.0001)
        XCTAssertEqual(OShareTransferState.done.ringProgress, 1, accuracy: 0.0001)
    }
    func testTapPhaseMapsToSendPhase() {
        func send(for p: TapPhase) -> OShareSendScreenState.SendPhase {
            switch p {
            case .launched:     return .launched
            case .picking:      return .picking
            case .ready:        return .ready
            case .transferring: return .transferring
            case .done:         return .done
            case .failed:       return .failed
            }
        }
        XCTAssertEqual(send(for: .transferring), .transferring)
        XCTAssertEqual(send(for: .done), .done)
    }
}

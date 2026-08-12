// CoreInvocationTests.swift — ClipDrop unit tests (docs/DECISIONS.md D-OQ5, PLAN_NFC_RECEIVE_STEPS N2)
//
// WHAT: pure-logic tests for the tap/invocation core — Invocation URL parsing (mode default + n/bytes +
// reject rules), InvocationRouter phase routing, and TapSession.commitGo idempotency ("two invocations in
// .ready commit exactly once"). WHY: these are the make-or-break wiring contracts; being pure, they are
// the highest-value things the macOS CI run can actually verify. Run: `xcodebuild test -scheme ClipDrop`.
import XCTest
@testable import ClipDrop

final class CoreInvocationTests: XCTestCase {
    private func url(_ q: String) -> URL { URL(string: "https://x.example/s?\(q)")! }
    private let base = "ssid=Net&pass=pw&host=192.168.49.1&port=8080&code=1234&name=Pixel"

    func testParsesRequiredFieldsAndDefaultsToRecv() {
        let inv = Invocation(url: url(base))
        XCTAssertNotNil(inv)
        XCTAssertEqual(inv?.ssid, "Net")
        XCTAssertEqual(inv?.port, 8080)
        XCTAssertEqual(inv?.name, "Pixel")
        XCTAssertEqual(inv?.mode, .recv)
        XCTAssertNil(inv?.incomingCount)
    }
    func testModeSendParsesIncomingSummary() {
        let inv = Invocation(url: url(base + "&mode=send&n=3&bytes=12345"))
        XCTAssertEqual(inv?.mode, .send)
        XCTAssertEqual(inv?.incomingCount, 3)
        XCTAssertEqual(inv?.incomingBytes, 12345)
    }
    func testNameDefaultsWhenAbsent() {
        XCTAssertEqual(Invocation(url: url("ssid=N&pass=p&host=h&port=1&code=c"))?.name, "device")
    }
    func testRejectsMissingRequiredField() {
        XCTAssertNil(Invocation(url: url("pass=pw&host=h&port=8080&code=1234")))
    }
    func testRejectsZeroAndNonNumericPort() {
        XCTAssertNil(Invocation(url: url("ssid=N&pass=p&host=h&port=0&code=c")))
        XCTAssertNil(Invocation(url: url("ssid=N&pass=p&host=h&port=abc&code=c")))
    }
    func testUnknownModeFallsBackToRecv() {
        XCTAssertEqual(Invocation(url: url(base + "&mode=bogus"))?.mode, .recv)
    }

    func testReverseBootstrapRequestRejectsUnsafeCandidatesAndBoundsBody() throws {
        XCTAssertThrowsError(try ReverseBootstrapRequest(candidates: [], expectedPath: "/bootstrap") { _ in Data([1]) })
        XCTAssertThrowsError(try ReverseBootstrapRequest(
            candidates: [URL(string: "https://192.168.1.1:8080/bootstrap")!],
            expectedPath: "/bootstrap") { _ in Data([1]) })
        XCTAssertThrowsError(try ReverseBootstrapRequest(
            candidates: [URL(string: "http://example.com:8080/bootstrap")!],
            expectedPath: "/bootstrap") { _ in Data([1]) })
        XCTAssertThrowsError(try ReverseBootstrapRequest(
            candidates: [URL(string: "http://8.8.8.8:8080/bootstrap")!],
            expectedPath: "/bootstrap") { _ in Data([1]) })
        XCTAssertThrowsError(try ReverseBootstrapRequest(
            candidates: [URL(string: "http://010.0.0.1:8080/bootstrap")!],
            expectedPath: "/bootstrap") { _ in Data([1]) })
        XCTAssertThrowsError(try ReverseBootstrapRequest(
            candidates: [URL(string: "http://192.168.1.1:8080/other")!],
            expectedPath: "/bootstrap") { _ in Data([1]) })

        let valid = try ReverseBootstrapRequest(
            candidates: [URL(string: "http://192.168.1.1:8080/bootstrap")!],
            expectedPath: "/bootstrap") { port in Data("sealed:\(port)".utf8) }
        XCTAssertEqual(try valid.body(listenerPort: 43210), Data("sealed:43210".utf8))
        XCTAssertThrowsError(try valid.body(listenerPort: 0))
    }

    func testRouterStartsFreshWhenNoRun() {
        let inv = Invocation(url: url(base))!
        XCTAssertEqual(InvocationRouter.route(url: url(base), phase: .launched, current: nil), .start(inv))
        XCTAssertEqual(InvocationRouter.route(url: url(base), phase: .done, current: inv), .start(inv))
        XCTAssertEqual(InvocationRouter.route(url: url(base), phase: .failed, current: inv), .start(inv))
    }
    func testRouterGoOnlyWhenReady() {
        XCTAssertEqual(InvocationRouter.route(url: url(base), phase: .ready, current: nil), .commitGo)
    }
    func testRouterIgnoresMidRun() {
        if case .ignore = InvocationRouter.route(url: url(base), phase: .picking, current: nil) {} else { XCTFail(".picking should ignore") }
        if case .ignore = InvocationRouter.route(url: url(base), phase: .transferring, current: nil) {} else { XCTFail(".transferring should ignore") }
    }
    func testRouterIgnoresInvalidURL() {
        if case .ignore = InvocationRouter.route(url: url("garbage=1"), phase: .launched, current: nil) {} else { XCTFail("invalid URL should ignore") }
    }

    @MainActor func testCommitGoIsIdempotent() {
        let s = TapSession()
        XCTAssertFalse(s.commitGo())
        s.becameReady()
        XCTAssertTrue(s.commitGo())
        XCTAssertFalse(s.commitGo())
        XCTAssertEqual(s.phase, .transferring)
    }
}

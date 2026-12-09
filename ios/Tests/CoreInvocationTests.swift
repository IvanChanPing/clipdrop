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
    func testKindParsesAndDefaultsToFiles() {
        XCTAssertEqual(Invocation(url: url(base + "&mode=send&n=2&kind=photos"))?.incomingKind, .photos)
        XCTAssertEqual(Invocation(url: url(base + "&mode=send&n=2&kind=videos"))?.incomingKind, .videos)
        XCTAssertEqual(Invocation(url: url(base + "&mode=send&n=2"))?.incomingKind, .files)   // older Android link
        XCTAssertEqual(Invocation(url: url(base + "&mode=send&n=2&kind=bogus"))?.incomingKind, .files)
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

    func testParsesAndAuthenticatesReverseBootstrapEnvelope() throws {
        let secret = Data(repeating: 0x5a, count: 32).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let inv = Invocation(url: url(base + "&bp=9090&ba=00112233445566778899aabbccddeeff&bt=\(secret)"))
        XCTAssertEqual(inv?.reverseBootstrap?.port, 9090)
        XCTAssertEqual(inv?.reverseBootstrap?.attempt.count, 16)
        XCTAssertEqual(inv?.reverseBootstrap?.secret.count, 32)
        let request = try XCTUnwrap(inv?.reverseBootstrap).makeRequest(host: "192.168.49.1")
        let body = try request.body(listenerPort: 43210)
        XCTAssertEqual(body.count, 54)
        XCTAssertEqual(String(data: body.prefix(4), encoding: .utf8), "CDB0")
        XCTAssertEqual(Array(body[20..<22]), [0xa8, 0xca])
        XCTAssertEqual(body.map { String(format: "%02x", $0) }.joined(),
                       "4344423000112233445566778899aabbccddeeffa8ca" +
                       "7f3a1960066c23cc9d6c6a0b4d9ffa4209a6ec6c23fee2c4668e92ee13c63380")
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

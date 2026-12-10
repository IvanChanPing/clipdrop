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

    // Same inert credential/field fixture as Android InvocationUrlTest; legacy tests above stay separate.
    private let clipPrefix = "https://clipdrop.example/s"
    private let clipQuery = "ssid=DIRECT-ab-Pixel8&pass=A1b2C3d4E5f6&host=192.168.49.1" +
        "&port=52171&code=000123&name=Pixel%208&mode=recv&bp=52172" +
        "&ba=00112233445566778899aabbccddeeff&bt=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

    private func strict(_ raw: String) -> Invocation.ClipEntry {
        Invocation.appClipEntry(rawURL: raw, trustedHost: "clipdrop.example")
    }

    private func clipSession(_ query: String) throws -> Invocation {
        guard case .session(let invocation) = strict(clipPrefix + "?" + query) else {
            XCTFail("Expected valid inert session fixture")
            throw NSError(domain: "ClipEntryTest", code: 1)
        }
        return invocation
    }

    func testStrictEntryCrossLanguageFixtureAndIdentity() throws {
        let inv = try clipSession(clipQuery + "&sid=0123456789abcdef&aw=1")
        XCTAssertEqual(inv.mode, .recv)
        XCTAssertEqual(inv.code, "000123")
        XCTAssertEqual(inv.name, "Pixel 8")
        XCTAssertTrue(inv.awareAvailable)
        XCTAssertEqual(inv, try clipSession(clipQuery + "&sid=fedcba9876543210&aw=1"))
        XCTAssertEqual(try inv.reverseBootstrap?.makeRequest(host: inv.host).body(listenerPort: 43210).count, 54)
        let reverseOrder = clipQuery.split(separator: "&").reversed().joined(separator: "&")
        XCTAssertEqual(try clipSession(reverseOrder), try clipSession(clipQuery))
        let send = try clipSession(clipQuery.replacingOccurrences(of: "mode=recv", with: "mode=send") +
            "&n=3&bytes=0&kind=photos")
        XCTAssertEqual(send.mode, .send)
        XCTAssertEqual(send.incomingCount, 3)
        XCTAssertEqual(send.incomingBytes, 0)
        XCTAssertEqual(send.incomingKind, .photos)
    }

    func testStrictEntryLandingAndExactEnvelope() {
        XCTAssertEqual(strict(clipPrefix), .landing)
        XCTAssertEqual(Invocation.appClipEntry(rawURL: clipPrefix, trustedHost: ""), .invalid("configuration"))
        for prefix in ["http://clipdrop.example/s", "https://other.example/s", "https://CLIPDROP.example/s",
                       "https://user@clipdrop.example/s", "https://clipdrop.example:443/s",
                       "https://clipdrop.example/s/", "https://clipdrop.example/s/other",
                       "https://clipdrop.example/something", "https://clipdrop.example/%73",
                       "https://clipdrop.example/S"] {
            if case .invalid = strict(prefix + "?" + clipQuery) {} else { XCTFail("Envelope accepted") }
        }
        XCTAssertEqual(strict(clipPrefix + "?" + clipQuery + "#fragment"), .invalid("envelope"))
        XCTAssertEqual(strict(clipPrefix + "?"), .invalid("query"))
    }

    func testStrictEntryEncodingDuplicatesAndUnknownKeys() throws {
        let escaped = clipQuery.replacingOccurrences(of: "ssid=DIRECT-ab-Pixel8", with: "ssid=%20%2B%26%3D%25%23%2A~%C3%A9")
        XCTAssertEqual(try clipSession(escaped).ssid, " +&=%#*~é")
        XCTAssertEqual(try clipSession(clipQuery.replacingOccurrences(of: "name=Pixel%208", with: "name=A+B")).name, "A+B")
        XCTAssertEqual(try clipSession(clipQuery + "&future=value"), try clipSession(clipQuery))
        XCTAssertEqual(try clipSession(clipQuery + "&future_2=value"), try clipSession(clipQuery))
        for suffix in ["&ssid=other", "&%73sid=other", "&future=one&future=two", "&bare", "&bad=%GG",
                       "&bad=%FF", "&bad=%00", "&bad=%0A", "&=value", "&"] {
            if case .invalid = strict(clipPrefix + "?" + clipQuery + suffix) {} else { XCTFail("Invalid query accepted") }
        }
    }

    func testStrictEntryRejectsEveryMalformedKnownField() {
        let bad: [(String, [String])] = [
            ("ssid", ["", String(repeating: "x", count: 33), "%00"]),
            ("pass", ["short", String(repeating: "x", count: 64), "%C3%A9abcdefg"]),
            ("host", ["8.8.8.8", "127.0.0.1", "169.254.1.1", "192.168.049.1", "172.32.0.1", "::1"]),
            ("port", ["0", "65536", "01", "+1", "١", " 1"]),
            ("code", ["12345", "1234567", "١٢٣٤٥٦"]),
            ("name", ["", String(repeating: "x", count: 65), "%0A"]),
            ("mode", ["", "other"]),
            ("bp", ["0", "65536", "52171", "01"]),
            ("ba", [String(repeating: "A", count: 32), "a"]),
            ("bt", [String(repeating: "A", count: 42) + "B", String(repeating: "A", count: 43) + "="])
        ]
        for (key, values) in bad {
            for value in values {
                let changed = clipQuery.split(separator: "&").map { item in
                    item.hasPrefix(key + "=") ? key + "=" + value : String(item)
                }.joined(separator: "&")
                if case .invalid = strict(clipPrefix + "?" + changed) {} else { XCTFail("Invalid field accepted: \(key)") }
            }
        }
        for suffix in ["&n=1", "&bytes=0", "&kind=photos", "&sid=ABC", "&aw=0"] {
            if case .invalid = strict(clipPrefix + "?" + clipQuery + suffix) {} else { XCTFail("Invalid recv metadata accepted") }
        }
    }

    func testStrictEntryBoundsDefaultsAndPartialBootstrap() throws {
        // Strict web configuration must not gate icon-launched typed connect.
        let typed = try Invocation.typed(ssid: "Network", pass: "password12", host: "192.168.49.1",
                                         port: "52171", code: "000123", mode: "recv")
        XCTAssertNil(typed.reverseBootstrap)
        XCTAssertEqual(typed.code, "000123")
        let legacy = clipQuery.replacingOccurrences(of: "&name=Pixel%208", with: "")
            .replacingOccurrences(of: "&mode=recv", with: "")
        XCTAssertEqual(try clipSession(legacy).name, "device")
        XCTAssertEqual(try clipSession(legacy).mode, .recv)
        let send = clipQuery.replacingOccurrences(of: "mode=recv", with: "mode=send")
        XCTAssertNil(try clipSession(send).incomingCount)
        XCTAssertNil(try clipSession(send).incomingBytes)
        XCTAssertEqual(try clipSession(send).incomingKind, .files)
        for suffix in ["&n=0", "&n=2147483648", "&n=01", "&bytes=-1", "&bytes=9223372036854775808", "&kind=other"] {
            if case .invalid = strict(clipPrefix + "?" + send + suffix) {} else { XCTFail("Invalid send metadata accepted") }
        }
        let largest = try clipSession(send + "&n=2147483647&bytes=9223372036854775807&kind=files")
        XCTAssertEqual(largest.incomingCount, 2147483647)
        XCTAssertEqual(largest.incomingBytes, Int64.max)
        for missing in ["bp", "ba", "bt"] {
            let partial = clipQuery.split(separator: "&").filter { !$0.hasPrefix(missing + "=") }.joined(separator: "&")
            if case .invalid = strict(clipPrefix + "?" + partial + "&aw=1") {} else { XCTFail("Partial bootstrap accepted") }
        }
        let raw = clipPrefix + "?" + clipQuery + "&future="
        XCTAssertNoThrow(try clipSession(clipQuery + "&future=" + String(repeating: "x", count: 1024 - raw.utf8.count)))
        XCTAssertEqual(strict(raw + String(repeating: "x", count: 1025 - raw.utf8.count)), .invalid("size/encoding"))
        let unicode = clipQuery.replacingOccurrences(of: "ssid=DIRECT-ab-Pixel8",
            with: "ssid=" + String(repeating: "%F0%9F%9A%80", count: 8))
        XCTAssertEqual(try clipSession(unicode).ssid.utf8.count, 32)
        for host in ["10.0.0.1", "172.16.0.1", "172.31.255.255", "192.168.0.1"] {
            XCTAssertEqual(try clipSession(clipQuery.replacingOccurrences(of: "192.168.49.1", with: host)).host, host)
        }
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

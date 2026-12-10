import XCTest
@testable import ClipDrop

/// Typed-only validation must not change the App Clip's existing URL parser contract.
final class ManualInvocationTests: XCTestCase {
    private func typed(_ overrides: [String: String] = [:]) throws -> Invocation {
        let fields = ["ssid": "DIRECT-ab-Pixel", "pass": "password12", "host": "192.168.49.1",
                      "port": "49152", "code": "000042", "mode": "recv"].merging(overrides) { _, new in new }
        return try Invocation.typed(ssid: fields["ssid"]!, pass: fields["pass"]!, host: fields["host"]!,
                                    port: fields["port"]!, code: fields["code"]!, mode: fields["mode"]!)
    }

    func testDefaultsAndLeadingZeroes() throws {
        let inv = try typed()
        XCTAssertEqual(inv.mode, .recv)
        XCTAssertEqual(inv.name, "device")
        XCTAssertEqual(inv.code, "000042")
        XCTAssertEqual(inv.port, 49152)
        XCTAssertNil(inv.incomingCount)
        XCTAssertNil(inv.incomingBytes)
        XCTAssertNil(inv.reverseBootstrap)
        XCTAssertFalse(inv.awareAvailable)
        XCTAssertEqual(inv.incomingKind, .files)
    }

    func testBothModesMatchCanonicalURLParser() throws {
        for mode in ["recv", "send"] {
            let url = URL(string: "https://x/s?ssid=DIRECT-ab-Pixel&pass=password12&host=192.168.49.1&port=49152&code=000042&mode=\(mode)")!
            XCTAssertEqual(try typed(["mode": mode]), Invocation(url: url))
        }
    }

    func testPreservesNetworkAndPasswordBytes() throws {
        let inv = try typed(["ssid": " My Net & Café 🚀 ", "pass": " p@ss w/+&= "])
        XCTAssertEqual(inv.ssid, " My Net & Café 🚀 ")
        XCTAssertEqual(inv.pass, " p@ss w/+&= ")
    }

    func testTrimsOnlyAddressNumericAndModeFields() throws {
        XCTAssertEqual(try typed(["host": " 192.168.49.1\n", "port": " 49152 ",
                                  "code": " 000042 ", "mode": " recv\n"]), try typed())
    }

    func testMissingFieldsHaveUsefulErrors() {
        for key in ["ssid", "pass", "host", "port", "code", "mode"] {
            XCTAssertThrowsError(try typed([key: ""])) { error in
                XCTAssertFalse(error.localizedDescription.isEmpty)
            }
        }
    }

    func testRejectsMalformedValues() {
        let invalid = ["ssid": [String(repeating: "é", count: 17), "   "],
                       "pass": ["short", String(repeating: "a", count: 64)],
                       "host": ["256.1.1.1", "192.168.1", "192..1.1", "https://192.168.49.1", "0.0.0.0", "255.255.255.255"],
                       "port": ["0", "65536", "-1", "1.5", "abc"],
                       "code": ["12345", "1234567", "abcdef", "１２３４５６"], "mode": ["SEND", "other"]]
        for (key, values) in invalid {
            for value in values { XCTAssertThrowsError(try typed([key: value]), "\(key)=\(value)") }
        }
    }

    func testValidPortBoundaries() throws {
        XCTAssertEqual(try typed(["port": "1"]).port, 1)
        XCTAssertEqual(try typed(["port": "65535"]).port, 65535)
    }
}

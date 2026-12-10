import XCTest
@testable import ClipDrop

/// Purpose: lock the QR-to-six-hidden-box and Connect contract independently of camera hardware.
/// Invocation: ClipDropTests. Contract: preserve values and reject ambiguous/invalid payloads;
/// parsed fields use the same invocation adapter as Connect; errors must not include scanned secrets.
/// Verification: XCTest execution requires a Mac; these tests do not exercise camera/SwiftUI routing.
final class QRTextEngineTests: XCTestCase {
    private let lines = ["SSID: DIRECT-ab-Pixel", "Password: password12", "Host: 192.168.49.1",
                         "Port: 49152", "Code: 000042", "Mode: recv"]

    func testGoodTextReturnsAllSixBoxValues() throws {
        XCTAssertEqual(try QRTextEngine.parse(lines.joined(separator: "\n")),
                       QRTextEngine.Fields(ssid: "DIRECT-ab-Pixel", password: "password12",
                                           host: "192.168.49.1", port: "49152", code: "000042", mode: "recv"))
    }

    func testCRLF() throws {
        XCTAssertEqual(try QRTextEngine.parse(lines.joined(separator: "\r\n")),
                       try QRTextEngine.parse(lines.joined(separator: "\n")))
    }

    func testExtraBlankLines() throws {
        XCTAssertEqual(try QRTextEngine.parse("\n \n" + lines.joined(separator: "\n\n") + "\n\n"),
                       try QRTextEngine.parse(lines.joined(separator: "\n")))
    }

    func testFirstSeparatorOnlyAndCredentialWhitespace() throws {
        let text = (["SSID:  Café: Phone ", "Password:  secret: words "] + Array(lines.dropFirst(2))).joined(separator: "\n")
        let fields = try QRTextEngine.parse(text)
        XCTAssertEqual(fields.ssid, " Café: Phone ")
        XCTAssertEqual(fields.password, " secret: words ")
    }

    func testEveryMissingField() {
        for index in lines.indices {
            let text = lines.enumerated().filter { $0.offset != index }.map(\.element).joined(separator: "\n")
            XCTAssertThrowsError(try QRTextEngine.parse(text)) { error in
                XCTAssertTrue(error.localizedDescription.contains("missing"))
            }
        }
    }

    func testBadModes() {
        for mode in ["SEND", "other", " recv"] {
            let text = (Array(lines.dropLast()) + ["Mode: \(mode)"]).joined(separator: "\n")
            XCTAssertThrowsError(try QRTextEngine.parse(text))
        }
    }

    func testSendModeAndFieldOrder() throws {
        let text = (["Mode: send"] + Array(lines.dropLast().reversed())).joined(separator: "\n")
        XCTAssertEqual(try QRTextEngine.parse(text).mode, "send")
    }

    func testUnknownDuplicateMalformedAndEmptyFields() {
        let valid = lines.joined(separator: "\n")
        for text in [valid + "\nOther: secret-value", valid + "\nSSID: another",
                     valid + "\nnot a field", valid.replacingOccurrences(of: "SSID: DIRECT-ab-Pixel", with: "SSID: "), ""] {
            XCTAssertThrowsError(try QRTextEngine.parse(text)) { error in
                XCTAssertFalse(error.localizedDescription.contains("secret-value"))
                XCTAssertFalse(error.localizedDescription.contains("password12"))
                XCTAssertFalse(error.localizedDescription.contains("000042"))
            }
        }
    }

    func testReusesTypedConnectionValidation() {
        let valid = lines.joined(separator: "\n")
        for (old, new) in [("Host: 192.168.49.1", "Host: 256.1.1.1"),
                           ("Port: 49152", "Port: 0"), ("Code: 000042", "Code: 42"),
                           ("Password: password12", "Password: short")] {
            XCTAssertThrowsError(try QRTextEngine.parse(valid.replacingOccurrences(of: old, with: new)))
        }
    }

    func testScanFillAutoConnectMatchesTypedInvocationForBothModes() throws {
        for mode in ["recv", "send"] {
            let text = (Array(lines.dropLast()) + ["Mode: \(mode)"]).joined(separator: "\n")
            let fields = try QRTextEngine.parse(text)
            let invocation = try fields.invocation()
            XCTAssertEqual(invocation, try Invocation.typed(ssid: fields.ssid, pass: fields.password,
                                                          host: fields.host, port: fields.port,
                                                          code: fields.code, mode: fields.mode))
            XCTAssertEqual(invocation.mode.rawValue, mode)
            XCTAssertEqual(invocation.code, "000042")
            XCTAssertNil(invocation.reverseBootstrap)
        }
    }

    func testScanFillAutoConnectPreservesCredentialsAndNormalizesNumericFields() throws {
        let text = "SSID:  Café: Phone \r\nPassword:  secret: words \r\nHost:  192.168.49.1 \r\nPort:  49152 \r\nCode:  000042 \r\nMode: recv"
        let invocation = try QRTextEngine.parse(text).invocation()
        XCTAssertEqual(invocation.ssid, " Café: Phone ")
        XCTAssertEqual(invocation.pass, " secret: words ")
        XCTAssertEqual(invocation.host, "192.168.49.1")
        XCTAssertEqual(invocation.port, 49152)
        XCTAssertEqual(invocation.code, "000042")
    }

    func testScanFillAutoConnectRejectsParseAndValidationErrorsThenAcceptsRescan() throws {
        let valid = lines.joined(separator: "\n")
        let invalid = ["not a connection QR", valid + "\nSSID: another",
                       valid.replacingOccurrences(of: "Port: 49152", with: "Port: 0"),
                       valid.replacingOccurrences(of: "Password: password12", with: "Password: short")]
        for text in invalid {
            XCTAssertThrowsError(try QRTextEngine.parse(text).invocation()) { error in
                XCTAssertFalse(error.localizedDescription.contains("password12"))
                XCTAssertFalse(error.localizedDescription.contains("000042"))
            }
            XCTAssertEqual(try QRTextEngine.parse(valid).invocation().code, "000042")
        }
    }

    func testHiddenFieldsStillValidateWhenConnectIsCalledDirectly() {
        let fields = QRTextEngine.Fields(ssid: "DIRECT-ab-Pixel", password: "password12",
                                         host: "192.168.49.1", port: "0", code: "000042", mode: "recv")
        XCTAssertThrowsError(try fields.invocation()) { error in
            XCTAssertEqual(error.localizedDescription, "Enter the Port shown on Android (1–65535).")
        }
    }
}

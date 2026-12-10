import XCTest
@testable import ClipDrop

/// Purpose: lock the QR-to-six-box contract independently of camera hardware.
/// Invocation: ClipDropTests. Contract: preserve values and reject ambiguous/invalid payloads;
/// errors must not include scanned secrets. Verification: XCTest execution requires a Mac.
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
}

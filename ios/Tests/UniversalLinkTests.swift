import XCTest
@testable import ClipDrop

/// Purpose: keep installed-app tag parsing aligned with the clip and the reference AASA shape.
/// Invocation: ClipDropTests on a Mac; no builds or test runs are requested for this change.
/// Contract: inert fixtures only; compare full Invocation values for both Android-relative modes.
/// Verification: test declarations added; execution is excluded by TAP_OPENS_FULL_APP_SPEC.md.
final class UniversalLinkTests: XCTestCase {
    @MainActor func testTagActivityMatchesClipInvocationForBothModes() throws {
        for mode in ["recv", "send"] {
            let summary = mode == "send" ? "&n=3&bytes=12345&kind=photos" : ""
            let raw = "https://clipdrop.example/s?ssid=DIRECT-ab-Pixel8&pass=A1b2C3d4E5f6" +
                "&host=192.168.49.1&port=52171&code=000123&name=Pixel%208&mode=\(mode)" +
                "&bp=52172&ba=00112233445566778899aabbccddeeff" +
                "&bt=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA&sid=0123456789abcdef&aw=1" + summary
            let activity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
            activity.webpageURL = try XCTUnwrap(URL(string: raw))
            guard case .session(let clipInvocation) = Invocation.appClipEntry(
                rawURL: raw, trustedHost: "clipdrop.example") else {
                XCTFail("Expected valid inert tag fixture")
                return
            }
            let parentInvocation = try XCTUnwrap(ParentApp.invocation(for: activity))
            XCTAssertEqual(parentInvocation, clipInvocation)
            XCTAssertEqual(parentInvocation.mode.rawValue, mode)
        }
    }

    @MainActor func testMissingAndMalformedActivityURLCannotConnect() {
        let activity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        XCTAssertNil(ParentApp.invocation(for: activity))
        activity.webpageURL = URL(string: "https://clipdrop.example/s?port=0")
        XCTAssertNil(ParentApp.invocation(for: activity))
    }

    func testAASAExactlyMatchesReferenceShape() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("aasa/apple-app-site-association"))
        let actual = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let expected: [String: Any] = [
            "applinks": [
                "apps": [String](),
                "details": [["appID": "<APP_IDENTIFIER_PREFIX>.com.example.clipdrop", "paths": ["*"]]]
            ],
            "appclips": ["apps": ["<APP_IDENTIFIER_PREFIX>.com.example.clipdrop.Clip"]]
        ]
        XCTAssertEqual(actual as NSDictionary, expected as NSDictionary)
    }
}

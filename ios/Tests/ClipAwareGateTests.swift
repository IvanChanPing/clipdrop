// ClipAwareGateTests.swift — ClipDrop unit tests for the one transport gate (user 2026-12-09)
//
// WHAT: proves that when the Android has no Wi-Fi Aware, the iPhone can never pick Wi-Fi Aware: a tag without
// aw=1 parses to awareAvailable=false, and ClipAwareConnector.gate(androidAware: false) returns false (it does not
// even run the iPhone-side checks). WHY: the user's rule — one gate at the start, Wi-Fi Aware only when BOTH phones
// have it. Run: `xcodebuild test -scheme ClipDrop` (ios-build CI).
import XCTest
@testable import ClipDrop

final class ClipAwareGateTests: XCTestCase {
    private func url(_ q: String) -> URL { URL(string: "https://x.example/s?\(q)")! }
    private let base = "ssid=DIRECT-ab-Pixel&pass=pw123456&host=192.168.49.1&port=8080&code=123456&name=Pixel"

    func testTagWithoutAwareFlagMeansAndroidHasNoWifiAware() {
        XCTAssertEqual(Invocation(url: url(base))?.awareAvailable, false)
        XCTAssertEqual(Invocation(url: url(base + "&aw=0"))?.awareAvailable, false)
    }

    func testTagWithAwareFlagMeansAndroidHasWifiAware() {
        XCTAssertEqual(Invocation(url: url(base + "&aw=1"))?.awareAvailable, true)
    }

    func testGateNeverPicksWifiAwareWhenAndroidHasNone() async {
        let picked = await ClipAwareConnector.gate(androidAware: false)
        XCTAssertFalse(picked)
    }

    /// The Simulator (CI) has no Wi-Fi Aware, so even an Android with aw=1 must give Wi-Fi Direct there.
    func testGatePicksWifiDirectWhenThisIPhoneHasNoWifiAware() async throws {
        try XCTSkipIf(ClipAware.isSupported, "only meaningful on a device without Wi-Fi Aware")
        let picked = await ClipAwareConnector.gate(androidAware: true)
        XCTAssertFalse(picked)
    }
}

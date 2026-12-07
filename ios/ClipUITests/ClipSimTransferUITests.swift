// ClipSimTransferUITests.swift — drives the REAL ClipDrop App Clip in the Simulator against
// tools/fake_android_peer.py (the stand-in Android phone), via .github/workflows/clip-sim-transfer.yml.
//
// WHAT: testSendToFakeAndroid — picker opens by itself ("Choose files" fallback) → pick 2 photos →
//       "Add" → transfer page → wait for "Done" (fails if it never appears).
//       testReceiveFromFakeAndroid — offer dialog → "Accept" → wait for the transfer to end.
// HOW THE LINK ARRIVES: the workflow sets TEST_RUNNER_CLIPDROP_SIM_URL; xcodebuild strips the prefix,
// and this test forwards it to the clip as CLIPDROP_SIM_URL (ClipApp's Simulator-only hook).
// OUTPUT: "SIMX ..." lines in the xcodebuild log + screenshots kept in the xcresult. The truth for
// "did the files move" is checked by the workflow (fake Android result JSON + App Group inbox hashes).
import XCTest

final class ClipSimTransferUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// Each line is printed as soon as it is recorded so a later failure cannot lose it.
    private var log: [String] = [] {
        didSet { if log.count > oldValue.count, let last = log.last { print("SIMX \(last)") } }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func handleAlerts(_ app: XCUIApplication) {
        for source in [springboard, app] {
            let alert = source.alerts.firstMatch
            guard alert.exists else { continue }
            log.append("ALERT '\(alert.label)' buttons=\(alert.buttons.allElementsBoundByIndex.map { $0.label })")
            for name in ["Allow Full Access", "Allow", "OK", "Continue"] where alert.buttons[name].exists {
                alert.buttons[name].tap()
                log.append("TAPPED_ALERT '\(name)'")
                return
            }
        }
    }

    /// Visible labels from one consistent tree snapshot (per-index queries race animations).
    private func dumpLabels(_ app: XCUIApplication, _ tag: String) {
        do {
            var labels: [String] = []
            func walk(_ n: XCUIElementSnapshot) {
                if [.button, .cell, .staticText, .image].contains(n.elementType), !n.label.isEmpty {
                    labels.append("\(n.elementType.rawValue):\(n.label)")
                }
                n.children.forEach(walk)
            }
            walk(try app.snapshot())
            log.append("LABELS[\(tag)] \(labels.prefix(80))")
        } catch {
            log.append("LABELS[\(tag)] snapshot error \(error)")
        }
    }

    private func waitFor(_ el: XCUIElement, _ seconds: TimeInterval, _ app: XCUIApplication) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if el.exists { return true }
            handleAlerts(app)
            sleep(1)
        }
        return el.exists
    }

    private func launchClip() -> XCUIApplication {
        let app = XCUIApplication()
        let url = ProcessInfo.processInfo.environment["CLIPDROP_SIM_URL"]
        log.append("sim-url-present=\(url != nil)")
        if let url { app.launchEnvironment["CLIPDROP_SIM_URL"] = url }
        app.launch()
        return app
    }

    func testSendToFakeAndroid() {
        continueAfterFailure = true
        let app = launchClip()
        // The picker now opens by itself; "Choose files" is only a fallback if it didn't.
        let photos = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'"))
        let choose = app.buttons["Choose files"]
        if !waitFor(photos.firstMatch, 20, app) {
            log.append("picker did not auto-open")
            guard waitFor(choose, 10, app) else {
                shot("send-00-no-home"); dumpLabels(app, "no-home"); XCTFail("no picker and no home"); return
            }
            choose.tap(); sleep(4)
        }
        shot("send-02-picker")
        log.append("picker-photo-count=\(photos.count)")
        if photos.count == 0 { dumpLabels(app, "picker") }
        let picks = min(2, photos.count)
        for i in 0..<picks {          // newest (our seeded PNGs) are last in the grid
            photos.element(boundBy: photos.count - 1 - i).tap()
        }
        log.append("picked=\(picks)")
        shot("send-03-selected")
        let add = app.buttons["Add"]
        if waitFor(add, 5, app) { add.tap(); log.append("tapped Add") } else { dumpLabels(app, "no-add") }

        // No radar step any more: Add goes straight to the transfer page.
        let done = app.buttons["Done"], retry = app.buttons["Try again"]
        let end = Date().addingTimeInterval(150)
        var shots = 0
        while Date() < end && !done.exists && !retry.exists {
            handleAlerts(app)
            if shots < 3 { sleep(3); shots += 1; shot("send-05-progress-\(shots)") } else { sleep(2) }
        }
        log.append("send-end done=\(done.exists) tryAgain=\(retry.exists)")
        shot("send-06-end")
        dumpLabels(app, "send-end")
        XCTAssertTrue(done.exists, "send never reached Done")
    }

    func testReceiveFromFakeAndroid() {
        continueAfterFailure = true
        let app = launchClip()
        let accept = app.buttons["Accept"]
        guard waitFor(accept, 30, app) else {
            shot("recv-00-no-offer"); dumpLabels(app, "no-offer"); return
        }
        shot("recv-01-offer")
        dumpLabels(app, "offer")
        accept.tap()
        log.append("tapped Accept")
        let end = Date().addingTimeInterval(120)
        var shots = 0
        while Date() < end {
            handleAlerts(app)
            sleep(3)
            if shots < 4 { shots += 1; shot("recv-02-progress-\(shots)") }
            if app.buttons["Done"].exists || app.buttons["Got it"].exists { break }
        }
        log.append("recv-end done=\(app.buttons["Done"].exists) gotIt=\(app.buttons["Got it"].exists)")
        shot("recv-03-end")
        dumpLabels(app, "recv-end")
    }
}

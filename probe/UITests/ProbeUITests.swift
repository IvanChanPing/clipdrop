// ProbeUITests.swift — drives ProbeHost or ProbeClip (whichever is this target's TEST_TARGET_NAME):
// waits for the checks while tapping any system permission alert (and logging its text), then opens
// the share sheet, records what it offers, taps "Save Image" if present, and records the outcome.
// Output: "PROBE_UI ..." lines in the xcodebuild log + screenshots/log kept in the xcresult.
import XCTest

final class ProbeUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    /// Every line is printed the moment it is recorded, so a later failure cannot lose earlier results.
    private var log: [String] = [] {
        didSet { if let last = log.last, log.count > oldValue.count { print("PROBE_UI \(last)") } }
    }

    private func handleAlerts(_ app: XCUIApplication) {
        for source in [springboard, app] {
            let alert = source.alerts.firstMatch
            guard alert.exists else { continue }
            let buttons = alert.buttons.allElementsBoundByIndex.map { $0.label }
            log.append("ALERT '\(alert.label)' buttons=\(buttons)")
            for name in ["Allow Full Access", "Allow Access to All Photos", "Allow", "OK"] where alert.buttons[name].exists {
                alert.buttons[name].tap()
                log.append("TAPPED_ALERT '\(name)'")
                return
            }
        }
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testProbe() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()

        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline && !app.staticTexts["probe-done"].exists {
            handleAlerts(app)
            sleep(1)
        }
        log.append("checks_done=\(app.staticTexts["probe-done"].exists)")
        log.append("RESULTS\n" + app.staticTexts["results"].label)
        shot("01-results")

        app.buttons["share-image"].tap()
        sleep(4)
        shot("02-share-sheet")
        // One consistent snapshot of the whole tree (per-index queries raced the animating sheet).
        do {
            var labels: [String] = []
            func walk(_ node: XCUIElementSnapshot) {
                if [.button, .cell, .staticText].contains(node.elementType), !node.label.isEmpty {
                    labels.append("\(node.elementType.rawValue):\(node.label)")
                }
                node.children.forEach(walk)
            }
            walk(try app.snapshot())
            log.append("SHEET_LABELS \(labels)")
        } catch {
            log.append("SHEET_SNAPSHOT_ERROR \(error)")
        }

        let saveNames = ["Save Image", "Save to Photos"]
        if let name = saveNames.first(where: { app.buttons[$0].exists || app.cells[$0].exists }) {
            let element = app.buttons[name].exists ? app.buttons[name] : app.cells[name]
            element.tap()
            log.append("TAPPED_SHARE '\(name)'")
            let shareDeadline = Date().addingTimeInterval(30)
            while Date() < shareDeadline && !app.staticTexts["share-done"].exists {
                handleAlerts(app)
                sleep(1)
            }
        } else {
            log.append("NO_SAVE_IMAGE_OPTION")
            log.append("TREE\n" + String(app.debugDescription.prefix(15_000)))
        }
        shot("03-after-share")
        log.append("SHARE_DONE \(app.staticTexts["share-done"].exists ? app.staticTexts["share-done"].label : "none")")
        log.append("RESULTS_FINAL\n" + app.staticTexts["results"].label)

        let text = XCTAttachment(string: log.joined(separator: "\n"))
        text.name = "probe-log"
        text.lifetime = .keepAlways
        add(text)
    }
}

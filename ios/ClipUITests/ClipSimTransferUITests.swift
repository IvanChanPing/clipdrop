// ClipSimTransferUITests.swift — drives the REAL ClipDrop App Clip in the Simulator against
// tools/fake_android_peer.py (the stand-in Android phone), via .github/workflows/clip-sim-transfer.yml.
//
// WHAT: testSendToFakeAndroid — picker opens by itself ("Choose Photos" fallback) → pick 2 photos →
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
            for name in ["Allow Full Access", "Allow", "Join", "OK", "Continue"] where alert.buttons[name].exists {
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

    /// "done" (default) or "failed" — what the workflow scenario expects this run to end in.
    private var expectFailure: Bool { ProcessInfo.processInfo.environment["EXPECT"] == "failed" }

    /// Launch through Apple's own debug route first (_XCAppClipURL → the system delivers the link as a
    /// browsing-web user activity). If the clip shows its "No invocation received" screen, that route did
    /// not deliver here, so relaunch with the Simulator-only CLIPDROP_SIM_URL hook. The route used is logged.
    private func launchClip() -> XCUIApplication {
        let app = XCUIApplication()
        guard let url = ProcessInfo.processInfo.environment["CLIPDROP_SIM_URL"] else {
            XCTFail("no CLIPDROP_SIM_URL"); return app
        }
        app.launchEnvironment["_XCAppClipURL"] = url
        // Which receive-offer style to show (popup / sheet / banner); the clip reads it in ReceiveRootView.
        if let style = ProcessInfo.processInfo.environment["OFFER_STYLE"], !style.isEmpty {
            app.launchEnvironment["CLIPDROP_OFFER_STYLE"] = style
            log.append("offer-style=\(style)")
        }
        app.launch()
        let noLink = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'No invocation received'")).firstMatch
        if noLink.waitForExistence(timeout: 8) {
            log.append("invocation-route=custom (_XCAppClipURL not delivered)")
            app.terminate()
            app.launchEnvironment.removeValue(forKey: "_XCAppClipURL")
            app.launchEnvironment["CLIPDROP_SIM_URL"] = url
            app.launch()
        } else {
            log.append("invocation-route=_XCAppClipURL")
        }
        return app
    }

    func testSendToFakeAndroid() {
        continueAfterFailure = true
        let app = launchClip()
        // The picker now opens by itself; "Choose Photos" is only a fallback if it didn't.
        let photos = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'"))
        let choose = app.buttons["Choose Photos"]
        if !waitFor(photos.firstMatch, 20, app) {
            log.append("picker did not auto-open")
            shot("send-01-no-picker"); dumpLabels(app, "no-picker")   // what was on screen instead (run 48061529667 had no picture)
            XCTFail("picker did not open by itself")   // the send flow opens it on launch; fallback must not hide that
            guard waitFor(choose, 10, app) else {
                shot("send-00-no-home"); dumpLabels(app, "no-home"); XCTFail("no picker and no home"); return
            }
            choose.tap(); sleep(4)
        }
        shot("send-02-picker")
        log.append("picker-photo-count=\(photos.count)")
        log.append("picker-photo-labels=\(photos.allElementsBoundByIndex.map { $0.label })")
        if photos.count == 0 { dumpLabels(app, "picker") }
        XCTAssertGreaterThanOrEqual(photos.count, 2, "need 2 photos in the picker")
        let picks = min(2, photos.count)
        // The grid is newest first (run 47936688761 labels: today's seeds, then the 2009-2018 samples),
        // so our seeded photos are the first items.
        for i in 0..<picks {
            photos.element(boundBy: i).tap()
        }
        log.append("picked=\(picks)")
        shot("send-03-selected")
        let add = app.buttons["Add"]
        if waitFor(add, 5, app) { add.tap(); log.append("tapped Add") } else { dumpLabels(app, "no-add") }

        // No radar step any more: Add goes straight to the transfer page.
        // Both the success page and the tap-again failure page now say "Done", so match by identifier.
        let done = app.buttons["sendDone"], retry = app.buttons["Try again"]
        // After the Android used the link's one-time code, a failure shows a "tap again" hint + Done instead
        // of Try again. Match the button, not the hint text: the home screen under the sending cover shows the
        // same hint as soon as the code is spent, mid-send (run 47979998010 stopped at "Sending… 100%").
        let tapAgain = app.buttons["tapAgainDone"]
        let end = Date().addingTimeInterval(150)
        var shots = 0
        while Date() < end && !done.exists && !retry.exists && !tapAgain.exists {
            handleAlerts(app)
            if shots < 3 { sleep(3); shots += 1; shot("send-05-progress-\(shots)") } else { sleep(2) }
        }
        log.append("send-end done=\(done.exists) tryAgain=\(retry.exists) tapAgain=\(tapAgain.exists)")
        shot("send-06-end")
        dumpLabels(app, "send-end")
        if expectFailure {
            XCTAssertTrue((retry.exists || tapAgain.exists) && !done.exists, "expected the send to fail (Try again / tap again), got done=\(done.exists)")
        } else {
            XCTAssertTrue(done.exists, "send never reached Done")
            // The one-time code is spent after a send, so "Keep sending" must not be offered.
            XCTAssertFalse(app.buttons["Keep sending"].exists, "Keep sending shown after the link was used")
        }
    }

    /// PROBE (user 2026-12-08): accept, leave the clip mid-receive (Home), stay away BG_SECONDS, come back,
    /// and record what survived. No pass/fail on the outcome: the workflow reads the clip log and the fake
    /// Android's result to see whether the same connection carried on or broke.
    /// Saving flow (2026-12-09): the clip's "Save to Files" opens the share sheet. Asserts the sheet offers
    /// Save to Files; then taps it and the Files "Save" button and records (not asserts) whether the clip
    /// shows "Saved" — the Files UI inside a clip is undocumented, so this run is how we learn it.
    private func saveToFiles(_ app: XCUIApplication) {
        let save = app.buttons["recvSave"]
        guard waitFor(save, 10, app) else { shot("save-00-no-button"); XCTFail("no Save to Files button"); return }
        save.tap()
        // The share sheet's items are collection-view CELLS. Our own blue button is also labelled
        // "Save to Files" (a button, id recvSave, now behind the sheet), so match cells only.
        let sheetItem = app.cells["Save to Files"]
        let end = Date().addingTimeInterval(20)
        while Date() < end && !(sheetItem.exists && sheetItem.isHittable) { sleep(1) }
        shot("save-01-share-sheet")
        dumpLabels(app, "share-sheet")
        let offered = sheetItem.exists
        log.append("save share-sheet offers Save to Files=\(offered)")
        XCTAssertTrue(offered, "share sheet has no Save to Files")
        guard offered else { return }
        sheetItem.tap()
        sleep(3)
        shot("save-02-files")
        dumpLabels(app, "files")
        // More than one button is labelled "Save" (run 48217977335): log them all, then tap the Files one,
        // i.e. a hittable "Save" that is not one of our own recv* controls.
        let saves = app.buttons.matching(NSPredicate(format: "label == 'Save'"))
        let saveEnd = Date().addingTimeInterval(10)
        while Date() < saveEnd && saves.count == 0 { sleep(1) }
        let all = saves.allElementsBoundByIndex
        log.append("save buttons: " + all.map { "[\($0.identifier)] \($0.frame) hit=\($0.isHittable)" }.joined(separator: " | "))
        if let filesSave = all.first(where: { !$0.identifier.hasPrefix("recv") && $0.isHittable }) {
            filesSave.tap(); log.append("tapped Files Save")
        } else { log.append("no Files Save button") }
        let saved = app.descendants(matching: .any)["recvSaved"]
        let savedSeen = waitFor(saved, 15, app)
        shot("save-03-after")
        log.append("save result Saved shown=\(savedSeen)")
    }

    func testReceiveBackgroundMidway() {
        continueAfterFailure = true
        let app = launchClip()
        let accept = app.buttons["Accept"]
        guard waitFor(accept, 30, app) else {
            shot("bg-00-no-offer"); dumpLabels(app, "no-offer"); XCTFail("no receive offer"); return
        }
        accept.tap()
        log.append("tapped Accept")
        sleep(4)
        shot("bg-01-before-home")
        dumpLabels(app, "before-home")
        let away = UInt32(ProcessInfo.processInfo.environment["BG_SECONDS"] ?? "") ?? 10
        XCUIDevice.shared.press(.home)
        log.append("pressed Home at \(Date()); away \(away)s; app.state=\(app.state.rawValue)")
        sleep(away)
        log.append("before return app.state=\(app.state.rawValue)")
        app.activate()
        log.append("returned at \(Date()); app.state=\(app.state.rawValue)")
        shot("bg-02-after-return")
        dumpLabels(app, "after-return")
        let received = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '100% received' OR identifier == 'recvComplete'")).firstMatch
        let failed = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Disconnected'")).firstMatch
        let end = Date().addingTimeInterval(120)
        while Date() < end && !received.exists && !failed.exists { handleAlerts(app); sleep(2) }
        log.append("bg-end received=\(received.exists) disconnected=\(failed.exists)")
        shot("bg-03-end")
        dumpLabels(app, "bg-end")
    }

    func testReceiveFromFakeAndroid() {
        continueAfterFailure = true
        let app = launchClip()
        let accept = app.buttons["Accept"]
        guard waitFor(accept, 30, app) else {
            shot("recv-00-no-offer"); dumpLabels(app, "no-offer"); XCTFail("no receive offer"); return
        }
        shot("recv-01-offer")
        dumpLabels(app, "offer")
        accept.tap()
        log.append("tapped Accept")
        // The receive page ends on the "recvComplete" title (approved design) or "Disconnected".
        let received = app.staticTexts.containing(NSPredicate(format: "label CONTAINS '100% received' OR identifier == 'recvComplete'")).firstMatch
        let failed = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Disconnected'")).firstMatch
        let end = Date().addingTimeInterval(120)
        var shots = 0
        while Date() < end && !received.exists && !failed.exists {
            handleAlerts(app)
            sleep(3)
            if shots < 4 { shots += 1; shot("recv-02-progress-\(shots)") }
        }
        log.append("recv-end received=\(received.exists) disconnected=\(failed.exists)")
        shot("recv-03-end")
        dumpLabels(app, "recv-end")
        if expectFailure {
            XCTAssertTrue(failed.exists && !received.exists, "expected the receive to fail (Disconnected)")
        } else {
            XCTAssertTrue(received.exists, "receive never reached 100% received")
            if received.exists { saveToFiles(app) }
        }
    }
}

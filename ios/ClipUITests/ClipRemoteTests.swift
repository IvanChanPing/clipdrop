// ClipRemoteTests.swift — live remote control of the REAL ClipDrop App Clip in the Simulator, one action at a time.
// Pattern copied from iosmaps-rea-macos sim-safari/ProbeUITests/SafariRemoteTests.swift (proven 2026-12-05..07).
//
// WHAT: no scripted flow. The test polls a command file on the box and performs each action as it arrives; after every
// action it uploads a screenshot + the element tree so the next action is chosen from what is actually on screen.
//   commands: https://204-168-163-118.sslip.io/trackers/static/simclip.txt  (box: tracker-bridge/static/simclip.txt)
//   replies:  clrc-<seq>.jpg + clrc-<seq>.txt -> /vol-upload/upload (box: /mnt/HC_Volume_105518598/uploads/)
// Lines "<seq> <verb> <args>" (x/y are 0..1 fractions of the screen, top-left origin):
//   launch send|recv  — (re)launch the clip with the fake Android link for that direction
//   tap x y | longpress x y secs | swipe x1 y1 x2 y2 [hold] | label <text> | id <identifier> | type <text>
//   wait secs | home | shot | quit
// Links come from clip-sim-remote.yml (TEST_RUNNER_CLIPDROP_SEND_URL / _RECV_URL -> two long-lived fake Android peers).
// Status: compiles only in CI; driven live from the box.
import XCTest
import UIKit

final class ClipRemoteTests: XCTestCase {
    let clip = XCUIApplication()   // TEST_TARGET_NAME = ClipDropClip
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let cmdURL = "https://204-168-163-118.sslip.io/trackers/static/simclip.txt"
    let upURL = URL(string: "https://204-168-163-118.sslip.io/vol-upload/upload")!
    var lastSeq = 0

    override func setUp() { super.setUp(); continueAfterFailure = true }

    func now() -> String { String(format: "%.3f", Date().timeIntervalSince1970) }
    func front() -> XCUIApplication { clip.state == .runningForeground ? clip : springboard }
    func frontName() -> String { front() == clip ? "clip" : "springboard" }

    func fetchCommands() -> [String] {
        guard let u = URL(string: cmdURL + "?t=\(Date().timeIntervalSince1970)") else { return [] }
        var out = ""
        let sem = DispatchSemaphore(value: 0)
        var req = URLRequest(url: u); req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData; req.timeoutInterval = 8
        URLSession.shared.dataTask(with: req) { d, _, _ in out = d.flatMap { String(data: $0, encoding: .utf8) } ?? ""; sem.signal() }.resume()
        _ = sem.wait(timeout: .now() + 10)
        return out.split(separator: "\n").map { String($0) }
    }

    func upload(_ name: String, _ data: Data, _ type: String) {
        let b = "rc\(UUID().uuidString)"
        var body = Data()
        body.append("--\(b)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(type)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(b)--\r\n".data(using: .utf8)!)
        var req = URLRequest(url: upURL); req.httpMethod = "POST"; req.timeoutInterval = 20
        req.setValue("multipart/form-data; boundary=\(b)", forHTTPHeaderField: "Content-Type")
        let sem = DispatchSemaphore(value: 0)
        URLSession.shared.uploadTask(with: req, from: body) { _, _, _ in sem.signal() }.resume()
        _ = sem.wait(timeout: .now() + 25)
    }

    func report(_ seq: Int, _ result: String) {
        let shot = XCUIScreen.main.screenshot()
        let jpg = shot.image.jpegData(compressionQuality: 0.8) ?? shot.pngRepresentation
        let text = "seq \(seq) at \(now())\nresult: \(result)\nfront: \(frontName())\n\n" + front().debugDescription
        upload("clrc-\(String(format: "%04d", seq)).jpg", jpg, "image/jpeg")
        upload("clrc-\(String(format: "%04d", seq)).txt", text.data(using: .utf8)!, "text/plain")
        print("CLEV \(now()) RC \(seq) \(result)")
    }

    func point(_ x: Double, _ y: Double) -> XCUICoordinate { front().coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }

    func run(_ verb: String, _ a: [String]) -> String {
        let d = a.compactMap { Double($0) }
        switch verb {
        case "launch" where a.count >= 1:
            let key = a[0] == "recv" ? "CLIPDROP_RECV_URL" : "CLIPDROP_SEND_URL"
            guard let url = ProcessInfo.processInfo.environment[key] else { return "no \(key) in environment" }
            clip.terminate()
            clip.launchEnvironment["CLIPDROP_SIM_URL"] = url
            clip.launch()
            return "launched clip mode=\(a[0])"
        case "tap" where d.count >= 2: point(d[0], d[1]).tap(); return "tapped \(d[0]),\(d[1])"
        case "longpress" where d.count >= 2: point(d[0], d[1]).press(forDuration: d.count > 2 ? d[2] : 1.0); return "long-pressed"
        case "swipe" where d.count >= 4:
            point(d[0], d[1]).press(forDuration: 0.05, thenDragTo: point(d[2], d[3]), withVelocity: .default,
                                    thenHoldForDuration: d.count > 4 ? d[4] : 0.05)
            return "swiped"
        case "label":
            let text = a.joined(separator: " ")
            for app in [front(), springboard] {
                let exact = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", text))
                let loose = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text))
                for q in [exact, loose] {
                    for k in 0..<min(q.count, 8) {
                        let e = q.element(boundBy: k)
                        if e.exists && e.isHittable { let l = e.label; e.tap(); return "tapped label '\(l)'" }
                    }
                }
            }
            return "no hittable element labelled '\(text)'"
        case "id" where a.count >= 1:
            let e = front().descendants(matching: .any).matching(identifier: a[0]).firstMatch
            if e.exists && e.isHittable { e.tap(); return "tapped id '\(a[0])'" }
            return "no hittable element with id '\(a[0])'"
        case "type":
            if front().keyboards.count == 0 { return "not typed: no keyboard on screen (tap a field first)" }
            front().typeText(a.joined(separator: " ")); return "typed"
        case "wait" where d.count >= 1: Thread.sleep(forTimeInterval: d[0]); return "waited"
        case "home": XCUIDevice.shared.press(.home); return "home pressed"
        case "shot": return "screenshot"
        default: return "unknown or bad args: \(verb) \(a)"
        }
    }

    func testRemote() {
        // Resume after a crash (workflow re-runs the test with TEST_RUNNER_CL_RESUME_AFTER); fresh start skips
        // commands left in the file from earlier sessions.
        let resume = Int(ProcessInfo.processInfo.environment["CL_RESUME_AFTER"] ?? "")
        lastSeq = resume ?? (fetchCommands().compactMap { Int($0.split(separator: " ").first ?? "") }.max() ?? 0)
        report(lastSeq, resume == nil ? "session start" : "session resumed after \(lastSeq)")
        let started = Date()
        var lastBeat = Date.distantPast
        while Date().timeIntervalSince(started) < 85 * 60 {
            for line in fetchCommands() {
                let parts = line.split(separator: " ").map { String($0) }
                guard parts.count >= 2, let seq = Int(parts[0]), seq > lastSeq else { continue }
                lastSeq = seq
                if parts[1] == "quit" { report(seq, "quit"); return }
                print("CLEV \(now()) CMD \(line)")
                let r = run(parts[1], Array(parts.dropFirst(2)))
                Thread.sleep(forTimeInterval: 0.8)
                report(seq, r)
            }
            if Date().timeIntervalSince(lastBeat) > 15 {
                upload("clrc-heartbeat.txt", "last \(lastSeq) at \(now()) front \(frontName())".data(using: .utf8)!, "text/plain")
                lastBeat = Date()
            }
            Thread.sleep(forTimeInterval: 1.0)
        }
    }
}

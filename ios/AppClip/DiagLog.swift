import Foundation
import UIKit

/// Small foreground-only diagnostic buffer for App Clip send attempts.
/// The Android hotspot has no internet, so the send flow appends during transfer and flushes after
/// the hotspot configuration is removed.
enum DiagLog {
    private static let endpoint = URL(string: "https://204-168-163-118.sslip.io/imelog/clipdrop-appclip")!
    private static let maxLines = 500
    private static let maxLineLength = 2_000
    private static let lock = NSLock()
    private static var lines: [String] = []

    static func log(_ message: String) {
        let stamped = "\(Self.timestamp()) \(Self.trim(message))"
        lock.lock()
        lines.append(stamped)
        if lines.count > maxLines {
            lines.removeFirst(lines.count - maxLines)
        }
        lock.unlock()
        NSLog("ClipDrop %@", stamped)
    }

    static func flush() {
        lock.lock()
        let body = lines.joined(separator: "\n")
        lines.removeAll(keepingCapacity: true)
        lock.unlock()

        guard !body.isEmpty else { return }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(Self.deviceName(), forHTTPHeaderField: "X-Device")
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)

        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }

    private static func trim(_ message: String) -> String {
        if message.count <= maxLineLength { return message }
        return String(message.prefix(maxLineLength))
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    private static func deviceName() -> String {
        let model = UIDevice.current.model
        return model.isEmpty ? "iPhone" : model
    }
}

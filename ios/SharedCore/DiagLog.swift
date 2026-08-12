import Foundation
import UIKit

/// DiagLog — bounded, persistent, automatic App Clip diagnostics.
/// Events survive process exit and remain queued until the standing box collector returns HTTP 2xx.
/// Transfer code calls `flush()` after releasing the no-internet hotspot; failed uploads retry while
/// the clip is alive and again on the next launch. No user ever has to copy or forward logs.
enum DiagLog {
    private struct Event: Codable {
        let id: UUID
        let line: String
    }

    private static let endpoint = URL(string: "https://204-168-163-118.sslip.io/imelog/clipdrop-appclip-reverse")!
    private static let maxLines = 500
    private static let maxLineLength = 2_000
    private static let lock = NSLock()
    private static let ioQueue = DispatchQueue(label: "clipdrop.diag.persist", qos: .utility)
    private static var events: [Event] = loadPending()
    private static var uploadInFlight = false
    private static var retryAttempt = 0

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        return URLSession(configuration: configuration)
    }()

    private static let storageURL: URL? = {
        let manager = FileManager.default
        let base = (try? manager.url(for: .applicationSupportDirectory,
                                     in: .userDomainMask,
                                     appropriateFor: nil,
                                     create: true))
            ?? manager.urls(for: .cachesDirectory, in: .userDomainMask).first
        guard let base else { return nil }
        let directory = base.appendingPathComponent("ClipDropDiagnostics", isDirectory: true)
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("pending.json")
    }()

    static func log(_ message: String) {
        let stamped = "\(Self.timestamp()) \(Self.trim(message))"
        lock.lock()
        events.append(Event(id: UUID(), line: stamped))
        if events.count > maxLines {
            events.removeFirst(events.count - maxLines)
        }
        lock.unlock()
        persistCurrentQueue()
        NSLog("ClipDrop %@", stamped)
    }

    static func flush() {
        lock.lock()
        guard !uploadInFlight, !events.isEmpty else { lock.unlock(); return }
        uploadInFlight = true
        let batch = events
        lock.unlock()

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(Self.deviceName(), forHTTPHeaderField: "X-Device")
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(batch.map(\.line).joined(separator: "\n").utf8)

        session.dataTask(with: request) { _, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            let delivered = status.map { (200...299).contains($0) } ?? false

            lock.lock()
            if delivered {
                let deliveredIDs = Set(batch.map(\.id))
                events.removeAll { deliveredIDs.contains($0.id) }
                retryAttempt = 0
            } else {
                retryAttempt = min(retryAttempt + 1, 3)
            }
            uploadInFlight = false
            let snapshot = events
            let retry = delivered ? 0 : retryAttempt
            lock.unlock()

            persistCurrentQueue()
            if delivered, !snapshot.isEmpty {
                flush()
            } else if retry > 0 {
                let delay: TimeInterval = [2, 5, 10][retry - 1]
                ioQueue.asyncAfter(deadline: .now() + delay) { flush() }
            }
        }.resume()
    }

    private static func loadPending() -> [Event] {
        guard let url = storageURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([Event].self, from: data) else { return [] }
        return Array(decoded.suffix(maxLines))
    }

    /// Read the newest queue on the serial persistence worker before writing. Capturing a snapshot in
    /// `log()` could reorder two concurrent callers (newer write queued first, then stale write second).
    private static func persistCurrentQueue() {
        guard let url = storageURL else { return }
        ioQueue.async {
            lock.lock()
            let snapshot = events
            lock.unlock()
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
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

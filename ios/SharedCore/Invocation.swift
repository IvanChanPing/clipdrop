import Foundation

/// Which side sends, chosen on the ANDROID side and encoded in the invocation URL's `mode`
/// (see docs/DECISIONS.md D-OQ2 / docs/NFC_FLOW_ROADMAP.md §B). The iPhone never picks a role — it
/// obeys the URL. In BOTH modes the iPhone is the TCP client that dials `host:port` (the Android
/// hotspot gateway, whose IP is always known); only the post-handshake data direction differs.
enum ShareMode: String, Hashable {
    case recv   // Android RECEIVES, iPhone SENDS — the flagship no-install flow (today's behaviour)
    case send   // Android SENDS, iPhone RECEIVES — iPhone reads bytes after HELLO (receive sub-mode)
}

/// Parsed from the App Clip invocation URL:
/// https://<domain>/s?ssid=..&pass=..&host=..&port=..&code=..&name=..&mode=..&n=..&bytes=..
/// `mode` defaults to `recv` (iPhone sends); `n`/`bytes` are the incoming-payload summary shown when
/// the iPhone receives (mode=send). Mac-build-UNVERIFIED (written without an Xcode compile).
// Hashable so SwiftUI can key a view on it — ClipApp uses `.id(inv)` to force a fresh
// ClipHomeView/ClipSendCoordinator when a different invocation arrives (fable #6).
struct Invocation: Equatable, Hashable {
    let ssid: String
    let pass: String
    let host: String
    let port: UInt16
    let code: String
    let name: String
    let mode: ShareMode
    /// Incoming file count for the receive confirm sheet (mode=send); nil if absent/unparseable.
    let incomingCount: Int?
    /// Incoming total bytes for the receive confirm sheet (mode=send); nil if absent/unparseable.
    let incomingBytes: Int64?

    init?(url: URL) {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = c.queryItems else { return nil }
        func v(_ k: String) -> String? { items.first { $0.name == k }?.value }
        guard let ssid = v("ssid"), let pass = v("pass"),
              let host = v("host"), let portS = v("port"), let port = UInt16(portS),
              port != 0,   // 0 is not a connectable port
              let code = v("code") else { return nil }
        self.ssid = ssid; self.pass = pass; self.host = host
        self.port = port; self.code = code
        self.name = v("name") ?? "device"
        // Unknown/absent mode falls back to `recv` = today's iPhone-sends behaviour (safe default).
        self.mode = ShareMode(rawValue: v("mode") ?? "") ?? .recv
        self.incomingCount = v("n").flatMap { Int($0) }
        self.incomingBytes = v("bytes").flatMap { Int64($0) }
    }
}

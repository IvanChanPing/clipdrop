import Foundation
import CryptoKit

/// Which side sends, chosen on the ANDROID side and encoded in the invocation URL's `mode`
/// (see docs/DECISIONS.md D-OQ2 / docs/NFC_FLOW_ROADMAP.md §B). The iPhone never picks a role — it
/// obeys the URL. The installed app may dial `host:port`; the App Clip accepts Android's reverse
/// connection because App Clips cannot initiate local-network operations.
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
    /// App-Clip-only reverse rendezvous credentials. The normal installed app ignores these and
    /// keeps using the direct `host:port` connection.
    let reverseBootstrap: ReverseBootstrapParameters?
    /// The Android can take Wi-Fi Aware (`aw=1`, set when it supports Aware pairing). The iPhone then tries a
    /// paired Wi-Fi Aware connection first and joins the hotspot only as the fallback (2026-12-09).
    let awareAvailable: Bool
    /// What the incoming files are (mode=send `kind`: "photos" / "videos"; absent or anything else = .files),
    /// so the offer can say "wants to send 3 photos" before any file header arrives (2026-12-09).
    let incomingKind: FlowItemKind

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
        self.reverseBootstrap = ReverseBootstrapParameters(
            port: v("bp").flatMap(UInt16.init),
            attemptHex: v("ba"),
            secretBase64URL: v("bt")
        )
        self.awareAvailable = v("aw") == "1"
        self.incomingKind = FlowItemKind(rawValue: v("kind") ?? "") ?? .files
    }
}

/// ReverseBootstrapParameters — authenticated, one-shot rendezvous data carried by the App Clip URL.
/// Purpose: lets the App Clip ask Android to dial its incoming `NWListener`, avoiding the forbidden
/// App-Clip outbound local-network socket while leaving the installed-app route unchanged.
/// Invocation: parsed from `bp` (HTTP port), `ba` (16-byte attempt ID), and `bt` (32-byte secret).
/// Contract: `makeRequest` emits `CDB0 || attempt || listenerPort || HMAC-SHA256`; Android validates
/// the exact bytes and atomic one-use before dialing. Fresh per-session credentials avoid clock coupling.
/// Verification: encoding/parser tests are host-testable; signed App Clip + hotspot behavior is
/// device-UNVERIFIED.
struct ReverseBootstrapParameters: Equatable, Hashable {
    let port: UInt16
    let attempt: Data
    let secret: Data

    init?(port: UInt16?, attemptHex: String?, secretBase64URL: String?) {
        guard let port, port != 0,
              let attemptHex, let attempt = Data(hex: attemptHex), attempt.count == 16,
              let secretBase64URL,
              let secret = Data(base64URL: secretBase64URL), secret.count == 32 else { return nil }
        self.port = port
        self.attempt = attempt
        self.secret = secret
    }

    func makeRequest(host: String) throws -> ReverseBootstrapRequest {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = Int(port)
        components.path = "/clipdrop/v0/bootstrap"
        guard let url = components.url else { throw ReverseBootstrapRequest.ValidationError.invalidCandidate }
        return try ReverseBootstrapRequest(candidates: [url], expectedPath: components.path) { listenerPort in
            var authenticated = Data("CDB0".utf8)
            authenticated.append(attempt)
            authenticated.appendUInt16BE(listenerPort)
            authenticated.append(contentsOf: HMAC<SHA256>.authenticationCode(
                for: authenticated,
                using: SymmetricKey(data: secret)
            ))
            return authenticated
        }
    }
}

private extension Data {
    init?(hex: String) {
        guard hex.count.isMultiple(of: 2), hex.allSatisfy({ $0.isHexDigit }) else { return nil }
        self.init()
        reserveCapacity(hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            append(byte)
            index = next
        }
    }

    init?(base64URL: String) {
        guard base64URL.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        var encoded = base64URL.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
        self.init(base64Encoded: encoded)
    }

    mutating func appendUInt16BE(_ value: UInt16) {
        append(UInt8(value >> 8)); append(UInt8(value & 0xff))
    }

}

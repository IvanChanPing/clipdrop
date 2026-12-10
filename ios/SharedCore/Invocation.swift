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
/// https://<configured-host>/s?ssid=..&pass=..&host=..&port=..&code=..&name=..&mode=..
/// &n=..&bytes=..&kind=..&bp=..&ba=..&bt=..&sid=..&aw=1
/// Android-relative mode=recv means iPhone sends; missing mode defaults to recv. Strict App Clip
/// entry bounds decoded UTF-8 fields and the entire serialized ASCII URL separately (1024 bytes).
/// sid is validated and discarded; it deliberately does not participate in Invocation equality.
// Hashable so SwiftUI can key a view on it — ClipApp uses `.id(inv)` to force a fresh
// ClipHomeView/ClipSendCoordinator when a different invocation arrives (fable #6).
struct Invocation: Equatable, Hashable {
    static let maxInvocationURLBytes = 1024

    enum ClipEntry: Equatable {
        case landing
        case session(Invocation)
        case invalid(String) // field identifier only; never credentials or incoming text
    }

    /// Purpose: validate the external App Clip boundary without changing direct/manual parsing.
    /// Invocation: ClipApp.handle for both web activity and open-URL callbacks.
    /// Contract: trustedHost comes from build/test configuration, never the incoming URL. Accept only
    /// exact HTTPS /s, bounded ASCII serialization, unique well-formed UTF-8 query items and canonical
    /// field formats. Require private IPv4 and complete reverse credentials even with aw=1. Unknown
    /// keys are ignored after duplicate/control/size checks; legacy missing send summaries stay nil.
    /// Verification: CoreInvocationTests strict-entry fixtures plus unchanged typed/shared tests.
    static func appClipEntry(rawURL: String, trustedHost: String) -> ClipEntry {
        guard validLinkHost(trustedHost) else { return .invalid("configuration") }
        guard rawURL.utf8.count <= maxInvocationURLBytes,
              rawURL.utf8.allSatisfy({ $0 >= 0x21 && $0 <= 0x7e }) else { return .invalid("size/encoding") }
        let prefix = "https://\(trustedHost)/s"
        guard rawURL == prefix || rawURL.hasPrefix(prefix + "?"),
              !rawURL.contains("#") else { return .invalid("envelope") }
        if rawURL == prefix { return .landing }
        let query = rawURL.dropFirst(prefix.count + 1)
        guard !query.isEmpty else { return .invalid("query") }
        var fields: [String: String] = [:]
        for item in query.split(separator: "&", omittingEmptySubsequences: false) {
            let pair = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, let key = String(pair[0]).removingPercentEncoding, !key.isEmpty,
                  key.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) ||
                      [UInt8(45), 46, 95, 126].contains($0) }),
                  let value = String(pair[1]).removingPercentEncoding,
                  !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
            else { return .invalid("query") }
            guard fields[key] == nil else { return .invalid("duplicate") }
            fields[key] = value
        }
        func text(_ key: String, _ range: ClosedRange<Int>) -> Bool {
            guard let value = fields[key] else { return false }
            return range.contains(value.utf8.count)
        }
        func number(_ key: String, max: UInt64, min: UInt64 = 0) -> Bool {
            guard let value = fields[key], !value.isEmpty,
                  value.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }),
                  let n = UInt64(value), n >= min, n <= max, String(n) == value else { return false }
            return true
        }
        func hex(_ value: String?, count: Int) -> Bool {
            guard let value, value.utf8.count == count else { return false }
            return value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
        }
        guard text("ssid", 1...32) else { return .invalid("ssid") }
        guard text("pass", 8...63), fields["pass"]!.utf8.allSatisfy({ (32...126).contains($0) })
        else { return .invalid("pass") }
        guard let host = fields["host"], privateIPv4(host) else { return .invalid("host") }
        guard number("port", max: 65535, min: 1) else { return .invalid("port") }
        guard let code = fields["code"], code.utf8.count == 6,
              code.utf8.allSatisfy({ (48...57).contains($0) }) else { return .invalid("code") }
        if fields["name"] != nil && !text("name", 1...64) { return .invalid("name") }
        let mode = fields["mode"] ?? "recv"
        guard ShareMode(rawValue: mode) != nil else { return .invalid("mode") }
        if mode == "recv" {
            guard fields["n"] == nil, fields["bytes"] == nil, fields["kind"] == nil
            else { return .invalid("summary") }
        } else {
            if fields["n"] != nil && !number("n", max: 2147483647, min: 1) { return .invalid("n") }
            if fields["bytes"] != nil && !number("bytes", max: 9223372036854775807) { return .invalid("bytes") }
            if let kind = fields["kind"], !["photos", "videos", "files"].contains(kind) {
                return .invalid("kind")
            }
        }
        guard number("bp", max: 65535, min: 1), fields["bp"] != fields["port"] else { return .invalid("bp") }
        guard hex(fields["ba"], count: 32) else { return .invalid("ba") }
        guard let secret = fields["bt"], secret.utf8.count == 43,
              secret.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) ||
                  (48...57).contains($0) || $0 == 45 || $0 == 95 }),
              let data = Data(base64URL: secret), data.count == 32,
              data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") == secret
        else { return .invalid("bt") }
        if fields["sid"] != nil && !hex(fields["sid"], count: 16) { return .invalid("sid") }
        if let aware = fields["aw"], aware != "1" { return .invalid("aw") }
        guard let url = URL(string: rawURL), let invocation = Invocation(url: url),
              invocation.reverseBootstrap != nil else { return .invalid("session") }
        return .session(invocation)
    }

    /// Purpose: validate an explicitly supplied DNS configuration, not infer a trusted authority.
    /// Invocation: strict App Clip entry. Contract: lowercase ASCII labels, no IP literal, <=63 bytes.
    /// Verification: strict-entry authority/configuration tests.
    static func validLinkHost(_ host: String) -> Bool {
        guard (1...63).contains(host.utf8.count), host.contains("."),
              !host.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 }) else { return false }
        return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
            func alnum(_ byte: UInt8) -> Bool { (97...122).contains(byte) || (48...57).contains(byte) }
            guard let first = label.utf8.first, let last = label.utf8.last,
                  alnum(first), alnum(last) else { return false }
            return label.utf8.allSatisfy { alnum($0) || $0 == 45 }
        }
    }

    private static func privateIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        let bytes = parts.compactMap { part -> UInt8? in
            guard !part.isEmpty, part.utf8.allSatisfy({ (48...57).contains($0) }),
                  let n = UInt8(part), String(n) == part else { return nil }
            return n
        }
        guard bytes.count == 4 else { return false }
        return bytes[0] == 10 || bytes[0] == 172 && (16...31).contains(bytes[1]) ||
            bytes[0] == 192 && bytes[1] == 168
    }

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

    /// Purpose: validate the six values shown beside Android's QR for icon-launched full-app use.
    /// Invocation: ParentHomeView's Connect button; URL/App Clip parsing remains unchanged.
    /// Contract: Android supplies an IPv4 host and six-digit code. Preserve network/password bytes,
    /// trim numeric fields, and reuse the canonical parser/defaults without reverse credentials.
    /// Verification: ManualInvocationTests covers both modes, encoding, defaults and rejected input.
    static func typed(ssid: String, pass: String, host: String, port: String,
                      code: String, mode: String) throws -> Invocation {
        func invalid(_ message: String) -> NSError {
            NSError(domain: "ClipDrop.ManualConnect", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: message])
        }
        func clean(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !clean(ssid).isEmpty, ssid.utf8.count <= 32 else {
            throw invalid("Enter the SSID shown on Android (1–32 bytes).")
        }
        guard (8...63).contains(pass.utf8.count) else {
            throw invalid("Enter the Password shown on Android (8–63 bytes).")
        }
        let host = clean(host)
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4, octets.allSatisfy({ part in
            !part.isEmpty && part.allSatisfy { $0 >= "0" && $0 <= "9" } && UInt8(part) != nil
        }), host != "0.0.0.0", host != "255.255.255.255" else {
            throw invalid("Enter the Host IPv4 address shown on Android, such as 192.168.49.1.")
        }
        let port = clean(port)
        guard !port.isEmpty, port.allSatisfy({ $0 >= "0" && $0 <= "9" }),
              let number = UInt16(port), number != 0 else {
            throw invalid("Enter the Port shown on Android (1–65535).")
        }
        let code = clean(code)
        guard code.count == 6, code.allSatisfy({ $0 >= "0" && $0 <= "9" }) else {
            throw invalid("Enter the six-digit Code shown on Android, including leading zeroes.")
        }
        let mode = clean(mode)
        guard ShareMode(rawValue: mode) != nil else {
            throw invalid("Enter Mode exactly as shown on Android: recv or send.")
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "manual.invalid"
        components.path = "/s"
        components.queryItems = [
            URLQueryItem(name: "ssid", value: ssid), URLQueryItem(name: "pass", value: pass),
            URLQueryItem(name: "host", value: host), URLQueryItem(name: "port", value: port),
            URLQueryItem(name: "code", value: code), URLQueryItem(name: "mode", value: mode)
        ]
        guard let url = components.url, let invocation = Invocation(url: url) else {
            throw invalid("Check the connection fields and try again.")
        }
        return invocation
    }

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

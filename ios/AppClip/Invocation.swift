import Foundation

/// Parsed from the App Clip invocation URL:
/// https://<domain>/s?ssid=..&pass=..&host=..&port=..&code=..&name=..
/// Mac-build-UNVERIFIED (written without an Xcode compile).
struct Invocation: Equatable {
    let ssid: String
    let pass: String
    let host: String
    let port: UInt16
    let code: String
    let name: String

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
    }
}

import SwiftUI

/// App Clip entry point. iOS delivers the invocation URL via an NSUserActivity
/// of type NSUserActivityTypeBrowsingWeb (the universal link the card opened) or via
/// onOpenURL; both routes share one handler. Mac-build-UNVERIFIED.
enum LaunchState {
    case waiting                   // no URL yet
    case launched(Invocation)      // parsed OK
    case noActivity                // timeout: no URL ever arrived
    case parseFailed(String)       // URL arrived but didn't parse (details, pass redacted)
}

@main
struct ClipApp: App {
    @State private var launch: LaunchState = .waiting

    var body: some Scene {
        WindowGroup {
            Group {
                switch launch {
                case .launched(let inv):
                    // The O+ send screen, driven by ClipSendCoordinator (Phase D). Replaces the invented
                    // ClipSendView presentation (now superseded; its send() behaviour lives in the coordinator).
                    ClipSendRootView(invocation: inv)
                case .waiting:
                    WaitingView()
                case .noActivity:
                    DiagView(message: "No invocation received — check the Local Experience URL prefix matches the QR exactly (https://<domain>/s).")
                case .parseFailed(let detail):
                    DiagView(message: "Couldn't read the invocation URL — \(detail)")
                }
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                if let url = activity.webpageURL {
                    handle(url)
                } else {
                    DiagLog.log("invocation activity missing webpageURL")
                    DiagLog.flush()
                    launch = .parseFailed("activity had no webpageURL")
                }
            }
            .onOpenURL { url in handle(url) }
            .task {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if case .waiting = launch {
                    DiagLog.log("invocation timeout no activity")
                    DiagLog.flush()
                    launch = .noActivity
                }
            }
        }
    }

    /// Single handler for both invocation routes; parse failures surface with `pass` redacted.
    private func handle(_ url: URL) {
        if let inv = Invocation(url: url) {
            DiagLog.log("invocation parsed host=\(inv.host) port=\(inv.port) ssid=\(inv.ssid) name=\(inv.name)")
            launch = .launched(inv)
        } else {
            let detail = Self.parseFailureDetail(url)
            DiagLog.log("invocation parse-failed \(detail)")
            DiagLog.flush()
            launch = .parseFailed(detail)
        }
    }

    /// Which required key is missing/invalid, plus the URL with the hotspot password replaced.
    static func parseFailureDetail(_ url: URL) -> String {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "unparseable URL"
        }
        let items = c.queryItems ?? []
        func has(_ k: String) -> Bool { items.contains { $0.name == k && $0.value != nil } }
        let missing = ["ssid", "pass", "host", "port", "code"].first { !has($0) }
            ?? "port (must be 1-65535)"
        c.queryItems = items.map { $0.name == "pass" ? URLQueryItem(name: "pass", value: "•••") : $0 }
        return "missing/invalid: \(missing)\n\(c.url?.absoluteString ?? url.absoluteString)"
    }
}

struct WaitingView: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Opening…").foregroundStyle(.secondary)
        }
    }
}

/// Launch diagnostics (no-invocation timeout / parse failure) — shown instead of a stuck spinner.
struct DiagView: View {
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
            Text(message).font(.footnote).multilineTextAlignment(.center)
        }
        .padding()
    }
}

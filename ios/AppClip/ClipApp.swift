import SwiftUI

/// App Clip entry point.
/// Purpose: validates the universal-link invocation and supplies the authenticated reverse provider.
/// Invocation: NSUserActivityTypeBrowsingWeb or onOpenURL; both routes share `handle`.
/// Contract: mode=recv opens the picker/sender and mode=send opens the receive offer; both inject the
/// same authenticated reverse provider. Missing credentials fail closed before hotspot/socket action;
/// repeated identical invocations preserve the active run; diagnostics redact password and secret.
/// Verification: parser/static tests only; signed-device App Clip flow is UNVERIFIED.
enum LaunchState {
    case waiting                   // no URL yet
    case launched(Invocation, ReverseBootstrapRequest) // parsed + authenticated reverse route ready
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
                case .launched(let inv, let request):
                    // The clip's Send/Receive chooser (ClipHomeView): Send opens the photo picker, Receive
                    // starts the receive flow. Small on purpose (user steer 2026-08-04, not the full O+ app).
                    // .id(inv) rebuilds ClipHomeView — and therefore its @StateObject
                    // ClipSendCoordinator — when a DIFFERENT invocation arrives. Without it SwiftUI
                    // kept the view identity and the coordinator stayed bound to the FIRST QR's
                    // host/ssid/code, so a second scan silently sent to the old peer (fable #6).
                    if inv.mode == .send {
                        ReceiveRootView(coordinator: ReceiveCoordinator.forInvocation(inv) {
                            AppClipReverseConnector(request: request)
                        }, isClip: true).id(inv)
                    } else {
                        ClipHomeView(invocation: inv) {
                            AppClipReverseConnector(request: request)
                        }.id(inv)
                    }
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
                #if targetEnvironment(simulator)
                // SIM-ONLY (clip-sim-transfer.yml): the Simulator has no App Clip card / Local Experience,
                // so the UI test passes the invocation link in CLIPDROP_SIM_URL; it goes through `handle`
                // exactly like a real universal link.
                if let raw = ProcessInfo.processInfo.environment["CLIPDROP_SIM_URL"], let url = URL(string: raw) {
                    DiagLog.log("SIM invocation via CLIPDROP_SIM_URL")
                    handle(url)
                }
                #endif
                // Retry any prior attempt's persisted diagnostics while the pre-hotspot internet route exists.
                DiagLog.flush()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if case .waiting = launch {
                    DiagLog.log("invocation timeout no activity")
                    DiagLog.flush()
                    launch = .noActivity
                }
            }
        }
    }

    /// Single handler for both invocation routes; parse failures surface with `pass` and `bt` redacted.
    private func handle(_ url: URL) {
        if let inv = Invocation(url: url),
           let bootstrap = inv.reverseBootstrap,
           let request = try? bootstrap.makeRequest(host: inv.host) {
            DiagLog.log("invocation parsed mode=\(inv.mode.rawValue) receiver-name-present=\(!inv.name.isEmpty)")
            // A REPEAT of the same link (iOS re-delivers the universal link on every tap/scan) must
            // NOT reset state — that would tear down an in-flight send. Only a genuinely different
            // invocation re-launches. NOTE: full InvocationRouter phase routing (ready → commitGo,
            // transferring → ignore) is still NOT wired into the clip — the clip has no TapSession
            // yet; this only removes the destructive case. (fable #6, partial.)
            if case .launched(let cur, _) = launch, cur == inv {
                DiagLog.log("invocation repeat ignored (same link, run already active)")
                return
            }
            launch = .launched(inv, request)
        } else {
            let detail = Self.parseFailureDetail(url)
            DiagLog.log("invocation parse-failed \(detail)")
            DiagLog.flush()
            launch = .parseFailed(detail)
        }
    }

    /// Which required key is missing/invalid, plus the URL with password and bootstrap secret replaced.
    static func parseFailureDetail(_ url: URL) -> String {
        guard var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "unparseable URL"
        }
        let items = c.queryItems ?? []
        func has(_ k: String) -> Bool { items.contains { $0.name == k && $0.value != nil } }
        let missing = ["ssid", "pass", "host", "port", "code", "bp", "ba", "bt"].first { !has($0) }
            ?? "port (must be 1-65535)"
        c.queryItems = items.map {
            ($0.name == "pass" || $0.name == "bt") ? URLQueryItem(name: $0.name, value: "•••") : $0
        }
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

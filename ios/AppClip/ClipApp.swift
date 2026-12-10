import SwiftUI

/// App Clip entry point.
/// Purpose: validates the universal-link invocation and supplies the authenticated reverse provider.
/// Invocation: NSUserActivityTypeBrowsingWeb or onOpenURL; both routes share `handle`.
/// Contract: mode=recv opens the picker/sender and mode=send opens the receive offer; both inject the
/// same authenticated reverse provider. Missing credentials fail closed before hotspot/socket action;
/// repeated identical invocations preserve the active run; diagnostics contain field identifiers only.
/// Verification: parser/static tests only; signed-device App Clip flow is UNVERIFIED.
enum LaunchState {
    case waiting                   // no URL yet
    case launched(Invocation, ReverseBootstrapRequest) // parsed + authenticated reverse route ready
    case noActivity                // timeout: no URL ever arrived
    case landing                   // bare registered prefix; no network or saved-session reuse
    case parseFailed(String)       // URL arrived but didn't parse (field identifier only)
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
                case .landing:
                    // Visual: centered explanatory text in the existing diagnostic layout; no join action.
                    DiagView(message: "Tap or scan the Android phone's current ClipDrop link to connect.")
                case .parseFailed(let detail):
                    DiagView(message: "Invalid or expired ClipDrop link (\(detail)). Tap or scan the Android phone again.")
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

    /// Purpose: single strict App Clip boundary for both invocation routes.
    /// Invocation: web activity, open URL, or explicitly configured Simulator fixture.
    /// Contract: trusted host is build metadata (Simulator may inject CLIPDROP_SIM_LINK_HOST);
    /// landing/invalid input cannot initiate networking. Diagnostics never echo incoming URL data.
    /// Verification: CoreInvocationTests exercises the strict parser; launch UI requires an iPhone/Mac.
    private func handle(_ url: URL) {
        var trustedHost = Bundle.main.object(forInfoDictionaryKey: "ClipDropLinkHost") as? String ?? ""
        #if targetEnvironment(simulator)
        if let fixtureHost = ProcessInfo.processInfo.environment["CLIPDROP_SIM_LINK_HOST"] {
            trustedHost = fixtureHost
        }
        #endif
        switch Invocation.appClipEntry(rawURL: url.absoluteString, trustedHost: trustedHost) {
        case .landing:
            launch = .landing
        case .invalid(let field):
            DiagLog.log("invocation parse-failed field=\(field)")
            DiagLog.flush()
            launch = .parseFailed(field)
        case .session(let inv):
            guard let bootstrap = inv.reverseBootstrap,
                  let request = try? bootstrap.makeRequest(host: inv.host) else {
                launch = .parseFailed("bootstrap")
                return
            }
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
        }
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

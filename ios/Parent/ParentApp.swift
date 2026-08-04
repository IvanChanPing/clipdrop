import SwiftUI

/// ParentApp — the full ClipDrop app (hosts the embedded App Clip AND is the receive-phase host).
/// WHAT IT DOES: a normal launch shows the O+ share/discovery panel (ParentHomeView — O+ has no launcher,
/// so its share panel IS the main screen); opened by a ClipDrop universal link (the App Clip
/// card, or a tap after install) it PARSES + ROUTES the invocation through InvocationRouter — the S2 hard
/// rule: once installed, the app must handle the same link or the tap flow breaks — and shows the O+ SEND
/// screen (mode=recv, iPhone sends) or the RECEIVE screen (mode=send, iPhone receives). Both delivery routes
/// (onOpenURL + onContinueUserActivity/NSUserActivityTypeBrowsingWeb) share one handler.
/// STATUS: compile-UNVERIFIED (no Mac). Receive's real byte SOURCE is gated on R3 (D-NFC1); today it is a
/// placeholder, so Accept completes with no real bytes (flagged in makeReceiveCoordinator).
@main
struct ParentApp: App {
    enum Route { case home, send(Invocation), receive(Invocation), invalid(String) }
    @State private var route: Route = .home

    var body: some Scene {
        WindowGroup {
            content
                .onOpenURL { handle($0) }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { act in
                    if let url = act.webpageURL { handle(url) }
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home:             ParentHomeView()
        case .send(let inv):    ClipSendRootView(invocation: inv, offersInstall: false)   // full app: no install offer
        case .receive(let inv): ReceiveRootView(coordinator: Self.makeReceiveCoordinator(inv))
        case .invalid(let why):
            // invalidInvocationView — warning triangle + reason, shown when a link fails to parse.
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                Text(why).font(.footnote).multilineTextAlignment(.center)
            }.padding()
        }
    }

    /// Route the invocation through InvocationRouter (S2). Cold launch phase=.launched → .start; a bad link
    /// → .invalid. Repeat-tap GO (.commitGo) is handled inside the active coordinator (N2 — shared future wiring).
    private func handle(_ url: URL) {
        switch InvocationRouter.route(url: url, phase: .launched, current: nil) {
        case .start(let inv):  route = (inv.mode == .send) ? .receive(inv) : .send(inv)
        case .commitGo:        break
        case .ignore(let why): route = .invalid(why)
        }
    }

    /// PLACEHOLDER receive coordinator: the offer summary comes from the URL, but the byte SOURCE is a stub
    /// until R3 (real transport, gated on D-NFC1) — so Accept currently completes with no bytes.
    private static func makeReceiveCoordinator(_ inv: Invocation) -> ReceiveCoordinator {
        let offer = OShareReceiveScreenState.Offer(sender: inv.name, firstFile: "file",
                                                   count: inv.incomingCount ?? 0,
                                                   totalBytes: inv.incomingBytes ?? 0)
        return ReceiveCoordinator(senderName: inv.name,
                                  source: FakeByteSource(sender: inv.name, files: []),
                                  offer: offer)
    }
}

/// ParentHomeView — the full app's MAIN screen on a normal (non-invocation) launch. O+ Connect has NO
/// launcher activity (verified in the decompile manifest — no MAIN/LAUNCHER intent-filter; the app is a
/// share-sheet/service with no home icon). Its only UI is the SHARE PANEL (share.xml) + dialogs, so the
/// "main app" is rebuilt as exactly that: the O+ panel in its device-discovery state ("Searching for nearby
/// devices…" + the sharing toggle), reusing OSharePanelSheet + OShareSharePanel — nothing invented.
/// NOTE: live BLE/NFC discovery is transport/Phase-5 work; this renders the O+ discovery screen (visual).
/// localDeviceName/Model are placeholders until wired to UIDevice in the full app (flagged).
struct ParentHomeView: View {
    var body: some View {
        OSharePanelSheet {
            OShareSharePanel(state: OSharePanelViewState(title: OShareStrings.iosAppName,
                                                         localDeviceName: "iPhone",
                                                         localDeviceModel: "iPhone"))
        }
    }
}

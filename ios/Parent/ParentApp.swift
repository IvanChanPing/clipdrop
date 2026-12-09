import SwiftUI

/// ParentApp — the full ClipDrop app (hosts the embedded App Clip AND is the receive-phase host).
/// WHAT IT DOES: a normal launch shows the O+ share/discovery panel (ParentHomeView — O+ has no launcher,
/// so its share panel IS the main screen); opened by a ClipDrop universal link (the App Clip
/// card, or a tap after install) it PARSES + ROUTES the invocation through InvocationRouter — the S2 hard
/// rule: once installed, the app must handle the same link or the tap flow breaks — and shows the O+ SEND
/// screen (mode=recv, iPhone sends) or the RECEIVE screen (mode=send, iPhone receives). Both delivery routes
/// (onOpenURL + onContinueUserActivity/NSUserActivityTypeBrowsingWeb) share one handler.
/// STATUS: compile-UNVERIFIED (no Mac). Receive uses the protocol-v0 direct client byte source;
/// signed-device hotspot, storage, and transfer behavior remain UNVERIFIED.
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
                .task { DiagLog.flush() }
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home:             ParentHomeView()
        // Connected (the tap opened the app): approved option C "Ready to Send" with Files | Photos,
        // no auto-opened picker, no install offer (this IS the full app).
        case .send(let inv):    ClipHomeView(invocation: inv, autoOpenPicker: false, offersInstall: false,
                                             showFilesButton: true)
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

    /// The offer summary and direct Android endpoint come from the authenticated invocation URL.
    private static func makeReceiveCoordinator(_ inv: Invocation) -> ReceiveCoordinator {
        ReceiveCoordinator.forInvocation(inv)
    }
}

/// ParentHomeView — the full app's MAIN screen on a normal (non-invocation) launch. O+ Connect has NO
/// launcher activity (verified in the decompile manifest — no MAIN/LAUNCHER intent-filter; the app is a
/// share-sheet/service with no home icon). Its only UI is the SHARE PANEL (share.xml) + dialogs, so the
/// "main app" is rebuilt as exactly that: the O+ panel in its device-discovery state ("Searching for nearby
/// devices…" + the sharing toggle), reusing OSharePanelSheet + OShareSharePanel — nothing invented.
/// NOTE: live BLE/NFC discovery is transport/Phase-5 work; this renders the O+ discovery screen (visual).
/// localDeviceName/Model are placeholders until wired to UIDevice in the full app (flagged).
///
/// 2026-12-09 APPROVED DESIGN (docs/design/ios-flows 01-app-home.png): replaced by the option C glass hero —
/// grey "Not connected" pill at the top, blue halo with an up arrow, "Ready to Send" + "Tap your iPhone to
/// the Android phone, then choose photos or files.", and a white "Files" + blue "Photos" capsule pair that
/// stay dimmed until the phones touch (a tap re-routes the app to `.send` with the connected version).
struct ParentHomeView: View {
    var body: some View {
        ZStack {
            FlowBackground()
            VStack(spacing: 0) {
                // statusPill — grey dot "Not connected" until a tap delivers the link.
                FlowStatusPill(text: "Not connected", connected: false).padding(.top, 12)
                Spacer()
                FlowHalo(center: .upload)
                Text("Ready to Send").font(.system(size: 26, weight: .bold)).padding(.top, 24)
                Text("Tap your iPhone to the Android phone,\nthen choose photos or files.")
                    .font(.system(size: 16)).foregroundColor(.secondary)
                    .multilineTextAlignment(.center).padding(.top, 8)
                Spacer()
                // filesPhotosRow — dimmed until connected.
                HStack(spacing: 12) {
                    FlowCapsuleButton(title: "Files", systemImage: "folder", style: .secondary, enabled: false) {}
                    FlowCapsuleButton(title: "Photos", systemImage: "photo.on.rectangle", enabled: false) {}
                }
                .padding(.horizontal, 20).padding(.bottom, 28)
            }
        }
    }
}

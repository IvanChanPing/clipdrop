// ClipHomeView.swift — ClipDrop SharedUI (App Clip entry chooser · user steer 2026-08-04)
//
// WHAT: the App Clip's FIRST screen after the user taps "Open" on Apple's system App-Clip card. A small,
// deliberately-simplified chooser (NOT the full O+ Connect app): the app name + two big buttons —
// **Send** (colorful capsule → opens the system photo picker, then runs the send flow) and **Receive**
// (plain capsule → starts the receive flow). WHY: the user asked for a minimal clip with just Send/Receive,
// keeping the extracted O+/iOS look (OShareButton, tokens). WHERE: ClipApp routes `.launched(inv)` here.
// The full O+ share panel (OShareSendScreen/searching) stays available for the full app. STATUS: compiles
// on CI; the receive byte source is a placeholder until R3 (real transport).
import SwiftUI
import PhotosUI

struct ClipHomeView: View {
    let invocation: Invocation
    @StateObject private var coord: ClipSendCoordinator
    @State private var photoPicks: [PhotosPickerItem] = []
    @State private var showPhotos = false

    private enum Dest: Int, Identifiable { case picker, sending, receive; var id: Int { rawValue } }
    @State private var dest: Dest?

    init(invocation: Invocation) {
        self.invocation = invocation
        _coord = StateObject(wrappedValue: ClipSendCoordinator(invocation: invocation, offersInstall: true))
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            // airDropGlyph — LARGE AirDrop broadcast mark, centered, with the subtitle UNDER it
            // (user steer 2026-08-05: text below the icon, not overlaid).
            AirDropGlyph().frame(width: 220, height: 220)
            // subtitle — one-line hint under the icon (COINED, flagged: no O+ source for the chooser).
            Text("Send or receive files")
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.helpUsage)
                .padding(.top, 20)
            Spacer()
            HStack(spacing: 12) {
                // chooseFilesButton — blue capsule; opens the system photo picker IMMEDIATELY (no interstitial).
                OShareButton(OShareStrings.clipSend, fillWidth: true) { showPhotos = true }
                // receiveButton — gray capsule; starts receiving.
                OShareButton(OShareStrings.clipReceive, kind: .gray, fillWidth: true) { dest = .receive }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoPicks, matching: .any(of: [.images, .videos]))
        // Present + start the send only AFTER the picker fully dismisses (showPhotos→false), to avoid the
        // present-while-dismissing SwiftUI flake; firing on showPhotos also re-triggers when the SAME items
        // are re-picked (onChange(photoPicks) would not) — fable review 2026-08-04.
        // After the picker dismisses with picks, go to the O+ RECIPIENT PICKER (radar) — the send only
        // starts once a device is tapped there (matches the real O+ "Send files" flow).
        .onChange(of: showPhotos) { presenting in
            guard !presenting, !photoPicks.isEmpty else { return }
            coord.picked(photoPicks)
            dest = .picker
        }
        .fullScreenCover(item: $dest) { d in
            switch d {
            case .picker:
                // radarPicker — concentric-ring device picker; the clip knows ONE peer (from the
                // invocation URL) until real discovery lands, so it renders that single device.
                OShareRadarPicker(localName: "iPhone",
                                  peers: [RadarPeer(id: "peer", name: invocation.name, short: "device")],
                                  onBack: dismissSending,
                                  onSelect: { _ in dest = .sending; Task { await coord.startSending() } })
            case .sending:
                ClipSendingHost(coord: coord, peerName: invocation.name, onClose: dismissSending,
                                onKeepSending: { dest = .picker })
            case .receive:
                ReceiveRootView(coordinator: .forInvocation(invocation), onClose: { dest = nil })
            }
        }
    }

    /// Dismiss the sending cover and reset for a fresh pick — aborts any in-flight transfer. Fixes the
    /// "Choose files goes dead on re-use" + "back leaves an invisible transfer running" issues (fable 2026-08-04).
    private func dismissSending() {
        dest = nil
        photoPicks = []
        coord.reset()
    }
}

struct ClipHomeView_Previews: PreviewProvider {
    static var previews: some View {
        let inv = Invocation(url: URL(string: "https://x/s?ssid=N&pass=p&host=h&port=1&code=c&name=Pixel")!)!
        return Group {
            ClipHomeView(invocation: inv).preferredColorScheme(.light)
            ClipHomeView(invocation: inv).preferredColorScheme(.dark)
        }
    }
}

// ClipHomeView.swift — ClipDrop SharedUI (App Clip entry chooser · user steer 2026-08-04)
//
// WHAT: the App Clip's FIRST screen after the user taps "Open" on Apple's system App-Clip card. A small,
// deliberately-simplified send-only chooser: the app name + one blue **Send** capsule that opens the
// system photo/video picker, then the O+-derived nearby/transfer screens. App Clips don't expose the old
// fake receive path. WHERE: ClipApp routes `.launched(inv)` here. STATUS: source/static checked only after
// the 2026-08-12 transport split; signed-device UI and PhotosPicker behavior remain UNVERIFIED.
import SwiftUI
import PhotosUI

struct ClipHomeView: View {
    let invocation: Invocation
    @StateObject private var coord: ClipSendCoordinator
    @State private var photoPicks: [PhotosPickerItem] = []
    @State private var showPhotos = false

    // ONE full-screen page (user steer 2026-12-07): picks → transfer directly. No radar step — the
    // invocation link already names the one Android, and swapping two covers flashed this screen.
    private enum Dest: Int, Identifiable { case sending; var id: Int { rawValue } }
    @State private var dest: Dest?
    /// The photo picker opens by itself the first time the clip lands here (user steer 2026-12-07).
    @State private var autoOpened = false
    /// "Keep sending" — reopen the picker once the transfer page has fully closed.
    @State private var reopenPicker = false

    /// Purpose: injects the App Clip's reverse provider without making SharedUI depend on AppClip-only code.
    /// Invocation: `ClipApp` supplies `AppClipReverseConnector`; previews/full-app callers may omit it.
    /// Contract: the closure is retained by the coordinator and invoked only after hotspot join.
    /// Verification: dependency wiring is covered by source tests; signed-device path is UNVERIFIED.
    init(invocation: Invocation, connectionProviderFactory: (() -> SendConnectionProvider)? = nil) {
        self.invocation = invocation
        _coord = StateObject(wrappedValue: ClipSendCoordinator(
            invocation: invocation,
            offersInstall: true,
            connectionProviderFactory: connectionProviderFactory
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            // airDropGlyph — LARGE AirDrop broadcast mark, centered, with the subtitle UNDER it
            // (user steer 2026-08-05: text below the icon, not overlaid).
            AirDropGlyph().frame(width: 220, height: 220)
            // subtitle — one-line hint under the icon (COINED, flagged: no O+ source for the chooser).
            Text("Send photos or videos")
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.helpUsage)
                .padding(.top, 20)
            Spacer()
            // chooseFilesButton — full-width blue capsule at the bottom; opens Apple's photo/video picker.
            if coord.state.needsNewTap {
                // tapAgainHint — grey centered line where the Send capsule was: this link's one-time
                // code is spent, so the picker would lead to a send that cannot connect.
                Text(OShareStrings.clipTapAgain)
                    .font(OShareFont.panelSubtitle)
                    .foregroundColor(OShareColor.helpUsage)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
            } else {
                OShareButton(OShareStrings.clipSend, fillWidth: true) { showPhotos = true }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoPicks, matching: .any(of: [.images, .videos]))
        // Present + start the send only AFTER the picker fully dismisses (showPhotos→false), to avoid the
        // present-while-dismissing SwiftUI flake; firing on showPhotos also re-triggers when the SAME items
        // are re-picked (onChange(photoPicks) would not) — fable review 2026-08-04.
        // After the picker dismisses with picks ("Add"), go straight to the transfer page and start the
        // send to the Android named in the link — the radar recipient picker was removed (2026-12-07).
        .onChange(of: showPhotos) { presenting in
            guard !presenting, !photoPicks.isEmpty else { return }
            coord.picked(photoPicks)
            dest = .sending
            Task { await coord.startSending() }
        }
        // Opens the picker as soon as the clip is on screen (.task runs after appear, so the
        // presentation isn't dropped). Cancelling the picker leaves "Choose files" as the fallback.
        .task {
            guard !autoOpened else { return }
            autoOpened = true
            showPhotos = true
        }
        .fullScreenCover(item: $dest, onDismiss: {
            if reopenPicker { reopenPicker = false; showPhotos = !coord.state.needsNewTap }
        }) { _ in
            ClipSendingHost(coord: coord, peerName: invocation.name, onClose: dismissSending,
                            onKeepSending: { reopenPicker = true; dismissSending() })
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

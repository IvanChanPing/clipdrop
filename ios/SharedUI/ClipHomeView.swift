// ClipHomeView.swift — ClipDrop SharedUI (App Clip entry chooser · user steer 2026-08-04)
//
// WHAT: the send start screen — "Ready to Send" in the approved option C look (2026-12-09). In the App
// Clip the photo picker opens by itself on arrival and this screen only shows behind it (its blue
// "Choose Photos" capsule reopens the picker). The full app (ParentApp, invocation mode=recv) shows it
// with autoOpenPicker=false and a white "Files" + blue "Photos" capsule pair. Picks go straight to the
// send screen (ClipSendingView). WHERE: ClipApp `.launched(inv)`; ParentApp `.send(inv)`.
// STATUS: compile-only until macOS CI; signed-device UI and PhotosPicker behavior remain UNVERIFIED.
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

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
    /// Picker opens by itself on arrival (the App Clip). The full app passes false and shows Files | Photos.
    private let autoOpenPicker: Bool
    /// Full app only: a "Files" capsule next to "Photos" (approved option C).
    private let showFilesButton: Bool
    @State private var showFiles = false

    init(invocation: Invocation, connectionProviderFactory: (() -> SendConnectionProvider)? = nil,
         autoOpenPicker: Bool = true, offersInstall: Bool = true, showFilesButton: Bool = false) {
        self.invocation = invocation
        self.autoOpenPicker = autoOpenPicker
        self.showFilesButton = showFilesButton
        _coord = StateObject(wrappedValue: ClipSendCoordinator(
            invocation: invocation,
            offersInstall: offersInstall,
            connectionProviderFactory: connectionProviderFactory
        ))
    }

    private var peer: String { invocation.name.isEmpty ? "Android" : invocation.name }

    // Approved option C "Ready to Send" (docs/design/ios-flows 02-app-connected.png): green "Connected to"
    // pill at the top, blue halo with an up arrow, "Ready to Send" + grey line, capsule button(s) at the
    // bottom. In the clip this only shows if the picker is closed; the button reopens it.
    var body: some View {
        ZStack {
            FlowBackground()
            VStack(spacing: 0) {
                // statusPill — top centre, green dot "Connected to Pixel 8".
                FlowStatusPill(text: "Connected to \(peer)").padding(.top, 12)
                Spacer()
                // readyHero — blue halo with up arrow, then title + line.
                FlowHalo(center: .upload)
                Text("Ready to Send").font(.system(size: 26, weight: .bold)).padding(.top, 24)
                Text("Choose photos, videos or files\nto send to \(peer).")
                    .font(.system(size: 16)).foregroundColor(.secondary)
                    .multilineTextAlignment(.center).padding(.top, 8)
                Spacer()
                if coord.state.needsNewTap {
                    // tapAgainHint — grey centered line where the buttons were: this link's one-time
                    // code is spent, so the picker would lead to a send that cannot connect.
                    Text(OShareStrings.clipTapAgain)
                        .font(.system(size: 15)).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24).padding(.bottom, 40)
                } else if showFilesButton {
                    // filesPhotosRow — white "Files" capsule + blue "Photos" capsule (full app).
                    HStack(spacing: 12) {
                        FlowCapsuleButton(title: "Files", systemImage: "folder", style: .secondary) { showFiles = true }
                        FlowCapsuleButton(title: "Photos", systemImage: "photo.on.rectangle") { showPhotos = true }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 28)
                } else {
                    // choosePhotosButton — full-width blue capsule; reopens Apple's photo/video picker.
                    FlowCapsuleButton(title: OShareStrings.clipSend) { showPhotos = true }
                        .padding(.horizontal, 20).padding(.bottom, 28)
                }
                // awarePairButton — small "Pair with Android" link under the buttons (Wi-Fi Aware iPhones only).
                if !coord.state.needsNewTap { ClipAwarePairButton() }
            }
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoPicks, matching: .any(of: [.images, .videos]))
        // Files (full app): the document picker hands back security-scoped URLs; the coordinator copies them.
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            coord.pickedFiles(urls)
            dest = .sending
            Task { await coord.startSending() }
        }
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
            guard autoOpenPicker, !autoOpened else { return }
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

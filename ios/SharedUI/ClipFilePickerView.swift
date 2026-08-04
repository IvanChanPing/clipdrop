// ClipFilePickerView.swift — ClipDrop SharedUI (App Clip file-picker page · user steer 2026-08-04)
//
// WHAT: the page shown after tapping "Choose files" on the chooser (ClipHomeView). O+-style: a
// "Select files to send" title + two side-by-side cards — "Photos or videos" (system PhotosPicker) and
// "Files" (system document picker). Picking either feeds ClipSendCoordinator and advances to the O+ send
// screen (OShareSendScreen) with the progress ring. WHY: the user asked for a BUILT file-picker page, not
// a straight jump to the system picker. FLAGGED: PhotosPicker is proven in an App Clip (memory); the
// "Files" .fileImporter (document picker) in a clip is UNVERIFIED — it compiles; runtime is device-gated.
// The card icons are iOS SF Symbols (photo/folder), not the exact O+ Apple-Photos/blue-folder art.
import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ClipFilePickerView: View {
    let invocation: Invocation
    @StateObject private var coord: ClipSendCoordinator
    @State private var photoPicks: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var started = false

    init(invocation: Invocation) {
        self.invocation = invocation
        _coord = StateObject(wrappedValue: ClipSendCoordinator(invocation: invocation, offersInstall: true))
    }

    var body: some View {
        Group {
            if started {
                // sendProgress — the O+ send screen: device tile + progress ring during transfer.
                OShareSendScreen(state: coord.state,
                                 onCancel: { coord.cancel() },
                                 onRetry: { Task { await coord.startSending() } })
            } else {
                VStack(spacing: 24) {
                    Spacer()
                    // selectFilesTitle — "Select files to send", 20pt semibold.
                    Text(OShareStrings.clipSelectFiles)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(OShareColor.shareAppText)
                    // pickerCards — two side-by-side cards: Photos or videos / Files.
                    HStack(spacing: 12) {
                        pickerCard(symbol: "photo.on.rectangle.angled",
                                   label: OShareStrings.clipPhotosOrVideos) { showPhotos = true }
                        pickerCard(symbol: "folder", label: OShareStrings.clipFiles) { showFiles = true }
                    }
                    .padding(.horizontal, 24)
                    Spacer()
                }
                .photosPicker(isPresented: $showPhotos, selection: $photoPicks,
                              matching: .any(of: [.images, .videos]))
                .onChange(of: photoPicks) { newPicks in
                    guard !newPicks.isEmpty else { return }
                    coord.picked(newPicks); start()
                }
                .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item],
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result, !urls.isEmpty { coord.pickedFiles(urls); start() }
                }
            }
        }
    }

    private func start() { guard !started else { return }; started = true; Task { await coord.startSending() } }

    // pickerCard — rounded card (cardSolid + cardStroke) with a centered SF Symbol + label; taps open a picker.
    private func pickerCard(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 34)).foregroundColor(OShareColor.primary)
                Text(label).font(OShareFont.panelSubtitle).foregroundColor(OShareColor.shareAppText)
            }
            .frame(maxWidth: .infinity).frame(height: 120)
            .background(
                RoundedRectangle(cornerRadius: 12).fill(OShareColor.cardSolid)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(OShareColor.cardStroke, lineWidth: OShareDim.tipCardStrokeWidth))
            )
        }
        .buttonStyle(.plain)
    }
}

struct ClipFilePickerView_Previews: PreviewProvider {
    static var previews: some View {
        ClipFilePickerView(invocation: Invocation(
            url: URL(string: "https://x/s?ssid=N&pass=p&host=h&port=1&code=c&name=Pixel")!)!)
    }
}

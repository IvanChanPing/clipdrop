// OShareReceiveScreen.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §4 · DECISIONS D-OQ4)
//
// WHAT: the iPhone RECEIVE screen (mode=send; full app, or clip receive-preview). The O+ share panel
// plus an incoming-offer sheet ("<sender> would like to send you N files…" with Accept/Decline), the
// sender's tile driving the §4 transfer state, and the "Receiving is not complete. Cancel receiving?"
// confirm dialog. Renders from OShareReceiveScreenState; all actions injected. Buttons are the real O+
// colorful capsule / plain OShareButton. The accept surface is the O+ receive.xml COUI ALERT DIALOG: a
// centered 164² thumbnail (receive_dialog_* dimens) + receive_ack_message + Decline/Accept on a 22pt
// coui_color_surface, over a scrim. FLAGGED: COUI dialog padding/side-margin/dim-amount are not in the
// decompile; the first-file thumbnail is Phase-D bytes (neutral iOS placeholder here).
// 2026-12-09 APPROVED iOS DESIGN (docs/design/ios-flows 09/10/11-recv-*.png): the page behind is now the
// glass-hero page — received photos as thumbnails ABOVE the halo, the halo's ring fills while receiving,
// title + grey line under it, red Cancel capsule while active. The default offer style is the dark
// banner at the top (FlowBanner): offer "ClipDrop · <sender> wants to send 3 photos" Decline | Accept →
// shrinks to "42% received · From <sender>" with a small ring + stop square → "ClipDrop Complete ·
// 3 photos received" Close | Open. Banner changes animate in from the top (easeOut tween, no physics).
// Test hooks: Accept/Decline button labels, title id "recvComplete" when done, "Disconnected" title.
// STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareReceiveScreen: View {
    /// How the incoming offer is shown (user steer 2026-12-08: try all three). popup = the O+ COUI alert
    /// dialog (original); sheet = bottom sheet, Accept under the thumb; banner = dark OShare-style
    /// heads-up card at the top (layout from the OnePlus Share confirm card: logo | title + subtitle |
    /// thumbnail, then Decline | Accept pills).
    public enum OfferStyle: String { case popup, sheet, banner }

    public let state: OShareReceiveScreenState
    public let offerStyle: OfferStyle
    public let onBack: () -> Void
    public let onAccept: () -> Void
    public let onDecline: () -> Void
    public let onRequestCancel: () -> Void
    public let onConfirmCancel: () -> Void
    public let onDismissCancel: () -> Void
    /// Small thumbnails of the received photos (first 3), produced by the coordinator after each file.
    public let thumbnails: [UIImage]
    /// "Open" on the complete banner (nil hides the pill). Wired by the saving flow.
    public let onOpen: (() -> Void)?
    /// Clip-only saving flow (2026-12-09): "Save" opens the share sheet (Save to Files); `saved` swaps it for a
    /// "Saved" note; `onGetApp` shows the polite "Get ClipDrop to save straight to Photos" link. nil = hidden.
    public let onSave: (() -> Void)?
    public let saved: Bool
    /// Files closed without iOS confirming the copy: show the "you'll find your photos in the Files app" hint.
    public let saveHint: Bool
    public let onGetApp: (() -> Void)?
    /// Clip only: "Open Files" in the after-save guide (opens the Files app). nil hides the button.
    public let onOpenFiles: (() -> Void)?
    /// True when Open Files lands in the folder the photos were saved to (confirmed save): step 2 is "Tap a photo".
    /// False (iOS reported "cancelled", folder unknown): Files opens on Recents, so step 2 says where to go.
    public let guideOpensFolder: Bool
    /// Measured height of the top banner, so the page never slides under it (see bannerClearance).
    @State private var bannerHeight: CGFloat = 0

    public init(state: OShareReceiveScreenState,
                offerStyle: OfferStyle = .banner,
                thumbnails: [UIImage] = [],
                onBack: @escaping () -> Void = {},
                onAccept: @escaping () -> Void = {},
                onDecline: @escaping () -> Void = {},
                onRequestCancel: @escaping () -> Void = {},
                onConfirmCancel: @escaping () -> Void = {},
                onDismissCancel: @escaping () -> Void = {},
                onOpen: (() -> Void)? = nil,
                onSave: (() -> Void)? = nil, saved: Bool = false, saveHint: Bool = false,
                onGetApp: (() -> Void)? = nil,
                onOpenFiles: (() -> Void)? = nil,
                guideOpensFolder: Bool = false) {
        self.state = state; self.offerStyle = offerStyle; self.onBack = onBack; self.onAccept = onAccept; self.onDecline = onDecline
        self.onRequestCancel = onRequestCancel; self.onConfirmCancel = onConfirmCancel
        self.onDismissCancel = onDismissCancel
        self.thumbnails = thumbnails; self.onOpen = onOpen
        self.onSave = onSave; self.saved = saved; self.saveHint = saveHint; self.onGetApp = onGetApp
        self.onOpenFiles = onOpenFiles
        self.guideOpensFolder = guideOpensFolder
    }

    // — derived text / looks for the page and banner —
    private var sender: String {
        if let s = state.offer?.sender, !s.isEmpty { return s }
        if case .deviceList(_, let other) = state.panel.panel, let n = other.first?.name, !n.isEmpty { return n }
        return "Android"
    }
    /// items — "3 photos" / "2 videos" / "3 files" (state.itemKind: the link's kind, then the real types at DONE).
    private var items: String { state.fileCount > 0 ? flowItemCount(state.fileCount, state.itemKind) : state.itemKind.rawValue }
    private var sizeText: String {
        state.totalBytes > 0 ? ByteCountFormatter.string(fromByteCount: state.totalBytes, countStyle: .file) : ""
    }
    private var isActive: Bool { [.pending, .connecting, .canceling].contains(state.transfer) || isReceiving }
    private var isDone: Bool { state.transfer == .done }
    private var isFailed: Bool { state.transfer == .canceled || state.transfer == .disconnected }

    /// Which banner is up — also the animation key so each change slides in from the top.
    private enum BannerKind: Equatable { case none, offer, progress, complete }
    private var bannerKind: BannerKind {
        if state.offer != nil { return offerStyle == .banner ? .offer : .none }
        if isDone { return .complete }
        if isActive { return .progress }
        return .none
    }

    public var body: some View {
        ZStack(alignment: .top) {
            FlowBackground()
            page
            banner
                .background(GeometryReader { g in
                    Color.clear.preference(key: BannerHeightKey.self, value: g.size.height)
                })
                .padding(.top, 6)
                .transition(FlowMotion.bannerTransition)
                .id(bannerKind)
            if let offer = state.offer {
                switch offerStyle {
                case .popup:
                    // scrim behind the alert dialog. FLAGGED: COUI dialog dim amount not extracted (40% std).
                    Color.black.opacity(0.4).ignoresSafeArea()
                    offerDialog(offer).frame(maxWidth: .infinity, maxHeight: .infinity)
                case .sheet:
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 0) { Spacer(minLength: 0); offerSheet(offer) }
                        .ignoresSafeArea(edges: .bottom)
                case .banner:
                    // The offer banner is drawn by `banner` above (no scrim: the page stays visible).
                    EmptyView()
                }
            }
        }
        .animation(FlowMotion.bannerIn, value: bannerKind)
        .onPreferenceChange(BannerHeightKey.self) { bannerHeight = $0 }
        // cancelConfirmDialog — "Receiving is not complete. Cancel receiving?" + Continue / Cancel.
        .confirmationDialog(OShareStrings.receiveCancelTitle,
                            isPresented: Binding(get: { state.showCancelConfirm },
                                                 set: { if !$0 { onDismissCancel() } }),
                            titleVisibility: .visible) {
            Button(OShareStrings.receiveContinue, role: .cancel, action: onDismissCancel)
            Button(OShareStrings.receiveCancel, role: .destructive, action: onConfirmCancel)
        }
    }

    /// The offer sentence shared by popup and sheet (no-name wording until file names are known).
    private func offerMessage(_ offer: OShareReceiveScreenState.Offer) -> String {
        OShareStrings.formatted(offer.firstFile.isEmpty ? OShareStrings.receiveAckMessageNoName
                                                        : OShareStrings.receiveAckMessageOne,
                                offer.sender, offer.firstFile, "\(offer.count)", "\(offer.count)")
    }

    /// thumbnail — neutral iOS "photo" placeholder until the first-file preview exists (flagged above).
    private func offerThumb(_ size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
            .fill(OShareColor.backgroundProgress)
            .frame(width: size, height: size)
            .overlay(Image(systemName: "photo")
                        .font(.system(size: size * 0.3))
                        .foregroundColor(OShareColor.helpUsage))
    }

    // offerSheet — bottom sheet: grabber, thumbnail, offer sentence, full-width Accept then Decline.
    private func offerSheet(_ offer: OShareReceiveScreenState.Offer) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(OShareColor.backgroundProgress)
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 18)
            offerThumb(120)
            Text(offerMessage(offer))
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(OShareColor.dialogContentText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            VStack(spacing: 10) {
                OShareButton(OShareStrings.accept, fillWidth: true, action: onAccept)
                OShareButton(OShareStrings.decline, kind: .gray, fillWidth: true, action: onDecline)
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(OShareColor.dialogSurface)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    // receivePage — the glass-hero page behind the banner: thumbnails row, halo (ring while receiving,
    // green check when done, grey ✕/! when stopped), bold title + grey line, red Cancel capsule while active,
    // blue Done capsule once stopped (so a failed receive is never a dead end).
    private var page: some View {
        // Fits → the centred layout; too tall (the after-save guide on a phone this size) → the same content in a
        // scroll view, so nothing is pushed off the bottom (ViewThatFits picks the first child that fits).
        ViewThatFits(in: .vertical) {
            pageStack
            ScrollView(.vertical, showsIndicators: false) { pageStack }
        }
    }

    /// Room the page must keep below its 110pt top inset so it never slides under the banner (banner 6pt from the
    /// top + its measured height + a 12pt gap). The complete banner with two pills is ~125pt, so 110 alone let the
    /// guide's tall page put the thumbnails under it (hand run 48314083219). 0 when no banner is up.
    private var bannerClearance: CGFloat { bannerHeight > 0 ? max(0, 6 + bannerHeight + 12 - 110) : 0 }

    private var pageStack: some View {
        VStack(spacing: 0) {
            Spacer(minLength: bannerClearance)
            FlowThumbStrip(images: thumbnails, slots: min(max(state.fileCount, 1), 3),
                           dimmed: !(isReceiving || isDone))
                .padding(.bottom, 30)
            FlowHalo(center: haloCenter, progress: isReceiving ? state.transfer.ringProgress : nil)
            Text(pageTitle)
                .font(.system(size: 26, weight: .bold))
                .multilineTextAlignment(.center)
                .padding(.top, 24)
                .accessibilityIdentifier(isDone ? "recvComplete" : "recvTitle")
            Text(pageDetail)
                .font(.system(size: 16)).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            Spacer(minLength: 0)
            if state.offer == nil && isActive {
                // cancelCapsule — white frosted capsule with red "Cancel"; asks before stopping.
                FlowCapsuleButton(title: OShareStrings.receiveCancel, style: .destructive, action: onRequestCancel)
                    .padding(.horizontal, 20).padding(.bottom, 28)
            } else if state.offer == nil && isDone && onSave != nil {
                // saveCapsule (2026-12-09, user-approved wording): before saving, "Save to Files" + "Get the full app"
                // side by side. After the Files screen closes (confirmed or not — iOS can report "cancelled" after
                // saving), the guide: where the photos are, 3 steps to get them into Photos, a big "Open Files".
                VStack(spacing: 14) {
                    if saved || saveHint {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                                Text("Photos saved to the Files app")
                            }
                            .font(.system(size: 17, weight: .semibold))
                            .accessibilityIdentifier("recvSaved")
                            Text("They're not in your Photos yet. To add them:")
                                .font(.system(size: 15))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("1. Tap **Open Files** below")
                                if guideOpensFolder {
                                    Text("2. Tap a photo")
                                } else {
                                    Text("2. Tap **Browse**, then the folder you picked")
                                }
                                Text("3. Tap **Share** (the square with an arrow), then **Save Image**")
                            }
                            .font(.system(size: 15))
                            // Full height for the wrapped steps: CI shot 14 cut step 3 to "th…" (parent offered too
                            // little height; fixedSize vertical = Apple's ideal-height counter-proposal).
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("recvSaveGuide")
                        if let onOpenFiles {
                            FlowCapsuleButton(title: "Open Files", systemImage: "folder", action: onOpenFiles)
                                .accessibilityIdentifier("recvOpenFiles")
                        }
                        if let onSave {
                            // Real-cancel case: the user closed Files without saving, so let them try again.
                            Button(action: onSave) {
                                Text("Save to Files again").font(.system(size: 15, weight: .medium))
                            }
                            .accessibilityIdentifier("recvSaveAgain")
                        }
                        if let onGetApp {
                            Button(action: onGetApp) {
                                Text("Get ClipDrop to save them straight to Photos")
                                    .font(.system(size: 15, weight: .medium))
                            }
                            .accessibilityIdentifier("recvGetApp")
                        }
                    } else if let onSave {
                        HStack(spacing: 12) {
                            FlowCapsuleButton(title: "Save to Files", action: onSave)
                                .accessibilityIdentifier("recvSave")
                            if let onGetApp {
                                FlowCapsuleButton(title: "Get the full app", style: .secondary, action: onGetApp)
                                    .accessibilityIdentifier("recvGetApp")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 28)
            } else if state.offer == nil && isFailed {
                // closeCapsule — blue "Done" after a cancelled / dropped receive.
                FlowCapsuleButton(title: OShareStrings.done, action: onBack)
                    .padding(.horizontal, 20).padding(.bottom, 28)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 110)   // room for the banner at the top
    }

    private var haloCenter: FlowHaloCenter {
        if isDone { return .success }
        if state.transfer == .canceled { return .failed("xmark") }
        if state.transfer == .disconnected { return .failed("exclamationmark") }
        return .phone
    }

    private var pageTitle: String {
        if state.offer != nil { return sender }
        switch state.transfer {
        case .done: return "\(items.prefix(1).uppercased())\(items.dropFirst()) received"
        case .receiving: return "Receiving from \(sender)"
        case .canceling: return OShareStrings.canceling
        case .canceled: return OShareStrings.canceled
        case .disconnected: return OShareStrings.disconnected
        default: return "Connecting to \(sender)"
        }
    }

    private var pageDetail: String {
        if state.offer != nil {
            return sizeText.isEmpty ? "wants to share \(items)" : "wants to share \(items) · \(sizeText)"
        }
        switch state.transfer {
        case .done: return "from \(sender) · saved in ClipDrop"
        case .receiving: return state.transfer.statusText
        case .disconnected: return "The transfer stopped before it finished."
        case .canceled, .canceling: return ""
        default: return "Stay on this page."
        }
    }

    // banner — dark rounded card at the top (approved Live-Activity look). Three versions: the offer with
    // Decline | Accept, the slim progress banner with a small ring + stop square (tap = cancel), and the
    // complete banner with Close | Open.
    @ViewBuilder private var banner: some View {
        switch bannerKind {
        case .offer:
            FlowBanner(title: OShareStrings.panelTitle,
                       subtitle: "\(sender) wants to send \(items)",
                       trailing: { bannerThumb },
                       leftPill: (OShareStrings.decline, onDecline),
                       rightPill: (OShareStrings.accept, onAccept))
        case .progress:
            FlowBanner(title: state.transfer.statusText.isEmpty ? OShareStrings.connecting : state.transfer.statusText,
                       subtitle: "From \(sender)",
                       trailing: {
                           Button(action: onRequestCancel) { FlowSmallRing(progress: state.transfer.ringProgress) }
                               .buttonStyle(.plain)
                               .accessibilityLabel(OShareStrings.receiveCancel)
                       })
        case .complete:
            FlowBanner(title: "\(OShareStrings.panelTitle) Complete",
                       subtitle: "\(items.prefix(1).uppercased())\(items.dropFirst()) received",
                       trailing: {
                           Image(systemName: "checkmark.circle")
                               .font(.system(size: 30, weight: .semibold)).foregroundColor(.green)
                       },
                       leftPill: ("Close", onBack),
                       rightPill: onOpen.map { (title: "Open", action: $0) }
                           ?? (saved ? nil : onSave.map { (title: "Save", action: $0) }))
        case .none:
            EmptyView()
        }
    }

    // bannerThumb — small rounded square at the banner's right: first received photo, else a blue tile.
    @ViewBuilder private var bannerThumb: some View {
        if let first = thumbnails.first {
            Image(uiImage: first).resizable().scaledToFill()
                .frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.47, green: 0.75, blue: 1), Color(red: 0.18, green: 0.44, blue: 0.84)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 42, height: 42)
                .overlay(Image(systemName: "photo").foregroundColor(.white.opacity(0.9)))
        }
    }

    private var isReceiving: Bool { if case .receiving = state.transfer { return true }; return false }

    /// Tallest banner currently drawn (old and new can overlap during the slide).
    private struct BannerHeightKey: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
    }

    // offerDialog — the O+ receive-ack COUI alert dialog: receive.xml 164² thumbnail + receive_ack_message
    // + Decline/Accept, centered on a 22pt coui_color_surface.
    private func offerDialog(_ offer: OShareReceiveScreenState.Offer) -> some View {
        VStack(spacing: 0) {
            // thumbnail — receive.xml 164² centered image, 24pt below (receive_dialog_* dimens). The real
            // first-file preview is Phase-D bytes; a neutral iOS "photo" placeholder stands in (flagged).
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(OShareColor.backgroundProgress)
                .frame(width: OShareDim.receiveThumbSize, height: OShareDim.receiveThumbSize)
                .overlay(Image(systemName: "photo")
                            .font(.system(size: 44))
                            .foregroundColor(OShareColor.helpUsage))
                .padding(.bottom, OShareDim.receiveThumbMarginBottom)
            // offerMessage — receive_ack_message_one, coui_alert_dialog_content_text_color.
            Text(OShareStrings.formatted(offer.firstFile.isEmpty ? OShareStrings.receiveAckMessageNoName
                                                                 : OShareStrings.receiveAckMessageOne,
                                         offer.sender, offer.firstFile,
                                         "\(offer.count)", "\(offer.count)"))
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.dialogContentText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 20)
            HStack(spacing: 12) {
                // declineButton — borderless O+ button (receive_ack_negative).
                OShareButton(OShareStrings.decline, kind: .plain, fillWidth: true, action: onDecline)
                // acceptButton — colorful O+ capsule (receive_ack_positive).
                OShareButton(OShareStrings.accept, fillWidth: true, action: onAccept)
            }
        }
        .padding(24)                                     // FLAGGED: COUI dialog content padding not extracted
        .background(
            RoundedRectangle(cornerRadius: OShareDim.dialogCornerRadius, style: .continuous)
                .fill(OShareColor.dialogSurface)
        )
        .padding(.horizontal, 40)                        // FLAGGED: COUI dialog side margin not extracted
    }
}

struct OShareReceiveScreen_Previews: PreviewProvider {
    static var previews: some View {
        let sender = OShareDeviceTileState(id: "s", name: "Pixel 8", glyphAsset: "icon_mobile")
        let panel = OSharePanelViewState(title: OShareStrings.iosAppName,
                                         localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                                         panel: .deviceList(my: [], other: [sender]))
        let offer = OShareReceiveScreenState.Offer(sender: "Ivan", firstFile: "IMG_0001.jpg",
                                                   count: 3, totalBytes: 12_345_678, kind: .photos)
        return Group {
            OShareReceiveScreen(state: .init(panel: panel, offer: offer)).preferredColorScheme(.light)
            OShareReceiveScreen(state: .init(
                panel: OSharePanelViewState(title: OShareStrings.iosAppName,
                    localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                    panel: .deviceList(my: [], other: [OShareDeviceTileState(id: "s", name: "Pixel 8",
                        glyphAsset: "icon_mobile", transfer: .receiving(percent: 42))])),
                transfer: .receiving(percent: 42))).preferredColorScheme(.dark)
        }
    }
}

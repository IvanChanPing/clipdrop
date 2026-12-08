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

    public init(state: OShareReceiveScreenState,
                offerStyle: OfferStyle = .popup,
                onBack: @escaping () -> Void = {},
                onAccept: @escaping () -> Void = {},
                onDecline: @escaping () -> Void = {},
                onRequestCancel: @escaping () -> Void = {},
                onConfirmCancel: @escaping () -> Void = {},
                onDismissCancel: @escaping () -> Void = {}) {
        self.state = state; self.offerStyle = offerStyle; self.onBack = onBack; self.onAccept = onAccept; self.onDecline = onDecline
        self.onRequestCancel = onRequestCancel; self.onConfirmCancel = onConfirmCancel
        self.onDismissCancel = onDismissCancel
    }

    public var body: some View {
        ZStack {
            OSharePanelSheet {
                OShareSharePanel(state: state.panel, onBack: onBack)
                // Only while a transfer is under way — not after Done / Canceled / Disconnected.
                if state.offer == nil, [.pending, .connecting].contains(state.transfer) || isReceiving {
                    // cancelReceiveButton — plain O+ button shown during an accepted transfer.
                    OShareButton(OShareStrings.cancel, kind: .plain, action: onRequestCancel)
                        .padding(.horizontal, OShareDim.tipsContainerMargin)
                        .padding(.bottom, OShareDim.tipsContainerMarginBottom)
                }
            }
            if let offer = state.offer {
                switch offerStyle {
                case .popup:
                    // scrim behind the alert dialog. FLAGGED: COUI dialog dim amount not extracted (40% std).
                    Color.black.opacity(0.4).ignoresSafeArea()
                    offerDialog(offer)
                case .sheet:
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 0) { Spacer(minLength: 0); offerSheet(offer) }
                        .ignoresSafeArea(edges: .bottom)
                case .banner:
                    // No scrim: the clip's screen stays visible under the heads-up card.
                    VStack(spacing: 0) { offerBanner(offer); Spacer(minLength: 0) }
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                }
            }
        }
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

    // offerBanner — OShare heads-up card: dark grey (#2C2C2E), blue logo, white title, grey subtitle,
    // thumbnail on the right, then a grey Decline pill and a blue (#00A1FF) Accept pill.
    private func offerBanner(_ offer: OShareReceiveScreenState.Offer) -> some View {
        let cardBlue = Color(red: 0, green: 0xA1 / 255.0, blue: 1)
        return VStack(spacing: 14) {
            HStack(spacing: 11) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(cardBlue)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(OShareStrings.panelTitle)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text(OShareStrings.formatted(OShareStrings.receiveBannerSubtitle, "\(offer.count)", offer.sender))
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.62))
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                offerThumb(44)
            }
            HStack(spacing: 10) {
                bannerPill(OShareStrings.decline, fill: Color.white.opacity(0.16), action: onDecline)
                bannerPill(OShareStrings.accept, fill: cardBlue, action: onAccept)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(red: 0x2C / 255.0, green: 0x2C / 255.0, blue: 0x2E / 255.0))
        )
        .shadow(color: .black.opacity(0.25), radius: 12, y: 6)
    }

    private func bannerPill(_ title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
    }

    private var isReceiving: Bool { if case .receiving = state.transfer { return true }; return false }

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
                                                   count: 3, totalBytes: 12_345_678)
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

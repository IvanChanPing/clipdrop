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
    public let state: OShareReceiveScreenState
    public let onBack: () -> Void
    public let onAccept: () -> Void
    public let onDecline: () -> Void
    public let onRequestCancel: () -> Void
    public let onConfirmCancel: () -> Void
    public let onDismissCancel: () -> Void

    public init(state: OShareReceiveScreenState,
                onBack: @escaping () -> Void = {},
                onAccept: @escaping () -> Void = {},
                onDecline: @escaping () -> Void = {},
                onRequestCancel: @escaping () -> Void = {},
                onConfirmCancel: @escaping () -> Void = {},
                onDismissCancel: @escaping () -> Void = {}) {
        self.state = state; self.onBack = onBack; self.onAccept = onAccept; self.onDecline = onDecline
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
                // scrim behind the alert dialog. FLAGGED: COUI dialog dim amount not extracted (40% std).
                Color.black.opacity(0.4).ignoresSafeArea()
                offerDialog(offer)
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

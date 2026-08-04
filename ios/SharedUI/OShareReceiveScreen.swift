// OShareReceiveScreen.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §4 · DECISIONS D-OQ4)
//
// WHAT: the iPhone RECEIVE screen (mode=send; full app, or clip receive-preview). The O+ share panel
// plus an incoming-offer sheet ("<sender> would like to send you N files…" with Accept/Decline), the
// sender's tile driving the §4 transfer state, and the "Receiving is not complete. Cancel receiving?"
// confirm dialog. Renders from OShareReceiveScreenState; all actions injected. Buttons are the real O+
// colorful capsule / plain OShareButton. GAP-3: O+ did not expose a layout for this accept sheet, so
// the strings are verbatim but the sheet GEOMETRY is O+-styled (flagged, not pixel-extracted).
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
        VStack(spacing: 20) {
            OShareSharePanel(state: state.panel, onBack: onBack)
            if let offer = state.offer {
                offerSheet(offer)
                    .padding(.horizontal, OShareDim.tipsContainerMargin)   // O+ 16pt side margin
            } else if state.transfer != .idle {
                // cancelReceiveButton — plain O+ button shown during an accepted transfer.
                OShareButton(OShareStrings.cancel, kind: .plain, action: onRequestCancel)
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

    // offerSheet — the incoming-offer card: the receive_ack_message_one line + Decline / Accept buttons.
    private func offerSheet(_ offer: OShareReceiveScreenState.Offer) -> some View {
        VStack(spacing: 16) {
            // offerMessage — "<sender>" would like to send you N files including "<first>". N files in total
            Text(OShareStrings.formatted(OShareStrings.receiveAckMessageOne,
                                         offer.sender, offer.firstFile,
                                         "\(offer.count)", "\(offer.count)"))
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.shareAppText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                // declineButton — plain O+ button.
                OShareButton(OShareStrings.decline, kind: .plain, fillWidth: true, action: onDecline)
                // acceptButton — colorful O+ capsule.
                OShareButton(OShareStrings.accept, fillWidth: true, action: onAccept)
            }
        }
        .padding(OShareDim.tipCardPadding)
        .background(
            RoundedRectangle(cornerRadius: OShareDim.tipCardCornerRadius)
                .fill(OShareColor.cardSolid)
                .overlay(RoundedRectangle(cornerRadius: OShareDim.tipCardCornerRadius)
                    .stroke(OShareColor.cardStroke, lineWidth: OShareDim.tipCardStrokeWidth))
        )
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

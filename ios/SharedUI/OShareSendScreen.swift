// OShareSendScreen.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1/§2/§4/§5 · DECISIONS D-OQ1/D-OQ2)
//
// WHAT: the App Clip / full-app SEND screen (iPhone sends, mode=recv). The O+ share panel (its device
// list holds the ONE Android receiver tile, whose status is the §4 state machine) plus the clip's
// photo-pick affordance and the on-screen "Start sending" commit (Route 3 — the on-screen equivalent
// of the second NFC tap) with the "hold near" hint under it, cancel while transferring, and the
// install-offer card after a completed send. Renders from OShareSendScreenState; all actions injected.
// NOTE: the area BELOW the panel (photo pick + send button) is clip-specific — O+'s own share.xml has
// no in-clip picker/send button (O+ picks files in the host app and taps the tile), so its vertical
// spacing uses the O+ 16pt side margin + small layout gaps, flagged (no O+ token for this region).
// Buttons are the real O+ colorful capsule (OShareButton). STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareSendScreen: View {
    public let state: OShareSendScreenState
    public let onBack: () -> Void
    public let onChoosePhotos: () -> Void
    public let onStartSending: () -> Void
    public let onCancel: () -> Void
    public let onRetry: () -> Void
    public let onHowToInstall: () -> Void

    public init(state: OShareSendScreenState,
                onBack: @escaping () -> Void = {},
                onChoosePhotos: @escaping () -> Void = {},
                onStartSending: @escaping () -> Void = {},
                onCancel: @escaping () -> Void = {},
                onRetry: @escaping () -> Void = {},
                onHowToInstall: @escaping () -> Void = {}) {
        self.state = state; self.onBack = onBack; self.onChoosePhotos = onChoosePhotos
        self.onStartSending = onStartSending; self.onCancel = onCancel
        self.onRetry = onRetry; self.onHowToInstall = onHowToInstall
    }

    public var body: some View {
        OSharePanelSheet {
            OShareSharePanel(state: state.panel, onBack: onBack)

            VStack(spacing: 12) {
                // photoPickButton — plain O+ button: "Choose photos" / "N selected".
                OShareButton(state.pickedCount == 0
                                ? OShareStrings.clipChoosePhotos
                                : OShareStrings.formatted(OShareStrings.clipPhotosSelected, "\(state.pickedCount)"),
                             kind: .plain, action: onChoosePhotos)

                primaryAction
            }
            .padding(.horizontal, OShareDim.tipsContainerMargin)
            .padding(.bottom, OShareDim.tipsContainerMarginBottom)   // sheet bottom inset
        }
    }

    @ViewBuilder private var primaryAction: some View {
        switch state.phase {
        case .launched, .picking:
            // startSendingButton — colorful capsule, disabled until photos are picked.
            OShareButton(OShareStrings.startSending, fillWidth: true,
                         isEnabled: state.pickedCount > 0, action: onStartSending)
        case .ready:
            VStack(spacing: 6) {
                OShareButton(OShareStrings.startSending, fillWidth: true, action: onStartSending)
                // tapAgainHint — O+-styled "Hold near the other device to send" (Route-0/3 GO cue).
                Text(OShareStrings.clipTapAgainHint)
                    .font(OShareFont.tips)
                    .foregroundColor(OShareColor.helpUsage)
            }
        case .transferring:
            VStack(spacing: 6) {
                if state.waitingForSecondTap {
                    // tapAgainHint — shown while blocked on the held HELLO reply (Route-0 second tap).
                    Text(OShareStrings.clipTapAgainHint)
                        .font(OShareFont.tips)
                        .foregroundColor(OShareColor.helpUsage)
                }
                // cancelButton — plain O+ button; aborts the in-flight send.
                OShareButton(OShareStrings.cancel, kind: .plain, action: onCancel)
            }
        case .done:
            if state.showInstallOffer {
                OShareInstallOfferCard(onHowToInstall: onHowToInstall)
            }
        case .failed:
            // retryButton — colorful capsule; re-runs the send.
            OShareButton(OShareStrings.clipTryAgain, fillWidth: true, action: onRetry)
        }
    }
}

struct OShareSendScreen_Previews: PreviewProvider {
    static var previews: some View {
        let receiver = OShareDeviceTileState(id: "a", name: "Pixel 8", glyphAsset: "icon_mobile",
                                             transfer: .receiving(percent: 42))
        let panel = OSharePanelViewState(title: OShareStrings.sendToIPhone,
                                         localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                                         panel: .deviceList(my: [receiver], other: []))
        return Group {
            OShareSendScreen(state: .init(panel: panel, pickedCount: 3, phase: .ready))
                .preferredColorScheme(.light)
            OShareSendScreen(state: .init(panel: panel, pickedCount: 3, phase: .transferring,
                                          waitingForSecondTap: true)).preferredColorScheme(.dark)
        }
    }
}

// OShareInstallOfferCard.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · docs/DECISIONS.md D-OQ4/D-OQ6)
//
// WHAT: the "install the full app" card — shown by the clip after a send completes, and (receive case)
// as the "Install ClipDrop to keep these" offer. Uses the verbatim O+ install strings. WHERE: end of
// OShareSendScreen (post-success) and the clip receive-preview. WHY: the durable-install affordance
// (the real install is the target's StoreKit appStoreOverlay — Phase D; this is the visual card).
// Card is drawn from the card_bg tokens (same family as OShareTipCard). STATUS: compile-only.
import SwiftUI

public struct OShareInstallOfferCard: View {
    public let appName: String
    public let onHowToInstall: () -> Void

    public init(appName: String = "ClipDrop", onHowToInstall: @escaping () -> Void = {}) {
        self.appName = appName; self.onHowToInstall = onHowToInstall
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // installTitle — "Install \"ClipDrop\" on iPhone" (ios_intro_title2), 18sp medium (IntroTitleStyle).
            Text(OShareStrings.formatted(OShareStrings.introTitle2, appName))
                .font(OShareFont.introTitle)
                .foregroundColor(OShareColor.shareAppText)
            // installWhy — ios_intro_content3, 14sp helpUsage.
            Text(OShareStrings.introContent3)
                .font(OShareFont.panelSubtitle)
                .foregroundColor(OShareColor.helpUsage)
                .fixedSize(horizontal: false, vertical: true)
            // howToInstallLink — "How to install?", tipsClick colour.
            Button(action: onHowToInstall) {
                Text(OShareStrings.howToInstall)
                    .font(OShareFont.tips)
                    .foregroundColor(OShareColor.tipsClick)
                    .frame(minHeight: 44)                 // >=44pt tap target (iOS HIG)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(OShareDim.tipCardPadding)
        .background(
            RoundedRectangle(cornerRadius: OShareDim.tipCardCornerRadius)
                .fill(OShareColor.cardSolid)
                .overlay(
                    RoundedRectangle(cornerRadius: OShareDim.tipCardCornerRadius)
                        .stroke(OShareColor.cardStroke, lineWidth: OShareDim.tipCardStrokeWidth)
                )
        )
    }
}

struct OShareInstallOfferCard_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OShareInstallOfferCard().preferredColorScheme(.light)
            OShareInstallOfferCard().preferredColorScheme(.dark)
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}

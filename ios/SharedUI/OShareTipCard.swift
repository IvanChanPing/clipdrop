// OShareTipCard.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §3 view_single_tap_with_apple)
//
// WHAT: the O+ "iPhone not found?" tip card — a rounded card (natively drawn from card tokens, not the
// card_bg PDF) with a leading iOS icon, a title, and a trailing info icon. WHERE: below the tips row in
// OShareTipsContainer when a tip is shown. WHY: exact O+ tip card. The 8pt title paddingStart is a
// layout literal (UX_SOURCE §3), not a named dimen. STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareTipCard: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            // tipCardLeadingIcon — tips_icon_ios, 20pt.
            Image("tips_icon_ios")
                .resizable().scaledToFit()
                .frame(width: OShareDim.tipCardIconSize, height: OShareDim.tipCardIconSize)
            // tipCardTitle — "iPhone not found?", TipsTitleStyle 14sp, shareAppText, single line, 8pt lead.
            Text(OShareStrings.iphoneNotFound)
                .font(OShareFont.tipTitle)
                .foregroundColor(OShareColor.shareAppText)
                .lineLimit(1)
                .padding(.leading, 8)          // §3 layout literal (paddingStart 8dp)
            Spacer(minLength: 0)
            // tipCardTrailingIcon — tips_icon_info, 20pt.
            Image("tips_icon_info")
                .resizable().scaledToFit()
                .frame(width: OShareDim.tipCardIconSize, height: OShareDim.tipCardIconSize)
        }
        .padding(OShareDim.tipCardPadding)
        // cardBackground — card_bg drawable drawn from tokens: cardSolid fill + cardStroke 0.33pt border,
        // 8pt corner radius.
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

struct OShareTipCard_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OShareTipCard().preferredColorScheme(.light)
            OShareTipCard().preferredColorScheme(.dark)
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}

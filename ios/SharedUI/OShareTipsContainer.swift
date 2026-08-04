// OShareTipsContainer.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1c tips_container)
//
// WHAT: the pinned-bottom tips row of the O+ share panel — a "Device not found?" hint with an optional
// trailing "Quick guide" link, and an optional tip card below it. WHERE: bottom of OShareSharePanel.
// WHY: exact O+ tips container. Renders from OShareTipsState (link + card hidden by default).
// FLAGGED STAND-IN: the "Quick guide" link uses tips 12sp — UX_SOURCE §1c extracted only tips_click's
// COLOUR, not its text size/style. STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareTipsContainer: View {
    public let state: OShareTipsState
    public let onQuickGuide: () -> Void

    public init(state: OShareTipsState, onQuickGuide: @escaping () -> Void = {}) {
        self.state = state; self.onQuickGuide = onQuickGuide
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                // tipsHint — "Device not found?", 12sp, helpUsage, 16pt paddingStart, 8pt top/bottom.
                Text(OShareStrings.deviceNotFound)
                    .font(OShareFont.tips)
                    .foregroundColor(OShareColor.helpUsage)
                    .padding(.leading, OShareDim.tipsHintMargin)
                    .padding(.vertical, OShareDim.tipsHintPadding)
                Spacer(minLength: 0)
                // tipsClickLink — "Quick guide", tipsClick colour, aligned trailing, hidden by default.
                if state.showQuickGuide {
                    Button(action: onQuickGuide) {
                        Text(OShareStrings.quickGuide)
                            .font(OShareFont.tips)
                            .foregroundColor(OShareColor.tipsClick)
                            .frame(minHeight: 44)          // >=44pt tap target (iOS HIG)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            // tipCardSlot — view_single_tap_with_apple, shown only when the tip card flag is set.
            if state.showTipCard {
                OShareTipCard()
            }
        }
        .padding(.horizontal, OShareDim.tipsContainerMargin)
        .padding(.bottom, OShareDim.tipsContainerMarginBottom)
    }
}

struct OShareTipsContainer_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OShareTipsContainer(state: .init()).preferredColorScheme(.light)
            OShareTipsContainer(state: .init(showQuickGuide: true, showTipCard: true))
                .preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}

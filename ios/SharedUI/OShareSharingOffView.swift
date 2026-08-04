// OShareSharingOffView.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1b view_close)
//
// WHAT: the "sharing is off" content state of the O+ share panel — the closed icon over a 220pt-wide
// "Turn on sharing" button. WHERE: OShareContentArea's `.sharingOff` case. WHY: exact O+ closed state.
// NOTE: UX_SOURCE §1b lists a closed-state message with the content-title style but does not name a
// distinct string, so this renders icon + CTA button only; the button copy IS the CTA. Two more
// flagged stand-ins on the button: the label uses contentTitle 16sp and .borderedProminent (system
// tint) — couiButtonColorfulDefaultStyle's text size/colour + fill were not extracted. Flagged, not
// invented. STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareSharingOffView: View {
    public let onTurnOnSharing: () -> Void
    public init(onTurnOnSharing: @escaping () -> Void) { self.onTurnOnSharing = onTurnOnSharing }

    public var body: some View {
        VStack(spacing: 0) {
            // closedIcon — oshare_has_closed drawable at 161×115pt (scan_width×scan_height).
            Image("oshare_has_closed")
                .resizable().scaledToFit()
                .frame(width: OShareDim.scanWidth, height: OShareDim.scanHeight)
            // turnOnSharingButton — 220pt-wide (help_button_width) filled CTA "Turn on sharing",
            // 16pt (share_more_margin_top) below the icon.
            Button(action: onTurnOnSharing) {
                Text(OShareStrings.turnOnSharing)
                    .font(OShareFont.contentTitle)
                    .frame(width: OShareDim.helpButtonWidth)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, OShareDim.shareMoreMarginTop)
        }
    }
}

struct OShareSharingOffView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OShareSharingOffView(onTurnOnSharing: {}).preferredColorScheme(.light)
            OShareSharingOffView(onTurnOnSharing: {}).preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}

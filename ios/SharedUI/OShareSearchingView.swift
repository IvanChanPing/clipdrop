// OShareSearchingView.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1b view_empty)
//
// WHAT: the default content state of the O+ share panel — a looping "searching" animation over the
// "Searching for nearby devices…" label. WHERE: OShareContentArea's `.searching` case. WHY: exact O+
// empty state, tokens/strings/asset only. STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareSearchingView: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            // scanAnimation — device_not_found Lottie, looping, at 161×115pt (scan_width×scan_height).
            OShareLottieView(name: OShareLottieView.deviceNotFound, loopMode: .loop)
                .frame(width: OShareDim.scanWidth, height: OShareDim.scanHeight)
            // searchingLabel — "Searching for nearby devices…", 16sp medium, shareAppText, 16pt below.
            Text(OShareStrings.searchingDevice)
                .font(OShareFont.contentTitle)
                .foregroundColor(OShareColor.shareAppText)
                .multilineTextAlignment(.center)
                .padding(.top, OShareDim.scanTextMarginTop)
        }
    }
}

struct OShareSearchingView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OShareSearchingView().preferredColorScheme(.light)
            OShareSearchingView().preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}

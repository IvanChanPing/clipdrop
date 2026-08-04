// OSharePanelTitleBar.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1a)
//
// WHAT: the O+ share-panel title bar (res/layout/share.xml `title_bar`). A leading back arrow, then a
// two-line title stack (app-name line over the current-device line) on the popup-list background.
// WHERE: top of OShareSharePanel (send + receive screens). WHY: exact O+ header, tokens/strings only.
// STATUS: compile-only (macOS CI is the gate). One flagged stand-in: the back-arrow render size
// (24pt) — O+'s `share_back_arrow` is wrap_content + fitCenter with no explicit dimen.
import SwiftUI

public struct OSharePanelTitleBar: View {
    public let title: String        // app-name line (e.g. OShareStrings.sendToIPhone / .iosAppName)
    public let deviceName: String   // %1$s of currentDevice
    public let deviceModel: String  // %2$s of currentDevice
    public let onBack: () -> Void

    public init(title: String, deviceName: String, deviceModel: String, onBack: @escaping () -> Void) {
        self.title = title; self.deviceName = deviceName
        self.deviceModel = deviceModel; self.onBack = onBack
    }

    public var body: some View {
        HStack(spacing: 0) {
            // shareBackArrow — leading back chevron (icon_arrow_back), 12pt padding, tappable.
            Button(action: onBack) {
                Image("icon_arrow_back")
                    .resizable().scaledToFit()
                    .frame(width: 24, height: 24)              // flagged stand-in (see header)
                    .padding(OShareDim.arrowBackPadding)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 0) {
                // appNameLabel — 18sp medium, shareAppText (OSharePannelTitleStyle).
                Text(title)
                    .font(OShareFont.panelTitle)
                    .foregroundColor(OShareColor.shareAppText)
                // localDeviceLabel — "Current device: name (model)", 14sp, helpUsage, single line.
                Text(OShareStrings.formatted(OShareStrings.currentDevice, deviceName, deviceModel))
                    .font(OShareFont.panelSubtitle)
                    .foregroundColor(OShareColor.helpUsage)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, OShareDim.headPadding)
        .background(OShareColor.titleBarBackground)
        // titleRightMargin 16dp is a MARGIN (outside the bar background) — §1a; the transparent
        // panel root shows through the 16pt at the trailing edge.
        .padding(.trailing, OShareDim.titleRightMargin)
    }
}

struct OSharePanelTitleBar_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            OSharePanelTitleBar(title: OShareStrings.sendToIPhone,
                                deviceName: "Mike's iPhone", deviceModel: "iPhone 15 Pro", onBack: {})
                .preferredColorScheme(.light)
            OSharePanelTitleBar(title: OShareStrings.iosAppName,
                                deviceName: "Pixel 8", deviceModel: "Pixel", onBack: {})
                .preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}

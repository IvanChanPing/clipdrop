// OShareSharePanel.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §1 · UX_SOURCE.md §1 share.xml)
//
// WHAT: the whole O+ share panel shell — title bar → 222pt content area → (Spacer) → pinned-bottom tips
// container. The root is transparent (share.xml root, UX_SOURCE §1). Renders entirely from
// OSharePanelViewState; the three action closures are injected (back / turn-on-sharing / quick-guide).
// WHERE: the body of both the send screen (OShareSendScreen) and the receive screen. WHY: the single O+
// panel every ClipDrop flow reuses. NOTE: OShareTipsContainer carries its OWN 16/8pt outer margins, so
// this shell does NOT re-add them. STATUS: compile-only (macOS CI is the gate).
import SwiftUI

public struct OShareSharePanel: View {
    public let state: OSharePanelViewState
    public let onBack: () -> Void
    public let onTurnOnSharing: () -> Void
    public let onQuickGuide: () -> Void

    public init(state: OSharePanelViewState,
                onBack: @escaping () -> Void = {},
                onTurnOnSharing: @escaping () -> Void = {},
                onQuickGuide: @escaping () -> Void = {}) {
        self.state = state; self.onBack = onBack
        self.onTurnOnSharing = onTurnOnSharing; self.onQuickGuide = onQuickGuide
    }

    public var body: some View {
        VStack(spacing: 0) {
            // panelTitleBar — §1a header (back arrow + app-name/current-device stack).
            OSharePanelTitleBar(title: state.title,
                                deviceName: state.localDeviceName,
                                deviceModel: state.localDeviceModel,
                                onBack: onBack)
            // panelContentArea — §1b 222pt three-state region.
            OShareContentArea(state: state.panel, onTurnOnSharing: onTurnOnSharing)
            Spacer(minLength: 0)
            // panelTipsContainer — §1c pinned-bottom hint + optional quick-guide/tip-card.
            OShareTipsContainer(state: state.tips, onQuickGuide: onQuickGuide)
        }
        // share.xml root is transparent (UX_SOURCE §1) — no background applied here.
    }
}

struct OShareSharePanel_Previews: PreviewProvider {
    static var previews: some View {
        let tiles = [OShareDeviceTileState(id: "1", name: "Pixel 8", glyphAsset: "icon_mobile",
                                           transfer: .receiving(percent: 42))]
        let searching = OSharePanelViewState(title: OShareStrings.sendToIPhone,
                                             localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro")
        let list = OSharePanelViewState(title: OShareStrings.sendToIPhone,
                                        localDeviceName: "Mike's iPhone", localDeviceModel: "iPhone 15 Pro",
                                        panel: .deviceList(my: tiles, other: []),
                                        tips: .init(showQuickGuide: true))
        return Group {
            OShareSharePanel(state: searching).preferredColorScheme(.light)
            OShareSharePanel(state: list).preferredColorScheme(.dark)
        }
        .previewLayout(.sizeThatFits)
    }
}
